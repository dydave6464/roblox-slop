-- What stands in the four regions of the Crystal Planet: Geode Canyon, Singing Forest, Mirror Lake and Old
-- Mine. The ground itself (canyon, lake, hill, the hollow geode, the tunnel) is in shared/OutlandsCrystal.
local Shared = game:GetService("ReplicatedStorage").Shared
local Layout = require(Shared.Layout)
local OutlandsCrystal = require(Shared.OutlandsCrystal)
local Parts = require(script.Parent.WorldParts)

local RegionsCrystal = {}

local PI = math.pi
local TAU = math.pi * 2
local C = Color3.fromRGB
local M = Enum.Material
local V, part, ball, upCyl, standing, light, sparkles, tag, ring = Parts.V, Parts.part, Parts.ball, Parts.upCyl, Parts.standing, Parts.light, Parts.sparkles, Parts.tag, Parts.ring

local VIOLET, CYAN, MAGENTA, BLUE = C(126, 78, 240), C(48, 196, 236), C(214, 70, 226), C(92, 112, 246)
local DEEP_VIOLET, DEEP_CYAN, DEEP_MAGENTA = C(96, 40, 220), C(16, 130, 190), C(180, 24, 160) -- Neon shows far paler
local STEEL, WOOD = C(58, 60, 76), C(104, 82, 70)

-- The ground under a point of the planet (local x, z), in the world.
local function groundAt(P, x: number, z: number): Vector3
	local wx, wz = P.center.x + x, P.center.z + z
	return Vector3.new(wx, Layout.groundHeight(P.id, wx, wz), wz)
end

---------------------------------------------------------------- Geode Canyon
local function canyon(place, P, _theme, rand, Kit)
	local parent, region = place.folder, place.region
	-- the inside of the giant geode: crystals that point to its middle
	local at = OutlandsCrystal.geode.middle
	local middle = V(P.center) + Vector3.new(at[1], at[2], at[3]) -- the hollow's middle, 26 studs wide each way
	local cores = { DEEP_VIOLET, DEEP_MAGENTA, DEEP_VIOLET }
	local tones = { { VIOLET, BLUE, DEEP_VIOLET }, { MAGENTA, VIOLET, DEEP_MAGENTA }, { BLUE, VIOLET, DEEP_VIOLET } }
	-- side: share of the group's width; h, w in studs; out: how far before the wall; full: a needle of four sides
	local THICK = {
		{ side = 0, h = 29, w = 9.5, full = true, core = true }, { side = -0.55, h = 21, w = 7.5, full = true }, { side = 0.6, h = 19, w = 7, full = true },
		{ side = -1, h = 13, w = 5.5 }, { side = 1.05, h = 14, w = 5.5 }, { side = -0.25, h = 11, w = 5, out = 4 }, { side = 0.35, h = 9, w = 4.5, out = 4.5 },
	}
	local SMALL = { { side = 0, h = 19, w = 7, full = true, core = true }, { side = -1.1, h = 13, w = 5 }, { side = 1.1, h = 11, w = 5 } }
	local HANGING = { { side = 0, h = 17, w = 7, full = true }, { side = 0, h = 13, w = 5, turn = 0.5 }, { side = 0, h = 12, w = 5, turn = -0.5 } }
	for n, group in OutlandsCrystal.geode.groups do
		local d = group.at
		local dir = Vector3.new(d[1], d[2], d[3]).Unit
		local along = Vector3.new(-d[3], 0, d[1]).Unit
		local hangs = dir.Y > 0.5
		local tone = tones[1 + n % 3]
		for k, one in if hangs then HANGING elseif group.wide > 6 then THICK else SMALL do
			-- all of a group grow the same way, up and a little into the hollow, and spread like a hand
			local grows = if hangs then -dir - Vector3.yAxis * 0.4 else Vector3.yAxis - dir * Vector3.new(0.62, 0, 0.62)
			grows = (grows + along * ((one.turn or one.side * 0.3) + rand:NextNumber(-0.05, 0.05))).Unit
			local foot = middle + dir * (30.5 - (one.out or 0)) + along * one.side * group.wide - grows * 3 -- so deep that no flat end shows
			local lean = CFrame.lookAt(Vector3.zero, grows, along).Rotation * CFrame.Angles(-PI / 2, 0, 0) * CFrame.Angles(0, k * 0.8, 0)
			Kit.spike(parent, foot, lean, one.h + 3 + rand:NextNumber(-1.5, 1.5), one.w, tone[if k % 2 == 1 then 1 else 2], { fine = one.full, core = if one.core then tone[3] else nil })
		end
	end
	-- its heart: the brightest crystal, out of the ground
	local ground = middle + Vector3.new(-7, -24, -7)
	local heart = Kit.spike(parent, ground, CFrame.Angles(0.1, 0.4, 0.06), 15, 5.5, MAGENTA, { fine = true, core = C(200, 40, 190) })
	Kit.spike(parent, ground, CFrame.Angles(0, 1.2, 0.55), 9, 4, VIOLET)
	light(heart, C(220, 120, 255), 1.8, 46)
	sparkles(heart, C(230, 170, 255), 14, 5, 4, 0.5)
	-- and what broke out of its top: seen from the landing pad
	local crown = middle + Vector3.new(-6, 24, -6)
	for i, c in { { 0, 0, 62, 11, 0.04, VIOLET }, { 9, 3, 44, 8, 0.32, MAGENTA }, { -8, 5, 38, 7.5, -0.36, CYAN }, { 2, -9, 34, 7, 0.28, BLUE } } do
		local lean = CFrame.Angles(0, i * 1.9, 0) * CFrame.Angles(c[5], 0, 0)
		Kit.crystal(parent, crown + Vector3.new(c[1], -4, c[2]), lean, c[3], c[4], c[6], { fine = true, core = if i <= 3 then cores[i] else nil })
	end
	-- crystals that burst out of the split rocks along the walls (the rocks are stamps of the ground)
	for i, at in { { -233, -221 }, { -318, -214 }, { -340, -186 }, { -203, -214 } } do
		local foot = groundAt(P, at[1], at[2]) - Vector3.new(0, 1, 0)
		local color, core = if i % 2 == 0 then CYAN else MAGENTA, if i % 2 == 0 then DEEP_CYAN else DEEP_MAGENTA
		for k = -1, 1 do
			local lean = CFrame.Angles(0, i * 1.3, 0) * CFrame.Angles(k * 0.5, 0, 0)
			Kit.spike(parent, foot, lean, rand:NextNumber(11, 14) - 3 * math.abs(k), 4.2, color, { fine = k == 0, core = if k == 0 then core else nil })
		end
	end
	-- the geyser at the canyon's fork throws one up onto the rock, to the chest
	Kit.geyser(parent, groundAt(P, -252, -246) + Vector3.new(0, 0, 0), {
		height = 62, every = 6, color = DEEP_CYAN, rock = C(84, 78, 104), radius = 6,
		to = V(region.spot.chest) + Vector3.new(14, 0, 4),
	})
