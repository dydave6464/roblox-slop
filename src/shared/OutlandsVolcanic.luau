-- The Volcanic Planet beyond its heartland: the shape of its ground and its four regions. Plain numbers as in
-- OutlandsCrystal; what stands there is built by src/server/RegionsVolcanic.luau.
--
-- The regions were made round the heartland and are moved outward (`shift`); between them lie the wilds: tables of
-- rust along the lava river, a desert of black glass, smoking cones, and ochre terraces with hot springs. None of the
-- glow lies near the arena, so that the red marks of a fight stay the only ones.

-- The ground's materials by what they are here.
-- Every material has a tint and a brightness of its own under its colour (tried in Studio): Sandstone takes a red
-- best, Limestone turns it to ochre, Asphalt stays greyish. All come out much paler than the numbers in `colors` say.
local ASH, RUST, OCHRE, SULPHUR = "Asphalt", "Ground", "Limestone", "Sand"
local GLASS, EMBER = "Mud", "Sandstone"
local BASALT, GLOW, YARDSTONE = "Slate", "CrackedLava", "Pavement"

local STEP = 9 -- a terrace of the Basalt Steps
local FOOT = 2 -- the ground round the terraces
local TOP = FOOT + 4 * STEP
local DUNE = 34 -- the ash hill one slides down from
local SLAG = 21 -- the slag heap at the forge, as high as the anvil
local YARD = 3
local LEDGE = 31 -- the rock beside the river, with its chest

local STEPS = { -276, -270 } -- the middle of the terraces

-- The lava river: x, z and its bed. Its last point lies in the open: it falls over the edge.
local RIVER = {
	{ 212, -230, 4 }, { 252, -250, 1 }, { 292, -238, 0 }, { 330, -246, -2 }, { 350, -276, -4 }, { 334, -308, -6 },
	{ 306, -332, -8 }, { 312, -372, -10 }, { 330, -420, -12 },
}

-- Beyond its region the same bed goes on under the seam to the wide land (COURSE, below).
local RIVER_ON = { { 354, -492, -13 }, { 326, -575, -14 } }

-- The giant beast in the dunes: its back, from the tail to the neck, and where its head lies.
local BEAST = { { 232, 300 }, { 262, 282 }, { 292, 252 }, { 316, 218 }, { 330, 184 } }
-- The forge: the great chimney is the landmark; the anvil stands before it, its heel toward the slag heap.
local ANVIL = { -246, 242 }

-- Old streams of lava that cooled: { x, z } of each, from the heartland outward. A crack still glows in them.
local STREAMS = {
	{ { 24, -258 }, { -2, -300 }, { 26, -338 }, { 8, -384 }, { 34, -426 }, { 22, -462 } },
	{ { 96, -262 }, { 112, -306 }, { 92, -346 }, { 124, -388 }, { 120, -440 } },
	{ { -92, -262 }, { -112, -300 }, { -96, -344 }, { -122, -388 }, { -124, -442 } },
	{ { -262, -44 }, { -304, -20 }, { -342, -46 }, { -392, -24 }, { -448, -32 } },
	{ { -258, 62 }, { -304, 84 }, { -350, 70 }, { -398, 92 }, { -440, 84 } },
	{ { -96, 256 }, { -112, 302 }, { -86, 342 }, { -112, 392 }, { -98, 444 } },
	{ { 10, 262 }, { 34, 306 }, { 8, 352 }, { 38, 398 }, { 26, 452 } },
	{ { 318, -44 }, { 352, -20 }, { 392, -38 }, { 454, -14 } },
}
-- Thin cracks that run from stream to stream.
local CRACKS = {
	{ { -2, -300 }, { -34, -322 }, { -58, -318 }, { -96, -344 } },
	{ { 26, -338 }, { 56, -330 }, { 92, -346 } },
	{ { 8, -384 }, { -36, -402 }, { -74, -388 }, { -122, -388 } },
	{ { 124, -388 }, { 160, -372 }, { 186, -392 }, { 226, -376 } },
	{ { 112, -306 }, { 152, -300 }, { 176, -318 } },
	{ { -342, -46 }, { -354, -4 }, { -338, 34 }, { -350, 70 } },
	{ { -392, -24 }, { -418, 22 }, { -398, 92 } },
	{ { -342, -46 }, { -372, -78 }, { -366, -112 } },
	{ { -86, 342 }, { -44, 330 }, { -22, 356 }, { 8, 352 } },
	{ { -112, 392 }, { -62, 406 }, { -20, 392 }, { 38, 398 } },
	{ { -350, 70 }, { -338, 118 }, { -352, 166 }, { -344, 214 }, { -312, 262 } }, -- it fed the forge
	{ { -112, 302 }, { -146, 324 }, { -160, 366 }, { -142, 404 } },
	{ { 38, 398 }, { 72, 410 }, { 112, 398 } },
	{ { 392, -38 }, { 412, -82 }, { 398, -124 } },
}
-- Crust of the volcano's last outbreak, flat and dark, on the heartland: tongues that lead to the streams.
local CRUST = {
	{ 13, { { 122, -132 }, { 78, -150 }, { 66, -196 }, { 24, -262 } } },
	{ 15, { { 146, -160 }, { 128, -196 }, { 96, -264 } } },
	{ 12, { { 78, -150 }, { 12, -142 }, { -44, -186 }, { -92, -264 } } },
	{ 14, { { 184, -120 }, { 226, -92 }, { 262, -60 }, { 318, -44 } } },
	{ 13, { { 172, -156 }, { 190, -190 }, { 206, -228 } } },
	{ 12, { { -168, -58 }, { -214, -62 }, { -264, -44 } } },
	{ 11, { { -146, 92 }, { -196, 84 }, { -260, 62 } } },
	{ 13, { { -60, 176 }, { -76, 214 }, { -98, 258 } } },
	{ 12, { { 4, 152 }, { -8, 196 }, { 10, 264 } } },
	{ 16, { { -60, 176 }, { -28, 150 }, { 4, 152 } } },
	{ 15, { { 44, 178 }, { 88, 196 }, { 118, 230 } } },
}
-- Small dead volcanoes: x, z, height, studs from the rim of the crater to the foot
local CONES = {
	{ 58, -384, 22, 34 }, { -58, -356, 15, 25 }, { -374, 24, 21, 33 }, { -60, 372, 18, 28 }, { 74, 338, 23, 36 },
	{ 402, 28, 17, 27 }, { -172, 402, 20, 31 }, { 186, -350, 17, 27 }, { -404, -98, 15, 27 },
}
-- The dunes, all across the wind.
local DUNES = {
	{ 12, { { 256, 96 }, { 282, 134 }, { 290, 176 }, { 274, 212 } } },
	{ 14, { { 382, 164 }, { 376, 194 }, { 354, 230 } } },
	{ 8, { { 420, 124 }, { 418, 150 } } },
	{ 13, { { 176, 214 }, { 214, 246 }, { 224, 284 }, { 212, 308 } } },
	{ 12, { { 122, 262 }, { 154, 296 }, { 160, 340 }, { 138, 384 } } },
	{ 13, { { 322, 272 }, { 324, 300 }, { 306, 320 }, { 288, 334 } } },
}

