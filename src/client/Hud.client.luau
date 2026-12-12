-- Shows money and messages, and hides buttons the player can't use right now.
-- The server checks every action again, so nothing here decides the game.
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local player = Players.LocalPlayer

local function short(n)
	for _, unit in { { 1e12, "T" }, { 1e9, "B" }, { 1e6, "M" }, { 1e3, "K" } } do
		if n >= unit[1] then
			return string.format("%.1f%s", math.floor(n / unit[1] * 10) / 10, unit[2])
		end
	end
	return tostring(n)
end

local gui = Instance.new("ScreenGui")
gui.Name = "Hud"
gui.ResetOnSpawn = false

local function makeLabel(name, y, height, color)
	local label = Instance.new("TextLabel")
	label.Name = name
	label.AnchorPoint = Vector2.new(0.5, 0)
	label.Position = UDim2.new(0.5, 0, 0, y)
	label.Size = UDim2.new(0.8, 0, 0, height)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.GothamBold
	label.TextScaled = true
	label.TextColor3 = color
	label.TextStrokeTransparency = 0.2
	label.Text = ""
	label.Parent = gui
	return label
end

local money = makeLabel("Money", 6, 40, Color3.fromRGB(120, 255, 140))
local hint = makeLabel("Hint", 50, 24, Color3.new(1, 1, 1))
local message = makeLabel("Message", 84, 34, Color3.fromRGB(255, 226, 92))

local faster = Instance.new("TextButton")
faster.Name = "Faster"
faster.AnchorPoint = Vector2.new(0, 0.5)
faster.Position = UDim2.new(0, 12, 0.4, 0)
faster.Size = UDim2.fromOffset(150, 64)
faster.Font = Enum.Font.GothamBold
faster.TextSize = 18
faster.TextColor3 = Color3.new(1, 1, 1)
faster.Parent = gui
local corner = Instance.new("UICorner")
corner.CornerRadius = UDim.new(0, 12)
corner.Parent = faster
faster.Activated:Connect(function()
	ReplicatedStorage.Game.BuySpeed:FireServer()
end)

gui.Parent = player:WaitForChild("PlayerGui")

local function update()
	local carrying, land = player:GetAttribute("Carrying"), player:GetAttribute("LandId")
	local power = player:GetAttribute("Power") or 0
	money.Text = string.format("$%s   +$%s/s   Power %s", short(player:GetAttribute("Money") or 0), short(player:GetAttribute("Income") or 0), short(power))
	if player:GetAttribute("Speed") == nil then
		hint.Text = "Loading your save..."
	else
		hint.Text = carrying and "Carry the core to your land and plug it into a dock" or ""
	end

	local speed, price = player:GetAttribute("Speed") or 16, player:GetAttribute("SpeedPrice")
	local canBuy = price ~= nil and (player:GetAttribute("Money") or 0) >= price
	faster.Text = price and string.format("Faster  $%s\nSpeed %d", short(price), speed) or string.format("Speed %d\nMAX", speed)
	faster.Active, faster.AutoButtonColor = canBuy, canBuy
	faster.BackgroundColor3 = canBuy and Color3.fromRGB(22, 128, 61) or Color3.fromRGB(75, 85, 99)

	for _, prompt in CollectionService:GetTagged("CorePrompt") do
		prompt.Enabled = land ~= nil and not carrying
	end
	for _, prompt in CollectionService:GetTagged("DockPrompt") do
		prompt.Enabled = carrying ~= nil and prompt:GetAttribute("LandId") == land
	end
	for _, tag in { "ToTeamPrompt", "TeamPrompt" } do
		for _, prompt in CollectionService:GetTagged(tag) do
			prompt.Enabled = not carrying and prompt:GetAttribute("LandId") == land and prompt:GetAttribute("Filled") == true
		end
	end
	for _, label in CollectionService:GetTagged("GuardLabel") do
		local line = label:FindFirstChild("Line2") -- may still be loading
		if line then
			line.TextColor3 = power >= label:GetAttribute("Power") and Color3.fromRGB(120, 255, 140) or Color3.fromRGB(255, 110, 100)
		end
	end
end

for _, name in { "Carrying", "LandId", "Money", "Income", "Power", "Speed", "SpeedPrice" } do
	player:GetAttributeChangedSignal(name):Connect(update)
end
for _, tag in { "CorePrompt", "DockPrompt", "ToTeamPrompt", "TeamPrompt", "GuardLabel" } do
	CollectionService:GetInstanceAddedSignal(tag):Connect(update)
end
update()

local shown = 0
ReplicatedStorage:WaitForChild("Game"):WaitForChild("Notify").OnClientEvent:Connect(function(text)
	shown += 1
	local mine = shown
	message.Text = text
	task.delay(5, function()
		if shown == mine then
			message.Text = ""
		end
	end)
end)
