-- What stands on the Frozen Planet: the lake the mining field lies on, splinters of a broken glacier with light inside,
-- a giant war machine half buried in the snow, falling snow and an aurora overhead. What is solid and tall is drawn here
-- and melted by ShapeKit.
local Shared = game:GetService("ReplicatedStorage").Shared
local Assets = require(Shared.Assets)
local Layout = require(Shared.Layout)
local HeartShapes = require(script.Parent.HeartShapes)
local Parts = require(script.Parent.WorldParts)
local ShapeKit = require(script.Parent.ShapeKit)

local DecorFrozen = {}

local PI = math.pi
local TAU = math.pi * 2
local C = Color3.fromRGB
local M = Enum.Material
local V3, UP = Vector3.new, Vector3.yAxis
local V, upCyl, light, sparkles, anchor = Parts.V, Parts.upCyl, Parts.light, Parts.sparkles, Parts.anchor
local body, add, blade, claw, lump, lean, round = ShapeKit.body, ShapeKit.add, ShapeKit.blade, ShapeKit.claw, ShapeKit.lump, ShapeKit.lean, ShapeKit.round
local within = ShapeKit.within

local SNOW, SNOW2, ICE = C(206, 222, 238), C(170, 194, 220), C(130, 190, 228)
local DEEP, CLEAR, COLD = C(38, 98, 158), C(96, 166, 212), C(12, 116, 226) -- ice, and the light in it

---------------------------------------------------------------- ice and snow
local TALL = 40 -- studs: the height of a glacier's largest splinter as drawn
-- A glacier's splinters, with snow on their shoulders: { angle, lean, how far from the middle, height, width }
local function glacier(lit: boolean, list)
	return function()
		local ice, core = body(M.Glass, { t = 0.05, refl = 0.1, solid = "exact" }), body(M.Neon, { glow = true })
		for i, one in list do
			local a, h, w = one[1], one[4], one[5]
			local foot, dir = round(a, one[3], -h * 0.1), lean(a, one[2])
			blade(ice, foot, dir, h * 1.1, w, w * 0.6, if i % 2 == 0 then CLEAR else DEEP, a + i * 0.9, 0.15)
			blade(ice, foot, dir + V3(0.05, 0, 0.03), h * 0.8, w * 0.7, w * 0.8, if i % 2 == 0 then DEEP else CLEAR, a + i * 0.9 + 0.6, 0.2)
			if h > 16 then -- snow in the lee of it
				lump(ice, foot + dir.Unit * h * 0.2 + round(a + PI, w * 0.34, 0), V3(w * 0.7, w * 0.3, w * 0.7), SNOW, a, SNOW2)
			end
			if h > 16 then
				blade(core, foot, dir, h * 0.8, w * 0.2, w * 0.2, COLD, a, 0.16)
			end
		end
		for i = 0, 3 do -- pressed up round the foot
			local a = 0.8 + i * TAU / 4
			lump(ice, round(a, 5.4, 0), V3(6, 2.6, 5), SNOW, a, SNOW2)
		end
		return if lit then { ice, core } else { ice }
	end
end
local GLACIERS = {
	glacier(true, { { 0, 0.16, 0, TALL, 13 }, { 2.4, 0.45, 5, 24, 8.4 }, { 4.3, 0.6, 5, 14, 6 } }),
	glacier(false, { { 0, 0.34, 1, TALL, 12 }, { 3, 0.24, 5, 29, 9.4 }, { 1.5, 0.7, 5, 13, 5.4 }, { 4.8, 0.8, 5, 10, 4.4 } }),
	glacier(true, { { 0, 0.05, 0, TALL, 11 }, { 1.1, 0.4, 5, 27, 8 }, { 3.5, 0.5, 5.2, 20, 7 }, { 5.2, 0.85, 5, 9, 4 } }),
}

local FLOES = { SNOW, C(150, 198, 228), SNOW2 }
local function floe(turn: number, count: number)
	return function()
		local b = body(M.Ice, { solid = "none" })
		for i = 1, count do
			local a = turn + i / count * TAU
			HeartShapes.slab(b, round(a, 3.4 + i % 2 * 1.4, 0.1), a, 5 + i % 3 * 1.4, -0.22 - i % 2 * 0.1, i, FLOES)
		end
		return { b }
	end
end
local FLOE = { floe(0, 5), floe(1, 6) }

