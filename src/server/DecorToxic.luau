-- What stands on the Toxic Planet: the swamp the mining field lies in, glowing pools, giant mushrooms with torn caps and
-- one far above the others, dead trees on their roots, fog and spores. Most is drawn here and melted by ShapeKit.
local Shared = game:GetService("ReplicatedStorage").Shared
local Assets = require(Shared.Assets)
local Layout = require(Shared.Layout)
local HeartShapes = require(script.Parent.HeartShapes)
local Parts = require(script.Parent.WorldParts)
local ShapeKit = require(script.Parent.ShapeKit)

local DecorToxic = {}

local PI = math.pi
local TAU = math.pi * 2
local C = Color3.fromRGB
local M = Enum.Material
local V3, UP = Vector3.new, Vector3.yAxis
local V, upCyl, light, sparkles, anchor, tag = Parts.V, Parts.upCyl, Parts.light, Parts.sparkles, Parts.anchor, Parts.tag
local body, blade, claw, lean, round = ShapeKit.body, ShapeKit.blade, ShapeKit.claw, ShapeKit.lean, ShapeKit.round

-- Neon burns out to white when it is light: these are deep.
local ACID, VIOLET = C(80, 190, 10), C(140, 40, 215)

---------------------------------------------------------------- the shapes
local STEM, STEM2, WOOD, WOOD2 = C(112, 108, 86), C(86, 82, 70), C(58, 48, 48), C(40, 33, 36)
local HIDES = { { C(84, 34, 104), C(124, 56, 146) }, { C(108, 32, 72), C(150, 58, 96) }, { C(78, 78, 26), C(120, 118, 46) } } -- dark, light

