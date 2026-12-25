-- Game data. Pure data, no Roblox services. Amounts are plain numbers.
local Catalog = {}

-- outland: the mineral that grows only in the regions round the heartland (shared/Outlands<Planet>).
-- nomad: what the Nomad may carry of a planet, for Coins or Aura points, never Robux (Explore).
Catalog.planets = {
	crystal = {
		name = "Crystal Planet",
		order = 1,
		unlockCost = 0,
		minerals = { common = "quartz", uncommon = "amethyst", special = "glowing_crystal" },
		outland = "star_opal",
		energyNodeHealth = 40,
		boss = "crystal_golem",
		ancientWing = "ancient_shard",
		nomad = {
			fragment = { price = 10e6, currency = "coins" },
			material = { price = 300, currency = "aura" },
			wings = { { wingType = "crystal_wings", price = 150e6, currency = "coins" } },
		},
	},
	volcanic = {
		name = "Volcanic Planet",
		order = 2,
		unlockCost = 11e9,
		minerals = { common = "basalt", uncommon = "obsidian", special = "lava_mineral" },
		outland = "fire_glass",
		energyNodeHealth = 12e3,
		boss = "lava_titan",
		ancientWing = "ancient_magma",
		nomad = {
			fragment = { price = 50e9, currency = "coins" },
			material = { price = 900, currency = "aura" },
			wings = {
				{ wingType = "fire", price = 800, currency = "aura" },
				{ wingType = "inferno", price = 500e9, currency = "coins" },
			},
		},
	},
	frozen = {
		name = "Frozen Planet",
		order = 3,
		unlockCost = 10e15,
		minerals = { common = "frost_ore", uncommon = "blue_ice", special = "ancient_robot_part" },
		outland = "aurora_ice",
		energyNodeHealth = 300e3,
		boss = "frost_guardian",
		ancientWing = "ancient_frost",
		nomad = {
			fragment = { price = 30e15, currency = "coins" },
			material = { price = 1800, currency = "aura" },
			wings = { { wingType = "frozen", price = 300e15, currency = "coins" } },
		},
	},
	toxic = {
		name = "Toxic Planet",
		order = 4,
		unlockCost = 1.2e21,
		minerals = { common = "slime_rock", uncommon = "acid_glass", special = "mutated_energy_stone" },
		outland = "amber_spore",
		energyNodeHealth = 1.8e6,
		boss = "blight_hydra",
		ancientWing = "ancient_toxic",
		nomad = {
			fragment = { price = 2e21, currency = "coins" },
			material = { price = 2700, currency = "aura" },
			wings = { { wingType = "venom", price = 20e21, currency = "coins" } },
		},
	},
	celestial = {
		name = "Celestial Planet",
		order = 5,
		unlockCost = 110e24,
		minerals = { common = "moon_silver", uncommon = "star_glass", special = "meteor_fragment" },
		outland = "comet_dust",
		energyNodeHealth = 13e6,
		boss = "star_warden",
		ancientWing = "ancient_star",
		nomad = {
			fragment = { price = 60e24, currency = "coins" },
			material = { price = 3600, currency = "aura" },
			wings = { { wingType = "starlight", price = 600e24, currency = "coins" } },
		},
	},
}

-- The planets as they are reached, the first one open from the start.
Catalog.planetOrder = {}
for id in Catalog.planets do
	table.insert(Catalog.planetOrder, id)
end
table.sort(Catalog.planetOrder, function(a, b)
	return Catalog.planets[a].order < Catalog.planets[b].order
end)

