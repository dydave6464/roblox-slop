-- The Celestial Planet beyond its heartland: the shape of its ground and its four regions. Plain numbers as in
-- OutlandsCrystal. Pale marble (Salt), night-blue rock (Grass) and gold (Limestone) in turns: terraces that broke,
-- craters, a garden laid out as a star. What stands there is built by src/server/RegionsCelestial.luau.
local MARBLE, NIGHT, GOLD = "Salt", "Grass", "Limestone"

-- The four quarters of the wilds, each with a main colour of its own (`colors` below). A planet may give every smooth
-- material its own colour, so a new look is a few lines here.
local DUST = { ground = "Sand", cliff = "Sandstone", patch = "Sandstone", path = MARBLE, crest = GOLD } -- south-east, amber: a dune sea of star dust
local MIRROR = { ground = "Ground", cliff = "LeafyGrass", patch = "LeafyGrass", path = MARBLE, shore = "Snow", bed = "Ice" } -- south-west, rose: lakes of dark glass
local RUINS = { ground = MARBLE, cliff = "Mud", patch = "Asphalt", path = GOLD } -- north-west, white with violet shadows: a dead city
local RIFT = { ground = NIGHT, cliff = "Cobblestone", patch = "Cobblestone", path = GOLD, rim = MARBLE } -- north-east, deep blue: craters, and a rift to the stars

local changes, stamps = {}, {}
local list = changes -- where the next change goes

local function change(one)
	table.insert(list, one)
end

-- Only another material, up to `r` studs from a point or a way.
local function paint(where, r: number, mat: string)
	local one: any = { r = r, edge = 4, add = 0, mat = mat }
	if type(where[1]) == "table" then
		one.path = where
	else
		one.at = where
	end
	change(one)
end

-- Points of an arc round x, z, `from` to `to` in degrees from east toward south; `y`: a height for each.
local function arc(x: number, z: number, radius: number, from: number, to: number, count: number, y: number?)
	local points = {}
	for i = 0, count do
		local a = math.rad(from + (to - from) * i / count)
		points[i + 1] = { x + math.cos(a) * radius, z + math.sin(a) * radius, y }
	end
	return points
end

-- A crater: a pale rim thrown up round a dark bowl, and rays of gold that flew out of it (`rays`: degrees).
local function crater(x: number, z: number, r: number, rim: number, deep: number, rays: { number }?)
	for i, degrees in rays or {} do
		local a, from = math.rad(degrees), r + rim * 1.7
		local ux, uz, long = math.cos(a), math.sin(a), from + r * (if i % 2 == 0 then 0.5 else 0.8)
		paint({ { x + ux * from, z + uz * from }, { x + ux * long, z + uz * long } }, 5, GOLD)
	end
	change({ at = { x, z }, r = r, edge = rim * 1.7, add = rim, rough = r * 0.12, mat = MARBLE, matEdge = 5 })
	-- The bowl goes down from the ground there, not from a fixed height, and its wall is wide enough to walk out: a
	-- small crater is a shallower one.
	local down = math.min(rim + deep, r * 0.52)
	local wall = down * 1.75
	change({ at = { x, z }, r = r * 0.98 - wall, edge = wall, add = -down, rough = r * 0.05, mat = NIGHT, matEdge = wall * 0.72 })
end

---------------------------------------------------------------- the ground round the regions
-- shelves that broke off or sank, each with a dark cliff round it, and seas of night-blue rock upon them
for _, shelf in { -- x, z, radius, studs up, material
	{ -112, -352, 50, 9, NIGHT }, { -76, -398, 26, 9, MARBLE }, { 122, 358, 52, 8, NIGHT }, { 150, 402, 30, 9, MARBLE },
	{ -84, 350, 44, -8, NIGHT }, { -58, 398, 30, -6, GOLD }, { 372, 66, 44, 9, NIGHT }, { 418, 96, 26, 9, MARBLE },
	{ -418, 40, 30, 8, NIGHT }, { 330, -44, 24, -7, NIGHT }, { 52, -350, 22, -6, NIGHT }, { -330, 128, 30, 5, NIGHT }, { -312, -88, 26, -6, NIGHT },
} do
	local x, z, r = shelf[1], shelf[2], shelf[3]
	change({ at = { x, z }, r = r, edge = 9, add = shelf[4], rough = r * 0.6 })
	for k = 0, 3 do -- no circle: four blots of different size
		local a = k * 1.9 + x * 0.1
		paint({ x + math.cos(a) * r * 0.42, z + math.sin(a) * r * 0.42 }, r * (0.34 + 0.1 * ((k * 3) % 4)), shelf[5])
	end
