-- Server side of flight: wing attributes on characters, speed check and boost, the barriers of
-- locked planets, void return, return point and where a defeated player comes back. Other services must move
-- characters with Travel.go, or with Flight.teleport inside an area that is loaded already.
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Data = require(script.Parent.Data)
local Remotes = require(script.Parent.Remotes)
local FlightRules = require(ReplicatedStorage.Shared.FlightRules)
local FlockRules = require(ReplicatedStorage.Shared.FlockRules)
local Layout = require(ReplicatedStorage.Shared.Layout)
local Rules = require(ReplicatedStorage.Shared.Rules)

local Flight = {}

local CHECK_INTERVAL = FlightRules.CHECK_INTERVAL
local FAST_INTERVAL = 0.2 -- barrier and void checks
local GRACE = 2 -- seconds to skip the speed check after spawn / teleport
local NOTIFY_COOLDOWN = 3
local PAD_HOVER = 6
local PAD_BAND = 8 -- studs above the pad top that still count as standing on it
local DEFAULT_SPEED = 60
local RETURNING = "Returning..." -- what the player reads on the way back
local RESPAWN_SETTLE = 0.15 -- seconds the engine needs to place a new character

type PlayerState = {
	baseline: Vector3?, -- last position the server trusts
	baseTime: number, -- when the baseline was set
	graceUntil: number, -- no verdict before this time (the baseline is kept, not replaced)
	lastWing: number, -- wing speed at the previous check
	notifiedAt: number,
	pad: Vector3?,
	boosts: { FlightRules.Boost },
	flock: { FlockRules.Span }, -- what flying together was granted, see setFlock
	returnPoint: Vector3?, -- a lit beacon; comes before the pads, see endReturnPoint
	lastAt: Vector3?, -- the last trusted position; unlike the baseline it outlives the character
	respawnPlanet: string?, -- the planet whose pad the next life starts from
	onRespawned: (() -> ())?, -- see Flight.respawnAt
	moves: number, -- how often the server has moved this player
}

local states: { [Player]: PlayerState } = {}
local notifyEvent: RemoteEvent? = nil
local boostEvent: RemoteEvent? = nil
local killHeight: number? = nil -- where the engine destroys what falls

local function stateOf(player: Player): PlayerState
	local s = states[player]
	if not s then
		s = { baseline = nil, baseTime = os.clock(), graceUntil = os.clock() + GRACE, lastWing = 0, notifiedAt = -math.huge, pad = nil, boosts = {}, flock = {}, moves = 0 }
		states[player] = s
	end
	return s
end

local function rootOf(player: Player): (Model?, BasePart?, Humanoid?)
	local character = player.Character
	if not character then
		return nil, nil, nil
	end
	local hrp = character:FindFirstChild("HumanoidRootPart")
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if not hrp or not hrp:IsA("BasePart") or not humanoid or humanoid.Health <= 0 then
		return nil, nil, nil
	end
	return character, hrp, humanoid
end

local function equippedWing(profile)
	return Rules.findWing(profile, profile.equippedWing)
end

local function wingSpeed(player: Player): number
	local profile = Data.get(player)
	if profile then
		local wing = equippedWing(profile)
		if wing then
			return Rules.wingStats(wing).speed
		end
	end
	return DEFAULT_SPEED
end

---------------------------------------------------------------- attributes
local function applyAttributes(player: Player, profile)
	local character = player.Character
	if not character or not profile then
		return
	end
	character:SetAttribute("Trail", profile.trail)
	local wing = equippedWing(profile)
	if not wing then
		return
	end
	character:SetAttribute("WingType", wing.wingType)
	character:SetAttribute("Mutation", wing.mutation or "normal")
	character:SetAttribute("Stars", wing.stars or 0)
end

-- False for NaN and infinite components (a client can give its character either).
local function finite(v: Vector3): boolean
	return v.X - v.X == 0 and v.Y - v.Y == 0 and v.Z - v.Z == 0
end

---------------------------------------------------------------- teleport
-- Trust `pos` from now on. The speed check then skips its verdict for GRACE seconds (physics
-- settling) but KEEPS this baseline, so the client cannot use the window to move somewhere else:
-- after the window the real position is still compared with `pos` over the real elapsed time.
local function setBaseline(s: PlayerState, pos: Vector3)
	if not finite(pos) then
		return
	end
	local now = os.clock()
	s.baseline = pos
	s.lastAt = pos
	s.baseTime = now
	s.graceUntil = now + GRACE