-- Where the ice of the lake has pushed its rim up: a ridge 34 studs long, along Z
local function ridge()
	local b = body(M.Ice, { solid = "none" })
	for i = 0, 6 do
		HeartShapes.slab(b, V3(math.sin(i * 2.1) * 1.4, 0.1, -15 + i * 5), i % 2 * PI + 0.3 * math.sin(i), 5.6 + i % 3 * 1.2, -0.3 - i % 3 * 0.06, i, FLOES)
	end
	return { b }
end

-- A crack in the ice, which runs out along +X in a jagged line and forks
local function crack(turn: number)
	return function()
		local b = body(M.SmoothPlastic, { solid = "none" })
		local function run(at: Vector3, a: number, long: number, wide: number, steps: number)
			for k = 1, steps do
				local way = a + math.sin(k * 2.3 + turn) * 0.55
				local dir = V3(math.cos(way), 0, math.sin(way))
				blade(b, at - dir * 0.6, dir, long / steps + 1.6, wide * (1.2 - k / steps * 0.7), 0.07, C(188, 222, 242), 0, 0.4)
				at += dir * long / steps
				if k == 2 and wide > 0.8 then
					run(at, a + 0.9, long * 0.36, wide * 0.6, 3)
				elseif k == 3 and wide > 0.8 then
					run(at, a - 0.8, long * 0.3, wide * 0.6, 3)
				end
			end
		end
		run(Vector3.zero, 0, 42, 1.3, 6)
		return { b }
	end
end
local CRACKS = { crack(0), crack(1.7) }

---------------------------------------------------------------- the machine
local METAL, METAL2, PLATE, BRONZE, DARK = C(58, 66, 84), C(42, 48, 64), C(98, 110, 132), C(138, 92, 52), C(8, 10, 18)
local LAMP = C(230, 105, 10)

local function box(b, x: number, y: number, z: number, size: Vector3, color: Color3, turn: CFrame?)
	add(b, "Part", CFrame.new(x, y, z) * (turn or CFrame.identity), size, color)
end
-- a limb between two points: a square beam in a hull that swells, and a joint at its start
local function limb(b, from: Vector3, to: Vector3, w: number, color: Color3)
	local way = to - from
	blade(b, from - way * 0.08, way, way.Magnitude * 1.16, w * 1.5, w * 1.3, color, 0, 0.35)
	add(b, "Part", CFrame.lookAt((from + to) / 2, to), V3(w * 0.72, w * 0.72, way.Magnitude), METAL2)
	lump(b, from, V3(w, w, w) * 1.35, BRONZE, 0.4, METAL2)
end

