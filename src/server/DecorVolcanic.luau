-- What stands on the Volcanic Planet: lava pools in broken crust, horns of basalt with the fire still in them, razors of
-- obsidian and the volcano. All but the volcano and the lava itself is drawn here and melted by ShapeKit.
local Shared = game:GetService("ReplicatedStorage").Shared
local Assets = require(Shared.Assets)
local Layout = require(Shared.Layout)
local HeartShapes = require(script.Parent.HeartShapes)
local Parts = require(script.Parent.WorldParts)
local ShapeKit = require(script.Parent.ShapeKit)

local DecorVolcanic = {}

local PI = math.pi
local TAU = math.pi * 2
local C = Color3.fromRGB
local M = Enum.Material
local V3 = Vector3.new
local V, part, ball, upCyl, light, sparkles = Parts.V, Parts.part, Parts.ball, Parts.upCyl, Parts.light, Parts.sparkles
local tag, anchor = Parts.tag, Parts.anchor
local body, blade, claw, lump, lean, round = ShapeKit.body, ShapeKit.blade, ShapeKit.claw, ShapeKit.lump, ShapeKit.lean, ShapeKit.round

---------------------------------------------------------------- the volcano
-- Five ridges and five gullies between them, by turns; each is a line from the foot over a bend to the rim of
-- the crater, given as the direction in degrees, the distance from the middle and the height of those three.
-- The rim's teeth stand on the ridges, and the lava leaves through the notches.
local LINES = {
	{ { 17, 27, -2 }, { 24, 16.5, 41 }, { 14, 8.6, 86.5 } },
	{ { 52, 38, -2 }, { 56, 24, 50 }, { 50, 11, 109 } },
	{ { 92, 26, -2 }, { 84, 15.5, 47 }, { 90, 8.4, 86 } },
	{ { 127, 36, -2 }, { 121, 23, 34 }, { 129, 12.5, 98 } },
	{ { 158, 26, -2 }, { 167, 16, 42 }, { 160, 8.6, 85.8 } },
	{ { 196, 38, -2 }, { 201, 24.5, 46 }, { 194, 10, 106 } },
	{ { 236, 27, -2 }, { 228, 15.5, 38 }, { 235, 8.4, 87 } },
	{ { 266, 35.5, -2 }, { 264, 21, 54 }, { 270, 12.5, 95 } },
	{ { 302, 26, -2 }, { 310, 16, 45 }, { 303, 8.6, 86.3 } },
	{ { 343, 37.5, -2 }, { 339, 25, 40 }, { 345, 11, 103 } },
}
local CRATER = 84.6 -- the lava in it: under every notch, so that a jump leads out
-- Horns of rock that grow out of the ridges: { line, height, how far in its back is, height, width, depth, lean }
local HORNS = {
	{ 2, 16, 14, 40, 14, 12, 0.34 },
	{ 4, 2, 14, 38, 13, 12, 0.3 },
	{ 6, 24, 14, 42, 14, 12, 0.36 },
	{ 6, -3, 13, 28, 13, 11, 0.24 },
	{ 8, 10, 14, 44, 13, 12, 0.3 },
	{ 10, 6, 14, 42, 14, 12, 0.32 },
}
-- What fills the mountain, fitted by tests/helpers/hollow: { ridge, how far behind it at the foot and at the top, width of the block }
local CORES = {
	{ 2, 7.5, 5.2, 15 },
	{ 4, 8, 4.2, 15 },
	{ 6, 8, 4.4, 15 },
	{ 8, 5, 2.4, 16 },
	{ 10, 6, 3, 16 },
}
local CORE_TOP = 80
local PILLARS = { { 41.2, -4, 18 }, { 16.4, 17, 81.5 } } -- across, from, to
local LOW_ROCK, HIGH_ROCK, HORN_ROCK = C(62, 54, 59), C(54, 46, 52), C(42, 36, 43)
local STREAM = C(225, 80, 12)

