-- Builds a hidden place with src/server/PlaceBuilder.luau under Lune's Roblox types.
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local roblox = require("@lune/roblox")
local PlaceRules = require("../../src/shared/PlaceRules")

local Places = {}

local env = {
	game = {
		GetService = function()
			return { Shared = { PlaceRules = PlaceRules, WorldLight = require("../../src/shared/WorldLight") } }
		end,
	},
	require = function(module)
		return module
	end,
}
for _, name in { "Instance", "CFrame", "Vector3", "Color3", "Enum", "ColorSequence", "NumberRange", "NumberSequence", "NumberSequenceKeypoint", "Vector2", "UDim2" } do
	env[name] = roblox[name]
end

local PlaceBuilder = luau.load(luau.compile(fs.readFile("src/server/PlaceBuilder.luau")), {
	debugName = "PlaceBuilder",
	environment = setmetatable(env, { __index = getfenv() }),
})()
Places.PlaceBuilder = PlaceBuilder

local built = {}
function Places.build(placeId)
	if not built[placeId] then
		local region = roblox.Instance.new("Model")
		PlaceBuilder.build(placeId, region)
		built[placeId] = region
	end
	return built[placeId]
end

function Places.parts(placeId)
	local parts = {}
	for _, d in Places.build(placeId):GetDescendants() do
		if d:IsA("BasePart") then
			table.insert(parts, d)
		end
	end
	return parts
end

return Places