end
-- River, split, bands and ridge between the old regions went into the wilds. The rough outline of a change comes from its
-- number, so their places in the list are kept: nothing in the regions moves.
for _ = 1, 9 do
	change({ at = { 0, 0 }, r = 0, edge = 1, add = 0 })
end

---------------------------------------------------------------- the god's head
--[[ The face (RegionsCelestial) is a skin of marble in coordinates of its own: x to the side, y up from the chin,
z out of the face, 100 units from the chin to the hair. Here is where it stands, and the rock that fills it: balls
{ x, y, z, radius } in the same coordinates, all behind the skin. ]]
local FACE = {
	at = { -338, 27, -216 }, -- under the chin
	toward = { 138, 216 }, -- it looks at the planet's landing pad, past the portal that stands beside it
	scale = 0.84,
	lean = 0.2, -- back
	tilt = 0.13, -- to its side
	rock = { { 0, 62, -20, 37 }, { 0, 32, -16, 29 }, { 0, 8, -14, 24 }, { 0, 78, -24, 32 }, { -18, 10, -24, 25 }, { 20, 8, -26, 25 }, { -17, 40, -26, 24 }, { 17, 40, -26, 24 } },
}

-- A point of the face as a place on the planet (local), as CFrame.Angles(-lean, 0, tilt) turns it.
function FACE.place(x: number, y: number, z: number): { number }
	x, y, z = x * FACE.scale, y * FACE.scale, z * FACE.scale
	local ct, st, cl, sl = math.cos(FACE.tilt), math.sin(FACE.tilt), math.cos(FACE.lean), -math.sin(FACE.lean)
	x, y = x * ct - y * st, x * st + y * ct
	y, z = y * cl - z * sl, y * sl + z * cl
	local long = math.sqrt(FACE.toward[1] ^ 2 + FACE.toward[2] ^ 2)
	local fx, fz = FACE.toward[1] / long, FACE.toward[2] / long
	return { FACE.at[1] + fz * x + fx * z, FACE.at[2] + y, FACE.at[3] - fx * x + fz * z }
end

-- The ground before the face: `ahead` studs along its look, `side` to its left (local x, z).
function FACE.before(ahead: number, side: number): (number, number)
	local long = math.sqrt(FACE.toward[1] ^ 2 + FACE.toward[2] ^ 2)
	local fx, fz = FACE.toward[1] / long, FACE.toward[2] / long
	return FACE.at[1] + fx * ahead + fz * side, FACE.at[3] + fz * ahead - fx * side
end

for _, b in FACE.rock do
	table.insert(stamps, { ball = FACE.place(b[1], b[2], b[3]), r = b[4] * FACE.scale, mat = NIGHT })
end

---------------------------------------------------------------- Fallen Temple
local LIFT = { -232, -282 }
local BASTION = { -264, -314 }
local function way(points): { { number } } -- { studs before the face, y }
	local out = {}
	for i, q in points do
		local x, z = FACE.before(q[1], 0)
		out[i] = { x, z, q[2] }
	end
	return out
end
-- broken terraces, and the way that leads from the landing pad straight to the face
for i, r in { 112, 82, 54 } do
	change({ at = { FACE.before(-24, 0) }, r = r, edge = 7, add = 8, rough = 30 - i * 5, mat = if i == 2 then GOLD else MARBLE, matEdge = -3 })
end
change({ at = { FACE.before(-44, 0) }, r = 15, edge = 30, level = 82, rough = 16, mat = NIGHT, matEdge = 24 }) -- the crag the head broke out of
change({ at = BASTION, r = 21, edge = 13, level = 46, rough = 10, mat = MARBLE, matEdge = -4 }) -- the bastion with the chest
change({ at = LIFT, r = 10, edge = 14, level = 6, mat = MARBLE }) -- where the lift to it stands
paint(way({ { 164 }, { 107 }, { 65 }, { 30 } }), 14, NIGHT)
change({ path = way({ { 180, 0 }, { 107, 7 }, { 65, 19 }, { 30, 24 } }), r = 9, edge = 14, mat = GOLD })

