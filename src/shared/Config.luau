-- All the numbers of the game. Change them here.
return {
	-- Money each robot makes per second
	-- Big steps, like the well-known collecting games. Planned: galaxy 60M, black-hole 2B, infinity 80B
	Income = {
		scrap = 1,
		["wind-up"] = 10,
		battery = 100,
		turbo = 1e3,
		laser = 1e4,
		fusion = 1.2e5,
		starcore = 2.5e6,
	},
	-- What robots earned until 2026-12-14. Only to change the money in saves from before that (Session).
	OldIncome = { scrap = 1, ["wind-up"] = 3, battery = 10, turbo = 30, laser = 100, fusion = 400, starcore = 2000 },

	-- Robot levels: each one adds this part of the robot's first income.
	-- The price is this many seconds of its first income, for level 2, 3, ...
	LevelBonus = 0.25,
	LevelSeconds = { 300, 600, 1200, 2400 },

	-- Spaces for earning robots: how many a land starts with, and one price per extra space
	StartSpaces = 1,
	SpacePrices = { 25, 150, 500, 2500, 5000, 75e3, 1e6, 5e6, 75e6, 300e6, 3e9 },

	-- Hatching: how long a core stands on a land before its robot comes out. Every rarity needs a time.
	-- The times decide how fast players get rich: run tools/economy.py after a change.
	HatchSeconds = { scrap = 5, ["wind-up"] = 15, battery = 45, turbo = 120, laser = 300, fusion = 900, starcore = 2700 },
	-- Into the sky: these wait until their owner opens them, and then grow in this many steps.
	-- The best event cores (from this tier) get one step more, common ones too. Without steps a core just bursts.
	HatchSteps = { laser = 2, fusion = 3, starcore = 4 },
	HatchStepTier = 3,

	-- Which cores appear in each biome. A bigger number is more common.
	Biomes = {
		Forest = { { "scrap", 70 }, { "wind-up", 30 } },
		Lake = { { "wind-up", 65 }, { "battery", 35 } },
		Swamp = { { "battery", 65 }, { "turbo", 35 } },
		Jungle = { { "turbo", 70 }, { "laser", 30 } },
		["Coral Reef"] = { { "laser", 81.2 }, { "fusion", 18 }, { "starcore", 0.8 } },
	},

	-- Which robots live in each biome: 5 each, and every robot in one biome only.
	-- The rarity comes first, with the chances above; then each robot of it is equally likely.
	BiomeRobots = {
		Forest = { scrap = { "rollalog", "snipsnap", "kettlebop" }, ["wind-up"] = { "pendulowl", "snailspring" } },
		Lake = { ["wind-up"] = { "paddlewick", "tickadile", "springhopper" }, battery = { "jellywatt", "eelectra" } },
		Swamp = { battery = { "voltoad", "wattapillar", "chargehog" }, turbo = { "moltmole", "stingjet" } },
		Jungle = { turbo = { "cheetorque", "rotorhawk" }, laser = { "lazerpent", "beamantis", "prowlaser" } },
		["Coral Reef"] = { laser = { "photonray", "prismoth" }, fusion = { "krakenium", "reactosaur" }, starcore = { "cosmowhale" } },
	},

	-- Speed shop, in studs a second: the first speed is free, and each upgrade adds more than the one
	-- before. One price per upgrade.
	Speeds = {
		30, 33, 36, 39, 43, 47, 51, 55, 59, 64, 69, 74, 79, 84, 90, 96,
		102, 108, 114, 121, 128, 135, 143, 151, 159, 167, 175, 183, 192, 201, 210,
	},
	SpeedPrices = {
		25, 100, 200, 300, 500, 2000, 4000, 6000, 10e3, 15e3, 75e3, 150e3, 250e3, 1e6, 2e6,
		5e6, 30e6, 75e6, 200e6, 500e6, 1.5e9, 10e9, 40e9, 150e9, 1e12, 4e12, 12e12, 100e12, 300e12, 1e15,
	},

	-- Guards: one sleeps in every nest and chases one thief at a time, at the speed of its biome.
	-- Speeds decide how fast players get rich: run tools/economy.py after a change.
	GuardSpeeds = { Forest = 26, Lake = 36, Swamp = 47, Jungle = 61, ["Coral Reef"] = 80 },
	ModelKeepsUp = 0.95, -- but a guard is never slower than this part of the player's own speed
	ModelWaitSeconds = 0.6, -- a head start for the thief
	ModelReach = 5, -- studs
	GuardNotices = 150, -- studs along the road from its nest: half a biome. Further away it has left its biome, and new thieves get off free.

	CoresPerBiome = 5, -- eggs in the nest of every biome
	-- Eggs: how many of 100 have this size, how high they are in studs, and how fast a player carries them.
	-- share: at most this part of a rarity goes into eggs of this size (Eggs). Sizes decide luck only: the
	-- total chances stay those of Biomes.
	Eggs = {
		{ name = "small", chance = 75, height = 4, weight = 1 },
		{ name = "medium", chance = 20, height = 5.5, weight = 0.95, share = 0.5 },
		{ name = "large", chance = 5, height = 7, weight = 0.9, share = 0.8 },
	},
	-- The looks of an egg beside the core of its rarity itself: shapes in ReplicatedStorage.CoreModels, in the
	-- colours of the rarity. By chance, and only for looks (Eggs.look).
	EggShapes = {
		scrap = { "core-forest", "core-swamp" },
		["wind-up"] = { "core-lake", "core-forest" },
		battery = { "core-swamp", "core-jungle" },
		turbo = { "core-lake", "core-jungle" },
		laser = { "core-coral", "core-swamp" },
		fusion = { "core-coral", "core-forest" },
		starcore = { "core-jungle", "core-lake" },
	},
	CoreRespawnSeconds = 10, -- after the old one is plugged in
	CoreHomeSeconds = 60, -- after this long at home, a core that isn't plugged in is replaced anyway
	CoreStaySeconds = 60, -- then a core nobody took makes room for a new one
	RoadSide = { 28, 33 }, -- studs from the middle of the road

	-- Day and night, in seconds. Together as long as Events.Every, so an event always falls in the day (DayClock).
	-- They decide how fast players get rich: run tools/economy.py after a change.
	Day = {
		DaySeconds = 540,
		NightSeconds = 60,
		BeforeEvent = 120, -- the day starts this long before an event
		WarnSeconds = 30, -- "Night is coming!"
	},

	-- Events. All times in seconds. Their order: src/shared/EventClock.luau
	Events = {
		Every = 600,
		Small = { "storm", "freeze", "dark", "gold", "meteor" },
		SmallSeconds = 60,
		WarnSeconds = 10, -- the first cores are there, but nobody can take them yet
		TurnSeconds = 10, -- another event core this often
		MostCores = 4, -- lying there at the same time
		GoldTurns = { 0, 30 }, -- a Gold Rush brings its cores at these seconds after opening
		GoldCores = 3,
		MeteorRarer = 2, -- how many times more often a meteor is not the biome's first rarity
	},

	-- How long the robots of each rarity are, in studs, by their longest side: the rarer, the bigger
	RobotLengths = {
		scrap = { 9, 11 }, ["wind-up"] = { 12, 14 }, battery = { 15, 17 }, turbo = { 18, 20 },
		laser = { 21, 23 }, fusion = { 25, 28 }, starcore = { 30, 34 },
	},
	TallestRobot = 50, -- studs; event robots don't grow past this
	-- Tiers of event cores: chance in 100, size of the core, chance of the event's own robot,
	-- and how many times bigger its robot is
	Tiers = {
		{ chance = 60, size = 1, robot = 0.1, grow = 1 },
		{ chance = 25, size = 1.25, robot = 0.25, grow = 1.2 },
		{ chance = 12, size = 1.6, robot = 0.5, grow = 1.4 },
		{ chance = 3, size = 2, robot = 1, grow = 1.6 },
	},
	-- Per event: its own robot, and the name and income of each tier. Prices depend on these:
	-- run tools/economy.py after a change.
	Traits = {
		storm = { title = "Thunderstorm", robot = "thunderam", { "Static", 1.5 }, { "Charged", 2 }, { "Thunder", 3 }, { "Tempest", 5 } },
		freeze = { title = "Deep Freeze", robot = "frostusk", { "Frosty", 1.25 }, { "Frozen", 1.5 }, { "Glacier", 2 }, { "Absolute Zero", 3 } },
		dark = { title = "Power Cut", robot = "glimmerbat", { "Dim", 1.25 }, { "Neon", 1.5 }, { "Ultraviolet", 2 }, { "Eclipse", 3 } },
		gold = { title = "Gold Rush", robot = "goldoink", { "Gilded", 2 }, { "Golden", 2.5 }, { "Treasure", 3.5 }, { "Midas", 6 } },
		meteor = { title = "Meteor Shower", robot = "meteordillo", { "Ember", 1.5 }, { "Molten", 2 }, { "Volcanic", 3 }, { "Cataclysm", 5 } },
	},
}
