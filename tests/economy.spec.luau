-- The yardstick M (src/shared/Economy.luau).
local process = require("@lune/process")
local serde = require("@lune/serde")

local Ascension = require("../src/shared/Ascension")
local Catalog = require("../src/shared/Catalog")
local Economy = require("../src/shared/Economy")
local Format = require("../src/shared/Format")
local Layout = require("../src/shared/Layout")
local Monetization = require("../src/shared/Monetization")
local Profile = require("../src/shared/Profile")
local Rules = require("../src/shared/Rules")

local function give(p, wingType, mutation)
	local w = { id = "w" .. p.nextItemId, wingType = wingType, mutation = mutation or "normal", stars = 0 }
	p.nextItemId += 1
	table.insert(p.wings, w)
	return w
end

return function(t)
	t.describe("Economy.activePerMinute", function()
		t.it("knows the minerals of the layout, field and hidden spots together", function()
			for id, planet in Layout.planets do
				local count = { special = #planet.nodes.special, uncommon = #planet.nodes.uncommon, common = #planet.nodes.common }
				for _, spot in planet.spots do
					for _, node in spot.nodes do
						count[node.tier] += 1
					end
				end
				t.expect(count).toEqual(Economy.NODES)
				t.expect(Catalog.planets[id] ~= nil).toBe(true)
			end
		end)
		t.it("grows with every planet, pickaxe and backpack level", function()
			local last = 0
			for _, planetId in { "crystal", "volcanic" } do
				for _, pickaxeId in Catalog.pickaxeOrder do
					local before = 0
					for level = 0, #Catalog.backpack.levels do
						local capacity = if level > 0 then Catalog.backpack.levels[level].capacity else Catalog.backpack.base
						local rate = Economy.minedPerMinute(planetId, pickaxeId, capacity)
						t.expect(rate >= before).toBe(true)
						before = rate
					end
				end
				local rusty = Economy.minedPerMinute(planetId, "rusty", 20)
				t.expect(rusty > last).toBe(true)
				last = rusty
			end
			for i = 2, #Catalog.pickaxeOrder do
				local a = Economy.minedPerMinute("volcanic", Catalog.pickaxeOrder[i - 1], 320)
				t.expect(Economy.minedPerMinute("volcanic", Catalog.pickaxeOrder[i], 320) >= a).toBe(true)
			end
		end)
		t.it("multiplies with everything the player has", function()
			local p = Profile.new()
			local plain = Economy.activePerMinute(p)
			p.equippedWing = give(p, "fire").id
			p.passes.coins2x = true
			p.ascension = 1
			p.live.friends = 0.2
			t.expect(Economy.activePerMinute(p) / plain).toBeCloseTo(6 * 2 * 1.5 * 1.2, 1e-6)
		end)
		t.it("takes the best unlocked planet", function()
			local p = Profile.new()
			local crystal = Economy.activePerMinute(p)
			p.unlocked.volcanic = true
			t.expect(Economy.activePerMinute(p) > 100 * crystal).toBe(true)
		end)
	end)

	t.describe("Economy.basePerMinute", function()
		t.it("leaves out wing, aura and live bonuses and keeps the profile as it is", function()
			local p = Profile.new()
			local plain = Economy.basePerMinute(p)
			t.expect(plain).toBeCloseTo(Economy.activePerMinute(p), 1e-6)
			local worn = give(p, "inferno", "shiny").id
			p.equippedWing = worn
			p.equippedAura = Rules.addAura(p, "storm_aura").id
			p.live.weather = 0.25
			t.expect(Economy.basePerMinute(p)).toBe(plain)
			p.passes.coins2x = true
			t.expect(Economy.basePerMinute(p)).toBeCloseTo(2 * plain, 1e-6)
			t.expect(p.equippedWing).toBe(worn)
			t.expect(p.live.weather).toBe(0.25)
		end)
		t.it("makes six wings as good as the worn one earn 5 % of M", function()
			local p = Profile.new()
			local wing = give(p, "magma")
			p.equippedWing = wing.id
			local plot = 6 * Economy.CUBE_SHARE * Economy.basePerMinute(p) * Rules.wingCoins(p, wing)
			t.expect(plot / Economy.activePerMinute(p)).toBeCloseTo(0.05, 1e-9)
		end)
	end)

	t.describe("Coin packs", function()
		t.it("never give less than before the yardstick", function()
			-- minutes x 2 common minerals of the highest planet x multiplier, at least the minimum
			for _, volcanic in { false, true } do
				for _, pickaxeId in Catalog.pickaxeOrder do
					for level = 0, #Catalog.backpack.levels do
						for _, pass in { false, true } do
							local p = Profile.new()
							p.unlocked.volcanic = volcanic or nil
							p.pickaxe, p.upgrades.backpack = pickaxeId, level
							p.passes.meditation2x = pass
							p.equippedWing = give(p, "fire").id
							for id, pack in Monetization.packs do
								local before = pack.minutes * 2 * (if volcanic then 5e6 else 100) * 6 * (if pass then 2 else 1)
								t.expect(Rules.coinPackAmount(p, id) >= math.max(pack.min, before)).toBe(true)
							end
						end
					end
				end
			end
		end)
	end)

	t.describe("Prices of the later planets", function()
		t.it("have a name for every amount up to the tenth ascension", function()
			local amounts = { Ascension.price(9) }
			for _, planet in Catalog.planets do
				table.insert(amounts, planet.unlockCost)
			end
			for _, pickaxe in Catalog.pickaxes do
				table.insert(amounts, pickaxe.price)
			end
			for _, amount in amounts do
				t.expect(string.find(Format.short(amount), "e", 1, true)).toBeNil()
				t.expect(amount % 1).toBe(0)
			end
		end)
	end)

	-- Whole players, in a process of its own. The seeds are
	-- fixed, so the same rules give the same numbers. The spec's limits get a tenth of slack, because these
	-- are averages of a few players.
	t.describe("The simulation of whole players", function()
		local run = process.exec("lune", { "run", "tools/economy.luau", "check" })
		local result = if run.ok then serde.decode("json", run.stdout) else error("tools/economy.luau failed: " .. run.stderr, 0)
		local targets = Economy.targets

		local function within(value, range)
			local ok = value >= range[1] / 1.1 and value <= range[2] * 1.1
			t.expect(if ok then "within" else `{value} is not in {range[1]} to {range[2]}`).toBe("within")
		end
		t.it("reaches the first pickaxe and Volcanic in time", function()
			within(result.firstPickaxe, targets.firstPickaxeMinutes)
			within(result.planets[1], targets.volcanicHours)
		end)
		t.it("takes longer for each planet, but not too long", function()
			for i = 2, #result.planets do
				within(result.planets[i] / result.planets[i - 1], targets.nextPlanetFactor)
			end
			for _, hours in result.planets do
				within(hours, { 0, targets.longestStepHours })
			end
			within(result.ascension, { 0, targets.longestStepHours })
		end)
		t.it("earns what Economy says, at every stage", function()
			t.expect(#result.stages).toBe(25)
			for _, stage in result.stages do
				within(stage.model / stage.simulated, { 0.9, 1.1 })
			end
		end)
		t.it("pays less for flying from one Drift Chest to the next than for mining", function()
			for _, tour in result.tours do
				t.expect(tour.count > 100).toBe(true)
				t.expect(tour.perMinute < 1).toBe(true)
			end
		end)
		t.it("has something new to buy at least every 90 minutes of play or so on each planet from Volcanic on", function()
			t.expect(#result.spans).toBe(5)
			for i = 2, #result.spans do
				within(result.spans[i], { 0, targets.purchaseMinutes })
			end
		end)
		t.it("lets nobody shoot longer than five minutes at a new planet's guardian", function()
			for planetId in Catalog.planets do
				within(result.guardians[planetId], { 0, targets.guardianSeconds })
			end
		end)
		t.it("has no purchase inside a planet's stage that is a leap, and a leap at each planet", function()
			for _, jump in result.jumps do
				within(jump.times, if jump.kind == "planet" then targets.planetJump else { 1, targets.purchaseJump })
			end
		end)
	end)
end