---------------------------------------------------------------- Star Garden
local GARDEN = { 284, 272 }
paint(GARDEN, 96, NIGHT)
change({ path = arc(GARDEN[1], GARDEN[2], 90, 106, 350, 14), r = 3, edge = 13, add = 7, rough = 5, mat = MARBLE })
change({ at = GARDEN, r = 70, edge = 24, level = 2 })
for i = 0, 7 do -- the star, seen from the air: eight ways of gold, the beds of the flowers between them
	local a, long = math.rad(i * 45), if i % 2 == 0 then 96 else 66
	local ux, uz = math.cos(a), math.sin(a)
	change({ path = { { GARDEN[1] + ux * 14, GARDEN[2] + uz * 14, 2 }, { GARDEN[1] + ux * long, GARDEN[2] + uz * long, 2 } }, r = 5, edge = 11, mat = GOLD })
	local b = a + math.rad(22.5)
	change({ at = { GARDEN[1] + math.cos(b) * 53, GARDEN[2] + math.sin(b) * 53 }, r = 6, edge = 11, add = 5, mat = MARBLE, matEdge = 3 })
end
paint(GARDEN, 25, GOLD)
paint(GARDEN, 18, MARBLE)
change({ path = { { 176, 170, 0 }, { 206, 200, 1 }, { 236, 226, 2 } }, r = 7, edge = 16, mat = GOLD })

---------------------------------------------------------------- Floating Steps
-- the hollow out of which the islands were torn, in steps
local HOLLOW = { -262, 262 }
for i, r in { 86, 64, 42 } do
	change({ at = HOLLOW, r = r, edge = 7, level = -5 * i, rough = 26 - i * 5, mat = if i == 2 then GOLD else NIGHT, matEdge = if i == 3 then 0 else -4 })
end
paint(HOLLOW, 20, MARBLE)
local NEEDLE = { -168, 56, 338 } -- the middle of its top: x, y, z
change({ at = { NEEDLE[1], NEEDLE[3] }, r = 15, edge = 26, level = NEEDLE[2], rough = 8 }) -- the needle of rock with the chest
change({ path = { { -176, 170, 0 }, { -204, 204, -2 }, { -232, 238, -10 }, { -246, 250, -15 } }, r = 8, edge = 15, mat = GOLD })
change({ path = { { -304, 216, -2 }, { -286, 238, -11 }, { -272, 252, -15 } }, r = 7, edge = 14, mat = GOLD })

---------------------------------------------------------------- Moon Craters
local BIG = { 266, -258 }
for _, pale in { { 330, -250, 112 }, { 192, -338, 96 }, { 392, -120, 78 }, { 292, -150, 56 } } do
	paint({ pale[1], pale[2] }, pale[3], MARBLE)
end
crater(BIG[1], BIG[2], 84, 15, 9, { 66, 92, 116, 158, 182, 206 })
change({ at = BIG, r = 28, edge = 25, level = 13, mat = MARBLE, matEdge = 6 }) -- its middle rose again: the observatory
crater(388, -156, 21, 9, 6, { 20, 110, 200, 300 })
crater(166, -356, 25, 9, 5, { 10, 80, 250, 320 })
crater(98, -296, 13, 6, 5)
crater(330, -86, 14, 6, 5)
crater(212, -414, 13, 6, 4)
crater(346, -338, 15, 7, 5)
crater(428, -214, 11, 5, 4)
change({ at = { 108, -372 }, r = 17, edge = 18, level = 42, rough = 8, mat = MARBLE, matEdge = -4 }) -- the ledge with the chest
change({ path = { { 172, -172, 0 }, { 200, -198, 7 }, { 216, -212, 3 }, { 230, -226, 6 }, { 246, -240, 13 } }, r = 7, edge = 15, mat = GOLD })

---------------------------------------------------------------- the floating islands
--[[ Rock that hangs over the hollow: `at` = the middle of its top { x, y, z }, r = how wide the top is. The way of
light goes from ISLANDS.start over them, in order, to the needle. ]]
local ISLANDS = {
	start = { -326, 242 },
	{ at = { -306, 10, 276 }, r = 11 },
	{ at = { -276, 21, 314 }, r = 11 },
	{ at = { -254, 32, 264 }, r = 17 },
	{ at = { -206, 44, 284 }, r = 11 },
	goal = NEEDLE,
}
for i, island in ISLANDS do
	if type(i) == "number" then
		local x, y, z, r = island.at[1], island.at[2], island.at[3], island.r
		-- a torn root of dark rock below, then the flat top of three ridges side by side
		table.insert(stamps, { ball = { x + 1, y - r * 0.95, z - 1 }, r = r * 0.86, mat = NIGHT })
		table.insert(stamps, { ball = { x - 2, y - r * 1.6, z + 2 }, r = r * 0.55, mat = NIGHT })
		for k = -1, 1 do
			local half, side = r * (if k == 0 then 0.55 else 0.36), k * r * 0.46
			table.insert(stamps, { arch = { { x - half, y, z + side }, { x + half, y, z + side } }, r = math.max(6, r * 0.45), rise = 0, mat = MARBLE })
		end
	end
