-- Connects the rules in Session to the map: cores, docks, robots and income.
local CollectionService = game:GetService("CollectionService")
local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Game")
local Config = require(Shared:WaitForChild("Config"))
local short = require(Shared:WaitForChild("Short"))
local Session = require(script.Parent:WaitForChild("Session"))
local Chase = require(script.Parent:WaitForChild("Chase"))
local Store = require(script.Parent:WaitForChild("Store"))

local REACH = 30 -- studs; a little more than the buttons allow, to forgive lag
local HOVER = 2 -- how high cores float above the road

local random = Random.new()
local notify = Instance.new("RemoteEvent")
notify.Name = "Notify"
notify.Parent = Shared
local buySpeed = Instance.new("RemoteEvent")
buySpeed.Name = "BuySpeed"
buySpeed.Parent = Shared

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
		CollectionService:AddTag(model, "Robot") -- RobotIdle moves everything with this tag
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
local sleepers, chasers = {}, {} -- biome -> model, player -> { chase, model, biome, awake }

-- Simple shapes for now, 10 studs tall before scaling. The root is the centre of the body.
local GUARD_SIZE, GUARD_ROOT = 10, 3.5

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

local function makeGuard(biome)
	local model = Instance.new("Model")
	model.Name = biome .. "Guard"
	local root
	for _, p in {
		{ "Root", Vector3.new(5.6, 7, 4), Vector3.new(0, 0, 0), "3b4252" },
		{ "Head", Vector3.new(4.4, 3, 3.6), Vector3.new(0, 5, 0), "2b303b" },
		{ "Eyes", Vector3.new(3.4, 0.8, 0.4), Vector3.new(0, 5.2, -1.9), "ff3b30" },
		{ "LeftArm", Vector3.new(1.5, 6, 1.8), Vector3.new(-3.6, 0.5, -0.8), "2b303b" },
		{ "RightArm", Vector3.new(1.5, 6, 1.8), Vector3.new(3.6, 0.5, -0.8), "2b303b" },
	} do
		local part = Instance.new("Part")
		part.Name, part.Size, part.Position = p[1], p[2], p[3]
		part.Color, part.Material = Color3.fromHex(p[4]), Enum.Material.SmoothPlastic
		part.CanCollide, part.CanTouch, part.CanQuery, part.Massless = false, false, false, root ~= nil
		part.Parent = model
		if root then
			local weld = Instance.new("WeldConstraint")
			weld.Part0, weld.Part1 = root, part
			weld.Parent = part
		else
			root = part
		end
	end
	model.Eyes.Material = Enum.Material.Neon
	model.PrimaryPart = root
	model:ScaleTo(Config.GuardHeights[biome] / GUARD_SIZE)
	local power = Config.GuardPower[biome]
	local gui = floatingText(UDim2.fromScale(26, 8), 450, { biome .. " Guard", "Power " .. power })
	gui.StudsOffsetWorldSpace = Vector3.new(0, 10, 0)
	gui.Parent = model.Head
	gui:SetAttribute("Power", power)
	CollectionService:AddTag(gui, "GuardLabel") -- Hud colours it: green if your team can win
	return model
end

local function guardHome(biome)
	local floor = road[biome]
	return floor.Position + Vector3.new(0, floor.Size.Y / 2, -floor.Size.Z / 2)
end
local function guardHeight(biome)
	return Vector3.yAxis * GUARD_ROOT * Config.GuardHeights[biome] / GUARD_SIZE
end

for biome in Config.Biomes do
	local guard = makeGuard(biome)
	guard.PrimaryPart.Anchored = true
	local home = guardHome(biome) + guardHeight(biome)
	guard:PivotTo(CFrame.lookAt(home, home + Vector3.zAxis))
	guard.Eyes.Transparency = 1 -- asleep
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

-- The team's robots jump in front of the guard; their places at home stay empty meanwhile
local function showFight(player, c)
	local landId = session:landOf(player)
	local guard = guardHome(c.biome)
	c.fighters = Instance.new("Folder")
	c.fighters.Name = "Fighters"
	for spot, robotId in session.teams[landId] do
		local robot = robotModels[robotId]:Clone()
		local place = guard + Vector3.new((spot - 2) * 20, 0, 24)
		robot:PivotTo(CFrame.lookAt(place, Vector3.new(guard.X, place.Y, guard.Z)))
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
	local model = makeGuard(biome)
	model:PivotTo(sleepers[biome]:GetPivot())
	model.Eyes.Transparency = 1
	local root = model.PrimaryPart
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
		chase = Chase.new(Config, biome, guardHome(biome), HOME_Z, session:powerOf(player)),
		model = model,
		biome = biome,
		awake = false,
		position = position,
		turn = turn,
	}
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
		taken[player] = { biome = biome, spot = spot, rarity = rarity }
		holdCore(player, rarity)
		startChase(player, biome)
		publish(player)
		core:Destroy()
	end)
	core.Parent = cores
