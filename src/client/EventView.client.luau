-- The card at the top: which event is on and where, or when the next one comes. Tap it for a little more.
-- The server puts the event in attributes of ReplicatedStorage.Game.
-- No percentages here (asked by the user on 2026-12-13). If cores or luck are ever sold for Robux, the odds must
-- be shown before buying.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Game")
local Config = require(Shared:WaitForChild("Config"))
local Hatch = require(Shared:WaitForChild("Hatch"))
local Ui = require(Shared:WaitForChild("Ui"))
local make = Ui.make
local player = Players.LocalPlayer

local gui = Ui.screen("EventLine", 2)
local top = make("Frame", gui, { Name = "Top", AnchorPoint = Vector2.new(0.5, 0), BackgroundTransparency = 1, Size = UDim2.fromOffset(500, 260) })
make("UIListLayout", top, { Padding = UDim.new(0, 9), HorizontalAlignment = Enum.HorizontalAlignment.Center, SortOrder = Enum.SortOrder.LayoutOrder })
local scale = make("UIScale", top, {})

local card, face = Ui.card(top, nil, 50, true)
card.LayoutOrder = 1
local icon = Ui.icon(face, "storm", 38, 1)
local line = Ui.text(face, 22, 2)

local more = make("Frame", top, { Name = "More", BackgroundColor3 = Ui.White, AutomaticSize = Enum.AutomaticSize.XY, LayoutOrder = 2, Visible = false })
make("UICorner", more, { CornerRadius = UDim.new(0, 18) })
make("UIStroke", more, { Color = Ui.Ink, Thickness = 3 })
make("UIPadding", more, { PaddingLeft = UDim.new(0, 18), PaddingRight = UDim.new(0, 18), PaddingTop = UDim.new(0, 12), PaddingBottom = UDim.new(0, 12) })
make("UIListLayout", more, { Padding = UDim.new(0, 4), SortOrder = Enum.SortOrder.LayoutOrder })
local title, where, robot = Ui.text(more, 23, 1), Ui.text(more, 18, 2), Ui.text(more, 18, 3)
local opened = 0
face.Activated:Connect(function()
	more.Visible = not more.Visible
	opened = os.clock()
end)

Ui.onSize(function(size, low)
	scale.Scale = size
	top.Position = UDim2.new(0.5, 0, 0, if low then 7 else 12)
end)
gui.Parent = player:WaitForChild("PlayerGui")

while true do
	local now = workspace:GetServerTimeNow()
	local id, biome = Shared:GetAttribute("EventId"), Shared:GetAttribute("EventBiome")
	local event = Config.Traits[id or Shared:GetAttribute("NextId") or ""]
	card.Visible = event ~= nil
	-- It closes by itself: messages come in the same place
	more.Visible = more.Visible and event ~= nil and os.clock() - opened < 8 and not player:GetAttribute("Carrying")
	if event then
		icon.Image = Ui.image(id or Shared:GetAttribute("NextId"))
		title.Text = event.title
		robot.Text = "Special robot: " .. string.gsub(event.robot, "^%l", string.upper)
		if id then
			local opens = Shared:GetAttribute("EventStarts") - now
			line.Text = biome .. "  " .. Hatch.clock(if opens > 0 then opens else Shared:GetAttribute("EventEnds") - now)
			where.Text = if opens > 0 then "Opens soon in the " .. biome else "In the " .. biome .. " right now"
			face.BackgroundColor3 = Ui.Yellow
		else
			line.Text = Hatch.clock(Shared:GetAttribute("NextStarts") - now)
			where.Text = "Comes in " .. line.Text
			face.BackgroundColor3 = Ui.White
		end
	end
	task.wait(0.25)
end