end

---------------------------------------------------------------- Singing Forest
-- A crystal tree: a dark stem that forks into glass branches, each with a pointed leaf of light.
local function tree(parent, foot: Vector3, h: number, color: Color3, core: Color3, rand, Kit, big: boolean?)
	local stem = CFrame.new(foot - Vector3.new(0, 1.5, 0)) * CFrame.Angles(rand:NextNumber(-0.07, 0.07), rand:NextNumber(0, TAU), rand:NextNumber(-0.07, 0.07))
	local w = h * 0.06
	-- a stem that tapers and runs on into the crown
	local trunk = Kit.spike(parent, stem.Position, stem.Rotation, h * 0.9, w * 1.25, C(62, 54, 92), { fine = true, material = M.Slate, t = 0, solid = true })
	local top = stem * CFrame.new(0, h * 0.5, 0)
	local n = if big then 7 elseif h > 33 then 3 else 2
	for i = 1, n do
		local out = CFrame.Angles(0, i / n * TAU + rand:NextNumber(-0.25, 0.25), 0) * CFrame.Angles(rand:NextNumber(0.45, 0.95), 0, 0)
		local start = top * CFrame.new(0, -h * 0.22 * ((i % 3) / 3), 0)
		Kit.spike(parent, start.Position, start.Rotation * out, h * rand:NextNumber(0.34, 0.5), w * 1.9, color, { fine = big, core = if big and i % 2 == 1 then core else nil })
	end
	Kit.spike(parent, (top * CFrame.new(0, -h * 0.08, 0)).Position, top.Rotation, h * 0.6, w * 2.3, color, { fine = true, core = core })
	return trunk
end

