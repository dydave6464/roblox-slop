-- The button to put a core on the ground, and what everyone sees above a core that hatches.
-- The server decides where it goes and when it hatches. The shaking is in CoreEffects.
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Game")
local Hatch = require(Shared:WaitForChild("Hatch"))
local Ui = require(Shared:WaitForChild("Ui"))
local place, open = Shared:WaitForChild("PlaceCore"), Shared:WaitForChild("OpenCore")
local player = Players.LocalPlayer
local EDGE = 110 -- studs from the middle of the land; the button works up to here
local SEE = 180 -- studs; further away the time is hidden

local function invisible(name)
	local part = Instance.new("Part")
	part.Name, part.Size, part.Transparency = name, Vector3.one, 1
	part.Anchored, part.CanCollide, part.CanTouch, part.CanQuery = true, false, false, false
	return part
end

-- The button: a card at the bottom. The key works through a prompt in front of the player, which shows nothing itself.

local holder = invisible("PlaceButton")
holder.Parent = workspace
local prompt = Instance.new("ProximityPrompt")
prompt.ObjectText, prompt.ActionText, prompt.HoldDuration = "Power Core", "Place core", 0.4
prompt.MaxActivationDistance, prompt.RequiresLineOfSight, prompt.Enabled = 30, false, false
prompt.Style = Enum.ProximityPromptStyle.Custom
prompt.Parent = holder
local gui = Ui.screen("PlaceCore", 1)
local placeCard, placeFace = Ui.card(gui, nil, 60, true, Ui.Green)
placeCard.AnchorPoint = Vector2.new(0.5, 1)
Ui.icon(placeFace, "place", 34, 1)
Ui.text(placeFace, 25, 2).Text = "Place core"
local key = Ui.text(placeFace, 19, 3)
local placeScale = Ui.make("UIScale", placeCard, {})
Ui.onSize(function(scale, low)
	placeScale.Scale, placeCard.Position = scale, UDim2.new(0.5, 0, 1, if low then -20 else -60)
end)
placeFace.Activated:Connect(function()
	place:FireServer()
end)
local function showKey()
	local input = UserInputService.PreferredInput
	key.Text = if input == Enum.PreferredInput.KeyboardAndMouse then "(E)" elseif input == Enum.PreferredInput.Gamepad then "(X)" else ""
	key.Visible = key.Text ~= ""
end
UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(showKey)
showKey()
gui.Parent = player:WaitForChild("PlayerGui")
prompt.Triggered:Connect(function()
	place:FireServer()
end)

local function showButton()
	local root, frame = player.Character and player.Character.PrimaryPart, player:GetAttribute("LandFrame")
	local at = root and frame and player:GetAttribute("Carrying") and frame:PointToObjectSpace(root.Position)
	prompt.Enabled = at ~= nil and at ~= false and math.max(math.abs(at.X), math.abs(at.Z)) <= EDGE
	placeCard.Visible = prompt.Enabled and not player:GetAttribute("Choosing")
	if prompt.Enabled then
		holder.CFrame = root.CFrame * CFrame.new(0, 0, -5)
	end
end

-- The time above each core, and the button on a rare one that is ready

local shown = {} -- core -> { part, gui, time, at, color, odds, open }

local function line(parent, y, height, color)
	local label = Instance.new("TextLabel")
	label.Position, label.Size, label.BackgroundTransparency = UDim2.fromScale(0, y), UDim2.fromScale(1, height), 1
	label.Font, label.TextScaled, label.TextColor3 = Enum.Font.GothamBold, true, color
	label.TextStrokeTransparency = 0.2
	label.Parent = parent
	return label
end

