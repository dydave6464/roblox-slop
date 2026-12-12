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
local Chase = require(script.Parent:WaitForChild("Chase"))
local Store = require(script.Parent:WaitForChild("Store"))
local Admin = require(script.Parent:WaitForChild("Admin"))
local Roam = require(Shared:WaitForChild("Roam"))

local REACH = 30 -- studs; a little more than the buttons allow, to forgive lag
local HOVER = 2 -- how high cores float above the road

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
		local _, size = model:GetBoundingBox()
		robotModels[id]:SetAttribute("Radius", (size.X + size.Z) / 4)
		model:SetAttribute("Home", model:GetPivot())
		CollectionService:AddTag(model, "Robot") -- RobotMotion moves everything with this tag
		robotsByRarity[rarity] = robotsByRarity[rarity] or {}
		table.insert(robotsByRarity[rarity], id)
	end
end

local lands, landIds = {}, {}
for _, land in workspace.Lands:GetChildren() do
	local id = land:GetAttribute("LandId")
	lands[id] = land
	table.insert(landIds, id)
end
table.sort(landIds)

local session = Session.new(Config, robotsByRarity, landIds)

local function isNear(player, position)
	local root = player.Character and player.Character.PrimaryPart
	return root ~= nil and (root.Position - position).Magnitude <= REACH
end

local function publish(player)
	if not session.players[player] then
		return -- already left
	end
	player:SetAttribute("LandId", session:landOf(player))
	player:SetAttribute("Carrying", session:carrying(player))
	player:SetAttribute("Money", session:money(player))
	player:SetAttribute("Income", session:incomeOf(player))
	player:SetAttribute("Power", session:powerOf(player))
	player:SetAttribute("Speed", session:speedOf(player))
	player:SetAttribute("SpeedPrice", session:speedPrice(player))
	player:SetAttribute("SpacePrice", session:spacePrice(player))
	local stats = player:FindFirstChild("leaderstats")
	if stats then
		stats.Money.Value = session:money(player)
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

-- Guards. One sleeps at the far end of each biome. Each thief gets their own chaser.

local road = workspace.Road
local HOME_Z = road.Base.Position.Z - road.Base.Size.Z / 2
local guards = Instance.new("Folder")
guards.Name = "Guards"
guards.Parent = workspace
local guardPace = 1 -- set in the admin panel: 2 is twice as fast, 0 is no guards
local sleepers, chasers = {}, {} -- biome -> model, player -> { chase, model, biome, awake }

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

-- GuardMotion plays the movement that fits the state: "sleep", "chase", "fight" or "down"
local function setGuard(model, state)
	model:SetAttribute("State", state)
	local eyes, awake = model[model:GetAttribute("Eyes")], state == "chase" or state == "fight"
	eyes.Color = Color3.fromHex(if awake then "ff3527" else "4a1d1c")
	eyes.Material = if awake then Enum.Material.Neon else Enum.Material.SmoothPlastic
end

-- A sleeping guard. Its root is an invisible part in the middle of its body.
local function makeGuard(biome)
	local model = ServerStorage.GuardModels[biome]:Clone()
	model.Name = biome .. "Guard"
	model.ModelStreamingMode = Enum.ModelStreamingMode.Persistent -- players move its parts, the server only its root
	local power = Config.GuardPower[biome]
	local gui = floatingText(UDim2.fromScale(26, 8), 450, { model:GetAttribute("Title"), "Power " .. power })
	gui.StudsOffsetWorldSpace = Vector3.new(0, Config.GuardHeights[biome] - model:GetAttribute("RootHeight") + 6, 0)
	gui.Parent = model.PrimaryPart
	gui:SetAttribute("Power", power)
	CollectionService:AddTag(gui, "GuardLabel") -- Hud colours it: green if your team can win
	setGuard(model, "sleep")
	CollectionService:AddTag(model, "Guard")
	return model
end

local function guardHome(biome)
	local floor = road[biome]
	return floor.Position + Vector3.new(0, floor.Size.Y / 2, -floor.Size.Z / 2)
end
local function guardHeight(biome)
	return Vector3.yAxis * ServerStorage.GuardModels[biome]:GetAttribute("RootHeight")
end