--[[ The machine sank into the snow up to its chest. It looks along -Z, its head tilted, one eye still lit under a heavy
brow; one arm reaches up with its claws open, the other hand digs into the snow. ]]
local HEAD = CFrame.new(-1.5, 29, -2) * CFrame.Angles(0.1, 0.22, 0.17)
local function machine()
	local metal, glow = body(M.Metal, { solid = "exact" }), body(M.Neon, { glow = true })
	-- the chest: two plates that meet in a keel, broken open where its heart was
	within(metal, CFrame.new(0, 4, 4) * CFrame.Angles(0.18, 0, 0.09), function(b)
		box(b, 0, 0, 0, V3(33, 20, 19), METAL)
		box(b, 0, -1, 0, V3(27, 19, 25), METAL2, CFrame.Angles(0, PI / 4, 0))
		for _, s in { -1, 1 } do
			box(b, s * 9.4, 4.4, -10.4, V3(19, 12, 3.4), PLATE, CFrame.Angles(-0.12, s * 0.34, s * 0.1))
			box(b, s * 9, -4.5, -10, V3(15, 6, 3), METAL, CFrame.Angles(0.15, s * 0.34, s * -0.12))
			for i = 0, 2 do -- ribs round the hollow
				claw(b, V3(s * 7, 5.5 - i * 3.4, -12), if s > 0 then PI * 1.2 else -PI * 0.2, 0.9, 1.9, 7.5, 1.9, BRONZE, 3)
			end
			-- the shoulder: plates over each other, and horns on it
			within(b, CFrame.new(s * 21, 8, 0) * CFrame.Angles(0, 0, s * -0.3), function(p)
				lump(p, Vector3.zero, V3(17, 12, 19), PLATE, s, METAL)
				for i = -1, 1 do
					claw(p, V3(s * 3, 3, i * 6), if s > 0 then 0 else PI, 0.55, -0.2, 11 - math.abs(i) * 3, 3.4, BRONZE, 3, METAL2)
				end
			end)
		end
		box(b, 0, 3, -11.6, V3(8, 9, 2), DARK, CFrame.Angles(0, 0, 0.5))
	end)
	-- the neck
	box(metal, 0, 17, 1, V3(9, 10, 9), METAL2, CFrame.Angles(0, 0.4, 0.05))
	box(metal, 0, 17, 1, V3(9, 9, 9), METAL, CFrame.Angles(0, 1.1, 0.05))
	-- the head
	within(metal, HEAD, function(b)
		box(b, 0, 1, 1, V3(17, 15, 17), METAL)
		box(b, 0, 1.6, 1, V3(15, 14.5, 15), METAL2, CFrame.Angles(0, PI / 4, 0))
		box(b, 0, 0, -8.6, V3(14.5, 6.5, 2), DARK)
		for _, s in { -1, 1 } do
			box(b, s * 5.6, 5.4, -8.2, V3(13, 4.4, 7), PLATE, CFrame.Angles(0.3, s * 0.3, s * 0.3)) -- the brow, drawn down to the middle
			box(b, s * 8.4, -4, -5.4, V3(3.4, 9, 9), PLATE, CFrame.Angles(0.1, s * 0.25, s * -0.12)) -- the cheek
			claw(b, V3(s * 8.4, 5, 1), if s > 0 then 0.35 else PI - 0.35, 1.25, -0.45, if s > 0 then 11 else 22, 5, BRONZE, if s > 0 then 3 else 5, METAL2) -- a horn, and one that broke
			for i = 0, 2 do -- teeth, from above and from below
				blade(b, V3(s * (1.3 + i * 2.2), -2.6, -9.4 + i * 0.4), V3(0, -1, -0.1), 3.4 - i * 0.4, 1.6, 1.4, PLATE, 0.4)
				blade(b, V3(s * (0.4 + i * 2.2), -8.6, -9.6 + i * 0.4), V3(0, 1, -0.1), 3.2 - i * 0.4, 1.6, 1.4, PLATE, 0.4)
			end
		end
		box(b, 0, -9.2, -5.2, V3(12.5, 3.4, 10), METAL, CFrame.Angles(-0.14, 0, 0)) -- the jaw
		blade(b, V3(0, 7, -9), V3(0, 1, 0.9), 13, 4, 2.4, BRONZE, 0, 0.3) -- the crest
	end)
	within(glow, HEAD, function(b)
		blade(b, V3(-1.3, -0.9, -9.9), V3(-1, 0.36, 0), 6.4, 1, 2.4, LAMP, PI / 2, 0.45)
	end)
	within(glow, CFrame.new(0, 4, 4) * CFrame.Angles(0.18, 0, 0.09), function(b)
		blade(b, V3(0.4, -0.6, -12.8), UP, 7, 2.2, 1.4, C(150, 52, 6), 0.3, 0.45)
	end)
	-- the other arm, its fingers in the snow, and a knee
	limb(metal, V3(26, 6, 0), V3(35, 9, -13), 7.5, PLATE)
	limb(metal, V3(35, 9, -13), V3(32, 1, -26), 6.5, METAL)
	for i = 0, 3 do
		claw(metal, V3(28.4 + i * 2.5, 1.2, -27), -PI / 2 + (i - 1.5) * 0.22, 0.75, 2.5, 10.5, 2.3, if i % 2 == 0 then BRONZE else METAL2, 4)
	end
	limb(metal, V3(-9, -4, -12), V3(-12, 13, -24), 8.5, METAL)
	limb(metal, V3(-12, 13, -24), V3(-13, -6, -30), 7.5, PLATE)
	blade(metal, V3(-12, 12, -25), V3(0, 1, -0.7), 10, 4, 3, BRONZE, 0, 0.3)

	local arm = body(M.Metal, { solid = "exact", name = "Arm" })
	limb(arm, V3(-26, 8, 2), V3(-35, 28, -4), 8, PLATE)
	limb(arm, V3(-35, 28, -4), V3(-30, 46, -8), 6.6, METAL)
	within(arm, CFrame.new(-29.4, 49, -8.6) * CFrame.Angles(-0.25, 0.3, -0.15), function(b)
		lump(b, Vector3.zero, V3(12, 9, 6), PLATE, 0, METAL)
		for i = 0, 3 do
			claw(b, V3(-4.4 + i * 2.9, 2.6, 0), -PI / 2 + (1.5 - i) * 0.3, -0.35, 1.15, 14 - math.abs(i - 1.2) * 1.6, 2.7, if i % 2 == 0 then BRONZE else METAL2, 4, DARK)
		end
		claw(b, V3(-5.4, -2, 0), PI + 0.7, 1.1, -0.5, 9.5, 2.7, BRONZE, 3, DARK)
	end)

	-- ice that has grown over one side of it, and snow blown up against it
	local ice, snow = body(M.Glass, { t = 0.18, refl = 0.1, solid = "exact" }), body(M.Snow, { solid = "none" })
	for i, one in { { 17, -7, 0.3, 34, 11 }, { 23, -13, 0.7, 20, 8 }, { 12, -14, 0.24, 17, 6.5 }, { 25, 6, 0.8, 22, 8 } } do
		HeartShapes.giant(ice, nil, V3(one[1], 0, one[2]), V3(one[3], 1, -0.1 * i), one[4], one[5], DEEP, CLEAR, COLD, i)
	end
	local function drift(at: Vector3, w: number, d: number, h: number, turn: number) -- a low ridge with a crest, and a smaller one across it
		ShapeKit.pyramid(snow, CFrame.new(at) * CFrame.Angles(0.06, turn, 0.1), w, d, h, SNOW)
		ShapeKit.pyramid(snow, CFrame.new(at) * CFrame.Angles(-0.08, turn + 0.8, -0.06), w * 0.8, d * 1.1, h * 0.7, SNOW2)
	end
	for i, d in { { 0, -15, 40, 18, 7 }, { -20, -9, 26, 24, 9 }, { 24, 8, 36, 32, 10 }, { 0, 17, 60, 24, 13 }, { -27, 12, 32, 30, 8 }, { -12, -31, 24, 18, 4 }, { 32, -26, 18, 14, 3 } } do
		drift(V3(d[1], -0.6, d[2]), d[3], d[4], d[5], i * 0.5)
	end
	for _, s in { -1, 1 } do
		drift(V3(s * 21, 13.2 - s * 2, 3), 15, 16, 6, s)
	end
	drift((HEAD * CFrame.new(0, 8, 3)).Position, 16, 15, 4, 0.6)
	return { metal, arm, glow, ice, snow }