Catalog.minerals = {
	quartz = { name = "Quartz", planet = "crystal", tier = "common", value = 100, health = 20, respawn = 15 },
	amethyst = { name = "Amethyst", planet = "crystal", tier = "uncommon", value = 1.5e3, health = 350, respawn = 25 },
	glowing_crystal = { name = "Glowing Crystal", planet = "crystal", tier = "special", value = 30e3, health = 8500, respawn = 60 },
	star_opal = { name = "Star Opal", planet = "crystal", tier = "outland", value = 6e3, health = 1700, respawn = 40 },
	basalt = { name = "Basalt", planet = "volcanic", tier = "common", value = 5e6, health = 5e3, respawn = 15 },
	obsidian = { name = "Obsidian", planet = "volcanic", tier = "uncommon", value = 60e6, health = 35e3, respawn = 25 },
	lava_mineral = { name = "Lava Mineral", planet = "volcanic", tier = "special", value = 500e6, health = 320e3, respawn = 60 },
	fire_glass = { name = "Fire Glass", planet = "volcanic", tier = "outland", value = 160e6, health = 105e3, respawn = 40 },
	frost_ore = { name = "Frost Ore", planet = "frozen", tier = "common", value = 25e9, health = 120e3, respawn = 15 },
	blue_ice = { name = "Blue Ice", planet = "frozen", tier = "uncommon", value = 300e9, health = 600e3, respawn = 25 },
	ancient_robot_part = { name = "Ancient Robot Part", planet = "frozen", tier = "special", value = 1.5e12, health = 4e6, respawn = 60 },
	aurora_ice = { name = "Aurora Ice", planet = "frozen", tier = "outland", value = 650e9, health = 1.5e6, respawn = 40 },
	slime_rock = { name = "Slime Rock", planet = "toxic", tier = "common", value = 75e12, health = 800e3, respawn = 15 },
	acid_glass = { name = "Acid Glass", planet = "toxic", tier = "uncommon", value = 1e15, health = 3.6e6, respawn = 25 },
	mutated_energy_stone = { name = "Mutated Energy Stone", planet = "toxic", tier = "special", value = 4.5e15, health = 35e6, respawn = 60 },
	amber_spore = { name = "Amber Spore", planet = "toxic", tier = "outland", value = 2e15, health = 11e6, respawn = 40 },
	moon_silver = { name = "Moon Silver", planet = "celestial", tier = "common", value = 200e15, health = 6e6, respawn = 15 },
	star_glass = { name = "Star Glass", planet = "celestial", tier = "uncommon", value = 2.5e18, health = 30e6, respawn = 25 },
	meteor_fragment = { name = "Meteor Fragment", planet = "celestial", tier = "special", value = 10e18, health = 250e6, respawn = 60 },
	comet_dust = { name = "Comet Dust", planet = "celestial", tier = "outland", value = 5e18, health = 85e6, respawn = 40 },
}