for biome in Config.Biomes do
	local guard = makeGuard(biome)
	local home = guardHome(biome) + guardHeight(biome)
	guard:PivotTo(CFrame.lookAt(home, home + Vector3.zAxis))
	guard.Parent = guards
	sleepers[biome] = guard
end

local function showSleeper(biome)
	local busy = false
	for _, c in chasers do
		busy = busy or c.biome == biome
	end
	sleepers[biome].Parent = if busy then nil else guards
end

local renderLand

-- The team's robots jump between the guard and the player; their places at home stay empty meanwhile
local function showFight(player, c)
	local landId = session:landOf(player)
	local guard = CFrame.new(c.chase.position) * c.face
	c.fighters = Instance.new("Folder")
	c.fighters.Name = "Fighters"
	local apart = 20
	for _, robotId in session.teams[landId] do
		apart = math.max(apart, 2 * robotModels[robotId]:GetAttribute("Radius") + 2)
	end
	for spot, robotId in session.teams[landId] do
		local robot = robotModels[robotId]:Clone()
		robot:PivotTo(guard * CFrame.new((spot - 2) * apart, 0, -24) * CFrame.Angles(0, math.pi, 0))
		robot:SetAttribute("Home", robot:GetPivot())
		robot:SetAttribute("Style", "fight")
		CollectionService:AddTag(robot, "Robot")
		robot.Parent = c.fighters
	end
	c.fighters.Parent = workspace
	renderLand(landId, true)
end

local function endFight(player, c)
	if c.fighters then
		c.fighters:Destroy()
		c.fighters = nil
		local landId = session:landOf(player)
		if landId then
			renderLand(landId)
		end
	end
end

local function stopChase(player)
	local c = chasers[player]
	if c then
		chasers[player] = nil
		endFight(player, c)
		c.model:Destroy()
		showSleeper(c.biome)
	end
end

local function startChase(player, biome)
	stopChase(player)
	if guardPace == 0 then
		return
	end
	local model = makeGuard(biome)
	model:PivotTo(sleepers[biome]:GetPivot())
	local root = model.PrimaryPart
	root.Anchored = false
	-- The server decides where the guard is. These two make the movement look smooth.
	local attachment = Instance.new("Attachment")
	attachment.Parent = root
	local position = Instance.new("AlignPosition")
	position.Mode = Enum.PositionAlignmentMode.OneAttachment
	position.Attachment0, position.RigidityEnabled, position.Position = attachment, true, root.Position
	position.Parent = root
	local turn = Instance.new("AlignOrientation")
	turn.Mode = Enum.OrientationAlignmentMode.OneAttachment
	turn.Attachment0, turn.RigidityEnabled, turn.CFrame = attachment, true, root.CFrame.Rotation
	turn.Parent = root
	model.Parent = guards
	root:SetNetworkOwner(nil)
	chasers[player] = {
		chase = Chase.new(Config, biome, guardHome(biome), HOME_Z, session:powerOf(player), session:speedOf(player)),
		model = model,
		biome = biome,
		awake = false,
		face = CFrame.Angles(0, math.pi, 0), -- which way the guard looks
		position = position,
		turn = turn,
	}
	chasers[player].chase.speed *= guardPace
	showSleeper(biome)
end

-- Carrying

local spawnCore
local taken = {} -- player -> where their core came from: { biome, spot, rarity }

local function stopCarrying(player)
	stopChase(player)
	session:drop(player)
	local held = player.Character and player.Character:FindFirstChild("HeldCore")
	if held then
		held:Destroy()
	end
end

-- The core goes back to where it was found
local function loseCore(player)
	stopCarrying(player)
	local from = taken[player]
	if from then
		taken[player] = nil
		spawnCore(from.biome, from.spot, from.rarity)
	end
end

local function holdCore(player, rarity)
	local root = player.Character.PrimaryPart
	local core = coreModels[rarity]:Clone()
	core.Name = "HeldCore"
	core.NameTag:Destroy() -- it would cover the money display
	core:PivotTo(root.CFrame * CFrame.new(0, 3.2, 0))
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

local function freeSpot(floor)
	local x, z = floor.Size.X / 2 - 8, floor.Size.Z / 2 - 12
	local spot
	for _ = 1, 20 do
		spot = floor.Position + Vector3.new(random:NextNumber(-x, x), floor.Size.Y / 2 + HOVER, random:NextNumber(-z, z))
		local clear = true
		for _, other in cores:GetChildren() do
			if (other:GetPivot().Position - spot).Magnitude < 25 then
				clear = false
				break
			end
		end
		if clear then
			break
		end
	end
	return spot
