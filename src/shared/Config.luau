-- All the numbers of the game. Change them here.
return {
	-- Money each robot makes per second
	Income = {
		scrap = 1,
		["wind-up"] = 3,
		battery = 10,
		turbo = 30,
		laser = 100,
		fusion = 400,
		starcore = 2000,
	},

	-- How strong each robot is in a fight. Robots in the team fight and don't earn.
	Power = {
		scrap = 5,
		["wind-up"] = 12,
		battery = 30,
		turbo = 75,
		laser = 200,
		fusion = 600,
		starcore = 2000,
	},
	TeamSize = 3,

	-- Robot levels: each one adds this part of the robot's first income and power.
	-- The price is this many seconds of its first income, for level 2, 3, ...
	LevelBonus = 0.25,
	LevelSeconds = { 300, 600, 1200, 2400 },

	-- Spaces for earning robots: how many a land starts with, and one price per extra space
	StartSpaces = 5,
	SpacePrices = { 500, 2500, 10000, 50000, 250000, 1000000, 5000000 },

	-- Which cores appear in each biome. A bigger number is more common.
	Biomes = {
		Forest = { { "scrap", 70 }, { "wind-up", 30 } },
		Lake = { { "wind-up", 65 }, { "battery", 35 } },
		Desert = { { "battery", 65 }, { "turbo", 35 } },
		Snow = { { "turbo", 70 }, { "laser", 30 } },
		Volcano = { { "laser", 75 }, { "fusion", 24 }, { "starcore", 1 } },
	},

	-- Speed shop: one price per upgrade. Add or remove prices to change the maximum.
	StartSpeed = 16,
	SpeedPerUpgrade = 2,
	SpeedPrices = { 25, 40, 64, 100, 160, 260, 420, 670, 1100, 1700, 2700, 4400, 7000, 11000, 18000 },

	-- Guards: how fast each one runs, when it wakes up, and how close it must get
	GuardSpeeds = { Forest = 18, Lake = 22, Desert = 28, Snow = 36, Volcano = 44 },
	GuardWakeSeconds = 2.5,
	GuardReach = 10,
	GuardPower = { Forest = 10, Lake = 40, Desert = 120, Snow = 400, Volcano = 1500 },
	GuardHeights = { Forest = 30, Lake = 32, Desert = 34, Snow = 37, Volcano = 40 }, -- the tallest robot is 20
	FightSeconds = 3, -- a weaker team holds the guard for a part of this

	CoresPerBiome = 6,
	CoreRespawnSeconds = 10,
}
