-- The Frozen Planet beyond its heartland: the shape of its ground and its four regions. Plain numbers, local to
-- the planet's middle: x east, z south, y above the heartland. What stands there is built by
-- src/server/RegionsFrozen.luau. How a planet's file is made: Relief (changes) and Outlands (regions).
local WALL = 56 -- top of the glacier
local SEA = -7 -- the frozen sea between its waves
local CRATER = -5 -- where the great machine came down
local SUMMIT = 88

-- The way down from the summit: the ground is cut to it, the builder lays the ice on it. x, z, y. It ends on
-- level snow, wide and free, before the landing pad.
local SLIDE = { -- no bend of more than 18 degrees: on a slope each makes a lip in the floor
	{ 274, -279, SUMMIT }, { 271.1, -274, 87.2 }, { 270.6, -272.4, 86.7 }, { 270.6, -270.2, 85.8 }, { 271.4, -266.8, 84.1 }, { 272.8, -264, 82.3 },
	{ 275, -261.6, 80.4 }, { 278.8, -259, 77.6 }, { 282.4, -257.7, 74.9 }, { 289.4, -257, 69.7 }, { 300.3, -257.5, 61.6 }, { 304.4, -256.9, 58.7 },
	{ 309, -254.8, 54.8 }, { 315.1, -250.1, 49.1 }, { 320, -243.8, 43.2 }, { 323, -237.1, 37.9 }, { 325, -225.6, 30.4 }, { 322.9, -208.4, 20.5 },
	{ 319.2, -190.5, 12.4 }, { 317, -172.5, 6.8 }, { 318, -146, 4 },
}

---------------------------------------------------------------- the wilds: real studs from the planet's middle
-- the rift of the glacier, round the Glacier Wall from west to north, 95 studs deep; at both ends one walks out of it
local RIFT = { -- x, z, the height of its floor
	{ -1255, -150, -80 }, { -1265, -300, -94 }, { -1205, -480, -88 }, { -1060, -640, -98 }, { -1030, -830, -92 }, { -860, -975, -74 }, { -700, -1120, -72 },
	{ -480, -1175, -86 }, { -300, -1235, -84 },
}
local CAVE = { -980, -455, 6 } -- the hall in the ice: x, z, and the height of its floor
local CAVE_HALL = { CAVE[1], CAVE[3], CAVE[2] }
local CAVE_DOOR = { -884, -396, 5 } -- where one goes in
-- an arch of rock in the mountains
local ARCH = { arch = { { 494, 10, -1012 }, { 630, 10, -912 } }, r = 15, rise = 74, mat = "Rock" }
-- the wave that froze as it broke, along its crest; it rolls toward the heartland
local WAVE = { { -1165, 440 }, { -1085, 650 }, { -925, 855 }, { -730, 1005 }, { -505, 1105 } }
local WAVE_HIGH = 96
-- the furrow the star ship tore into the plain
local FURROW = { { 1450, 470 }, { 1290, 392 }, { 1120, 318 }, { 985, 272 } }

