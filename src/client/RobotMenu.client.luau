-- The button on the robot next to its owner, and the list to choose which robot to replace.
-- The server checks everything again.
local CollectionService = game:GetService("CollectionService")
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Game")
local short = require(Shared:WaitForChild("Short"))
local Hatch = require(Shared:WaitForChild("Hatch"))
local Ui = require(Shared:WaitForChild("Ui"))
local action = Shared:WaitForChild("RobotAction")
local player = Players.LocalPlayer
local LEAVE = 110 -- studs from the middle of the land; further away the list closes

-- The button on a robot

-- The buttons have their own part, because a robot can disappear while it shows them
local holder = Instance.new("Part")
holder.Name, holder.Size, holder.Transparency = "RobotButtons", Vector3.one, 1
holder.Anchored, holder.CanCollide, holder.CanTouch, holder.CanQuery = true, false, false, false
holder.Parent = workspace

local focus
local function addPrompt(name, key, button, hold, offset)
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = name
	prompt.KeyboardKeyCode, prompt.GamepadKeyCode = key, button
	prompt.HoldDuration, prompt.UIOffset = hold, Vector2.new(0, offset)
	prompt.MaxActivationDistance, prompt.RequiresLineOfSight = 60, false -- RobotRoam decides what is near
	prompt.Enabled = false
	prompt.Parent = holder
	return prompt
end
local level = addPrompt("Level", Enum.KeyCode.E, Enum.KeyCode.ButtonX, 0.6, 0)

local function stars(n)
	return string.rep("★", n)
end

local function nameOf(model)
	for _, label in model.NameTag:GetChildren() do
		if label:IsA("TextLabel") and label.Position.Y.Scale < 0.25 then
			return label.Text
		end
	end
	return ""
end

local function update()
	if not focus then
		level.Enabled = false
		return
	end
	local name, price = nameOf(focus), focus:GetAttribute("LevelPriceText")
	level.ObjectText = name .. " " .. stars(focus:GetAttribute("Level"))
	level.ActionText = price and "Level up for $" .. price or ""
	level.Enabled = price ~= nil
end

local function send(what)
	if focus then
		action:FireServer(what, focus:GetAttribute("Slot"), focus:GetAttribute("RobotId"), focus:GetAttribute("Level"))
	end
end
level.Triggered:Connect(function()
	send("level")
end)

local function watch(model)
	model:GetAttributeChangedSignal("Focus"):Connect(function()
		if model:GetAttribute("Focus") then
			focus = model
		elseif focus == model then
			focus = nil
		end
		update()
	end)
	for _, name in { "Level", "LevelPriceText" } do
		model:GetAttributeChangedSignal(name):Connect(function()
			if focus == model then
				update()
			end
		end)
	end
end
CollectionService:GetInstanceAddedSignal("Roams"):Connect(watch)
for _, model in CollectionService:GetTagged("Roams") do
	watch(model)
end
CollectionService:GetInstanceRemovedSignal("Roams"):Connect(function(model)
	if focus == model then
		focus = nil
		update()
	end
end)
RunService.Heartbeat:Connect(function()
	local home = focus and focus:GetAttribute("Home")
	if home then
		holder.Position = home.Position + Vector3.yAxis * 4
	end
end)

-- The list

local LINE, GREEN, RED = Ui.Ink, Color3.fromRGB(22, 128, 61), Color3.fromRGB(214, 52, 68)

local gui = Instance.new("ScreenGui")
gui.Name, gui.ResetOnSpawn, gui.Enabled, gui.DisplayOrder = "ReplaceRobot", false, false, 5

local function make(class, parent, properties)
	local item = Instance.new(class)
	for key, value in properties do
		item[key] = value
	end
	item.Parent = parent
	return item
end
local function round(item, pixels)
	make("UICorner", item, { CornerRadius = UDim.new(0, pixels) })
end
local function text(class, parent, properties)
	local item = make(class, parent, { Font = Ui.Font, TextColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0, TextSize = 18 })
	for key, value in properties do
		item[key] = value
	end
	return item
end