end

local updatePad: (player: Player, s: PlayerState, pos: Vector3) -> () -- defined with the landing pads below

local function isMoving(player: Player): boolean
	-- required here, not at the top: Travel uses Flight too
	return require(script.Parent.Travel).isMoving(player)
end

-- Move a character and make the speed check skip the jump. At once, whether the target is loaded or
-- not: anything further than a few studs goes through Travel.go.
function Flight.teleport(player: Player, cframe: CFrame)
	local character = player.Character
	if not character then
		return
	end
	local hrp = character:FindFirstChild("HumanoidRootPart")
	character:PivotTo(cframe)
	if hrp and hrp:IsA("BasePart") then
		hrp.AssemblyLinearVelocity = Vector3.zero
		hrp.AssemblyAngularVelocity = Vector3.zero
	end
	local s = stateOf(player)
	s.moves += 1
	setBaseline(s, cframe.Position)
	updatePad(player, s, cframe.Position) -- a server-made target is trusted
end

-- Grows with every move by the server, so that others can tell a move from flight.
function Flight.moves(player: Player): number
	local s = states[player]
	return if s then s.moves else 0
end

---------------------------------------------------------------- landing pads
local function padInfo(inst: Instance): (Vector3?, number, number)
	-- returns centre, horizontal radius, top Y
	if inst:IsA("BasePart") then
		-- world-space half extents (pads may be rotated, e.g. a cylinder standing on its side)
		local cf, sz = inst.CFrame, inst.Size
		local function half(axis: string): number
			return (math.abs(cf.XVector[axis]) * sz.X + math.abs(cf.YVector[axis]) * sz.Y + math.abs(cf.ZVector[axis]) * sz.Z) / 2
		end
		return cf.Position, math.max(half("X"), half("Z")), cf.Position.Y + half("Y")
	elseif inst:IsA("Model") then
		local cf, size = inst:GetBoundingBox()
		return cf.Position, math.max(size.X, size.Z) / 2, cf.Position.Y + size.Y / 2
	end
	return nil, 0, 0
end

-- Top centre of the station's or a planet's landing pad.
local function padOf(placeId: string): Vector3?
	for _, inst in CollectionService:GetTagged("LandingPad") do
		if inst:GetAttribute("PlanetId") == placeId then
			local center, _, top = padInfo(inst)
			if center then
				return Vector3.new(center.X, top, center.Z)
			end
		end
	end
	return nil
end

-- Where somebody is put on a pad (its top centre).
local function overPad(pad: Vector3): CFrame
	local at = pad + Vector3.new(0, PAD_HOVER, 0)
	local dx, dz = FlightRules.padFacing(pad.X, pad.Z)
	return CFrame.lookAt(at, at + Vector3.new(dx, 0, dz))
end

local function defaultPad(): Vector3
	local station = padOf("station")
	if station then
		return station
	end
	local spawn = workspace:FindFirstChildWhichIsA("SpawnLocation", true)
	if spawn then
		return spawn.Position + Vector3.new(0, spawn.Size.Y / 2, 0)
	end
	return Vector3.new(0, 510 - PAD_HOVER, 0)
end

-- "Touched": the character is standing at / over a pad (near its top surface).
updatePad = function(player: Player, s: PlayerState, pos: Vector3)
	for _, inst in CollectionService:GetTagged("LandingPad") do
		local center, radius, top = padInfo(inst)
		if center then
			local dx, dz = pos.X - center.X, pos.Z - center.Z
			if dx * dx + dz * dz <= (radius + 6) ^ 2 and pos.Y >= top - 6 and pos.Y <= top + PAD_BAND then
				s.pad = Vector3.new(center.X, top, center.Z)
				s.returnPoint = nil
				return
			end
		end
	end
end

-- Where somebody is put who is brought to the station or a planet (Crews); nil without a pad there.
function Flight.padFrame(placeId: string): CFrame?
	local pad = padOf(placeId)
	return if pad then overPad(pad) else nil
end