end

---------------------------------------------------------------- the wilds
-- From here on all numbers are real: studs from the middle of the wide land.
local wild, wildStamps = {}, {}
list = wild

-- A mountain chain or a wall along a way, with a crown of another material.
local function chain(points, high: number, foot: number, crown: string?, wide: number?)
	change({ path = points, r = 8, edge = foot, add = high, rough = foot * 0.5, roughLength = 115, mat = crown, matEdge = wide or foot * 0.2 })
end

---- south-east: the dune sea of star dust
-- The great dune: a wall of dust in an arc before the edge, its crest pale as a blade
chain({ { 1290, 210 }, { 1250, 420 }, { 1130, 660 } }, 78, 150, DUST.patch, 9)
chain({ { 690, 1120 }, { 460, 1230 }, { 210, 1280 } }, 84, 150, DUST.patch, 9)
chain({ { 1010, 560 }, { 1080, 760 }, { 960, 1000 }, { 760, 1040 } }, 34, 110, DUST.patch, 6)
-- a dry stream runs through it from the heartland to the edge
change({ path = { { 250, 40 }, { 400, 130 }, { 560, 260 }, { 700, 300 }, { 830, 200 }, { 1010, 250 }, { 1180, 90 }, { 1420, 130 } }, r = 9, edge = 34, add = -13, rough = 22, roughLength = 60, mat = DUST.patch, matEdge = 4 })

---- south-west: the mirror sea. A lake { x, z, radius, bed } is a round pane of dark glass (RegionsCelestial), of which
-- only what lies over the bed shows: bays along a way, { x, z } from its middle, `wide` to each side. The ground round it
-- is lifted to the pane's rim, so that its edge is always covered.
local MIRRORS = {
	level = -4,
	{ -330, 985, 225, wide = 50, bed = { { -118, 40 }, { -40, -20 }, { 30, 44 }, { 112, -30 }, { 60, -96 } } },
	{ -735, 975, 165, wide = 38, bed = { { -70, 34 }, { -34, -6 }, { 26, 14 }, { 62, -36 } } },
	{ -1030, 430, 225, wide = 52, bed = { { -78, 90 }, { -30, 20 }, { -92, -66 }, { 30, -112 }, { 112, -20 } } },
	{ -1000, 775, 125, wide = 30, bed = { { -50, 12 }, { -8, -8 }, { 20, 46 } } },
	{ -575, 1160, 100, wide = 22, bed = { { -34, -10 }, { 4, -4 }, { 28, 24 } } },
	{ -262, 505, 100, wide = 22, bed = { { -34, -16 }, { 6, 2 }, { 12, 34 } } },
	{ -480, 215, 100, wide = 24, bed = { { -36, 10 }, { 4, -8 }, { 34, -10 } } },
}
for _, lake in ipairs(MIRRORS) do
	change({ at = { lake[1], lake[2] }, r = lake[3] + 6, edge = 60, level = 2 })
end
for _, lake in ipairs(MIRRORS) do
	local bed = {}
	for i, p in lake.bed do
		bed[i] = { lake[1] + p[1], lake[2] + p[2], -9 }
	end
	paint(bed, lake.wide + 36, MIRROR.shore)
	change({ path = bed, r = lake.wide, edge = 30, rough = 16, roughLength = 40, mat = MIRROR.bed, matEdge = 22 })
end
for _, isle in { { -372, 968, 9, 13 }, { -450, 1040, 7, 9 }, { -236, 950, 8, 14 }, { -1060, 452, 11, 16 }, { -1120, 350, 8, 12 }, { -950, 392, 8, 11 }, { -700, 1000, 6, 13 } } do
	change({ at = { isle[1], isle[2] }, r = isle[3], edge = 22, add = isle[4], rough = 9, mat = MIRROR.shore, matEdge = 9 })
end
-- horns of rock before the edge
for _, horn in { { -170, 1290, 74 }, { -420, 1262, 92 }, { -905, 1030, 74 }, { -1175, 690, 96 }, { -1275, 250, 52 }, { -1290, 120, 60 }, { -700, 1160, 70 } } do
	change({ at = { horn[1], horn[2] }, r = 5, edge = horn[3], add = horn[3], rough = 30, roughLength = 40, mat = MIRROR.cliff, matEdge = horn[3] * 0.4 })
end