-- Each planet has its own tool, bought soon after the arrival, and two to four better ones of the same make on the way
-- to the next gate (tools/economy.luau, `spans`). model: the pickaxe whose model it has. color: of the inlay of its
-- blade, rim: of the blade round it, bands: of those on the haft. Neon makes them far brighter: 134 already comes out as
-- 255 and 70 as about 80. So the strongest part is at 255, which glows as the Magma Drill does, and the others are low,
-- or it burns out to white; a rim in another hue than the inlay stays below 180, or its glow covers the inlay. shine: how
-- large and wild it is and how much light is about it in the hand (PickaxeLooks.SHINE), more with each step of a planet;
-- light: the colour of that light, for those with colours of their model or a dark inlay.
Catalog.pickaxes = {
	rusty = { name = "Rusty Pickaxe", power = 5, yield = 1, price = 0 },
	iron = { name = "Iron Pickaxe", power = 20, yield = 2, price = 5e3 },
	steel = { name = "Steel Pickaxe", power = 140, yield = 3, price = 250e3, shine = 1, light = { 100, 160, 225 } },
	plasma = { name = "Plasma Pickaxe", power = 1200, yield = 5, price = 50e6, shine = 4, light = { 0, 255, 255 } },
	magma_drill = { name = "Magma Drill", power = 8e3, yield = 8, price = 20e9 },
	star_forge = { name = "Star Forge", power = 30e3, yield = 15, price = 5e12, color = { 255, 125, 10 }, rim = { 25, 38, 150 }, bands = { 40, 60, 255 }, shine = 1 },
	obsidian_forge = { name = "Obsidian Forge", power = 42e3, yield = 17, price = 1.2e15, model = "star_forge", color = { 85, 10, 255 }, rim = { 175, 65, 3 }, bands = { 255, 70, 0 }, shine = 2 },
	lava_forge = { name = "Lava Forge", power = 110e3, yield = 22, price = 3.9e15, model = "star_forge", color = { 255, 90, 0 }, rim = { 255, 10, 0 }, bands = { 255, 125, 10 }, shine = 4 },
	frost_cutter = { name = "Frost Cutter", power = 180e3, yield = 25, price = 1e18, color = { 80, 115, 255 }, rim = { 10, 40, 255 }, bands = { 10, 40, 255 } },
	blizzard_cutter = { name = "Blizzard Cutter", power = 240e3, yield = 26, price = 120e18, model = "frost_cutter", color = { 25, 50, 255 }, rim = { 78, 125, 255 }, bands = { 78, 125, 255 }, shine = 1 },
	glacier_cutter = { name = "Glacier Cutter", power = 320e3, yield = 28, price = 220e18, model = "frost_cutter", color = { 5, 255, 215 }, rim = { 5, 45, 255 }, bands = { 20, 255, 255 }, shine = 2 },
	aurora_cutter = { name = "Aurora Cutter", power = 850e3, yield = 33, price = 360e18, model = "frost_cutter", color = { 5, 255, 60 }, rim = { 100, 5, 180 }, bands = { 255, 10, 200 }, shine = 4 },
	acid_drill = { name = "Acid Drill", power = 1.3e6, yield = 35, price = 10e21, color = { 95, 255, 10 }, rim = { 15, 110, 10 }, bands = { 255, 80, 10 } },
	slime_drill = { name = "Slime Drill", power = 1.7e6, yield = 38, price = 4.5e24, model = "acid_drill", color = { 5, 255, 10 }, rim = { 5, 50, 120 }, bands = { 5, 115, 255 }, shine = 1 },
	venom_drill = { name = "Venom Drill", power = 2.3e6, yield = 42, price = 12e24, model = "acid_drill", color = { 110, 10, 255 }, rim = { 15, 125, 15 }, bands = { 20, 255, 20 }, shine = 2 },
	plague_drill = { name = "Plague Drill", power = 3.6e6, yield = 47, price = 24e24, model = "acid_drill", color = { 255, 134, 10 }, rim = { 65, 10, 125 }, bands = { 95, 10, 255 }, shine = 3 },
	mutant_drill = { name = "Mutant Drill", power = 9e6, yield = 57, price = 43e24, model = "acid_drill", color = { 255, 5, 70 }, rim = { 68, 148, 5 }, bands = { 85, 255, 5 }, shine = 4 },
	nova_hammer = { name = "Nova Hammer", power = 12e6, yield = 60, price = 100e24, color = { 255, 15, 255 }, rim = { 40, 10, 255 }, bands = { 255, 90, 10 } },
	comet_hammer = { name = "Comet Hammer", power = 16e6, yield = 69, price = 280e27, model = "nova_hammer", color = { 5, 85, 255 }, rim = { 128, 56, 3 }, bands = { 255, 70, 5 }, shine = 1 },
	eclipse_hammer = { name = "Eclipse Hammer", power = 24e6, yield = 82, price = 750e27, model = "nova_hammer", color = { 14, 6, 24 }, rim = { 255, 115, 8 }, bands = { 255, 80, 5 }, shine = 2, light = { 255, 115, 8 } },
	supernova_hammer = { name = "Supernova Hammer", power = 60e6, yield = 115, price = 1.6e30, model = "nova_hammer", color = { 255, 115, 15 }, rim = { 255, 5, 50 }, bands = { 20, 255, 255 }, shine = 4 },
}

-- They are bought in this order. `order`: the place in it.
Catalog.pickaxeOrder = {}
for id in Catalog.pickaxes do
	table.insert(Catalog.pickaxeOrder, id)
end
table.sort(Catalog.pickaxeOrder, function(a, b)
	return Catalog.pickaxes[a].price < Catalog.pickaxes[b].price
end)
for order, id in Catalog.pickaxeOrder do
	Catalog.pickaxes[id].order = order
end

-- A profile saves how many levels it has. A new one between them changes what that number means: then `version` in
-- shared/Profile goes up, which counts the levels of older saves anew.
Catalog.backpack = {
	base = 20,
	levels = {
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
	},
}

Catalog.blast = {
	levels = {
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
	},
}

