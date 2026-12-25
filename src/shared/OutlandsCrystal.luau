-- The Crystal Planet beyond its heartland: the shape of its ground and its four regions. Plain numbers,
-- local to the planet's middle: x east, z south, y above the heartland. What stands there is built by
-- src/server/RegionsCrystal.luau. How a planet's file is made: Relief (changes) and Outlands (regions).
local MESA = 34 -- height of the rock the canyon is cut into
local LAKE, SHORE = -6, -4 -- the bed and the water of the Mirror Lake: one wades, nobody has to swim
local HILL = 56 -- the mine's hill

-- The giant geode: its hollow, and the groups of crystals that grow from its wall: the direction from the
-- middle, and the studs to each side over which a group stands. Three thick ones low on the wall, two smaller ones
-- above them, two that hang from the vault. None where the second hollow has opened it (south-east). Pale
-- crust lies round their feet: on bare rock they seem to float.
local GEODE = { -278, 15, -292 }
local GROUPS = {
	{ at = { -0.79, -0.55, 0.28 }, wide = 9 }, { at = { -0.59, -0.55, -0.59 }, wide = 9 }, { at = { 0.29, -0.55, -0.79 }, wide = 9 },
	{ at = { -0.95, -0.05, -0.26 }, wide = 4 }, { at = { -0.18, -0.05, -0.98 }, wide = 4 },
	{ at = { -0.48, 0.84, 0.10 }, wide = 0 }, { at = { 0.10, 0.86, -0.50 }, wide = 0 },
}

-- The wilds: the rift (its floor shines, and its gate stands on it) and the hollow with the pools.
local RIFT = { { 1010, 270 }, { 1110, 430 }, { 1120, 640 }, { 1010, 830 }, { 850, 960 }, { 700, 1100 }, { 500, 1190 } }
local POOLS = { 300, 1090 }
--[[ The broken geodes of the magenta land: { middle x, y, z, radius, toward where they are open (x, y, z) }. A crust of rock,
a skin of blue inside, and crystals that grow from it (RegionsCrystal). ]]
local FIELD, SHELL = { -1090, -350 }, { -350, -1090 }
local GEODES = {
	{ FIELD[1], 14, FIELD[2], 38, 0.72, 0.52, 0.46 },
	{ FIELD[1] + 66, 11, FIELD[2] + 34, 21, 0.7, 0.6, 0.1 },
	{ FIELD[1] - 48, 6, FIELD[2] + 58, 17, 0.8, 0.55, -0.2 },
	{ SHELL[1], 24, SHELL[2], 66, 0.3, 0.42, 0.86 },
}