-- Walls of hard rock that the ash has blown free: height and line
local RIDGES = {
	{ 9, { { 262, -96 }, { 296, -122 }, { 340, -118 }, { 366, -138 } } },
	{ 8, { { 274, -10 }, { 306, 14 }, { 350, 22 } } },
	{ 7, { { 268, 42 }, { 316, 56 }, { 356, 48 } } },
	{ 9, { { 170, -258 }, { 178, -300 }, { 216, -338 }, { 256, -396 } } },
	{ 8, { { -156, -270 }, { -174, -322 }, { -162, -366 } } },
	{ 9, { { -268, -98 }, { -304, -128 }, { -330, -122 } } },
	{ 8, { { -262, 118 }, { -296, 148 }, { -300, 186 } } },
	{ 9, { { -156, 268 }, { -172, 304 }, { -166, 340 }, { -196, 368 } } },
	{ 7, { { 60, 268 }, { 88, 296 }, { 120, 306 } } },
	{ 7, { { -56, -262 }, { -44, -286 }, { -58, -304 } } },
}

local WILDS = { changes = {} } -- the wide land: filled at the end of this file

local data = {
	seed = 4242,
	river = RIVER,
	steps = { middle = STEPS, step = STEP, foot = FOOT },
	beast = BEAST,
	slide = { { 221, 362 }, { 262, 308 } }, -- from the top of the hill down to the beast's tail
	lift = { -232, -228 },
	geyser = { 328, -182 },
	anvil = ANVIL,
	roll = { { 14, 122 }, { 6, 50 }, { 1.3, 18 } },
	crest = 22,
	ground = ASH,
	patch = RUST,
	patchLength = 82,
	cliff = BASALT,
	builder = "RegionsVolcanic",
	water = { color = { 20, 132, 150 }, areas = {} }, -- of the hot springs in the wilds; lava is never water
	colors = {
		[ASH] = { 84, 40, 20 }, [RUST] = { 98, 16, 2 }, [OCHRE] = { 112, 54, 14 }, [SULPHUR] = { 168, 100, 6 },
		[GLASS] = { 18, 8, 18 }, [EMBER] = { 122, 16, 3 }, [BASALT] = { 24, 10, 12 }, [GLOW] = { 255, 156, 64 }, [YARDSTONE] = { 50, 30, 26 },
	},
	radius = 1500,
	wilds = WILDS,
	changesBefore = #CRUST, -- the crust on the heartland went into the wilds
	changes = {},
	stamps = {
		-- two bridges of rock over the river
		{ arch = { { 286, 7, -262 }, { 300, 7, -214 } }, r = 6, rise = 8, mat = BASALT },
		{ arch = { { 326, 3, -284 }, { 374, 3, -272 } }, r = 6, rise = 9, mat = BASALT },
	},

	far = {
		{ offset = { 0.56, 0.0, -0.5 }, size = { 0.34, 0.03, 0.12 }, color = { 205, 82, 10 } }, -- the river
		{ offset = { 0.64, 0.0, -0.7 }, size = { 0.1, 0.03, 0.28 }, color = { 205, 82, 10 } },
		{ offset = { -0.58, 0.16, 0.54 }, size = { 0.03, 0.03, 0.03 }, color = { 255, 140, 40 } }, -- the forge's fire
		{ offset = { 0.0, 0.0, -0.74 }, size = { 0.05, 0.025, 0.36 }, color = { 180, 66, 12 } }, -- cracks
		{ offset = { -0.72, 0.0, 0.0 }, size = { 0.36, 0.025, 0.05 }, color = { 180, 66, 12 } },
	},

	regions = {
		{
			id = "lava_river",
			shift = { 350, -350 },
			name = "Lava River",
			from = 270,
			to = 360,
			landmark = { 206, -228, 8, 20 },
			spot = { 378, -196, LEDGE },
			pads = { { 382, -118, 4 } },
			nodes = { common = 8, uncommon = 7, special = 2, outland = 3 },
		},
		{
			id = "basalt_steps",
			shift = { -350, -350 },
			name = "Basalt Steps",
			from = 180,
			to = 270,
			landmark = { STEPS[1], STEPS[2], TOP, 24 },
			spot = { -318, -252, FOOT + 3 * STEP },
			pads = { { -380, -150, 3 } },
			nodes = { common = 8, uncommon = 7, special = 2, outland = 3 },
		},
		{
			id = "ash_dunes",
			shift = { 350, 350 },
			name = "Ash Dunes",
			from = 0,
			to = 90,
			landmark = { 290, 252, 0, 14 },
			spot = { 214, 372, DUNE },
			pads = { { 380, 112, 3 } },
			nodes = { common = 8, uncommon = 7, special = 2, outland = 3 },
		},
		{
			id = "broken_forge",
			shift = { -350, 350 },
			name = "Broken Forge",
			from = 90,
			to = 180,
			landmark = { -290, 268, YARD, 22 },
			spot = { -212, 304, SLAG },
			pads = { { -390, 160, 3 } },
			nodes = { common = 8, uncommon = 7, special = 2, outland = 3 },
		},
	},
}

