-- The cards on the screen: money, buying speed, the cores that hatch; and as plain text short messages and the way home.
-- Room for more robots is sold at the wooden sign outside the plot (Main).
-- The server checks every action again, so nothing here decides the game.
local CollectionService = game:GetService("CollectionService")
local ContentProvider = game:GetService("ContentProvider")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local player = Players.LocalPlayer
local Shared = ReplicatedStorage:WaitForChild("Game")
local short = require(Shared:WaitForChild("Short"))
local Hatch = require(Shared:WaitForChild("Hatch"))
local Ui = require(Shared:WaitForChild("Ui"))
local make = Ui.make

local gui = Ui.screen("Hud", 1)

-- Red edges while a robot is after the player, up to the real edge of the screen, also beside a notch
local edges = make("ScreenGui", nil, { Name = "ChaseEdges", ResetOnSpawn = false, ScreenInsets = Enum.ScreenInsets.None })
local glow = make("Frame", edges, { Name = "Chase", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Visible = false, ZIndex = 0 })
for _, edge in { { UDim2.fromScale(1, 0.16), UDim2.fromScale(0, 0), 90 }, { UDim2.fromScale(1, 0.16), UDim2.fromScale(0, 0.84), -90 }, { UDim2.fromScale(0.1, 1), UDim2.fromScale(0, 0), 0 }, { UDim2.fromScale(0.1, 1), UDim2.fromScale(0.9, 0), 180 } } do
	local side = make("Frame", glow, { Size = edge[1], Position = edge[2], BackgroundColor3 = Color3.fromRGB(255, 42, 42), BorderSizePixel = 0 })
	make("UIGradient", side, { Rotation = edge[3], Transparency = NumberSequence.new(0.45, 1) })
end

-- The column on the left

local column = make("Frame", gui, { Name = "Cards", BackgroundTransparency = 1, Size = UDim2.fromOffset(190, 300) })
make("UIListLayout", column, { Padding = UDim.new(0, 9), SortOrder = Enum.SortOrder.LayoutOrder })
local columnScale = make("UIScale", column, {})

local moneyCard, moneyFace = Ui.card(column, nil, 58)
Ui.icon(moneyFace, "cash", 42, 1)
local money = Ui.text(moneyFace, 28, 2)
local rate = Ui.text(moneyFace, 17, 3, Color3.fromRGB(44, 154, 60))

local function shopCard(order, icon)
	local outside, face = Ui.card(column, 178, 60, true)
	outside.LayoutOrder = order
	Ui.icon(face, icon, 42, 1)
	local price = Ui.text(face, 23, 2)
	return outside, face, price
end
moneyCard.LayoutOrder = 1
local _, speedFace, speedPrice = shopCard(2, "speed")
local coreCard, coreFace, coreTime = shopCard(3, "egg")
local badge = make("TextLabel", coreCard, {
	Name = "Count", AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -11, 0, 30), Size = UDim2.fromOffset(28, 28),
	BackgroundColor3 = Ui.Red, TextColor3 = Ui.White, Font = Ui.Font, TextSize = 18, ZIndex = 3,
})
make("UICorner", badge, { CornerRadius = UDim.new(1, 0) })

speedFace.Activated:Connect(function()
	Shared.BuySpeed:FireServer()
end)

-- The list of hatching cores, beside the column

local list = make("Frame", gui, { Name = "CoreList", BackgroundColor3 = Ui.White, AutomaticSize = Enum.AutomaticSize.XY, Visible = false, ZIndex = 4 })
make("UICorner", list, { CornerRadius = UDim.new(0, 18) })
make("UIStroke", list, { Color = Ui.Ink, Thickness = 3 })
make("UIPadding", list, { PaddingLeft = UDim.new(0, 14), PaddingRight = UDim.new(0, 14), PaddingTop = UDim.new(0, 10), PaddingBottom = UDim.new(0, 10) })
make("UIListLayout", list, { Padding = UDim.new(0, 4), SortOrder = Enum.SortOrder.LayoutOrder })
local listScale = make("UIScale", list, {})
local rows = {}
local opened = 0
coreFace.Activated:Connect(function()
	list.Visible = not list.Visible
	opened = os.clock()
end)

-- What the server says is hatching: { { title, at, ready } }. The cores themselves may be too far away to see.
local function cores()
	local ok, found = pcall(HttpService.JSONDecode, HttpService, player:GetAttribute("Cores") or "[]")
	return if ok then found else {}
end

