-- Says which biome the player walks into: its name and the cores found there, as plain text that goes away by itself.
-- Not while carrying a core: then the way home matters, and the player has just been in those biomes.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Game")
local Config = require(Shared:WaitForChild("Config"))
local Places = require(Shared:WaitForChild("Places"))
local Ui = require(Shared:WaitForChild("Ui"))
local make = Ui.make
local player = Players.LocalPlayer
local road = workspace:WaitForChild("Road")

local SECONDS = 3

local gui = Ui.screen("BiomeName", 1)
local box = make("CanvasGroup", gui, {
	Name = "Biome", AnchorPoint = Vector2.new(0.5, 0), BackgroundTransparency = 1, GroupTransparency = 1,
	Size = UDim2.fromOffset(700, 110), Visible = false,
})
make("UIListLayout", box, { Padding = UDim.new(0, 2), HorizontalAlignment = Enum.HorizontalAlignment.Center, SortOrder = Enum.SortOrder.LayoutOrder })
local size = make("UIScale", box, {})
local name, cores = Ui.plain(box, 54, 1), Ui.plain(box, 24, 2)
name.Name, cores.Name = "Title", "Cores"

local full = 1
Ui.onSize(function(scale, low)
	full = scale
	size.Scale = scale
	box.Position = UDim2.new(0.5, 0, 0, if low then 86 else 124) -- right below the messages of Hud, above the player's head
end)
gui.Parent = player:WaitForChild("PlayerGui")

local shown = 0
local function hide()
	shown += 1
	local mine = shown
	TweenService:Create(box, TweenInfo.new(0.3), { GroupTransparency = 1 }):Play()
	task.delay(0.3, function()
		if shown == mine then
			box.Visible = false
		end
	end)
end

local function show(biome)
	shown += 1
	local mine = shown
	name.Text, name.TextColor3 = biome, Places.Colors[biome] or Ui.White
	cores.Text = Places.cores(Config.Biomes[biome])
	box.Visible, size.Scale = true, full * 0.8
	TweenService:Create(box, TweenInfo.new(0.2), { GroupTransparency = 0 }):Play()
	TweenService:Create(size, TweenInfo.new(0.3, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = full }):Play()
	task.delay(SECONDS, function()
		if shown == mine then
			hide()
		end
	end)
end

local last -- the biome the player was in, also between two biomes
while true do
	local root = player.Character and player.Character.PrimaryPart
	local biome = root and Places.at(Config.Biomes, road:GetChildren(), root.Position)
	local frame = player:GetAttribute("LandFrame")
	local busy = player:GetAttribute("Carrying") ~= nil
	if biome and biome ~= last then
		last = biome
		if not busy then
			show(biome)
		end
	elseif root and frame and not biome then
		local at = frame:PointToObjectSpace(root.Position)
		if math.max(math.abs(at.X), math.abs(at.Z)) <= 110 then
			last = nil -- back home: the next trip says it again
		end
	end
	if busy and box.Visible and box.GroupTransparency == 0 then
		hide()
	end
	task.wait(0.2)
end