--[[ A torn cap, whose rim hangs in teeth: a crown of pointed plates that fall outward from `at`, `reach` studs long, and a
shorter, lighter one on it. Under it the gills, narrow blades that shine. `fall`: how far a plate falls for one stud out. ]]
local function cap(hide, gills, at: Vector3, reach: number, fall: number, count: number, tones, glow: Color3, turn: number)
	for i = 0, count - 1 do
		local a = turn + i / count * TAU
		local out = V3(math.cos(a), 0, math.sin(a))
		local long, wide = reach * (0.92 + i % 3 * 0.09), reach * 6.4 / count
		local falls = fall + i % 2 * 0.12
		blade(hide, at - out * reach * 0.12, out - UP * falls, long, wide, reach * 0.17, tones[1 + i % 2], 0, 0.62)
		blade(hide, at + out * long * 0.66 - UP * long * falls * 0.62, out * 0.35 - UP, reach * 0.42, reach * 0.17, reach * 0.12, tones[1], a, 0.25)
		if gills then
			blade(gills, at - UP * reach * 0.2 + out * reach * 0.08, out - UP * (falls - 0.04), reach * 0.66, reach * 0.035, reach * 0.13, glow, 0, 0.5)
		end
	end
	for i = 0, count // 2 do
		local a = turn + 0.4 + i / (count // 2 + 1) * TAU
		local out = V3(math.cos(a), 0, math.sin(a))
		blade(hide, at + UP * reach * 0.07 - out * reach * 0.1, out - UP * fall * 0.7, reach * 0.62, reach * 0.42, reach * 0.12, tones[2], 0, 0.55)
	end
	blade(hide, at - UP * reach * 0.12, UP, reach * 0.42, reach * 0.5, reach * 0.46, tones[2], turn, 0.35)
end

local HIGH = 30 -- studs: the height of a mushroom as drawn
local function mushroom(tone: number, glow: Color3, from: number, to: number, reach: number, turn: number)
	return function()
		local stem = body(M.Slate, { solid = "exact" })
		local hide, gills = body(M.SmoothPlastic, { refl = 0.04, solid = "exact", name = "Cap" }), body(M.Neon, { glow = true, name = "Gills" })
		local top, way = claw(stem, V3(0, -2.5, 0), turn, from, to, HIGH + 1, 3.8, STEM, 5, STEM2)
		for i = 0, 3 do -- roots that clutch the ground
			local a = turn + 0.5 + i * TAU / 4
			claw(stem, round(a, 0.8, 2.6), a, 1.1, 2.7, 9, 2.2, if i % 2 == 0 then STEM2 else STEM, 3)
		end
		cap(hide, gills, top + way * 7, reach, 0.34, 9, HIDES[tone], glow, turn)
		return { stem, hide, gills }
	end
end
local MUSHROOMS = {
	mushroom(1, ACID, 0.28, -0.2, 10.5, 0),
	mushroom(2, VIOLET, -0.24, 0.24, 9.5, 1.1),
	mushroom(3, ACID, 0.12, 0.3, 11, 2.3),
}

-- A dead tree on its roots, its boughs broken into hooks
local function tree()
	local b = body(M.Wood, { solid = "exact" })
	local knot = V3(0, 3.4, 0)
	claw(b, knot, 0.3, 0.05, 0.42, 21, 3.6, WOOD, 5, WOOD2)
	for i, one in { { 0.4, 0.5, 1.5, 11, 1.9, 7 }, { 2.9, 0.7, 0.1, 13, 2, 9.5 }, { 4.6, 0.9, 1.7, 8, 1.5, 13 } } do
		claw(b, V3(math.cos(0.3) * one[6] * 0.1, knot.Y + one[6], math.sin(0.3) * one[6] * 0.1), one[1], one[2], one[3], one[4], one[5], if i % 2 == 0 then WOOD else WOOD2, 4, WOOD2)
	end
	for i = 0, 4 do
		local a = i / 5 * TAU
		claw(b, knot + UP * 1.2, a, 1, 2.8, 12.5, 2.1, if i % 2 == 0 then WOOD2 else WOOD, 4)
	end
	return { b }
end

-- Reeds as blades, and a leaf that lies on the water, split, with thorns at its rim
local function reeds()
	local b = body(M.Grass, { solid = "none" })
	for i = 0, 6 do
		local a = i * 2.4
		blade(b, round(a, 0.3 + i * 0.22, -0.6), lean(a, 0.12 + i * 0.05), 10.5 - i % 4 * 1.7, 0.75, 0.3, if i % 2 == 0 then C(92, 100, 44) else C(62, 74, 34), i, 0.3)
	end
	return { b }
end
local function leaf()
	local b = body(M.Grass, { solid = "none" })
	for i = 0, 6 do
		local a = 0.45 + i * 0.9
		local out = V3(math.cos(a), 0, math.sin(a))
		blade(b, V3(0, 0.1, 0), out, 3.1, 2.9, 0.16, if i % 2 == 0 then C(48, 92, 38) else C(66, 112, 44), 0, 0.7)
		blade(b, out * 2.3 + UP * 0.1, out * 0.6 + UP, 0.9, 0.5, 0.3, C(104, 60, 96), a, 0.2)
	end
	return { b }
end

-- The rim of a pool 12 studs in radius: mud that has run together, hooks out of it and blisters
local POOL = 12
local function rim()
	local b = body(M.Mud, { solid = "none" })
	for i = 1, 15 do
		local a = i / 15 * TAU
		ShapeKit.add(b, "Part", CFrame.new(round(a, POOL + 0.7, 0)) * CFrame.Angles(0, -a, 0) * CFrame.Angles(0.2 * (i % 3 - 1), 0, -0.25), V3(3, 1.2, 5.6), if i % 2 == 0 then C(46, 42, 46) else C(34, 31, 36))
		if i % 3 == 0 then
			claw(b, round(a, POOL + 1.2, -0.6), a, 0.5, -0.9, 4.4 + i % 2 * 1.4, 1.2, C(58, 62, 34), 4, C(120, 150, 40))
		end
	end
	for i = 1, 5 do
		ShapeKit.ball(b, round(i * 2.4, 4 + i * 1.6, 0.3), 1.2 + i % 3 * 0.5, C(104, 170, 40))
	end
	return { b }
end

--[[ The great mushroom: a stem that leans one way and back, veins of acid in it, shelves on which one can land, and a cap
as wide as a house is long, torn at its rim, with threads that hang from it. ]]
local function great()
	local stem, veins = body(M.Slate, { solid = "exact" }), body(M.Neon, { glow = true })
	local hide, gills = body(M.SmoothPlastic, { refl = 0.04, solid = "exact", name = "Cap" }), body(M.Neon, { glow = true, name = "Gills" })
	local top, way = claw(stem, V3(-3, -6, 0), 0.2, 0.24, -0.2, 88, 17, STEM, 6, STEM2)
	for i = 0, 2 do
		claw(veins, V3(-3, 0, 0) + round(0.9 + i * 2.1, 7.4, 0), 0.2, 0.24, -0.16, 60 - i * 10, 3.2, ACID, 6)
	end
	for i = 0, 6 do
		local a = i / 7 * TAU
		claw(stem, round(a, 3, 8), a, 1, 2.35, 27 + i % 3 * 3, 7.5, if i % 2 == 0 then STEM2 else STEM, 4)
	end
	for i = 0, 2 do -- the shelves
		local a, y = 0.8 + i * 2.1, 13 + i * 12
		local at = V3(-3 + y * 0.12, y, 0) + round(a, 5, 0)
		for k = -2, 2 do
			local out = V3(math.cos(a + k * 0.5), 0, math.sin(a + k * 0.5))
			blade(stem, at, out - UP * 0.05, 14 - math.abs(k) * 1.4, 9, 1.8, HIDES[1 + i % 2][1 + math.abs(k) % 2], 0, 0.6)
			blade(veins, at - UP * 1.1, out - UP * 0.06, 11 - math.abs(k) * 1.4, 1, 1.5, if i % 2 == 0 then ACID else VIOLET, 0, 0.5)
		end
	end
	local crown = top + way * 12
	cap(hide, gills, crown, 43, 0.3, 13, HIDES[1], C(96, 26, 160), 0.2)
	for i = 0, 8 do -- threads, each with a drop
		local a = 0.35 + i / 9 * TAU
		local from = crown + round(a, 30 + i % 3 * 3, -12)
		local long = 9 + i * 5 % 11
		blade(hide, from, -UP, long, 0.9, 0.9, C(96, 118, 52), a, 0.1)
		blade(gills, from - UP * (long - 4), -UP, 6, 1.9, 1.9, ACID, a, 0.7)
	end
	return { stem, hide, gills, veins }
end

DecorToxic.shapes = { mushroom = MUSHROOMS, tree = tree, reeds = reeds, leaf = leaf, rim = rim, great = great }

---------------------------------------------------------------- where they stand
-- The swamp: shallow water one wades through, with banks of mud between. Its top lies above the patches of
-- the ground (PlanetBuilder) and below the circles of a Meteor Shower (EventUi).
local WATER = { { -58, -14, 52 }, { 0, 26, 56 }, { 58, -18, 54 }, { 4, -46, 38 }, { -70, 34, 34 }, { 74, 32, 32 } } -- from the field's middle: x, z, radius
local WATER_TOP = 0.42
local function buildSwamp(parent, P, rand)
	local mid, y = V(P.field.center), P.groundY
	for i, w in WATER do
		local top = WATER_TOP + i * 0.01
		upCyl(parent, CFrame.new(mid.X + w[1], y + top - 0.2, mid.Z + w[2]), 0.4, w[3] * 2, C(46, 74, 34), M.SmoothPlastic, { refl = 0.12, deco = true, name = "Water" })
		if i % 2 == 0 then
			continue
		end
		-- scum, drifted together on one side
		local a = rand:NextNumber(0, TAU)
		local d = w[3] * 0.45
		upCyl(parent, CFrame.new(mid.X + w[1] + math.cos(a) * d, y + top + 0.04, mid.Z + w[2] + math.sin(a) * d), 0.06, w[3] * 0.7, C(84, 128, 36), M.SmoothPlastic, { deco = true, name = "Scum" })
	end
	for i = 1, 8 do
		local w = WATER[1 + i % #WATER]
		local a, d = rand:NextNumber(0, TAU), w[3] * math.sqrt(rand:NextNumber(0.05, 0.8))
		local at = CFrame.new(mid.X + w[1] + math.cos(a) * d, y + 0.5, mid.Z + w[2] + math.sin(a) * d) * CFrame.Angles(0, a * 3, 0)
		local size = rand:NextNumber(0.6, 1.1)
		if HeartShapes.offTheNodes(P, at, 3 * size, 3 * size) then
			ShapeKit.stand(parent, "leaf", leaf, at, size)
		end
	end
	for i = 1, 5 do -- along the banks, off the foot of the minerals
		local a, size = i / 5 * TAU + rand:NextNumber(-0.15, 0.15), rand:NextNumber(0.65, 1.05)
		for _, further in { 2, 6, 10, 14 } do
			local at = CFrame.new(mid.X + math.cos(a) * (P.field.rx + further), y, mid.Z + math.sin(a) * (P.field.rz + further)) * CFrame.Angles(0, a * 3, 0)
			if HeartShapes.offTheNodes(P, at, 3 * size, 3 * size) then
				ShapeKit.stand(parent, "reeds", reeds, at, size)
				break
			end
		end
	end
end

-- A pool of acid in its rim, from which bubbles rise.
local function pool(parent, ground: CFrame, radius, lit)
	local acid = upCyl(parent, ground * CFrame.new(0, 0.4, 0), 0.6, radius * 2, C(64, 160, 8), M.Neon, { deco = true, name = "Acid" })
	tag(acid, "LavaPool") -- no meteor may land in it (Events)
	if lit then
		light(acid, C(140, 255, 50), 2.5, radius * 3 + 18)
	end
	local e = sparkles(anchor(parent, ground * CFrame.new(0, 1, 0), Vector3.new(radius * 1.2, 0.5, radius * 1.2), "Bubbles"), C(160, 240, 60), 7, 4, 3, 0.9)
	e.EmissionDirection = Enum.NormalId.Top
	e.SpreadAngle = Vector2.new(8, 8)
	ShapeKit.stand(parent, "acid rim", rim, ground, radius / POOL)
end

-- A small one: a hooked stalk with something alight in its claws.
local function sprout(parent, ground: CFrame, high: number, i: number)
	ShapeKit.stand(parent, "ring pods", HeartShapes.ring.pods, ground, high / 24, { colors = { WOOD, if i % 2 == 0 then ACID else VIOLET } })
end

local function buildGreat(parent, P)
	local mark = CFrame.new(V(P.landmark.pos))
	ShapeKit.stand(parent, "great mushroom", great, mark, 1, { shadow = true })
	light(anchor(parent, mark * CFrame.new(8, 44, 0), nil, "Lamp"), C(180, 100, 255), 4, 60)
	for i = 0, 2 do -- its young round the foot
		local a = i / 3 * TAU + 0.5
		sprout(parent, mark * CFrame.new(round(a, 24 + i * 3, 0)) * CFrame.Angles(0, -a, 0), 7 + i * 2, i)
	end
	local falling = sparkles(anchor(parent, mark * CFrame.new(0, 52, 0), Vector3.new(60, 1, 60), "SporeFall"), C(200, 240, 90), 12, 4, 9, 0.8)
	falling.EmissionDirection = Enum.NormalId.Bottom
	falling.SpreadAngle = Vector2.new(20, 20)
end

-- Fog near the ground, green over the swamp and violet around it, and spores that rise through it. Few and
-- large clouds: a phone draws them too.
local FOG = { { 5, 62, 210, C(120, 170, 60) }, { -140, -60, 150, C(120, 80, 160) }, { 40, -190, 150, C(110, 160, 60) }, { 170, 40, 130, C(130, 80, 175) } }
local function buildAir(parent, P)
	for _, f in FOG do
		local box = anchor(parent, CFrame.new(P.center.x + f[1], P.groundY + 5, P.center.z + f[2]), Vector3.new(f[3], 3, f[3] * 0.7), "FogBank")
		local e = sparkles(box, f[4], 1.4, 1.5, 14, 1)
		e.Name = "Fog"
		e.Texture = Assets.textures.cloud_soft
		e.LightEmission = 0.1
		e.LightInfluence = 0.6
		e.Speed = NumberRange.new(0.6, 1.6)
		e.Rotation = NumberRange.new(0, 360)
		e.RotSpeed = NumberRange.new(-5, 5)
		e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 26), NumberSequenceKeypoint.new(1, 42) })
		e.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.3, 0.78), NumberSequenceKeypoint.new(0.7, 0.8), NumberSequenceKeypoint.new(1, 1) })
	end
	for i = 0, 3 do
		local a = i / 4 * TAU + PI / 4
		local box = anchor(parent, CFrame.new(P.center.x + math.cos(a) * 125, P.groundY + 1, P.center.z + math.sin(a) * 125), Vector3.new(170, 1, 170), "Spores")
		local e = sparkles(box, if i % 2 == 0 then C(180, 240, 80) else C(200, 130, 255), 14, 4, 8, 0.6)
		e.EmissionDirection = Enum.NormalId.Top
		e.SpreadAngle = Vector2.new(25, 25)
	end
