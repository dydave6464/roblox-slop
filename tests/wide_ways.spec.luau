-- The way to every goal on the wide lands, by calculation: wherever somebody comes in, lands or stands, what they are
-- told is true there, and something leads on. First Flight on the first planet, the compass and the daily quests on all.
local roblox = require("@lune/roblox")

local Catalog = require("../src/shared/Catalog")
local Explore = require("../src/shared/Explore")
local FirstFlight = require("../src/shared/FirstFlight")
local Layout = require("../src/shared/Layout")
local MapView = require("../src/shared/MapView")
local MineRules = require("../src/shared/MineRules")
local Profile = require("../src/shared/Profile")
local RegionRules = require("../src/shared/RegionRules")
local Rules = require("../src/shared/Rules")

local ORDER = { "mine", "sell", "pickaxe", "place", "collect", "fight" }
local MARGIN = 60 -- of FirstFlightUi: so far beyond the edge one is there
local SEEN = 180 -- studs over flat ground at which a mineral is before one's eyes
local LOADED = 256 -- StreamingMinRadius: so far around a player everything is there

local function distance(a, b): number
	return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2 + (a.z - b.z) ^ 2)
end

-- Everywhere one may stand or fly: { name, x, y, z }
local function spots(id: string)
	local P, out = Layout.planets[id], {}
	local function add(name: string, x: number, z: number, up: number)
		table.insert(out, { name = `{id}, {name}`, x = x, y = Layout.groundHeight(id, x, z) + up, z = z })
	end
	for angle = 0, 345, 15 do
		for _, far in { 100, 200, 300, 600, 900, 1200, 1450, P.landRadius + MARGIN - 1 } do
			local x, z = P.center.x + far * math.cos(math.rad(angle)), P.center.z + far * math.sin(math.rad(angle))
			for _, up in { 3, 60 } do
				add(`{angle} degrees, {far} out, {up} up`, x, z, up)
			end
		end
	end
	for _, region in P.regions do
		add(region.id, region.middle.x, region.middle.z, 3)
		for _, pad in region.pads do
			add(`pad of {region.id}`, pad.pos.x, pad.pos.z, 3)
		end
	end
	for _, pad in P.wilds.pads do
		add(`pad {pad.id}`, pad.pos.x, pad.pos.z, 3)
	end
	add("landing pad", P.pad.pos.x, P.pad.pos.z, 3)
	add("merchant", P.merchant.pos.x, P.merchant.pos.z, 3)
	return out
end

-- Every node of the planet, as Mining and the client know them.
local function nodesOf(id: string)
	local P, planet, ores, energy = Layout.planets[id], Catalog.planets[id], {}, {}
	local function add(lists)
		for tier, list in lists do
			for _, p in list do
				local mineral = if tier == "energy" then nil else planet.minerals[tier] or planet[tier]
				local given = { PlanetId = id, MineralId = mineral }
				table.insert(if mineral then ores else energy, {
					pos = p, CFrame = roblox.CFrame.new(p.x, p.y + 2, p.z), Size = roblox.Vector3.new(3, 4, 3),
					GetAttribute = function(_self, name)
						return given[name]
					end,
				})
			end
		end
	end
	add(P.nodes)
	for _, places in { P.regions, P.wilds.sights } do
		for _, place in places do
			add(place.nodes)
		end
	end
	return ores, energy
end

-- What FirstFlightUi finds of a kind.
local function find(nodes, spot, profile, name: string)
	local loaded = {}
	for _, node in nodes do
		if distance(node.pos, spot) <= LOADED then
			table.insert(loaded, node)
		end
	end
	local node, _, reach = MineRules.easiest(loaded, roblox.Vector3.new(spot.x, spot.y, spot.z), profile)
	return if node then { pos = node.pos, name = name, near = 30 } else nil, reach
end

local function at(step: string)
	local p = Profile.new()
	p.firstFlight.fly, p.firstFlight.crystal = true, true
	for _, id in ORDER do
		if id == step then
			break
		end
		p.firstFlight[id] = true
	end
	Explore.discover(p, "crystal")
	p.tracked = nil
	return p
end

return function(t)
	t.describe("First Flight from everywhere on the first planet", function()
		local ores, crystals = nodesOf("crystal")
		for _, step in ORDER do
			t.it(`{step}: the line is true, and an arrow, a button or the thing itself is there`, function()
				for _, spot in spots("crystal") do
					local ore, toOre = find(ores, spot, at(step), "Quartz")
					local energyNode, toEnergy = find(crystals, spot, at(step), "Energy Crystal")
					for _, coins in { 0, Catalog.pickaxes.iron.price } do
						for _, quartz in { 0, 5, Rules.backpackCapacity(at(step)) } do
							for _, energy in { 0, 5, 10 } do
								for _, state in { "idle", "cooldown", "warning", "active" } do
									if step ~= "fight" and state ~= "idle" then
										continue
									end
									local p = at(step)
									p.coins, p.minerals.quartz, p.energy.crystal = coins, if quartz > 0 then quartz else nil, energy
									local now = FirstFlight.next(p, true, true, { place = "crystal", at = spot, ore = ore, energy = energyNode, reach = { ore = toOre, energy = toEnergy }, plot = false, device = { state = state, progress = 0 } })
									local function wrong(why: string)
										error(`{spot.name}: "{now.text}": {why}`, 0)
									end
									local arrow = now.arrow
									local says = now.text
									if string.find(says, "^Tap a crystal") or string.find(says, "^Mine") then
										if not arrow or arrow.name == "Crystals" or distance(arrow.pos, spot) > SEEN then
											wrong("none is near")
										end
									elseif arrow and distance(arrow.pos, spot) > (arrow.near or MapView.HIDE_DISTANCE) then
										if string.find(says, "^Shoot") then
											wrong("not from here")
										end
									elseif not arrow and not now.button then
										wrong("nothing leads on")
									end
								end
							end
						end
					end
				end
			end)
		end
	end)

	t.describe("The daily quests on every wide planet", function()
		t.it("the compass leads from everywhere outside the heartland, to the merchant with a full backpack", function()
			for id, P in Layout.planets do
				for _, spot in spots(id) do
					local out = math.sqrt((spot.x - P.center.x) ^ 2 + (spot.z - P.center.z) ^ 2)
					if out > P.heartRadius and Layout.onLand(id, spot.x, spot.z) then
						local p = Profile.new()
						local empty = RegionRules.compass(p, spot)
						t.expect(if empty then spot.name else `{spot.name}: nothing`).toBe(spot.name)
						p.minerals.quartz = Rules.backpackCapacity(p)
						t.expect(RegionRules.compass(p, spot).pos).toEqual(P.merchant.pos)
					end
				end
			end
		end)
		t.it("a visit counts from everywhere on the land", function()
			for id in Layout.planets do
				for _, spot in spots(id) do
					t.expect(Explore.reachedPlanet(spot)).toBe(id)
				end
			end
		end)
	end)
end