local data = {
	rift = RIFT,
	pools = POOLS,
	shells = GEODES,
	seed = 1337,
	geode = { middle = GEODE, groups = GROUPS },
	roll = { { 15, 118 }, { 5, 47 }, { 1.4, 17 } },
	crest = 17,
	ground = "Sandstone",
	patch = "Sand",
	patchLength = 74,
	cliff = "Rock",
	builder = "RegionsCrystal",
	-- The colours of this planet's ground; the client sets them on the way to it.
	colors = {
		Sandstone = { 48, 26, 106 }, Sand = { 60, 5, 74 }, LeafyGrass = { 8, 16, 140 }, Asphalt = { 8, 6, 18 }, -- violet, magenta, blue, black glass
		Grass = { 0, 74, 170 }, Limestone = { 84, 80, 170 }, Cobblestone = { 32, 22, 104 }, Rock = { 26, 18, 66 }, -- cyan veins, the path round, cliffs, bare rock
	},
	water = { color = { 58, 96, 168 }, areas = { { at = { 286, 262 }, r = 92, level = SHORE } } },

	radius = 1500,
	--[[ The wide land round the heartland and the regions: whatever stands here takes the place of the field of the same
	name above, which then holds for the ground inside the regions only (see Relief.join). ]]
	wilds = {
		roll = { { 34, 420 }, { 15, 118 }, { 5, 47 }, { 1.4, 17 } },
		crest = 34,
		quarters = {
			{ -- south-east, round the lake: a deep blue land with long swells, torn open by the rift
				from = 10, to = 98, ground = "LeafyGrass", cliff = "Cobblestone", patch = "Grass", patchFrom = 0.5, patchLength = 150,
				shapes = { { kind = "dunes", height = 9, length = 74, turn = 50, mat = "Cobblestone" } },
			},
			{ -- south-west, round the mine: wide violet steps with dark risers, up to the mountains
				from = 98, to = 177, ground = "Sandstone", cliff = "Cobblestone", patch = "Cobblestone", patchFrom = 0.4, patchLength = 130,
				shapes = { { kind = "roll", height = 74, length = 250 }, { kind = "terraces", step = 15, riser = 0.42, mat = "Cobblestone" } },
			},
			{ -- north-west, round the canyon: magenta crust, split by black cracks, with the shells of geodes in it
				from = 177, to = 284, ground = "Sand", cliff = "Cobblestone", patch = "Sandstone", patchFrom = 0.3, patchLength = 120,
				shapes = { { kind = "roll", height = 20, length = 130 }, { kind = "ridges", height = -12, length = 190, width = 0.085, mat = "Asphalt" } },
			},
			{ -- north-east, round the forest: black glass with cyan veins, under the high ridge
				from = 284, to = 370, ground = "Asphalt", cliff = "Rock", patch = "Cobblestone", patchFrom = 0.3, patchLength = 170,
				shapes = { { kind = "ridges", height = 22, length = 230, width = 0.12, mat = "Grass" } },
			},
		},
		changesBefore = 0,
		changes = {
			-- south-east: the rift, 70 studs deep, wide enough to fly through; its floor shines (RegionsCrystal)
			{ path = RIFT, r = 24, edge = 30, add = -70, rough = 20, roughLength = 70, mat = "Sand" },
			-- south-west: the mountains behind the steps
			{ path = { { -140, 1270 }, { -470, 1230 }, { -820, 1080 }, { -1080, 820 }, { -1250, 480 } }, r = 14, edge = 130, add = 104, rough = 80, roughLength = 95, mat = "Cobblestone", matEdge = 40 },
			-- north-east: the high ridge in an arc, its back bright
			{ path = { { 270, -1210 }, { 600, -1160 }, { 880, -1010 }, { 1080, -790 }, { 1190, -500 }, { 1200, -210 } }, r = 10, edge = 118, add = 112, rough = 54, roughLength = 100, mat = "Grass", matEdge = 16 },
			-- low hills for what must show from the path
			{ at = { -330, 1040 }, r = 70, edge = 110, add = 36, rough = 14 },
			{ at = SHELL, r = 84, edge = 96, add = 24, rough = 14 },
			-- the hollow of the pools
			{ at = POOLS, r = 148, edge = 50, level = -3 }, -- its shore, all round
			{ at = POOLS, r = 60, edge = 30, level = -9, rough = 16, roughLength = 40 },
			-- the ways from the heartland to the regions
			{ path = { { -122, -138, 0 }, { -230, -290, 2 }, { -390, -380, 4 }, { -518, -526, 0 } }, r = 9, edge = 30, rough = 4, mat = "Cobblestone" },
			{ path = { { -126, 120, 0 }, { -260, 270, 3 }, { -370, 420, 3 }, { -522, 522, 0 } }, r = 9, edge = 30, rough = 4, mat = "Cobblestone" },
			{ path = { { 160, -160, 0 }, { 290, -260, 3 }, { 380, -400, 4 }, { 522, -522, 0 } }, r = 9, edge = 30, rough = 4, mat = "Cobblestone" },
			{ path = { { 160, 164, 0 }, { 260, 300, 2 }, { 400, 390, 2 }, { 526, 528, 0 } }, r = 9, edge = 30, rough = 4, mat = "Cobblestone" },
		},
		stamps = {}, -- the geodes, see below
		far = {
			{ at = { 1060, 70, 625 }, size = { 22, 140, 22 }, color = { 60, 110, 240 }, kind = "cylinder" },
			{ at = { 300, 52, 1090 }, size = { 16, 104, 16 }, color = { 40, 190, 235 }, kind = "cylinder" },
			{ at = { -330, 60, 1040 }, size = { 24, 120, 24 }, color = { 120, 70, 240 }, kind = "cylinder" },
			{ at = { -1100, 14, 250 }, size = { 130, 24, 40 }, color = { 110, 60, 235 } },
			{ at = { SHELL[1], 30, SHELL[2] }, size = { 120, 96, 120 }, color = { 64, 40, 104 } },
			{ at = { 770, 66, -1080 }, size = { 26, 132, 26 }, color = { 50, 200, 245 }, kind = "cylinder" },
			{ at = { 1010, 50, -250 }, size = { 30, 100, 90 }, color = { 80, 90, 245 } },
		},
		water = { areas = { { at = POOLS, r = 104, level = -6.1 } } },
		sights = {
			{ -- two giant crystals that lean toward each other over the rift
				id = "rift_gate", at = { 1118, 610 }, radius = 105,
				flats = { { -70, -4, 16 }, { 70, 4, 16 }, { -76, 44, 9 }, { 76, -44, 9 } }, -- the feet of its crystals
				nodes = { common = 4, uncommon = 3 },
			},
			{ id = "blue_pools", at = POOLS, wet = true, radius = 110, flats = {}, nodes = { common = 4, uncommon = 2 } },
			{ id = "leaning_shards", at = { -330, 1040 }, radius = 105, flats = { { 0, 0, 24 }, { 62, -40, 14 }, { -66, 26, 14 } }, nodes = { common = 5, uncommon = 2 } },
			{ id = "fallen_giant", at = { -1100, 250 }, radius = 105, flats = { { 30, 0, 20 }, { -52, 14, 16 } }, nodes = { common = 4, uncommon = 3 } },
			{ id = "geode_field", at = FIELD, radius = 110, flats = { { 0, 0, 24, 2 }, { 66, 34, 14, 5 }, { -48, 58, 12, 1 } }, nodes = { common = 4, uncommon = 3 } },
			{ id = "great_shell", at = SHELL, radius = 105, flats = { { 0, 0, 44, 6 } }, nodes = { common = 4, uncommon = 3 } },
			{ id = "ridge_crown", at = { 770, -1080 }, radius = 110, flats = { { 0, 0, 22 }, { -62, 26, 13 }, { 58, -36, 13 } }, nodes = { common = 4, uncommon = 3 } },
			{ id = "blade_gate", at = { 1010, -250 }, radius = 100, flats = { { 0, 0, 16 } }, nodes = { common = 5, uncommon = 2 } },
		},
		pads = { { 985, 150 }, { -190, 880 }, { -945, -130 }, { 170, -885 } },
		path = {
			mat = "Limestone",
			points = {
				{ 960, 20 }, { 880, 330 }, { 740, 440 }, { 540, 480 }, { 505, 640 }, { 430, 790 }, { 120, 930 }, -- the blue land and the lake
				{ -160, 930 }, { -400, 800 }, { -500, 680 }, { -522, 522 }, { -620, 480 }, { -744, 470 }, { -880, 330 }, { -960, 20 }, -- the steps and the mine
				{ -880, -330 }, { -716, -478 }, { -640, -576 }, { -576, -600 }, { -564, -548 }, { -518, -526 }, { -410, -620 }, { -330, -850 }, { 0, -930 }, -- the canyon
				{ 330, -870 }, { 480, -740 }, { 525, -604 }, { 560, -560 }, { 668, -456 }, { 880, -330 }, -- the forest
			},
		},
	},

	-- the open ground round the four regions
	quarters = {
		{ -- round the lake: pale dunes
			from = 0, to = 90, patchFrom = 0.05, patchLength = 110,
			shapes = { { kind = "dunes", height = 5.5, length = 38, turn = 38, mat = "Sand" } },
		},
		{ -- round the mine: stepped slopes with bands of rock
			from = 90, to = 180, patchFrom = 0.4,
			shapes = {
				{ kind = "roll", height = 27, length = 100 },
				{ kind = "terraces", step = 7, riser = 0.55, mat = "Rock" },
			},
		},
		{ -- round the canyon: split ground
			from = 180, to = 270, patch = "Cobblestone", patchFrom = 0.12, patchLength = 96,
			shapes = {
				{ kind = "roll", height = 14, length = 90 },
				{ kind = "ridges", height = -7, length = 70, width = 0.26, mat = "Cobblestone" },
			},
		},
		{ -- round the forest: long winding ridges with pale backs
			from = 270, to = 360, patchFrom = 0.34,
			shapes = { { kind = "ridges", height = 12, length = 104, width = 0.3, mat = "Sand" } },
		},
	},

	changesBefore = 5, -- river beds and tracks that went into the wilds
	changes = {
		-- Geode Canyon: a block of rock, and the way cut through it
		{ at = { -262, -262 }, r = 92, edge = 34, add = MESA, rough = 26 },
		{ at = { -330, -205 }, r = 30, edge = 30, add = 12, rough = 14 },
		{ path = { { -168, -176, 0 }, { -214, -198, 0 }, { -226, -250, -4 }, { -274, -288, -8 } }, r = 15, edge = 13, rough = 9, mat = "Cobblestone" },
		{ path = { { -226, -250, -4 }, { -290, -226, -4 }, { -336, -178, 0 }, { -366, -128, 2 } }, r = 12, edge = 14, rough = 9, mat = "Cobblestone" },

		-- Singing Forest: soft hills round a glade
		{ at = { 352, -196 }, r = 6, edge = 62, add = 24 },
		{ at = { 196, -346 }, r = 6, edge = 66, add = 26 },
		{ at = { 262, -196 }, r = 4, edge = 44, add = 13 },
		{ path = { { 172, -172, 0 }, { 226, -214, 2 }, { 262, -254, 3 }, { 286, -276, 4 } }, r = 7, edge = 20 },

		-- Mirror Lake: a wide bowl with a pale beach
		{ at = { 286, 262 }, r = 88, edge = 40, level = -1, mat = "Sand", matEdge = 10 },
		{ at = { 286, 262 }, r = 60, edge = 22, level = LAKE, rough = 16, mat = "Sand" },
		{ path = { { 176, 178, 0 }, { 226, 216, -1 } }, r = 10, edge = 22 },

		-- Old Mine: a hill with a tunnel through it and a yard on its top
		{ at = { -290, 266 }, r = 16, edge = 92, add = HILL, rough = 10 },
		{ path = { { -172, 172, 0 }, { -222, 206, 0 }, { -250, 232, 0 } }, r = 11, edge = 17, rough = 5, mat = "Cobblestone" },
		{ path = { { -322, 252, 0 }, { -352, 226, 0 }, { -378, 172, 2 } }, r = 11, edge = 17, rough = 5, mat = "Cobblestone" },
	},

	-- What no height can say: arches, halls and tunnels. In order; "Air" takes away.
	stamps = {
		-- the giant geode: a hollow ball, broken open toward the canyon
		{ ball = { -278, 14, -292 }, r = 32, mat = "Rock" },
		{ ball = { -278, 15, -292 }, r = 26, mat = "Air" },
		{ ball = { -254, 16, -270 }, r = 26, mat = "Air" },
		-- two stone bridges over the canyon
		{ arch = { { -196, 31, -236 }, { -256, 31, -222 } }, r = 6, rise = 7, mat = "Rock" },
		{ arch = { { -296, 33, -254 }, { -282, 31, -200 } }, r = 5.5, rise = 8, mat = "Rock" },
		-- split rocks along the canyon, crystals grow in the gaps (RegionsCrystal)
		{ ball = { -238, 1, -219 }, r = 5.5, mat = "Rock" },
		{ ball = { -228, 0, -224 }, r = 4.5, mat = "Rock" },
		{ ball = { -323, 1, -217 }, r = 5, mat = "Rock" },
		{ ball = { -313, 0, -211 }, r = 5.5, mat = "Rock" },
		{ ball = { -345, 2, -189 }, r = 5, mat = "Rock" },
		{ ball = { -335, 1, -183 }, r = 4.5, mat = "Rock" },
		{ ball = { -198, 1, -217 }, r = 5, mat = "Rock" },
		-- the mine: in from the north-east, a hall, out in the west; the shaft goes up from the hall
		{ tunnel = { { -236, 0, 219 }, { -254, 0, 236 }, { -288, 0, 264 }, { -322, 0, 252 }, { -342, 0, 235 } }, width = 15, height = 13, floor = "Cobblestone" },
		{ hall = { -288, 0, 264 }, r = 23, height = 19, floor = "Cobblestone" },
		{ shaft = { -292, 0, 270 }, r = 8, top = 72 },
	},

	-- the landmarks as they show from space: middle (x, height, z) and size in radii of 500 studs; they go with their regions
	far = {
		{ offset = { -0.57, 0.13, -0.6 }, size = { 0.03, 0.17, 0.03 }, color = { 140, 100, 255 }, kind = "cylinder" },
		{ offset = { 0.58, 0.13, -0.57 }, size = { 0.12, 0.16, 0.12 }, color = { 110, 70, 235 } },
		{ offset = { 0.57, -0.005, 0.52 }, size = { 0.3, 0.02, 0.3 }, color = { 40, 110, 190 } },
		{ offset = { 0.57, 0.11, 0.52 }, size = { 0.03, 0.14, 0.03 }, color = { 70, 225, 255 }, kind = "cylinder" },
		{ offset = { -0.58, 0.23, 0.54 }, size = { 0.02, 0.02, 0.02 }, color = { 255, 150, 50 } },
	},

	--[[ shift: how far the region is moved outward as a whole; all numbers of its ground, its stamps and its places stay as
	they were made. from, to: degrees from +x (east) toward +z (south). landmark: { x, z, y, radius } the flat place it
	stands on. spot: the chest. pads: small landing pads. things: what moves or does something (Outlands).
	nodes: how many of each mineral grow. ]]
	regions = {
		{
			id = "geode_canyon",
			shift = { -350, -350 },
			name = "Geode Canyon",
			from = 180,
			to = 270,
			landmark = { -278, -292, -8, 24 },
			spot = { -331, -262, MESA + 1 },
			pads = { { -372, -112, 3 } },
			nodes = { common = 7, uncommon = 7, special = 2, outland = 3 },
		},
		{
			id = "singing_forest",
			shift = { 350, -350 },
			name = "Singing Forest",
			from = 270,
			to = 360,
			landmark = { 292, -284, 4, 20 },
			spot = { 366, -166, 8 },
			pads = { { 318, -106, 4 } },
			nodes = { common = 8, uncommon = 7, special = 2, outland = 3 },
		},
		{
			id = "mirror_lake",
			shift = { 350, 350 },
			name = "Mirror Lake",
			from = 0,
			to = 90,
			landmark = { 286, 262, LAKE, 14 },
			spot = { 206, 332, 1 },
			pads = { { 372, 176, 2 } },
			nodes = { common = 7, uncommon = 7, special = 2, outland = 3 },
		},
		{
			id = "old_mine",
			shift = { -350, 350 },
			name = "Old Mine",
			from = 90,
			to = 180,
			landmark = { -290, 270, HILL, 19 },
			spot = { -226, 346, 6 },
			pads = { { -384, 150, 3 } },
			nodes = { common = 9, uncommon = 6, special = 2, outland = 3 },
		},
	},
}