local data = {
	slide = SLIDE, -- for the builder
	rift = RIFT,
	cave = CAVE,
	caveDoor = CAVE_DOOR,
	arch = ARCH,
	wave = WAVE,
	furrow = FURROW,
	seed = 7351,
	roll = { { 20, 140 }, { 5, 56 }, { 0.8, 20 } },
	crest = 18,
	ground = "Snow",
	patch = "Glacier",
	patchLength = 88,
	cliff = "Glacier",
	builder = "RegionsFrozen",
	colors = {
		Snow = "top", Glacier = { 84, 122, 168 }, Ice = { 82, 138, 194 }, Rock = { 50, 60, 84 },
		Sand = { 26, 70, 160 }, Ground = { 22, 36, 112 }, -- the glacier; the depth of its cracks and the dark mountains
		Limestone = { 26, 112, 128 }, Sandstone = { 78, 164, 172 }, -- the turquoise sea and its crests
		Asphalt = { 48, 54, 86 }, Mud = { 30, 98, 92 }, -- what lay under the plain; the green of the lights on the mountains
		LeafyGrass = { 104, 88, 172 }, -- shadows on the storm plain
		Cobblestone = { 158, 176, 208 }, -- the path round
	},

	radius = 1500,
	--[[ The wide land round the heartland and the regions: whatever stands here takes the place of the field of the same
	name beside it, which then holds for the ground inside the regions only (see Relief.join). ]]
	wilds = {
		roll = { { 30, 400 }, { 14, 118 }, { 5, 47 }, { 1.2, 17 } },
		crest = 34,
		quarters = {
			{ -- south-east, round the graveyard: the storm plain, long drifts with violet shadows between them
				from = 4, to = 96, ground = "Snow", cliff = "Rock", patch = "LeafyGrass", patchFrom = 0.24, patchLength = 150, path = "Asphalt",
				shapes = { { kind = "dunes", height = 13, length = 96, turn = 62, mat = "LeafyGrass" } },
			},
			{ -- south-west, round the ship: a turquoise sea, frozen while it rolled
				from = 96, to = 186, ground = "Limestone", cliff = "Ice", patch = "Snow", patchFrom = 0.42, patchLength = 130,
				shapes = { { kind = "dunes", height = 17, length = 140, turn = 135, mat = "Sandstone" } },
			},
			{ -- north-west, round the wall: the glacier, split by crevasses
				from = 186, to = 277, ground = "Sand", cliff = "Ice", patch = "Sandstone", patchFrom = 0.3, patchLength = 140,
				shapes = { { kind = "roll", height = 44, length = 230 }, { kind = "ridges", height = -17, length = 200, width = 0.075, mat = "Ground" } },
			},
			{ -- north-east, round the peaks: dark mountains, snow on their backs
				from = 277, to = 364, ground = "Ground", cliff = "Rock", patch = "Mud", patchFrom = 0.28, patchLength = 150,
				shapes = { { kind = "ridges", height = 27, length = 215, width = 0.17, mat = "Snow" } },
			},
		},
		changesBefore = 0,
		changes = {
			-- the ways from the heartland to the regions
			{ path = { { -178, -178, 0 }, { -280, -300, 3 }, { -420, -400, 3 }, { -534, -534, 0 } }, r = 8, edge = 28, rough = 4, mat = "Cobblestone" },
			{ path = { { -178, 178, 0 }, { -290, 260, 3 }, { -390, 380, 2 }, { -486, 480, 1 } }, r = 8, edge = 28, rough = 4, mat = "Cobblestone" },
			{ path = { { 178, -178, 0 }, { 300, -260, 3 }, { 400, -410, 3 }, { 520, -560, 1 } }, r = 8, edge = 28, rough = 4, mat = "Cobblestone" },
			{ path = { { 178, 178, 0 }, { 270, 310, 2 }, { 410, 400, 2 }, { 532, 538, 0 } }, r = 8, edge = 28, rough = 4, mat = "Asphalt" },
		},
		stamps = {
			ARCH, -- snow lies on it
			{ ball = { 562, 75, -962 }, r = 12, mat = "Snow" }, { ball = { 545, 73, -974 }, r = 10, mat = "Snow" }, { ball = { 580, 72, -949 }, r = 10, mat = "Snow" },
			{ hall = CAVE_HALL, r = 40, height = 36, floor = "Glacier" },
			{ tunnel = { { CAVE_DOOR[1] + 24, CAVE_DOOR[3], CAVE_DOOR[2] + 16 }, { -940, 5, -430 }, CAVE_HALL }, width = 22, height = 20, floor = "Snow" },
			{ tunnel = { CAVE_HALL, { -1030, -26, -515 }, { -1100, -90, -592 } }, width = 20, height = 18, floor = "Ground" },
		},
		sights = {
			-- north-west
			{ id = "blade_ring", at = { -925, -185 }, radius = 95, flats = { { 0, 0, 52 } }, nodes = { common = 4, uncommon = 2 } },
			{ id = "ice_cave", at = { CAVE[1], CAVE[2] }, radius = 125, flats = {}, nodes = { common = 4, uncommon = 2 } },
			{ id = "fang_gate", at = { -780, -1047 }, radius = 120, flats = {}, nodes = { common = 4, uncommon = 2 } },
			-- north-east
			{ id = "aurora_crown", at = { 215, -1035 }, radius = 95, flats = { { 0, 0, 34 } }, nodes = { common = 4, uncommon = 2 } },
			{ id = "frost_arch", at = { 562, -962 }, radius = 105, flats = { { 0, 0, 30, 12 } }, nodes = { common = 4, uncommon = 2 } },
			{ id = "giants_sword", at = { 1035, -245 }, radius = 95, flats = {}, nodes = { common = 4, uncommon = 2 } },
			-- south-east
			{ id = "star_wreck", at = { 962, 264 }, radius = 115, flats = { { 0, 0, 26, -7 } }, nodes = { common = 4, uncommon = 2 } },
			{ id = "drill_tower", at = { 1010, 890 }, radius = 95, flats = { { 52, 0, 8, 8 }, { -58, 34, 16 } }, nodes = { common = 4, uncommon = 2 } },
			{ id = "buried_titan", at = { 325, 1030 }, radius = 100, flats = { { 0, 0, 34 }, { 66, -30, 12 } }, nodes = { common = 4, uncommon = 2 } },
			-- south-west
			{ id = "leviathan", at = { -345, 1010 }, radius = 110, flats = {}, nodes = { common = 4, uncommon = 2 } },
			{ id = "great_wave", at = { -850, 790 }, radius = 110, flats = {}, nodes = { common = 4, uncommon = 2 } },
			{ id = "fang_reef", at = { -1035, 205 }, radius = 95, flats = { { 0, 0, 18 } }, nodes = { common = 4, uncommon = 2 } },
		},
		pads = { { 1015, 118 }, { -130, 985 }, { -1005, -55 }, { 245, -765 } },
		path = {
			mat = "Cobblestone",
			points = {
				{ 560, 490 }, { 468, 590 }, { 484, 645 }, { 450, 690 }, { 390, 800 }, { 190, 905 }, -- the storm plain
				{ -190, 900 }, { -400, 790 }, { -478, 756 }, { -490, 715 }, { -474, 675 }, { -500, 560 }, { -560, 470 }, { -700, 440 }, { -810, 390 }, { -900, 240 }, { -950, 20 }, -- the sea
				{ -860, -90 }, { -800, -230 }, { -740, -390 }, { -615, -392 }, { -530, -500 }, { -445, -600 }, { -390, -730 }, { -240, -860 }, { 0, -905 }, -- the glacier
				{ 260, -900 }, { 395, -745 }, { 470, -620 }, { 540, -520 }, { 635, -428 }, { 770, -400 }, { 880, -320 }, { 945, -150 }, { 960, 30 }, -- the mountains
				{ 850, 190 }, { 790, 420 }, { 650, 440 }, -- and the plain again: it begins and ends inside a region, or its ends make a step
			},
		},
		-- the sword, the two fangs of the gate, the titan, the crown (it alone shines), the beast, the drill
		far = {
			{ at = { 1050, 75, -238 }, size = { 13, 150, 13 }, kind = "cylinder" },
			{ at = { -822, 60, -1098 }, size = { 15, 120, 15 }, kind = "cylinder" },
			{ at = { -736, 60, -994 }, size = { 15, 120, 15 }, kind = "cylinder" },
			{ at = { 325, 26, 1030 }, size = { 44, 70, 30 } },
			{ at = { 215, 24, -1035 }, size = { 22, 54, 22 }, color = { 8, 70, 40 } },
			{ at = { -345, 34, 1010 }, size = { 22, 90, 26 } },
			{ at = { 1010, 66, 890 }, size = { 16, 130, 16 }, kind = "cylinder" },
		},
	},

	changes = {
		-- Glacier Wall: one long cliff across the whole quarter, in two pieces with a gorge between them
		{ path = { { -384, -112, 24 }, { -352, -172, 50 }, { -306, -226, WALL }, { -262, -276, WALL }, { -240, -300, WALL } }, r = 25, edge = 15, rough = 14, mat = "Glacier", matEdge = 16 },
		{ path = { { -186, -340, WALL - 2 }, { -156, -368, 46 }, { -112, -396, 24 } }, r = 25, edge = 15, rough = 14, mat = "Glacier", matEdge = 16 },
		-- what has broken off it and leans against its foot
		{ at = { -296, -176 }, r = 5, edge = 13, add = 26, rough = 10, mat = "Ice", matEdge = 5 },
		{ at = { -136, -326 }, r = 6, edge = 14, add = 24, rough = 10, mat = "Ice", matEdge = 5 },
		{ at = { -176, -262 }, r = 3, edge = 11, add = 17, rough = 8, mat = "Ice", matEdge = 5 },
		-- towers of ice along its upper edge
		{ at = { -296, -210 }, r = 3, edge = 9, add = 17, rough = 6 },
		{ at = { -262, -252 }, r = 4, edge = 10, add = 22, rough = 6 },
		{ at = { -240, -272 }, r = 2, edge = 9, add = 13, rough = 6 },
		{ at = { -192, -314 }, r = 3, edge = 9, add = 16, rough = 6 },
		-- up its western end to the top
		{ path = { { -268, -74, 1 }, { -318, -104, 13 }, { -352, -146, 34 }, { -340, -184, 51 }, { -314, -214, WALL } }, r = 8, edge = 12, mat = "Snow" },
		-- the gorge that cuts it in two
		{ path = { { -150, -236, 0 }, { -186, -286, 1 }, { -222, -346, 2 }, { -236, -378, 4 } }, r = 8, edge = 11, rough = 5, mat = "Ice", matEdge = 3 },
		-- the way to its mouth
		{ path = { { -186, -186, 0 }, { -214, -214, 0 }, { -236, -236, 0 } }, r = 15, edge = 20, rough = 6, mat = "Ice" },
	},
	stamps = {
		-- the mouth, a hall of ice behind it, and out at the back
		{ ball = { -248, 8, -248 }, r = 24, mat = "Air" },
		-- two sockets over it, a light burns far back in each
		{ ball = { -266, 45, -238 }, r = 7.5, mat = "Air" },
		{ ball = { -238, 45, -266 }, r = 7.5, mat = "Air" },
		{ tunnel = { { -214, 0, -214 }, { -262, 0, -262 } }, width = 24, height = 24, floor = "Ice" },
		{ hall = { -276, 0, -274 }, r = 21, height = 25, floor = "Ice" },
		{ tunnel = { { -276, 0, -274 }, { -304, 1, -300 }, { -330, 3, -318 } }, width = 14, height = 13, floor = "Ice" },
		-- deep in the ground, not to be seen: no mineral grows beside the fangs or where a wreck lies
		{ ball = { -244, -36, -244 }, r = 31, mat = "Glacier" },
		{ ball = { 332, -31, 160 }, r = 18, mat = "Glacier" },
		{ ball = { 250, -22, 198 }, r = 14, mat = "Glacier" },
		{ ball = { 254, -22, 324 }, r = 16, mat = "Glacier" },
		{ ball = { -260, -31, 319 }, r = 13, mat = "Glacier" },
		{ ball = { -318, -31, 225 }, r = 13, mat = "Glacier" },
	},

	far = { -- a colour would glow there: only the dark ones have one
		{ offset = { -0.53, 0.06, -0.53 }, size = { 0.3, 0.13, 0.3 } },
		{ offset = { 0.57, 0.1, -0.57 }, size = { 0.24, 0.2, 0.24 } },
		{ offset = { -0.56, 0.1, 0.54 }, size = { 0.02, 0.2, 0.02 }, color = { 74, 60, 56 }, kind = "cylinder" },
		{ offset = { 0.57, 0.07, 0.53 }, size = { 0.2, 0.09, 0.2 }, color = { 52, 59, 74 } },
	},

	--[[ from, to: degrees from +x (east) toward +z (south). landmark: { x, z, y, radius } the flat place it
	stands on. spot: the chest. pads: small landing pads. nodes: how many of each mineral grow. ]]
	regions = {
		{
			id = "glacier_wall",
			shift = { -350, -350 },
			name = "Glacier Wall",
			from = 180,
			to = 270,
			landmark = { -210, -210, 0, 15 },
			spot = { -166, -354, WALL - 8 },
			pads = { { -272, -112, 2 } },
			nodes = { common = 8, uncommon = 6, special = 2, outland = 3 },
		},
		{
			id = "aurora_peaks",
			shift = { 350, -350 },
			name = "Aurora Peaks",
			from = 270,
			to = 360,
			landmark = { 286, -286, SUMMIT, 10 },
			spot = { 176, -392, 44 },
			pads = { { 318, -104, 4 } },
			nodes = { common = 8, uncommon = 7, special = 2, outland = 3 },
		},
		{
			id = "robot_graveyard",
			shift = { 350, 350 },
			name = "Robot Graveyard",
			from = 0,
			to = 90,
			landmark = { 288, 268, CRATER, 28 },
			spot = { 196, 356, 2 },
			pads = { { 384, 148, 4 } },
			nodes = { common = 8, uncommon = 7, special = 2, outland = 3 },
		},
		{
			id = "frozen_sea",
			shift = { -350, 350 },
			name = "Frozen Sea",
			from = 90,
			to = 180,
			landmark = { -290, 268, SEA, 26 },
			spot = { -271, 288, SEA },
			pads = { { -372, 158, 1 } },
			nodes = { common = 7, uncommon = 7, special = 2, outland = 3 },
		},
	},
}

