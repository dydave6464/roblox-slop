-- Every wing trail comes from one place only and is drawn once: two sources with one id would leave whoever
-- has the first with nothing for the second.
local fs = require("@lune/fs")

local Ascension = require("../src/shared/Ascension")
local Assets = require("../src/shared/Assets")
local Book = require("../src/shared/Book")
local Catalog = require("../src/shared/Catalog")
local Explore = require("../src/shared/Explore")
local Layout = require("../src/shared/Layout")
local MapView = require("../src/shared/MapView")
local Profile = require("../src/shared/Profile")

local LAST = Ascension.planet()
local NOW = 1_700_000_000

-- Somebody who has found every place, and may ascend.
local function ready(profile)
	for _, id in Layout.placeOrder do
		profile.places[id] = true
	end
	for _, id in Layout.spotIds do
		profile.discovered[id] = true
	end
	for _, id in Catalog.planetOrder do
		profile.unlocked[id] = true
	end
	profile.coins = 1e36
	profile.defeatedSince[Catalog.planets[LAST].boss] = 9
	return profile
end

-- { { from, id } }, each as the game itself gives it
local function sources()
	local list = {}
	local function add(from, given)
		if given and given.trail then
			table.insert(list, { from = from, id = given.trail })
		end
	end
	local p = ready(Profile.new())
	for _, reward in MapView.rewards(p) do
		add(`the map at {reward.step}`, assert(Explore.claimMapReward(p, reward.step)))
	end
	for _, step in Book.steps do
		add(`the book at {step.entries}`, step.reward)
	end
	for code, entry in require("../src/server/CodeList") do
		add(`the code {code}`, entry.reward)
	end
	local fresh = Profile.new()
	for count = 1, 12 do
		add(`ascension {count}`, assert(Ascension.ascend(ready(fresh), count, NOW)))
	end
	return list
end

-- The ids WingVisuals draws, as they are written: a table would hide one that stands there twice.
local function drawings()
	local block = assert(string.match(fs.readFile("src/client/WingVisuals.luau"), "\nlocal TRAILS = (%b{})"))
	local count = {}
	for id in string.gmatch(block, "\n\t([%w_]+) = {") do
		count[id] = (count[id] or 0) + 1
	end
	return count
end

return function(t)
	t.describe("Wing trails", function()
		t.it("have one source each", function()
			local from = {}
			for _, source in sources() do
				t.expect(`{source.id}: {from[source.id] or source.from}`).toBe(`{source.id}: {source.from}`)
				from[source.id] = source.from
			end
			t.expect(from.starfall).toBe("the map at 24")
			t.expect(from.comet).toBe("ascension 1")
		end)

		t.it("have exactly one drawing each, and nothing is drawn that nobody can get", function()
			local wanted = {}
			for _, source in sources() do
				wanted[source.id] = 1
			end
			t.expect(drawings()).toEqual(wanted)
		end)

		t.it("of the map have a name, and an icon that exists", function()
			local icons = string.match(fs.readFile("src/client/StarMap.luau"), "\nlocal REWARD_ICONS = (%b{})")
			local p = ready(Profile.new())
			for _, reward in MapView.rewards(p) do
				local icon = string.match(icons, `%[{reward.step}%] = "([%w_]+)"`)
				t.expect(Assets.icons[icon] ~= nil).toBe(true)
				local id = (Explore.claimMapReward(p, reward.step) :: any).trail
				if id then
					t.expect(icon).toBe("trail_" .. id)
					t.expect(string.match(reward.name, " trail$")).toBe(" trail")
				end
			end
			t.expect(MapView.rewards(p)[6].name).toBe("Starfall trail")
		end)

		t.it("of the map and the first ascension are two, whichever comes first", function()
			for _, order in { { "map", "ascension" }, { "ascension", "map" } } do
				local p = Profile.new()
				local given = {}
				for _, one in order do
					ready(p)
					given[one] = if one == "map" then assert(Explore.claimMapReward(p, 24)) else assert(Ascension.ascend(p, 1, NOW))
				end
				t.expect(given.map.trail).toBe("starfall")
				t.expect(given.ascension.trail).toBe("comet")
				t.expect(p.trails).toEqual({ starfall = true, comet = true })
				t.expect(Profile.reconcile(p, NOW).trails).toEqual({ starfall = true, comet = true })
				-- the map's is put on at once, the ascension's only if none is worn
				t.expect(p.trail).toBe("starfall")
			end
		end)
	end)
end