local function showCores()
	local now, all = workspace:GetServerTimeNow(), cores()
	table.sort(all, function(a, b)
		return a.at < b.at
	end)
	local ready = false
	for i, core in all do
		ready = ready or core.ready == true
		local row = rows[i]
		if not row then
			local line = make("Frame", list, { BackgroundTransparency = 1, Size = UDim2.fromOffset(265, 34), LayoutOrder = i })
			Ui.icon(line, "egg", 28).Position = UDim2.fromOffset(0, 3)
			local name, time = Ui.text(line, 19), Ui.text(line, 19)
			name.AutomaticSize, name.Size, name.Position, name.TextTruncate = Enum.AutomaticSize.None, UDim2.new(1, -118, 1, 0), UDim2.fromOffset(38, 0), Enum.TextTruncate.AtEnd
			time.AutomaticSize, time.Size, time.Position, time.TextXAlignment = Enum.AutomaticSize.None, UDim2.new(0, 76, 1, 0), UDim2.new(1, -76, 0, 0), Enum.TextXAlignment.Right
			row = { line = line, name = name, time = time }
			rows[i] = row
		end
		row.line.Visible, row.name.Text = true, core.title
		row.time.Text = if core.ready then "Ready!" else Hatch.clock(core.at - now)
	end
	for i = #all + 1, #rows do
		rows[i].line.Visible = false
	end
	coreCard.Visible = #all > 0
	-- It closes by itself: it would be in the way while running
	list.Visible = list.Visible and #all > 0 and os.clock() - opened < 8 and not player:GetAttribute("Carrying")
	if #all > 0 then
		badge.Text = tostring(#all)
		coreTime.Text = if ready then "Open!" else Hatch.clock(all[1].at - now)
		coreFace.BackgroundColor3 = if ready then Ui.Yellow else Ui.White
	end
end

-- The middle: the way home, and short messages one at a time. Plain text, no cards (asked by the user on 2026-12-13)

local middle = make("Frame", gui, { Name = "Middle", AnchorPoint = Vector2.new(0.5, 0), BackgroundTransparency = 1, Size = UDim2.fromOffset(700, 110) })
make("UIListLayout", middle, { Padding = UDim.new(0, 6), HorizontalAlignment = Enum.HorizontalAlignment.Center, SortOrder = Enum.SortOrder.LayoutOrder })
local middleScale = make("UIScale", middle, {})
local way = Ui.plain(middle, 34, 1, Ui.Yellow)
local toast = Ui.plain(middle, 28, 2)
way.Visible, toast.Visible = false, false
local toastScale = make("UIScale", toast, {})

local shown = 0
local function say(text)
	shown += 1
	local mine = shown
	toast.Text, toast.Visible, toastScale.Scale = text, true, 0.8
	TweenService:Create(toastScale, TweenInfo.new(0.25, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
	task.delay(math.clamp(#text / 11, 2.5, 6), function()
		if shown == mine then
			toast.Visible = false
		end
	end)
end
Shared:WaitForChild("Notify").OnClientEvent:Connect(say)

Ui.onSize(function(scale, low)
	columnScale.Scale, listScale.Scale, middleScale.Scale = scale, scale, scale
	column.AnchorPoint = Vector2.new(0, if low then 0 else 0.5)
	column.Position = if low then UDim2.fromOffset(16, 56) else UDim2.new(0, 16, 0.5, -10)
	list.AnchorPoint = column.AnchorPoint
	list.Position = if low then UDim2.fromOffset(16 + 190 * scale, 56) else UDim2.new(0, 16 + 200 * scale, 0.5, 30)
	middle.Position = UDim2.new(0.5, 0, 0, if low then 58 else 84)
end)

gui.Parent = player:WaitForChild("PlayerGui")
edges.Parent = player.PlayerGui
task.spawn(function() -- all icons, so none of them comes too late
	local images = {}
	for name in Ui.Icons do
		table.insert(images, make("ImageLabel", nil, { Image = Ui.image(name) }))
	end
	ContentProvider:PreloadAsync(images)
end)

local function atHome()
	local root, frame = player.Character and player.Character.PrimaryPart, player:GetAttribute("LandFrame")
	local at = root and frame and frame:PointToObjectSpace(root.Position)
	return at and math.max(math.abs(at.X), math.abs(at.Z)) <= 110
end

local function update()
	local have, carrying = player:GetAttribute("Money") or 0, player:GetAttribute("Carrying")
	if player:GetAttribute("Speed") == nil then
		money.Text, rate.Text = "...", ""
	else
		money.Text = short(math.floor(have))
		rate.Text = "+" .. short(player:GetAttribute("Income") or 0) .. "/s"
	end
	local price = player:GetAttribute("SpeedPrice")
	speedPrice.Text = price and short(price) or "MAX"
	Ui.fill(speedFace, Ui.saved(have, price))
	speedFace.Active, speedFace.AutoButtonColor = price ~= nil, price ~= nil
	for _, prompt in CollectionService:GetTagged("SpacePrompt") do
		prompt.Enabled = not carrying and prompt:GetAttribute("LandId") == player:GetAttribute("LandId") and prompt:GetAttribute("Filled") == true
	end
	for _, prompt in CollectionService:GetTagged("CorePrompt") do
		prompt.Enabled = player:GetAttribute("LandId") ~= nil and not carrying
	end
end
for _, name in { "Carrying", "LandId", "Money", "Income", "Speed", "SpeedPrice" } do
	player:GetAttributeChangedSignal(name):Connect(update)
end
for _, tag in { "CorePrompt", "SpacePrompt" } do
	CollectionService:GetInstanceAddedSignal(tag):Connect(update)
end
update()

local clock = 0
while true do
	local chased = player:GetAttribute("Chased") == true
	way.Visible = player:GetAttribute("Carrying") ~= nil and not atHome()
	way.Text = if chased then "Run home!" else "Bring it home"
	glow.Visible = chased
	clock += 1
	if clock % 3 == 1 then
		showCores()
	end
	task.wait(0.1)
end