---- north-west: the ruins. The backbone of the land, white on violet, and a high terrace before it
chain({ { -1290, -190 }, { -1240, -480 }, { -1140, -700 }, { -1090, -860 } }, 96, 150, RUINS.cliff, 26)
chain({ { -560, -1230 }, { -380, -1260 }, { -170, -1270 } }, 88, 150, RUINS.cliff, 26)
change({ at = { -880, -1010 }, r = 130, edge = 60, add = 26, rough = 60, roughLength = 90 })
-- the dry bed of a canal, straight in its reaches as only builders make it
change({ path = { { -60, -250 }, { -130, -520 }, { -130, -760 }, { -230, -1040 }, { -140, -1190 } }, r = 12, edge = 13, add = -13, mat = RUINS.patch })
change({ path = { { -250, -70 }, { -500, -160 }, { -760, -130 }, { -1060, -230 } }, r = 12, edge = 13, add = -13, mat = RUINS.patch })

---- north-east: craters, and the rift
local CRATERS = { -- x, z, radius, rim, depth, rays
	{ 470, -1130, 88, 22, 9, { 40, 95, 150, 200, 330 } }, { 1130, -560, 96, 23, 10, { 20, 80, 130, 170, 290 } }, { 780, -1130, 58, 16, 8, { 30, 200, 300 } },
	{ 250, -480, 44, 17, 9, { 60, 200, 300 } }, { 470, -250, 40, 16, 9, { 100, 230, 330 } }, { 1230, -200, 52, 16, 8, { 10, 120, 250 } }, { 150, -740, 34, 14, 8 },
	{ 330, -760, 24, 10, 7 }, { 1010, -700, 30, 12, 8 }, { 940, -520, 22, 10, 7 }, { 640, -1010, 24, 10, 7 }, { 190, -1200, 40, 17, 10 }, { 1070, -1030, 34, 15, 8 }, { 300, -300, 20, 9, 6 }, { 1310, -420, 26, 12, 7 },
}
for _, c in CRATERS do
	crater(c[1], c[2], c[3], c[4], c[5], c[6])
end
-- The rift: a long wound with side cracks, narrow at its ends. The floor is one of glass over the stars (RegionsCelestial).
local FAULT = { { 800, -205, -36 }, { 905, -262, -42 }, { 985, -335, -44 }, { 1100, -372, -42 }, { 1215, -330, -36 } }
local CRACKS = {
	{ { 690, -110, -2 }, { 740, -165, -16 }, { 800, -205, -34 } }, { { 1215, -330, -34 }, { 1290, -372, -20 }, { 1390, -350, -4 } },
	{ { 905, -262, -30 }, { 880, -360, -14 }, { 915, -450, 0 } }, { { 985, -335, -30 }, { 1080, -240, -16 }, { 1085, -140, 0 } }, { { 1100, -372, -28 }, { 1130, -440, -8 } },
}
for i, points in { FAULT, CRACKS[1], CRACKS[2], CRACKS[3], CRACKS[4], CRACKS[5] } do
	paint(points, if i == 1 then 36 else 15, RIFT.rim)
end
for _, points in CRACKS do
	change({ path = points, r = 5, edge = 13, rough = 5, mat = RIFT.cliff })
end
change({ path = FAULT, r = 25, edge = 17, rough = 9, roughLength = 34, mat = MIRROR.bed, matEdge = 2 })
-- where the comet came down: a furrow that grows wider and deeper, the ground thrown up on both sides
local FURROW = { { 1120, -1085 }, { 1060, -1035 }, { 1000, -985 }, { 940, -935 }, { 885, -888 } }
for i, p in FURROW do
	change({ at = p, r = 8 + i * 5, edge = 16 + i * 6, add = 4 + i * 1.6, rough = 14, mat = RIFT.rim, matEdge = 4 })
end
for i = 1, #FURROW - 1 do
	change({ path = { FURROW[i], FURROW[i + 1] }, r = 1 + i * 3, edge = 6 + i * 5, level = 6 - i * 4, rough = 7, mat = RIFT.cliff })
end

---- the ways from the heartland to the regions
for _, points in {
	{ { 150, 150, 0 }, { 260, 290, 3 }, { 400, 390, 3 }, { 526, 520, 0 } }, { { -150, 150, 0 }, { -270, 300, 3 }, { -390, 390, 3 }, { -526, 520, 0 } },
	{ { -150, -110, 0 }, { -300, -190, 3 }, { -470, -300, 4 }, { -600, -414, 0 } }, { { 150, -150, 0 }, { 270, -270, 3 }, { 390, -400, 3 }, { 522, -522, 0 } },
} do
	change({ path = points, r = 8, edge = 28, rough = 4, mat = MARBLE })
	paint(points, 4, GOLD)
end