local GROVES = { -- x, z, trees
	{ 236, -268, 4 }, { 322, -232, 2 }, { 246, -340, 2 }, { 356, -262, 1 }, { 196, -272, 2 }, { 338, -168, 2 }, { 128, -330, 1 },
}
local function forest(place, P, _theme, rand, Kit)
	local parent = place.folder
	local mark = V(place.region.landmark.pos)
	tag(tree(parent, mark, 104, VIOLET, DEEP_VIOLET, rand, Kit, true), "Chime", { Pitch = 0.5 })
	-- roots of light round the giant
	for i = 0, 6 do
		local a = i / 7 * TAU
		ball(parent, CFrame.new(mark + Vector3.new(math.cos(a) * 9, 0.2, math.sin(a) * 9)) * CFrame.Angles(0, -a, 0), Vector3.new(16, 3, 3), C(62, 54, 92), M.Slate)
	end
	local kinds = { { CYAN, DEEP_CYAN }, { MAGENTA, DEEP_MAGENTA }, { VIOLET, DEEP_VIOLET } }
	for g, grove in GROVES do
		for i = 1, grove[3] do
			local a = i / grove[3] * TAU + g
			local d = rand:NextNumber(9, 20)
			local x, z = grove[1] + math.cos(a) * d, grove[2] + math.sin(a) * d
			if Layout.isClear(P.id, P.center.x + x, P.center.z + z, 1.5) then
				local kind = kinds[1 + (g + i) % 3]
				tag(tree(parent, groundAt(P, x, z), rand:NextNumber(22, 44), kind[1], kind[2], rand, Kit), "Chime", { Pitch = 0.8 + 0.15 * ((g * 3 + i) % 6) })
			end
		end
	end
end

---------------------------------------------------------------- Mirror Lake
local function lake(place, P, _theme, rand, Kit)
	local parent = place.folder
	local middle = V(place.region.landmark.pos)
	-- shards that hang over the water, the tallest over its middle; Movers lets them rise and sink
	local shards = { { 0, 34, 0, 58, 13, VIOLET, DEEP_VIOLET }, { 20, 26, 12, 34, 8, CYAN, DEEP_CYAN }, { -22, 30, 8, 38, 9, BLUE, DEEP_VIOLET }, { 6, 24, -24, 30, 7.5, MAGENTA, DEEP_MAGENTA }, { -12, 20, -18, 20, 5.5, CYAN, DEEP_CYAN }, { 30, 18, -10, 18, 5, VIOLET, DEEP_VIOLET }, { -34, 17, -8, 16, 4.6, MAGENTA, DEEP_MAGENTA } }
	for i, s in shards do
		local model = Instance.new("Model")
		model.Name = "Shard"
		local at = middle + Vector3.new(s[1], s[2], s[3])
		local lean = CFrame.Angles(rand:NextNumber(-0.14, 0.14), i, rand:NextNumber(-0.14, 0.14))
		local body = Kit.crystal(model, at, lean, s[4], s[5], s[6], { core = s[7], deco = true, fine = true })
		Kit.crystal(model, at, lean * CFrame.Angles(PI, 0, 0), s[4] * 0.45, s[5], s[6], { deco = true, fine = true }) -- the point below
		model.PrimaryPart = body
		model.Parent = parent
		Kit.floater(model, 2.2, 7 + i)
		if i == 1 then
			light(body, C(150, 130, 255), 2, 60)
		end
	end
	-- needles round the shore
	for i = 1, 7 do
		local a = i / 7 * TAU + 0.3
		local d = rand:NextNumber(80, 92)
		local x, z = 286 + math.cos(a) * d, 262 + math.sin(a) * d
		if Layout.isClear(P.id, P.center.x + x, P.center.z + z, 2) and P.relief.inside(x, z) > 16 then
			local foot = groundAt(P, x, z) - Vector3.new(0, 1.5, 0)
			for k = 0, 2 do
				local lean = CFrame.Angles(0, a * 3 + k * 2.1, 0) * CFrame.Angles(0.12 + k * 0.2, 0, 0)
				Kit.spike(parent, foot, lean, rand:NextNumber(15, 28) / (1 + k * 0.5), 5 - k * 0.8, if i % 2 == 0 then CYAN else BLUE, { fine = k == 0, core = if k == 0 then DEEP_CYAN else nil })
			end
		end
	end
end

---------------------------------------------------------------- Old Mine
local function lamp(parent, at: Vector3, bright: boolean)
	local glass = ball(parent, CFrame.new(at), Vector3.new(1.5, 1.5, 1.5), C(190, 86, 14), M.Neon, { deco = true, name = "Lamp" })
	if bright then
		light(glass, C(255, 170, 80), 0.8, 30)
	end
end