end

-- Without a spot and rarity, it makes a new random core
local onRoad = {} -- core -> { biome, spot, rarity }
function spawnCore(biome, spot, rarity)
	rarity = rarity or Session.pickCore(Config, biome, random:NextNumber())
	spot = spot or freeSpot(road[biome])
	local core = coreModels[rarity]:Clone()
	core:PivotTo(CFrame.new(spot) * CFrame.Angles(0, random:NextNumber(0, 2 * math.pi), 0))

	local handle = Instance.new("Part")
	handle.Name = "Handle"
	handle.Size = Vector3.one
	handle.CFrame = core:GetPivot() + Vector3.yAxis * 1.5
	handle.Transparency, handle.Anchored, handle.CanCollide = 1, true, false
	handle.Parent = core
	local prompt = addPrompt(handle, "CorePrompt", labels(core).name.Text, "Grab", 0.4, 12)

	local gone = false
	prompt.Triggered:Connect(function(player)
		local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
		if gone or not humanoid or humanoid.Health <= 0 or not isNear(player, handle.Position) then
			return
		end
		if not session:grab(player, rarity) then
			return
		end
		gone = true
		onRoad[core] = nil
		taken[player] = { biome = biome, spot = spot, rarity = rarity }
		holdCore(player, rarity)
		startChase(player, biome)
		publish(player)
		core:Destroy()
	end)
	core.Parent = cores
	onRoad[core] = { biome = biome, spot = spot, rarity = rarity }

	-- A core that is too deep for everyone must not stay forever. Not while somebody is close to it.
	task.delay(Config.CoreStaySeconds * random:NextNumber(0.8, 1.2), function()
		while not gone do
			local near = false
			for _, player in Players:GetPlayers() do
				local root = player.Character and player.Character.PrimaryPart
				near = near or root ~= nil and (root.Position - handle.Position).Magnitude < 60
			end
			if not near then
				gone = true
				onRoad[core] = nil
				core:Destroy()
				spawnCore(biome)
				return
			end
			task.wait(5)
		end
	end)
end

-- Lands: the charging machine, the robots that walk around and the team

local frames = {} -- land id -> middle of its floor, looking at the entrance
local machines = {} -- land id -> { part, plug, buy }
local teamSpots = {} -- land id -> { team spot -> { part, prompt, frame } }
for landId, land in lands do
	local floor = land.Floor
	local middle = floor.Position + Vector3.yAxis * floor.Size.Y / 2
	frames[landId] = CFrame.lookAt(middle, middle + Vector3.new(-math.sign(middle.X), 0, 0))
end

local function nameOf(robotId)
	return labels(robotModels[robotId]).name.Text
end

local function stars(level)
	return string.rep("★", level)
end

-- Adds the robot, or changes only its text if it is already there. A new robot without a
-- place walks: every player's device moves it (RobotRoam), starting at "from" or anywhere.
local function showRobot(land, name, robotId, level, line, place, from)
	local robot = land.Robots:FindFirstChild(name)
	if robot and robot:GetAttribute("RobotId") ~= robotId then
		robot:Destroy()
		robot = nil
	end
	local isNew = not robot
	robot = robot or robotModels[robotId]:Clone()
	robot:SetAttribute("Level", level)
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