end

DecorFrozen.shapes = { glacier = GLACIERS, floe = FLOE, ridge = ridge, crack = CRACKS, machine = machine }

---------------------------------------------------------------- where they stand

-- The lake: solid ice half a stud thick, so that one stands on it and not in it. Its top stays below the
-- circles of a Meteor Shower (EventUi) and below what counts as an obstacle for one (Events).
local LAKE = { { 0, 0, 97 }, { 40, 78, 32 }, { 76, 0, 38 }, { -72, -56, 34 }, { -66, 36, 36 } } -- from the field's middle: x, z, radius
local LAKE_TOP = 0.42
-- Ice is slippery by nature, and this is where people mine and stop: it grips as the ground of the others.
local GRIP = PhysicalProperties.new(M.Slate)
local RIDGE_WIDE, RIDGE_LONG = 6, 19 -- studs from the middle of a ridge, as drawn
local function buildLake(parent, P, rand)
	local mid, y = V(P.field.center), P.groundY
	for i, l in LAKE do
		local at = mid + Vector3.new(l[1], 0, l[2])
		local top = LAKE_TOP + i * 0.01
		local ice = upCyl(parent, CFrame.new(at.X, y + top - 0.4, at.Z), 0.8, l[3] * 2, C(58, 112, 164), M.Ice, { refl = 0.12, shadow = false, name = "Lake" })
		ice.CustomPhysicalProperties = GRIP
	end
	for i = 1, 7 do
		local a = i / 7 * TAU + rand:NextNumber(-0.2, 0.2)
		local at = CFrame.new(mid.X, y + LAKE_TOP + 0.06, mid.Z) * CFrame.Angles(0, -a, 0) * CFrame.new(rand:NextNumber(14, 34), 0, 0)
		local kind = 1 + i % #CRACKS
		ShapeKit.stand(parent, `crack {kind}`, CRACKS[kind], at, rand:NextNumber(0.8, 1.2))
	end
	for i = 1, 14 do
		local a = i / 14 * TAU
		local out, size = 99 + rand:NextNumber(-1, 3), rand:NextNumber(0.7, 1.05)
		for _, further in { 0, 4, 8, 12 } do -- where a mineral stands at the rim, the ice lies outside of it
			local at = CFrame.new(mid.X, y, mid.Z) * CFrame.Angles(0, -a, 0) * CFrame.new(out + further, 0, 0)
			if HeartShapes.offTheNodes(P, at, RIDGE_WIDE * size, RIDGE_LONG * size) then
				ShapeKit.stand(parent, "ridge", ridge, at, size)
				break
			end
		end
	end
end

