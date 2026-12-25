-- The Star Arena, where the whole server meets: starts and stops its events by the timetable (Gather), and
-- brings players there and back. The events themselves register with Arena.on. Clients get
-- ArenaEvent({ kind, id, opensAt, startsAt, endsAt, joinUntil } or nil), times as os.time() gives them, and can
-- ask for the same with GetArenaEvent; the player attribute InArena says whether "Leave" does something.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Data = require(script.Parent.Data)
local Guard = require(script.Parent.Guard)
local Limiter = require(script.Parent.Limiter)
local Remotes = require(script.Parent.Remotes)
local Shared = ReplicatedStorage.Shared
local Catalog = require(Shared.Catalog)
local FlightRules = require(Shared.FlightRules)
local Gather = require(Shared.Gather)
local GatherPaid = require(Shared.GatherPaid)
local GunRules = require(Shared.GunRules)
local Layout = require(Shared.Layout)
local LeviathanRules = require(Shared.LeviathanRules)

local TICK = 0.25
local PLACE = "star_arena"
local HOVER = 4 -- studs above the ground at which somebody arrives
local LAST_JOIN = 20 -- seconds before the end after which it is not worth coming any more
local AWAY = 3 -- seconds somebody is out of the arena before their way back is forgotten
local EDGE = 6 -- studs beyond the floor that still count as on it
local LOW, HIGH = 15, 80 -- studs below and above the floor that do
local NEAR = 60 -- studs beyond the place's own radius that are still "in the arena", for the way back
local FALLEN = 12 -- studs below the floor from where somebody is put back on it
local INSIDE = 12 -- studs from the edge at which they are put
local GROUND = 500 -- studs below somebody's old spot in which there must be ground
local TEST_LEAD = 15 -- seconds from the test switch to the start
local BODY = Vector3.new(2, 4, 2) -- the room somebody needs where they are put
local REMEMBERED = 12 -- ids of events: more than can begin while one of the timetable lasts
local DOWN = -15 -- degrees, how the camera looks on the way back, as Roblox has it at the start
local CANNOT = "You cannot travel right now."
local NOT_READY = "That place is not ready yet. Try again in a moment."

local FLOOR = Layout.starArena
local MIDDLE = Vector3.new(FLOOR.center.x, FLOOR.floorY, FLOOR.center.z)
local STATION = Layout.station.pad.pos
local HOME = CFrame.new(STATION.x, STATION.y + HOVER, STATION.z)

export type Handler = { start: ((Gather.Event) -> ())?, stop: ((Gather.Event) -> ())? }
-- Where somebody came from. No position: they flew in by themselves.
type Origin = { position: Vector3?, look: Vector3?, beacon: Vector3? }

local Arena = {}

local handlers: { [string]: Handler } = {}
-- The event of this server, from the opening of its way in to its end.
local run: { event: Gather.Event, started: boolean }? = nil
local had: { string } = {} -- the ids of the last ones that were begun or left out: none of them opens again
local sessions: { [Player]: Origin } = {}
local awaySince: { [Player]: number } = {}

local function sibling(name: string): any
	-- required when needed, not at the top: these are at work on their own and some use each other
	return require((script.Parent :: any)[name])
end

---------------------------------------------------------------- the events
-- For the clients; joinUntil: how long there is a "Join" button.
local function payload()
	if not run then
		return nil
	end
	local out: any = table.clone(run.event)
	out.joinUntil = run.event.endsAt - LAST_JOIN
	return out
end

-- kind: a key of Gather.kinds. Both are called with the event, once each; whoever comes later sees what the
-- handler has built. An event nobody has registered for does not take place.
function Arena.on(kind: string, handler: Handler)
	assert(Gather.kinds[kind], "unknown event of the arena")
	handlers[kind] = handler
end

-- The event that runs on this server now, or nil: before its start, after its end, and when it was left out.
function Arena.current(): Gather.Event?
	return if run and run.started then run.event else nil
end