local panel = make("Frame", gui, {
	Name = "Panel", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
	Size = UDim2.new(0.92, 0, 0.8, 0), BackgroundColor3 = Ui.White, BorderSizePixel = 0,
})
round(panel, 18)
make("UIStroke", panel, { Color = Ui.Ink, Thickness = 3 })
make("UISizeConstraint", panel, { MaxSize = Vector2.new(460, 520) })
local title = text("TextLabel", panel, {
	Name = "Title", Position = UDim2.fromOffset(16, 10), Size = UDim2.new(1, -32, 0, 44), BackgroundTransparency = 1, TextWrapped = true, TextColor3 = Ui.Ink,
})
local rows = make("ScrollingFrame", panel, {
	Name = "Rows", Position = UDim2.fromOffset(16, 60), Size = UDim2.new(1, -32, 1, -128), BackgroundTransparency = 1, BorderSizePixel = 0,
	ScrollBarThickness = 6, CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y,
})
make("UIListLayout", rows, { Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder })
local cancel = text("TextButton", panel, {
	Name = "Cancel", AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 16, 1, -12), Size = UDim2.new(0.5, -22, 0, 48),
	BackgroundColor3 = LINE, Text = "Keep the core",
})
round(cancel, 10)
local confirm = text("TextButton", panel, {
	Name = "Confirm", AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -16, 1, -12), Size = UDim2.new(0.5, -22, 0, 48),
	BackgroundColor3 = RED, Text = "Replace", Visible = false,
})
round(confirm, 10)
gui.Parent = player:WaitForChild("PlayerGui")

local chosen
local function close()
	gui.Enabled, chosen = false, nil
	player:SetAttribute("Choosing", nil) -- the button to place a core comes back
	GuiService.SelectedObject = nil
end
cancel.Activated:Connect(close)
confirm.Activated:Connect(function()
	if chosen then
		action:FireServer("replace", chosen.slot, chosen.robotId, chosen.level)
	end
	close()
end)

action.OnClientEvent:Connect(function(list, seconds)
	for _, row in rows:GetChildren() do
		if row:IsA("GuiObject") then
			row:Destroy()
		end
	end
	chosen, confirm.Visible = nil, false
	title.Text = "Your plot is full. Which robot leaves?"
	local first
	for i, robot in list do
		local row = text("TextButton", rows, { Name = "Row" .. i, LayoutOrder = i, Size = UDim2.new(1, -10, 0, 54), BackgroundColor3 = LINE, Text = "" })
		round(row, 8)
		text("TextLabel", row, {
			Name = "RobotName", Position = UDim2.fromOffset(12, 5), Size = UDim2.new(0.6, -12, 0, 24), BackgroundTransparency = 1,
			TextXAlignment = Enum.TextXAlignment.Left, Text = robot.name .. (if robot.level > 1 then "  " .. stars(robot.level) else ""),
		})
		text("TextLabel", row, {
			Name = "Rarity", Position = UDim2.fromOffset(12, 28), Size = UDim2.new(0.6, -12, 0, 20), BackgroundTransparency = 1,
			TextXAlignment = Enum.TextXAlignment.Left, TextSize = 15, TextColor3 = robot.color, Text = robot.rarity,
		})
		text("TextLabel", row, {
			Name = "Income", AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -12, 0, 0), Size = UDim2.new(0.4, -12, 1, 0), BackgroundTransparency = 1,
			TextXAlignment = Enum.TextXAlignment.Right, TextColor3 = Color3.fromRGB(120, 255, 140), Text = if robot.ready then "Ready to open" elseif robot.hatchAt then "Hatching " .. Hatch.clock(robot.hatchAt - workspace:GetServerTimeNow()) else "+$" .. short(robot.income) .. "/s",
		})
		row.Activated:Connect(function()
			chosen = robot
			for _, other in rows:GetChildren() do
				if other:IsA("TextButton") then
					other.BackgroundColor3 = if other == row then GREEN else LINE
				end
			end
			title.Text = "Replace " .. robot.name .. "? " .. (if robot.level > 1 then "You lose level " .. robot.level .. "." else "It will be gone.")
			confirm.Visible = true
		end)
		first = first or row
	end
	rows.CanvasPosition = Vector2.zero
	gui.Enabled = true
	player:SetAttribute("Choosing", true)
	if UserInputService.PreferredInput == Enum.PreferredInput.Gamepad then
		GuiService.SelectedObject = first
	end
end)

-- Walking away or losing the core closes the list
RunService.Heartbeat:Connect(function()
	if not gui.Enabled then
		return
	end
	local root = player.Character and player.Character.PrimaryPart
	local frame = player:GetAttribute("LandFrame")
	local at = root and frame and frame:PointToObjectSpace(root.Position)
	if not at or not player:GetAttribute("Carrying") or math.max(math.abs(at.X), math.abs(at.Z)) > LEAVE then
		close()
	end
end)