Catalog.wings = {
	starter = { name = "Starter Wings", rarity = "common", speed = 60, power = 10, coinMult = 1, source = "start" },
	mechanical = { name = "Mechanical Wings", rarity = "common", speed = 66, power = 14, coinMult = 2, source = "shop", price = 25e3 },
	fire = { name = "Fire Wings", rarity = "rare", speed = 76, power = 24, coinMult = 6, source = "shop", price = 20e6 },
	void = { name = "Void Wings", rarity = "legendary", speed = 92, power = 45, coinMult = 400, source = "shop", price = 5e15 },
	shard = { name = "Shard Wings", rarity = "common", speed = 64, power = 13, coinMult = 3, source = "boss" },
	crystal_wings = { name = "Crystal Wings", rarity = "rare", speed = 74, power = 22, coinMult = 8, source = "boss" },
	geode = { name = "Geode Wings", rarity = "legendary", speed = 88, power = 40, coinMult = 25, source = "boss" },
	diamond = { name = "Diamond Wings", rarity = "mythical", speed = 100, power = 60, coinMult = 100, source = "boss" },
	ember = { name = "Ember Wings", rarity = "common", speed = 68, power = 16, coinMult = 40, source = "boss" },
	inferno = { name = "Inferno Wings", rarity = "rare", speed = 80, power = 28, coinMult = 100, source = "boss" },
	magma = { name = "Magma Wings", rarity = "legendary", speed = 94, power = 50, coinMult = 300, source = "boss" },
	phoenix = { name = "Phoenix Wings", rarity = "mythical", speed = 104, power = 70, coinMult = 2000, source = "boss" },
	frost = { name = "Frost Wings", rarity = "common", speed = 72, power = 19, coinMult = 400, source = "boss" },
	frozen = { name = "Frozen Wings", rarity = "rare", speed = 84, power = 34, coinMult = 1e3, source = "boss" },
	glacier = { name = "Glacier Wings", rarity = "legendary", speed = 97, power = 60, coinMult = 3e3, source = "boss" },
	aurora = { name = "Aurora Wings", rarity = "mythical", speed = 105, power = 82, coinMult = 20e3, source = "boss" },
	spore = { name = "Spore Wings", rarity = "common", speed = 76, power = 23, coinMult = 4e3, source = "boss" },
	venom = { name = "Venom Wings", rarity = "rare", speed = 88, power = 41, coinMult = 10e3, source = "boss" },
	blight = { name = "Blight Wings", rarity = "legendary", speed = 99, power = 72, coinMult = 30e3, source = "boss" },
	hydra = { name = "Hydra Wings", rarity = "mythical", speed = 106, power = 96, coinMult = 200e3, source = "boss" },
	comet = { name = "Comet Wings", rarity = "common", speed = 80, power = 28, coinMult = 40e3, source = "boss" },
	starlight = { name = "Starlight Wings", rarity = "rare", speed = 92, power = 50, coinMult = 100e3, source = "boss" },
	eclipse = { name = "Eclipse Wings", rarity = "legendary", speed = 102, power = 86, coinMult = 300e3, source = "boss" },
	-- "Celestial" is a mutation already
	seraph = { name = "Seraph Wings", rarity = "mythical", speed = 108, power = 112, coinMult = 2e6, source = "boss" },
	ancient_shard = { name = "Ancient Shard Wings", rarity = "legendary", speed = 90, power = 42, coinMult = 30, source = "craft" },
	ancient_magma = { name = "Ancient Magma Wings", rarity = "legendary", speed = 96, power = 52, coinMult = 350, source = "craft" },
	ancient_frost = { name = "Ancient Frost Wings", rarity = "legendary", speed = 98, power = 62, coinMult = 3.5e3, source = "craft" },
	ancient_toxic = { name = "Ancient Toxic Wings", rarity = "legendary", speed = 100, power = 74, coinMult = 35e3, source = "craft" },
	ancient_star = { name = "Ancient Star Wings", rarity = "legendary", speed = 103, power = 88, coinMult = 350e3, source = "craft" },
	nebula = { name = "Nebula Wings", rarity = "exclusive", speed = 90, power = 40, coinMult = 50, source = "robux", grows = true },
}

Catalog.materials = {
	golem_core = { name = "Golem Core" },
	titan_ember = { name = "Titan Ember" },
	frozen_heart = { name = "Frozen Heart" },
	hydra_fang = { name = "Hydra Fang" },
	wardens_light = { name = "Warden's Light" },
}

-- The star map's reward for 12 places: never sold, dropped, crafted or traded.
Catalog.wings.pathfinder = { name = "Pathfinder Wings", rarity = "legendary", speed = 98, power = 50, coinMult = 150, source = "map" }

-- Only from the Star Recycler. grows (the Nebula Wings do too): as strong as the legendary wing of the highest planet its
-- owner has ever reached, and never less than the numbers here (WingLimit.base); these are the Geode Wings'.
Catalog.wings.fortune = { name = "Fortune Wings", rarity = "exclusive", speed = 88, power = 40, coinMult = 25, source = "wheel", grows = true }