---------------------------------------------------------------- return point and boost
-- Where the player comes back after a defeat or a fall, until they reach the station, a planet
-- they have unlocked or any landing pad, or leave the server; nil clears it. A point near a place is moved out to where
-- one floats. False if it is no usable point. The caller checks that the player may have it.
function Flight.setReturnPoint(player: Player, position: Vector3?): boolean
	local s = states[player]
	if not s then
		return false
	end
	if position == nil then
		s.returnPoint = nil
		return true
	end
	if not finite(position) then
		return false
	end
	local x, y, z = FlightRules.floatPoint(position.X, position.Y, position.Z)
	if not x or FlightRules.inVoid(x, y, z, killHeight) then
		return false
	end
	s.returnPoint = Vector3.new(x, y, z)
	return true
end

function Flight.returnPoint(player: Player): Vector3?
	local s = states[player]
	return s and s.returnPoint
end

-- The next life starts at this planet's pad unless a beacon is lit, wherever the player falls.
-- `arrived` runs once they stand there. The caller checks that the player may be there.
function Flight.respawnAt(player: Player, planetId: string, arrived: (() -> ())?)
	local s = states[player]
	if s then
		s.respawnPlanet, s.onRespawned = planetId, arrived
	end
end

-- Lets the player fly `factor` times as fast (at most 2) for `seconds` (at most 6) and tells their
-- client. Only for server code that has seen the reason itself. False if nothing was given.
function Flight.allowBoost(player: Player, factor: number, seconds: number): boolean
	local s = states[player]
	if not s or not rootOf(player) then
		return false
	end
	local now = os.clock()
	local boost = FlightRules.addBoost(s.boosts, factor, seconds, now, s.baseTime)
	if not boost then
		return false
	end
	if boostEvent then
		boostEvent:FireClient(player, boost.factor, boost.untilTime - now)
	end
	return true
end

-- From now on the player may fly this much faster (0: no more), because others fly beside them. Only for Flock.
function Flight.setFlock(player: Player, level: number)
	local s = states[player]
	if s then
		FlockRules.grant(s.flock, level, os.clock(), s.baseTime)
	end
end

---------------------------------------------------------------- checks
-- Pure verdict: true if `delta` is further than `allowed` studs.
-- Downward movement never counts (falling is fine); everything else is one 3D magnitude.
local function tooFar(delta: Vector3, allowed: number): boolean
	local moved = Vector3.new(delta.X, math.max(delta.Y, 0), delta.Z).Magnitude
	return not (moved <= allowed) -- a NaN move is too far, not near enough
end

-- True if `pos` could not be reached from the trusted baseline at the allowed speed.
local function overLimit(player: Player, s: PlayerState, humanoid: Humanoid, pos: Vector3, now: number): boolean
	if s.baseline == nil then
		return false
	end
	if not finite(pos) then
		return true
	end
	local from = math.min(s.baseTime, now - 0.5)
	local profile = Data.get(player)
	local unlocked = profile and profile.unlocked or {}
	local pull = math.max(FlightRules.pull(pos.X, pos.Z, unlocked), FlightRules.pull(s.baseline.X, s.baseline.Z, unlocked))
	local allowed =
		FlightRules.allowedDistance(wingSpeed(player), s.lastWing, humanoid.WalkSpeed, s.boosts, from, now, s.flock, pull)
	return tooFar(pos - s.baseline, allowed)
end

-- Where the server takes the player to be, for range checks. A client can move itself between
-- two speed checks, so a position it could not have reached answers the trusted point instead.
-- nil when there is no live character or nothing is trusted yet.
function Flight.position(player: Player): Vector3?
	local character, hrp, humanoid = rootOf(player)
	local s = states[player]
	if not character or not hrp or not humanoid or not s or not s.baseline then
		return nil
	end
	local pos = hrp.Position
	if not finite(pos) or overLimit(player, s, humanoid, pos, os.clock()) then
		return s.baseline
	end
	return pos
end

-- Puts the character at `position`, keeping the way it faces unless that is not a number.
local function moveKeepingFacing(player: Player, position: Vector3, hrp: BasePart)
	local rotation = hrp.CFrame.Rotation
	local cframe = CFrame.new(position)
	if finite(rotation.RightVector) and finite(rotation.UpVector) and finite(rotation.LookVector) then
		cframe = cframe * rotation
	end
	Flight.teleport(player, cframe)
end

local function mayEnter(player: Player, planetId: string): boolean
	local profile = Data.get(player)
	return profile ~= nil and profile.unlocked ~= nil and profile.unlocked[planetId] == true