local function change(one)
	table.insert(data.changes, one)
end
-- Paint only: a band of another material on the ground as it is.
local function band(path, r: number, mat: string)
	change({ path = path, r = r, edge = 1, add = 0, mat = mat })
end

---------------------------------------------------------------- Aurora Peaks
-- three mountains of dark rock with snow on their heads and in their gullies, joined by a ridge. Each is a wide
-- cone with a narrow one on it, so that it ends in a peak and not in a dome
for _, saddle in { { 344, -240 }, { 240, -346 }, { 212, -364 } } do
	change({ at = saddle, r = 6, edge = 44, add = 16, rough = 10 })
end
for _, cone in {
	{ 286, -286, 84, 34, 46, 38 }, { 392, -202, 60, 24, 30, 28 }, { 176, -392, 60, 14, 34, 22 },
} do
	local at = { cone[1], cone[2] }
	change({ at = at, r = 3, edge = cone[3], add = cone[4], rough = 16, mat = "Rock", matEdge = cone[3] * 0.6 })
	change({ at = at, r = 2, edge = cone[5], add = cone[6], rough = 6 })
end
for _, peak in { { 286, -286, 20, 62, 0.3 }, { 392, -202, 13, 46, 1.1 }, { 176, -392, 15, 44, 0.7 } } do
	change({ at = { peak[1], peak[2] }, r = peak[3], edge = 1, add = 0, mat = "Snow" })
	for i = 0, 5 do -- gullies: they widen as they come down
		local a = peak[5] + i * math.pi / 3
		for k = 0, 3 do
			local d, turn = peak[3] + (peak[4] - peak[3]) * k / 3, a + k * 0.07
			change({ at = { peak[1] + math.cos(turn) * d, peak[2] + math.sin(turn) * d }, r = 2.5 + k, edge = 1, add = 0, mat = "Snow" })
		end
	end
end
-- the way up, round the west and the north of the mountain
change({ path = { { 176, -262, 1 }, { 214, -272, 9 }, { 240, -284, 26 }, { 250, -300, 39 }, { 266, -316, 53 }, { 288, -318, 66 }, { 306, -305, 78 }, { 296, -291, SUMMIT } }, r = 5, edge = 9, mat = "Snow", matEdge = 2 })
change({ path = { { 318, -148, 4 }, { 318, -112, 4 } }, r = 10, edge = 18 })
change({ path = SLIDE, r = 7, edge = 9, mat = "Glacier" })