local function call(name: "start" | "stop", event: Gather.Event)
	local fn = handlers[event.kind] and handlers[event.kind][name]
	if fn then
		Guard.run("Arena: " .. name .. " of " .. event.id, nil, fn, event)
	end
end

local function close()
	local was = run
	if not was then
		return
	end
	run = nil -- first: whatever stop does, the event is over
	Remotes.event("ArenaEvent"):FireAllClients(nil)
	if was.started then
		call("stop", was.event)
	end
end

-- Ends a running event before its time (the guardian is defeated, the crystal broken).
function Arena.finish(event: Gather.Event)
	if run and run.started and run.event.id == event.id then
		close()
	end
end

local function remember(id: string)
	table.insert(had, id)
	if #had > REMEMBERED then
		table.remove(had, 1)
	end
end

local function open(event: Gather.Event)
	remember(event.id)
	run = { event = event, started = false }
	Remotes.event("ArenaEvent"):FireAllClients(payload())
end

-- One look at the clock.
local function step(now: number)
	if run then
		if now >= run.event.endsAt then
			close()
		elseif not run.started and now >= run.event.startsAt then
			run.started = true
			call("start", run.event)
		end
		return
	end
	local event = Gather.open(now)
	if not event or table.find(had, event.id) or not handlers[event.kind] then
		return
	end
	if event.startsAt - now >= Gather.LATE then
		open(event)
	else
		remember(event.id) -- too late for those here to come
	end
end

-- One more event of `kind`, outside the timetable: its way in opens now. Answers it, or nil while another one is
-- on or comes soon.
function Arena.extra(kind: string): Gather.Event?
	local now = os.time()
	if run or not handlers[kind] or Gather.extraAt(now) > now then
		return nil
	end
	local event = Gather.extra(kind, now)
	open(event)
	return event
end

-- When Arena.extra can open one, from `after` on, as far as is known now.
function Arena.extraAt(after: number): number
	local from = if run then math.max(after, run.event.endsAt) else after
	-- one of the timetable will be running then; one that was here already and ended early is not in the way
	local event = if from > os.time() then Gather.at(from) else nil
	return Gather.extraAt(if event and not table.find(had, event.id) then event.endsAt else from)
end

-- True the first time for this player and id, and it is saved: whatever a player gets from an event is given
-- only after this has said yes. Any text up to 48 letters is an id: event.id, or event.id .. "_p1".
function Arena.paid(player: Player, id: string): boolean
	local profile = Data.get(player)
	if not profile or not GatherPaid.take(profile, id) then
		return false
	end
	-- after the caller has given the reward, which it does at once
	task.defer(function()
		if Data.get(player) == profile then
			Data.changed(player)
			Data.saveNow(player)
		end
	end)
	return true
end

---------------------------------------------------------------- who is there
local function flat(position: Vector3): number
	return Vector3.new(position.X - MIDDLE.X, 0, position.Z - MIDDLE.Z).Magnitude
end

local function onFloor(position: Vector3): boolean
	local height = position.Y - MIDDLE.Y
	return flat(position) <= FLOOR.radius + EDGE and height >= -LOW and height <= HIGH
end

local function atArena(position: Vector3): boolean
	return flat(position) <= Layout.places[PLACE].radius + NEAR and math.abs(position.Y - MIDDLE.Y) <= 300
end

-- Everybody who stands (or flies low) on the arena, alive and not on the way to somewhere.
function Arena.players(): { Player }
	local Flight, Travel = sibling("Flight"), sibling("Travel")
	local list = {}
	for _, player in Players:GetPlayers() do
		local position = Flight.position(player)
		if position and onFloor(position) and not Travel.isMoving(player) then
			table.insert(list, player)
		end
	end
	return list
end

-- The lit beacon that is put aside while the player is here: the way back lights it again.
function Arena.keptBeacon(player: Player): Vector3?
	local session = sessions[player]
	return session and session.beacon
end

