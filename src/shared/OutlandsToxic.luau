-- The Toxic Planet beyond its heartland: the shape of its ground and its four regions. Plain numbers as in
-- OutlandsCrystal: x east, z south, y above the heartland. What stands there: src/server/RegionsToxic.luau.
local Relief = require("./Relief")

-- What the ground is made of. Mud, moss and rotten rock carry the heartland and the insides of the regions. In the
-- wilds each quarter has a main colour of its own, a second one for its shapes and one for its steep places. Fields are
-- large and few. `core`: the middle of its region; `between`: a wide ring round that, where region and wilds meet;
-- `reach`: how much further out the core goes, in studs.
local COLORS = {
	Mud = "top", LeafyGrass = { 78, 96, 44 }, Ground = "rock",
	Sand = { 160, 124, 30 }, Sandstone = { 156, 84, 26 }, Limestone = { 190, 156, 92 }, -- sulphur, its orange edges, its crust
	Asphalt = { 62, 46, 56 }, Cobblestone = { 122, 62, 38 }, -- burnt earth, withered roots
	Grass = { 36, 90, 54 }, Rock = { 150, 132, 92 }, -- the green over the canyons, their walls
	Snow = { 90, 44, 118 }, -- the skin of the swollen hills
	Salt = { 128, 112, 78 }, -- the bones of the beast: Salt shows far paler than this
}
local SULPHUR = { ground = "Sand", patch = "Limestone", line = "Sandstone", cliff = "Sandstone", path = "Ground", core = "Sandstone", between = "Sand", reach = 45 }
local THORNS = { ground = "Asphalt", patch = "Cobblestone", line = "Cobblestone", cliff = "Ground", path = "Mud", core = "Mud", between = "Ground" }
local CANYONS = { ground = "Grass", patch = "LeafyGrass", line = "Mud", cliff = "Rock", path = "Mud", core = "Mud", between = "LeafyGrass" }
local FUNGUS = { ground = "Snow", patch = "Grass", line = "LeafyGrass", cliff = "Ground", path = "Mud", core = "Mud", between = "LeafyGrass" }

local SEED = 9173
local ROLL = { { 17, 104 }, { 6, 44 }, { 1.5, 17 } }

-- The open ground before anything is changed: pools and stems are set into it where it lies.
local open = Relief.new({ seed = SEED, roll = ROLL, crest = 0, ground = "Mud", patch = "Mud", patchLength = 1, cliff = "Ground" })

local changes, stamps = {}, {}
local function change(one)
	table.insert(changes, one)
end
local function stamp(one)
	table.insert(stamps, one)
end

-- The same numbers on every server and client: no Random here.
local function picker(state: number)
	return function(from: number, to: number): number
		state = (state * 16807) % 2147483647
		return from + (to - from) * (state / 2147483647)
	end
end
local pick, borders, chance = picker(4711), picker(815), picker(23) -- regions, their borders, wilds

-- Colour without shape: spots of a material, thrown together between two angles (degrees) and two distances.
local function spots(count: number, a0: number, a1: number, d0: number, d1: number, small: number, big: number, mat: string)
	for _ = 1, count do
		local a, d = math.rad(pick(a0, a1)), pick(d0, d1)
		change({ at = { math.cos(a) * d, math.sin(a) * d }, r = pick(small, big), edge = 1, add = 0, mat = mat })
	end
end

---------------------------------------------------------------- the ground of the four quarters
-- first the borders of the regions: a ring of the colour between, the region's own reaches out into it in broad lobes, and
-- so do the wilds from outside. All of it is paint: no height changes.
local function lobes(count: number, x: number, z: number, d0: number, d1: number, small: number, big: number, mat: string)
	for i = 1, count do
		local a, d = (i + borders(-0.3, 0.3)) / count * math.pi * 2, borders(d0, d1)
		local at = { x + math.cos(a) * d, z + math.sin(a) * d }
		local room = math.min(at[1] * math.sign(x), at[2] * math.sign(z)) - 9 -- the next region lies over there
		local r = math.min(borders(small, big), room)
		if r > 6 then
			change({ at = at, r = r, edge = 1, add = 0, mat = mat })
		end
	end
end
for _, q in { { 1, 1, SULPHUR }, { -1, 1, THORNS }, { -1, -1, CANYONS }, { 1, -1, FUNGUS } } do
	local x, z, look = 252 * q[1], 252 * q[2], q[3]
	change({ at = { x, z }, r = 246, edge = 1, add = 0, mat = look.between })
	lobes(20, x, z, 240, 250, 60, 60, look.between)
	change({ at = { x, z }, r = 112, edge = 1, add = 0, mat = look.core })
	lobes(8, x, z, 90 + (look.reach or 0), 135 + (look.reach or 0), 28, 50, look.core)
	lobes(9, x, z, 215, 245, 26, 54, look.ground)
end
-- where two regions touched, both show a little of the same ground: in a colour that both have
for _, q in { { 0, 1, "Sandstone" }, { 1, 0, "Ground" }, { -1, 0, "Ground" }, { 0, -1, "LeafyGrass" } } do
	change({ path = { { q[1] * 130, q[2] * 130 }, { q[1] * 370, q[2] * 370 } }, r = 8, edge = 1, add = 0, mat = q[3] })
end
-- What lay between the regions before they moved outward is gone. The rough outline of every change comes from its number:
-- 13 entries were taken away and these were added, so that all that follows keeps its shape.
local BEFORE = 13 - #changes
-- moss under the mushrooms, bare mud round the laboratory, rotten earth under the hives, both by turns in the marsh
spots(30, 276, 354, 262, 445, 16, 34, "LeafyGrass")
spots(26, 96, 172, 262, 445, 15, 32, "Ground")
spots(13, 184, 264, 256, 440, 10, 22, "LeafyGrass")
spots(9, 188, 262, 256, 440, 14, 24, "Ground")
spots(8, 8, 82, 262, 440, 20, 34, "Sandstone")

--[[ Pools of the regions, two each: x, z, radius, colour ("acid", "bile", "rot"). Each lies in a bowl of its own; RegionsToxic
lays one sheet over it, `level` high and `sheet` wide, whose rim the ground covers. At most DEEP studs deep, and
one walks out on every side. ]]
local DEEP = 2.4
local pools = {}
for _, p in {
	{ -104, 300, 13, "acid" }, { 88, 268, 11, "rot" }, { -300, -78, 16, "acid" }, { -262, -118, 9, "rot" },
	{ -120, -306, 13, "bile" }, { 112, -286, 15, "rot" }, { 262, -92, 13, "bile" }, { -322, 134, 13, "bile" },
} do
	local x, z, r = p[1], p[2], p[3]
	local level = math.floor(open.height(x, z)) - 0.5
	change({ at = { x, z }, r = r + 9, edge = 24, level = level + 1.2 })
	change({ at = { x, z }, r = r + 1, edge = 1, add = 0, mat = if p[4] == "rot" then "LeafyGrass" else "Ground", matEdge = 5 })
	change({ at = { x, z }, r = r - 4, edge = 10, level = level - DEEP, rough = 7 })
	table.insert(pools, { x = x, z = z, level = level, sheet = r + 7, r = r, kind = p[4] })
