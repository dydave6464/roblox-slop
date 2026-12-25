-- The light of the world is the same whatever the file of the place brings: World sets all of it itself.
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local roblox = require("@lune/roblox")

local Color3 = roblox.Color3

-- World's own setupLighting, with the services given here; spoil = { text, other text } to put in its place. Answers its warnings.
local function setup(lighting, terrain, spoil)
	local source, warnings = fs.readFile("src/server/World.luau"), {}
	local first = assert(string.find(source, "local function setupLighting()", 1, true))
	local last = assert(string.find(source, "\nend\n", first, true))
	source = string.sub(source, first, last + 4)
	if spoil then
		local from, to = string.find(source, spoil[1], 1, true)
		assert(from and to, "no " .. spoil[1])
		source = string.sub(source, 1, from - 1) .. spoil[2] .. string.sub(source, to + 1)
	end
	local env = { Lighting = lighting, Workspace = { Terrain = terrain }, C = Color3.fromRGB, Instance = roblox.Instance, Enum = roblox.Enum, warn = function(text)
		table.insert(warnings, text)
	end }
	luau.load(luau.compile(source .. "\nsetupLighting()"), {
		debugName = "setupLighting",
		environment = setmetatable(env, { __index = getfenv() }),
	})()
	return warnings
end

local function fileOf(values, effects)
	local lighting, terrain = roblox.Instance.new("Lighting"), roblox.Instance.new("Terrain")
	for name, value in values do
		lighting[name] = value
	end
	for _, class in effects do
		roblox.Instance.new(class).Parent = lighting
	end
	return lighting, terrain
end

-- what a player sees of it, as text
local function look(lighting)
	local lines = {}
	for _, name in {
		"ClockTime", "GeographicLatitude", "Brightness", "Ambient", "OutdoorAmbient", "ColorShift_Top", "ColorShift_Bottom", "ShadowSoftness",
		"ExposureCompensation", "EnvironmentDiffuseScale", "EnvironmentSpecularScale", "GlobalShadows", "FogEnd",
	} do
		table.insert(lines, `{name} {lighting[name]}`)
	end
	for _, child in lighting:GetChildren() do
		local more = if child.ClassName == "ColorGradingEffect" then child.TonemapperPreset.Name elseif child.ClassName == "BloomEffect" then `{child.Intensity} {child.Size} {child.Threshold}` else ""
		table.insert(lines, `{child.ClassName} {child.Name} {more}`)
	end
	table.sort(lines)
	return table.concat(lines, "\n")
end

local EMPTY = { values = {}, effects = {} }
local FOREIGN = {
	values = {
		ClockTime = 6, GeographicLatitude = 41.7, Brightness = 5, Ambient = Color3.fromRGB(128, 128, 128), OutdoorAmbient = Color3.fromRGB(1, 2, 3),
		ColorShift_Top = Color3.fromRGB(0, 0, 90), ColorShift_Bottom = Color3.fromRGB(90, 0, 0), ShadowSoftness = 0.5, ExposureCompensation = 1,
		EnvironmentDiffuseScale = 0, EnvironmentSpecularScale = 1, GlobalShadows = false, FogEnd = 200,
	},
	effects = { "ColorGradingEffect", "BloomEffect", "ColorCorrectionEffect", "SunRaysEffect", "BlurEffect", "DepthOfFieldEffect", "Sky", "Atmosphere" },
}

return function(t)
	t.describe("The light of the world", function()
		t.it("is the same whatever the file brings, also after a second start", function()
			local plain, plainTerrain = fileOf(EMPTY.values, EMPTY.effects)
			setup(plain, plainTerrain)
			local foreign, terrain = fileOf(FOREIGN.values, FOREIGN.effects)
			foreign:FindFirstChildOfClass("ColorGradingEffect").TonemapperPreset = roblox.Enum.TonemapperPreset.Retro
			setup(foreign, terrain)
			t.expect(look(foreign)).toBe(look(plain))
			setup(foreign, terrain)
			t.expect(look(foreign)).toBe(look(plain))
			t.expect(#terrain:GetChildren()).toBe(1)
		end)
		t.it("is the one chosen from pictures", function()
			local lighting, terrain = fileOf(FOREIGN.values, FOREIGN.effects)
			setup(lighting, terrain)
			t.expect(lighting:FindFirstChildOfClass("ColorGradingEffect").TonemapperPreset.Name).toBe("Default")
			t.expect(lighting.GeographicLatitude).toBe(0)
			t.expect(lighting.ClockTime).toBe(14)
			t.expect(lighting.ShadowSoftness).toBeCloseTo(0.2, 1e-6)
			t.expect(lighting.ColorShift_Top == Color3.fromRGB(20, 16, 6)).toBe(true)
			t.expect(lighting.GlobalShadows).toBe(true)
		end)
		t.it("loses only what the engine does not know: the rest is set, and the world is built after it", function()
			local plain, plainTerrain = fileOf(EMPTY.values, EMPTY.effects)
			t.expect(#setup(plain, plainTerrain)).toBe(0)
			local all = string.split(look(plain), "\n")
			for _, case in {
				-- what is unknown, the line that is not as it would be, and whether an effect is gone
				{ "ClockTime", "ClockTime" },
				{ "ShadowSoftness", "ShadowSoftness" },
				{ "Threshold", "BloomEffect" },
				{ 'new("BloomEffect")', "BloomEffect", true },
				{ "TonemapperPreset.Default", "ColorGradingEffect", true },
				{ "CelestialBodiesShown" },
				{ "Cover" },
				{ 'new("Clouds")' },
				{ 'new("Sky")', "Sky", true },
				{ "TintColor" },
			} do
				local lighting, terrain = fileOf(FOREIGN.values, FOREIGN.effects)
				local warnings = setup(lighting, terrain, { case[1], if string.find(case[1], "new", 1, true) then 'new("NoSuchThing")' else "NoSuchThing" })
				t.expect(`{case[1]}: {#warnings}`).toBe(`{case[1]}: 1`)
				local now = string.split(look(lighting), "\n")
				for _, line in all do
					if not table.find(now, line) then
						t.expect(string.match(line, "^%w+")).toBe(case[2])
					end
				end
				t.expect(#now).toBe(#all - (if case[3] then 1 else 0))
			end
		end)
		t.it("has nothing else of ours that a start could sweep away", function()
			-- on the server only World puts something there; the mist of the Whisper Nebula is made by each client
			local found = {}
			for _, folder in { "src/server", "src/client", "src/shared" } do
				for _, file in fs.readDir(folder) do
					if string.find(fs.readFile(`{folder}/{file}`), "Parent = Lighting", 1, true) then
						table.insert(found, `{folder}/{file}`)
					end
				end
			end
			table.sort(found)
			t.expect(found).toEqual({ "src/client/PlaceFx.luau", "src/server/World.luau" })
		end)
	end)
end
