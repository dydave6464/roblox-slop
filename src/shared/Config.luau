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

	-- Guards: how fast each one runs, when it wakes up, and how close it must get.
	-- Speeds decide how fast players get rich: run tools/economy.py after a change.
	GuardSpeeds = { Forest = 30, Lake = 36, Desert = 42, Snow = 48, Volcano = 54 },
	GuardKeepsUp = 0.95, -- but never slower than this part of the player's own speed
	GuardWakeStuds = 2, -- it wakes when a player walks this far with a core
	GuardWakeSeconds = 2.5, -- or after this, if they stand still
	GuardReach = 10,
	GuardPower = { Forest = 10, Lake = 40, Desert = 120, Snow = 400, Volcano = 1500 },
	GuardHeights = { Forest = 30, Lake = 32, Desert = 34, Snow = 37, Volcano = 40 }, -- the tallest robot is 20
	MeetStuds = 20, -- how far a guard runs before the team steps in its way
	MeetDistance = 35, -- or sooner, when it gets this close to the player
	FightSeconds = 2, -- a weaker team holds the guard for a part of this,
	FightLeast = 0.5, -- but at least this long

	CoresPerBiome = 6,
	CoreRespawnSeconds = 10,
	CoreStaySeconds = 90, -- then a core nobody took makes room for a new one somewhere else in its biome

	-- Events. All times in seconds. Their order: src/shared/EventClock.luau
	Events = {
		Every = 600,
		Small = { "storm", "freeze", "dark", "gold", "meteor" },
		SmallSeconds = 180,
		TitanSeconds = 300,
	},

	-- Tiers of event cores: chance in 100, size of the core, chance of the event's own robot
	Tiers = {
		{ chance = 60, size = 1, robot = 0.1 },
		{ chance = 25, size = 1.25, robot = 0.25 },
		{ chance = 12, size = 1.6, robot = 0.5 },
		{ chance = 3, size = 2, robot = 1 },
	},
	-- Per event: its own robot, and the name and income of each tier. Prices depend on these:
	-- run tools/economy.py after a change.
	Traits = {
		storm = { robot = "thunderam", { "Static", 1.5 }, { "Charged", 2 }, { "Thunder", 3 }, { "Tempest", 5 } },
		freeze = { robot = "frostusk", { "Frosty", 1.25 }, { "Frozen", 1.5 }, { "Glacier", 2 }, { "Absolute Zero", 3 } },
		dark = { robot = "glimmerbat", { "Dim", 1.25 }, { "Neon", 1.5 }, { "Ultraviolet", 2 }, { "Eclipse", 3 } },
		gold = { robot = "goldoink", { "Gilded", 2 }, { "Golden", 2.5 }, { "Treasure", 3.5 }, { "Midas", 6 } },
		meteor = { robot = "meteordillo", { "Ember", 1.5 }, { "Molten", 2 }, { "Volcanic", 3 }, { "Cataclysm", 5 } },
		titan = { robot = "titanling", always = true, { "Iron", 2.5 }, { "Titan", 3 }, { "Colossus", 4 }, { "Titan King", 6 } },
	},
	TitanBest = "fusion", -- the rarest core the Titan gives
	Titan = {
		Health = 90, -- per player; a team takes 1 away per second
		JoinSeconds = 120,
		AwaySeconds = 15,
		StompEvery = 12,
		StompWarning = 2,
		StompStops = 5,
		Reach = 100,
		Height = 60,
	},
}