end

-- Docks

local prompts = {} -- land id -> { slot id -> { plug, toTeam, levelUp } }
local teamSpots = {} -- land id -> { team spot -> { part, prompt } }

local function nameOf(robotId)
	return labels(robotModels[robotId]).name.Text
end

local function stars(level)
	return string.rep("★", level)
end

local function placeRobot(land, name, robotId, frame, line, level)
	local robot = robotModels[robotId]:Clone()
	robot:PivotTo(frame)
	local text = labels(robot).rarity
	text.Text = text.Text .. "  " .. line .. (if level > 1 then "  " .. stars(level) else "")
	robot.Name = name
	robot:SetAttribute("Home", frame)
	CollectionService:AddTag(robot, "Robot")
	robot.Parent = land.Robots
end

-- Shows every robot of a land where the session says it is, and updates the buttons
function renderLand(landId, teamIsAway)
	local land = lands[landId]
	land.Robots:ClearAllChildren()
	for slotId, prompt in prompts[landId] do
		local robotId = session:robotAt(landId, slotId)
		prompt.toTeam:SetAttribute("Filled", robotId ~= nil)
		if robotId then
			local rarity = robotModels[robotId]:GetAttribute("Rarity")
			local level = session:levelAt(landId, slotId)
			local income, power = Session.strength(Config, rarity, level)
			local loses = if level > 1 then " (you lose level " .. level .. ")" else ""
			prompt.plug.ActionText, prompt.plug.HoldDuration = "Replace " .. nameOf(robotId) .. loses, 1.5
			prompt.toTeam.ObjectText = nameOf(robotId) .. ", power " .. short(power)
			local price = session:levelPrice(session:ownerOf(landId), landId, slotId)
			prompt.levelUp:SetAttribute("Filled", price ~= nil)
			prompt.levelUp.ObjectText = nameOf(robotId) .. " " .. stars(level)
			prompt.levelUp.ActionText = price and "Level up for $" .. short(price) or ""
			placeRobot(land, "Robot" .. slotId, robotId, land.Docks["Dock" .. slotId]:GetPivot() + Vector3.yAxis * 1.2, "+$" .. short(income) .. "/s", level)
		else
			prompt.plug.ActionText, prompt.plug.HoldDuration = "Plug in core", 0.4
			prompt.levelUp:SetAttribute("Filled", false)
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
				placeRobot(land, "Team" .. spot, robotId, place.frame, "Power " .. short(power), level)
			end
		end
	end
end

local function resetLand(landId)
	lands[landId].Sign.Gui.Enabled = false
	renderLand(landId)
end

-- Three red pads in the middle of the land, facing the entrance
local function buildTeamSpots(landId, land)
	local floor = land.Floor
	local toWalkway = Vector3.new(-math.sign(floor.Position.X), 0, 0)
	local folder = Instance.new("Folder")
	folder.Name = "TeamSpots"
	teamSpots[landId] = {}
	for spot = 1, Config.TeamSize do
		local top = floor.Position + Vector3.yAxis * floor.Size.Y / 2 + toWalkway * (60 - 24 * spot)
		local part
		for _, p in { { 20, 0.3, "ff3b5c", Enum.Material.Neon }, { 18.6, 0.4, "3a2430", Enum.Material.SmoothPlastic } } do
			part = Instance.new("Part")
			part.Name, part.Shape = "Spot" .. spot, Enum.PartType.Cylinder
			part.Size = Vector3.new(p[2], p[1], p[1])
			part.CFrame = CFrame.new(top + Vector3.yAxis * p[2] / 2) * CFrame.Angles(0, 0, math.rad(90))
			part.Color, part.Material = Color3.fromHex(p[3]), p[4]
			part.Anchored = true
			part.Parent = folder
		end
		local gui = floatingText(UDim2.fromScale(12, 4), 150, { "TEAM " .. spot, "empty" })
		gui.StudsOffsetWorldSpace = Vector3.new(0, 4, 0)
		gui.Parent = part
		local prompt = addPrompt(part, "TeamPrompt", "", "Send to a dock", 0.4, 14)
		prompt:SetAttribute("LandId", landId)
		local base = top + Vector3.yAxis * 0.4
		teamSpots[landId][spot] = { part = part, prompt = prompt, frame = CFrame.lookAt(base, base + toWalkway) }
		prompt.Triggered:Connect(function(player)
			if not isNear(player, part.Position) then
				return
			end
			if session:toDock(player, landId, spot) then
				renderLand(landId)
				publish(player)
			elseif session:landOf(player) == landId and not session:carrying(player) then
				notify:FireClient(player, "All your docks are full.")
			end
		end)
	end
	folder.Parent = land
end