---- shapes of rock that no height can say, as rows of balls
-- Along a bend from a over b to c { x, y, z }, the balls going from the radius r0 to r1.
local function limb(a, b, c, r0: number, r1: number, mat: string)
	local t = 0
	while t <= 1 do
		local k, r = 1 - t, r0 + (r1 - r0) * t
		local at = {}
		for i = 1, 3 do
			at[i] = a[i] * k * k + b[i] * 2 * k * t + c[i] * t * t
		end
		table.insert(wildStamps, { ball = at, r = r, mat = mat })
		t += r * 0.62 / math.sqrt((c[1] - a[1]) ^ 2 + (c[2] - a[2]) ^ 2 + (c[3] - a[3]) ^ 2)
	end
end

-- The hand of a god that sank in the dust, with a star between its fingers. In its own directions: { side, up, front }.
local HAND = { at = { 330, 6, 900 }, front = { -0.342, -0.94 }, star = { 1, 78, 16 }, fingers = {
	-- a bend each: foot, joint, tip; the claws at the tips are of brass (RegionsCelestial)
	{ { -13, 57, -1 }, { -19, 92, -14 }, { -13, 94, 20 }, r = 7.2, claw = true }, { { -4, 60, -2 }, { -6, 106, -17 }, { -4, 104, 21 }, r = 7.6, claw = true },
	{ { 6, 60, -2 }, { 8, 80, -8 }, { 9, 86, -6 }, r = 7.4 }, -- broken off
	{ { 15, 56, -1 }, { 22, 86, -12 }, { 16, 88, 18 }, r = 6.8, claw = true }, { { -14, 34, 4 }, { -34, 42, 12 }, { -27, 60, 30 }, r = 8.6, claw = true }, -- the last: the thumb
} }
function HAND.place(side: number, up: number, front: number): { number }
	local fx, fz = HAND.front[1], HAND.front[2]
	return { HAND.at[1] - fz * side + fx * front, HAND.at[2] + up, HAND.at[3] + fx * side + fz * front }
end
do
	local at = HAND.place
	limb(at(16, -10, -20), at(6, 14, -10), at(0, 32, 0), 14, 12, MARBLE)
	for _, p in { { -9, 40, 1, 12 }, { 1, 42, 0, 13 }, { 11, 42, 0, 11.5 }, { -9, 52, 0, 10 }, { 1, 54, -1, 10.5 }, { 11, 53, 0, 9.5 } } do
		table.insert(wildStamps, { ball = at(p[1], p[2], p[3]), r = p[4], mat = MARBLE })
	end
	for _, finger in HAND.fingers do
		local a, b, c = finger[1], finger[2], finger[3]
		limb(at(a[1], a[2], a[3]), at(b[1], b[2], b[3]), at(c[1], c[2], c[3]), finger.r, finger.r * 0.74, MARBLE)
	end
end

-- The moon that sank in a lake: one flies between its horns.
local MOON = { at = { -345, 50, 985 }, along = { 0.942, 0.336 }, radius = 45 }
do
	local a = -1.15
	while a < math.pi + 1.15 do
		local t = (a + 1.15) / (math.pi + 2.3)
		local r = 5 + 12 * math.sin(math.pi * t)
		local out = MOON.radius - r * 0.55 + 6
		local side = -math.cos(a) * out
		table.insert(wildStamps, { ball = { MOON.at[1] + MOON.along[1] * side, MOON.at[2] - math.sin(a) * out, MOON.at[3] + MOON.along[2] * side }, r = r, mat = MARBLE })
		a += r * 0.5 / MOON.radius
	end
end

-- Islands that hang over the largest lake: { x, y, z of the top, its radius }
local SKY = { { -1066, 66, 452, 21 }, { -1000, 84, 398, 16 }, { -952, 56, 470, 13 }, { -1100, 90, 372, 12 }, { -1012, 46, 520, 10 } }
for _, isle in SKY do
	local x, y, z, r = isle[1], isle[2], isle[3], isle[4]
	for _, b in { { 1, 0.95, -1, 0.86 }, { -2, 1.65, 2, 0.6 }, { 0, 2.3, 1, 0.4 } } do
		table.insert(wildStamps, { ball = { x + b[1], y - r * b[2], z + b[3] }, r = math.max(r * b[4], 5), mat = MIRROR.cliff })
	end
	for k = -1, 1 do
		local half, side = r * (if k == 0 then 0.6 else 0.36), k * r * 0.46
		table.insert(wildStamps, { arch = { { x - half, y, z + side }, { x + half, y, z + side } }, r = math.max(6, r * 0.45), rise = 0, mat = MIRROR.shore })
	end
end