-- A strut between two points.
local function beam(parent, a: Vector3, b: Vector3, thick: number, color: Color3, material, o)
	return part(parent, CFrame.lookAt((a + b) / 2, b), Vector3.new(thick, thick, (b - a).Magnitude + thick * 0.5), color, material, o)
end

local RAILS = { { -196, 189 }, { -222, 206 }, { -238, 221 }, { -254, 236 }, { -272, 251 } }
local function mine(place, P, _theme, _rand, Kit)
	local parent = place.folder
	local yard = V(place.region.landmark.pos)
	local base = CFrame.new(P.center.x - 292, yard.Y, P.center.z + 270) -- over the shaft
	local hall = P.groundY
	-- the winding tower: four legs, two platforms, a wheel; seen from the landing pad
	local function corner(i, y, spread)
		local a = i / 4 * TAU + PI / 4
		return (base * CFrame.new(math.cos(a) * spread, y, math.sin(a) * spread)).Position
	end
	for i = 0, 3 do
		beam(parent, corner(i, -1, 16.5), corner(i, 46, 6), 1.8, STEEL, M.CorrodedMetal)
		for k = 0, 2 do
			local low, high = k * 14 + 8, k * 14 + 20
			local w0, w1 = 16.5 - 10.5 * low / 46, 16.5 - 10.5 * high / 46
			beam(parent, corner(i, low, w0), corner(i + 1, high, w1), 0.7, STEEL, M.CorrodedMetal, { deco = true })
			beam(parent, corner(i, high, w1), corner(i + 1, high, w1), 0.9, STEEL, M.CorrodedMetal, { deco = true })
		end
	end
	part(parent, base * CFrame.new(0, 46.5, 0), Vector3.new(11, 1, 11), WOOD, M.WoodPlanks)
	local wheel = base * CFrame.new(0, 53, 0)
	Parts.arc(parent, wheel, 6.4, 0, TAU, 14, Vector3.new(3, 0.8, 1.2), C(120, 82, 54), M.CorrodedMetal, { deco = true })
	for i = 0, 2 do
		part(parent, wheel * CFrame.Angles(0, 0, i * PI / 3), Vector3.new(12.4, 0.5, 0.6), STEEL, M.Metal, { deco = true })
	end
	for _, s in { -1, 1 } do
		beam(parent, (base * CFrame.new(-4.5, 47, s * 1.6)).Position, (base * CFrame.new(0, 53, s * 1.6)).Position, 0.9, STEEL, M.Metal, { deco = true })
		beam(parent, (base * CFrame.new(4.5, 47, s * 1.6)).Position, (base * CFrame.new(0, 53, s * 1.6)).Position, 0.9, STEEL, M.Metal, { deco = true })
	end
	local beacon = ball(parent, base * CFrame.new(0, 61, 0), Vector3.new(3, 3, 3), C(235, 120, 30), M.Neon, { deco = true })
	light(beacon, C(255, 170, 80), 2.5, 60)
	-- the lift in the shaft
	local cage = Instance.new("Model")
	cage.Name = "Cage"
	local low = Vector3.new(base.X, hall + 0.4, base.Z)
	local floor = upCyl(cage, CFrame.new(low), 0.8, 13.6, C(84, 80, 96), M.DiamondPlate, { name = "Floor" })
	ring(cage, CFrame.new(low + Vector3.new(0, 0.45, 0)), 6.3, 14, 2.9, 0.12, 0.4, C(235, 140, 40), M.Neon, { deco = true })
	for i = 0, 3 do
		local a = i / 4 * TAU
		upCyl(cage, CFrame.new(low + Vector3.new(math.cos(a) * 6.3, 4, math.sin(a) * 6.3)), 7, 0.35, STEEL, M.Metal, { deco = true })
	end
	upCyl(cage, CFrame.new(low + Vector3.new(0, 7.7, 0)), 0.5, 13.4, C(84, 80, 96), M.DiamondPlate, { deco = true, name = "Roof" })
	cage.PrimaryPart = floor
	cage.Parent = parent
	Kit.lift(cage, yard.Y - hall, { travel = 7, rest = 4 })
	-- rails into the hill, a cart, props and lamps in the tunnel
	for i = 1, #RAILS - 1 do
		local a, b = RAILS[i], RAILS[i + 1]
		local from, to = Vector3.new(P.center.x + a[1], hall + 0.25, P.center.z + a[2]), Vector3.new(P.center.x + b[1], hall + 0.25, P.center.z + b[2])
		local cf, long = CFrame.lookAt(from, to), (to - from).Magnitude
		for _, s in { -1, 1 } do
			part(parent, cf * CFrame.new(s * 2, 0.3, -long / 2), Vector3.new(0.4, 0.4, long + 0.4), C(128, 122, 130), M.Metal, { deco = true })
		end
		for k = 0, math.floor(long / 7) do
			part(parent, cf * CFrame.new(0, 0, -k * 7), Vector3.new(6, 0.3, 1.3), WOOD, M.WoodPlanks, { deco = true })
		end
		if i >= 2 then
			for _, s in { -1, 1 } do
				part(parent, cf * CFrame.new(s * 6.7, 5, 0), Vector3.new(1.1, 10, 1.1), WOOD, M.Wood)
			end
			part(parent, cf * CFrame.new(0, 10.4, 0), Vector3.new(15.2, 1.2, 1.3), WOOD, M.Wood, { deco = true })
			lamp(parent, (cf * CFrame.new(0, 9, 0)).Position, i % 2 == 0)
		end
	end
	lamp(parent, Vector3.new(P.center.x - 276, hall + 14, P.center.z + 254), true)
	lamp(parent, Vector3.new(P.center.x - 304, hall + 13, P.center.z + 256), true)