end

---------------------------------------------------------------- Giant Mushrooms
--[[ Stems are ground (stamps), caps are parts (RegionsToxic). x, z, the ground's height there, how high the rim's
shoulder is over it, the cap's radius, and how far the stem leans until there. The first is the landmark. ]]
local GIANT = { x = 296, z = -288, y = 3, h = 76, r = 45, lean = { -9, 6 } }
local mushrooms = { GIANT }
for _, m in {
	{ 236, -262, 41, 23, 3, -4 }, { 254, -334, 52, 25, 5, 4 }, { 350, -250, 46, 22, 5, 3 },
	{ 206, -330, 33, 18, -4, 3 }, { 340, -196, 31, 17, -3, -5 }, { 154, -352, 27, 15, 3, 4 },
} do
	local y = math.floor(open.height(m[1], m[2]) * 0.6)
	change({ at = { m[1], m[2] }, r = 6, edge = 18, level = y })
	table.insert(mushrooms, { x = m[1], z = m[2], y = y, h = m[3], r = m[4], lean = { m[5], m[6] } })
end
for i, m in mushrooms do
	local thick = if i == 1 then 9 else 4.2 + m.r * 0.06
	local top = { m.x + m.lean[1], m.y + m.h, m.z + m.lean[2] }
	-- a crooked stem, thicker at its foot
	local bend = m.r * 0.16
	local knee = { m.x + m.lean[1] * 0.3 + (if m.lean[2] > 0 then bend else -bend), m.y + m.h * 0.45, m.z + m.lean[2] * 0.3 - (if m.lean[1] > 0 then bend else -bend) }
	stamp({ arch = { { m.x, m.y + 2, m.z }, knee }, r = thick * 1.1, rise = 2, mat = "Mud" })
	stamp({ arch = { knee, { top[1], top[2] + thick * 0.4, top[3] } }, r = math.max(thick * 0.84, 4.2), rise = 1, mat = "Mud" })
	stamp({ ball = { m.x, m.y + 1, m.z }, r = thick * 1.5, mat = "Mud" })
	stamp({ ball = { m.x + m.lean[1] * 0.15, m.y + thick * 1.1, m.z + m.lean[2] * 0.15 }, r = thick * 1.25, mat = "Mud" })
	-- roots that grip the ground
	local count = if i == 1 then 7 else 3
	for k = 1, count do
		local a = k / count * math.pi * 2 + i * 0.9
		local far = thick * (if i == 1 then 3.3 else 2.6)
		stamp({
			arch = { { m.x + math.cos(a) * thick * 0.6, m.y + thick * 0.8, m.z + math.sin(a) * thick * 0.6 }, { m.x + math.cos(a) * far, m.y, m.z + math.sin(a) * far } },
			r = if i == 1 then 5.5 else 4,
			rise = 2.5,
			mat = if i == 1 then "Ground" else "Mud",
		})
	end
end
-- the giant's threads run through the moss as ridges, out to the others
for _, root in {
	{ { 262, -262 }, { 226, -226 }, { 196, -212 } }, { { 318, -304 }, { 372, -284 }, { 404, -234 } },
	{ { 276, -326 }, { 240, -384 }, { 190, -398 } }, { { 310, -254 }, { 300, -214 }, { 328, -160 } },
} do
	change({ path = root, r = 2, edge = 10, add = 4.5, rough = 5, mat = "Ground", matEdge = 1 })
end
change({ path = { { 172, -172, 0 }, { 216, -206, 1 }, { 248, -230, 2 }, { 268, -260, 3 } }, r = 6, edge = 18 })

---------------------------------------------------------------- Acid Marsh
local MARSH = { x = -283, z = -279, level = -2.6, sheet = 72 } -- one sheet of acid; the ground says where it shows
local BED = MARSH.level - DEEP
change({ at = { MARSH.x, MARSH.z }, r = 92, edge = 32, level = -1, rough = 8 })
change({ at = { MARSH.x, MARSH.z }, r = 74, edge = 1, add = 0, mat = "Ground" })
for _, b in {
	{ -289, -285, 40, 10 }, { -238, -254, 11, 10 }, { -327, -246, 10, 8 }, { -261, -322, 10, 8 }, { -238, -298, 7, 8 }, { -328, -300, 6, 7 }, { -296, -228, 7, 7 },
} do
	change({ at = { b[1], b[2] }, r = b[3], edge = 13, level = BED, rough = b[4], mat = "Ground", matEdge = 4 })
end
for _, tuft in { { -262, -312 }, { -322, -262 }, { -306, -328 }, { -274, -246 }, { -354, -236 }, { -240, -346 }, { -228, -244 } } do -- islets of moss
	change({ at = tuft, r = 3, edge = 9, level = 0, rough = 5, mat = "LeafyGrass", matEdge = 4 })
end
-- the bridge from the Maw's island to the way out in the west: its far end stands on a hump
local BRIDGE = { from = { -300, 4, -273.5 }, to = { -329, 4, -236 } }
change({ at = { BRIDGE.to[1] - 2, BRIDGE.to[3] + 2.6 }, r = 6, edge = 13, level = 4, mat = "LeafyGrass", matEdge = 3 })
change({ path = { { -172, -172, 0 }, { -204, -206, 0 }, { -238, -236, 0 }, { -250, -247, 0 } }, r = 6, edge = 15 })
change({ path = { { -336, -227, 3 }, { -362, -196, 2 }, { -392, -160, 3 } }, r = 6, edge = 16 })
-- the Maw's neck, and its roots that dive in and out of the acid
local MAW = { x = -292, z = -290, y = 4, neck = { -13, 47, -13 } }
do
	local x, y, z, n = MAW.x, MAW.y, MAW.z, MAW.neck
	stamp({ arch = { { x, y, z }, { x + n[1], y + n[2] * 0.55, z + n[3] } }, r = 8, rise = 5, mat = "LeafyGrass" })
	stamp({ arch = { { x + n[1], y + n[2] * 0.55, z + n[3] }, { x, y + n[2] + 2, z } }, r = 6.5, rise = 4, mat = "LeafyGrass" })
	stamp({ ball = { x, y, z }, r = 11, mat = "LeafyGrass" })
	for _, loop in {
		{ { -302, 1, -296 }, { -334, -5, -302 }, 11, 5 }, { { -334, -5, -302 }, { -356, -5, -290 }, 12, 4.5 }, { { -282, 1, -300 }, { -272, -5, -330 }, 10, 5 },
		{ { -272, -5, -330 }, { -284, -5, -352 }, 11, 4.5 }, { { -280, 1, -288 }, { -248, -5, -298 }, 10, 5 }, { { -248, -5, -298 }, { -236, -5, -322 }, 9, 4.2 },
	} do
		stamp({ arch = { loop[1], loop[2] }, r = loop[4], rise = loop[3], mat = "LeafyGrass" })
	end
end

---------------------------------------------------------------- Drowned Laboratory
-- A pit dug in steps, filled with acid; the tower sank into it and leans.
local LAB = { x = 288, z = 280, level = -3.6, sheet = 58, lean = 0.29 } -- lean in radians, toward the south-west
change({ at = { LAB.x, LAB.z }, r = 108, edge = 22, level = 12, rough = 15, mat = "Ground", matEdge = 12 })
change({ at = { LAB.x + 5, LAB.z - 4 }, r = 101, edge = 1, add = 0, mat = "LeafyGrass" })
change({ at = { LAB.x, LAB.z }, r = 87, edge = 13, level = 6, rough = 11, mat = "Ground", matEdge = 8 })
change({ at = { LAB.x - 4, LAB.z + 5 }, r = 80, edge = 1, add = 0, mat = "LeafyGrass" })
change({ at = { LAB.x, LAB.z }, r = 62, edge = 13, level = 0, rough = 6, mat = "Ground", matEdge = 7 })
change({ at = { LAB.x, LAB.z }, r = 58, edge = 1, add = 0, mat = "LeafyGrass" })
change({ at = { LAB.x, LAB.z }, r = 40, edge = 16, level = LAB.level - DEEP, rough = 8, mat = "Ground", matEdge = 7 })
change({ path = { { 174, 170, 0 }, { 204, 200, 8 }, { 222, 217, 5 }, { 242, 236, 0 }, { 249, 243, 0 } }, r = 7, edge = 15 })
local BURST = { 251, 262, -2 } -- the burst main that throws one up to the tower's gallery
change({ at = { BURST[1], BURST[2] }, r = 7, edge = 9, level = BURST[3], mat = "Mud" })

---------------------------------------------------------------- Hive Hills
local HILL = 40
local HIVE = { hall = { -286, 0, 278 }, shaft = { -275, 0, 267 }, y = HILL }
HIVE.vent, HIVE.throw, HIVE.land = 4, 62, { -285.5, 278 } -- the breath: how wide, how high, and where it puts one down
change({ at = { -290, 284 }, r = 20, edge = 88, add = HILL, rough = 10, mat = "Ground", matEdge = 26 })
change({ path = { { -172, 172, 0 }, { -208, 206, 0 }, { -240, 236, 0 } }, r = 9, edge = 17, rough = 5, mat = "Mud" })
change({ path = { { -334, 262, 0 }, { -362, 240, 0 }, { -376, 190, 1 }, { -372, 132, 2 } }, r = 8, edge = 17, rough = 5, mat = "Mud" })
stamp({ tunnel = { { -222, 0, 220 }, { -246, 0, 242 }, { -286, 0, 278 }, { -322, 0, 270 }, { -352, 0, 247 } }, width = 14, height = 13, floor = "Mud" })
stamp({ hall = HIVE.hall, r = 22, height = 20, floor = "Mud" })

-- A termites' tower of earth: foot, height, thickness, lean; with knobs, and one mouth (or more) that RegionsToxic
-- fills with comb. `mouths`: how high each is (0 to 1) and where it looks, in degrees.
local mouths = {}
local function spire(x: number, y: number, z: number, h: number, r: number, lx: number, lz: number, holes: { { number } })
	local t, turn = 0, x
	local function at(s: number): (number, number, number, number)
		local bend = s * s
		return x + lx * bend, y + h * s, z + lz * bend, r * (1 - 0.72 * s ^ 0.85)
	end
	while t < 1 do
		local cx, cy, cz, cr = at(t)
		stamp({ ball = { cx, cy, cz }, r = cr, mat = "Ground" })
		if cr > 5.5 then -- knobs, winding round it
			turn += 2.1
			stamp({ ball = { cx + math.cos(turn) * cr * 0.62, cy - cr * 0.2, cz + math.sin(turn) * cr * 0.62 }, r = cr * 0.62, mat = "Ground" })
		end
		t += cr * 0.5 / h
	end
	for _, hole in holes do
		local cx, cy, cz, cr = at(hole[1])
		local a = math.rad(hole[2])
		local ux, uz = math.cos(a), math.sin(a)
		local deep = cr * 1.12
		local size = math.min(cr * 0.5, 5.5)
		stamp({ ball = { cx + ux * deep, cy, cz + uz * deep }, r = size + 0.5, mat = "Air" })
		table.insert(mouths, { x = cx + ux * (deep - size * 0.45), y = cy, z = cz + uz * (deep - size * 0.45), angle = a, r = size })
	end
end
spire(-303, HILL - 2, 297, 72, 16, 12, -9, { { 0.16, -60 }, { 0.36, 215 }, { 0.42, -40 }, { 0.1, 60 } })
spire(-314, HILL - 7, 288, 50, 12.5, -10, -2, {})
spire(-326, HILL - 14, 272, 36, 10, -9, -4, { { 0.25, 230 } })
spire(-282, HILL - 9, 313, 44, 11, 7, 8, { { 0.25, 20 } })
stamp({ shaft = HIVE.shaft, r = 9, top = HILL + 12 })
stamp({ ball = { HIVE.shaft[1] - 1, HILL + 2, HIVE.shaft[3] + 1 }, r = 10, mat = "Air" })
-- smaller hives over the quarter, each on its own mound
for i, m in { { -214, 330, 30, 9 }, { -196, 268, 22, 7.5 }, { -262, 148, 24, 8 }, { -386, 178, 24, 8 }, { -262, 366, 26, 8.5 }, { -300, 196, 24, 8 }, { -128, 322, 27, 8.5 } } do
	local y = math.floor(open.height(m[1], m[2]) * 0.5) + 6
	change({ at = { m[1], m[2] }, r = 5, edge = 24, level = y, rough = 8, mat = "Ground", matEdge = 9 })
	spire(m[1], y, m[2], m[3], m[4], pick(-6, 6), pick(-6, 6), { { 0.2, math.deg(math.atan2(-m[2], -m[1])) + (i % 3 - 1) * 35 } })
end

---------------------------------------------------------------- the wilds
--[[ The wide land round the four regions, in real studs from the planet's middle. Each quarter has one long landform
behind its region, that shows over the hills from the round path: a stair of sulphur pools, a bramble that dives in and out
of the ground, a gorge with a stream of acid, a chain of swollen hills. The sights stand between them and the path. ]]
local wilds = {
	roll = { { 26, 430 }, { 11, 124 }, { 4, 47 }, { 1.2, 17 } },
	crest = 26,
	changesBefore = 0,
	changes = {},
	stamps = {},
	quarters = {
		{ -- round the laboratory: sulphur in steps
			from = 0, to = 90, ground = SULPHUR.ground, patch = SULPHUR.line, patchLength = 260, patchFrom = 0.03, cliff = SULPHUR.cliff, path = SULPHUR.path,
			shapes = { { kind = "roll", height = 16, length = 140 }, { kind = "terraces", step = 6, riser = 0.6 } },
		},
		{ -- round the hives: burnt earth, veined with dead roots
			from = 90, to = 180, ground = THORNS.ground, patch = THORNS.patch, patchLength = 240, patchFrom = 0.34, cliff = THORNS.cliff, path = THORNS.path,
			shapes = { { kind = "roll", height = 24, length = 170 }, { kind = "ridges", height = 9, length = 150, width = 0.17, mat = THORNS.line }, { kind = "ridges", height = 4, length = 66, width = 0.2 } },
		},
		{ -- round the marsh: green tables with cracks between them
			from = 180, to = 270, ground = CANYONS.ground, patch = CANYONS.patch, patchLength = 240, patchFrom = 0.14, cliff = CANYONS.cliff, path = CANYONS.path,
			shapes = { { kind = "roll", height = 14, length = 150 }, { kind = "ridges", height = -11, length = 190, width = 0.2, mat = CANYONS.line } },
		},
		{ -- round the mushrooms: skin that swells
			from = 270, to = 360, ground = FUNGUS.ground, patch = FUNGUS.line, patchLength = 230, patchFrom = 0.17, cliff = FUNGUS.cliff, path = FUNGUS.path,
			shapes = { { kind = "roll", height = 20, length = 92 }, { kind = "ridges", height = 9, length = 130, width = 0.26 } },
		},
	},
}
local function wild(one)
	table.insert(wilds.changes, one)
end
-- The ground of the wilds as it is so far.
local function land()
	local spec = table.clone(wilds)
	spec.seed, spec.radius = SEED, 1500
	spec.ground, spec.patch, spec.patchLength, spec.cliff = "Mud", "Mud", 1, "Ground"
	return Relief.new(spec).height
end
-- A place on a way of points: `along` studs from its beginning, `aside` to the right of it; and its direction there.
local function onWay(way, along: number, aside: number): (number, number, number, number)
	for i = 1, #way - 1 do
		local a, b = way[i], way[i + 1]
		local dx, dz = b[1] - a[1], b[2] - a[2]
		local long = math.sqrt(dx * dx + dz * dz)
		if along <= long or i == #way - 1 then
			local ux, uz = dx / long, dz / long
			return a[1] + ux * along - uz * aside, a[2] + uz * along + ux * aside, ux, uz
		end
		along -= long
	end
	error("a way needs two points")
end

-- the ways from the heartland to the regions
for _, way in {
	{ { 160, 160, 0 }, { 262, 292, 3 }, { 400, 376, 3 }, { 524, 520, 0 } }, { { -160, 160, 0 }, { -280, 268, 2 }, { -372, 410, 3 }, { -522, 522, 0 } },
	{ { -160, -160, 0 }, { -262, -290, 2 }, { -404, -372, 3 }, { -522, -522, 0 } }, { { 160, -160, 0 }, { 288, -270, 3 }, { 376, -402, 4 }, { 522, -522, 0 } },
} do
	wild({ path = way, r = 8, edge = 28, rough = 4, mat = if way[4][1] < 0 and way[4][2] > 0 then "Mud" else "Ground" })
end

-- the colour between runs out into the wilds in broad lobes
for _, q in { { 602, 602, SULPHUR }, { -602, 602, THORNS }, { -602, -602, CANYONS }, { 602, -602, FUNGUS } } do
	for i = 1, 16 do
		local a, d, turn = i / 16 * math.pi * 2 + chance(-0.15, 0.15), chance(236, 300), chance(-0.2, 0.2)
		wild({ at = { q[1] + math.cos(a + turn) * d, q[2] + math.sin(a + turn) * d }, r = chance(18, 48), edge = 1, add = 0, mat = q[3].between })
	end
end

--[[ Pools of the wilds { x, z, r, level, kind, sight = which sight's builder lays its sheet }, made like those of the regions:
a rim that stands 1.2 over the acid, a bed at most DEEP under it. ]]
local wildPools = {}
local function pool(x: number, z: number, r: number, level: number, kind: string, sight: string, rim: string, bed: string)
	wild({ at = { x, z }, r = r + 9, edge = 22, level = level + 1.3, mat = rim, matEdge = 2 })
	wild({ at = { x, z }, r = r - 4, edge = 10, level = level - DEEP, rough = 7, roughLength = 15, mat = bed, matEdge = 9 })
	table.insert(wilds.stamps, { ball = { x, level - DEEP - r - 9, z }, r = r + 5, mat = bed }) -- deep under it: where a stamp lies no mineral grows
	table.insert(wildPools, { x = x, z = z, level = level, sheet = r + 7, r = r, kind = kind, sight = sight })
end

-- The Sulphur Stair: a long bank with three crowns, each in four steps with pools on them, the hot ones on top
local STAIR = { { 1230, 90 }, { 1175, 300 }, { 1090, 540 }, { 965, 830 }, { 760, 1050 }, { 500, 1180 }, { 250, 1230 } }
local function step(at, way, r: number, level: number, rough: number, tread: string)
	wild({ at = at, path = way, r = r, edge = 17, level = level, rough = rough, roughLength = 64, mat = SULPHUR.line, matEdge = 12 })
	wild({ at = at, path = way, r = r - 2, edge = 1, add = 0, mat = tread })
end
step(nil, STAIR, 84, 14, 62, SULPHUR.ground)
for _, b in { { 1130, 420, 96 }, { 1000, 700, 84 }, { 880, 990, 90 }, { 640, 1180, 88 }, { 1260, 250, 80 } } do
	step({ b[1], b[2] }, nil, b[3], 14, 40, SULPHUR.ground)
end
for _, b in { { 1150, 395, 46 }, { 1085, 560, 58 }, { 1040, 690, 36 }, { 800, 1010, 50 }, { 655, 1100, 62 }, { 545, 1190, 34 } } do
	step({ b[1], b[2] }, nil, b[3], 28, 44, SULPHUR.patch)
end
local CROWNS = {
	{ x = 1205, z = 205, look = 172, tall = 4, sight = "fallen_walker" }, { x = 985, z = 850, look = 221, tall = 4, sight = "sulphur_horns" }, { x = 395, z = 1185, look = 262, tall = 4, sight = "burst_tanks" },
}
for _, crown in CROWNS do
	for tier = 1, crown.tall do
		step({ crown.x, crown.z }, nil, 178 - tier * 38, tier * 14, 26, if tier % 2 == 1 then SULPHUR.ground else SULPHUR.patch)
	end
	for tier = 1, 3 do
		local count = ({ 5, 4, 2 })[tier]
		for i = 1, count do
			local a = math.rad(crown.look + (i - (count + 1) / 2) * ({ 32, 43, 74 })[tier] + chance(-4, 4))
			local d, r = 178 - tier * 38 - 17 + chance(-2, 4), chance(14, 19) - tier
			pool(crown.x + math.cos(a) * d, crown.z + math.sin(a) * d, r, tier * 14, ({ "rust", "amber", "sulphur" })[tier], crown.sight, SULPHUR.patch, SULPHUR.line)
		end
	end
end

pool(985, 850, 9, 57, "sulphur", "sulphur_horns", SULPHUR.line, SULPHUR.line) -- in the grip of the claw

-- The Great Bramble: a thorned root thick as a house, that dives in and out of the burnt earth
local loops = {}
do
	local feet = { { -120, 1190 }, { -290, 1110 }, { -440, 1200 }, { -640, 1130 }, { -770, 1010 }, { -960, 990 }, { -1040, 800 }, { -1180, 690 }, { -1130, 500 }, { -1260, 360 } }
	wild({ path = feet, r = 8, edge = 58, add = 15, rough = 30, roughLength = 60, mat = THORNS.line, matEdge = 10 })
	local h = land()
	for i = 1, #feet - 1 do
		local a, b = feet[i], feet[i + 1]
		local r, rise = if i % 2 == 0 then 8 else 10.5, ({ 62, 44, 78, 50, 70, 46, 82, 52, 60 })[i]
		local one = { from = { a[1], h(a[1], a[2]) - 6, a[2] }, to = { b[1], h(b[1], b[2]) - 6, b[2] }, r = r, rise = rise }
		table.insert(loops, one)
		table.insert(wilds.stamps, { arch = { one.from, one.to }, r = r, rise = rise, mat = THORNS.line })
		table.insert(wilds.stamps, { ball = { a[1], h(a[1], a[2]) - 7, a[2] }, r = 19, mat = THORNS.line })
	end
end

--[[ The Acid Gorge: from the falls behind the path in the north round the marsh to the west, in ten stretches, each lower
than the one before and with a sill at its end; this acid is water of the engine. One walks down it, over
the sills, and out at its end. ]]
local GORGE = { { -222, -1006 }, { -372, -1072 }, { -500, -1060 }, { -640, -1110 }, { -780, -1040 }, { -860, -920 }, { -970, -850 }, { -1020, -710 }, { -1120, -610 }, { -1120, -470 }, { -1225, -375 } }
local gorge = {}
wilds.water = { areas = {} }
wild({ path = GORGE, r = 84, edge = 100, add = 29, rough = 70, roughLength = 105 })
wild({ at = { -176, -1112 }, r = 62, edge = 16, level = 64, rough = 12 }) -- the head of the falls: they face the path
wild({ path = { { -186, -926, 22 }, { -204, -968, 21 } }, r = 16, edge = 28, rough = 6, mat = CANYONS.line })
for i = 1, #GORGE - 1 do
	local a, b, level = GORGE[i], GORGE[i + 1], 24 - i * 4.4
	-- a little short of both sills, or it digs into the stretch before it
	local long = math.sqrt((a[1] - b[1]) ^ 2 + (a[2] - b[2]) ^ 2)
	local ux, uz = (b[1] - a[1]) / long, (b[2] - a[2]) / long
	local first, last = if i == 1 then 0 else 42, if i == #GORGE - 1 then 0 else 17
	wild({
		path = { { a[1] + ux * first, a[2] + uz * first }, { b[1] - ux * last, b[2] - uz * last } },
		r = 22, edge = 21, level = level - DEEP, rough = 8, mat = CANYONS.line, matEdge = 3,
	})
	gorge[i] = { from = a, to = b, level = level }
	-- the acid of one stretch reaches from sill to sill, that of the first also behind its beginning, under the falls
	local back = if i == 1 then 34 else 0
	local mid = 0.5 - back / 2 / long
	table.insert(wilds.water.areas, { at = { a[1] + (b[1] - a[1]) * mid, a[2] + (b[2] - a[2]) * mid }, r = (long + back) / 2, level = level })
end
for _, one in gorge do
	local a, b = one.from, one.to
	local dx, dz = b[1] - a[1], b[2] - a[2]
	local long = math.sqrt(dx * dx + dz * dz)
	local px, pz = -dz / long * 27, dx / long * 27
	wild({ path = { { b[1] - px, b[2] - pz }, { b[1] + px, b[2] + pz } }, r = 5, edge = 8, level = one.level + 1.8, mat = CANYONS.cliff })
end
wild({ path = { { -1225, -375, -18 }, { -1262, -300, -10 }, { -1275, -215, 2 } }, r = 13, edge = 20, mat = CANYONS.line })
wild({ path = { { -1090, -440, -12 }, { -1020, -372, -2 }, { -930, -330, 6 } }, r = 13, edge = 18, rough = 5, mat = CANYONS.line })

pool(222, 848, 14, math.floor(land()(222, 848)), "amber", "burst_tanks", SULPHUR.line, SULPHUR.line) -- what ran out of the tanks
pool(-194, -1082, 15, 64, "acid", "acid_falls", CANYONS.cliff, CANYONS.line)

-- The Swollen Hills: domes of skin with green crowns, some of them burst
local HILLS = {
	{ 1200, -190, 66, 1 }, { 1235, -400, 48, 0.8 }, { 1160, -600, 80, 1.15 }, { 1050, -760, 44, 0.75 }, { 760, -1040, 74, 1.1 }, { 590, -1150, 52, 0.85 },
	{ 400, -1180, 84, 1.15 }, { 215, -1250, 46, 0.8 },
}
for i, hill in HILLS do
	local x, z, high, wide = hill[1], hill[2], hill[3], hill[4]
	wild({ at = { x, z }, r = 6, edge = 118 * wide, add = high * 0.4, rough = 14, roughLength = 50 })
	wild({ at = { x, z }, r = 34 * wide, edge = 34 * wide, add = high * 0.6, rough = 9, roughLength = 40, mat = if i % 2 == 0 then FUNGUS.line else FUNGUS.patch, matEdge = 6 })
	-- blisters round it
	for k = 0, 3 do
		local a = i * 1.3 + k * 1.55
		local d = (74 + 14 * (k % 2)) * wide
		wild({ at = { x + math.cos(a) * d, z + math.sin(a) * d }, r = 9, edge = 19, add = 13, rough = 4, mat = if k % 2 == 0 then FUNGUS.patch else nil, matEdge = 2 })
	end
end

-- the resting pads, one a quarter, and the path round: from region to region, through each on its heartland side
wilds.pads = { { 700, 180 }, { -330, 880 }, { -820, -300 }, { 330, -820 } }
wilds.path = {
	mat = "Mud",
	width = 10,
	points = {
		{ 750, 450 }, { 650, 440 }, { 565, 468 }, { 505, 540 }, { 480, 620 }, { 490, 730 }, -- the laboratory
		{ 400, 850 }, { 190, 925 }, { -60, 965 }, { -270, 910 },
		{ -470, 740 }, { -510, 650 }, { -515, 575 }, { -580, 480 }, { -660, 460 }, { -726, 474 }, -- the hives
		{ -860, 390 }, { -950, 210 }, { -975, 20 }, { -930, -190 }, { -850, -390 },
		{ -735, -494 }, { -680, -525 }, { -575, -535 }, { -525, -600 }, { -510, -680 }, { -500, -716 }, -- the marsh
		{ -400, -840 }, { -190, -915 }, { 60, -930 }, { 270, -870 },
		{ 460, -690 }, { 500, -625 }, { 530, -570 }, { 590, -515 }, { 660, -485 }, { 734, -464 }, -- the mushrooms
		{ 860, -330 }, { 950, -130 }, { 955, 100 }, { 870, 310 },
	},
}

---------------------------------------------------------------- the sights
-- The Rotten Stump: what is left of a trunk, hollow, with a tear one walks in through; shelves of fungus lead up it
local STUMP = { x = 930, z = -900, r = 36, high = 45, tear = 2.5 }
wild({ at = { STUMP.x, STUMP.z }, r = STUMP.r, edge = 11, add = STUMP.high, rough = 12, roughLength = 18, mat = FUNGUS.cliff, matEdge = 14 })
wild({ at = { STUMP.x, STUMP.z }, r = STUMP.r - 15, edge = 9, add = -STUMP.high, rough = 7, roughLength = 18, mat = FUNGUS.line, matEdge = 2 })
for i = 0, 5 do -- roots
	local a = STUMP.tear + 0.55 + i * 0.86
	wild({ path = { { STUMP.x + math.cos(a) * 34, STUMP.z + math.sin(a) * 34 }, { STUMP.x + math.cos(a + 0.2) * 74, STUMP.z + math.sin(a + 0.2) * 74 } }, r = 5, edge = 13, add = 11, rough = 5, mat = FUNGUS.cliff, matEdge = 4 })
end
do
	local h = land()
	local ux, uz = math.cos(STUMP.tear), math.sin(STUMP.tear)
	wild({ path = { { STUMP.x + ux * 12, STUMP.z + uz * 12, h(STUMP.x, STUMP.z) }, { STUMP.x + ux * 74, STUMP.z + uz * 74, h(STUMP.x + ux * 74, STUMP.z + uz * 74) } }, r = 6, edge = 7, rough = 3, mat = FUNGUS.path })
	STUMP.y = h(STUMP.x, STUMP.z)
end

--[[ `flats` carry what RegionsToxic puts up. Its numbers and those here fit together: whoever moves a thing moves both. ]]
wilds.sights = {
	{ id = "fallen_walker", at = { 840, 130 }, radius = 80, flats = { { 0, 0, 26 } }, nodes = { common = 4, uncommon = 3 } },
	{ id = "sulphur_horns", at = { 985, 850 }, radius = 120, flats = {}, nodes = { common = 4, uncommon = 2 } },
	{ id = "burst_tanks", at = { 250, 815 }, radius = 80, flats = { { 24, -8, 30 }, { -34, -30, 17 }, { 54, 40, 14 } }, nodes = { common = 4, uncommon = 3 } },
	{ id = "thorn_hooks", at = { -180, 1050 }, radius = 80, flats = {}, nodes = { common = 4, uncommon = 3 } },
	{ id = "beast_bones", at = { -985, 110 }, radius = 105, flats = {}, nodes = { common = 5, uncommon = 2 } },
	{ id = "shed_skin", at = { -830, 830 }, radius = 75, flats = { { 0, 0, 20 } }, nodes = { common = 4, uncommon = 3 } },
	{ id = "hungry_grove", at = { -1070, -200 }, radius = 80, flats = { { 0, 0, 13 }, { -40, 28, 9 }, { 34, 34, 9 } }, nodes = { common = 4, uncommon = 3 } },
	{ id = "vine_arch", wet = true, at = { -820, -980 }, radius = 95, flats = {}, nodes = { common = 4, uncommon = 2 } },
	{ id = "acid_falls", at = { -205, -1040 }, radius = 85, flats = {}, nodes = { common = 4, uncommon = 2 } },
	{ id = "spore_chimneys", at = { 180, -1020 }, radius = 80, flats = { { 0, 0, 19 }, { 38, 22, 13 }, { -32, 26, 11 } }, nodes = { common = 4, uncommon = 3 } },
	{ id = "cage_fungus", at = { 1055, -75 }, radius = 75, flats = { { 0, 0, 34 } }, nodes = { common = 4, uncommon = 3 } },
	{ id = "rotten_stump", at = { STUMP.x, STUMP.z }, radius = 95, flats = {}, nodes = { common = 4, uncommon = 3 } },
}
local ground = land() -- without flats and path, which Outlands adds: feet go some studs into the ground
for i = 0, 7 do -- rock in the ground round the stump: no mineral grows over a stamp, so the shelves stay free
	local a, b = i * math.pi / 4, (i + 1) * math.pi / 4
	local ax, az, bx, bz = STUMP.x + math.cos(a) * 52, STUMP.z + math.sin(a) * 52, STUMP.x + math.cos(b) * 52, STUMP.z + math.sin(b) * 52
	table.insert(wilds.stamps, { arch = { { ax, ground(ax, az) - 7, az }, { bx, ground(bx, bz) - 7, bz } }, r = 7, rise = 0, mat = FUNGUS.cliff })
end

--[[ A horn of ground: balls along a curve of four points, from `r` thin to its tip. RegionsToxic sets a point of horn on it:
`tips` { from, to = where it points, r, long }. ]]
local tips = {}
local function horn(p, r: number, thin: number, mat: string, sight: string?, long: number?)
	local function at(t: number)
		local u, out = 1 - t, {}
		for k = 1, 3 do
			out[k] = u ^ 3 * p[1][k] + 3 * u * u * t * p[2][k] + 3 * u * t * t * p[3][k] + t ^ 3 * p[4][k]
		end
		return out
	end
	local steps = math.clamp(math.ceil((r - thin) / 0.9), 7, 12)
	for i = 1, steps do -- pieces that get thinner; an arch lies `r` under its line
		local own = r + (thin - r) * ((i - 0.5) / steps) ^ 0.75
		local a, b = at((i - 1) / steps), at(i / steps)
		table.insert(wilds.stamps, { arch = { { a[1], a[2] + own, a[3] }, { b[1], b[2] + own, b[3] } }, r = own, rise = 0, mat = mat })
	end
	if sight then
		local a, b = at(0.94), at(1)
		table.insert(tips, { from = b, to = { b[1] * 2 - a[1], b[2] * 2 - a[2], b[3] * 2 - a[3] }, r = thin, long = long, sight = sight })
	end
end
-- One that stands at x, z, leans by lx, lz over its height and hooks over at its top by `hook`, the other way or on.
local function hooked(x: number, z: number, h: number, r: number, lx: number, lz: number, hook: number, mat: string, sight: string)
	local y = ground(x, z) - 4
	horn({ { x, y, z }, { x - lx * 0.5, y + h * 0.5, z - lz * 0.5 }, { x + lx * 0.4, y + h * 1.28, z + lz * 0.4 }, { x + lx * (1 + hook), y + h * (1 - 0.32 * hook), z + lz * (1 + hook) } }, r, 3.4, mat, sight, 10 + h * 0.24)
	table.insert(wilds.stamps, { ball = { x, y + 1, z }, r = r * 1.45, mat = mat })
end
-- thorns as high as towers, and a dead wood of small ones along the path
for _, t in {
	{ -180, 1060, 128, 14, 52, -30, 0.7 }, { -146, 1032, 84, 10, -34, -26, 0.8 }, { -222, 1040, 70, 9, -30, 16, 0.9 }, { -204, 1090, 52, 7.5, 6, 34, 1 },
} do
	hooked(t[1], t[2], t[3], t[4], t[5], t[6], t[7], THORNS.line, "thorn_hooks")
end
for i, t in {
	{ -60, 870, 40 }, { -105, 1035, 34 }, { -350, 965, 46 }, { -395, 900, 32 }, { -330, 560, 38 }, { -230, 700, 44 }, { -120, 640, 34 }, { -460, 290, 42 },
	{ -620, 180, 36 }, { -640, 270, 46 }, { -800, 200, 38 }, { -880, 470, 44 }, { -940, 520, 34 }, { -1010, 400, 42 }, { -700, 960, 40 }, { -905, 700, 46 },
} do
	local a = i * 2.4
	hooked(t[1], t[2], t[3], 5.5 + t[3] * 0.04, math.cos(a) * t[3] * 0.4, math.sin(a) * t[3] * 0.4, 0.9, if i % 3 == 0 then THORNS.cliff else THORNS.line, if t[1] > -500 then "thorn_hooks" elseif t[2] > 600 then "shed_skin" else "beast_bones")
end
-- the claw on the highest crown of the Sulphur Stair: horns that close over a hot pool
for i, h in { 92, 58, 78, 52, 70 } do
	local a = math.rad(20 + i * 72)
	local ux, uz = math.cos(a), math.sin(a)
	hooked(985 + ux * 27, 850 + uz * 27, h, 7 + h * 0.06, -ux * h * 0.3, -uz * h * 0.3, 0.5, if i % 2 == 1 then SULPHUR.patch else SULPHUR.line, "sulphur_horns")
end
-- the bones of a beast that the path runs through: ribs on both sides, its back, its tail
local BONES = { way = { { -962, 205 }, { -975, 20 } }, tail = {} }
for i = 0, 7 do
	local s = i / 7
	local x, z, ux, uz = onWay(BONES.way, 12 + s * 162, 0)
	local high, wide = 40 + 30 * math.sin(math.pi * (0.15 + 0.75 * s)), 26 + 18 * math.sin(math.pi * (0.1 + 0.8 * s))
	for _, side in { -1, 1 } do
		if not (i == 2 and side == 1) then
			local fx, fz = x - uz * side * wide, z + ux * side * wide
			local y, broken = ground(fx, fz) - 5, i == 5 and side == -1
			table.insert(wilds.stamps, {
				arch = { { fx, y, fz }, { x - uz * side * (if broken then wide * 0.7 else 5) + ux * 8, y + high * (if broken then 0.6 else 1), z + ux * side * (if broken then wide * 0.7 else 5) + uz * 8 } },
				r = 4.6, rise = high * 0.3, mat = "Salt",
			})
		end
	end
	if i < 7 then
		local nx, nz = onWay(BONES.way, 12 + (i + 1) / 7 * 162, 0)
		local next = 40 + 30 * math.sin(math.pi * (0.15 + 0.75 * (i + 1) / 7))
		local y = ground(x, z)
		table.insert(wilds.stamps, { arch = { { x + ux * 8, y + high + 2, z + uz * 8 }, { nx + ux * 8, ground(nx, nz) + next + 2, nz + uz * 8 } }, r = 6, rise = 3, mat = "Salt" })
		local knob = { x + ux * 8, y + high + 3, z + uz * 8 }
		table.insert(wilds.stamps, { ball = knob, r = 6.6, mat = "Salt" })
		BONES.knob = BONES.knob or knob -- the first one
	end
end
do -- its tail hangs on the first knob of its back and winds away over the ground
	local x, z, ux, uz = onWay(BONES.way, 0, 0)
	local last = BONES.knob
	for i = 1, 6 do
		local px, pz = x - ux * (i * 15) - uz * math.sin(i * 0.8) * 16, z - uz * (i * 15) + ux * math.sin(i * 0.8) * 16
		local next = { px, ground(px, pz) + 44 * (1 - i / 6) ^ 1.6 + 2, pz }
		local r = 5.6 - i * 0.36
		table.insert(wilds.stamps, { arch = { { last[1], last[2] + r, last[3] }, { next[1], next[2] + r, next[3] } }, r = r, rise = 0, mat = "Salt" })
		table.insert(BONES.tail, next)
		last = next
	end
end
-- three bridges of rock over the gorge, for the vines
local spans = {}
do
	local x, z, ux, uz = onWay({ GORGE[5], GORGE[6] }, 60, 0)
	for _, b in { { 0, 62, 24, 7.5 }, { -46, 58, 12, 5.5 }, { 38, 60, 38, 5 } } do
		local ax, az = x + ux * b[1] - uz * b[2], z + uz * b[1] + ux * b[2]
		local bx, bz = x + ux * (b[1] + 14) + uz * b[2], z + uz * (b[1] + 14) - ux * b[2]
		local span = { from = { ax, ground(ax, az) - 3, az }, to = { bx, ground(bx, bz) - 3, bz }, r = b[4], rise = b[3] }
		table.insert(spans, span)
		table.insert(wilds.stamps, { arch = { span.from, span.to }, r = span.r, rise = span.rise, mat = CANYONS.cliff })
	end
end
-- the jugs of the Hungry Grove: bodies of earth, swollen below, open at their tops. { x, z, how high, how thick, its lean }
local jugs = {}
for i, j in { { 0, 0, 52, 15, -7, 5 }, { -40, 28, 36, 10.5, -6, 3 }, { 34, 34, 30, 9.5, 3, 7 } } do
	local x, z = -1070 + j[1], -200 + j[2]
	local y, h, r = ground(x, z) - 3, j[3], j[4]
	local function part(from: number, to: number, own: number, mat: string)
		local function p(s: number)
			return { x + j[5] * math.sin(s * 3), y + h * s + own, z + j[6] * math.sin(s * 3) }
		end
		table.insert(wilds.stamps, { arch = { p(from), p(to) }, r = own, rise = 0, mat = mat })
	end
	part(-0.05, 0.12, r * 0.5, CANYONS.patch)
	part(0.18, 0.24, r * 0.78, CANYONS.patch)
	part(0.32, 0.46, r, FUNGUS.ground)
	part(0.56, 0.66, r * 0.88, FUNGUS.ground)
	part(0.78, 0.9, r * 0.76, CANYONS.patch)
	local top = { x + j[5] * math.sin(3), y + h, z + j[6] * math.sin(3) }
	for k = 0, 10 do -- its lip
		local a = k * 0.5712
		table.insert(wilds.stamps, { ball = { top[1] + math.cos(a) * r * 0.82, top[2], top[3] + math.sin(a) * r * 0.82 }, r = math.max(3.4, r * 0.3), mat = FUNGUS.ground })
	end
	table.insert(wilds.stamps, { ball = { top[1], top[2] + r * 0.4, top[3] }, r = r * 0.78, mat = "Air" })
	jugs[i] = { top = top, r = r, h = h, belly = { x + j[5] * math.sin(1.4), y + h * 0.48, z + j[6] * math.sin(1.4) } }
end
-- the chimneys that breathe spores, open at their tops
local chimneys = {}
for _, c in { { 0, 0, 104, 15, 12, -8 }, { 38, 22, 66, 11, 10, 6 }, { -32, 26, 46, 9, -9, 5 } } do
	local x, z = 180 + c[1], -1020 + c[2]
	local y, h = ground(x, z) - 3, c[3]
	local top = { x + c[5], y + h, z + c[6] }
	horn({ { x, y, z }, { x + c[5] * 1.6, y + h * 0.35, z + c[6] * 1.6 }, { x - c[5] * 0.6, y + h * 0.7, z - c[6] * 0.6 }, top }, c[4] * 1.45, c[4] * 0.6, FUNGUS.cliff)
	for k = 0, 4 do -- roots
		local a = k * 1.257 + c[4]
		local fx, fz = x + math.cos(a) * c[4] * 3, z + math.sin(a) * c[4] * 3
		table.insert(wilds.stamps, { arch = { { x, y + c[4] * 1.6, z }, { fx, ground(fx, fz) - 1, fz } }, r = 4 + c[4] * 0.1, rise = 4, mat = FUNGUS.cliff })
	end
	for k = 0, 4 do -- a collar at its mouth
		local a = k * 1.257
		table.insert(wilds.stamps, { ball = { top[1] + math.cos(a) * c[4] * 0.5, top[2], top[3] + math.sin(a) * c[4] * 0.5 }, r = c[4] * 0.46, mat = FUNGUS.ground })
	end
	table.insert(wilds.stamps, { ball = { top[1], top[2] + c[4] * 0.62, top[3] }, r = c[4] * 0.62, mat = "Air" })
	table.insert(chimneys, { x = x, y = y, z = z, h = h, r = c[4], top = top })
end

-- with the five of the regions seven in all: the great claw and the highest chimney
wilds.far = {
	{ at = { 985, 44, 850 }, size = { 62, 96, 62 }, color = { 170, 142, 70 } },
	{ at = { 186, 52, -1024 }, size = { 32, 108, 32 }, color = { 110, 70, 128 }, kind = "cylinder" },
}

return {
	seed = SEED,
	roll = ROLL,
	crest = 14,
	radius = 1500,
	ground = "Mud",
	patch = "LeafyGrass",
	patchLength = 70,
	cliff = "Ground",
	builder = "RegionsToxic",
	colors = COLORS,
	water = { color = { 84, 142, 26 }, areas = {} }, -- the acid of the gorge; that of the pools is glass
	changesBefore = BEFORE,
	changes = changes,
	stamps = stamps,
	wilds = wilds,
	wildPools = wildPools,
	gorge = gorge,
	loops = loops,
	stump = STUMP,
	bones = BONES,
	chimneys = chimneys,
	tips = tips,
	spans = spans,
	jugs = jugs,

	-- for RegionsToxic: what stands on or in these shapes
	pools = pools,
	mushrooms = mushrooms,
	marsh = MARSH,
	maw = MAW,
	bridge = BRIDGE,
	lab = LAB,
	burst = BURST,
	hive = HIVE,
	mouths = mouths,
	DEEP = DEEP,

	far = {
		{ offset = { 0.59, 0.08, -0.575 }, size = { 0.04, 0.16, 0.04 }, color = { 90, 84, 62 }, kind = "cylinder" },
		{ offset = { 0.575, 0.17, -0.565 }, size = { 0.18, 0.05, 0.18 }, color = { 74, 30, 78 } },
		{ offset = { -0.58, -0.004, -0.57 }, size = { 0.3, 0.02, 0.3 }, color = { 44, 92, 22 } },
		{ offset = { 0.555, 0.1, 0.58 }, size = { 0.05, 0.2, 0.05 }, color = { 70, 150, 40 }, kind = "cylinder" },
		{ offset = { -0.6, 0.13, 0.585 }, size = { 0.05, 0.24, 0.05 }, color = { 196, 120, 26 } },
	},

	regions = {
		{
			id = "drowned_laboratory",
			name = "Drowned Laboratory",
			from = 0,
			to = 90,
			shift = { 350, 350 },
			landmark = { LAB.x, LAB.z, LAB.level - DEEP, 15 },
			spot = { 398, 172, 8 },
			pads = { { 150, 372, 4 } },
			nodes = { common = 8, uncommon = 7, special = 2, outland = 3 },
		},
		{
			id = "hive_hills",
			name = "Hive Hills",
			from = 90,
			to = 180,
			shift = { -350, 350 },
			landmark = { -290, 284, HILL, 19 },
			spot = { -158, 392, 6 },
			pads = { { -376, 124, 3 } },
			nodes = { common = 8, uncommon = 7, special = 1, outland = 3 },
		},
		{
			id = "acid_marsh",
			name = "Acid Marsh",
			from = 180,
			to = 270,
			shift = { -350, -350 },
			landmark = { MAW.x, MAW.z, MAW.y, 13 },
			spot = { -396, -156, 4 },
			pads = { { -150, -366, 3 } },
			nodes = { common = 8, uncommon = 7, special = 1, outland = 3 },
		},
		{
			id = "giant_mushrooms",
			name = "Giant Mushrooms",
			from = 270,
			to = 360,
			shift = { 350, -350 },
			landmark = { GIANT.x, GIANT.z, GIANT.y, 15 },
			spot = { 208, -376, 6 },
			pads = { { 384, -114, 4 } },
			nodes = { common = 8, uncommon = 7, special = 2, outland = 3 },
		},
	},
}