-- Shows every robot of a land where the session says it is, and updates the buttons.
-- from: space -> where its new robot starts walking
function renderLand(landId, teamIsAway, from)
	local land, owner = lands[landId], session:ownerOf(landId)
	local shown = {}
	local spaces = if owner then session:spacesOf(owner) else 0
	local used = 0
	for slot = 1, spaces do
		local robotId = session:robotAt(landId, slot)
		if robotId then
			used += 1
			local name, level = "Robot" .. slot, session:levelAt(landId, slot)
			local income, power = Session.strength(Config, robotModels[robotId]:GetAttribute("Rarity"), level)
			shown[name] = true
			showRobot(land, name, robotId, level, "+$" .. short(income) .. "/s", nil, from and from[slot])
			local robot, price = land.Robots[name], session:levelPrice(owner, landId, slot)
			robot:SetAttribute("Slot", slot)
			robot:SetAttribute("PowerText", short(power))
			robot:SetAttribute("LevelPriceText", price and short(price))
		end
	end
	for spot, place in teamSpots[landId] do
		local robotId = session:teamAt(landId, spot)
		place.prompt:SetAttribute("Filled", robotId ~= nil)
		place.part.Gui.Enabled = robotId == nil
		if robotId then
			place.prompt.ObjectText = nameOf(robotId)
			if not teamIsAway then
				local level = session:teamLevelAt(landId, spot)
				local _, power = Session.strength(Config, robotModels[robotId]:GetAttribute("Rarity"), level)
				shown["Team" .. spot] = true
				showRobot(land, "Team" .. spot, robotId, level, "Power " .. short(power), place.frame)
			end
		end
	end
	for _, robot in land.Robots:GetChildren() do
		if not shown[robot.Name] then
			robot:Destroy()
		end
	end

	local machine = machines[landId]
	machine.plug.ObjectText = string.format("Charging machine, %d of %d spaces used", used, spaces)
	machine.plug.ActionText = if used < spaces then "Plug in core" else "Plug in and replace a robot"
	local price = owner and session:spacePrice(owner)
	machine.buy:SetAttribute("Filled", price ~= nil)
	machine.buy.ObjectText = machine.plug.ObjectText
	machine.buy.ActionText = price and string.format("Buy space %d for $%s", spaces + 1, short(price)) or ""
end

local function resetLand(landId)
	lands[landId].Sign.Gui.Enabled = false
	renderLand(landId)
end

-- The team's red pads, in a row at the back
local function buildTeamSpots(landId, land)
	local folder = Instance.new("Folder")
	folder.Name = "TeamSpots"
	teamSpots[landId] = {}
	for spot = 1, Config.TeamSize do
		local place = frames[landId] * CFrame.new(Roam.Team[spot].X, 0, Roam.Team[spot].Y)
		local part
		for _, p in { { 20, 0.3, "ff3b5c", Enum.Material.Neon }, { 18.6, 0.4, "3a2430", Enum.Material.SmoothPlastic } } do
			part = Instance.new("Part")
			part.Name, part.Shape = "Spot" .. spot, Enum.PartType.Cylinder
			part.Size = Vector3.new(p[2], p[1], p[1])
			part.CFrame = CFrame.new(place.Position + Vector3.yAxis * p[2] / 2) * CFrame.Angles(0, 0, math.rad(90))
			part.Color, part.Material = Color3.fromHex(p[3]), p[4]
			part.Anchored = true
			part.Parent = folder
		end
		local gui = floatingText(UDim2.fromScale(12, 4), 150, { "TEAM " .. spot, "empty" })
		gui.StudsOffsetWorldSpace = Vector3.new(0, 4, 0)
		gui.Parent = part
		local prompt = addPrompt(part, "TeamPrompt", "", "Send back to walk and earn", 0.4, 14)
		prompt:SetAttribute("LandId", landId)
		teamSpots[landId][spot] = { part = part, prompt = prompt, frame = place + Vector3.yAxis * 0.4 }
		prompt.Triggered:Connect(function(player)
			if not isNear(player, part.Position) then
				return
			end
			local slot = session:toDock(player, landId, spot)
			if slot then
				renderLand(landId, false, { [slot] = Roam.Team[spot] })
				publish(player)
			elseif session:landOf(player) == landId and not session:carrying(player) then
				notify:FireClient(player, "Your station is full. Buy a space at the charging machine.")
			end
		end)
	end
	folder.Parent = land
end

local function plugIn(player, landId, slot)
	local robotId = session:plug(player, landId, slot, random:NextNumber())
	if not robotId then
		return
	end
	stopCarrying(player)
	task.delay(Config.CoreRespawnSeconds, spawnCore, taken[player].biome)
	taken[player] = nil
	local old = lands[landId].Robots:FindFirstChild("Robot" .. slot)
	if old then
		old:Destroy() -- even if the new robot is the same kind, it comes out of the machine
	end
	renderLand(landId, false, { [slot] = Roam.Machine })
	publish(player)
	notify:FireClient(player, "You got " .. nameOf(robotId) .. "!")
end

