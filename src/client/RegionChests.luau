-- The chest of a region opens once (Rules.openChest). One that this player has emptied is dark, and says so
-- before anybody presses.
local CollectionService = game:GetService("CollectionService")

local State = require(script.Parent.State)
local Layout = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Layout"))

local DARK = Color3.fromRGB(58, 58, 66)

local RegionChests = {}

local function look(chest)
	local profile = State.get()
	local key = chest:GetAttribute("SpotId")
	if not profile or not profile.chests[key] or not Layout.regionOf(key) then
		return
	end
	for _, d in chest:GetDescendants() do
		if d:IsA("ProximityPrompt") then
			d.ActionText, d.ObjectText = "Empty", "Already opened"
		elseif d:IsA("PointLight") then
			d.Enabled = false
		elseif d:IsA("BasePart") and d.Name == "Glow" then
			d.Color, d.Material = DARK, Enum.Material.Metal
		end
	end
end

local function lookAtAll()
	for _, chest in CollectionService:GetTagged("Chest") do
		look(chest)
	end
end

function RegionChests.start()
	State.onChange(lookAtAll)
	CollectionService:GetInstanceAddedSignal("Chest"):Connect(look) -- it has come into sight
end

return RegionChests