local function add(core)
	if shown[core] or not core:IsDescendantOf(workspace) then
		return
	end
	local box, size = core:GetBoundingBox()
	local part = invisible("HatchTime")
	part.Position = box.Position
	local gui = Instance.new("BillboardGui")
	gui.Size, gui.StudsOffsetWorldSpace = UDim2.fromScale(16, 5), Vector3.yAxis * (size.Y * (if core:GetAttribute("Trait") then 1.5 else 0.5) + 4) -- above the piece of an event
	gui.MaxDistance, gui.LightInfluence = SEE, 0
	local color = core:GetAttribute("RarityColor")
	line(gui, 0, 0.3, Color3.new(1, 1, 1)).Text = core:GetAttribute("Title")
	line(gui, 0.3, 0.22, color).Text = core:GetAttribute("RarityText")
	local time = line(gui, 0.54, 0.46, Color3.fromRGB(255, 226, 92))
	gui.Parent = part
	part.Parent = workspace
	local button
	if core:GetAttribute("LandId") == player:GetAttribute("LandId") then
		button = Instance.new("ProximityPrompt")
		button.ObjectText, button.ActionText, button.HoldDuration = core:GetAttribute("Title"), "Open", 0.4
		button.MaxActivationDistance, button.RequiresLineOfSight, button.Enabled = 16, false, false
		button.Parent = part
		button.Triggered:Connect(function()
			open:FireServer(core:GetAttribute("Slot"))
		end)
	end
	shown[core] = { part = part, gui = gui, time = time, at = core:GetAttribute("HatchAt"), color = color, odds = core:GetAttribute("Odds"), open = button }
end

-- Sparks fly out where the core stood, and its odds go up
local function burst(info)
	info.part:ClearAllChildren()
	if info.odds then
		local gui = Instance.new("BillboardGui")
		gui.Size, gui.MaxDistance, gui.LightInfluence = UDim2.fromScale(14, 3.5), SEE, 0
		gui.StudsOffsetWorldSpace = Vector3.yAxis * 4
		line(gui, 0, 1, info.color).Text = "1 in " .. Hatch.number(math.max(1, math.floor(info.odds + 0.5)))
		gui.Parent = info.part
		TweenService:Create(gui, TweenInfo.new(1.4, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { StudsOffsetWorldSpace = Vector3.yAxis * 12 }):Play()
	end
	local sparks = Instance.new("ParticleEmitter")
	sparks.Color, sparks.LightEmission, sparks.LightInfluence = ColorSequence.new(Color3.new(1, 1, 1), info.color), 0.6, 0
	sparks.Size, sparks.Transparency = NumberSequence.new(1.2, 0), NumberSequence.new(0, 1)
	sparks.Lifetime, sparks.Speed = NumberRange.new(0.4, 0.9), NumberRange.new(14, 26)
	sparks.SpreadAngle, sparks.Acceleration, sparks.Rate = Vector2.new(180, 180), Vector3.yAxis * -30, 0
	sparks.Parent = info.part
	sparks:Emit(50)
	task.delay(1.5, info.part.Destroy, info.part)
end

local function remove(core)
	local info = shown[core]
	if not info then
		return
	end
	shown[core] = nil
	if not info.opening and info.at - workspace:GetServerTimeNow() < 1 then -- hatched, and not replaced or too far away
		burst(info)
	else
		info.part:Destroy()
	end
end

CollectionService:GetInstanceAddedSignal("Hatching"):Connect(add)
CollectionService:GetInstanceRemovedSignal("Hatching"):Connect(remove)
for _, core in CollectionService:GetTagged("Hatching") do
	add(core)
end

RunService.Heartbeat:Connect(function()
	showButton()
	local now = workspace:GetServerTimeNow()
	for core, info in shown do
		info.at = core:GetAttribute("HatchAt") or info.at
		local ready = core:GetAttribute("Ready") == true
		info.opening = core:GetAttribute("OpenAt") ~= nil
		info.gui.Enabled = not info.opening and not player:GetAttribute("Cutscene")
		if info.open then
			info.open.Enabled = ready and not info.opening and not player:GetAttribute("Carrying")
		end
		local text = if ready then "Ready!" else Hatch.clock(info.at - now)
		if info.time.Text ~= text then
			info.time.Text = text
		end
	end
end)