end

function DecorToxic.build(parent, id, P, _theme, rand)
	-- what stands already is not free either
	local taken = {}
	local function free(x, z, room)
		for _, other in taken do
			if (other[1] - x) ^ 2 + (other[2] - z) ^ 2 <= (other[3] + room * 0.8) ^ 2 then
				return false
			end
		end
		return Layout.isClear(id, x, z, room)
	end
	local function scatter(count, from, edge, room, put)
		Parts.scatter(P, rand, count, from, edge, room, free, function(x, z, i)
			table.insert(taken, { x, z, room * 0.8 })
			put(x, z, i)
		end)
	end
	buildSwamp(parent, P, rand)
	local function ground(x, z)
		return CFrame.new(x, P.groundY, z) * CFrame.Angles(0, rand:NextNumber(0, TAU), 0)
	end
	scatter(5, 60, 30, 17, function(x, z, i)
		pool(parent, ground(x, z), rand:NextNumber(9, 14), i % 2 == 1)
	end)
	scatter(12, 60, 34, 14, function(x, z, i)
		local kind, h, at = 1 + i % #MUSHROOMS, rand:NextNumber(17, 42), ground(x, z)
		ShapeKit.stand(parent, `mushroom {kind}`, MUSHROOMS[kind], at, h / HIGH, { shadow = true })
		if i % 3 == 1 then
			light(anchor(parent, at * CFrame.new(0, h * 0.75, 0), nil, "Lamp"), if kind == 2 then C(190, 110, 255) else C(150, 255, 60), 2, 40)
		end
	end)
	scatter(3, 60, 20, 10, function(x, z)
		ShapeKit.stand(parent, "dead tree", tree, ground(x, z), rand:NextNumber(0.75, 1.15), { shadow = true })
	end)
	scatter(6, 40, 8, 5, function(x, z, i)
		sprout(parent, ground(x, z), rand:NextNumber(5, 9), i)
	end)
	buildGreat(parent, P)
	buildAir(parent, P)
end

return DecorToxic