---------------------------------------------------------------- Robot Graveyard
-- the crater with its thrown-up rim, the furrow the machine ploughed before it came to rest, lesser craters
change({ at = { 288, 268 }, r = 56, edge = 26, add = 11, rough = 14, mat = "Rock", matEdge = 14 })
change({ at = { 288, 268 }, r = 40, edge = 22, level = CRATER, rough = 8, mat = "Rock" })
change({ path = { { 184, 190, 0 }, { 216, 214, -3 }, { 262, 248, CRATER } }, r = 12, edge = 18, rough = 5, mat = "Rock", matEdge = 2 })
for _, hole in { { 392, 224, 15, 7 }, { 214, 296, 13, 6 }, { 322, 356, 17, 8 }, { 262, 392, 9, 5 }, { 352, 96, 12, 6 }, { 408, 60, 10, 5 }, { 156, 262, 10, 5 } } do
	local at, r, deep = { hole[1], hole[2] }, hole[3], hole[4]
	change({ at = at, r = r + 4, edge = 15, add = deep * 0.7, rough = 5, mat = "Rock", matEdge = 3 })
	change({ at = at, r = r * 0.2, edge = r * 1.25, add = -deep * 1.6, mat = "Glacier" }) -- so gentle that one walks out
end

---------------------------------------------------------------- Frozen Sea
-- a wide basin of ice, its waves stopped as they rolled: long crests in rows
change({ at = { -288, 266 }, r = 96, edge = 34, level = SEA, rough = 26, mat = "Ice", matEdge = 14 })
for i, wave in {
	{ { -206, 216 }, { -232, 252 }, { -240, 300 } },
	{ { -236, 178 }, { -262, 212 }, { -268, 236 } },
	{ { -258, 318 }, { -262, 340 }, { -254, 356 } },
	{ { -286, 172 }, { -312, 200 }, { -322, 226 } },
	{ { -306, 320 }, { -308, 340 }, { -298, 356 } },
	{ { -346, 196 }, { -364, 228 }, { -370, 262 } },
	{ { -370, 296 }, { -362, 322 }, { -344, 344 } },
} do
	change({ path = wave, r = 2, edge = 17, add = 7 + i % 3, rough = 5 })
	band(wave, 3.5, "Snow") -- foam
end
-- cracks that run out from the ship
for i = 0, 6 do
	local a = i / 7 * math.pi * 2 + 0.35
	local x, z = math.cos(a), math.sin(a)
	band({ { -290 + x * 34, 268 + z * 34 }, { -290 + x * 62 - z * 12, 268 + z * 62 + x * 12 }, { -290 + x * 80, 268 + z * 80 } }, 2.6, "Rock")
end

---------------------------------------------------------------- between the regions
-- Only what lies on a region's round piece is still seen of these; what they were beyond it is made anew in `wilds`.
-- east: moraines, long ridges of dark rubble that the ice has pushed together
for _, ridge in {
	{ 12, { 262, -64 }, { 318, -34 }, { 372, -42 }, { 432, -12 } },
	{ 15, { 284, 2 }, { 342, 18 }, { 398, 0 } },
	{ 9, { 258, 38 }, { 300, 58 }, { 352, 48 }, { 420, 34 } },
} do
	change({ path = { table.unpack(ridge, 2) }, r = 4, edge = ridge[1] * 1.6, add = ridge[1], rough = 11, mat = "Rock", matEdge = ridge[1] * 0.45 })
end
-- south: the ice has burst, one long crevasse with branches, blue at the bottom
for _, crack in {
	{ 9, { -116, 372 }, { -74, 334 }, { -28, 344 }, { 22, 312 }, { 66, 330 }, { 112, 298 } },
	{ 4, { -67, 318 }, { -62, 296 }, { -84, 264 } },
	{ 4, { -25, 358 }, { -14, 384 }, { -34, 422 } },
	{ 4, { 68, 344 }, { 74, 372 }, { 52, 410 } },
	{ 4, { 18, 296 }, { 8, 276 } },
} do
	change({ path = { table.unpack(crack, 2) }, r = 2, edge = crack[1] * 1.7, add = -crack[1], rough = 7, mat = "Ice", matEdge = 5 })
end
-- round the heartland: low walls of rubble and tongues of ice in turns, so that no white ring lies there
local function arc(from: number, to: number, radius: number)
	local path = {}
	for i = 0, 4 do
		local a = math.rad(from + (to - from) * i / 4)
		local d = radius + (if i % 2 == 0 then -7 else 9)
		path[i + 1] = { math.cos(a) * d, math.sin(a) * d }
	end
	return path
end
for _, one in { { 14, 36, 272, 6 }, { 60, 84, 276, 5 }, { 122, 150, 274, 6 }, { 304, 330, 272, 5 }, { 262, 280, 268, 5 } } do
	change({ path = arc(one[1], one[2], one[3]), r = 3, edge = 13, add = one[4], rough = 9, mat = "Rock", matEdge = 3 })
end
for _, one in { { 92, 116, 268 }, { 346, 368, 276 }, { 284, 300, 278 } } do
	change({ path = arc(one[1], one[2], one[3]), r = 7, edge = 12, add = -3, rough = 9, mat = "Ice", matEdge = 1 })
end
-- west: a frozen river from under the wall to the sea
change({ path = { { -404, -86, 4 }, { -356, -52, 1 }, { -330, -10, -2 }, { -352, 38, -4 }, { -338, 88, -5 }, { -300, 128, -6 }, { -290, 176, SEA } }, r = 11, edge = 20, rough = 5, mat = "Ice", matEdge = 3 })