---------------------------------------------------------------- there
local function facing(player: Player): Vector3?
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	local look = root and (root :: BasePart).CFrame.LookVector
	local level = look and Vector3.new(look.X, 0, look.Z)
	return if level and level.Magnitude > 0.1 then level.Unit else nil -- also nil for NaN
end

local function refusal(player: Player): string?
	if not run or os.time() >= run.event.endsAt - LAST_JOIN then
		return "This event is over."
	end
	if not Data.get(player) then
		return "Your data is still loading. Try again in a moment."
	end
	if sibling("Trade").isTrading(player) then
		return "Finish your trade first."
	end
	if sibling("Places").isCarrying(player) then
		return "Bring your power cell to the reactor first."
	end
	if sibling("Fights").planetOf(player) then
		return "Finish your fight first."
	end
	return nil
end

-- In front of the edge that is nearest to the station, looking at the middle.
local function arrival(): CFrame
	local pad = Layout.starArena.pad
	local at = Vector3.new(pad.x, pad.y + HOVER, pad.z)
	return CFrame.lookAt(at, Vector3.new(MIDDLE.X, at.Y, MIDDLE.Z))
end

-- Brings a player to the arena; yields while it loads. Answers true, or false and a text for the player.
function Arena.join(player: Player): (boolean, string?)
	local Flight, Travel = sibling("Flight"), sibling("Travel")
	if Travel.isMoving(player) then
		return false, "You are already on your way."
	end
	local position = Flight.position(player)
	if not position then
		return false, CANNOT
	end
	if onFloor(position) then
		return false, "You are already there."
	end
	local why = refusal(player)
	if why then
		return false, why
	end
	if not Flight.padFrame(PLACE) then
		return false, NOT_READY -- a new server builds the arena last
	end
	local origin: Origin = { position = position, look = facing(player), beacon = Flight.returnPoint(player) }
	sibling("Meditation").stop(player)
	local closed: string? = nil
	local moved = Travel.go(player, arrival(), {
		label = "Travelling to the Star Arena...",
		portal = true,
		turn = true,
		tilt = if run and run.event.kind == LeviathanRules.EVENT then LeviathanRules.CAMERA_TILT else nil,
		check = function()
			closed = refusal(player)
			return closed == nil, closed
		end,
	})
	if not moved then
		return false, closed or CANNOT
	end
	local before = sessions[player]
	if not (before and atArena(position)) then -- whoever fell beside it and joins again keeps the first one
		origin.beacon = origin.beacon or (before and before.beacon) -- put aside a moment ago, not lit again yet
		sessions[player] = origin
	end
	awaySince[player] = nil
	player:SetAttribute("InArena", true)
	return true
end

---------------------------------------------------------------- and back
local function others(): RaycastParams
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local list = {}
	for _, player in Players:GetPlayers() do
		if player.Character then
			table.insert(list, player.Character)
		end
	end
	params.FilterDescendantsInstances = list
	params.RespectCanCollide = true
	return params
end

local function isFree(at: Vector3, but: { Instance }): boolean
	local params = OverlapParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local list = table.clone(but)
	table.insert(list, workspace.Terrain) -- a planet's ground: they stand on it, also on a slope
	params.FilterDescendantsInstances = list
	params.RespectCanCollide = true
	return #workspace:GetPartBoundsInBox(CFrame.new(at + Vector3.new(0, 0.5, 0)), BODY, params) == 0
end

local function inFight(position: Vector3): boolean
	for _, fight in sibling("Boss").fights() do
		local dx, dz = position.X - fight.center.X, position.Z - fight.center.Z
		if GunRules.inZone(math.sqrt(dx * dx + dz * dz), position.Y - fight.groundY, fight.radius, true) then
			return true
		end
	end
	return false
end

