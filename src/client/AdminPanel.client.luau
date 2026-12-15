-- The admin panel, for testing: opens with the Admin button or the P key.
-- It only sends requests. The server checks every time that the player is an admin.
-- To add a row: call section() and buttons() below, with an action the server knows
-- (src/server/Admin.luau for the player's numbers, adminWorld in Main for the world).
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local player = Players.LocalPlayer
while player:GetAttribute("Admin") == nil do
	player:GetAttributeChangedSignal("Admin"):Wait()
end
if not player:GetAttribute("Admin") then
	return
end

local Shared = ReplicatedStorage:WaitForChild("Game")
local Config = require(Shared:WaitForChild("Config"))
local short = require(Shared:WaitForChild("Short"))
local remote = Shared:WaitForChild("AdminAction")
local robots = HttpService:JSONDecode(Shared:WaitForChild("AdminRobots").Value)

local DARK, CARD, BLUE, RED, WHITE = Color3.fromRGB(17, 24, 39), Color3.fromRGB(45, 55, 72), Color3.fromRGB(37, 99, 235), Color3.fromRGB(185, 28, 28), Color3.new(1, 1, 1)
local ORDER = { "scrap", "wind-up", "battery", "turbo", "laser", "fusion", "starcore" }

local function round(instance, radius)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, radius)
	corner.Parent = instance
end

local gui = Instance.new("ScreenGui")
gui.Name, gui.ResetOnSpawn, gui.DisplayOrder = "AdminPanel", false, 10
gui.ScreenInsets = Enum.ScreenInsets.DeviceSafeInsets

local function makeButton(parent, text, color)
	local button = Instance.new("TextButton")
	button.Font, button.TextSize, button.TextColor3 = Enum.Font.GothamBold, 15, WHITE
	button.Text, button.BackgroundColor3 = text, color or CARD
	button.TextTruncate = Enum.TextTruncate.AtEnd
	button.Parent = parent
	round(button, 8)
	return button
end

local toggle = makeButton(gui, "Admin (P)", BLUE)
toggle.AnchorPoint, toggle.Position, toggle.Size = Vector2.zero, UDim2.fromOffset(112, 10), UDim2.fromOffset(104, 38) -- beside the buttons of Roblox, clear of the cards

local panel = Instance.new("ScrollingFrame")
panel.Name, panel.Visible = "Panel", false
panel.AnchorPoint, panel.Position = Vector2.new(1, 0), UDim2.new(1, -12, 0, 58)
panel.Size = UDim2.new(0, 340, 1, -70)
panel.BackgroundColor3, panel.BackgroundTransparency, panel.BorderSizePixel = DARK, 0.08, 0
panel.AutomaticCanvasSize, panel.CanvasSize = Enum.AutomaticSize.Y, UDim2.new()
panel.ScrollBarThickness, panel.ScrollingDirection = 8, Enum.ScrollingDirection.Y
panel.Parent = gui
round(panel, 12)
local padding = Instance.new("UIPadding")
padding.PaddingLeft, padding.PaddingRight = UDim.new(0, 12), UDim.new(0, 18)
padding.PaddingTop, padding.PaddingBottom = UDim.new(0, 12), UDim.new(0, 12)
padding.Parent = panel
local list = Instance.new("UIListLayout")
list.Padding, list.SortOrder = UDim.new(0, 8), Enum.SortOrder.LayoutOrder
list.Parent = panel

local order = 0
local function place(instance)
	order += 1
	instance.LayoutOrder = order
	instance.Parent = panel
	return instance
end

local function section(text)
	local label = Instance.new("TextLabel")
	label.Size, label.BackgroundTransparency = UDim2.new(1, 0, 0, 26), 1
	label.Font, label.TextSize, label.TextColor3 = Enum.Font.GothamBold, 18, WHITE
	label.TextXAlignment, label.TextYAlignment, label.Text = Enum.TextXAlignment.Left, Enum.TextYAlignment.Bottom, text
	return place(label)
end

-- A block of buttons, so many next to each other
local function grid(columns)
	local frame = Instance.new("Frame")
	frame.Size, frame.AutomaticSize, frame.BackgroundTransparency = UDim2.new(1, 0, 0, 0), Enum.AutomaticSize.Y, 1
	local layout = Instance.new("UIGridLayout")
	layout.CellPadding = UDim2.fromOffset(6, 6)
	layout.CellSize = UDim2.new(1 / columns, -6, 0, 40)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = frame
	return place(frame)
end

-- entries: { { text, action, a, b } }
local function buttons(columns, entries)
	local frame = grid(columns)
	for i, entry in entries do
		local button = makeButton(frame, entry[1], entry.color)
		button.LayoutOrder = i
		button.Activated:Connect(function()
			remote:FireServer(entry[2], entry[3], entry[4])
		end)
	end
	return frame
end

-- Buttons of which one is chosen. Returns a function that gives the choice.
local function choice(columns, entries, first)
	local frame, chosen, all = grid(columns), first, {}
	local function show()
		for value, button in all do
			button.BackgroundColor3 = value == chosen and BLUE or CARD
		end
	end
	for i, entry in entries do
		local button = makeButton(frame, entry[1])
		button.LayoutOrder = i
		all[entry[2]] = button
		button.Activated:Connect(function()
			chosen = entry[2]
			show()
		end)
	end
	show()
	return function()
		return chosen
	end