-- A slab with the face a, b, c, seen from the side `away` points to. Two wedges: every triangle is two with
-- a right angle.
local function slab(parent, a, b, c, away, color, thick)
	-- the longest side last
	local ab, bc, ca = (b - a).Magnitude, (c - b).Magnitude, (a - c).Magnitude
	if ab >= bc and ab >= ca then
		a, b, c = c, a, b
	elseif ca >= bc then
		a, b, c = b, c, a
	end
	local back = (c - b).Unit
	local right = (c - a):Cross(b - a).Unit
	local up = right:Cross(back)
	if up:Dot(a - b) < 0 then
		up, right = -up, -right
	end
	local side = if right:Dot(away) > 0 then right else -right
	local high, sunk = (a - b):Dot(up), side * thick / 2
	for _, half in { { b, -1 }, { c, 1 } } do
		local out, sign = half[1], half[2]
		local z = back * -sign
		part(parent, CFrame.fromMatrix((a + out) / 2 - sunk, up:Cross(z), up, z), Vector3.new(thick, high, math.abs((a - out):Dot(back))), color, M.Basalt, { class = "WedgePart", name = "Slope" })
	end
end

local function buildVolcano(decor, at)
	local parent = Instance.new("Folder")
	parent.Name = "Volcano"
	parent.Parent = decor
	local lines = {}
	for i, line in LINES do
		lines[i] = { points = {} }
		for k, p in line do
			local a = math.rad(p[1])
			local out = Vector3.new(math.cos(a), 0, math.sin(a))
			lines[i].out = lines[i].out or out
			lines[i].points[k] = at + out * p[2] + Vector3.yAxis * p[3]
		end
	end
	for i, one in lines do
		local other = lines[i % #lines + 1]
		local away = one.out + other.out
		for k = 1, 2 do
			local color, thick = if k == 1 then LOW_ROCK else HIGH_ROCK, if k == 1 then 4 else 1.5 -- thin: sharp teeth
			-- split from the ridge's bend, which makes the ridge a sharp one
			local a, b, c, d = one.points[k], other.points[k], one.points[k + 1], other.points[k + 1]
			if (i % 2 == 0) == (k == 1) then
				slab(parent, a, b, c, away, color, thick)
				slab(parent, b, d, c, away, color, thick)
			else
				slab(parent, a, b, d, away, color, thick)
				slab(parent, a, d, c, away, color, thick)
			end
		end
	end
	-- the crust round the lava in the crater, up to the teeth
	for i = 2, #lines, 2 do
		local function near(line, y)
			local bend, rim = line.points[2], line.points[3]
			return bend:Lerp(rim, (at.Y + y - bend.Y) / (rim.Y - bend.Y)) - line.out * 0.5
		end
		slab(parent, near(lines[i - 1], CRATER), near(lines[i], CRATER + 4), near(lines[i % #lines + 1], CRATER), Vector3.yAxis, HORN_ROCK, 2)
	end
	for _, h in HORNS do
		local line = lines[h[1]]
		local foot, bend = line.points[1], line.points[2]
		local onRidge = foot:Lerp(bend, (at.Y + h[2] - foot.Y) / (bend.Y - foot.Y))
		local root = CFrame.fromMatrix(onRidge - line.out * h[3], Vector3.yAxis:Cross(line.out), Vector3.yAxis, line.out) * CFrame.Angles(h[7], 0, 0)
		-- two quarters of a pyramid; a CornerWedgePart is high at its +X, -Z
		for _, s in { -1, 1 } do
			local cf = root * CFrame.new(s * h[5] / 4, h[4] / 2, h[6] / 2)
			local size = Vector3.new(h[5] / 2, h[4], h[6])
			if s > 0 then
				cf, size = cf * CFrame.Angles(0, PI / 2, 0), Vector3.new(size.Z, size.Y, size.X)
			end
			part(parent, cf, size, HORN_ROCK, M.Basalt, { class = "CornerWedgePart", name = "Horn" })
		end
	end

	-- Behind its slopes the mountain is hollow. Invisible blocks fill it, so that a fast flier who broke through
	-- cannot be shut in: one leans in every ridge, an edge along it, and two pillars stand in the middle. They
	-- end behind the rock, and rays do not ask for them: for bolts and the camera nothing is different.
	local function core(cf, size, shape)
		local p = part(parent, cf, size, HORN_ROCK, M.Basalt, { t = 1, shadow = false, name = "Core", shape = shape })
		p.CanQuery, p.CanTouch = false, false
	end
	for _, c in CORES do
		local foot, bend, rim = table.unpack(lines[c[1]].points)
		local out = lines[c[1]].out
		local low = foot - out * c[2]
		local high = bend:Lerp(rim, (at.Y + CORE_TOP - bend.Y) / (rim.Y - bend.Y)) - out * c[3]
		local up = (high - low).Unit
		local inward = (up * out:Dot(up) - out).Unit
		local side = up:Cross(inward)
		local middle = (low + high) / 2 + inward * c[4] / math.sqrt(2)
		core(CFrame.fromMatrix(middle, (inward + side).Unit, up, (inward - side).Unit), Vector3.new(c[4], (high - low).Magnitude, c[4]))
	end
	for _, p in PILLARS do
		core(CFrame.new(at + Vector3.yAxis * (p[2] + p[3]) / 2) * CFrame.Angles(0, 0, PI / 2), Vector3.new(p[3] - p[2], p[1], p[1]), Enum.PartType.Cylinder)
	end

	-- one can stand on the lava: who falls in jumps out through a notch
	local crater = upCyl(parent, CFrame.new(at + Vector3.yAxis * (CRATER - 1.5)), 3, 16.4, C(255, 95, 20), M.Neon, { name = "Crater", shadow = false })
	light(crater, C(255, 120, 40), 5, 60)
	sparkles(crater, C(255, 170, 60), 24, 16, 5, 1.2)
	local smoke = sparkles(anchor(parent, CFrame.new(at + Vector3.yAxis * (CRATER + 4)), Vector3.new(8, 1, 8), "SmokeVent"), C(255, 255, 255), 2.5, 13, 10, 1)
	smoke.Name = "Smoke"
	smoke.Texture = Assets.textures.cloud_soft
	smoke.LightEmission = 0.1
	smoke.EmissionDirection = Enum.NormalId.Top
	smoke.SpreadAngle = Vector2.new(9, 9)
	-- lit from below, then ash
	smoke.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, C(255, 120, 50)),
		ColorSequenceKeypoint.new(0.2, C(120, 72, 62)),
		ColorSequenceKeypoint.new(1, C(74, 68, 78)),
	})
	smoke.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 10), NumberSequenceKeypoint.new(1, 52) })
	smoke.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.6), NumberSequenceKeypoint.new(0.5, 0.55), NumberSequenceKeypoint.new(1, 1) })

	-- the streams lie in the gullies: their edges are in the rock on both sides
	for i = 1, #lines, 2 do
		local line = lines[i]
		for k = 1, 2 do
			local low, high = line.points[k], line.points[k + 1]
			local along = (high - low).Unit
			local face = along:Cross(Vector3.yAxis:Cross(line.out)).Unit
			face = if face:Dot(line.out) > 0 then face else -face
			local width = if k == 1 then 5.8 else 4
			local cf = CFrame.lookAt((low + high) / 2 + face * -0.6, (low + high) / 2 + face * -0.6 + along, face)
			local stream = part(parent, cf, Vector3.new(width, 2.4, (high - low).Magnitude + 1), STREAM, M.Neon, { deco = true, name = "LavaStream" })
			stream:SetAttribute("Way", (i + 1) / 2)
			if k == 1 then
				-- its light hangs before the slope, for from inside it would light nothing
				local before = Instance.new("Attachment")
				before.CFrame = cf:ToObjectSpace(CFrame.new(at + line.out * 40 + Vector3.yAxis * 16))
				before.Parent = stream
				light(before, C(255, 120, 40), 0.4, 50)
			end
		end
		ball(parent, CFrame.lookAt(line.points[1] + Vector3.yAxis * 2, at) - line.out * -1.5, Vector3.new(15, 1.8, 11), STREAM, M.Neon, { deco = true, name = "LavaPuddle" })
	end