-- Where the way back leads now: the old spot if somebody can still stand or float there, else the pad of
-- that planet, else the station. `via` sets the pad that a fall leads to; it must not stay the arena's.
local function wayBack(player: Player, origin: Origin): (CFrame, CFrame?, boolean)
	local position, profile = origin.position, Data.get(player)
	if not position or not profile then
		return HOME, nil, false
	end
	local id = Layout.placeNear({ x = position.X, z = position.Z }, FlightRules.OPEN_MARGIN)
	if id == PLACE then
		return HOME, nil, false
	end
	local pad = HOME
	if id and Catalog.planets[id] then
		if FlightRules.barrierAt(position.X, position.Z, profile.unlocked) == nil then
			local at = Layout.planets[id].pad.pos
			pad = CFrame.new(at.x, at.y + HOVER, at.z)
		else
			local c = Layout.places[id].center
			if (position - Vector3.new(c.x, c.y, c.z)).Magnitude < FlightRules.barrierPush(id) then
				return HOME, nil, false -- locked since (an ascension), or they stood at its barrier
			end
		end
	end
	if inFight(position) then
		return pad, nil, false
	end
	local params = others()
	local look = origin.look or Vector3.new(0, 0, -1)
	local floats = FlightRules.mayFloat(position.X, position.Z, profile.unlocked)
	-- in open space only what they stood on
	local ground = workspace:Raycast(position, Vector3.new(0, if floats then -10 else -GROUND, 0), params)
	local at = position
	if ground then
		at = Vector3.new(position.X, ground.Position.Y + HOVER, position.Z)
	elseif not floats and not FlightRules.nearHidden(position.X, position.Z) then
		return pad, nil, false
	end
	if not isFree(at, params.FilterDescendantsInstances) then
		return pad, nil, false
	end
	return CFrame.lookAt(at, at + look), pad, ground == nil
end

-- Brings a player back to where they came from. Answers as Arena.join does.
function Arena.leave(player: Player): (boolean, string?)
	local Flight, Travel = sibling("Flight"), sibling("Travel")
	if Travel.isMoving(player) then
		return false, "You are already on your way."
	end
	local position = Flight.position(player)
	if not position then
		return false, CANNOT
	end
	if not atArena(position) then
		return false, "You are not in the arena."
	end
	local origin: Origin = sessions[player] or {}
	local moved, closed = false, nil :: string?
	for _ = 1, 2 do -- once more if the spot is no longer good when it has loaded: a guardian came
		local target, via, floating = wayBack(player, origin)
		if sibling("Trade").isTrading(player) then
			return false, "Finish your trade first."
		end
		moved, closed = Travel.go(player, target, {
			via = via,
			floating = floating,
			label = "Travelling back...",
			portal = true,
			turn = true,
			tilt = DOWN,
			check = function()
				if sibling("Trade").isTrading(player) then
					return false, "Finish your trade first."
				end
				if (wayBack(player, origin)).Position ~= target.Position then
					return false, "changed"
				end
				return true
			end,
		})
		if moved or closed ~= "changed" then
			break
		end
	end
	if not moved then
		return false, if closed == "Finish your trade first." then closed elseif closed == "no_ground" then NOT_READY else CANNOT
	end
	sessions[player], awaySince[player] = nil, nil
	player:SetAttribute("InArena", nil)
	if origin.beacon then
		Flight.setReturnPoint(player, origin.beacon)
	end
	return true
end

---------------------------------------------------------------- while they are there
-- Back on the floor, as near as it goes to where they fell.
local function putBack(player: Player, position: Vector3)
	local out = Vector3.new(position.X - MIDDLE.X, 0, position.Z - MIDDLE.Z)
	local limit = FLOOR.radius - INSIDE
	if out.Magnitude > limit then
		out = out.Unit * limit
	end
	local at = MIDDLE + out + Vector3.new(0, HOVER, 0)
	local middle = Vector3.new(MIDDLE.X, at.Y, MIDDLE.Z)
	sibling("Flight").teleport(player, if out.Magnitude > 1 then CFrame.lookAt(at, middle) else CFrame.new(at))
end