-- Evolved wings: stats are the base wing's times these bonuses (not rounded).
local EVOLVE_SPEED, EVOLVE_POWER, EVOLVE_COIN = 1.12, 1.30, 3

Catalog.evolutions = {
	mechanical = { to = "advanced_mechanical", materials = { golem_core = 3 }, minerals = {}, coins = 500e3 },
	crystal_wings = { to = "prismatic", materials = { golem_core = 5 }, minerals = { glowing_crystal = 20 }, coins = 0 },
	fire = { to = "solar", materials = { titan_ember = 3 }, minerals = { lava_mineral = 10 }, coins = 0 },
	inferno = { to = "hellfire", materials = { titan_ember = 5 }, minerals = { lava_mineral = 20 }, coins = 0 },
	frozen = { to = "absolute_zero", materials = { frozen_heart = 5 }, minerals = { ancient_robot_part = 20 }, coins = 0 },
	venom = { to = "pandemic", materials = { hydra_fang = 5 }, minerals = { mutated_energy_stone = 20 }, coins = 0 },
	starlight = { to = "supernova", materials = { wardens_light = 5 }, minerals = { meteor_fragment = 20 }, coins = 0 },
	void = { to = "galaxy", materials = { golem_core = 5, titan_ember = 5 }, minerals = {}, coins = 2e15 },
}

local evolvedNames = {
	advanced_mechanical = "Advanced Mechanical Wings",
	prismatic = "Prismatic Wings",
	solar = "Solar Wings",
	hellfire = "Hellfire Wings",
	absolute_zero = "Absolute Zero Wings",
	pandemic = "Pandemic Wings",
	supernova = "Supernova Wings",
	galaxy = "Galaxy Wings",
}

for baseId, evo in Catalog.evolutions do
	local base = Catalog.wings[baseId]
	Catalog.wings[evo.to] = {
		name = evolvedNames[evo.to],
		rarity = base.rarity,
		speed = base.speed * EVOLVE_SPEED,
		power = base.power * EVOLVE_POWER,
		coinMult = base.coinMult * EVOLVE_COIN,
		source = "evolve",
		evolvedFrom = baseId,
	}
end

Catalog.mutationOrder = { "normal", "shiny", "charged", "celestial", "corrupted" }
Catalog.mutations = {
	normal = { name = "Normal", chance = 80, statBonus = 0, coinMult = 1 },
	shiny = { name = "Shiny", chance = 12, statBonus = 0.03, coinMult = 1.5 },
	charged = { name = "Charged", chance = 5, statBonus = 0.06, coinMult = 2 },
	celestial = { name = "Celestial", chance = 2.5, statBonus = 0.10, coinMult = 3 },
	corrupted = { name = "Corrupted", chance = 0.5, statBonus = 0.15, coinMult = 5 },
}