end

---------------------------------------------------------------- horns, razors, crust and pools
local TALL = 40 -- studs: the height of the horns and razors as drawn, about
local COAL, SOOT, INK = C(66, 57, 60), C(44, 37, 41), C(24, 20, 26)
local EMBER, BLAZE = C(222, 60, 6), C(240, 110, 8) -- Neon shows far paler
local GLASS, GLASS2, EDGE = C(20, 14, 28), C(38, 26, 52), C(84, 56, 118)

-- Horns out of one root, each with a vein of fire in its hollow side: { angle, how far out, leaning from, to, length, width }
local function horns(list)
	return function()
		local rock, fire = body(M.Basalt, { solid = "exact" }), body(M.Neon, { glow = true })
		for i, one in list do
			local a, out, from, to, long, w = table.unpack(one)
			local inward = if to > from then 1 else -1 -- the side it bends to
			local foot = round(a, out, -2.5)
			claw(rock, foot, a, from, to, long, w, if i % 2 == 0 then COAL else SOOT, if long > 24 then 5 else 4, INK)
			if long > 14 then
				claw(fire, foot + round(a, inward * w * 0.4, 1.5), a, from, to, long * 0.64, w * 0.36, if i % 2 == 0 then BLAZE else EMBER, 4)
			end
		end
		for i = 0, 3 do -- crust thrown up round the root
			local a = 0.6 + i * TAU / 4
			lump(rock, round(a, 5.4, 0), V3(5.2, 3.4, 4.6), if i % 2 == 0 then SOOT else COAL, a, INK)
		end
		return { rock, fire }
	end