---------------------------------------------------------------- the open ground inside the regions
--[[ Hills, cracks, drifts and steps of old ice, and what they are of: measured on the ground on which the regions were
made (four quarters, each with shapes of its own) and written down stroke by stroke, because `quarters` belong to the
wilds alone. They come before all other changes; changesBefore keeps those their rough outlines. ]]
local HILLS = { -- from x, z to x, z, r, edge, studs up
	-- glacier_wall
	{ -176, -392, -176, -312, 6, 26, -14 }, { -260, -276, -204, -220, 6, 26, 12 }, { -344, -176, -344, -96, 6, 26, -12 }, { -448, -216, -448, -216, 10, 40, 11.5 }, { -416, -296, -416, -296, 10, 40, -12 },
	{ -424, -368, -344, -368, 6, 26, 10.5 }, { -213, -439, -139, -409, 6, 26, -7 }, { -368, -216, -320, -216, 6, 26, -6.5 }, { -312, -376, -312, -376, 10, 40, 5.5 }, { -225, -374, -207, -330, 6, 26, -5.5 },
	{ -233, -197, -263, -123, 6, 26, 6.5 }, { -289, -213, -319, -139, 3, 18, -5 }, { -152, -368, -152, -288, 3, 18, -5.5 }, { -257, -313, -223, -279, 3, 18, 4.5 }, { -256, -240, -240, -224, 3, 18, 4.5 },
	{ -261, -443, -251, -421, 6, 26, -4 }, { -311, -110, -329, -66, 3, 18, -4.5 }, { -121, -358, -103, -314, 3, 18, 4 }, { -209, -265, -175, -231, 3, 18, 4.5 }, { -96, -392, -80, -376, 6, 26, -4.5 },
	{ -271, -70, -289, -26, 6, 26, 5 }, { -400, -344, -320, -344, 3, 18, 3 }, { -168, -452, -168, -428, 3, 18, -5 }, { -376, -144, -376, -64, 3, 18, -4 }, { -349, -437, -371, -427, 3, 18, -4.5 },
	{ -292, -316, -236, -260, 6, 26, -1.5 }, { -184, -320, -168, -304, 3, 18, 3.5 }, { -293, -275, -283, -253, 2, 12, 4.5 }, { -376, -196, -376, -172, 3, 18, -3.5 }, { -400, -400, -320, -400, 3, 18, 3 },
	{ -344, -176, -344, -176, 3, 18, 4.5 }, { -423, -382, -441, -338, 6, 26, -2.5 }, { -320, -196, -320, -172, 2, 12, -4 }, { -199, -437, -169, -363, 3, 18, 2 }, { -421, -189, -443, -179, 3, 18, 3 },
	{ -280, -136, -296, -120, 3, 18, 3 }, { -283, -327, -357, -297, 3, 18, -2 }, { -197, -213, -219, -203, 2, 12, -3.5 }, { -463, -317, -433, -243, 3, 18, -2.5 }, { -128, -428, -128, -404, 3, 18, 3 },
	{ -299, -391, -373, -361, 3, 18, -1.5 }, { -198, -289, -154, -271, 3, 18, -2.5 }, { -376, -312, -376, -312, 3, 18, -3.5 }, { -145, -398, -127, -354, 3, 18, -2 }, { -63, -318, -81, -274, 2, 12, -2.5 },
	-- aurora_peaks
	{ 429, -231, 355, -201, 6, 26, 10 }, { 325, -327, 251, -297, 6, 26, 11.5 }, { 208, -272, 208, -272, 10, 40, 11.5 }, { 304, -216, 304, -216, 10, 40, 10.5 }, { 266, -89, 310, -71, 6, 26, 9 },
	{ 415, -157, 385, -83, 6, 26, 7.5 }, { 299, -383, 373, -353, 6, 26, 8 }, { 277, -455, 203, -425, 6, 26, 9.5 }, { 383, -289, 417, -255, 6, 26, 7.5 }, { 217, -230, 199, -186, 6, 26, 7.5 },
	{ 48, -344, 128, -344, 6, 26, 6 }, { 51, -287, 125, -257, 6, 26, 9.5 }, { 245, -413, 267, -403, 3, 18, 8.5 }, { 352, -312, 352, -312, 6, 26, 7 }, { 183, -445, 153, -371, 3, 18, 6.5 },
	{ 156, -248, 180, -248, 3, 18, 8.5 }, { 313, -469, 343, -395, 3, 18, 6.5 }, { 400, -360, 448, -360, 2, 12, 9 }, { 456, -272, 440, -256, 2, 12, 8 }, { 328, -176, 328, -176, 6, 26, 6.5 },
	{ 440, -232, 440, -232, 6, 26, -6 }, { 304, -352, 304, -352, 3, 18, 9 }, { 388, -228, 444, -172, 6, 26, 3.5 }, { 332, -232, 356, -232, 3, 18, 4.5 }, { 235, -317, 213, -307, 2, 12, 6 },
	{ 315, -293, 293, -283, 3, 18, 4.5 }, { 301, -397, 323, -387, 2, 12, -5 }, { 227, -469, 205, -459, 3, 18, 9 }, { 245, -267, 235, -245, 3, 18, 3.5 }, { 100, -360, 124, -360, 3, 18, -3.5 },
	{ 376, -88, 376, -88, 3, 18, -5.5 }, { 432, -136, 416, -120, 3, 18, -5 }, { 280, -392, 280, -392, 3, 18, 4 }, { 160, -432, 240, -432, 2, 12, -3 }, { 373, -343, 299, -313, 3, 18, -2 },
	{ 403, -221, 381, -211, 3, 18, -3.5 }, { 384, -128, 384, -128, 6, 26, 3.5 }, { 419, -197, 397, -187, 3, 18, 3 }, { 175, -297, 209, -263, 6, 26, -2 }, { 331, -459, 341, -437, 2, 12, 5.5 },
	{ 440, -168, 440, -168, 3, 18, 4.5 }, { 391, -305, 425, -271, 2, 12, -3.5 }, { 221, -423, 147, -393, 2, 12, 2 }, { 315, -435, 325, -413, 2, 12, -3.5 }, { 304, -456, 304, -456, 3, 18, 5.5 },
	-- robot_graveyard
	{ 120, 328, 120, 328, 10, 40, -5 }, { 311, 123, 281, 197, 6, 26, -3 }, { 239, 402, 257, 446, 3, 18, -4 }, { 417, 151, 383, 185, 3, 18, -4 }, { 417, 275, 447, 349, 6, 26, -3 },
	{ 264, 220, 264, 244, 3, 18, -4 }, { 131, 417, 205, 447, 2, 12, -4.5 }, { 136, 280, 184, 280, 3, 18, -3 }, { 368, 260, 368, 284, 3, 18, -3.5 }, { 220, 316, 276, 372, 2, 12, -3 },
	{ 361, 71, 327, 105, 2, 12, -3.5 }, { 465, 223, 431, 257, 2, 12, -3.5 }, { 140, 316, 196, 372, 2, 12, -2.5 }, { 292, 388, 348, 444, 2, 12, -3.5 }, { 330, 159, 374, 177, 2, 12, -3.5 },
	{ 334, 231, 290, 249, 2, 12, -4 }, { 208, 376, 224, 392, 2, 12, -3.5 }, { 232, 152, 280, 152, 2, 12, -3.5 }, { 341, 235, 363, 245, 2, 12, -3 }, { 297, 26, 279, 70, 2, 12, -3.5 },
	{ 381, 413, 371, 435, 2, 12, -3.5 }, { 277, 181, 267, 203, 2, 12, 2.5 }, { 212, 464, 236, 464, 3, 18, -3.5 }, { 48, 284, 48, 308, 3, 18, -2.5 }, { 469, 345, 395, 375, 6, 26, 1.5 },
	{ 432, 268, 432, 292, 2, 12, 2 }, { 200, 288, 216, 304, 2, 12, -2 }, { 259, 413, 269, 435, 2, 12, -2 }, { 152, 336, 168, 352, 2, 12, -2 }, { 312, 312, 312, 312, 6, 26, 1.5 },
	{ 144, 288, 128, 304, 2, 12, -2 }, { 159, 291, 129, 365, 3, 18, 1 }, { 305, 98, 287, 142, 2, 12, 1.5 }, { 250, 247, 294, 265, 2, 12, -1.5 }, { 91, 341, 101, 363, 3, 18, -1.5 },
	{ 424, 136, 424, 136, 2, 12, -3.5 }, { 240, 344, 256, 360, 2, 12, -1.5 }, { 360, 272, 360, 272, 2, 12, 3 }, { 261, 297, 187, 327, 6, 26, 0.5 }, { 416, 168, 400, 184, 2, 12, -1.5 },
	{ 344, 272, 424, 272, 2, 12, -1 }, { 352, 296, 352, 296, 2, 12, -2.5 }, { 344, 336, 360, 352, 2, 12, -1.5 }, { 416, 280, 416, 360, 2, 12, -1 }, { 300, 204, 244, 260, 2, 12, 1 },
	-- frozen_sea
	{ -275, 65, -349, 95, 6, 26, 5.5 }, { -148, 412, -204, 468, 6, 26, 4 }, { -148, 284, -204, 340, 6, 26, 3.5 }, { -313, 267, -343, 341, 6, 26, 3.5 }, { -340, 132, -396, 188, 6, 26, 3.5 },
	{ -273, 315, -303, 389, 6, 26, 3.5 }, { -217, 275, -247, 349, 3, 18, 3 }, { -139, 361, -213, 391, 6, 26, 3 }, { -248, 424, -248, 424, 10, 40, 3 }, { -348, 268, -404, 324, 6, 26, 2.5 },
	{ -97, 243, -127, 317, 3, 18, 3.5 }, { -281, 263, -247, 297, 6, 26, 2 }, { -409, 147, -439, 221, 2, 12, 3.5 }, { -97, 363, -127, 437, 2, 12, 4 }, { -387, 257, -461, 287, 6, 26, 3 },
	{ -360, 232, -280, 232, 6, 26, 2 }, { -306, 47, -350, 65, 3, 18, 4 }, { -136, 328, -152, 344, 2, 12, 3.5 }, { -304, 112, -256, 112, 6, 26, 2 }, { -300, 252, -356, 308, 2, 12, -2.5 },
	{ -313, 371, -343, 445, 2, 12, 2.5 }, { -71, 258, -89, 302, 2, 12, 3.5 }, { -287, 394, -305, 438, 2, 12, 2.5 }, { -291, 373, -301, 395, 2, 12, -3 }, { -328, 192, -344, 208, 3, 18, 2.5 },
	{ -424, 304, -440, 320, 6, 26, 2 }, { -439, 234, -457, 278, 2, 12, 2.5 }, { -131, 277, -141, 299, 2, 12, -2.5 }, { -196, 332, -252, 388, 2, 12, 1.5 }, { -131, 373, -141, 395, 2, 12, 2.5 },
	{ -259, 357, -269, 379, 2, 12, 2.5 }, { -131, 405, -141, 427, 2, 12, -2.5 }, { -241, 283, -271, 357, 2, 12, -2 }, { -357, 93, -347, 115, 3, 18, -2 }, { -439, 266, -457, 310, 2, 12, -2 },
	{ -129, 323, -159, 397, 2, 12, -2 }, { -375, 239, -409, 273, 2, 12, -2 }, { -172, 332, -228, 388, 2, 12, -1.5 }, { -395, 277, -405, 299, 2, 12, 2 }, { -391, 290, -409, 334, 2, 12, -2 },
	{ -160, 344, -80, 344, 6, 26, 1 }, { -249, 259, -279, 333, 2, 12, 1.5 }, { -395, 173, -405, 195, 2, 12, -2 }, { -216, 272, -216, 272, 3, 18, -2 }, { -271, 418, -289, 462, 2, 12, 2 },
}
local COVER = { -- from x, z to x, z, r, material
	-- glacier_wall
	{ -424, -304, -424, -304, 32, "Glacier" }, { -392, -360, -392, -360, 32, "Glacier" }, { -296, -400, -296, -400, 32, "Glacier" }, { -440, -248, -440, -248, 32, "Glacier" }, { -208, -432, -208, -432, 32, "Glacier" },
	{ -296, -120, -296, -120, 32, "Snow" }, { -344, -368, -344, -368, 32, "Glacier" }, { -328, -440, -328, -440, 32, "Glacier" }, { -384, -328, -384, -328, 32, "Glacier" }, { -456, -200, -456, -200, 32, "Glacier" },
	{ -292, -408, -236, -408, 12, "Glacier" }, { -196, -432, -140, -432, 12, "Glacier" }, { -410, -376, -438, -328, 12, "Glacier" }, { -84, -264, -28, -264, 12, "Snow" }, { -372, -112, -316, -112, 12, "Snow" },
	{ -376, -166, -328, -138, 7, "Snow" }, { -400, -392, -400, -392, 32, "Glacier" }, { -386, -304, -414, -256, 7, "Glacier" }, { -224, -182, -272, -154, 12, "Snow" }, { -428, -184, -372, -184, 7, "Snow" },
	{ -135, -412, -121, -388, 12, "Snow" }, { -456, -316, -456, -260, 12, "Glacier" }, { -324, -327, -348, -313, 12, "Snow" }, { -106, -248, -134, -200, 4, "Snow" },
	-- aurora_peaks
	{ 296, -384, 296, -384, 32, "Glacier" }, { 424, -216, 424, -216, 32, "Glacier" }, { 424, -288, 424, -288, 32, "Glacier" }, { 376, -336, 376, -336, 32, "Glacier" }, { 248, -432, 248, -432, 32, "Glacier" },
	{ 136, -336, 136, -336, 32, "Snow" }, { 88, -264, 88, -264, 32, "Snow" }, { 360, -280, 360, -280, 32, "Glacier" }, { 352, -392, 352, -392, 32, "Glacier" }, { 240, -256, 240, -256, 32, "Snow" },
	{ 352, -88, 352, -88, 32, "Glacier" }, { 328, -168, 328, -168, 32, "Snow" }, { 304, -432, 304, -432, 32, "Glacier" }, { 242, -392, 270, -344, 12, "Glacier" }, { 250, -168, 278, -120, 12, "Glacier" },
	{ 344, -344, 344, -344, 32, "Glacier" }, { 388, -248, 444, -248, 12, "Glacier" }, { 200, -152, 200, -152, 32, "Snow" }, { 440, -184, 440, -184, 32, "Glacier" }, { 400, -384, 400, -384, 32, "Glacier" },
	{ 208, -456, 208, -456, 32, "Glacier" }, { 128, -406, 80, -378, 12, "Snow" }, { 40, -334, 88, -306, 12, "Glacier" }, { 432, -320, 432, -320, 32, "Glacier" }, { 332, -279, 308, -265, 12, "Glacier" },
	{ 176, -222, 176, -194, 12, "Glacier" }, { 456, -284, 456, -228, 12, "Glacier" }, { 228, -400, 284, -400, 12, "Glacier" }, { 252, -48, 308, -48, 12, "Snow" }, { 168, -352, 168, -352, 32, "Snow" },
	{ 241, -148, 255, -124, 7, "Glacier" }, { 252, -351, 228, -337, 7, "Glacier" }, { 392, -292, 392, -236, 12, "Glacier" }, { 120, -248, 120, -248, 32, "Snow" },
	-- robot_graveyard
	{ 424, 304, 424, 304, 32, "Glacier" }, { 320, 416, 320, 416, 32, "Glacier" }, { 432, 240, 432, 240, 32, "Glacier" }, { 256, 432, 256, 432, 32, "Glacier" }, { 120, 328, 120, 328, 32, "Rock" },
	{ 312, 376, 312, 376, 32, "Glacier" }, { 392, 272, 392, 272, 32, "Glacier" }, { 208, 440, 208, 440, 32, "Glacier" }, { 416, 352, 416, 352, 32, "Glacier" }, { 318, 120, 290, 168, 12, "Rock" },
	{ 360, 424, 360, 424, 32, "Glacier" }, { 336, 154, 384, 182, 12, "Rock" }, { 456, 200, 456, 200, 32, "Glacier" }, { 280, 408, 280, 408, 32, "Glacier" }, { 320, 234, 272, 262, 7, "Rock" },
	{ 430, 128, 402, 176, 12, "Rock" }, { 268, 448, 324, 448, 12, "Glacier" }, { 286, 192, 258, 240, 7, "Rock" }, { 226, 312, 254, 360, 7, "Rock" }, { 456, 280, 456, 280, 32, "Glacier" },
	{ 176, 266, 128, 294, 7, "Rock" }, { 144, 338, 192, 366, 7, "Rock" }, { 358, 64, 330, 112, 7, "Rock" }, { 228, 152, 284, 152, 4, "Rock" }, { 335, 324, 321, 348, 12, "Glacier" },
	{ 212, 385, 236, 399, 7, "Rock" }, { 132, 361, 108, 375, 12, "Snow" }, { 302, 24, 274, 72, 7, "Rock" }, { 367, 276, 353, 300, 12, "Glacier" }, { 340, 233, 364, 247, 7, "Rock" },
	{ 122, 424, 150, 424, 12, "Rock" }, { 72, 244, 72, 300, 7, "Snow" }, { 336, 138, 384, 166, 7, "Snow" }, { 160, 266, 208, 294, 4, "Rock" },
	-- frozen_sea
	{ -376, 344, -376, 344, 32, "Glacier" }, { -296, 408, -296, 408, 32, "Glacier" }, { -424, 296, -424, 296, 32, "Glacier" }, { -432, 232, -432, 232, 32, "Glacier" }, { -352, 400, -352, 400, 32, "Glacier" },
	{ -224, 312, -224, 312, 32, "Snow" }, { -352, 216, -352, 216, 32, "Snow" }, { -256, 416, -256, 416, 32, "Glacier" }, { -360, 112, -360, 112, 32, "Snow" }, { -216, 128, -216, 128, 32, "Glacier" },
	{ -344, 168, -344, 168, 32, "Snow" }, { -128, 282, -80, 310, 12, "Snow" }, { -256, 288, -256, 288, 32, "Snow" }, { -392, 290, -344, 318, 12, "Glacier" }, { -312, 440, -312, 440, 32, "Glacier" },
	{ -352, 256, -352, 256, 32, "Snow" }, { -154, 312, -182, 360, 12, "Glacier" }, { -392, 392, -392, 392, 32, "Glacier" }, { -432, 328, -432, 328, 32, "Glacier" }, { -130, 336, -158, 384, 12, "Glacier" },
	{ -106, 352, -134, 400, 7, "Glacier" }, { -328, 368, -328, 368, 32, "Glacier" }, { -440, 264, -440, 264, 32, "Glacier" }, { -440, 192, -440, 192, 32, "Glacier" }, { -74, 344, -102, 392, 7, "Glacier" },
	{ -400, 212, -400, 268, 12, "Glacier" }, { -176, 322, -224, 350, 7, "Snow" }, { -130, 312, -158, 360, 7, "Snow" }, { -280, 328, -280, 328, 12, "Snow" }, { -417, 164, -431, 188, 7, "Snow" },
	{ -100, 313, -76, 327, 7, "Snow" }, { -272, 448, -272, 448, 32, "Glacier" }, { -241, 324, -255, 348, 7, "Snow" }, { -200, 394, -152, 422, 4, "Snow" },
}
do
	local first = {}
	for _, h in HILLS do
		table.insert(first, { path = { { h[1], h[2] }, { h[3], h[4] } }, r = h[5], edge = h[6], add = h[7] })
	end
	for _, c in COVER do
		table.insert(first, { path = { { c[1], c[2] }, { c[3], c[4] } }, r = c[5], edge = 1, add = 0, mat = c[6] })
	end
	data.changesBefore = -#first
	data.changes = table.move(data.changes, 1, #data.changes, #first + 1, first)
end

---------------------------------------------------------------- the wilds
local wilds = data.wilds
local function wild(one)
	table.insert(wilds.changes, one)
end
-- The place `far` studs along a way, and the direction there.
local function onWay(way, far: number): (number, number, number, number)
	for i = 1, #way - 1 do
		local a, b = way[i], way[i + 1]
		local dx, dz = b[1] - a[1], b[2] - a[2]
		local long = math.sqrt(dx * dx + dz * dz)
		if far <= long or i == #way - 1 then
			return a[1] + dx * far / long, a[2] + dz * far / long, dx / long, dz / long
		end
		far -= long
	end
	error("a way of one point")
end

-- the rift, with towers of ice that lean over its edges and narrow cracks that run out of it
for i, tower in { { 210, 1, 40 }, { 330, -1, 52 }, { 400, 1, 34 }, { 640, 1, 46 }, { 700, 1, 30 }, { 980, -1, 58 }, { 1040, -1, 36 }, { 1230, -1, 42 }, { 1330, 1, 56 }, { 1410, 1, 34 }, { 1500, -1, 44 } } do
	local x, z, dx, dz = onWay(RIFT, tower[1])
	local off = tower[2] * (64 + 9 * (i % 3))
	wild({ at = { x - dz * off, z + dx * off }, r = 5, edge = tower[3] * 0.55, add = tower[3], rough = 13, mat = "Sand", matEdge = 1 })
end
for _, crack in {
	{ { -1205, -480 }, { -1200, -585 }, { -1125, -695 } },
	{ { -1235, -250 }, { -1185, -215 }, { -1150, -90 } },
	{ { -1030, -830 }, { -935, -805 }, { -905, -735 } },
	{ { -860, -975 }, { -780, -935 }, { -650, -945 }, { -560, -985 } },
	{ { -480, -1175 }, { -400, -1080 }, { -270, -1060 } },
} do
	wild({ path = crack, r = 8, edge = 15, add = -46, rough = 12, roughLength = 50, mat = "Ground", matEdge = 2 })
end
wild({ path = RIFT, r = 27, edge = 32, rough = 22, roughLength = 75, mat = "Ground", matEdge = 4 })
local RAMPS = { { { -1255, -190, -88 }, { -1215, -60, -42 }, { -1120, 40, 0 } }, { { -345, -1220, -88 }, { -200, -1235, -42 }, { -70, -1190, 0 } } }
data.ramps = RAMPS
for _, ramp in RAMPS do
	wild({ path = ramp, r = 15, edge = 26, rough = 8, mat = "Glacier", matEdge = 1 })
end

-- the hill over the hall in the ice, one way in from the path and one out to the rift
wild({ at = { CAVE[1], CAVE[2] }, r = 88, edge = 60, level = CAVE[3], rough = 20, roughLength = 60 })
wild({ at = { CAVE[1], CAVE[2] }, r = 12, edge = 88, add = 74, rough = 18, roughLength = 40 })
wild({ path = { { CAVE_DOOR[1] + 4, CAVE_DOOR[2] + 2, CAVE_DOOR[3] }, { CAVE_DOOR[1] + 36, CAVE_DOOR[2] + 22, CAVE_DOOR[3] } }, r = 14, edge = 26, mat = "Snow" }) -- before its door
-- the rise under the aurora's crown, and the horn of rock the sword stands in
wild({ at = { 215, -1035 }, r = 36, edge = 90, add = 26, rough = 12 })
wild({ at = { 1035, -245 }, r = 9, edge = 66, add = 40, rough = 20, roughLength = 30, mat = "Rock", matEdge = 20 })
wild({ at = { 562, -962 }, r = 84, edge = 70, level = 12, rough = 24, roughLength = 50 })
-- the hole under the drill
wild({ at = { 1010, 890 }, r = 58, edge = 40, level = 8, rough = 8 })
wild({ at = { 1010, 890 }, r = 11, edge = 13, level = -30, rough = 3, mat = "Ground", matEdge = 5 })
local PIT = { { 1010, 886, -30 }, { 1003, 862, -22 }, { 988, 838, -6 }, { 972, 822, 8 } } -- the way up out of it
data.pit = PIT
wild({ path = PIT, r = 5, edge = 9, rough = 2, mat = "Asphalt", matEdge = 2 })
-- the sea is flat where the beast broke through
wild({ at = { -400, 1035 }, r = 90, edge = 60, level = 0, rough = 16, roughLength = 50 })

-- the wave: a wall of ice, hollow under its crest where it was about to break
wild({ path = WAVE, r = 7, edge = 92, add = WAVE_HIGH, rough = 14, roughLength = 90, mat = "Snow", matEdge = 6 })
for _, swell in { { 215, 20 }, { 470, 30 }, { 700, 16 } } do -- it is highest in its middle
	local x, z = onWay(WAVE, swell[1])
	wild({ at = { x, z }, r = 20, edge = 110, add = swell[2] })
end
for far = 70, 860, 17 do
	local x, z, dx, dz = onWay(WAVE, far)
	local ends = math.min(1, (far - 40) / 130, (890 - far) / 130) -- smaller toward both ends
	local r = 14 + 20 * ends
	-- inward is to the left of the way it was drawn
	table.insert(wilds.stamps, { ball = { x + dz * (30 + r * 0.8), 20 + r * 1.0, z - dx * (30 + r * 0.8) }, r = r, mat = "Air" })
end

-- the mountains round the peaks: a long ridge, and horns of rock with snow on their heads
local CHAIN = { { 260, -1190 }, { 480, -1225 }, { 740, -1120 }, { 950, -975 }, { 1110, -770 }, { 1200, -510 }, { 1225, -250 } }
wild({ path = CHAIN, r = 12, edge = 120, add = 48, rough = 60, roughLength = 100, mat = "Rock", matEdge = 26 })
for _, horn in { { 60, 62, 1 }, { 235, 88, -1 }, { 420, 70, 1 }, { 590, 104, 0 }, { 790, 74, -1 }, { 960, 96, 1 }, { 1150, 66, 0 }, { 1340, 92, -1 }, { 1500, 60, 0 } } do
	local x, z, dx, dz = onWay(CHAIN, horn[1])
	local at, high = { x - dz * horn[3] * 34, z + dx * horn[3] * 34 }, horn[2]
	wild({ at = at, r = 4, edge = high * 1.15, add = high * 0.7, rough = 24, roughLength = 34, mat = "Rock", matEdge = high * 0.5 })
	wild({ at = at, r = 2, edge = high * 0.5, add = high * 0.55, rough = 9, mat = "Snow", matEdge = high * 0.13 })
end
-- a tongue of ice that comes down from them
wild({ path = { { 1050, -900 }, { 930, -800 }, { 935, -640 }, { 990, -500 } }, r = 22, edge = 34, add = -13, rough = 14, mat = "Glacier", matEdge = 4 })

-- the furrow and what it threw up at its sides
wild({ path = FURROW, r = 34, edge = 42, add = 17, rough = 26, roughLength = 40 })
wild({ path = FURROW, r = 17, edge = 27, add = -38, rough = 10, mat = "Asphalt", matEdge = 5 })

-- Gentle ways through what would hold a walker who slides on everything steeper than 45 degrees: sills on the floor of
-- three cracks, the saddle in the tongue of ice, the furrow's wall, a hollow at the foot of the mountains.
for _, way in {
	{ 5, { -1200, -572, -34 }, { -1190, -600, -36 }, { -1172, -624, -26 } },
	{ 6, { -325, -1068, -33 }, { -290, -1062, -33 }, { -262, -1060, -34 } },
	{ 6, { -690, -941, -42 }, { -650, -945, -46 }, { -628, -954, -48 }, { -600, -967, -48 } },
	{ 10, { 930, -835, -6 }, { 932, -800, 2 }, { 934, -765, -13 } },
	{ 7, { 1118, 318, -6 }, { 1105, 285, 2 }, { 1095, 245, 3 } },
	{ 6, { 684, -1042, -6 }, { 664, -1036, 2 }, { 640, -1026, 11 } },
} do
	wild({ path = { table.unpack(way, 2) }, r = way[1], edge = way[1] * 1.8 })
end

---------------------------------------------------------------- Aurora Peaks once more
-- who is pushed over the outer wall of the slide in its first bend walks down from there
local LEDGE = { { 281, -243, 66 }, { 264, -234, 54 }, { 250, -219, 41 }, { 240, -200, 28 }, { 236, -179, 15 }, { 236, -156, 6 } }
data.ledge = LEDGE
change({ path = LEDGE, r = 4, edge = 8, mat = "Snow" })

return data
