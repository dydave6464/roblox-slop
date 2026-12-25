-- Planets reached by flight, hidden spots (entered while flying, so no Touched) and treasure chests.
local CollectionService = game:GetService("CollectionService")
local RunService = game:GetService("RunService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Data = require(script.Parent.Data)
local Guard = require(script.Parent.Guard)
local Limiter = require(script.Parent.Limiter)
local Progress = require(script.Parent.Progress)
local Remotes = require(script.Parent.Remotes)
local Catalog = require(ReplicatedStorage.Shared.Catalog)
local Explore = require(ReplicatedStorage.Shared.Explore)
local FlightRules = require(ReplicatedStorage.Shared.FlightRules)
local Layout = require(ReplicatedStorage.Shared.Layout)
local Rules = require(ReplicatedStorage.Shared.Rules)
local Storage = require(ReplicatedStorage.Shared.Storage)

local CHEST_RANGE = 12
local SCAN_INTERVAL = 0.2 -- 22 studs at 110 studs/s, well inside a 38 stud trigger
local FIRST_PLANET = Catalog.planetOrder[1]
local random = Random.new()

local Discovery = {}

local at = {} -- [player] = the planet they are at
local leading = {} -- [player] = the planet they have just reached whose arrow still leads them in, to where all is

local barred = {} -- [player] = the locked planet whose arrow was taken from them at its barrier, until they are in open space

local function positionOf(player): Vector3?
	-- required here, not at the top: Flight need not be loaded first
	return require(script.Parent.Flight).position(player)
end

-- Is the world point inside the part's box?
local function inside(part: BasePart, point: Vector3): boolean
	local local_ = part.CFrame:PointToObjectSpace(point)
	local half = part.Size / 2
	return math.abs(local_.X) <= half.X and math.abs(local_.Y) <= half.Y and math.abs(local_.Z) <= half.Z
end

-- The first arrival at a planet opens its portal and shows the big title; also before it is paid for.
local function reachPlanet(player, profile, position: Vector3)
	local id = Explore.reachedPlanet({ x = position.X, y = position.Y, z = position.Z })
	local first = id ~= nil and Explore.discover(profile, id)
	if at[player] ~= id then
		at[player] = id
		if id then
			Progress.record(player, "visit", 1, { placeId = id, kind = Layout.places[id].kind, first = first })
		end
	end
	if first then
		if profile.tracked == id then
			if id == FIRST_PLANET or not profile.unlocked[id] then
				profile.tracked = nil -- First Flight leads on from here; and a locked planet lets nobody nearer
				barred[player] = if id ~= FIRST_PLANET then id else nil
			else
				leading[player] = id -- the land is wide: at its edge there is nothing yet
			end
		end
		Data.changed(player)
		local place = Layout.places[id]
		Remotes.event("Discovered"):FireClient(player, { id = id, name = place.name, kind = place.kind })
	end
	local wanted = barred[player]
	-- the barrier stops them a little before the planet counts as reached, and they may drift back while they pay
	local there = wanted ~= nil and Layout.placeNear({ x = position.X, z = position.Z }, FlightRules.OPEN_MARGIN) == wanted
	if wanted and (not there or profile.unlocked[wanted]) then
		barred[player] = nil
		if there and profile.tracked == nil then -- paid for on the spot: now it leads on
			profile.tracked, leading[player] = wanted, wanted
			Data.changed(player)
		end
	end
	local goal = leading[player]
	if goal then
		local c = Layout.places[goal].center
		if profile.tracked ~= goal then
			leading[player] = nil -- they follow something else now
		elseif (position - Vector3.new(c.x, c.y, c.z)).Magnitude <= Layout.planets[goal].heartRadius then
			leading[player] = nil
			profile.tracked = nil -- the arrow has done its work
			Data.changed(player)
		end
	end
end

local function look(player, spots)
	local position = positionOf(player)
	local profile = Data.get(player)
	if not position or not profile then
		return
	end
	reachPlanet(player, profile, position)
	local done = profile.discovered
	for _, spot in spots do
		local spotId = spot:GetAttribute("SpotId")
		if
			spot:IsA("BasePart")
			and spot:IsDescendantOf(workspace)
			and type(spotId) == "string"
			and not done[spotId]
			and inside(spot, position)
		then
			if Rules.discover(profile, spotId) then
				Data.changed(player)
				local name = spot:GetAttribute("SpotName")
				Remotes.event("Notify"):FireClient(player, "Discovered: " .. (if type(name) == "string" then name else spotId), "good")
			end
		end
	end
end

local function scan()
	local spots = CollectionService:GetTagged("HiddenSpot")
	for _, player in Players:GetPlayers() do
		Guard.run("Discovery: the scan", player, look, player, spots)
	end
end

-- os.time(), plus workspace attribute TestTimeOffset (seconds) in Studio only, to test cooldowns.
-- `profile`: who opens a chest at that time; with the switch on it stays off the leaderboards.
local function now(profile): number
	local offset = if RunService:IsStudio() then workspace:GetAttribute("TestTimeOffset") else nil
	if type(offset) ~= "number" then
		return os.time()
	end
	profile.debugged = true
	return os.time() + offset
end

-- The Chest-tagged instance that is `inst` or one of its ancestors, or nil.
local function taggedChest(inst: Instance): Instance?
	local current: Instance? = inst
	while current and current ~= workspace do
		if CollectionService:HasTag(current, "Chest") then
			return current
		end
		current = current.Parent
	end
	return nil
end

-- Returns { coins, first }, or nil, reason, secondsLeft. The chest of a region opens once ("opened").
function Discovery.openChest(player, chestPart)
	if typeof(chestPart) ~= "Instance" then
		return nil, "bad_request"
	end
	local chest = taggedChest(chestPart)
	if not chest or not chest:IsDescendantOf(workspace) then
		return nil, "bad_request"
	end
	local profile = Data.get(player)
	if not profile then
		return nil, "no_profile"
	end
	local position = positionOf(player)
	if not position or not ((chest:GetPivot().Position - position).Magnitude <= CHEST_RANGE) then
		return nil, "too_far"
	end
	local result, reason, left = Rules.openChest(profile, chest:GetAttribute("SpotId"), chest:GetAttribute("PlanetId"), now(profile), random:NextNumber(), random:NextNumber(), require(script.Parent.Trade).heldAura(player))
	if not result then
		return nil, reason, left
	end
	Data.changed(player)
	Progress.record(player, "chest", 1, { kind = "planet", first = result.first })
	if result.turned then
		Remotes.event("Notify"):FireClient(player, Storage.turnedText(result.turned), "good")
	end
	if result.aura then
		local def = Catalog.auras[result.aura.auraType]
		Remotes.event("Notify"):FireClient(player, "Found a " .. (if def then def.name else "rare aura") .. " in the chest!", "good")
	end
	return { coins = result.coins, first = result.first }
end

function Discovery.start()
	Remotes.event("Notify")
	Remotes.event("Discovered")
	Remotes.handle("OpenChest", Limiter.wrap("OpenChest", Discovery.openChest))
	Players.PlayerRemoving:Connect(function(player)
		at[player], leading[player], barred[player] = nil, nil, nil
	end)
	task.spawn(function()
		while true do
			task.wait(SCAN_INTERVAL)
			Guard.run("Discovery: the scan", nil, scan)
		end
	end)
end

return Discovery