end

-- At the station, or at a planet the player may enter, the pad there takes over from the return point.
local function endReturnPoint(player: Player, s: PlayerState, pos: Vector3)
	local id = FlightRules.reachedPad(pos.X, pos.Z)
	if not id then
		return
	end
	local pad = if id == "station" then defaultPad() elseif mayEnter(player, id) then padOf(id) else nil
	if pad then
		s.pad = pad
		s.returnPoint = nil
	end
end

-- The pad for somebody who falls: of the planet or the station they fell from, touched or not; in open space and at a
-- hidden place the last one. A pad of the wilds of that planet that was touched is nearer.
local function padAfterFall(player: Player, s: PlayerState, humanoid: Humanoid, pos: Vector3): Vector3
	-- a client may put its character under any planet: only a place it could have reached counts
	local at = if s.baseline and overLimit(player, s, humanoid, pos, os.clock()) then s.baseline else pos
	local id = Layout.placeNear({ x = at.X, z = at.Z }, FlightRules.OPEN_MARGIN)
	if id == "station" then
		return defaultPad()
	elseif id and Layout.places[id].kind == "planet" and mayEnter(player, id) then
		local own = s.pad
		if not (own and Layout.placeNear({ x = own.X, z = own.Z }, 0) == id) then
			return padOf(id) or own or defaultPad()
		end
	end
	return s.pad or defaultPad()
end

local function speedCheck(player: Player)
	local s = stateOf(player)
	local character, hrp, humanoid = rootOf(player)
	if not character or not hrp or not humanoid then
		s.baseline = nil
		return
	end
	local now = os.clock()
	local pos = hrp.Position
	if s.baseline == nil then
		setBaseline(s, pos)
		return
	end
	if now < s.graceUntil then
		return -- no verdict yet; baseline and baseTime stay at the trusted point
	end
	local over = overLimit(player, s, humanoid, pos, now)
	s.lastWing = wingSpeed(player)
	if over then
		moveKeepingFacing(player, s.baseline, hrp)
		return
	end
	s.baseline = pos
	s.lastAt = pos
	s.baseTime = now
	if isMoving(player) then
		return -- only held here on the way to somewhere else
	end
	updatePad(player, s, pos) -- pos just passed the verdict
	if s.returnPoint then
		endReturnPoint(player, s, pos)
	end
end

local function notify(player: Player, s: PlayerState, text: string)
	local now = os.clock()
	if now - s.notifiedAt < NOTIFY_COOLDOWN then
		return
	end
	s.notifiedAt = now
	if notifyEvent then
		notifyEvent:FireClient(player, text, "bad")
	end
end

local function fastCheck(player: Player)
	local s = stateOf(player)
	local character, hrp, humanoid = rootOf(player)
	if not character or not hrp or not humanoid or isMoving(player) then
		return
	end
	local pos = hrp.Position

	-- barrier of a locked planet
	local profile = Data.get(player)
	local lockedId = profile and FlightRules.barrierAt(pos.X, pos.Z, profile.unlocked)
	if lockedId then
		local c = Layout.places[lockedId].center
		local center = Vector3.new(c.x, c.y, c.z)
		local offset = pos - center
		if offset.Magnitude < FlightRules.barrier(lockedId) then
			if s.baseline and overLimit(player, s, humanoid, pos, os.clock()) then
				-- the position is not reachable from the trusted baseline: do not ratify it as a new
				-- baseline on the shell, put the player back where it was
				moveKeepingFacing(player, s.baseline, hrp)
				return
			end
			local dir = if offset.Magnitude > 1e-3 then offset.Unit else Vector3.xAxis
			moveKeepingFacing(player, center + dir * FlightRules.barrierPush(lockedId), hrp)
			notify(player, s, FlightRules.barrierNotice(lockedId))
			return
		end
	end

	-- return from the void (pads are recorded only from judged or server-set positions)
	if FlightRules.inVoid(pos.X, pos.Y, pos.Z, killHeight, profile and profile.unlocked) then
		local point = s.returnPoint
		local target = if point then CFrame.new(point) else overPad(padAfterFall(player, s, humanoid, pos))
		-- in its own thread: loading takes a while, and the checks of the others must go on
		task.spawn(function()
			local go = require(script.Parent.Travel).go
			local _, why = go(player, target, { floating = point ~= nil, label = RETURNING, turn = true })
			if why == "no_ground" then -- they would fall and be held again and again; a beacon hangs in open space, which needs none
				go(player, overPad(defaultPad()), { label = RETURNING, turn = true })
			end
		end)
	end
