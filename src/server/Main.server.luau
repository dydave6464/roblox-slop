-- Connects the rules in Session to the map: cores, docks, robots and income.
local CollectionService = game:GetService("CollectionService")
local DataStoreService = game:GetService("DataStoreService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Shared = ReplicatedStorage:WaitForChild("Game")
local Config = require(Shared:WaitForChild("Config"))
local short = require(Shared:WaitForChild("Short"))
local Session = require(script.Parent:WaitForChild("Session"))
local Guard = require(script.Parent:WaitForChild("Guard"))
local Store = require(script.Parent:WaitForChild("Store"))
local CoreSlots = require(script.Parent:WaitForChild("CoreSlots"))
local Admin = require(script.Parent:WaitForChild("Admin"))
local Roam = require(Shared:WaitForChild("Roam"))
local Hatch = require(Shared:WaitForChild("Hatch"))
local Eggs = require(Shared:WaitForChild("Eggs"))
local Traits = require(Shared:WaitForChild("Traits"))
local Sizes = require(Shared:WaitForChild("Sizes"))
local EventClock = require(Shared:WaitForChild("EventClock"))
local DayClock = require(Shared:WaitForChild("DayClock"))
local Events = require(script.Parent:WaitForChild("Events"))

local REACH = 30 -- studs; a little more than the buttons allow, to forgive lag
local HOVER = 2 -- how high cores from an event float above the ground. Eggs lie on it
local IN_FRONT = 7 -- studs between a player and the core they put down

local random = Random.new()
local notify = Instance.new("RemoteEvent")
notify.Name = "Notify"
notify.Parent = Shared
local buySpeed = Instance.new("RemoteEvent")
buySpeed.Name = "BuySpeed"
buySpeed.Parent = Shared
local adminAction = Instance.new("RemoteEvent")
adminAction.Name = "AdminAction"
adminAction.Parent = Shared
-- Server to player: choose a robot to replace. Player to server: what they do with one robot.
local robotAction = Instance.new("RemoteEvent")
robotAction.Name = "RobotAction"
robotAction.Parent = Shared
local placeAction = Instance.new("RemoteEvent")
placeAction.Name = "PlaceCore"
placeAction.Parent = Shared
local openAction = Instance.new("RemoteEvent") -- the owner asks to open a ready core
openAction.Name = "OpenCore"
openAction.Parent = Shared

-- The models on display are also the originals that get copied

local function labels(model)
	local found = {}
	for _, label in model.NameTag:GetChildren() do
		if label:IsA("TextLabel") then
			found[label.Position.Y.Scale < 0.25 and "name" or "rarity"] = label
		end
	end
	return found
end

local coreModels, robotModels, robotsByRarity = {}, {}, {}
for _, model in workspace.CoreDisplay:GetChildren() do
	if model:IsA("Model") then
		CollectionService:AddTag(model, "Core") -- CoreEffects lights up and moves everything with this tag
		model.ModelStreamingMode = Enum.ModelStreamingMode.Atomic -- it moves, so all its parts must load together
		coreModels[model:GetAttribute("Rarity")] = model:Clone()
	end
end
for _, model in workspace.RobotDisplay:GetChildren() do
	if model:IsA("Model") then
		local id, rarity = model:GetAttribute("RobotId"), model:GetAttribute("Rarity")
		robotModels[id] = model:Clone()
		model:SetAttribute("Home", model:GetPivot())
		CollectionService:AddTag(model, "Robot") -- RobotMotion moves everything with this tag
		robotsByRarity[rarity] = robotsByRarity[rarity] or {}
		table.insert(robotsByRarity[rarity], id)
	end
end

local function heightOf(model)
	local _, size = model:GetBoundingBox()
	return size.Y
end
local function lengthOf(model)
	local _, size = model:GetBoundingBox()
	return math.max(size.X, size.Y, size.Z)
end
-- Everything that depends on the size of a robot, in one place
local function grow(model, times)
	model:ScaleTo(model:GetScale() * times)
	model.NameTag.StudsOffsetWorldSpace *= times
	model:SetAttribute("Scale", model:GetAttribute("Scale") * times)
	local _, size = model:GetBoundingBox()
	model:SetAttribute("Radius", (size.X + size.Z) / 4)
end
-- The rarer, the bigger. The display keeps the sizes the robots were made with.
for rarity, ids in robotsByRarity do
	local own = {}
	for _, id in ids do
		own[id] = lengthOf(robotModels[id])
	end
	for id, length in Sizes.lengths(Config.RobotLengths[rarity], own) do
		grow(robotModels[id], length / own[id])
	end
end

-- Event robots exist in every rarity, as long as an average robot of it
local eventRobots = {}
local titles = {} -- event robot -> the name of its event
for _, event in Config.Traits do
	titles[event.robot] = event.title
end
local eventFolder = ServerStorage:FindFirstChild("EventRobots")
for _, model in if eventFolder then eventFolder:GetChildren() else {} do
	eventRobots[model.Name] = true
	for rarity, ids in robotsByRarity do
		local total = 0
		for _, id in ids do
			total += lengthOf(robotModels[id])
		end
		local copy = model:Clone()
		grow(copy, total / #ids / lengthOf(model))
		copy:SetAttribute("RobotId", model.Name .. ":" .. rarity)
		copy:SetAttribute("Rarity", rarity)
		local from, to = labels(robotModels[ids[1]]).rarity, labels(copy).rarity
		to.Text, to.TextColor3 = from.Text .. (if titles[model.Name] then ", " .. titles[model.Name] .. " only" else ""), from.TextColor3
		robotModels[model.Name .. ":" .. rarity] = copy
	end
end

-- A copy of a robot, as big as its event and tier make it. RobotLooks adds the rest of its look.
local function copyRobot(robotId, trait)
	local robot = robotModels[robotId]:Clone()
	local times = Traits.growth(Config, trait, heightOf(robot))
	if times > 1 then
		robot:ScaleTo(robot:GetScale() * times)
		robot:SetAttribute("Scale", robot:GetAttribute("Scale") * times)
		robot:SetAttribute("Radius", robot:GetAttribute("Radius") * times)
	end
	local info = Traits.get(Config, trait)
	if info then
		robot:SetAttribute("Trait", trait)
		robot.NameTag.StudsOffsetWorldSpace *= times * (if info.tier > 2 then 1.25 else 1.1) -- above what grows on it
	end
	return robot
end

-- A core of this rarity. size and look: of an egg (Eggs); a core from an event has a trait instead. CoreEffects shows the look.
local function copyCore(rarity, size, trait, look)
	local core = coreModels[rarity]:Clone()
	local info = Traits.get(Config, trait)
	local _, box = core:GetBoundingBox()
	core:ScaleTo(core:GetScale() * (if info then info.size else Config.Eggs[size or 2].height / box.Y))
	core:SetAttribute("Trait", trait)
	core:SetAttribute("Egg", if info then nil else true)
	core:SetAttribute("Shape", if info then nil else Eggs.shape(Config, rarity, look))
	core.NameTag:Destroy()
	return core
end

-- Puts the bottom of a core on this place, however its pivot lies
local function standOn(core, place)
	local box, size = core:GetBoundingBox()
	core:PivotTo(place * CFrame.new(0, size.Y / 2, 0) * box:ToObjectSpace(core:GetPivot()))
end

local lands, landIds = {}, {}
for _, land in workspace.Lands:GetChildren() do
	local id = land:GetAttribute("LandId")
	lands[id] = land
	table.insert(landIds, id)
end
table.sort(landIds)

local session = Session.new(Config, robotsByRarity, landIds, Traits, eventRobots)

local function isNear(player, position)
	local root = player.Character and player.Character.PrimaryPart
	return root ~= nil and (root.Position - position).Magnitude <= REACH
end

-- "Midas Goldoink"
local function titleOf(robotId, trait)
	local info = Traits.get(Config, trait)
	return (if info then info.name .. " " else "") .. labels(robotModels[robotId]).name.Text
end

-- What players see before it hatches: "Scrap core", "Golden Scrap core"
local function coreTitle(robotId, trait)
	local info = Traits.get(Config, trait)
	local rarity = session:rarityOfRobot(robotId)
	return (if info then info.name .. " " else "") .. labels(robotModels[robotsByRarity[rarity][1]]).rarity.Text .. " core"
end

local frames = {} -- land id -> middle of its floor, looking at the entrance

local function publish(player)
	if not session.players[player] then
		return -- already left
	end
	local landId = session:landOf(player)
	player:SetAttribute("LandFrame", landId and frames[landId])
	player:SetAttribute("LandId", landId)
	player:SetAttribute("Carrying", session:carrying(player))
	player:SetAttribute("Money", session:money(player))
	player:SetAttribute("Income", session:incomeOf(player))
	player:SetAttribute("Speed", session:speedOf(player))
	player:SetAttribute("SpeedPrice", session:speedPrice(player))
	local cores = {} -- for the card on the screen: the cores themselves may be too far away to see
	for slot = 1, if landId then session:spacesOf(player) else 0 do
		local hatch = session:hatchingAt(landId, slot)
		if hatch then
			table.insert(cores, { title = coreTitle(session:robotAt(landId, slot), session:traitAt(landId, slot)), at = hatch.at, ready = hatch.ready == true })
		end
	end
	player:SetAttribute("Cores", HttpService:JSONEncode(cores))
	local stats = player:FindFirstChild("leaderstats")
	if stats then
		stats.Money.Value = math.min(math.floor(session:money(player)), 9e18) -- the most an IntValue can hold
	end
end

local function addPrompt(parent, tag, object, action, hold, distance)
	local prompt = Instance.new("ProximityPrompt")
	prompt.ObjectText = object
	prompt.ActionText = action
	prompt.HoldDuration = hold
	prompt.MaxActivationDistance = distance
	prompt.RequiresLineOfSight = false
	prompt.Parent = parent
	CollectionService:AddTag(prompt, tag)
	return prompt
end

-- Day and night. NightView shows the light, the wall and the countdown on every player's own device.

local function dayTime()
	return workspace:GetServerTimeNow() + (Shared:GetAttribute("DayShift") or 0) -- the shift is from the admin panel
end

local function isNight()
	return DayClock.at(Config, dayTime()).night
end

-- Nests: the guard that sleeps beside the eggs, and chases whoever takes one.

local road = workspace.Road
local HOME_Z = road.Base.Position.Z - road.Base.Size.Z / 2
local modelPace = 1 -- set in the admin panel: 2 is twice as fast, 0 is no chase
local chasing = Instance.new("Folder")
chasing.Name = "Chasing"
chasing.Parent = workspace

local function floatingText(size, distance, lines)
	local gui = Instance.new("BillboardGui")
	gui.Name = "Gui"
	gui.Size = size
	gui.MaxDistance = distance
	for i, text in lines do
		local label = Instance.new("TextLabel")
		label.Name = "Line" .. i
		label.Size = UDim2.fromScale(1, 1 / #lines)
		label.Position = UDim2.fromScale(0, (i - 1) / #lines)
		label.BackgroundTransparency = 1
		label.TextScaled = true
		label.Font = Enum.Font.GothamBold
		label.TextColor3 = Color3.new(1, 1, 1)
		label.TextStrokeTransparency = 0.3
		label.Text = text
		label.Parent = gui
	end
	return gui
end

local renderLand, needs

local nests = {} -- every nest on the road: { guard, model, bed, biome, center, radius, single, robbed }
local nestOf = {} -- biome -> its own nest
local chasedBy = {} -- player -> the nest whose guard is after them
local makeGuard, applySpeed -- below: write them there as "function makeGuard(...)", without "local"

local function stopChase(player)
	local nest = chasedBy[player]
	if nest then
		chasedBy[player] = nil
		player:SetAttribute("Chased", nil)
		nest.guard:leave(player)
	end
end

-- A nest for one event core disappears with its guard
local function removeNest(nest)
	nests[nest] = nil
	if nest.guard.thief then
		stopChase(nest.guard.thief)
	end
	nest.model:Destroy()
end

-- Somebody took an egg from this nest. The guard chases one thief at a time (Guard).
local function startChase(player, nest)
	if modelPace == 0 then
		return
	end
	local chased, letGo = nest.guard:steal(player, session:carrySpeedOf(player), modelPace)
	if letGo then
		chasedBy[letGo] = nil
		letGo:SetAttribute("Chased", nil)
		notify:FireClient(letGo, "The guard turned around!")
	end
	if chased then
		chasedBy[player] = nest
		nest.model:SetAttribute("Sleeping", false) -- it gets up while it waits
		nest.model:SetAttribute("Moving", false)
		nest.model:SetAttribute("ChaseSpeed", 0) -- it stands still for a moment, also when it turns around
	else
		notify:FireClient(player, "The guard is busy. Run!")
	end
end

-- Carrying

local spawnCore, events
local arena -- where the event is: { at, radius, sign, starts }. Nothing of it shows but its cores and a countdown
local taken = {} -- player -> where their core came from: { biome, spot, robotId, trait, plan, slot, token, size, look }
local slots = CoreSlots.new(Config, Eggs.pick, function()
	return random:NextNumber()
end)

local function stopCarrying(player)
	stopChase(player)
	session:drop(player)
	local held = player.Character and player.Character:FindFirstChild("HeldCore")
	if held then
		held:Destroy()
	end
	applySpeed(player)
end

-- The core goes back to where it was found
local function loseCore(player)
	stopCarrying(player)
	local from = taken[player]
	if from then
		taken[player] = nil
		local back
		if from.slot then
			back = slots:giveBack(from.biome, from.slot, from.token)
		else -- a core from an event only goes back while that event runs
			back = not from.trait or (from.plan and events:open() == from.plan)
		end
		if back then
			spawnCore(from.biome, from.spot, from.robotId, from.trait, from.slot, from.size, from.look)
		end
	end
end

local function holdCore(player, rarity, trait, size, look)
	local root = player.Character.PrimaryPart
	local core = copyCore(rarity, size, trait, look)
	core.Name = "HeldCore"
	local info = Traits.get(Config, trait)
	if info then
		core:ScaleTo(core:GetScale() * math.min(info.size, 1.25) / info.size) -- the player must see where they run
		core:PivotTo(root.CFrame * CFrame.new(0, 3.2, 0))
	else
		standOn(core, root.CFrame * CFrame.new(0, 1.2, 0))
	end
	for _, part in core:GetDescendants() do
		if part:IsA("BasePart") then
			part.Massless = true
			local weld = Instance.new("WeldConstraint")
			weld.Part0, weld.Part1 = root, part
			weld.Parent = part
			part.Anchored = false
		end
	end
	core.Parent = player.Character
end

-- Cores on the road

local cores = Instance.new("Folder")
cores.Name = "Cores"
cores.Parent = workspace

-- What lies on the road: core -> { biome, spot, robotId, rarity, trait, slot, size, nest }
local onRoad = {}

local function nameOf(robotId)
	return labels(robotModels[robotId]).name.Text
end

-- The robot a new core holds. Not one that already stands in this biome, if there is another choice.
local function newRobot(rarity, trait, biome)
	local robotId
	for _ = 1, 8 do
		robotId = session:chooseRobot(rarity, trait, random:NextNumber(), random:NextNumber(), biome)
		local known = false
		for _, info in onRoad do
			known = known or info.biome == biome and info.robotId == robotId
		end
		if not known then
			break
		end
	end
	return robotId
end

-- A free place beside the road. near, far: studs from the middle of the biome, towards home and away from it.
-- Cores on the same side keep apart, so their guards have room.
local function roadside(biome, near, far, apart)
	local floor = road[biome]
	local top = floor.Position + Vector3.yAxis * (floor.Size.Y / 2 + HOVER)
	local best, most
	for _ = 1, 30 do
		local side = if random:NextNumber() < 0.5 then -1 else 1
		local spot = top + Vector3.new(side * random:NextNumber(Config.RoadSide[1], Config.RoadSide[2]), 0, random:NextNumber(far, near))
		local free = math.huge
		for _, info in onRoad do
			if info.biome == biome and (info.spot.X > floor.Position.X) == (side > 0) then
				free = math.min(free, math.abs(info.spot.Z - spot.Z))
			end
		end
		local nest = nestOf[biome]
		if (nest.center.X > floor.Position.X) == (side > 0) then
			free = math.min(free, math.abs(nest.center.Z - spot.Z) - nest.radius - 8)
		end
		if free >= apart then
			return spot
		end
		if not most or free > most then
			best, most = spot, free
		end
	end
	return best -- crowded: the most free place it found
end

-- The guard that sleeps in a nest: one of the rarest robots of its biome. feet: on the ground.
function makeGuard(biome, feet, single)
	local list = Config.Biomes[biome]
	local model = copyRobot(session:chooseRobot(list[#list][1], nil, random:NextNumber(), nil, biome))
	local bed = CFrame.lookAt(feet, Vector3.new(road[biome].Position.X, feet.Y, feet.Z))
	model.Name = "Guard"
	model:SetAttribute("Home", bed)
	model:SetAttribute("Moving", false)
	model:SetAttribute("Sleeping", true)
	model:PivotTo(bed)
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") then
			part.CanCollide = false -- players run past and through it
		end
	end
	model.NameTag:Destroy() -- players would think this robot is in the eggs
	CollectionService:AddTag(model, "Robot")
	model.Parent = chasing
	local nest = {
		guard = Guard.new(Config, biome, feet, HOME_Z), model = model, bed = bed, biome = biome,
		center = feet, radius = model:GetAttribute("Radius"), single = single,
	}
	nests[nest] = true
	return nest
end

-- Every biome has one nest, in the middle of its length and always on the same side of the road
for biome in Config.Biomes do
	local floor = road[biome]
	local side = if random:NextNumber() < 0.5 then -1 else 1
	nestOf[biome] = makeGuard(biome, floor.Position + Vector3.new(side * 26, floor.Size.Y / 2, 0))
end

local function nestSpot(biome, slot)
	local nest = nestOf[biome]
	local at = Eggs.spot(Config, nest.radius, slot)
	local side = math.sign(road[biome].Position.X - nest.center.X)
	return nest.center + Vector3.new(side * at.X, 0, at.Y)
end

-- An event core and its guard disappear together
local function removeCore(core)
	local nest = onRoad[core].nest
	onRoad[core] = nil
	core:Destroy()
	if nest.single then
		removeNest(nest)
	end
end

-- trait: from an event. slot: its place in CoreSlots. Event and admin cores have none, so they
-- are not replaced. size: of an egg. look: of an egg that comes back, a new one gets one by chance. spot: on the ground for an egg, HOVER above it for a core from an event.
function spawnCore(biome, spot, robotId, trait, slot, size, look)
	local rarity = session:rarityOfRobot(robotId)
	if not trait then
		look = look or Eggs.look(Config, rarity, random:NextNumber() * 0.999999) -- NextNumber can be 1
	end
	local core = copyCore(rarity, size, trait, look)
	local turned = CFrame.new(spot) * CFrame.Angles(0, random:NextNumber(0, 2 * math.pi), 0)
	if trait then
		core:PivotTo(turned)
	else
		standOn(core, turned)
	end
	local nest = if slot then nestOf[biome] else nil
	if not nest then -- its own guard, on the far side, so the way home is open. The pieces of an event core reach 8 studs.
		local apart = math.max(nestOf[biome].radius + 9, 12)
		nest = makeGuard(biome, spot - Vector3.new(0, if trait then HOVER else 0, apart), true)
	end

	local handle = Instance.new("Part")
	handle.Name = "Handle"
	handle.Size = Vector3.one
	handle.CFrame = core:GetPivot() + Vector3.yAxis * 1.5
	handle.Transparency, handle.Anchored, handle.CanCollide = 1, true, false
	handle.Parent = core
	local prompt = addPrompt(handle, "CorePrompt", coreTitle(robotId, trait), "Grab", 0.4, 12)

	local gone = false
	prompt.Triggered:Connect(function(player)
		local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
		if gone or not humanoid or humanoid.Health <= 0 or not isNear(player, handle.Position) then
			return
		end
		if isNight() then
			return -- the road is closed
		end
		if trait and arena and os.time() < arena.starts then
			notify:FireClient(player, "Opens in " .. Hatch.words(arena.starts - os.time()))
			return
		end
		if not session:grab(player, robotId, trait, size) then
			return
		end
		gone = true
		onRoad[core] = nil
		taken[player] = {
			biome = biome, spot = spot, robotId = robotId, trait = trait, plan = events:open(),
			slot = slot, token = slot and slots:take(biome, slot), size = size, look = look,
		}
		holdCore(player, rarity, trait, size, look)
		applySpeed(player)
		if not session:freeSpace(player) then
			notify:FireClient(player, "Your plot is full!")
		end
		nest.robbed = true
		startChase(player, nest)
		publish(player)
		core:Destroy()
	end)
	core.Parent = cores
	onRoad[core] = { biome = biome, spot = spot, robotId = robotId, rarity = rarity, trait = trait, slot = slot, size = size, nest = nest }
	if slot then
		task.delay(Config.CoreStaySeconds * random:NextNumber(0.8, 1.2), function()
			while onRoad[core] do
				local near = false
				for _, player in Players:GetPlayers() do
					local root = player.Character and player.Character.PrimaryPart
					near = near or root ~= nil and (root.Position - spot).Magnitude < 60
				end
				if not near then
					gone = true
					removeCore(core)
					slots:renew(biome, slot, os.clock())
					return
				end
				task.wait(5)
			end
		end)
	end
end

-- Lands: the robots that walk around and the cores that hatch

for landId, land in lands do
	local floor = land.Floor
	local middle = floor.Position + Vector3.yAxis * floor.Size.Y / 2
	frames[landId] = CFrame.lookAt(middle, middle + Vector3.new(-math.sign(middle.X), 0, 0))
end

local function stars(level)
	return string.rep("★", level)
end

-- The player can't pay this: says how much more it takes
function needs(player, price)
	notify:FireClient(player, "You need " .. short(math.ceil(price - session:money(player))) .. " more")
end

-- Adds the robot, or changes only its text if it is already there. A new robot without a
-- place walks: every player's device moves it (RobotRoam), starting at "from" or anywhere.
local function showRobot(land, name, robotId, level, line, place, from, trait)
	local robot = land.Robots:FindFirstChild(name)
	if robot and (robot:GetAttribute("RobotId") ~= robotId or robot:GetAttribute("Trait") ~= trait) then
		robot:Destroy()
		robot = nil
	end
	local isNew = not robot
	robot = robot or copyRobot(robotId, trait)
	robot:SetAttribute("Level", level)
	local info = Traits.get(Config, trait)
	labels(robot).name.Text = (if info then info.name .. " " else "") .. nameOf(robotId)
	labels(robot).rarity.Text = labels(robotModels[robotId]).rarity.Text .. "  " .. line .. (if level > 1 then "  " .. stars(level) else "")
	if isNew then
		robot.Name = name
		robot:PivotTo(place or frames[land:GetAttribute("LandId")])
		robot:SetAttribute("Home", place)
		CollectionService:AddTag(robot, "Robot")
		if not place then
			robot:SetAttribute("From", from)
			robot:SetAttribute("LandId", land:GetAttribute("LandId"))
			robot:SetAttribute("LandFrame", frames[land:GetAttribute("LandId")])
			CollectionService:AddTag(robot, "Roams")
		end
		robot.Parent = land.Robots
	end
end

-- Puts a hatching core on the land, or changes only its time if it is already there.
-- Every player's device shows the time and the shaking (Hatching, CoreEffects).
local function showHatching(land, slot, robotId, trait, hatch)
	local core = land.Hatching:FindFirstChild("Core" .. slot)
	if core and (core:GetAttribute("RobotId") ~= robotId or core:GetAttribute("Trait") ~= trait) then
		core:Destroy()
		core = nil
	end
	if core then
		core:SetAttribute("HatchAt", hatch.at)
		core:SetAttribute("Ready", hatch.ready)
		return
	end
	local robot = robotModels[robotId]
	core = copyCore(session:rarityOfRobot(robotId), hatch.size, trait, hatch.look)
	local _, size = core:GetBoundingBox()
	local radius, cores = (size.X + size.Z) / 4, {}
	for _, other in land.Hatching:GetChildren() do
		table.insert(cores, { position = other:GetAttribute("Spot"), radius = other:GetAttribute("Radius") })
	end
	local wanted = Vector2.new(hatch.x or 0, hatch.z or 0)
	local room = robot:GetAttribute("Radius") * Traits.growth(Config, trait, heightOf(robot))
	local spot = Roam.free(Roam.Land, cores, wanted, radius, room) or Vector2.zero
	hatch.x, hatch.z = spot.X, spot.Y
	local text = labels(robotModels[robotsByRarity[session:rarityOfRobot(robotId)][1]]) -- that of an event robot also names its event
	for name, value in {
		LandId = land:GetAttribute("LandId"), Slot = slot, RobotId = robotId, HatchAt = hatch.at, Spot = spot, Radius = radius,
		Title = coreTitle(robotId, trait), Robot = titleOf(robotId, trait), RarityText = text.rarity.Text, RarityColor = text.rarity.TextColor3,
	} do
		core:SetAttribute(name, value)
	end
	core:SetAttribute("Ready", hatch.ready)
	core:SetAttribute("Steps", session:hatchSteps(robotId, trait))
	core:SetAttribute("Odds", session:oddsOf(robotId, trait, hatch.biome))
	core:SetAttribute("Trait", trait)
	core:SetAttribute("Biome", hatch.biome) -- keeps the shape of where it was found
	for _, part in core:GetDescendants() do
		if part:IsA("BasePart") then
			part.Anchored, part.CanCollide = true, false
		end
	end
	core.Name = "Core" .. slot
	local ground = frames[land:GetAttribute("LandId")] * CFrame.new(spot.X, 0, spot.Y)
	if trait then
		core:PivotTo(ground * CFrame.new(0, HOVER, 0))
	else
		standOn(core, ground)
	end
	CollectionService:AddTag(core, "Hatching")
	core.Parent = land.Hatching
end

-- The wooden sign outside each plot, beside the entrance: how many robots fit, and the button to make room for
-- more. Made of plain parts. Only the player of the plot can use it, and not while carrying a core (Hud, Session).
local signs = {} -- land id -> { count, price, prompt }
local function buildSign(land, landId)
	local model = Instance.new("Model")
	model.Name = "UpgradeSign"
	local at = frames[landId] * CFrame.new(46, 0, -107)
	local function wood(size, place, color, material)
		local part = Instance.new("Part")
		part.Size, part.CFrame, part.Color, part.Material = size, at * place, Color3.fromHex(color), material or Enum.Material.Wood
		part.Anchored, part.TopSurface, part.BottomSurface = true, Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
		part.Parent = model
		return part
	end
	for _, x in { -4, 4 } do
		wood(Vector3.new(0.9, 9.4, 0.9), CFrame.new(x, 3.7, 0.5), "6b4426")
		wood(Vector3.new(1.2, 0.4, 1.2), CFrame.new(x, 8.5, 0.5), "54341c")
	end
	for i = 0, 2 do -- three planks, not quite straight
		wood(Vector3.new(10.4 - i % 2 * 0.5, 1.75, 0.5), CFrame.new(0, 3.4 + i * 1.8, -0.15) * CFrame.Angles(0, 0, math.rad(({ 0.8, -0.5, 0.4 })[i + 1])), ({ "a9713f", "b57c48", "a0693a" })[i + 1], Enum.Material.WoodPlanks)
	end
	local face = wood(Vector3.new(9.6, 5.2, 0.1), CFrame.new(0, 5.2, -0.5), "ffffff")
	face.Name, face.Transparency, face.CanCollide = "Face", 1, false
	local gui = Instance.new("SurfaceGui")
	gui.Face, gui.SizingMode, gui.PixelsPerStud, gui.MaxDistance = Enum.NormalId.Front, Enum.SurfaceGuiSizingMode.PixelsPerStud, 50, 250
	gui.LightInfluence = 0.3
	local function line(y, height, color)
		local label = Instance.new("TextLabel")
		label.Position, label.Size, label.BackgroundTransparency = UDim2.fromScale(0.04, y), UDim2.fromScale(0.92, height), 1
		label.Font, label.TextScaled, label.TextColor3 = Enum.Font.FredokaOne, true, Color3.fromHex(color)
		local edge = Instance.new("UIStroke")
		edge.Color, edge.Thickness, edge.Parent = Color3.fromHex("3b2412"), 5, label
		label.Parent = gui
		return label
	end
	local count, price = line(0.06, 0.42, "ffffff"), line(0.53, 0.4, "a5ee8d")
	gui.Parent = face
	local prompt = addPrompt(face, "SpacePrompt", "Your plot", "", 0.5, 16)
	prompt:SetAttribute("LandId", landId)
	model.Parent = land
	signs[landId] = { count = count, price = price, prompt = prompt }
	prompt.Triggered:Connect(function(player)
		if session:landOf(player) ~= landId or session:carrying(player) or not isNear(player, face.Position) then
			return
		end
		local cost = session:spacePrice(player)
		if session:buySpace(player, landId) then
			renderLand(landId)
			publish(player)
			notify:FireClient(player, "Room for " .. session:spacesOf(player) .. " robots!")
		elseif cost then
			needs(player, cost)
		end
	end)
end

-- Shows every robot and hatching core of a land where the session says it is, and updates the buttons.
-- from: space -> where its new robot starts walking. drop: from how many studs up it falls there
function renderLand(landId, from, drop)
	local land, owner = lands[landId], session:ownerOf(landId)
	local shown = {}
	local spaces = if owner then session:spacesOf(owner) else 0
	local used = 0
	for slot = 1, spaces do
		local robotId = session:robotAt(landId, slot)
		local hatch = session:hatchingAt(landId, slot)
		if hatch then
			used += 1
			shown["Core" .. slot] = true
			showHatching(land, slot, robotId, session:traitAt(landId, slot), hatch)
		elseif robotId then
			used += 1
			local name, level, trait = "Robot" .. slot, session:levelAt(landId, slot), session:traitAt(landId, slot)
			local income = Session.strength(Config, robotModels[robotId]:GetAttribute("Rarity"), level)
			shown[name] = true
			showRobot(land, name, robotId, level, "+$" .. short(income * session:bonus(trait)) .. "/s", nil, from and from[slot], trait)
			local robot, price = land.Robots[name], session:levelPrice(owner, landId, slot)
			if drop and from[slot] then
				robot:SetAttribute("Drop", drop)
			end
			robot:SetAttribute("Slot", slot)
			robot:SetAttribute("LevelPriceText", price and short(price))
		end
	end
	for _, folder in { land.Robots, land.Hatching } do
		for _, model in folder:GetChildren() do
			if not shown[model.Name] then
				model:Destroy()
			end
		end
	end

	local sign, price = signs[landId], owner and session:spacePrice(owner)
	sign.count.Text = if owner then "Robots " .. used .. "/" .. spaces else "Free plot"
	sign.price.Text = if price then "Upgrade $" .. short(price) elseif owner then "MAX" else ""
	sign.prompt.ActionText = if price then "Upgrade for $" .. short(price) else ""
	sign.prompt:SetAttribute("Filled", price ~= nil)
end

local function resetLand(landId)
	lands[landId].Sign.Gui.Enabled = false
	renderLand(landId)
end

-- The core a player carries goes on the ground in front of them
local function placeCore(player, landId, slot)
	local robotId, from = session:carrying(player), taken[player]
	local root = player.Character and player.Character.PrimaryPart
	if not robotId or not from or not root then
		return
	end
	local seconds = Config.HatchSeconds[session:rarityOfRobot(robotId)]
	local at = frames[landId]:PointToObjectSpace((root.CFrame * CFrame.new(0, 0, -IN_FRONT)).Position)
	if not session:plug(player, landId, slot, { at = os.time() + seconds, x = at.X, z = at.Z, biome = from.biome, size = from.slot and from.size or nil, look = from.look }) then
		return
	end
	stopCarrying(player)
	if from.slot then
		slots:plugged(from.biome, from.slot, from.token, os.clock())
	end
	taken[player] = nil
	local old = lands[landId].Hatching:FindFirstChild("Core" .. slot)
	if old then
		old:Destroy() -- even if the new core is the same kind, it stands somewhere else
	end
	renderLand(landId)
	publish(player)
	notify:FireClient(player, "Hatches in " .. Hatch.words(seconds))
end

-- Every core that is ready becomes a robot. joining: a player who just came, and hears it in another way.
-- Returns how many of theirs hatched.
local function hatchCores(joining)
	local byPlayer = {}
	for _, done in session:hatchDue(os.time()) do
		byPlayer[done.player] = byPlayer[done.player] or {}
		table.insert(byPlayer[done.player], done)
	end
	for player, list in byPlayer do
		if list[1].land then
			local from = {}
			for _, done in list do
				from[done.slot] = done.hatch.x and done.hatch.z and Vector2.new(done.hatch.x, done.hatch.z) or nil
			end
			renderLand(list[1].land, from)
		end
		if player ~= joining then
			publish(player)
			local name = nameOf(list[1].robot)
			notify:FireClient(player, if #list > 1 then #list .. " cores are done!" elseif list[1].ready then coreTitle(list[1].robot, session:traitAt(list[1].land, list[1].slot)) .. " is ready!" else name .. " hatched!")
		end
	end
	return byPlayer[joining or false] and #byPlayer[joining] or 0
end

-- Sends the player their robots, to choose the one a new robot replaces
local function askWhichRobot(player, landId)
	local list = {}
	for slot = 1, session:spacesOf(player) do
		local robotId = session:robotAt(landId, slot)
		local level = session:levelAt(landId, slot)
		local rarity = robotModels[robotId]:GetAttribute("Rarity")
		local trait = session:traitAt(landId, slot)
		local income = Session.strength(Config, rarity, level) * session:bonus(trait)
		local hatch = session:hatchingAt(landId, slot)
		local rarityText = labels(robotModels[if hatch then robotsByRarity[rarity][1] else robotId]).rarity
		table.insert(list, { slot = slot, robotId = robotId, name = if hatch then coreTitle(robotId, trait) else titleOf(robotId, trait), rarity = rarityText.Text, color = rarityText.TextColor3, level = level, income = income, hatchAt = hatch and hatch.at, ready = hatch and hatch.ready })
	end
	table.sort(list, function(a, b)
		return if a.income == b.income then a.slot < b.slot else a.income < b.income
	end)
	robotAction:FireClient(player, list, Config.HatchSeconds[session:rarityOfRobot(session:carrying(player))])
end

for landId, land in lands do
	local robots = Instance.new("Folder")
	robots.Name = "Robots"
	robots.Parent = land
	local hatching = Instance.new("Folder")
	hatching.Name = "Hatching"
	hatching.Parent = land

	local sign = Instance.new("Part")
	sign.Name = "Sign"
	sign.Size = Vector3.one
	sign.CFrame = frames[landId] * CFrame.new(0, 24, -97)
	sign.Transparency, sign.Anchored, sign.CanCollide, sign.CanQuery = 1, true, false, false
	floatingText(UDim2.fromScale(40, 6), 500, { "" }).Parent = sign
	sign.Parent = land

	buildSign(land, landId)
	resetLand(landId)
end

-- Is the player on this land, or just outside it?
local function isOnLand(player, landId)
	local root = player.Character and player.Character.PrimaryPart
	if not root then
		return false
	end
	local at = frames[landId]:PointToObjectSpace(root.Position)
	return math.abs(at.X) < 115 and math.abs(at.Z) < 115 and math.abs(at.Y) < 60
end

placeAction.OnServerEvent:Connect(function(player)
	local landId = session:landOf(player)
	if not landId or not session:carrying(player) or not isOnLand(player, landId) then
		return
	end
	local slot = session:freeSpace(player)
	if slot then
		placeCore(player, landId, slot)
	else
		askWhichRobot(player, landId)
	end
end)

-- A rare core goes into the sky. Every device shows it (HatchShow) from the attribute OpenAt; the robot comes after that.
openAction.OnServerEvent:Connect(function(player, slot)
	local landId = session:landOf(player)
	local hatch = landId and type(slot) == "number" and session:hatchingAt(landId, slot)
	local core = hatch and hatch.ready and lands[landId].Hatching:FindFirstChild("Core" .. slot)
	if not core or core:GetAttribute("OpenAt") or not isNear(player, core:GetPivot().Position) then
		return
	end
	for _, other in lands[landId].Hatching:GetChildren() do
		if other:GetAttribute("OpenAt") then
			return -- one at a time
		end
	end
	local steps = core:GetAttribute("Steps")
	core:SetAttribute("OpenAt", workspace:GetServerTimeNow())
	task.delay(Hatch.plan(steps).boom, function()
		if session:hatchingAt(landId, slot) ~= hatch or session:landOf(player) ~= landId or not session:openCore(player, landId, slot) then
			return -- replaced, or the player left: then it is still ready in their save
		end
		renderLand(landId, { [slot] = Vector2.new(hatch.x, hatch.z) }, 10 + 2 * steps)
		publish(player)
	end)
end)

-- robotId and level are what the player saw: if the robot changed meanwhile, nothing happens
robotAction.OnServerEvent:Connect(function(player, action, slot, robotId, level)
	local landId = session:landOf(player)
	if not landId or type(slot) ~= "number" or type(robotId) ~= "string" or not isOnLand(player, landId) then
		return
	end
	if session:robotAt(landId, slot) ~= robotId or session:levelAt(landId, slot) ~= level then
		return
	end
	if action == "replace" then
		if not session:freeSpace(player) then
			placeCore(player, landId, slot)
		end
	elseif action == "level" then
		local price, newLevel = session:levelPrice(player, landId, slot), session:levelUp(player, landId, slot)
		if newLevel then
			renderLand(landId)
			publish(player)
			notify:FireClient(player, nameOf(robotId) .. " is level " .. newLevel .. "!")
		elseif price and not session:carrying(player) then
			needs(player, price)
		end
	end
end)

-- Speed shop

function applySpeed(player)
	local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	if humanoid and session.players[player] then
		humanoid.WalkSpeed = session:carrySpeedOf(player)
	end
end

buySpeed.OnServerEvent:Connect(function(player)
	local price = session.players[player] and session:speedPrice(player)
	if session:buySpeed(player) then
		applySpeed(player)
		publish(player)
		notify:FireClient(player, "Speed " .. session:speedOf(player))
	elseif price then
		needs(player, price)
	end
end)

-- Admin panel, for testing. Only for the owner of the game, and for everyone in Studio.
-- The panel is src/client/AdminPanel.client.luau. This side checks every request again.

local admin = Admin.new(Config, session)

local function isAdmin(player)
	return RunService:IsStudio() or game.CreatorType == Enum.CreatorType.User and player.UserId == game.CreatorId
end

-- The biome a place on the road is in, or nil at home
local function biomeAt(position)
	for biome in Config.Biomes do
		local floor = road[biome]
		if math.abs(position.Z - floor.Position.Z) <= floor.Size.Z / 2 then
			return biome
		end
	end
	return nil
end

-- Actions that change the world. To add one: a function here that returns the message to show,
-- or nil if it did nothing, and a button in AdminPanel that sends its name.
-- Actions that only change a player's numbers belong in Admin.luau.
local adminWorld = {}

function adminWorld.models(_player, pace)
	if type(pace) ~= "number" or pace ~= pace then
		return nil
	end
	modelPace = math.clamp(pace, 0, 5)
	Shared:SetAttribute("ModelPace", modelPace) -- the panel shows it
	return if modelPace == 0 then "Guards stay asleep" else "Guards run " .. modelPace .. " times as fast. Starts with the next chase."
end

-- Starts the countdown of an event at a random place.
function adminWorld.event(_player, id)
	if type(id) ~= "string" or not table.find(Config.Events.Small, id) then
		return nil
	end
	events:force(id, os.time())
	return Config.Traits[id].title .. " is coming"
end

-- Makes it day or night on this server, until "real" or until the server stops. Events keep their own time.
function adminWorld.day(_player, which)
	if type(which) ~= "string" then
		return nil
	end
	local chosen = ({
		day = { false, Config.Day.DaySeconds - 1 },
		dusk = { false, Config.Day.WarnSeconds + 5 },
		night = { true, Config.Day.NightSeconds - 1 },
		dawn = { true, 10 },
	})[which]
	if which ~= "real" and not chosen then
		return nil
	end
	Shared:SetAttribute("DayShift", chosen and DayClock.shift(Config, workspace:GetServerTimeNow(), chosen[1], chosen[2]) or nil)
	return if chosen then (if chosen[1] then "Night" else "Day") else "Real time"
end

function adminWorld.go(player, place)
	local landId = session:landOf(player)
	local target
	if place == "Home" and landId then
		target = lands[landId].Sign.Position * Vector3.new(0, 0, 1)
	elseif type(place) == "string" and Config.Biomes[place] then
		local floor = road[place]
		target = floor.Position + Vector3.new(0, 0, floor.Size.Z / 2 - 50)
	end
	if not target or not player.Character then
		return nil
	end
	if place ~= "Home" and isNight() then
		return "The road is closed"
	end
	player.Character:PivotTo(CFrame.new(target * Vector3.new(1, 0, 1) + Vector3.yAxis * 6))
	return if place == "Home" then "Welcome home" else nil -- BiomeName shows the name of a biome
end

function adminWorld.core(player, rarity)
	local root = player.Character and player.Character.PrimaryPart
	if not root or type(rarity) ~= "string" or not coreModels[rarity] or not robotsByRarity[rarity] then
		return nil
	end
	local biome = biomeAt(root.Position)
	if not biome then
		return "Stand on the road first."
	end
	local spot = root.Position + root.CFrame.LookVector * 12
	spawnCore(biome, Vector3.new(spot.X, road[biome].Position.Y + road[biome].Size.Y / 2, spot.Z), newRobot(rarity), nil, nil, 2)
	return "Core summoned"
end

do
	local list = {}
	for id, model in robotModels do
		local text = labels(model)
		if session:rarityOfRobot(id) then
			table.insert(list, { id = id, name = text.name.Text, rarity = model:GetAttribute("Rarity"), color = text.rarity.TextColor3:ToHex() })
		end
	end
	local value = Instance.new("StringValue")
	value.Name, value.Value = "AdminRobots", HttpService:JSONEncode(list)
	value.Parent = Shared
end

adminAction.OnServerEvent:Connect(function(player, action, a, b)
	if not isAdmin(player) or not session.players[player] or type(action) ~= "string" then
		return
	end
	local done, why
	if adminWorld[action] then
		done = adminWorld[action](player, a, b)
	else
		done, why = admin:run(player, action, a, b)
		if done then
			applySpeed(player)
			local landId = session:landOf(player)
			if landId then
				renderLand(landId)
			end
			publish(player)
		end
	end
	if done or why then
		notify:FireClient(player, done or why)
	end
end)

-- Saving. Testing in Studio uses its own saves, apart from the real game.

local AUTOSAVE_SECONDS = 30
local store
do
	local ok, data = pcall(function()
		return DataStoreService:GetDataStore(if RunService:IsStudio() then "PlayersStudio" else "Players")
	end)
	if ok then
		store = Store.new(data, game.JobId ~= "" and game.JobId or "studio", os.time, task.wait)
	end
end

local function keyOf(player)
	return "player_" .. player.UserId
end

local finalSaves = 0 -- still being written; the server must not close before they are done
local function saveAndLeave(player)
	if not store or not session.players[player] then
		return
	end
	local data = session:export(player)
	finalSaves += 1
	task.spawn(function()
		store:save(keyOf(player), data, true)
		finalSaves -= 1
	end)
end

-- Players

-- hatched: how many of their cores hatched while they were away
local function welcome(player, hatched)
	publish(player)
	local landId = session:landOf(player)
	if landId then
		local gui = lands[landId].Sign.Gui
		gui.Line1.Text = player.DisplayName .. "'s land"
		gui.Enabled = true
		renderLand(landId)
		if hatched and hatched > 0 then
			notify:FireClient(player, (if hatched == 1 then "A core is" else hatched .. " cores are") .. " done!")
		else
			notify:FireClient(player, if isNight() then "The road opens soon" else "Grab a core on the road!")
		end
	else
		notify:FireClient(player, "Every land is taken. Please wait.")
	end
end

local function onPlayer(player)
	local stats = Instance.new("Folder")
	stats.Name = "leaderstats"
	local money = Instance.new("IntValue")
	money.Name = "Money"
	money.Parent = stats
	stats.Parent = player

	local function onCharacter(character)
		local humanoid = character:WaitForChild("Humanoid")
		applySpeed(player)
		-- Resetting or falling loses the core
		humanoid.Died:Connect(function()
			loseCore(player)
			publish(player)
		end)
	end
	player.CharacterAdded:Connect(onCharacter)
	player.CharacterRemoving:Connect(function()
		if session:carrying(player) then
			loseCore(player)
			publish(player)
		end
	end)
	if player.Character then
		task.spawn(onCharacter, player.Character)
	end

	local loaded, saved = false, nil
	if store then
		loaded, saved = store:load(keyOf(player))
	end
	if player.Parent ~= Players then
		if loaded then
			store:save(keyOf(player), nil, true) -- left while loading
		end
		return
	end
	session:addPlayer(player, saved, os.time())
	local hatched = hatchCores(player)
	player:SetAttribute("Admin", isAdmin(player)) -- shows the panel
	applySpeed(player)
	welcome(player, hatched)
	if not loaded then
		notify:FireClient(player, "Saving isn't working. Progress won't be kept.")
	end
end

Players.PlayerAdded:Connect(onPlayer)
for _, player in Players:GetPlayers() do
	task.spawn(onPlayer, player)
end
Players.PlayerRemoving:Connect(function(player)
	loseCore(player)
	saveAndLeave(player)
	local landId, nextPlayer = session:removePlayer(player)
	if landId then
		resetLand(landId)
	end
	if nextPlayer then
		welcome(nextPlayer)
	end
end)

-- When the server closes, save everyone who is still here and wait until it's done
game:BindToClose(function()
	for player in table.clone(session.players) do
		saveAndLeave(player)
	end
	while finalSaves > 0 do
		task.wait()
	end
end)

task.spawn(function()
	while task.wait(AUTOSAVE_SECONDS) do
		for player in table.clone(session.players) do
			if store and session.players[player] then
				task.spawn(store.save, store, keyOf(player), session:export(player), false)
			end
		end
	end
end)

-- Puts new cores on the road when it is time
local function fillSlots()
	local now = os.clock()
	for player, from in taken do
		local root = player.Character and player.Character.PrimaryPart
		if from.slot and root and root.Position.Z >= HOME_Z then
			slots:home(from.biome, from.slot, from.token, now)
		end
	end
	for _, new in slots:step(now) do
		spawnCore(new.biome, nestSpot(new.biome, new.slot), newRobot(new.rarity, nil, new.biome), nil, new.slot, new.size)
	end
end
fillSlots()
task.spawn(function()
	while task.wait(1) do
		fillSlots()
	end
end)

-- Nightfall: everybody on the road goes to their own land. An egg that isn't home yet goes back to its nest.
local sentHome = setmetatable({}, { __mode = "k" }) -- player -> when
local function sendHome(player, everyone)
	if os.clock() - (sentHome[player] or -math.huge) < 1.5 then
		return -- on a slow connection the old place can still come in for a moment
	end
	local character = player.Character
	local root, humanoid = character and character.PrimaryPart, character and character:FindFirstChildOfClass("Humanoid")
	if not root or not humanoid or humanoid.Health <= 0 or not session.players[player] then
		return
	end
	local carrying = session:carrying(player) ~= nil
	if not DayClock.leaves(root.Position, HOME_Z, carrying or everyone) then
		return
	end
	sentHome[player] = os.clock()
	local lost = carrying and root.Position.Z < HOME_Z
	if lost then
		loseCore(player)
		publish(player)
	end
	local landId = session:landOf(player)
	local place = if landId then frames[landId] * CFrame.new(0, 5, -85) else workspace.SpawnLocation.CFrame + Vector3.yAxis * 5
	task.spawn(pcall, player.RequestStreamAroundAsync, player, place.Position)
	character:PivotTo(place)
	root.AssemblyLinearVelocity = Vector3.zero
	notify:FireClient(player, if lost then "Too late! The egg is gone" else "The road is closed")
end

local wasNight, warned
local function watchDay()
	local now = dayTime()
	local phase = DayClock.at(Config, now)
	if wasNight ~= nil and phase.night ~= wasNight then
		notify:FireAllClients(if phase.night then "It's night!" else "The road is open!")
	end
	wasNight = phase.night
	local soon = not phase.night and phase.ends - now <= Config.Day.WarnSeconds
	if soon and not warned then
		notify:FireAllClients("Night is coming!")
	end
	warned = soon
	if phase.night then
		for _, player in Players:GetPlayers() do
			sendHome(player, DayClock.last(Config, now))
		end
	end
end
task.spawn(function()
	while task.wait(0.25) do
		local ok, problem = pcall(watchDay)
		if not ok then
			warn("Day and night: " .. tostring(problem))
		end
	end
end)

-- Events

local function clockText(seconds)
	seconds = math.max(0, seconds)
	return string.format("%d:%02d", seconds // 60, seconds % 60)
end

-- The middle of the stretch of road where an event's cores lie, on both sides
local function arenaSpot(biome)
	local floor = road[biome]
	local half = floor.Size.Z / 2
	return floor.Position + Vector3.new(0, floor.Size.Y / 2, random:NextNumber(90 - half, half - 75))
end

local function eventSpot(biome)
	local middle = arena.at.Z - road[biome].Position.Z
	return roadside(biome, middle + 60, middle - 60, math.max(26, 2 * nestOf[biome].radius + 12))
end

events = Events.new(Config, EventClock, Traits, {
	prepare = function(plan)
		local title = Config.Traits[plan.id].title
		local sign = Instance.new("Part")
		sign.Name, sign.Size, sign.Transparency = "EventSign", Vector3.one, 1
		sign.Anchored, sign.CanCollide, sign.CanTouch, sign.CanQuery = true, false, false, false
		local at = arenaSpot(plan.biome)
		sign.Position = at + Vector3.yAxis * 18
		floatingText(UDim2.fromScale(30, 9), 400, { title, "" }).Parent = sign
		sign.Parent = workspace
		arena = { at = at, sign = sign, starts = plan.starts }
		notify:FireAllClients(title .. " in the " .. plan.biome .. "!")
	end,
	open = function(plan)
		arena.sign.Gui.Enabled = false
		notify:FireAllClients("The cores are open!")
	end,
	count = function()
		local lying = 0
		for _, info in onRoad do -- not the ones an admin put somewhere to look at
			lying += if info.trait and math.abs(info.spot.Z - arena.at.Z) <= 65 then 1 else 0
		end
		return lying
	end,
	drop = function(biome, trait, rarer)
		local rarity = Session.pickCore(Config, biome, random:NextNumber(), rarer)
		spawnCore(biome, eventSpot(biome), newRobot(rarity, trait, biome), trait)
		local info = Traits.get(Config, trait)
		if info.tier == 4 then -- rare, so everyone hears about it
			notify:FireAllClients(info.name .. " core in the " .. biome .. "!")
		end
	end,
	finish = function()
		for core, info in table.clone(onRoad) do
			if info.trait then
				removeCore(core)
			end
		end
		arena.sign:Destroy()
		arena = nil
	end,
	show = function(plan, after, now)
		Shared:SetAttribute("EventId", plan and plan.id)
		Shared:SetAttribute("EventBiome", plan and plan.biome)
		Shared:SetAttribute("EventStarts", plan and plan.starts)
		Shared:SetAttribute("EventEnds", plan and plan.ends)
		Shared:SetAttribute("NextId", after.id)
		Shared:SetAttribute("NextStarts", after.starts)
		if plan then
			arena.sign.Gui.Line2.Text = "Opens in " .. clockText(plan.starts - now)
		end
	end,
}, function()
	return random:NextNumber()
end)

RunService.Heartbeat:Connect(function(dt)
	for nest in table.clone(nests) do
		local guard = nest.guard
		local thief = guard.thief
		local root = thief and thief.Character and thief.Character.PrimaryPart
		local before = guard.position
		local event = guard:step(dt, root and root.Position)
		if event == "safe" then
			stopChase(thief)
			notify:FireClient(thief, "Safe!")
		elseif event == "caught" then
			loseCore(thief)
			publish(thief)
			notify:FireClient(thief, "Caught! Try again")
		end
		if nest.single and nest.robbed and guard.thief == nil then
			removeNest(nest) -- its only core is gone, or back with a new guard. Also when the guard never ran.
		elseif event == "asleep" then
			nest.model:SetAttribute("Style", nil)
			nest.model:SetAttribute("Moving", false)
			nest.model:SetAttribute("Home", nest.bed)
			nest.model:SetAttribute("Sleeping", true)
		elseif guard.state == "chasing" or guard.state == "returning" then
			nest.model:SetAttribute("Moving", true)
			nest.model:SetAttribute("Style", "chase")
			nest.model:SetAttribute("ChaseSpeed", guard.speed)
			if thief and guard.thief == thief and not thief:GetAttribute("Chased") then
				thief:SetAttribute("Chased", true) -- the screen says to run home
			end
			local look = (guard.position - before) * Vector3.new(1, 0, 1)
			if look.Magnitude > 0.01 then
				nest.model:SetAttribute("Home", CFrame.lookAt(guard.position, guard.position + look))
			end
		end
	end
end)

while true do
	task.wait(1)
	local ok, problem = pcall(events.step, events, os.time())
	if not ok then
		warn("Events: " .. tostring(problem)) -- the game goes on without events
	end
	hatchCores()
	session:tick()
	for _, player in Players:GetPlayers() do
		if session.players[player] then
			publish(player)
		end
	end
end