local changes = data.changes
local function change(one)
	table.insert(changes, one)
end

-- A line as lava runs: between its points it wanders up to `far` studs to the side.
local roll = 159
local function crooked(line, far: number)
	local out = { line[1] }
	for i = 1, #line - 1 do
		local a, b = line[i], line[i + 1]
		local dx, dz = b[1] - a[1], b[2] - a[2]
		local long = math.sqrt(dx * dx + dz * dz)
		local n = math.max(1, math.floor(long / 15 + 0.5))
		for k = 1, n - 1 do
			roll = (roll * 48271) % 2147483647
			local side = (roll / 2147483647 * 2 - 1) * far
			table.insert(out, { a[1] + dx * k / n - dz / long * side, a[2] + dz * k / n + dx / long * side })
		end
		table.insert(out, b)
	end
	return out
end

---------------------------------------------------------------- on the heartland: colour alone, it stays flat
for _, crust in CRUST do
	table.insert(WILDS.changes, { path = crooked(crust[2], 6), r = crust[1], edge = 1, add = 0, mat = GLASS })
end

---------------------------------------------------------------- round the regions, on the ground they were made on
for i, straight in STREAMS do
	local line = crooked(straight, 6)
	change({ at = straight[#straight], r = 24, edge = 40, level = 3, rough = 10 }) -- a gap in the crest of the rim
	change({ path = line, r = 15, edge = 13, add = 4, rough = 16, mat = BASALT, matEdge = 5 })
	change({ path = line, r = if i % 2 == 0 then 2.5 else 4, edge = 6, add = -3, mat = GLOW })
end
for _, straight in CRACKS do
	local line = crooked(straight, 6)
	change({ path = line, r = 7, edge = 9, add = 2, rough = 8, mat = BASALT })
	change({ path = line, r = 1.5, edge = 5, add = -2, mat = GLOW })
end
for _, ridge in RIDGES do
	local line = crooked(ridge[2], 7)
	change({ path = line, r = 1, edge = 17, add = ridge[1], rough = 18, mat = BASALT, matEdge = 7 })
end
for _, cone in CONES do
	local at = { cone[1], cone[2] }
	change({ at = at, r = 7, edge = cone[4], add = cone[3], rough = 8, mat = BASALT, matEdge = cone[4] * 0.55 })
	change({ at = at, r = 2, edge = 8, add = -9, mat = GLOW, matEdge = 3 })
end

---------------------------------------------------------------- Ash Dunes
change({ at = { 290, 252 }, r = 46, edge = 40, level = 1 })
for _, dune in DUNES do
	change({ path = dune[2], r = 1, edge = 21, add = dune[1] })
end
change({ at = { 214, 372 }, r = 9, edge = 58, level = DUNE })
change({ path = BEAST, r = 16, edge = 24 }) -- it lies in a hollow it has pressed into the ash
change({ at = { 343, 152 }, r = 30, edge = 34, level = 0 }) -- nothing hides its head from the landing pad

---------------------------------------------------------------- Basalt Steps: terraces, and a gully to the lift
change({ at = STEPS, r = 110, edge = 26, level = FOOT })
for i, r in { 98, 76, 54, 34 } do
	change({ at = STEPS, r = r, edge = 5, add = STEP, rough = 26 - 5 * i, mat = if i % 2 == 1 then BASALT else ASH })
end
change({ path = { { -186, -182, 0 }, { -206, -204, FOOT }, { -232, -228, FOOT } }, r = 9, edge = 5, mat = BASALT })

---------------------------------------------------------------- Broken Forge
change({ at = { -272, 252 }, r = 62, edge = 32, level = YARD, rough = 12 })
change({ at = { -272, 252 }, r = 44, edge = 6, add = 0, mat = YARDSTONE })
change({ at = { -212, 304 }, r = 12, edge = 31, level = SLAG, mat = BASALT, matEdge = 16 })
change({ path = { { -186, 184, 0 }, { -212, 204, YARD }, { -240, 222, YARD } }, r = 8, edge = 18, mat = BASALT })

---------------------------------------------------------------- Lava River
change({ at = { 378, -196 }, r = 24, edge = 15, level = LEDGE, rough = 14, mat = BASALT })
change({ path = RIVER, r = 24, edge = 30, mat = BASALT, rough = 14 }) -- its valley, 6 studs over the bed (below)
changes[#changes].path = {}
local bed = table.clone(RIVER)
table.move(RIVER_ON, 1, #RIVER_ON, #bed + 1, bed)
for i, p in bed do
	changes[#changes].path[i] = { p[1], p[2], p[3] + 6 }
end
change({ path = bed, r = 7, edge = 12, mat = GLOW, matEdge = 3 })
change({ path = { { 182, -186, 0 }, { 196, -196, 4 } }, r = 8, edge = 16, mat = BASALT })

---------------------------------------------------------------- where nothing may grow: ways that leave the ground as it is (no reach)
for _, line in {
	{ { 334, 176 }, { 354, 128 }, { 396, 98 } }, -- before the beast's head, on both its sides
	{ { 322, 172 }, { 338, 118 }, { 376, 90 } },
	{ { -273, 249 }, { -285, 230 } }, -- where the ingots lie
	{ { -213, 288 }, { -256, 209 } }, -- along both sides of the anvil, and under its bridge
	{ { -225, 295 }, { -268, 215 } },
	{ { -326, 288 }, { -320, 306 } }, -- the foot of the second chimney, and the third, which fell
	{ { -254, 309 }, { -290, 325 } },
} do
	change({ path = line, r = -1, edge = 0.5 })
end

---------------------------------------------------------------- the wilds (real places: studs from the planet's middle)
WILDS.changesBefore = 0
WILDS.roll = { { 30, 420 }, { 12, 118 }, { 4, 47 }, { 1.2, 17 } }
WILDS.crest = 30
WILDS.quarters = {
	{ -- south-east: a desert of black glass; its dunes are sharp, fire shines out of the troughs
		from = 0, to = 90, ground = GLASS, patch = EMBER, patchLength = 90, patchFrom = 0.3, cliff = BASALT, path = ASH,
		shapes = {
			{ kind = "dunes", height = 13, length = 96, turn = 28 },
			{ kind = "ridges", height = -4, length = 330, width = 0.03, mat = GLOW },
		},
	},
	{ -- south-west: warm ash between smoking cones, split by fire
		from = 90, to = 180, ground = ASH, patch = RUST, patchLength = 150, patchFrom = 0.03, cliff = BASALT, path = GLASS,
		shapes = {
			{ kind = "roll", height = 22, length = 140 },
			{ kind = "ridges", height = 9, length = 210, width = 0.16, mat = BASALT },
			{ kind = "ridges", height = -4, length = 170, width = 0.05, mat = GLOW },
		},
	},
	{ -- north-west: ochre terraces, yellow with sulphur
		from = 180, to = 270, ground = OCHRE, patch = SULPHUR, patchLength = 120, patchFrom = 0.14, cliff = BASALT, path = GLASS,
		shapes = {
			{ kind = "roll", height = 40, length = 230 },
			{ kind = "terraces", step = 15, riser = 0.34, mat = RUST },
		},
	},
	{ -- north-east: red tables with walls of dark rock, and the great river of lava
		from = 270, to = 360, ground = EMBER, patch = RUST, patchLength = 140, patchFrom = 0.1, cliff = BASALT, path = GLASS,
		shapes = {
			{ kind = "roll", height = 58, length = 260 },
			{ kind = "terraces", step = 19, riser = 0.3, mat = BASALT },
		},
	},
}
local function wild(one)
	table.insert(WILDS.changes, one)
	return one
end

-- the great river goes on from the region to the edge of the land
local COURSE = {
	{ 680, -770, -12 }, { 704, -842, -13 }, { 676, -925, -14 }, { 738, -1008, -15 }, { 846, -1036, -16 }, { 902, -1120, -17 }, { 960, -1200, -18 },
}
data.course = COURSE
local valley = wild({ path = {}, r = 28, edge = 44, mat = BASALT, rough = 22, roughLength = 48 })
for i, p in COURSE do
	valley.path[i] = { p[1], p[2], p[3] + 6 }
end
wild({ path = COURSE, r = 7, edge = 12, mat = GLOW, matEdge = 3 })

-- fire from the volcano: cracks that glow, out of the heartland and into every quarter
for i, line in {
	{ { 24, -262 }, { 110, -380 }, { 86, -540 }, { 226, -700 }, { 208, -880 }, { 330, -1010 }, { 296, -1180 }, { 390, -1380 } },
	{ { 318, -44 }, { 430, 24 }, { 566, 10 }, { 716, 108 }, { 900, 84 }, { 1090, 40 }, { 1250, 116 }, { 1440, 90 } },
	{ { 10, 264 }, { -44, 400 }, { -156, 560 }, { -120, 730 }, { -236, 860 }, { -250, 960 } }, -- to the first cone
	{ { -264, -44 }, { -400, 24 }, { -560, 116 }, { -690, 120 }, { -770, 210 } }, -- and to the nearest one
	{ { 200, -214 }, { 300, -260 }, { 372, -372 }, { 480, -470 } }, -- toward the spring of the river
	{ { -98, 262 }, { -190, 330 }, { -330, 360 }, { -440, 470 } }, -- toward the forge
} do
	local way = crooked(line, 9)
	wild({ path = way, r = 12, edge = 22, add = 4, rough = 18, roughLength = 40, mat = BASALT, matEdge = 4 })
	wild({ path = way, r = if i <= 4 then 5 else 3.5, edge = 8, add = -5, mat = GLOW })
end

-- the chain of cones: x, z, height, studs from the rim of the crater to the foot
for _, cone in {
	{ -250, 1010, 74, 105 }, { -470, 1150, 58, 88 }, { -700, 1090, 88, 128 }, { -930, 960, 62, 92 }, { -1090, 740, 82, 118 }, { -1200, 500, 60, 88 },
	{ -70, 1220, 50, 78 }, { -790, 250, 42, 60 },
} do
	local at = { cone[1], cone[2] }
	wild({ at = at, r = 11, edge = cone[4], add = cone[3], rough = 34, roughLength = 58, mat = BASALT, matEdge = cone[4] * 0.42 })
	wild({ at = at, r = 9, edge = 24, add = -24, mat = GLOW, matEdge = 7 }) -- wide enough to walk out of
	for k = 1, 3 do -- what ran down its sides
		local turn = k * 2.1 + cone[1] * 0.013
		local ux, uz, far = math.cos(turn), math.sin(turn), cone[4] + 34
		wild({ path = crooked({ { at[1] + ux * 16, at[2] + uz * 16 }, { at[1] + ux * far, at[2] + uz * far } }, 8), r = 2.5, edge = 6, add = -3, mat = GLOW })
	end
end

-- the great dunes, all across the wind: height, studs to the foot, line
for _, dune in {
	{ 40, 58, { { 1190, 150 }, { 1270, 230 }, { 1390, 220 } } },
	{ 58, 80, { { 940, 430 }, { 1080, 520 }, { 1240, 500 }, { 1350, 400 } } },
	{ 46, 66, { { 900, 790 }, { 1020, 850 }, { 1160, 800 } } },
	{ 50, 72, { { 700, 960 }, { 790, 1060 }, { 940, 1090 } } },
	{ 58, 80, { { 500, 1130 }, { 600, 1230 }, { 760, 1260 } } },
	{ 40, 58, { { 130, 700 }, { 210, 820 }, { 350, 850 } } },
} do
	wild({ path = dune[3], r = 2, edge = dune[2], add = dune[1], mat = EMBER, matEdge = 9 }) -- the light catches on their edge
end

-- the high plain in the north-west: one long wall of cliffs, broken by a gap
for _, plain in {
	{ 52, 150, { { -1330, -170 }, { -1200, -420 }, { -1090, -660 } } },
	{ 52, 130, { { -860, -960 }, { -640, -1140 }, { -330, -1210 } } },
	{ 30, 70, { { -1290, -330 }, { -1180, -560 } } },
	{ 34, 60, { { -760, -1100 }, { -560, -1220 } } },
} do
	wild({ path = plain[3], r = plain[2], edge = 32, add = plain[1], rough = 70, roughLength = 95 })
end

---------------------------------------------------------------- the great bodies of rock: arch, claw, chimneys, giant
WILDS.stamps = {}
-- Rock along a bent line { x, y, z, r }: balls so close that they run into each other, knotted and torn by `rough` (a
-- share of the radius), or it looks like a hose. x, z count from `at`.
local function limb(at, line, mat: string, rough: number?)
	local much = rough or 0.36
	local function point(i)
		return line[math.clamp(i, 1, #line)]
	end
	for i = 1, #line - 1 do
		local a, b, c, d = point(i - 1), point(i), point(i + 1), point(i + 2)
		local long = math.sqrt((c[1] - b[1]) ^ 2 + (c[2] - b[2]) ^ 2 + (c[3] - b[3]) ^ 2)
		local n = math.max(1, math.ceil(long / (0.8 * math.min(b[4], c[4]))))
		for k = 0, if i == #line - 1 then n else n - 1 do
			local t, p = k / n, {}
			for q = 1, 4 do -- a smooth bend through all points
				p[q] = 0.5 * (2 * b[q] + (c[q] - a[q]) * t + (2 * a[q] - 5 * b[q] + 4 * c[q] - d[q]) * t * t + (3 * b[q] - a[q] - 3 * c[q] + d[q]) * t * t * t)
			end
			local x, y, z = at[1] + p[1], p[2], at[2] + p[3]
			local wide = p[4] * much * 1.6
			table.insert(WILDS.stamps, {
				ball = { x + wide * math.noise(y / 17.3, z / 23.1, x / 25.7), y, z + wide * math.noise(x / 24.9, y / 16.7, z / 23.3 + 40) },
				r = math.max(5, p[4] * (1 + much * 1.2 * math.noise(x / 19.3, y / 13.1, z / 21.7 + 80))),
				mat = mat,
			})
		end
	end
end

-- A spire of rock that grows out of roots: x, z, height, how far its top leans over, radius at the foot
local function spire(at, foot: number, v, mat: string)
	local x, z, high, r = v[1], v[2], v[3], v[6]
	limb(at, {
		{ x, foot - 4, z, r * 1.15 }, { x + v[4] * 0.05, foot + high * 0.25, z + v[5] * 0.05, r * 0.86 },
		{ x + v[4] * 0.3, foot + high * 0.6, z + v[5] * 0.3, r * 0.6 }, { x + v[4], foot + high - 5, z + v[5], 5.2 },
	}, mat, 0.45)
	for k = 0, 2 do
		local a = x * 0.7 + z * 0.4 + k * 2.1 + (k % 2) * 0.4
		local ux, uz = math.cos(a), math.sin(a)
		limb(at, {
			{ x + ux * r * 1.75, foot - 5, z + uz * r * 1.75, math.max(6, r * 0.6) }, { x + ux * r * 1.05, foot + high * (0.12 + 0.05 * k), z + uz * r * 1.05, math.max(5.5, r * 0.52) },
			{ x + ux * r * 0.5 + v[4] * 0.2, foot + high * (0.34 + 0.12 * k), z + uz * r * 0.5 + v[5] * 0.2, 5 },
		}, mat, 0.3)
	end
end

local ARCH = { 330, -1035 } -- over the glowing stream; behind it a claw of rock that never met its other half
for _, strand in { -8, 8 } do -- a slab, higher than it is thick: two strands side by side
	local b = strand / 8
	limb(ARCH, { { -80, -20, strand * 1.5, 16 }, { -64, 20, strand, 13 + b }, { -38, 56 + b * 3, strand * 0.7, 10 }, { 0, 72 - b * 2, strand * 0.5, 8.5 }, { 36, 58 + b * 3, strand * 0.7, 9.5 }, { 58, 22, strand, 12 - b }, { 72, -22, strand * 1.5, 16 } }, RUST)
end
limb(ARCH, { { -100, -20, 6, 13 }, { -84, 10, 3, 9 }, { -62, 38, 0, 6.5 }, { -44, 57, 0, 5 } }, RUST) -- buttresses
limb(ARCH, { { 92, -20, -10, 12 }, { 78, 8, -6, 8 }, { 58, 36, -2, 6 }, { 44, 54, 0, 5 } }, RUST)
limb(ARCH, { { 90, -20, 46, 12 }, { 85, 22, 48, 9.5 }, { 68, 50, 50, 8.5 }, { 42, 64, 50, 6.5 } }, BASALT)
limb(ARCH, { { 108, -20, 40, 11 }, { 98, 14, 44, 8 }, { 80, 44, 48, 6 } }, BASALT)

-- The chimneys: x, z, height, how far their tops lean over, radius at the foot
local VENTS = { { 0, 0, 84, 9, -5, 14 }, { 27, 10, 52, 8, 6, 11 }, { -24, 15, 63, -9, 4, 12 }, { 7, -28, 41, 5, -9, 10 }, { -31, -17, 33, -7, -5, 9 }, { 33, -21, 26, 7, -2, 8 }, { -6, 36, 29, 0, 8, 8 } }
local VENTS_AT, VENTS_Y = { -460, 960 }, -8
data.vents = VENTS
for _, v in VENTS do
	spire(VENTS_AT, VENTS_Y, v, BASALT)
end

-- The giant that turned to stone when it climbed out of the glass: down on one knee, a fist on the ground, the other
-- hand toward the sky. It looks north, to the path.
local GIANT, GIANT_Y = { 330, 1050 }, 12
for _, part in {
	{ { 0, -6, 12, 23 }, { 0, 18, 9, 16 }, { 0, 42, 2, 21 }, { 0, 54, -3, 17 } }, -- from the hips to the chest
	{ { -36, 52, 1, 15 }, { -14, 55, 0, 16 }, { 14, 55, 0, 16 }, { 36, 53, 1, 15 } }, -- its shoulders
	{ { 0, 58, -4, 13 }, { 0, 70, -12, 10.5 }, { 0, 81, -18, 13 } }, -- neck and head
	{ { 0, 73, -20, 9 }, { 0, 69, -30, 7 } }, -- its jaw, thrust forward
	{ { -7, 87, -26, 5.4 }, { 7, 87, -26, 5.4 } }, -- its brow
	{ { 37, 51, 0, 13 }, { 58, 41, -10, 9.5 }, { 66, 58, -24, 10 }, { 65, 78, -32, 7 }, { 62, 87, -37, 8.5 } },
	{ { -37, 50, 0, 13 }, { -58, 32, -10, 9.5 }, { -56, 14, -28, 10.5 }, { -52, 3, -40, 11 } },
	{ { 14, 6, 2, 16 }, { 25, 24, -26, 14 }, { 28, 12, -40, 10.5 }, { 28, -4, -42, 10 }, { 28, -4, -54, 8 } },
	{ { -14, 0, 4, 16 }, { -26, 2, -10, 13 }, { -30, -4, 22, 11 } },
} do
	for _, p in part do
		p[2] += GIANT_Y
	end
	limb(GIANT, part, ASH, 0.14)
end
data.giant = GIANT

-- Hot springs: x, z, radius, height of the water. Round each the ground has rings of colour.
local SPRINGS_AT = { -930, -260 }
local SPRINGS = { { 0, 0, 34, -9 }, { 76, -46, 17, -7 }, { -76, 40, 19, -8 }, { 42, 70, 13, -8 }, { -34, -76, 12, -6 } }
data.springs = SPRINGS
local pools = {}
for i, spring in SPRINGS do
	local at, r = { SPRINGS_AT[1] + spring[1], SPRINGS_AT[2] + spring[2] }, spring[3]
	wild({ at = at, r = r + 28, edge = 26, level = spring[4] + 1.6, rough = 12 })
	pools[i] = { at = at, r = r + (if i == 1 then 16 else 13), level = spring[4] } -- to its own shore, never over the next basin
end
WILDS.water = { areas = pools }
for ring, mat in { SULPHUR, RUST, EMBER, OCHRE, SULPHUR } do -- from outside inward; the last one shines through the water
	for _, spring in SPRINGS do
		wild({ at = { SPRINGS_AT[1] + spring[1], SPRINGS_AT[2] + spring[2] }, r = spring[3] * (1.5 - 0.15 * ring) + 7, edge = 1, add = 0, mat = mat })
	end
end
for _, tower in { { -72, -36, 82, 2, -4, 14 }, { -56, -58, 46, -6, 4, 10 }, { 30, -74, 42, 4, 3, 10 } } do
	spire(SPRINGS_AT, -10, tower, if tower[3] > 60 then SULPHUR else OCHRE)
end

-- What the drill threw up when it broke out of the ground.
local DRILL = { -1010, 350 }
wild({ at = DRILL, r = 33, edge = 24, add = 9, rough = 26, roughLength = 15, mat = BASALT, matEdge = 9 })

for i, spring in SPRINGS do -- the basins, after all else: nothing fills them up again
	local deep = if i == 4 then 1.4 else 2.2 -- the geyser reaches whoever stands on the floor of its spring
	wild({ at = { SPRINGS_AT[1] + spring[1], SPRINGS_AT[2] + spring[2] }, r = spring[3] + 2, edge = math.max(14, (spring[3] + 2) * 0.7), level = spring[4] - deep })
end
-- gullies that lead out of two hollows behind the cliffs, 20 degrees at most
wild({ path = { { -1212, -768, 6 }, { -1176, -742, 21 }, { -1128, -718, 38 } }, r = 8, edge = 22, mat = BASALT, matEdge = 4 })
wild({ path = { { -624, -1254, 36 }, { -640, -1208, 53 }, { -656, -1158, 72 } }, r = 8, edge = 20, mat = BASALT, matEdge = 4 })

---------------------------------------------------------------- what there is to find
WILDS.sights = {
	{ id = "broken_bridge", at = { 792, -1022 }, radius = 105, flats = { { 11, 43, 15, 3 }, { -11, -43, 15, 3 }, { 28, 108, 15, 12 }, { -28, -108, 15, 8 } }, nodes = { common = 4, uncommon = 3 }, pad = { 92, 44, 8 } },
	{ id = "lava_arch", at = ARCH, radius = 105, flats = { { -70, -5, 16, -11 }, { 66, 5, 16, -12 } }, nodes = { common = 4, uncommon = 3 } },
	{ id = "cargo_wreck", at = { 1030, -330 }, radius = 100, flats = { { 0, 0, 40, 8 }, { -46, 40, 18, 8 } }, nodes = { common = 4, uncommon = 3 } },
	{ id = "blade_ring", at = { 1050, 300 }, radius = 100, flats = { { 0, 0, 62, 4 } }, nodes = { common = 4, uncommon = 3 } },
	{ id = "storm_glass", at = { 1010, 620 }, radius = 95, flats = { { 0, 0, 10 }, { 50, 18, 9 }, { -42, 36, 9 }, { 14, -52, 8 } }, nodes = { common = 4, uncommon = 3 } },
	{ id = "petrified_giant", at = GIANT, radius = 105, flats = { { 0, -8, 52, GIANT_Y } }, nodes = { common = 4, uncommon = 3 } },
	{ id = "smoking_vents", at = VENTS_AT, radius = 95, flats = { { 0, 0, 48, VENTS_Y } }, nodes = { common = 4, uncommon = 3 } },
	{ id = "giant_drill", at = DRILL, radius = 90, flats = { { 0, 0, 19, 0 } }, nodes = { common = 4, uncommon = 3 } },
	{ id = "hot_springs", at = SPRINGS_AT, wet = true, radius = 115, flats = {}, nodes = { common = 4, uncommon = 3 } },
	{ id = "column_gate", at = { -330, -930 }, radius = 100, flats = { { -44, 0, 24, 14 }, { 44, 0, 24, 14 }, { 0, 0, 20, 14 } }, nodes = { common = 4, uncommon = 3 } },
}
WILDS.pads = { { 930, -190 }, { 205, 965 }, { -880, 440 }, { -200, -810 } }
WILDS.path = {
	mat = GLASS, width = 9,
	points = {
		{ 960, -120 }, { 985, 60 }, { 905, 240 }, { 800, 430 }, { 792, 560 }, { 742, 660 }, { 664, 765 }, { 620, 855 }, -- past the beast
		{ 470, 950 }, { 240, 905 }, { 20, 850 }, { -130, 745 }, { -235, 640 }, { -340, 525 },
		{ -440, 540 }, { -520, 520 }, { -620, 556 }, { -720, 612 }, { -830, 630 }, -- through the forge's yard
		{ -930, 520 }, { -920, 350 }, { -905, 180 }, { -880, 0 }, { -840, -160 }, { -800, -330 }, { -830, -450 },
		{ -740, -508 }, { -650, -503 }, { -590, -498 }, { -530, -505 }, { -470, -550 }, -- under the terraces
		{ -380, -560 }, { -270, -690 }, { -80, -800 }, { 90, -830 }, { 218, -790 }, { 330, -700 }, { 420, -590 },
		{ 500, -537 }, { 560, -530 }, { 592, -440 }, { 588, -395 }, { 650, -330 }, { 800, -240 }, -- past the spring of the river
	},
}
WILDS.far = {
	{ at = { 792, 0, -1024 }, size = { 210, 6, 34 }, color = { 215, 90, 14 } }, -- the river
	{ at = { 1050, 45, 300 }, size = { 104, 90, 104 }, color = { 40, 26, 48 }, kind = "cylinder" }, -- the ring of blades
	{ at = { 330, 40, 1050 }, size = { 60, 86, 50 }, color = { 122, 92, 78 } }, -- the giant
	{ at = { -460, 40, 960 }, size = { 50, 80, 50 }, color = { 70, 52, 50 } }, -- the chimneys
	{ at = { -930, 1, -260 }, size = { 74, 3, 74 }, color = { 30, 150, 160 }, kind = "cylinder" }, -- the springs
	{ at = { -330, 45, -930 }, size = { 120, 86, 30 }, color = { 74, 62, 64 } }, -- the gate of columns
}

return data