local function buildMachine(parent, P)
	local at = V(P.landmark.pos)
	-- it looks toward the middle of the planet
	local toward = V(P.center) - at
	local F = CFrame.lookAt(at, at + Vector3.new(toward.X, 0, toward.Z))
	ShapeKit.stand(parent, "machine", machine, F, 1, { shadow = true })
	light(anchor(parent, F * HEAD * CFrame.new(-4, 0, -13), nil, "Lamp"), C(255, 165, 60), 4, 60)
end

-- Slow flakes from wide boxes overhead. Few and large: a phone draws them too.
local function buildSnow(parent, P)
	for i = 0, 4 do
		local a = i / 4 * TAU
		local d = if i == 4 then 0 else 150
		local box = anchor(parent, CFrame.new(P.center.x + math.cos(a) * d, P.groundY + 62, P.center.z + math.sin(a) * d), Vector3.new(190, 1, 190), "Snowfall")
		local e = sparkles(box, C(235, 244, 255), 22, 8, 9, 0.75)
		e.EmissionDirection = Enum.NormalId.Bottom
		e.SpreadAngle = Vector2.new(14, 14)
		e.Speed = NumberRange.new(6, 9)
		e.LightEmission = 0.35
	end
end

-- Curtains of light: wide beams that face the camera, soft at their edges by their picture.
local CURTAINS = {
	{ -230, -120, 170, 150, 60, 215, 90, C(50, 255, 150), C(40, 170, 220) },
	{ -190, 60, 205, 190, 130, 235, 70, C(40, 215, 190), C(110, 70, 235) },
	{ -120, -210, 230, 230, -60, 190, 80, C(60, 255, 130), C(120, 80, 240) },
}
local function buildAurora(parent, P)
	for i, c in CURTAINS do
		local ends = {}
		for k = 0, 1 do
			local at = Vector3.new(P.center.x + c[1 + k * 3], P.groundY + c[3 + k * 3], P.center.z + c[2 + k * 3])
			local a = Instance.new("Attachment")
			a.Name = "End"
			a.Parent = anchor(parent, CFrame.new(at) * CFrame.Angles(0, (if i % 2 == 0 then 1 else -1) * 0.7, 0), nil, "Aurora")
			ends[k + 1] = a
		end
		local b = Instance.new("Beam")
		b.Name = "Curtain"
		b.Attachment0, b.Attachment1 = ends[1], ends[2]
		b.Width0, b.Width1 = c[7], c[7] * 0.7
		b.CurveSize0, b.CurveSize1 = 110, 110
		b.Segments = 24
		b.FaceCamera = true
		b.LightEmission = 1
		b.LightInfluence = 0
		b.Texture = Assets.textures.cloud_soft
		b.TextureMode = Enum.TextureMode.Stretch
		b.TextureLength = 1
		b.TextureSpeed = 0
		b.Color = ColorSequence.new(c[8], c[9])
		b.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(0.25, 0.35),
			NumberSequenceKeypoint.new(0.75, 0.45),
			NumberSequenceKeypoint.new(1, 1),
		})
		b.Parent = ends[1].Parent
	end
end

function DecorFrozen.build(parent, id, P, _theme, rand)
	local function clear(x, z, room)
		return Layout.isClear(id, x, z, room)
	end
	buildLake(parent, P, rand)
	local function ground(x, z)
		return CFrame.new(x, P.groundY, z) * CFrame.Angles(0, rand:NextNumber(0, TAU), 0)
	end
	Parts.scatter(P, rand, 22, 90, 28, 13, clear, function(x, z, i)
		local kind, h, at = 1 + i % #GLACIERS, rand:NextNumber(20, 50), ground(x, z)
		ShapeKit.stand(parent, `glacier {kind}`, GLACIERS[kind], at, h / TALL, { shadow = true })
		if i % 4 == 1 then
			light(anchor(parent, at * CFrame.new(0, h * 0.35, 0), nil, "Lamp"), C(70, 185, 255), 2.5, 45)
		end
	end)
	-- floes, and icicles that stand in the snow
	Parts.scatter(P, rand, 14, 60, 12, 8, clear, function(x, z, i)
		local kind = 1 + i % #FLOE
		ShapeKit.stand(parent, `floe {kind}`, FLOE[kind], ground(x, z), rand:NextNumber(0.7, 1.4))
	end)
	Parts.scatter(P, rand, 10, 40, 8, 3, clear, function(x, z, i)
		local kind = 1 + i % #HeartShapes.icicles
		ShapeKit.stand(parent, `icicles {kind}`, HeartShapes.icicles[kind], ground(x, z), rand:NextNumber(0.6, 1.2), { colors = { ICE } })
	end)
	buildMachine(parent, P)
	buildSnow(parent, P)
	buildAurora(parent, P)
end

return DecorFrozen