for landId, land in lands do
	local robots = Instance.new("Folder")
	robots.Name = "Robots"
	robots.Parent = land

	local floor = land.Floor
	local sign = Instance.new("Part")
	sign.Name = "Sign"
	sign.Size = Vector3.one
	sign.Position = Vector3.new(floor.Position.X - math.sign(floor.Position.X) * 57, 37, floor.Position.Z)
	sign.Transparency, sign.Anchored, sign.CanCollide, sign.CanQuery = 1, true, false, false
	floatingText(UDim2.fromScale(40, 6), 400, { "" }).Parent = sign
	sign.Parent = land
	buildTeamSpots(landId, land)

	prompts[landId] = {}
	for _, slot in land.Slots:GetChildren() do
		local slotId = slot:GetAttribute("SlotId")
		local prompt = addPrompt(slot, "DockPrompt", "Charging dock", "Plug in core", 0.4, 16)
		prompt:SetAttribute("LandId", landId)
		local toTeam = addPrompt(slot, "ToTeamPrompt", "", "Add to team", 0.4, 16)
		toTeam:SetAttribute("LandId", landId)
		local levelUp = addPrompt(slot, "LevelPrompt", "", "Level up", 0.6, 16)
		levelUp.KeyboardKeyCode, levelUp.GamepadKeyCode = Enum.KeyCode.R, Enum.KeyCode.ButtonY
		levelUp.UIOffset = Vector2.new(0, -90) -- below the team button
		levelUp:SetAttribute("LandId", landId)
		prompts[landId][slotId] = { plug = prompt, toTeam = toTeam, levelUp = levelUp }
		levelUp.Triggered:Connect(function(player)
			if not isNear(player, slot.Position) then
				return
			end
			local price, level = session:levelPrice(player, landId, slotId), session:levelUp(player, landId, slotId)
			if level then
				renderLand(landId)
				publish(player)
				notify:FireClient(player, nameOf(session:robotAt(landId, slotId)) .. " is now level " .. level .. "!")
			elseif price and not session:carrying(player) then
				notify:FireClient(player, "You need $" .. short(price) .. " to level up this robot.")
			end
		end)
		toTeam.Triggered:Connect(function(player)
			if not isNear(player, slot.Position) then
				return
			end
			local joining = session:robotAt(landId, slotId)
			if session:toTeam(player, landId, slotId) then
				renderLand(landId)
				publish(player)
				notify:FireClient(player, nameOf(joining) .. " joined your team!")
			end
		end)
		prompt.Triggered:Connect(function(player)
			if not isNear(player, slot.Position) then
				return
			end
			local robotId = session:plug(player, landId, slotId, random:NextNumber())
			if not robotId then
				return
			end
			stopCarrying(player)
			task.delay(Config.CoreRespawnSeconds, spawnCore, taken[player].biome)
			taken[player] = nil
			-- Step off the dock, so nobody ends up inside the new robot
			local dock = land.Docks["Dock" .. slotId]:GetPivot()
			if (player.Character.PrimaryPart.Position - dock.Position).Magnitude < 12 then
				local front = dock * Vector3.new(0, 3.5, -16)
				player.Character:PivotTo(CFrame.lookAt(front, Vector3.new(dock.X, front.Y, dock.Z)))
			end
			renderLand(landId)
			publish(player)
			notify:FireClient(player, "You got " .. nameOf(robotId) .. "!")
		end)
	end
	resetLand(landId)
end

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
			notify:FireClient(player, "You got away! Plug the core into a dock.")
		elseif state == "caught" then
			loseCore(player)
			publish(player)
			notify:FireClient(player, "Caught! The core went back. Try again!")
		elseif state == "fighting" then
			if not c.fighters then
				c.model.Eyes.Transparency = 0
				showFight(player, c)
				notify:FireClient(player, "Your team is fighting the guard. Run!")
			end
			c.turn.CFrame = CFrame.Angles(0, math.pi, 0) * CFrame.Angles(0.1 * math.sin(os.clock() * 14), 0.25 * math.sin(os.clock() * 9), 0)
		elseif state == "beaten" then
			c.done = true
			c.model.Eyes.Transparency = 1
			-- It falls on its back, then everyone goes home
			c.turn.CFrame = CFrame.Angles(0, math.pi, 0) * CFrame.Angles(math.rad(85), 0, 0)
			notify:FireClient(player, "Your team beat the guard! Take the core home.")
			task.delay(2, function()
				if chasers[player] == c then
					stopChase(player)
				end
			end)
		elseif state == "chasing" then
			if not c.awake then
				c.awake = true
				endFight(player, c)
				c.model.Eyes.Transparency = 0
				notify:FireClient(player, "The " .. c.biome .. " guard is awake. Run home!")
			end
			local at = c.chase.position + guardHeight(c.biome)
			c.position.Position = at
			local look = (root.Position - at) * Vector3.new(1, 0, 1)
			if look.Magnitude > 0.1 then
				c.turn.CFrame = CFrame.lookAt(Vector3.zero, look)
			end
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