end

-- Black glass, splintered into razors: { angle, lean, height, width }
local function razors(list)
	return function()
		local glass = body(M.Glass, { refl = 0.22, solid = "exact" })
		for i, one in list do
			local a, h, w = one[1], one[3], one[4]
			local foot, dir = round(a, if i == 1 then 0.5 else 4, -3), lean(a, one[2])
			blade(glass, foot, dir, h, w, w * 0.42, if i % 2 == 0 then GLASS2 else GLASS, a + 0.6, 0.2)
			blade(glass, foot + dir.Unit * h * 0.3, dir, h * 0.66, w * 0.2, w * 0.5, EDGE, a + 0.6, 0.3) -- the edge that catches the light
		end
		lump(glass, V3(0, 0, 0), V3(9, 4.5, 8.4), GLASS, 0.4, GLASS2)
		return { glass }
	end
end

local CRUSTS = { SOOT, COAL, INK }
local function crust(turn: number, count: number)
	return function()
		local b = body(M.Slate, { solid = "none" })
		for i = 1, count do
			local a = turn + i / count * TAU
			HeartShapes.slab(b, round(a, 2.3 + i % 2, 0.1), a, 3.4 + i % 3, -0.24 - i % 2 * 0.12, i, CRUSTS)
		end
		return { b }
	end
end

-- The rim of a pool 15 studs in radius, and some floes on the lava
local POOL = 15
local function rim()
	local b = body(M.Slate, { solid = "none" })
	for i = 1, 17 do
		local a = i / 17 * TAU
		HeartShapes.slab(b, round(a, POOL + 0.9 - i % 3 * 0.8, 0.05), a, 6 + i % 3, -0.2 - i % 4 * 0.05, i, CRUSTS)
	end
	for i = 1, 6 do
		local a = i * 2.4
		ShapeKit.add(b, "WedgePart", CFrame.new(round(a, 2 + i * 1.5, 0.52)) * CFrame.Angles(0, i, 0), V3(2.6 + i % 3, 0.32, 3 + i % 2 * 1.6), INK)
	end
	return { b }