end

local BUILD = { geode_canyon = canyon, singing_forest = forest, mirror_lake = lake, old_mine = mine }

-- places: all four regions, or one alone.
function RegionsCrystal.build(places, P, theme, rand, Kit)
	for _, region in OutlandsCrystal.regions do -- in this order, or `rand` gives something else on every server
		if places[region.id] then
			BUILD[region.id](places[region.id], P, theme, rand, Kit)
		end
	end
end

---------------------------------------------------------------- the wilds
-- Tones of the land's crystals: glass, the paler glass of the small ones, the light inside.
local TONES = {
	blue = { C(58, 92, 236), CYAN, C(14, 40, 170) },
	cyan = { CYAN, BLUE, DEEP_CYAN },
	violet = { VIOLET, BLUE, DEEP_VIOLET },
	magenta = { MAGENTA, VIOLET, DEEP_MAGENTA },
}

-- A rotation whose Y points along `dir`, turned round it by `turn`.
local function grown(dir: Vector3, turn: number): CFrame
	local up = dir.Unit
	local side = up:Cross(if math.abs(up.Y) > 0.98 then Vector3.zAxis else Vector3.yAxis).Unit
	return CFrame.fromMatrix(Vector3.zero, side, up) * CFrame.Angles(0, turn, 0)
end

-- A giant crystal: from a narrow root it widens to a third of its height and runs into one long point; its section is a
-- flat diamond. 8 parts, 12 with a light inside.
local function blade(parent, foot: Vector3, dir: Vector3, turn: number, h: number, w: number, tone, core: boolean?)
	local wide = CFrame.new(foot) * grown(dir, turn) * CFrame.new(0, h * 0.3, 0)
	local first = nil
	local function half(cf: CFrame, high: number, x: number, z: number, color: Color3, material, clear: number)
		for i = 0, 3 do
			local a, b = if i % 2 == 0 then x else z, if i % 2 == 0 then z else x
			local side = part(parent, cf * CFrame.Angles(0, i * PI / 2, 0) * CFrame.new(-a / 4, high / 2, b / 4), Vector3.new(a / 2, high, b / 2), color, material, {
				class = "CornerWedgePart", t = clear, refl = if material == M.Glass then 0.1 else nil, deco = material ~= M.Glass, shadow = false,
			})
			first = first or side
		end
	end
	half(wide, h * 0.7, w, w * 0.62, tone[1], M.Glass, 0.16)
	half(wide * CFrame.Angles(PI, 0, 0), h * 0.3, w, w * 0.62, tone[1], M.Glass, 0.16)
	if core then
		half(wide * CFrame.new(0, -h * 0.1, 0), h * 0.66, w * 0.5, w * 0.3, tone[3], M.Neon, 0)
	end
	return first
end

-- One large crystal and two small ones that lean away from it.
local function cluster(parent, foot: Vector3, dir: Vector3, h: number, w: number, tone, rand, Kit)
	local turn = rand:NextNumber(0, TAU)
	local first = blade(parent, foot - dir.Unit * h * 0.1, dir, turn, h * 1.1, w, tone, true)
	for i, share in { 0.52, 0.36 } do
		local a = turn + i * 2.4
		local out = Vector3.new(math.cos(a), 0, math.sin(a))
		Kit.spike(parent, foot + out * w * 0.5 - Vector3.new(0, h * 0.06, 0), grown((dir.Unit + out * 0.42).Unit, a), h * share, w * 0.62, tone[2], { fine = i == 1, solid = true })
	end
	return first