-- Sends the player their robots, to choose the one a new robot replaces
local function askWhichRobot(player, landId)
	local list = {}
	for slot = 1, session:spacesOf(player) do
		local robotId = session:robotAt(landId, slot)
		local level = session:levelAt(landId, slot)
		local rarity = robotModels[robotId]:GetAttribute("Rarity")
		local income = Session.strength(Config, rarity, level)
		local rarityText = labels(robotModels[robotId]).rarity
		table.insert(list, { slot = slot, robotId = robotId, name = nameOf(robotId), rarity = rarityText.Text, color = rarityText.TextColor3, level = level, income = income })
	end
	table.sort(list, function(a, b)
		return if a.income == b.income then a.slot < b.slot else a.income < b.income
	end)
	robotAction:FireClient(player, list, machines[landId].part.Position)
end

for landId, land in lands do
	local robots = Instance.new("Folder")
	robots.Name = "Robots"
	robots.Parent = land

	local sign = Instance.new("Part")
	sign.Name = "Sign"
	sign.Size = Vector3.one
	sign.CFrame = frames[landId] * CFrame.new(0, 48, -97)
	sign.Transparency, sign.Anchored, sign.CanCollide, sign.CanQuery = 1, true, false, false
	floatingText(UDim2.fromScale(40, 6), 500, { "" }).Parent = sign
	sign.Parent = land
	buildTeamSpots(landId, land)

	local part = Instance.new("Part")
	part.Name = "MachineButtons"
	part.Size = Vector3.one
	part.CFrame = frames[landId] * CFrame.new(Roam.Machine.X, 5, Roam.Machine.Y)
	part.Transparency, part.Anchored, part.CanCollide, part.CanQuery = 1, true, false, false
	part.Parent = land
	local plug = addPrompt(part, "PlugPrompt", "", "", 0.4, 18)
	local buy = addPrompt(part, "SpacePrompt", "", "", 0.6, 18)
	plug:SetAttribute("LandId", landId)
	buy:SetAttribute("LandId", landId)
	machines[landId] = { part = part, plug = plug, buy = buy }
	plug.Triggered:Connect(function(player)
		if session:landOf(player) ~= landId or not session:carrying(player) or not isNear(player, part.Position) then
			return
		end
		local slot = session:freeSpace(player)
		if slot then
			plugIn(player, landId, slot)
		else
			askWhichRobot(player, landId)
		end
	end)
	buy.Triggered:Connect(function(player)
		if session:landOf(player) ~= landId or not isNear(player, part.Position) then
			return
		end
		local price, spaces = session:spacePrice(player), session:buySpace(player, landId)
		if spaces then
			renderLand(landId)
			publish(player)
			notify:FireClient(player, "You can now keep " .. spaces .. " walking robots!")
		elseif price and not session:carrying(player) then
			notify:FireClient(player, "You need $" .. short(price) .. " for another space.")
		end
	end)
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
		if isNear(player, machines[landId].part.Position) and not session:freeSpace(player) then
			plugIn(player, landId, slot)
		end
	elseif action == "team" then
		local spot = session:toTeam(player, landId, slot)
		if spot then
			-- In a full team the weakest robot comes back and walks from its team spot
			renderLand(landId, false, { [slot] = Roam.Team[spot] })
			publish(player)
			notify:FireClient(player, nameOf(robotId) .. " joined your team!")
		end
	elseif action == "level" then
		local price, newLevel = session:levelPrice(player, landId, slot), session:levelUp(player, landId, slot)
		if newLevel then
			renderLand(landId)
			publish(player)
			notify:FireClient(player, nameOf(robotId) .. " is now level " .. newLevel .. "!")
		elseif price and not session:carrying(player) then
			notify:FireClient(player, "You need $" .. short(price) .. " to level up this robot.")
		end
	end
end)

-- Speed shop

local function applySpeed(player)
	local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	if humanoid and session.players[player] then
		humanoid.WalkSpeed = session:speedOf(player)
	end
end