-- Drop chances are percentages; "no wing" is the remainder (45). attacks: in turn, see BossAttacks.
-- hint: how to get out of them, in a few words, for a player's first fight.
Catalog.bosses = {
	crystal_golem = {
		name = "Crystal Golem",
		planet = "crystal",
		health = 3000,
		material = "golem_core",
		attacks = { "ground_slam", "shard_volley" },
		hint = "Leave the red ground",
		drops = {
			{ rarity = "common", chance = 35, wing = "shard" },
			{ rarity = "rare", chance = 15, wing = "crystal_wings" },
			{ rarity = "legendary", chance = 4.5, wing = "geode" },
			{ rarity = "mythical", chance = 0.5, wing = "diamond" },
		},
	},
	lava_titan = {
		name = "Lava Titan",
		planet = "volcanic",
		health = 16000,
		material = "titan_ember",
		attacks = { "lava_wave", "meteor_rain" },
		hint = "Jump over the lava",
		drops = {
			{ rarity = "common", chance = 35, wing = "ember" },
			{ rarity = "rare", chance = 15, wing = "inferno" },
			{ rarity = "legendary", chance = 4.5, wing = "magma" },
			{ rarity = "mythical", chance = 0.5, wing = "phoenix" },
		},
	},
	frost_guardian = {
		name = "Frost Guardian",
		planet = "frozen",
		health = 30e3,
		material = "frozen_heart",
		attacks = { "glacier_cleave", "winter_ring", "white_breath" },
		hint = "Keep close to its side",
		drops = {
			{ rarity = "common", chance = 35, wing = "frost" },
			{ rarity = "rare", chance = 15, wing = "frozen" },
			{ rarity = "legendary", chance = 4.5, wing = "glacier" },
			{ rarity = "mythical", chance = 0.5, wing = "aurora" },
		},
	},
	blight_hydra = {
		name = "Blight Hydra",
		planet = "toxic",
		health = 45e3,
		material = "hydra_fang",
		-- in this order the pools are dry before the venom sweeps over the ground
		attacks = { "acid_pools", "hydra_bites", "venom_sweep" },
		hint = "Jump when it sprays",
		drops = {
			{ rarity = "common", chance = 35, wing = "spore" },
			{ rarity = "rare", chance = 15, wing = "venom" },
			{ rarity = "legendary", chance = 4.5, wing = "blight" },
			{ rarity = "mythical", chance = 0.5, wing = "hydra" },
		},
	},
	star_warden = {
		name = "Star Warden",
		planet = "celestial",
		health = 60e3,
		material = "wardens_light",
		attacks = { "star_clock", "eclipse", "halo_saw" },
		hint = "Hide behind a sword",
		drops = {
			{ rarity = "common", chance = 35, wing = "comet" },
			{ rarity = "rare", chance = 15, wing = "starlight" },
			{ rarity = "legendary", chance = 4.5, wing = "eclipse" },
			{ rarity = "mythical", chance = 0.5, wing = "seraph" },
		},
	},
}

Catalog.auraTiers = {
	{ tier = "common", chance = 4 },
	{ tier = "rare", chance = 1 },
	{ tier = "legendary", chance = 0.2 },
	{ tier = "mythical", chance = 0.02 },
}

-- price is in Aura points; auras without a price come only from drops.
Catalog.auras = {
	ember_aura = { name = "Ember Aura", tier = "common", coinMult = 1.25, price = 50 },
	frost_aura = { name = "Frost Aura", tier = "common", coinMult = 1.5, price = 150 },
	storm_aura = { name = "Storm Aura", tier = "rare", coinMult = 2, price = 600 },
	venom_aura = { name = "Venom Aura", tier = "rare", coinMult = 2.5, price = 1500 },
	solar_aura = { name = "Solar Aura", tier = "legendary", coinMult = 4 },
	void_aura = { name = "Void Aura", tier = "legendary", coinMult = 5 },
	galaxy_aura = { name = "Galaxy Aura", tier = "mythical", coinMult = 10 },
	-- source "place": only found there, so no roll, shop or trade gives it
	whisper_aura = { name = "Whisper Aura", tier = "rare", coinMult = 1.75, source = "place" },
}

Catalog.wingLimitPass = 120

-- The Nomad sells once per visit: the latest visits a profile bought at are remembered.
Catalog.nomadVisitsKept = 5
Catalog.nomadVisitIdLength = 100

-- The saved place timers.
Catalog.timerKeys = { wreck1 = true, wreck2 = true, wreck3 = true, vault = true }
Catalog.clockSlack = 60 -- seconds a saved time may be ahead before it counts as broken

Catalog.constants = {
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
	guardianMinutes = 8, -- of mining, see Rules.guardianCoins
	guardianMost = 1.5, -- times those minutes, for one player
	chestMinutes = 3, -- of mining, for the first opening of a planet's chest
	chestRepeatSeconds = 600,
	chestRepeatFraction = 0.2,
	regionChestMinutes = 0.25, -- for the chest of a region, which opens once
	mineRange = 12,
	mineCooldown = 0.4,
	blastSight = 600, -- studs from its start at which somebody else's shot is still shown
	energyRespawn = 30,
	bossExtraPlayerHealth = 0.5,
	bossDespawnSeconds = 30, -- without anybody in its fight
	bossUnhurtSeconds = 180, -- without any damage, whoever stands there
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
	plotCubesAscension = 3, -- more, one for each of the first ascensions
	plotCubesPass = 12,
	plotCount = 12,
	tradeMaxItems = 6,
	aurasTradeable = false, -- no borrowing of auras for now; true lets them be traded as wings are
	tradeRange = 15,
	tradeCancelRange = 30,
	tradeRequestSeconds = 30,
	tradeCountdown = 5,
	receiptsKept = 100,
}

return Catalog