end

-- Is a place of a sight at least `room` studs from all its minerals?
local function roomy(sight, at: Vector3, room: number): boolean
	for _, list in sight.nodes do
		for _, p in list do
			if (p.x - at.X) ^ 2 + (p.z - at.Z) ^ 2 < room ^ 2 then
				return false
			end
		end
	end
	return true
end

RegionsCrystal.SIGHTS = {}
local SIGHTS = RegionsCrystal.SIGHTS

-- The floor of the rift shines like a crack down to the planet's heart, crystals grow from it, and two giants lean
-- toward each other over it: a gate to fly through.
function SIGHTS.rift_gate(place, P, _theme, rand, Kit)
	local parent, sight = place.folder, place.sight
	local points = {}
	for i = 1, #OutlandsCrystal.rift - 1 do
		local a, b = OutlandsCrystal.rift[i], OutlandsCrystal.rift[i + 1]
		local steps = math.round(math.sqrt((b[1] - a[1]) ^ 2 + (b[2] - a[2]) ^ 2) / 34)
		for k = 0, steps - 1 do
			local t = k / steps
			table.insert(points, groundAt(P, a[1] + (b[1] - a[1]) * t + rand:NextNumber(-9, 9), a[2] + (b[2] - a[2]) * t + rand:NextNumber(-9, 9)))
		end
	end
	for i = 1, #points - 1 do
		local a, b = points[i], points[i + 1]
		local thin = math.sin(i / #points * PI) -- narrow at both ends
		local wide = (3 + 7 * thin) * rand:NextNumber(0.7, 1.2)
		ball(parent, CFrame.lookAt((a + b) / 2, b), Vector3.new(wide, 2.4, (b - a).Magnitude * 1.5), DEEP_MAGENTA, M.Neon, { deco = true, name = "Glow" })
		if i % 4 == 2 then
			local side = if i % 8 == 2 then 1 else -1
			local out = CFrame.lookAt(a, b).RightVector * side
			local foot = groundAt(P, a.X - P.center.x + out.X * 19, a.Z - P.center.z + out.Z * 19)
			local high, low = rand:NextNumber(26, 44), rand:NextNumber(15, 22)
			if roomy(sight, foot - out * 8, 20) then
				Kit.spike(parent, foot - Vector3.new(0, 3, 0), grown(Vector3.yAxis - out * 0.55, i), high, 7, TONES.blue[1], { fine = true, solid = true })
				Kit.spike(parent, foot - Vector3.new(0, 3, 0), grown(Vector3.yAxis - out * 1.1, i + 1), low, 5, MAGENTA)
			end
		end
	end
	local x, z = sight.pos.x - P.center.x, sight.pos.z - P.center.z
	for _, side in { -1, 1 } do
		local foot = groundAt(P, x + side * 70, z + side * 4)
		local lean = Vector3.new(-side * 0.5, 1, side * 0.06)
		cluster(parent, foot, lean, if side > 0 then 158 else 132, 27, TONES.blue, rand, Kit)
		local small = groundAt(P, x + side * 76, z - side * 44)
		blade(parent, small - Vector3.new(0, 8, 0), Vector3.new(-side * 0.25, 1, -side * 0.3), side, 62, 12, TONES.cyan)
	end
	local glow = Parts.anchor(parent, CFrame.new(V(sight.pos) + Vector3.new(0, 12, 0)), nil, "Glow")
	light(glow, C(235, 90, 230), 2, 60)
	sparkles(glow, C(240, 140, 255), 10, 9, 5, 0.8)
end

-- Seven crystals that climb out of the water in a spiral.
function SIGHTS.blue_pools(place, P, _theme, rand, Kit)
	local parent, sight = place.folder, place.sight
	local x, z = sight.pos.x - P.center.x, sight.pos.z - P.center.z
	for i = 1, 7 do
		local a, d = i * 0.86, 68 - i * 8.6
		local h = 14 + 1.9 * i * i
		local out = Vector3.new(math.cos(a), 0, math.sin(a))
		local foot = groundAt(P, x + out.X * d, z + out.Z * d) - Vector3.new(0, 5, 0)
		local dir = Vector3.yAxis + out * 0.22 + Vector3.new(-out.Z, 0, out.X) * 0.12
		if i == 7 then
			light(cluster(parent, foot, dir, h, 19, TONES.cyan, rand, Kit), CYAN, 1.8, 60)
		else
			blade(parent, foot, dir, a, h, 5 + i * 1.7, if i % 3 == 0 then TONES.blue else TONES.cyan, i >= 5)
		end
	end
end

-- Giants that all lean the same way, as if a storm had frozen them.
function SIGHTS.leaning_shards(place, P, _theme, rand, Kit)
	local parent, sight = place.folder, place.sight
	local wind = Vector3.new(0.78, 1, -0.12)
	local highs, wides = { 146, 104, 88 }, { 27, 19, 16 }
	for i, flat in sight.flats do
		local first = cluster(parent, V(flat.pos), wind + Vector3.new(rand:NextNumber(-0.05, 0.05), 0, rand:NextNumber(-0.05, 0.05)), highs[i], wides[i], TONES.violet, rand, Kit)
		if i == 1 then
			light(first, C(150, 100, 255), 1.8, 60)
		end
	end
	local x, z = sight.pos.x - P.center.x, sight.pos.z - P.center.z
	for i, at in { { -30, -46 }, { 34, 38 }, { 78, 12 }, { -84, -22 } } do
		blade(parent, groundAt(P, x + at[1], z + at[2]) - Vector3.new(0, 5, 0), wind, i, rand:NextNumber(34, 52), 9, if i % 2 == 0 then TONES.blue else TONES.violet)
	end
end

-- The greatest crystal of all has fallen over the steps: its broken root, and the rest of it with its splinters.
function SIGHTS.fallen_giant(place, P, _theme, rand, Kit)
	local parent, sight = place.folder, place.sight
	local root = V(sight.flats[1].pos)
	for i = 0, 5 do -- a crown of jagged edges
		local a = i / 6 * TAU
		local out = Vector3.new(math.cos(a), 0, math.sin(a))
		Kit.spike(parent, root + out * 9 - Vector3.new(0, 6, 0), grown(Vector3.yAxis + out * 0.16, a), 30 + 26 * ((i * 5) % 6) / 6 + rand:NextNumber(0, 6), 15, if i % 2 == 0 then VIOLET else BLUE, { fine = true, solid = true, core = if i % 3 == 0 then DEEP_VIOLET else nil })
	end
	light(ball(parent, CFrame.new(root + Vector3.new(0, 14, 0)), Vector3.new(9, 16, 9), DEEP_VIOLET, M.Neon, { deco = true }), C(150, 100, 255), 1.8, 50)
	local x, z = sight.pos.x - P.center.x, sight.pos.z - P.center.z
	local from, to = groundAt(P, x + 46, z - 16), groundAt(P, x + 145, z - 115)
	local dir = (to - from).Unit
	blade(parent, from + Vector3.new(0, 9, 0), dir, 0.5, 148, 36, TONES.violet, true)
	for i = 1, 6 do -- splinters along it
		local t = i / 7
		local side = if i % 2 == 0 then 1 else -1
		local at = from:Lerp(to, t) + Vector3.new(-dir.Z, 0, dir.X) * side * (26 + 9 * (i % 3))
		local foot = groundAt(P, at.X - P.center.x, at.Z - P.center.z)
		Kit.spike(parent, foot - Vector3.new(0, 3, 0), grown(Vector3.new(-dir.Z * side, 1.1, dir.X * side) + dir * 0.4, i), rand:NextNumber(14, 30), 6, if i % 3 == 0 then BLUE else VIOLET, { fine = i % 2 == 0, solid = true })
	end
end

-- The crystals in a broken geode: thick groups that grow from its lower wall up and toward the opening.
local function fill(parent, P, geode, tones, groups: number, rand, Kit)
	local middle = V(P.center) + Vector3.new(geode[1], geode[2], geode[3])
	local r = geode[4]
	local open = Vector3.new(geode[5], geode[6], geode[7]).Unit
	local across = open:Cross(Vector3.yAxis).Unit
	local up = across:Cross(open).Unit
	local first = nil
	for i = 1, groups do
		-- along the wall from one side behind to the other; every second one lower
		local a = (i - 0.5) / groups * PI * 1.24 - PI * 0.62
		local wall = (-open * math.cos(a) + across * math.sin(a) - up * (if i % 2 == 0 then 0.75 else 0.28)).Unit
		local dir = (Vector3.yAxis * 0.5 - wall + open * 0.35).Unit
		local foot = middle + wall * r * 0.84
		local tone = tones[1 + i % #tones]
		local h = r * (if i % 2 == 0 then 1 else 0.74) * rand:NextNumber(0.9, 1.1)
		local big = Kit.spike(parent, foot, grown(dir, i), h, h * 0.27, tone[1], { fine = true, core = tone[3], solid = r > 30 }) -- in the small ones there is no room to walk round them
		first = first or big
		for _, side in { -1, 1 } do
			local along = wall:Cross(open).Unit * side
			Kit.spike(parent, foot + along * h * 0.16, grown((dir + along * 0.42).Unit, i + side), h * rand:NextNumber(0.42, 0.62), h * 0.17, tone[2], { fine = r > 30 })
		end
	end
	return first, middle, open
end

function SIGHTS.geode_field(place, P, _theme, rand, Kit)
	local shells = OutlandsCrystal.shells
	light((fill(place.folder, P, shells[1], { TONES.magenta, TONES.violet }, 5, rand, Kit)), C(220, 110, 255), 1.8, 46)
	fill(place.folder, P, shells[2], { TONES.cyan }, 3, rand, Kit)
	fill(place.folder, P, shells[3], { TONES.violet }, 3, rand, Kit)
end

-- Half of an enormous geode, open toward the path: one flies into it.
function SIGHTS.great_shell(place, P, _theme, rand, Kit)
	local parent = place.folder
	local _, middle, open = fill(parent, P, OutlandsCrystal.shells[4], { TONES.cyan, TONES.violet, TONES.magenta }, 7, rand, Kit)
	-- its heart
	local foot = middle - open * 14 - Vector3.new(0, 44, 0)
	local heart = blade(parent, foot, Vector3.yAxis + open * 0.25, 0.4, 62, 13, TONES.magenta, true)
	light(heart, C(225, 110, 255), 2, 60)
	sparkles(heart, C(240, 170, 255), 12, 7, 5, 0.7)
end

-- A crown on the high ridge, seen from the whole north and east.
function SIGHTS.ridge_crown(place, P, _theme, rand, Kit)
	local parent, sight = place.folder, place.sight
	local along = (V(sight.flats[3].pos) - V(sight.flats[2].pos)) * Vector3.new(1, 0, 1)
	along = along.Unit
	for i, h in { 58, 92, 150, 104, 66 } do
		local off = i - 3
		local at = V(sight.pos) + along * off * 15
		local foot = groundAt(P, at.X - P.center.x, at.Z - P.center.z)
		local first = blade(parent, foot - Vector3.new(0, 10, 0), Vector3.yAxis + along * off * 0.26, 0.5, h, 9 + h * 0.1, if off == 0 then TONES.cyan else TONES.blue, i ~= 1)
		if off == 0 then
			light(first, CYAN, 1.8, 60)
		end
	end
	for i, flat in { sight.flats[2], sight.flats[3] } do
		cluster(parent, V(flat.pos), Vector3.yAxis + along * (i * 2 - 3) * 0.5, 54, 11, TONES.violet, rand, Kit)
	end
end

-- A fan of blades beside the path, like the open hand of the land.
function SIGHTS.blade_gate(place, P, _theme, rand, Kit)
	local parent, sight = place.folder, place.sight
	local foot = V(sight.flats[1].pos) - Vector3.new(0, 9, 0)
	-- it stands across the way out from the planet's middle
	local out = (V(sight.pos) - V(P.center)) * Vector3.new(1, 0, 1)
	local along = Vector3.new(-out.Z, 0, out.X).Unit
	for i = -3, 3 do
		local a = i * 0.36
		local dir = Vector3.yAxis * math.cos(a) + along * math.sin(a)
		local first = blade(parent, foot + along * i * 4, dir, 0, 112 - 15 * math.abs(i) + (i % 2) * 8, 15 - math.abs(i), if i % 2 == 0 then TONES.violet else TONES.blue, i % 2 == 0)
		if i == 0 then
			light(first, C(110, 120, 255), 1.8, 56)
		end
	end
	for i = 1, 4 do
		local at = foot + along * (i - 2.5) * 34 + out.Unit * (if i % 2 == 0 then 24 else -26)
		local ground = groundAt(P, at.X - P.center.x, at.Z - P.center.z)
		local high = rand:NextNumber(16, 28)
		if roomy(sight, ground, 16) then
			Kit.spike(parent, ground - Vector3.new(0, 3, 0), grown(Vector3.yAxis + along * (i - 2.5) * 0.3, i), high, 6, CYAN, { fine = true, solid = true })
		end
	end
end

return RegionsCrystal