-- after the hollows, or they would take the crust away
for _, group in GROUPS do
	local d = group.at
	local flat = math.sqrt(d[1] ^ 2 + d[3] ^ 2)
	for side = -1, if group.wide > 0 then 1 else -1 do
		local off = if group.wide > 0 then side * group.wide * 0.9 else 0
		table.insert(data.stamps, {
			ball = { GEODE[1] + d[1] * 29.5 - d[3] / flat * off, GEODE[2] + d[2] * 29.5, GEODE[3] + d[3] * 29.5 + d[1] / flat * off },
			r = if side == 0 or group.wide == 0 then 10 else 8.5,
			mat = "Sand",
		})
	end
end

for _, g in GEODES do
	local x, y, z, r = g[1], g[2], g[3], g[4]
	local wall = r * 0.82 -- inside of it all is hollow
	for _, one in {
		{ ball = { x, y, z }, r = r, mat = "Rock" },
		{ ball = { x, y, z }, r = wall + 1, mat = "LeafyGrass" },
		{ ball = { x, y, z }, r = wall - 5, mat = "Air" },
		{ ball = { x + g[5] * r * 0.8, y + g[6] * r * 0.8, z + g[7] * r * 0.8 }, r = r * 0.86, mat = "Air" }, -- broken open
	} do
		table.insert(data.wilds.stamps, one)
	end
end

return data