end

local SPIKES = {
	horns({ { 0, 1, 0.1, 0.55, 46, 9.5 }, { 2.6, 3.8, 0.45, -0.25, 25, 6 }, { 4.4, 4.2, 0.65, -0.1, 15, 4.6 } }),
	razors({ { 0, 0.14, 42, 10.5 }, { 1.9, 0.5, 23, 6.6 }, { 3.7, 0.4, 29, 7.4 }, { 5.2, 0.8, 13, 4.6 } }),
	horns({ { 0, 3, 0.42, -0.5, 42, 9 }, { PI, 3.2, 0.5, -0.45, 30, 7.4 }, { 1.7, 5, 0.75, 0, 13, 4.4 } }),
	razors({ { 0, 0.3, 39, 9.6 }, { 2.8, 0.26, 33, 8.4 }, { 1.4, 0.72, 15, 5.2 }, { 4.4, 0.66, 17, 5.4 } }),
}
local CRUST = { crust(0, 5), crust(1, 4), crust(2, 6) }

DecorVolcanic.shapes = { spike = SPIKES, crust = CRUST, rim = rim }

function DecorVolcanic.build(parent, id, P, _theme, rand)
	-- calls put(ground, i, size) at `count` free places; a place needs `room` studs round it, or what `size` answers
	local function places(count, from, edge, room, put)
		local placed, tries = 0, 0
		while placed < count and tries < 4000 do
			tries += 1
			local a = rand:NextNumber(0, TAU)
			local d = rand:NextNumber(from, P.landRadius - edge)
			local size = if type(room) == "function" then room() else nil
			local x, z = P.center.x + math.cos(a) * d, P.center.z + math.sin(a) * d
			if Layout.isClear(id, x, z, if size then size + 4 else room) then
				placed += 1
				put(CFrame.new(x, P.groundY, z) * CFrame.Angles(0, rand:NextNumber(0, TAU), 0), placed, size)
			end
		end
	end
	places(7, 60, 30, function()
		return rand:NextNumber(10, 20)
	end, function(ground, _, radius)
		local lava = upCyl(parent, ground * CFrame.new(0, 0.4, 0), 0.6, radius * 2, C(236, 78, 10), M.Neon, { deco = true, name = "Lava" })
		tag(lava, "LavaPool") -- no meteor may land in it (Events)
		light(lava, C(255, 120, 40), 3, radius * 3 + 20)
		local e = sparkles(lava, C(255, 150, 50), 18, 10, 5, 0.5)
		e.SpreadAngle = Vector2.new(25, 25)
		e.EmissionDirection = Enum.NormalId.Right -- up: the disc lies on its side
		e.Speed = NumberRange.new(6, 14)
		ShapeKit.stand(parent, "lava rim", rim, ground, radius / POOL)
	end)
	places(38, 70, 14, 10, function(ground, i)
		local kind, h = 1 + i % #SPIKES, rand:NextNumber(20, 52)
		ShapeKit.stand(parent, `volcanic spike {kind}`, SPIKES[kind], ground, h / TALL, { shadow = true })
		if i % 6 == 0 then
			light(anchor(parent, ground * CFrame.new(0, h * 0.3, 0), nil, "Lamp"), C(255, 120, 40), 2, 30)
		end
	end)
	places(34, 30, 8, 3, function(ground, i)
		local kind = 1 + i % #CRUST
		ShapeKit.stand(parent, `crust {kind}`, CRUST[kind], ground, rand:NextNumber(0.6, 1.15))
	end)
	buildVolcano(parent, V(P.landmark.pos))
end

return DecorVolcanic