-- the heart of the comet
for _, b in { { 868, -4, -874, 17 }, { 884, -5, -888, 14 }, { 853, -8, -862, 13 }, { 876, -7, -859, 12 }, { 858, -7, -886, 12 } } do
	table.insert(wildStamps, { ball = { b[1], b[2], b[3] }, r = b[4], mat = RIFT.rim })
end

local function minerals(common: number, uncommon: number)
	return { common = common, uncommon = uncommon }
end
local SIGHTS = {
	{ id = "sundial", at = { 905, 330 }, radius = 95, flats = { { 0, 0, 48 } }, nodes = minerals(4, 3) },
	{ id = "star_sphere", at = { 800, 860 }, radius = 95, flats = { { 0, 0, 30 } }, nodes = minerals(4, 3) },
	{ id = "god_hand", at = { 330, 900 }, radius = 95, flats = { { 0, 0, 24, 6 } }, nodes = minerals(4, 3) },
	{ id = "moon_gate", at = { -345, 985 }, radius = 120, nodes = minerals(3, 3) },
	{ id = "star_ship", at = { -735, 975 }, radius = 115, nodes = minerals(3, 3) },
	{ id = "sky_isles", at = { -1030, 430 }, radius = 125, nodes = minerals(3, 3) },
	{ id = "broken_ring", at = { -985, -330 }, radius = 105, flats = { { 0, 0, 44 } }, nodes = minerals(4, 3) },
	{ id = "god_sword", at = { -870, -970 }, radius = 95, flats = { { 0, 0, 26 } }, nodes = minerals(4, 3) },
	{ id = "lost_stairs", at = { -330, -940 }, radius = 105, flats = { { 0, 0, 34 }, { 58, 30, 14 }, { -56, 34, 14 } }, nodes = minerals(4, 3) },
	{ id = "star_spires", at = { 420, -930 }, radius = 90, flats = { { 0, 0, 26 } }, nodes = minerals(4, 3) },
	{ id = "comet", at = { 865, -870 }, radius = 100, nodes = minerals(4, 3) },
	{ id = "star_rift", at = { 985, -330 }, radius = 115, nodes = minerals(3, 3) },
}

local function quarter(from: number, mats, patchLength: number, patchFrom: number, shapes)
	return { from = from, to = from + 90, ground = mats.ground, cliff = mats.cliff, patch = mats.patch, path = mats.path, patchLength = patchLength, patchFrom = patchFrom, shapes = shapes }
end
local WILDS = {
	roll = { { 40, 430 }, { 15, 128 }, { 4, 46 }, { 1.2, 17 } },
	crest = 22,
	changesBefore = 0,
	changes = wild,
	stamps = wildStamps,
	quarters = {
		quarter(0, DUST, 210, 0.4, { { kind = "dunes", height = 15, length = 128, turn = 40 }, { kind = "dunes", height = 3.4, length = 34, turn = 28 } }),
		quarter(90, MIRROR, 150, 0.3, { { kind = "ridges", height = 16, length = 150, width = 0.32, mat = MIRROR.patch } }),
		quarter(180, RUINS, 190, 0.34, { { kind = "roll", height = 46, length = 330 }, { kind = "terraces", step = 22, riser = 0.42, mat = RUINS.cliff } }),
		quarter(270, RIFT, 170, 0.16, { { kind = "roll", height = 20, length = 120 }, { kind = "ridges", height = -7, length = 170, width = 0.1, mat = RIFT.patch } }),
	},
	sights = SIGHTS,
	far = { -- what shows from space and past the parts' reach. Deep colours: they glow, and pale ones burn out to white
		{ at = { 330, 60, 900 }, size = { 44, 110, 34 }, color = { 184, 104, 56 } },
		{ at = { -985, 52, -330 }, size = { 60, 110, 60 }, color = { 112, 66, 190 } },
		{ at = { -870, 56, -970 }, size = { 20, 112, 20 }, color = { 50, 100, 226 } },
		{ at = { -330, 42, -940 }, size = { 40, 84, 40 }, color = { 120, 84, 176 }, kind = "cylinder" },
		{ at = { 420, 54, -930 }, size = { 44, 108, 44 }, color = { 78, 90, 235 } },
		{ at = { 905, 40, 330 }, size = { 50, 80, 50 }, color = { 196, 118, 36 } },
		{ at = { -1030, 74, 430 }, size = { 150, 50, 130 }, color = { 140, 36, 78 } },
		{ at = { 800, 34, 860 }, size = { 80, 80, 80 }, color = { 196, 146, 70 } },
	},
	pads = { { 985, 95 }, { -150, 860 }, { -985, -120 }, { 165, -900 } },
	path = {
		points = {
			{ 800, 560 }, { 730, 622 }, { 662, 644 }, { 634, 720 }, { 560, 830 }, { 440, 800 }, { 240, 770 }, { 20, 800 }, { -170, 740 }, { -330, 590 }, { -440, 470 }, { -526, 520 },
			{ -655, 532 }, { -785, 500 }, { -790, 380 }, { -755, 260 }, { -860, 110 }, { -960, -50 }, { -900, -210 }, { -800, -330 }, { -735, -405 }, { -640, -392 }, { -575, -398 },
			{ -480, -560 }, { -390, -600 }, { -310, -700 }, { -200, -800 }, { 40, -850 }, { 235, -850 }, { 250, -690 }, { 390, -600 }, { 522, -520 }, { 640, -450 }, { 660, -260 }, { 700, -50 }, { 900, 20 }, { 975, 190 }, { 1015, 340 }, { 950, 480 },
		},
		mat = GOLD,
		width = 10,
	},
}

