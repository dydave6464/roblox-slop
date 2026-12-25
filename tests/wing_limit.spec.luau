-- How much of a wing's Coin bonus counts (src/shared/WingLimit.luau), and that every income follows it.
local Bonus = require("../src/shared/Bonus")
local Catalog = require("../src/shared/Catalog")
local Economy = require("../src/shared/Economy")
local Monetization = require("../src/shared/Monetization")
local PlotIncome = require("../src/shared/PlotIncome")
local Profile = require("../src/shared/Profile")
local Purchases = require("../src/shared/Purchases")
local Rules = require("../src/shared/Rules")
local WingLimit = require("../src/shared/WingLimit")

local NOW = 1_700_000_000
local BEST = { crystal = 100, volcanic = 2000 } -- Diamond, Phoenix

-- A player with one more wing, which is worn.
local function wearing(wingType, mutation, stars)
	local p = Profile.new()
	local wing = { id = "w2", wingType = wingType, mutation = mutation or "normal", stars = stars or 0 }
	table.insert(p.wings, wing)
	p.nextItemId = 3
	p.equippedWing = wing.id
	return p, wing
end

-- What an ascension does to the planets.
local function ascend(p)
	p.unlocked = { crystal = true }
	p.ascension += 1
end

return function(t)
	local function counts(p, wingType, mutation, stars)
		return Rules.wingCoins(p, { wingType = wingType, mutation = mutation or "normal", stars = stars or 0 })
	end
	local function full(wingType, mutation, stars)
		return Rules.wingStats({ wingType = wingType, mutation = mutation, stars = stars }).coinMult
	end

	t.describe("The limit of a wing", function()
		t.it("is the best wing of the highest planet, without mutation and stars", function()
			local p, wing = wearing("phoenix", "corrupted", 2)
			t.expect(Rules.wingCoins(p, wing)).toBe(BEST.crystal)
			t.expect(WingLimit.planet(p, wing)).toBe("volcanic")
			t.expect(WingLimit.text(p, wing)).toBe("Full Coins from the Volcanic Planet on")
			p.coins = Catalog.planets.volcanic.unlockCost
			t.expect(Rules.unlockPlanet(p, "volcanic")).toBe(true)
			t.expect(Rules.wingCoins(p, wing)).toBe(2000 * 5 * 1.5 ^ 2)
			t.expect(WingLimit.planet(p, wing)).toBeNil()
			t.expect(WingLimit.text(p, wing)).toBeNil()
		end)
		t.it("takes a smaller wing of a later planet for what it is without mutation and stars", function()
			local p = Profile.new()
			t.expect(counts(p, "ember", "corrupted", 3)).toBe(40)
			t.expect(WingLimit.text(p, { wingType = "ember", mutation = "shiny", stars = 0 })).toBe("Full Coins from the Volcanic Planet on")
			-- nothing is missing of a Normal one, so nothing is said
			t.expect(counts(p, "ember")).toBe(40)
			t.expect(WingLimit.text(p, { wingType = "ember", mutation = "normal", stars = 0 })).toBeNil()
		end)
		t.it("knows an evolved wing by what its evolution needs", function()
			local p = Profile.new()
			-- of Crystal: Golem Cores and Glowing Crystals
			for _, wingType in { "advanced_mechanical", "prismatic" } do
				t.expect(counts(p, wingType, "shiny", 3)).toBe(full(wingType, "shiny", 3))
			end
			-- Titan Embers
			t.expect(counts(p, "solar", "shiny", 3)).toBe(18)
			t.expect(counts(p, "hellfire", "shiny", 3)).toBe(100)
			t.expect(counts(p, "galaxy", "shiny", 3)).toBe(100)
			p.reached = 2
			for _, wingType in { "solar", "hellfire", "galaxy" } do
				t.expect(counts(p, wingType, "shiny", 3)).toBe(full(wingType, "shiny", 3))
			end
		end)
		t.it("leaves speed and fight power alone", function()
			local p, wing = wearing("phoenix")
			t.expect(Rules.gunDamage(p, wing)).toBe(Catalog.wings.phoenix.power)
			t.expect(Rules.wingStats(wing).speed).toBe(Catalog.wings.phoenix.speed)
			t.expect(Rules.wingStats(wing).coinMult).toBe(2000)
		end)
		t.it("does not touch wings of a player's own planets", function()
			local p = Profile.new()
			for _, planetId in Catalog.planetOrder do
				p.unlocked[planetId] = true
				local own = { Catalog.planets[planetId].ancientWing }
				for _, drop in Catalog.bosses[Catalog.planets[planetId].boss].drops do
					table.insert(own, drop.wing)
				end
				for _, offer in Catalog.planets[planetId].nomad.wings do
					table.insert(own, offer.wingType)
				end
				for _, wingType in own do
					local evolution = Catalog.evolutions[wingType]
					for _, kind in { wingType, evolution and evolution.to } do
						t.expect(counts(p, kind, "corrupted", 3)).toBe(full(kind, "corrupted", 3))
						t.expect(WingLimit.text(p, { wingType = kind, mutation = "corrupted", stars = 3 })).toBeNil()
					end
				end
			end
		end)
		t.it("never holds a shop wing back that one can pay for at its stage", function()
			for wingType, def in Catalog.wings do
				if def.source == "shop" then
					local p = Profile.new()
					for id, planet in Catalog.planets do
						p.unlocked[id] = planet.unlockCost < def.price or nil
					end
					t.expect(counts(p, wingType, "corrupted", 3)).toBe(full(wingType, "corrupted", 3))
				end
			end
		end)
		t.it("leaves Mechanical and Fire Wings free and takes Void Wings for Volcanic ones", function()
			local p = Profile.new()
			for _, wingType in { "mechanical", "fire" } do
				t.expect(counts(p, wingType, "corrupted", 3)).toBe(full(wingType, "corrupted", 3))
				t.expect(WingLimit.text(p, { wingType = wingType })).toBeNil()
			end
			t.expect(counts(p, "void", "corrupted", 3)).toBe(BEST.crystal)
			p.reached = 2
			t.expect(counts(p, "void", "corrupted", 3)).toBe(full("void", "corrupted", 3))
		end)
		t.it("makes the Nebula Wings grow like the Fortune Wings, and never weaker than they are for sale", function()
			local own = Catalog.wings.nebula
			for grade, wingType in { "geode", "magma", "glacier", "blight", "eclipse" } do
				local like = Catalog.wings[wingType]
				local stats = Rules.wingStats({ wingType = "nebula", mutation = "normal", stars = 0, grade = grade })
				t.expect({ stats.speed, stats.power, stats.coinMult }).toEqual({
					math.max(own.speed, like.speed), math.max(own.power, like.power), math.max(own.coinMult, like.coinMult),
				})
			end
			-- one bought before it grew takes its size with the load
			local p = Profile.reconcile({
				version = 1, unlocked = { crystal = true, volcanic = true }, passes = { nebula = true, nebulaGranted = true },
				wings = { { id = "w2", wingType = "nebula", mutation = "normal", stars = 0 } }, nextItemId = 3,
			}, NOW)
			t.expect(Rules.wingStats(p.wings[1]).coinMult).toBe(300)
		end)
		t.it("can be told of a wing that the shop only offers", function()
			local p = Profile.new()
			t.expect(WingLimit.text(p, { wingType = "void" })).toBe("Full Coins from the Volcanic Planet on")
			p.reached = 2
			t.expect(WingLimit.text(p, { wingType = "void" })).toBeNil()
		end)
		t.it("does not hold for the wings of Robux, of the map, of events and of the start", function()
			local p = Profile.new()
			for wingType, def in Catalog.wings do
				if def.source == "robux" or def.source == "map" or def.source == "start" then
					t.expect(counts(p, wingType, "corrupted", 3)).toBe(full(wingType, "corrupted", 3))
				end
			end
			t.expect(counts(p, "pathfinder")).toBe(150) -- more than Crystal's best
			-- an event wing, a kind that does not exist yet
			Catalog.wings.test_event = { name = "Test Wings", rarity = "exclusive", speed = 90, power = 40, coinMult = 9000, source = "event" }
			local coins, all = counts(p, "test_event", "shiny", 1), full("test_event", "shiny", 1)
			Catalog.wings.test_event = nil
			t.expect(coins).toBe(all)
		end)
		t.it("counts every wing in full on the last planet", function()
			local p = Profile.new()
			for _, id in Catalog.planetOrder do
				p.unlocked[id] = true
			end
			for wingType in Catalog.wings do
				t.expect(counts(p, wingType, "corrupted", 3)).toBe(full(wingType, "corrupted", 3))
			end
		end)
	end)

	t.describe("The highest planet ever", function()
		t.it("stays after an ascension, also through the store", function()
			local p, wing = wearing("phoenix")
			p.coins = Catalog.planets.volcanic.unlockCost
			Rules.unlockPlanet(p, "volcanic")
			ascend(p)
			t.expect(Rules.wingCoins(p, wing)).toBe(2000)
			p = Profile.reconcile(Profile.toSave(p), NOW)
			t.expect(p.unlocked).toEqual({ crystal = true })
			t.expect(p.reached).toBe(2)
			t.expect(Rules.wingCoins(p, wing)).toBe(2000)
		end)
		t.it("comes from the unlocked planets for an older save", function()
			t.expect(Profile.reconcile({ unlocked = { crystal = true, volcanic = true } }, NOW).reached).toBe(2)
			t.expect(Profile.reconcile({}, NOW).reached).toBe(1)
			t.expect(Profile.new().reached).toBe(1)
		end)
		t.it("keeps the number of a newer version and repairs a broken one", function()
			t.expect(Profile.reconcile({ reached = 5 }, NOW).reached).toBe(5)
			t.expect(counts(Profile.reconcile({ reached = 5 }, NOW), "phoenix", "shiny", 1)).toBe(full("phoenix", "shiny", 1))
			for _, bad in { 0 / 0, math.huge, -3, 0, "volcanic", true } do
				t.expect(Profile.reconcile({ reached = bad }, NOW).reached).toBe(1)
			end
		end)
	end)

	t.describe("A lent wing on Crystal", function()
		-- the same player with a Normal one of Crystal's best wings
		local lent, wing = wearing("phoenix", "corrupted", 3)
		local own = wearing("diamond")
		local function same(a, b)
			t.expect(a / b).toBeCloseTo(1, 1e-9)
		end

		t.it("sells, mines and meditates like the best one of Crystal", function()
			same(Economy.activePerMinute(lent), Economy.activePerMinute(own))
			same(Rules.meditationRate(lent), Rules.meditationRate(own))
			lent.minerals.quartz, own.minerals.quartz = 10, 10
			same(Rules.sellAll(lent), Rules.sellAll(own))
		end)
		t.it("gets the Coin packs of its stage: the amount shown is the amount paid", function()
			for packId in Monetization.packs do
				local shown = Rules.coinPackAmount(lent, packId)
				same(shown, Rules.coinPackAmount(own, packId))
				local before = lent.coins
				Purchases.open(lent, packId, shown)
				Purchases.close(lent, packId, true)
				t.expect((Rules.applyReceipt(lent, "receipt " .. packId, packId, NOW))).toBe(shown)
				t.expect(lent.coins - before).toBe(shown)
			end
		end)
		t.it("earns no more on the plot, until its owner has the planet", function()
			lent.plot, own.plot = { ["1"] = wing.id }, { ["1"] = "w2" }
			same(PlotIncome.incomes(lent).total, PlotIncome.incomes(own).total)
			t.expect(PlotIncome.incomes(lent).total > 0).toBe(true)
			local later = table.clone(lent)
			later.reached = 2 -- after an ascension
			same(PlotIncome.incomes(later).total / PlotIncome.incomes(lent).total, full("phoenix", "corrupted", 3) / 100)
			lent.plot, own.plot = {}, {}
		end)
		t.it("earns no more while the player is away", function()
			Rules.markLeft(lent, NOW)
			Rules.markLeft(own, NOW)
			same(lent.leftRate, own.leftRate)
			same(lent.leftRate, Rules.meditationRate(Bonus.lasting(own)))
			same(Rules.offlinePay(lent, NOW + 7200).coins, Rules.offlinePay(own, NOW + 7200).coins)
		end)
	end)
end