end

-- A button that must be pressed twice, because it can't be undone
local function careful(text, action)
	local button = makeButton(grid(1), text, RED)
	local ready = false
	button.Activated:Connect(function()
		if ready then
			ready = false
			button.Text = text
			remote:FireServer(action)
			return
		end
		ready = true
		button.Text = "Sure? Press again"
		task.delay(3, function()
			ready = false
			button.Text = text
		end)
	end)
end

local speedTitle = section("My speed")
local speeds = {}
for _, upgrade in { 0, 3, 6, 9, 12, 15, 20, #Config.SpeedPrices } do
	local speed = Config.Speeds[upgrade + 1]
	table.insert(speeds, { tostring(speed), "speed", speed })
end
buttons(4, speeds)
local function showSpeed()
	speedTitle.Text = "My speed: " .. (player:GetAttribute("Speed") or "")
end
player:GetAttributeChangedSignal("Speed"):Connect(showSpeed)
showSpeed()

section("Speed of the guards")
local paces = { { "Off", "models", 0 }, { "x 0.5", "models", 0.5 }, { "x 0.75", "models", 0.75 }, { "Normal", "models", 1 }, { "x 1.25", "models", 1.25 }, { "x 1.5", "models", 1.5 }, { "x 2", "models", 2 }, { "x 3", "models", 3 } }
local paceGrid = buttons(4, paces)
local function showPace()
	for _, button in paceGrid:GetChildren() do
		if button:IsA("TextButton") then
			button.BackgroundColor3 = paces[button.LayoutOrder][3] == (Shared:GetAttribute("ModelPace") or 1) and BLUE or CARD
		end
	end
end
Shared:GetAttributeChangedSignal("ModelPace"):Connect(showPace)
showPace()

section("Summon a robot")
local levels = {}
for level = 1, #Config.LevelSeconds + 1 do
	table.insert(levels, { "Lv " .. level, level })
end
local level = choice(#levels, levels, 1)
table.sort(robots, function(a, b)
	local x, y = table.find(ORDER, a.rarity) or 99, table.find(ORDER, b.rarity) or 99
	return if x == y then a.name < b.name else x < y
end)
local robotGrid = grid(2)
for i, robot in robots do
	local button = makeButton(robotGrid, robot.name)
	button.TextColor3, button.LayoutOrder = Color3.fromHex(robot.color), i
	button.Activated:Connect(function()
		remote:FireServer("robot", robot.id, level())
	end)
end

section("All my robots")
local all = {}
for value = 1, #Config.LevelSeconds + 1 do
	table.insert(all, { "Lv " .. value, "levels", value })
end
buttons(#all, all)
careful("Remove all my robots", "clear")

section("My hatching cores")
buttons(2, { { "Hatch now", "hatch", 0 }, { "Hatch in 10 s", "hatch", 10 } })

section("Money")
buttons(4, { { "+" .. short(1e6), "money", 1e6 }, { "+" .. short(1e9), "money", 1e9 }, { "+" .. short(1e12), "money", 1e12 }, { "To 0", "money", -1e21 } })

section("Spaces on my land")
local most = Config.StartSpaces + #Config.SpacePrices
buttons(3, { { Config.StartSpaces .. " start", "spaces", Config.StartSpaces }, { "8", "spaces", 8 }, { most .. " most", "spaces", most } })

section("Summon a core (on the road)")
local names = {}
for _, rarity in ORDER do
	table.insert(names, { (string.gsub(rarity, "^%l", string.upper)), "core", rarity })
end
buttons(3, names)

section("Day and night")
buttons(3, { { "Day", "day", "day" }, { "Night in 35 s", "day", "dusk" }, { "Night", "day", "night" }, { "Day in 10 s", "day", "dawn" }, { "Real time", "day", "real" } })

section("Start event")
buttons(3, { { "Thunderstorm", "event", "storm" }, { "Deep Freeze", "event", "freeze" }, { "Power Cut", "event", "dark" }, { "Gold Rush", "event", "gold" }, { "Meteors", "event", "meteor" } })
-- The displays left of the spawn. Walking there needs no server.
local displays = grid(2)
for i, entry in { { "See event cores", "EventCoreDisplay" }, { "See event robots", "EventRobotDisplay" } } do
	local button = makeButton(displays, entry[1])
	button.LayoutOrder = i
	button.Activated:Connect(function()
		local display, character = workspace:FindFirstChild(entry[2]), player.Character
		if display and character then
			character:PivotTo(CFrame.new(display:GetAttribute("Entrance")))
		end
	end)
end

section("Go to")
buttons(3, { { "Home", "go", "Home" }, { "Forest", "go", "Forest" }, { "Lake", "go", "Lake" }, { "Swamp", "go", "Swamp" }, { "Jungle", "go", "Jungle" }, { "Coral Reef", "go", "Coral Reef" } })

section("Start over")
careful("Become a new player", "new")

local function flip()
	panel.Visible = not panel.Visible
	toggle.Text = panel.Visible and "Close (P)" or "Admin (P)"
end
toggle.Activated:Connect(flip)
UserInputService.InputBegan:Connect(function(input, used)
	if not used and input.KeyCode == Enum.KeyCode.P then
		flip()
	end
end)
gui.Parent = player:WaitForChild("PlayerGui")
