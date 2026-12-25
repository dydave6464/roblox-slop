-- Sets the streaming settings and the destroy height of the place in a Studio window, prints what is there
-- afterwards, and says what has to be set by hand. Edit mode only:
--   STUDIO_FILE=<name>.rbxl python3 -I tools/studio.py lua tools/place_settings.luau
-- or with STUDIO_MAIN=1 for the owner's place. The first line says which place it is.
-- They belong to the place, so they stay only once the place is saved in Studio.
local wanted = {
	{ "StreamingEnabled", true },
	{ "StreamingMinRadius", 256 },
	{ "StreamingTargetRadius", 1024 },
	{ "StreamingIntegrityMode", Enum.StreamingIntegrityMode.PauseOutsideLoadedArea },
	-- the default only unloads when memory runs low: places left behind would stay on the client
	{ "StreamOutBehavior", Enum.StreamOutBehavior.Opportunistic },
	-- the default of -500 would destroy a falling character before Flight's return from the void
	{ "FallenPartsDestroyHeight", -5000 },
}

local place = workspace :: any
local lines = { `Place: {game.Name} ({if game.PlaceId == 0 then "a local file" else game.PlaceId})` }

local function read(name)
	local ok, value = pcall(function()
		return place[name]
	end)
	return if ok then value else "cannot be read (" .. tostring(value) .. ")"
end

for _, setting in wanted do
	local name, value = setting[1], setting[2]
	local set, err = pcall(function()
		place[name] = value
	end)
	local now = read(name)
	local line = name .. ": " .. tostring(now)
	if now ~= value then
		line = "NOT SET " .. line .. ", wanted " .. tostring(value) .. (if set then "" else " (" .. tostring(err) .. ")")
	end
	table.insert(lines, line)
end

table.insert(lines, "Not changed, for information:")
for _, name in { "PredictiveStreamingMode", "StreamingAdaptiveRadius" } do
	table.insert(lines, name .. ": " .. tostring(read(name)))
end

-- Scripts can neither read nor set these two.
table.insert(lines, "BY HAND, in Properties of Workspace, before saving:")
table.insert(lines, "  ModelStreamingBehavior: set it to Improved")
table.insert(lines, "  EnableSLIMAvatars: set it to Disabled (Default leaves it to Roblox; it can hide other players' wings, auras and seated pose)")
table.insert(lines, "Not saved: save the place to keep them.")
return table.concat(lines, "\n")
