-- Space events on the server's clock: the Meteor Shower and the Nomad, one at a time. When and what is
-- in Explore, the finer rules in EventRules, the building in EventBuilder.
-- Clients get SpaceEvent({ kind, startsAt, endsAt, planetId?, pos?, visitId?, offer? } or nil), times in
-- seconds as os.time() gives them, and can ask for the same with GetSpaceEvent.
local CollectionService = game:GetService("CollectionService")
local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Data = require(script.Parent.Data)
local EventBuilder = require(script.Parent.EventBuilder)
local Limiter = require(script.Parent.Limiter)
local Policy = require(script.Parent.Policy)
local Progress = require(script.Parent.Progress)
local Remotes = require(script.Parent.Remotes)
local Shared = ReplicatedStorage.Shared
local Assets = require(Shared.Assets)
local Catalog = require(Shared.Catalog)
local EventRules = require(Shared.EventRules)
local Explore = require(Shared.Explore)
local Layout = require(Shared.Layout)
local Space = require(Shared.Space)

local TICK = 0.25
-- Mining hides a mined node at once; it is removed after this, when the client's "+N" over it is gone.
local MINED_SECONDS = 1.5
local CAUGHT = 7 -- studs from a landing point where a rock would appear around somebody
local CAUGHT_HEIGHT = 12
local POOL_RIM = 2 -- the dark edge around a lava pool

local Events = {}

local current = nil -- the running event, see begin()
local lastStart = nil -- when the last event of the timetable was due
local folder = nil
local random = Random.new()

local function positionOf(player): Vector3?
	-- required here, not at the top: Flight need not be loaded first
	return require(script.Parent.Flight).position(player)
end

local function payload(run)
	if not run then
		return nil
	end
	return {
		kind = run.kind,
		startsAt = run.startsAt,
		endsAt = run.endsAt,
		planetId = run.planetId,
		pos = run.pos,
		visitId = run.visitId,
		offer = run.offer,
	}
end

---------------------------------------------------------------- Meteor Shower
local function characters()
	local list = {}
	for _, player in Players:GetPlayers() do
		if player.Character then
			table.insert(list, player.Character)
		end
	end
	return list
end

-- Does something solid stand on the ground at `point`, a roof hang over it, or would the circle
-- touch a lava pool (those do not collide)?
local function blocked(point): boolean
	for _, pool in CollectionService:GetTagged("LavaPool") do
		local at = pool.Position
		local offset = Vector3.new(at.X - point.x, 0, at.Z - point.z)
		if offset.Magnitude < pool.Size.Z / 2 + POOL_RIM + EventRules.RADIUS then
			return true
		end
	end
	local params = OverlapParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local free = characters()
	table.insert(free, workspace.Terrain) -- the ground of a planet itself
	params.FilterDescendantsInstances = free
	local box = CFrame.new(point.x, point.y + 20.6, point.z)
	return #workspace:GetPartBoundsInBox(box, Vector3.new(11, 40, 11), params) > 0
end

local function setSolid(node, solid: boolean)
	node.CanCollide = solid
	for _, d in node:GetDescendants() do
		if d:IsA("BasePart") then
			d.CanCollide = solid
		end
	end
end

local function land(run, point)
	local caught = false
	for _, player in Players:GetPlayers() do
		local position = positionOf(player)
		if position then
			local at = { x = position.X, y = position.Y, z = position.Z }
			local offset = Vector3.new(at.x - point.x, 0, at.z - point.z)
			caught = caught or (offset.Magnitude < CAUGHT and math.abs(at.y - point.y) < CAUGHT_HEIGHT)
			local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
			if humanoid and EventRules.hits(run.planetId, point, at) then
				humanoid:TakeDamage(EventRules.DAMAGE)
			end
		end
	end
	local mineralId = Catalog.planets[run.planetId].minerals.special
	local node = EventBuilder.meteorNode(run.planetId, mineralId, point, function()
		return random:NextNumber()
	end)
	-- first of all its end, so that nothing that goes wrong later can leave it here
	Debris:AddItem(node, math.max(run.endsAt - os.time(), 0) + EventRules.NODE_SECONDS)
	if caught then
		setSolid(node, false) -- they can walk out of it
	end
	node:GetAttributeChangedSignal("Depleted"):Connect(function()
		if node:GetAttribute("Depleted") then
			task.delay(MINED_SECONDS, function()
				node:Destroy()
			end)
		end
	end)
	node.Parent = folder
end

local function strike(run)
	local point = EventRules.pickImpact(run.planetId, run.taken, run.rand, blocked)
	if not point then
		return
	end
	table.insert(run.taken, point)
	Remotes.event("MeteorImpact"):FireAllClients({
		pos = Vector3.new(point.x, point.y, point.z),
		landsAt = workspace:GetServerTimeNow() + EventRules.WARNING,
	})
	task.delay(EventRules.WARNING, land, run, point)
end

local function beginMeteor(run, planned)
	run.planetId = EventRules.meteorPlanet(planned, function(planetId)
		for _, player in Players:GetPlayers() do
			local profile = Data.get(player)
			if profile and profile.unlocked[planetId] then
				return true
			end
		end
		return false
	end)
	run.taken = {}
	run.rand = Space.generator(EventRules.seed(run.visitKey), 1)
	run.times = EventRules.impactTimes(run.startsAt, run.endsAt)
	-- a server that starts during the shower leaves out what would have fallen before
	while run.times[1] and run.times[1] - EventRules.WARNING < os.time() do
		table.remove(run.times, 1)
	end
	run.text = "Meteor Shower on the " .. Catalog.planets[run.planetId].name .. "!"
	function run.update(now)
		if run.times[1] and now >= run.times[1] - EventRules.WARNING then
			table.remove(run.times, 1)
			strike(run)
		end
	end