buySpeed.OnServerEvent:Connect(function(player)
	if session:buySpeed(player) then
		applySpeed(player)
		publish(player)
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

function adminWorld.guards(_player, pace)
	if type(pace) ~= "number" or pace ~= pace then
		return nil
	end
	guardPace = math.clamp(pace, 0, 5)
	Shared:SetAttribute("GuardPace", guardPace) -- the panel shows it
	return if guardPace == 0 then "Guards are off" else "Guards run " .. guardPace .. " times as fast. Starts with the next chase."
end

function adminWorld.go(player, place)
	local landId = session:landOf(player)
	local target
	if place == "Home" and landId then
		target = lands[landId].Sign.Position * Vector3.new(0, 0, 1)
	elseif type(place) == "string" and Config.Biomes[place] then
		local floor = road[place]
		target = floor.Position + Vector3.new(0, 0, floor.Size.Z / 2 - 50) -- clear of the guard of the biome before
	end
	if not target or not player.Character then
		return nil
	end
	player.Character:PivotTo(CFrame.new(target * Vector3.new(1, 0, 1) + Vector3.yAxis * 6))
	return "Welcome to " .. place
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
	spawnCore(biome, Vector3.new(spot.X, road[biome].Position.Y + road[biome].Size.Y / 2 + HOVER, spot.Z), rarity)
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

local function welcome(player)
	publish(player)
	local landId = session:landOf(player)
	if landId then
		local gui = lands[landId].Sign.Gui
		gui.Line1.Text = player.DisplayName .. "'s land"
		gui.Enabled = true
		renderLand(landId)
		notify:FireClient(player, "Welcome! Run down the road and grab a Power Core.")
	else
		notify:FireClient(player, "Every land is taken. You get the next free one.")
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
	session:addPlayer(player, saved)
	player:SetAttribute("Admin", isAdmin(player)) -- shows the panel
	applySpeed(player)
	welcome(player)
	if not loaded then
		notify:FireClient(player, "Saving isn't working. Your progress won't be kept this time.")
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

for biome in Config.Biomes do
	for _ = 1, Config.CoresPerBiome do
		spawnCore(biome)
	end
end

RunService.Heartbeat:Connect(function(dt)
	for player, c in table.clone(chasers) do
		local root = player.Character and player.Character.PrimaryPart
		if not root or c.done then
			continue
		end
		local state = c.chase:step(dt, root.Position)
		if state == "safe" then
			stopChase(player)
			notify:FireClient(player, "You got away! Plug the core into your charging machine.")
		elseif state == "caught" then
			loseCore(player)
			publish(player)
			notify:FireClient(player, "Caught! The core went back. Try again!")
		elseif state == "chasing" then
			if not c.awake then
				c.awake = true
				setGuard(c.model, "chase")
				notify:FireClient(player, c.model:GetAttribute("Title") .. " is after you. Run home!")
			elseif c.fighters then
				endFight(player, c)
				setGuard(c.model, "chase")
				notify:FireClient(player, c.model:GetAttribute("Title") .. " broke through. Run!")
			end
			local at = c.chase.position + guardHeight(c.biome)
			c.position.Position = at
			local look = (root.Position - at) * Vector3.new(1, 0, 1)
			if look.Magnitude > 0.1 then
				c.face = CFrame.lookAt(Vector3.zero, look)
				c.turn.CFrame = c.face
			end
		elseif state == "fighting" then
			if not c.fighters then
				setGuard(c.model, "fight")
				showFight(player, c)
				notify:FireClient(player, "Your team stops the guard. Keep running!")
			end
			c.turn.CFrame = c.face * CFrame.Angles(0.1 * math.sin(os.clock() * 14), 0.25 * math.sin(os.clock() * 9), 0)
		elseif state == "beaten" then
			c.done = true
			setGuard(c.model, "down")
			-- It falls on its back, then everyone goes home
			c.position.RigidityEnabled, c.position.Responsiveness = false, 25
			c.position.MaxForce, c.position.MaxVelocity = math.huge, math.huge
			c.turn.RigidityEnabled, c.turn.Responsiveness, c.turn.MaxTorque = false, 12, math.huge
			c.position.Position = c.chase.position + Vector3.yAxis * Config.GuardHeights[c.biome] * 0.2
			c.turn.CFrame = c.face * CFrame.Angles(math.rad(85), 0, 0)
			notify:FireClient(player, "Your team beat the guard! Take the core home.")
			task.delay(2, function()
				if chasers[player] == c then
					stopChase(player)
				end
			end)
		end
	end
end)

while true do
	task.wait(1)
	session:tick()
	for _, player in Players:GetPlayers() do
		if session.players[player] then
			publish(player)
		end
	end
end