local function watch(player: Player)
	local Flight = sibling("Flight")
	if sibling("Travel").isMoving(player) then
		return
	end
	local position = Flight.position(player)
	if not position then
		-- defeated there: the next life begins on the arena's pad
		if player:GetAttribute("InArena") and player.Character then
			Flight.respawnAt(player, PLACE)
		end
		return
	end
	if atArena(position) then
		awaySince[player] = nil
		if run and not sessions[player] and onFloor(position) then
			sessions[player] = {} -- flew in by themselves
		end
		local session = sessions[player]
		if session then
			player:SetAttribute("InArena", true)
			local beacon = Flight.returnPoint(player)
			if beacon then
				-- it would come before the arena's pad after a defeat; the way back lights it again
				session.beacon = beacon
				Flight.setReturnPoint(player, nil)
			end
		end
		-- nobody flies in the guardian's fight, so whoever is below the floor has fallen
		local fighting = run and run.started and run.event.kind == "leviathan"
		if fighting and position.Y < MIDDLE.Y - FALLEN then
			putBack(player, position)
		end
		return
	end
	if not sessions[player] then
		return
	end
	local now = os.clock()
	awaySince[player] = awaySince[player] or now
	-- a new life begins at the station and is brought here a moment later
	if now - awaySince[player] >= AWAY then
		local beacon = sessions[player].beacon
		sessions[player], awaySince[player] = nil, nil
		player:SetAttribute("InArena", nil)
		if beacon and not Flight.returnPoint(player) and FlightRules.inOpenSpace(position.X, position.Z) then
			Flight.setReturnPoint(player, beacon) -- flew away over the edge
		end
	end
end

---------------------------------------------------------------- start
-- Studio only: workspace attribute TestGather = "leviathan" or "star_heart" opens the way in to one that
-- starts in 15 seconds, in place of a running one. The attribute clears itself, so it can be set again.
local function watchTestSwitch()
	if not RunService:IsStudio() then
		return
	end
	local marking = false
	local function check()
		local kind = workspace:GetAttribute("TestGather")
		if kind == nil then
			return
		end
		workspace:SetAttribute("TestGather", nil)
		if type(kind) ~= "string" or not handlers[kind] then
			warn("TestGather: nothing is registered for " .. tostring(kind))
			return
		end
		-- everybody here can profit from it, also who comes later: they stay off the leaderboards
		if not marking then
			marking = true
			Data.onLoaded(function(player, profile)
				profile.debugged = true
				Data.changed(player)
			end)
		end
		close()
		local now = os.time()
		local startsAt = now + TEST_LEAD
		open({
			kind = kind,
			id = `{kind}_{startsAt}`,
			opensAt = now,
			startsAt = startsAt,
			endsAt = startsAt + Gather.kinds[kind].seconds,
		})
		print("TestGather: " .. kind .. " starts in " .. TEST_LEAD .. " seconds")
	end
	workspace:GetAttributeChangedSignal("TestGather"):Connect(check)
	check()
end

local function answer(fn: (Player) -> (boolean, string?))
	return function(player: Player)
		local moved, why = fn(player)
		if not moved and why then
			Remotes.event("Notify"):FireClient(player, why, "answer")
		end
		return moved
	end
end

function Arena.start()
	Remotes.event("ArenaEvent")
	Remotes.event("Notify")
	Remotes.handle("GetArenaEvent", payload)
	Remotes.handle("ArenaJoin", Limiter.wrap("ArenaJoin", answer(Arena.join)))
	Remotes.handle("ArenaLeave", Limiter.wrap("ArenaLeave", answer(Arena.leave)))
	Players.PlayerRemoving:Connect(function(player)
		sessions[player], awaySince[player] = nil, nil
	end)
	watchTestSwitch()
	task.spawn(function()
		while true do
			task.wait(TICK)
			Guard.run("Arena: the timetable", nil, step, os.time())
			for _, player in Players:GetPlayers() do
				Guard.run("Arena: a visitor", player, watch, player)
			end
		end
	end)
end

return Arena
