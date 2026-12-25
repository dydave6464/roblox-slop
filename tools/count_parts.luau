-- Counts the loaded parts and the memory where the player is. Play mode, on the client:
--   STUDIO_FILE=<name>.rbxl python3 -I tools/studio.py lua tools/count_parts.luau Client
-- Run with Server instead it counts the whole world. Wait about 10 seconds after arriving, so that
-- loading and unloading have finished. The limit in open space is 1,500 (without characters).
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Stats = game:GetService("Stats")

local function partsIn(root)
	local count = 0
	for _, d in root:GetDescendants() do
		if d:IsA("BasePart") and not d:IsA("Terrain") then
			count += 1
		end
	end
	return count
end

local lines = {}
local player = Players.LocalPlayer
local character = player and player.Character
if character then
	local at = character:GetPivot().Position
	table.insert(lines, string.format("Character at %d, %d, %d", at.X, at.Y, at.Z))
end

local characters = 0
for _, other in Players:GetPlayers() do
	if other.Character then
		characters += partsIn(other.Character)
	end
end
local total = partsIn(workspace)
table.insert(lines, string.format("Parts: %d, of them %d in characters: %d for the limit", total, characters, total - characters))

for _, child in workspace:GetChildren() do
	if child.Name == "World" then
		for _, region in child:GetChildren() do
			table.insert(lines, string.format("  World.%s: %d", region.Name, partsIn(region)))
		end
	else
		local count = partsIn(child) + (if child:IsA("BasePart") and not child:IsA("Terrain") then 1 else 0)
		if count > 0 then
			table.insert(lines, string.format("  %s: %d", child.Name, count))
		end
	end
end
table.insert(lines, string.format("Memory: %d MB (%s)", Stats:GetTotalMemoryUsageMb(), if RunService:IsClient() then "client" else "server"))
return table.concat(lines, "\n")