end

---------------------------------------------------------------- the Nomad
-- Whoever floats where the hull appears is put on the deck.
local function clearHull(base)
	for _, player in Players:GetPlayers() do
		local position = positionOf(player)
		local at = position and base:PointToObjectSpace(position)
		if at and math.abs(at.X) <= 24 and math.abs(at.Y) <= 22 and math.abs(at.Z) <= 64 then
			require(script.Parent.Flight).teleport(player, base * CFrame.new(EventBuilder.LANDING))
		end
	end
end

local function beginNomad(run, planned)
	local at = EventRules.shipPlace(planned)
	run.pos = Vector3.new(at.x, at.y, at.z)
	run.visitId = run.visitKey
	run.offer = Explore.nomadStock(EventRules.seed(run.visitId))
	-- the prow points to the station, where most visitors come from
	local home = Layout.station.center
	local base = CFrame.lookAt(run.pos, Vector3.new(home.x, at.y, home.z))
	run.counter = (base * CFrame.new(EventBuilder.COUNTER)).Position
	run.ship = EventBuilder.ship(base, run.visitId)
	clearHull(base)
	run.ship.Parent = folder
	run.farLight = EventBuilder.farLight(base, Assets.skin.rarity_glow.image)
	for _, attachment in run.farLight do
		attachment.Parent = workspace.Terrain
	end
	run.text = "The Nomad is here. See the star map!"
end

-- Answers ok, reason. The offer and its price are the server's own; the client names only the visit.
function Events.buy(player, visitId): (boolean, string?)
	local run = current
	if not run or run.kind ~= "nomad" or visitId ~= run.visitId or os.time() >= run.endsAt then
		return false, "gone"
	end
	local profile = Data.get(player)
	if not profile then
		return false, "no_profile"
	end
	local position = positionOf(player)
	if not position or not ((position - run.counter).Magnitude <= EventRules.TRADE_RANGE) then
		return false, "too_far"
	end
	-- Coins can be bought with Robux, so the mutation roll is a paid random item; a roll of 0 is
	-- always the same mutation, which the window names.
	local roll = if Policy.randomRestricted(player) then 0 else random:NextNumber()
	local ok, reason, wing = Explore.nomadBuy(profile, run.offer, run.visitId, roll)
	if ok then
		Data.changed(player)
		if wing then
			Progress.wing(player, wing, "nomad")
		end
	end
	return ok, reason
end

---------------------------------------------------------------- running
local function finish()
	local run = current
	if not run then
		return
	end
	current = nil
	if run.ship then
		run.ship:Destroy()
	end
	for _, attachment in run.farLight or {} do
		attachment:Destroy()
	end
	Remotes.event("SpaceEvent"):FireAllClients(nil)
end

-- Runs fn; an event whose code fails is taken away as a whole.
local function guarded(fn, ...)
	local ok, err = pcall(fn, ...)
	if not ok then
		warn("Space event failed: " .. tostring(err))
		finish()
	end
end

-- event: { kind, startsAt, endsAt, planetId?, pos? } as Explore.nextEvent gives it
local function begin(event)
	local run = {
		kind = event.kind,
		startsAt = event.startsAt,
		endsAt = event.endsAt,
		visitKey = EventRules.visitId(game.JobId, event.startsAt),
	}
	current = run
	if run.kind == "meteor" then
		beginMeteor(run, event.planetId)
	else
		beginNomad(run, event.pos)
	end
	Remotes.event("SpaceEvent"):FireAllClients(payload(run))
	Remotes.event("Notify"):FireAllClients(run.text, "info")
end

local function tick(seed)
	local now = os.time()
	if current then
		if now >= current.endsAt then
			finish()
		elseif current.update then
			current.update(now)
		end
		return
	end
	local event = Explore.nextEvent(now, seed)
	if EventRules.due(event, now, lastStart) then
		lastStart = event.startsAt
		begin(event)
	end
end

-- Studio only: workspace attribute TestEvent = "meteor" or "nomad" starts one now, in place of a
-- running one. The attribute clears itself, so it can be set again.
local function watchTestSwitch(seed)
	if not RunService:IsStudio() then
		return
	end
	local marking = false
	local function check()
		local kind = workspace:GetAttribute("TestEvent")
		if kind == nil then
			return
		end
		workspace:SetAttribute("TestEvent", nil)
		local now = os.time()
		local event = type(kind) == "string" and EventRules.nextOfKind(kind, now, seed)
		if not event then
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
		finish()
		event.startsAt, event.endsAt = now, now + event.endsAt - event.startsAt
		guarded(begin, event)
		if current then
			print("TestEvent: " .. kind .. " at " .. tostring(current.pos or current.planetId))
		end
	end
	workspace:GetAttributeChangedSignal("TestEvent"):Connect(check)
	check()
end

function Events.start()
	Remotes.event("SpaceEvent")
	Remotes.event("MeteorImpact")
	Remotes.event("Notify")
	Remotes.handle("GetSpaceEvent", function()
		return payload(current)
	end)
	Remotes.handle("NomadBuy", Limiter.wrap("NomadBuy", Events.buy))

	local old = workspace:FindFirstChild("SpaceEvents")
	if old then
		old:Destroy()
	end
	folder = Instance.new("Folder")
	folder.Name = "SpaceEvents"
	folder.Parent = workspace

	Players.PlayerAdded:Connect(function(player)
		if current then
			Remotes.event("SpaceEvent"):FireClient(player, payload(current))
		end
	end)

	local seed = EventRules.seed(game.JobId)
	watchTestSwitch(seed)
	task.spawn(function()
		while true do
			guarded(tick, seed)
			task.wait(TICK)
		end
	end)
end

return Events