end

---------------------------------------------------------------- a new life
-- Defeated on or near a planet they may enter: back to its pad. A boss fight has already said so.
local function chooseRespawn(player: Player, s: PlayerState)
	local at = s.lastAt
	if s.respawnPlanet or not at then
		return
	end
	local id = FlightRules.reachedPad(at.X, at.Z)
	if id and id ~= "station" and mayEnter(player, id) then
		s.respawnPlanet = id
	end
end

-- From the station's spawn to the lit beacon or to the planet's pad.
local function bringBack(player: Player, s: PlayerState, character: Model)
	if player.Character ~= character then
		return
	end
	local go = require(script.Parent.Travel).go
	local point, planetId, arrived = s.returnPoint, s.respawnPlanet, s.onRespawned
	if point then
		s.respawnPlanet, s.onRespawned = nil, nil
		go(player, CFrame.new(point), { floating = true, label = RETURNING, turn = true })
		return
	end
	local pad = planetId and padOf(planetId)
	local moved = pad ~= nil and go(player, overPad(pad), { label = RETURNING, turn = true })
	if not moved and pad and not (player.Character == character and rootOf(player)) then
		return -- defeated again on the way: the next life tries once more
	end
	s.respawnPlanet, s.onRespawned = nil, nil
	if moved and arrived then
		arrived()
	end
end

---------------------------------------------------------------- start
local function onCharacterAdded(player: Player, character: Model)
	local s = stateOf(player)
	chooseRespawn(player, s)
	s.baseline = nil
	s.pad = nil -- set again on arrival at a planet's pad
	s.boosts = {}
	s.lastWing = wingSpeed(player)
	-- only once the character is in the world, i.e. placed at its spawn, however long that takes
	while character.Parent ~= workspace and player.Character == character and states[player] == s do
		task.wait(0.1)
	end
	if player.Character ~= character or states[player] ~= s then
		return -- the next life does all this
	end
	-- the server-placed spawn position is the first trusted point; grace covers the settling
	local hrp = character:WaitForChild("HumanoidRootPart", 5)
	if hrp and hrp:IsA("BasePart") and player.Character == character and character.Parent == workspace then
		setBaseline(s, hrp.Position)
		if s.returnPoint or s.respawnPlanet then
			task.delay(RESPAWN_SETTLE, bringBack, player, s, character)
		end
	elseif player.Character == character then
		s.respawnPlanet, s.onRespawned = nil, nil -- nobody to bring back; a later life has its own way
	end
	local profile = Data.get(player)
	if profile then
		applyAttributes(player, profile)
	end
end

local function trackPlayer(player: Player)
	stateOf(player)
	player.CharacterAdded:Connect(function(character)
		task.spawn(onCharacterAdded, player, character)
	end)
	if player.Character then
		task.spawn(onCharacterAdded, player, player.Character)
	end
end

function Flight.start()
	notifyEvent = Remotes.event("Notify")
	boostEvent = Remotes.event("Boost") -- server to client only
	killHeight = workspace.FallenPartsDestroyHeight

	Data.onLoaded(function(player, profile)
		applyAttributes(player, profile)
	end)
	Data.onChanged(function(player, profile)
		applyAttributes(player, profile)
	end)

	for _, player in Players:GetPlayers() do
		trackPlayer(player)
	end
	Players.PlayerAdded:Connect(trackPlayer)
	Players.PlayerRemoving:Connect(function(player)
		states[player] = nil
	end)

	task.spawn(function()
		local sinceSpeed = 0
		while true do
			local dt = task.wait(FAST_INTERVAL)
			sinceSpeed += dt
			local doSpeed = sinceSpeed >= CHECK_INTERVAL
			if doSpeed then
				sinceSpeed = 0
			end
			for _, player in Players:GetPlayers() do
				local fine, err = pcall(function()
					fastCheck(player)
					if doSpeed then
						speedCheck(player)
					end
				end)
				if not fine then
					warn("Flight check failed: " .. tostring(err))
				end
			end
		end
	end)
end

return Flight
