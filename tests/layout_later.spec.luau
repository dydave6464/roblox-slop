-- The wide ground of a planet is made when somebody asks for it, or before that in small steps (Layout.prepare). These
-- specs load a Layout of their own, because the other specs have asked theirs already.
local wide = require("./helpers/wide")
local Whole = require("../src/shared/Layout") :: any

local KEYS = { "relief", "regions", "wilds", "keepOut" }

local function made(P): string
	local list = {}
	for _, key in KEYS do
		if rawget(P, key) ~= nil then
			table.insert(list, key)
		end
	end
	return table.concat(list, " ")
end

local function halfPrepared(Layout, id: string, steps: number)
	local job = coroutine.create(function()
		Layout.prepare(id, nil, coroutine.yield)
	end)
	for _ = 1, steps do
		coroutine.resume(job)
	end
end

return function(t)
	t.describe("The wide ground of the planets", function()
		t.it("is not made by loading Layout, nor by the modules that everybody loads with it", function()
			local load = wide()
			local Layout = load("Layout")
			for _, name in { "Rules", "Explore", "FlightRules", "RegionRules", "MapView", "FirstFlight", "SoundRules", "EventRules" } do
				load(name)
			end
			for _, P in Layout.planets do
				t.expect(made(P)).toBe("")
				t.expect(P.pad ~= nil and P.nodes ~= nil and P.nothing == nil).toBe(true)
			end
		end)
		t.it("is made for the planet that is asked for, as far as it is needed", function()
			local Layout = wide()("Layout")
			t.expect(Layout.groundHeight("frozen", Layout.planets.frozen.center.x + 700, Layout.planets.frozen.center.z)).toBe(Whole.groundHeight("frozen", Whole.planets.frozen.center.x + 700, Whole.planets.frozen.center.z))
			t.expect(made(Layout.planets.frozen)).toBe("relief")
			t.expect(Layout.regionOf("toxic_hive_hills").name).toBe("Hive Hills")
			t.expect(made(Layout.planets.toxic)).toBe("relief regions")
			t.expect(Layout.regionOf("nowhere_at_all")).toBeNil()
			t.expect(made(Layout.planets.crystal) .. made(Layout.planets.volcanic) .. made(Layout.planets.celestial)).toBe("")
		end)
		t.it("is the same however it came about", function()
			local Layout = wide()("Layout")
			for i, id in { "toxic", "crystal", "volcanic", "celestial", "frozen" } do
				halfPrepared(Layout, id, i * 31) -- each stops somewhere else, while the others go on
			end
			for id, P in Layout.planets do
				local copy = table.clone(P) -- FarLand and PlanetBuilder take one
				t.expect(copy.keepOut).toEqual(Whole.planets[id].keepOut)
				t.expect(copy.regions).toEqual(Whole.planets[id].regions)
				t.expect(P.wilds).toEqual(Whole.planets[id].wilds)
			end
		end)
		t.it("comes in many steps, and only up to what is wanted", function()
			local Layout = wide()("Layout")
			for id, P in Layout.planets do
				local steps = 0
				local function count()
					steps += 1
				end
				Layout.prepare(id, "relief", count)
				t.expect(made(P)).toBe("relief")
				Layout.prepare(id, nil, count)
				t.expect(made(P)).toBe("relief regions wilds keepOut")
				t.expect(steps > 60).toBe(true)
				local before = steps
				Layout.prepare(id, nil, count)
				t.expect(steps).toBe(before)
			end
			Layout.prepare("station", nil, error) -- has none
		end)
		t.it("says each time that it could not be made, and leaves the other planets alone", function()
			local Layout = wide({ OutlandsToxic = function(own)
				own.regions[2].nodes.common = 4000
			end })("Layout")
			for _ = 1, 2 do
				local ok, err = pcall(function()
					return Layout.planets.toxic.regions
				end)
				t.expect(ok).toBe(false)
				t.expect(string.find(tostring(err), "Layout: could not build the ground of toxic", 1, true) ~= nil).toBe(true)
			end
			t.expect(Layout.planets.toxic.relief ~= nil).toBe(true)
			t.expect(#Layout.planets.crystal.regions).toBe(4)
		end)
		t.it("takes its random numbers from no seed so long that they come near to repeating", function()
			-- Layout with its own generator, its draws counted for each seed
			local Layout = wide(nil, { Layout = function(source)
				local counted, found = string.gsub(source, "\nlocal function rng(%(seed%).-\nend\n)", [[

local function plain%1
Layout.plain, Layout.made = plain, {}
local function rng(seed)
	local own = { seed = seed, draws = 0 }
	local draw = plain(seed)
	table.insert(Layout.made, own)
	return function()
		own.draws += 1
		return draw()
	end
end
]])
				assert(found == 1, "Layout has another generator")
				return counted
			end })("Layout")
			for id in Layout.planets do
				Layout.prepare(id, nil, function() end)
			end
			local made = Layout.made
			t.expect(#made > 20).toBe(true)
			local near = {}
			for _, own in made do
				-- how many draws until a number comes for the second time: from there on all of them do
				local draw, seen, fresh = Layout.plain(own.seed), {}, 0
				local value = draw()
				while not seen[value] do
					seen[value] = true
					fresh += 1
					value = draw()
				end
				if own.draws > fresh * 0.75 then
					table.insert(near, `seed {own.seed}: {own.draws} draws, {fresh} until they repeat`)
				end
			end
			t.expect(table.concat(near, " | ")).toBe("")
		end)
	end)
end