return {
	seed = 9133,
	radius = 1500,
	wilds = WILDS,
	face = FACE,
	garden = GARDEN,
	islands = ISLANDS,
	mirrors = MIRRORS,
	craters = CRATERS,
	hand = HAND,
	moon = MOON,
	sky = SKY,
	furrow = FURROW,
	fault = FAULT,
	lift = LIFT,
	roll = { { 18, 136 }, { 4, 50 }, { 1, 19 } },
	crest = 16,
	ground = GOLD,
	patch = MARBLE,
	patchLength = 90,
	cliff = NIGHT,
	builder = "RegionsCelestial",
	colors = {
		Limestone = { 176, 146, 108 }, Salt = { 178, 172, 178 }, Grass = { 24, 32, 142 },
		Sand = { 206, 142, 58 }, Sandstone = { 150, 78, 44 },
		Ground = { 156, 36, 66 }, LeafyGrass = { 92, 26, 92 }, Snow = { 232, 196, 204 },
		Mud = { 92, 66, 146 }, Cobblestone = { 0, 92, 124 },
		Asphalt = { 128, 116, 176 }, -- comes out much paler than its number
		Ice = { 66, 36, 128 }, -- under the glass and round it; uneven, so that no mineral grows there
	},
	changesBefore = 16, -- the dial round the heartland, now in the wilds
	changes = changes,
	stamps = stamps,

	-- the landmarks as they show from space: middle (x, height, z) and size in radii of the planet
	far = {
		{ offset = { -0.69, 0.15, -0.45 }, size = { 0.13, 0.19, 0.12 }, color = { 200, 100, 36 } },
		{ offset = { -0.51, 0.1, 0.53 }, size = { 0.09, 0.02, 0.09 }, color = { 60, 150, 235 } },
		{ offset = { 0.57, 0.09, 0.54 }, size = { 0.1, 0.1, 0.1 }, color = { 60, 110, 225 } },
		{ offset = { 0.53, 0.07, -0.52 }, size = { 0.13, 0.1, 0.13 }, color = { 176, 128, 62 } },
	},

	regions = {
		{
			id = "fallen_temple",
			shift = { -350, -350 },
			name = "Fallen Temple",
			from = 180,
			to = 270,
			landmark = { -330, -203, 24, 25 },
			spot = { BASTION[1], BASTION[2], 46 },
			pads = { { -384, -110, 3 } },
			nodes = { common = 8, uncommon = 7, special = 2, outland = 3 },
		},
		{
			id = "moon_craters",
			shift = { 350, -350 },
			name = "Moon Craters",
			from = 270,
			to = 360,
			landmark = { BIG[1], BIG[2], 13, 26 },
			spot = { 108, -372, 42 },
			pads = { { 383, -116, 3 } },
			nodes = { common = 8, uncommon = 7, special = 2, outland = 3 },
		},
		{
			id = "star_garden",
			shift = { 350, 350 },
			name = "Star Garden",
			from = 0,
			to = 90,
			landmark = { GARDEN[1], GARDEN[2], 2, 16 },
			spot = { 196, 348, 5 },
			pads = { { 392, 150, 3 } },
			nodes = { common = 8, uncommon = 7, special = 2, outland = 3 },
		},
		{
			id = "floating_steps",
			shift = { -350, 350 },
			name = "Floating Steps",
			from = 90,
			to = 180,
			landmark = { HOLLOW[1], HOLLOW[2], -15, 16 },
			spot = { NEEDLE[1], NEEDLE[3], NEEDLE[2] },
			pads = { { -388, 124, 3 } },
			nodes = { common = 8, uncommon = 7, special = 2, outland = 3 },
		},
	},
}
