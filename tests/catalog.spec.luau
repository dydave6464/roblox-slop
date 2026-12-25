local Ascension = require("../src/shared/Ascension")
local Assets = require("../src/shared/Assets")
local Catalog = require("../src/shared/Catalog")
local PickaxeLooks = require("../src/shared/PickaxeLooks")

local function count(tbl)
	local n = 0
	for _ in tbl do
		n += 1
	end
	return n
end

return function(t)
	t.describe("Catalog planets", function()
		t.it("has crystal, volcanic, frozen, toxic and celestial", function()
			t.expect(count(Catalog.planets)).toBe(5)
			t.expect(Catalog.planets.crystal.unlockCost).toBe(0)
			t.expect(Catalog.planets.volcanic.unlockCost).toBe(11e9)
		end)
		t.it("has planet details", function()
			local c, v = Catalog.planets.crystal, Catalog.planets.volcanic
			t.expect(c.energyNodeHealth).toBe(40)
			t.expect(v.energyNodeHealth).toBe(12e3)
			t.expect(c.boss).toBe("crystal_golem")
			t.expect(v.boss).toBe("lava_titan")
			t.expect(c.ancientWing).toBe("ancient_shard")
			t.expect(v.ancientWing).toBe("ancient_magma")
			t.expect(c.order).toBe(1)
			t.expect(v.order).toBe(2)
			t.expect(c.minerals).toEqual({ common = "quartz", uncommon = "amethyst", special = "glowing_crystal" })
			t.expect(v.minerals).toEqual({ common = "basalt", uncommon = "obsidian", special = "lava_mineral" })
		end)
	end)

	t.describe("Catalog minerals", function()
		local expected = {
			quartz = { "crystal", "common", 100, 20, 15 },
			amethyst = { "crystal", "uncommon", 1.5e3, 350, 25 },
			glowing_crystal = { "crystal", "special", 30e3, 8500, 60 },
			basalt = { "volcanic", "common", 5e6, 5e3, 15 },
			obsidian = { "volcanic", "uncommon", 60e6, 35e3, 25 },
			lava_mineral = { "volcanic", "special", 500e6, 320e3, 60 },
		}
		for id, e in expected do
			t.it("has " .. id, function()
				local m = Catalog.minerals[id]
				t.expect(m.planet).toBe(e[1])
				t.expect(m.tier).toBe(e[2])
				t.expect(m.value).toBe(e[3])
				t.expect(m.health).toBe(e[4])
				t.expect(m.respawn).toBe(e[5])
				t.expect(m.name).toBeTruthy()
			end)
		end
		t.it("has one mineral of the outlands for each planet, worth between uncommon and special", function()
			for id, planet in Catalog.planets do
				local own, less, more = Catalog.minerals[planet.outland], Catalog.minerals[planet.minerals.uncommon], Catalog.minerals[planet.minerals.special]
				t.expect({ own.planet, own.tier }).toEqual({ id, "outland" })
				t.expect(own.value > less.value and own.value < more.value).toBe(true)
				t.expect(own.health > less.health and own.health < more.health).toBe(true)
				t.expect(own.respawn > less.respawn and own.respawn < more.respawn).toBe(true)
			end
		end)
		t.it("has exactly 20", function()
			t.expect(count(Catalog.minerals)).toBe(20)
		end)
	end)

	t.describe("Catalog pickaxes", function()
		local expected = {
			rusty = { 5, 1, 0 },
			iron = { 20, 2, 5e3 },
			steel = { 140, 3, 250e3 },
			plasma = { 1200, 5, 50e6 },
			magma_drill = { 8e3, 8, 20e9 },
			star_forge = { 30e3, 15, 5e12 },
			frost_cutter = { 180e3, 25, 1e18 },
			acid_drill = { 1.3e6, 35, 10e21 },
			nova_hammer = { 12e6, 60, 100e24 },
		}
		for id, e in expected do
			t.it("has " .. id, function()
				local p = Catalog.pickaxes[id]
				t.expect(p.power).toBe(e[1])
				t.expect(p.yield).toBe(e[2])
				t.expect(p.price).toBe(e[3])
			end)
		end
		t.it("has order matching ids", function()
			t.expect(Catalog.pickaxeOrder).toEqual({
				"rusty", "iron", "steel", "plasma", "magma_drill", "star_forge", "obsidian_forge", "lava_forge", "frost_cutter", "blizzard_cutter", "glacier_cutter",
				"aurora_cutter", "acid_drill", "slime_drill", "venom_drill", "plague_drill", "mutant_drill", "nova_hammer", "comet_hammer", "eclipse_hammer", "supernova_hammer",
			})
			t.expect(count(Catalog.pickaxes)).toBe(#Catalog.pickaxeOrder)
			for i, id in Catalog.pickaxeOrder do
				t.expect(Catalog.pickaxes[id].order).toBe(i)
			end
		end)
	end)

	t.describe("Catalog steps between the planets", function()
		local gates = {}
		for i, id in Catalog.planetOrder do
			local after = Catalog.planetOrder[i + 1]
			gates[i] = { from = Catalog.planets[id].unlockCost, to = if after then Catalog.planets[after].unlockCost else Ascension.price(0) }
		end
		t.it("each pickaxe and level is better in everything than the one before, and dearer", function()
			for i = 2, #Catalog.pickaxeOrder do
				local a, b = Catalog.pickaxes[Catalog.pickaxeOrder[i - 1]], Catalog.pickaxes[Catalog.pickaxeOrder[i]]
				t.expect(b.power >= 1.3 * a.power and b.yield > a.yield and b.price > a.price).toBe(true)
			end
			for _, list in { { Catalog.backpack.levels, "capacity" }, { Catalog.blast.levels, "bonus" } } :: { any } do
				for i = 2, #list[1] do
					local a, b = list[1][i - 1], list[1][i]
					t.expect(b[list[2]] > a[list[2]] and b.price > a.price).toBe(true)
				end
			end
		end)
		t.it("each planet from Volcanic on sells two pickaxes or more, a backpack and a blast at a cost one saves for", function()
			for i = 2, #gates do
				local gate = gates[i]
				local function saved(list): number -- those that cost 0.5 % to 45 % of the next gate
					local n = 0
					for _, item in list do
						n += if item.price >= 0.005 * gate.to and item.price <= 0.45 * gate.to then 1 else 0
					end
					return n
				end
				t.expect(saved(Catalog.pickaxes) >= 2).toBe(true)
				t.expect(saved(Catalog.backpack.levels) >= 1).toBe(true)
				t.expect(saved(Catalog.blast.levels) >= 1).toBe(true)
			end
		end)
		t.it("those without a model of their own have another one's, in their own colour", function()
			local seen = {}
			for id, pickaxe in Catalog.pickaxes do
				if pickaxe.model then
					t.expect(Catalog.pickaxes[pickaxe.model] ~= nil and Catalog.pickaxes[pickaxe.model].model == nil).toBe(true)
					local color = table.concat(pickaxe.color, " ")
					t.expect(seen[color]).toBeNil()
					seen[color] = id
				end
				t.expect(Assets.items[id]).toBe("pickaxe_" .. id)
				local tint = Assets.icons["pickaxe_" .. id].color -- as its light, a dark blade would be no picture
				t.expect(tint ~= nil).toBe(pickaxe.color ~= nil)
				local light = PickaxeLooks.lights(id)
				for i, part in tint or {} do
					t.expect(part).toBeCloseTo(light[i], 1e-6)
				end
			end
		end)
	end)

	t.describe("Catalog upgrades", function()
		t.it("backpack", function()
			t.expect(Catalog.backpack.base).toBe(20)
			t.expect(Catalog.backpack.levels).toEqual({
				{ capacity = 40, price = 2e3 },
				{ capacity = 80, price = 100e3 },
				{ capacity = 160, price = 25e6 },
				{ capacity = 320, price = 10e9 },
				{ capacity = 450, price = 350e12 },
				{ capacity = 640, price = 1e18 },
				{ capacity = 800, price = 24e18 },
				{ capacity = 1000, price = 100e18 },
				{ capacity = 1280, price = 2e22 },
				{ capacity = 1600, price = 1.4e24 },
				{ capacity = 2000, price = 11e24 },
				{ capacity = 2560, price = 2e26 },
				{ capacity = 3200, price = 40e27 },
				{ capacity = 4000, price = 400e27 },
			})
		end)
		t.it("blast", function()
			t.expect(Catalog.blast.levels).toEqual({
				{ bonus = 0.25, price = 1e6 },
				{ bonus = 0.45, price = 500e6 },
				{ bonus = 0.65, price = 1e11 },
				{ bonus = 0.85, price = 250e12 },
				{ bonus = 1.05, price = 1e17 },
				{ bonus = 1.25, price = 20e18 },
				{ bonus = 1.45, price = 1e21 },
				{ bonus = 1.65, price = 900e21 },
				{ bonus = 1.85, price = 8.5e24 },
				{ bonus = 2.05, price = 1e25 },
				{ bonus = 2.25, price = 90e27 },
			})
		end)
	end)

	t.describe("Catalog wings", function()
		-- speed, power, coinMult, rarity, source, price
		local expected = {
			starter = { 60, 10, 1, "common", "start" },
			mechanical = { 66, 14, 2, "common", "shop", 25e3 },
			fire = { 76, 24, 6, "rare", "shop", 20e6 },
			void = { 92, 45, 400, "legendary", "shop", 5e15 },
			shard = { 64, 13, 3, "common", "boss" },
			crystal_wings = { 74, 22, 8, "rare", "boss" },
			geode = { 88, 40, 25, "legendary", "boss" },
			diamond = { 100, 60, 100, "mythical", "boss" },
			ember = { 68, 16, 40, "common", "boss" },
			inferno = { 80, 28, 100, "rare", "boss" },
			magma = { 94, 50, 300, "legendary", "boss" },
			phoenix = { 104, 70, 2000, "mythical", "boss" },
			ancient_shard = { 90, 42, 30, "legendary", "craft" },
			ancient_magma = { 96, 52, 350, "legendary", "craft" },
			nebula = { 90, 40, 50, "exclusive", "robux" },
			pathfinder = { 98, 50, 150, "legendary", "map" },
		}
		for id, e in expected do
			t.it("has " .. id, function()
				local w = Catalog.wings[id]
				t.expect(w.speed).toBe(e[1])
				t.expect(w.power).toBe(e[2])
				t.expect(w.coinMult).toBe(e[3])
				t.expect(w.rarity).toBe(e[4])
				t.expect(w.source).toBe(e[5])
				t.expect(w.price).toBe(e[6])
				t.expect(w.name).toBeTruthy()
			end)
		end
		t.it("has 32 base wings plus 8 evolved", function()
			t.expect(count(Catalog.wings)).toBe(40)
		end)
		t.it("never exceeds the speed cap", function()
			for id, w in Catalog.wings do
				t.expect(w.speed <= Catalog.constants.speedCap).toBe(true)
			end
		end)
	end)

	t.describe("Catalog evolutions", function()
		local pairs_ = {
			mechanical = "advanced_mechanical",
			crystal_wings = "prismatic",
			fire = "solar",
			inferno = "hellfire",
			void = "galaxy",
			frozen = "absolute_zero",
			venom = "pandemic",
			starlight = "supernova",
		}
		for base, to in pairs_ do
			t.it(base .. " evolves to " .. to, function()
				t.expect(Catalog.evolutions[base].to).toBe(to)
				local b, e = Catalog.wings[base], Catalog.wings[to]
				t.expect(e.evolvedFrom).toBe(base)
				t.expect(e.source).toBe("evolve")
				t.expect(e.rarity).toBe(b.rarity)
				t.expect(e.price).toBeNil()
				t.expect(e.speed).toBeCloseTo(b.speed * 1.12, 1e-9)
				t.expect(e.power).toBeCloseTo(b.power * 1.30, 1e-9)
				t.expect(e.coinMult).toBeCloseTo(b.coinMult * 3, 1e-9)
			end)
		end
		t.it("costs", function()
			local e = Catalog.evolutions
			t.expect(e.mechanical).toEqual({ to = "advanced_mechanical", materials = { golem_core = 3 }, minerals = {}, coins = 500e3 })
			t.expect(e.crystal_wings).toEqual({ to = "prismatic", materials = { golem_core = 5 }, minerals = { glowing_crystal = 20 }, coins = 0 })
			t.expect(e.fire).toEqual({ to = "solar", materials = { titan_ember = 3 }, minerals = { lava_mineral = 10 }, coins = 0 })
			t.expect(e.inferno).toEqual({ to = "hellfire", materials = { titan_ember = 5 }, minerals = { lava_mineral = 20 }, coins = 0 })
			t.expect(e.void).toEqual({ to = "galaxy", materials = { golem_core = 5, titan_ember = 5 }, minerals = {}, coins = 2e15 })
		end)
		t.it("references existing ids", function()
			for base, e in Catalog.evolutions do
				t.expect(Catalog.wings[base]).toBeTruthy()
				t.expect(Catalog.wings[e.to]).toBeTruthy()
				for id in e.materials do
					t.expect(Catalog.materials[id]).toBeTruthy()
				end
				for id in e.minerals do
					t.expect(Catalog.minerals[id]).toBeTruthy()
				end
			end
		end)
	end)

	t.describe("Catalog mutations", function()
		local expected = {
			normal = { 80, 0, 1 },
			shiny = { 12, 0.03, 1.5 },
			charged = { 5, 0.06, 2 },
			celestial = { 2.5, 0.10, 3 },
			corrupted = { 0.5, 0.15, 5 },
		}
		for id, e in expected do
			t.it("has " .. id, function()
				local m = Catalog.mutations[id]
				t.expect(m.chance).toBe(e[1])
				t.expect(m.statBonus).toBe(e[2])
				t.expect(m.coinMult).toBe(e[3])
			end)
		end
		t.it("chances sum to 100", function()
			local sum = 0
			for _, m in Catalog.mutations do
				sum += m.chance
			end
			t.expect(sum).toBeCloseTo(100, 1e-9)
		end)
		t.it("order lists all", function()
			t.expect(Catalog.mutationOrder).toEqual({ "normal", "shiny", "charged", "celestial", "corrupted" })
		end)
	end)

	t.describe("Catalog bosses", function()
		t.it("crystal golem", function()
			local b = Catalog.bosses.crystal_golem
			t.expect(b.planet).toBe("crystal")
			t.expect(b.health).toBe(3000)
			t.expect(b.material).toBe("golem_core")
			t.expect(b.drops).toEqual({
				{ rarity = "common", chance = 35, wing = "shard" },
				{ rarity = "rare", chance = 15, wing = "crystal_wings" },
				{ rarity = "legendary", chance = 4.5, wing = "geode" },
				{ rarity = "mythical", chance = 0.5, wing = "diamond" },
			})
		end)
		t.it("lava titan", function()
			local b = Catalog.bosses.lava_titan
			t.expect(b.planet).toBe("volcanic")
			t.expect(b.health).toBe(16000)
			t.expect(b.material).toBe("titan_ember")
			t.expect(b.drops).toEqual({
				{ rarity = "common", chance = 35, wing = "ember" },
				{ rarity = "rare", chance = 15, wing = "inferno" },
				{ rarity = "legendary", chance = 4.5, wing = "magma" },
				{ rarity = "mythical", chance = 0.5, wing = "phoenix" },
			})
		end)
		t.it("drop chances sum to 55 and wings match rarity", function()
			for _, b in Catalog.bosses do
				local sum = 0
				for _, d in b.drops do
					sum += d.chance
					t.expect(Catalog.wings[d.wing].rarity).toBe(d.rarity)
				end
				t.expect(sum).toBeCloseTo(55, 1e-9)
				t.expect(Catalog.materials[b.material]).toBeTruthy()
				t.expect(Catalog.planets[b.planet]).toBeTruthy()
			end
		end)
	end)

	t.describe("Catalog cross references", function()
		t.it("planet ids resolve", function()
			for id, p in Catalog.planets do
				for _, mid in p.minerals do
					t.expect(Catalog.minerals[mid].planet).toBe(id)
				end
				t.expect(Catalog.bosses[p.boss].planet).toBe(id)
				t.expect(Catalog.wings[p.ancientWing]).toBeTruthy()
			end
		end)
	end)

	t.describe("Catalog constants", function()
		t.it("has the spec values", function()
			local c = Catalog.constants
			local base = {
				speedCap = 110,
				wingLimit = 60,
				fragmentChance = 0.02,
				hiddenFragmentMult = 2,
				fragmentsPerCraft = 5,
				energyToSummon = 10,
				bossCooldown = 180,
				minContribution = 0.05,
				starSpeed = 0.04,
				starPower = 0.15,
				starCoin = 1.5,
				maxStars = 3,
				guardianMinutes = 8,
				guardianMost = 1.5,
				chestMinutes = 3,
				chestRepeatSeconds = 600,
				chestRepeatFraction = 0.2,
				mineRange = 12,
				mineCooldown = 0.4,
				blastSight = 600,
			}
			for k, v in base do
				t.expect(c[k]).toBe(v)
			end
			t.expect(Catalog.wingLimitPass).toBe(120)
		end)
		t.it("has exactly the expected constants", function()
			t.expect(Catalog.constants).toEqual({
				speedCap = 110,
				wingLimit = 60,
				fragmentChance = 0.02,
				hiddenFragmentMult = 2,
				fragmentsPerCraft = 5,
				energyToSummon = 10,
				bossCooldown = 180,
				minContribution = 0.05,
				starSpeed = 0.04,
				starPower = 0.15,
				starCoin = 1.5,
				maxStars = 3,
				guardianMinutes = 8,
				guardianMost = 1.5,
				chestMinutes = 3,
				chestRepeatSeconds = 600,
				chestRepeatFraction = 0.2,
				regionChestMinutes = 0.25,
				mineRange = 12,
				mineCooldown = 0.4,
				blastSight = 600,
				energyRespawn = 30,
				bossExtraPlayerHealth = 0.5,
				bossDespawnSeconds = 30,
				bossUnhurtSeconds = 180,
				summonWarning = 5,
				telegraphSeconds = 1.5,
				backpackPassBonus = 100,
				auraLimit = 30,
				chestAuraChance = 0.05,
				meditationMineralMult = 2,
				meditationSeconds = 60,
				offlineFraction = 0.25,
				offlineCapMinutes = 480,
				auraPointSeconds = 10,
				auraRollSeconds = 60,
				plotCubes = 6,
				plotCubesAscension = 3,
				plotCubesPass = 12,
				plotCount = 12,
				tradeMaxItems = 6,
				aurasTradeable = false,
				tradeRange = 15,
				tradeCancelRange = 30,
				tradeRequestSeconds = 30,
				tradeCountdown = 5,
				receiptsKept = 100,
			})
		end)
		t.it("has the extra spec constants", function()
			local c = Catalog.constants
			t.expect(c.energyRespawn).toBe(30)
			t.expect(c.bossExtraPlayerHealth).toBe(0.5)
			t.expect(c.bossDespawnSeconds).toBe(30)
			t.expect(c.bossUnhurtSeconds).toBe(180)
			t.expect(c.summonWarning).toBe(5)
			t.expect(c.telegraphSeconds).toBe(1.5)
			t.expect(c.backpackPassBonus).toBe(100)
			t.expect(c.auraLimit).toBe(30)
			t.expect(c.chestAuraChance).toBe(0.05)
		end)
		t.it("materials", function()
			t.expect(Catalog.materials.golem_core.name).toBe("Golem Core")
			t.expect(Catalog.materials.titan_ember.name).toBe("Titan Ember")
		end)
	end)

	t.describe("Catalog auras", function()
		local expected = {
			ember_aura = { "common", 1.25, 50 },
			frost_aura = { "common", 1.5, 150 },
			storm_aura = { "rare", 2, 600 },
			venom_aura = { "rare", 2.5, 1500 },
			solar_aura = { "legendary", 4 },
			void_aura = { "legendary", 5 },
			galaxy_aura = { "mythical", 10 },
			whisper_aura = { "rare", 1.75 },
		}
		for id, e in expected do
			t.it("has " .. id, function()
				local a = Catalog.auras[id]
				t.expect(a.tier).toBe(e[1])
				t.expect(a.coinMult).toBe(e[2])
				t.expect(a.price).toBe(e[3])
				t.expect(a.name).toBeTruthy()
			end)
		end
		t.it("tiers", function()
			t.expect(Catalog.auraTiers).toEqual({
				{ tier = "common", chance = 4 },
				{ tier = "rare", chance = 1 },
				{ tier = "legendary", chance = 0.2 },
				{ tier = "mythical", chance = 0.02 },
			})
		end)
	end)
end
