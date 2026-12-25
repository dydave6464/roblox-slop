-- What stands on the Celestial Planet: the star mirror the mining field lies on, a stone circle of columns
-- round the whole planet, meteors that came down, a giant orrery of brass, falling stars and two comets
-- overhead. What is not a plain disc or line is drawn here and melted by ShapeKit.
local Shared = game:GetService("ReplicatedStorage").Shared
local Assets = require(Shared.Assets)
local Layout = require(Shared.Layout)
local HeartShapes = require(script.Parent.HeartShapes)
local Parts = require(script.Parent.WorldParts)
local ShapeKit = require(script.Parent.ShapeKit)

local DecorCelestial = {}

local PI = math.pi
local TAU = math.pi * 2
local C = Color3.fromRGB
local M = Enum.Material
local V3, UP = Vector3.new, Vector3.yAxis
local V, part, upCyl, light, sparkles, anchor = Parts.V, Parts.part, Parts.upCyl, Parts.light, Parts.sparkles, Parts.anchor
local body, add, blade, claw, lump, lean, round, within = ShapeKit.body, ShapeKit.add, ShapeKit.blade, ShapeKit.claw, ShapeKit.lump, ShapeKit.lean, ShapeKit.round, ShapeKit.within

local MARBLE, SHADE, BRASS = C(214, 206, 190), C(168, 160, 150), C(176, 128, 62)
local NIGHT, STONE, STONE2 = C(24, 30, 68), C(52, 58, 98), C(34, 38, 70)
local BRIGHT = C(206, 160, 84) -- brass in the light
local GOLD, STAR = C(235, 150, 20), C(60, 150, 235) -- as Neon: deep, for light tones burn out to white

-- The star mirror: a floor of dark glass, as low as the lake of the Frozen Planet and for the same reasons
-- (a step nobody notices, below the circles of a Meteor Shower and below what counts as an obstacle).
local MIRROR, MIRROR_TOP = 94, 0.46 -- radius, top
local GRIP = PhysicalProperties.new(M.Slate)
-- Constellations drawn into it: stars (x, z from the field's middle) and which are joined.
local FIGURES = {
	{ stars = { { -70, -22 }, { -52, -40 }, { -30, -36 }, { -14, -52 }, { 8, -62 } }, lines = { { 1, 2 }, { 2, 3 }, { 3, 4 }, { 4, 5 } } },
	{ stars = { { 18, -20 }, { 44, -34 }, { 66, -14 }, { 50, 8 }, { 24, 4 } }, lines = { { 1, 2 }, { 2, 3 }, { 3, 4 }, { 4, 5 }, { 5, 1 } } },
	{ stars = { { -60, 24 }, { -36, 14 }, { -16, 30 }, { -30, 54 }, { 6, 58 }, { 30, 44 } }, lines = { { 1, 2 }, { 2, 3 }, { 3, 4 }, { 3, 5 }, { 5, 6 } } },
}
-- The figures, lying flat: every star has four long points, and a line runs from one toward the next.
local function figures()
	local stars, lines = body(M.Neon, { glow = true, name = "Stars" }), body(M.SmoothPlastic, { solid = "none", name = "Lines" })
	for _, figure in FIGURES do
		local at = {}
		for i, s in figure.stars do
			at[i] = V3(s[1], 0, s[2])
			local long = 4.4 + (i % 3) * 1.2
			for k = 0, 3 do
				local a = k * PI / 2 + i * 0.4
				blade(stars, at[i] - round(a, 0.3, 0), V3(math.cos(a), 0, math.sin(a)), long * (if k % 2 == 0 then 1 else 0.66), 1.7, 0.08, if i == 1 then GOLD else STAR, 0, 0.16)
			end
		end
		for _, l in figure.lines do
			local way = at[l[2]] - at[l[1]]
			local gap = way.Unit * 5
			blade(lines, at[l[1]] + gap, way, way.Magnitude - 10, 0.7, 0.05, C(120, 140, 190), 0, 0.5)
		end
	end
	return { stars, lines }
end

-- A kerb of old marble round the mirror, which has sunk, split and broken away in places
local function kerb()
	local b = body(M.Marble, { solid = "none", name = "Kerb" })
	for i = 1, 32 do
		if i % 8 > 1 then
			local a = i / 32 * TAU
			local at = CFrame.new(round(a, MIRROR + 2, 0.1)) * CFrame.Angles(0, -a, 0)
			add(b, "Part", at * CFrame.Angles(0.02 * (i % 3 - 1), 0.05 * (i % 4 - 1.5), 0.1 * (i % 3 - 1)), V3(3.2, 1.2, 16), if i % 2 == 0 then MARBLE else SHADE)
			if i % 8 == 2 or i % 8 == 7 then -- the broken end
				HeartShapes.slab(b, round(a + 0.12 * (if i % 8 == 2 then -1 else 1), MIRROR + 3, 0.2), a, 4.4, 0.3, i, { MARBLE, SHADE, MARBLE })
			end
		end
	end
	return { b }
end

local function buildMirror(parent, P)
	local mid, y = V(P.field.center), P.groundY
	local floor = upCyl(parent, CFrame.new(mid.X, y + MIRROR_TOP - 0.4, mid.Z), 0.8, MIRROR * 2, NIGHT, M.Glass, { refl = 0.16, shadow = false, name = "Mirror" })
	floor.CustomPhysicalProperties = GRIP
	ShapeKit.stand(parent, "figures", figures, CFrame.new(mid.X, y + MIRROR_TOP + 0.03, mid.Z), 1)
	ShapeKit.stand(parent, "kerb", kerb, CFrame.new(mid.X, y, mid.Z), 1)
end

---------------------------------------------------------------- the stone circle
-- A fluted shaft `h` high on a stepped foot
local function shaft(b, h: number, w: number)
	add(b, "Part", CFrame.new(0, 0.7, 0) * CFrame.Angles(0, PI / 4, 0), V3(w, 1.8, w) * V3(1.5, 1, 1.5), SHADE)
	add(b, "Part", CFrame.new(0, 1, 0), V3(w * 1.6, 1.8, w * 1.6), SHADE)
	for i = 0, 3 do
		add(b, "Part", CFrame.new(0, 1 + h / 2, 0) * CFrame.Angles(0, i * PI / 8, 0), V3(w * 0.84, h, w * 0.84), if i % 2 == 0 then MARBLE else SHADE)
	end
end

local WHOLE, STAR_AT = 40, 6.4 -- studs: how high the shaft of a whole column is drawn, and its star over that
-- Four claws of brass on it hold a star, and four thorns hang below them.
local function whole()
	local stone, brass, star = body(M.Marble), body(M.Metal, { solid = "none" }), body(M.Neon, { glow = true })
	shaft(stone, WHOLE, 5.6)
	add(stone, "Part", CFrame.new(0, WHOLE + 1.4, 0) * CFrame.Angles(0, PI / 4, 0), V3(6.6, 1.8, 6.6), MARBLE)
	for i = 0, 3 do
		local a = i * PI / 2
		claw(brass, round(a, 2.6, WHOLE + 1), a, 1.1, -0.75, 10, 2.1, BRASS, 5, BRIGHT)
		blade(brass, round(a + PI / 4, 3.1, WHOLE + 2), lean(a + PI / 4, 0.12) * -1, 8, 2.2, 1.2, BRASS, a, 0.2)
		blade(brass, round(a, 3, 2), lean(a, -0.05), 7, 2.6, 1, BRASS, a, 0.25)
	end
	within(star, CFrame.new(0, WHOLE + STAR_AT, 0), function(b)
		blade(b, V3(0, -4.4, 0), UP, 12, 2.4, 2.4, GOLD, 0, 0.36)
		for i = 0, 11 do
			local up = 1 - (i + 0.5) / 6
			local flat, a = math.sqrt(1 - up * up), i * 2.4
			blade(b, Vector3.zero, V3(math.cos(a) * flat, up, math.sin(a) * flat), 3.6, 1.7, 1.7, GOLD, a, 0.14)
		end
	end)
	return { stone, brass, star }
end

-- Broken off at `h`: splinters stand where it tore, and a piece of it lies at its foot.
local function broken(h: number, turn: number)
	return function()
		local stone = body(M.Marble, { solid = "exact" })
		within(stone, CFrame.Angles(0, turn, 0.07), function(b)
			shaft(b, h, 5.6)
			for i = 0, 5 do
				local a = i / 6 * TAU
				blade(b, round(a, 1.5, h - 1.6), lean(a, 0.1), 4 + (i * 5 % 7) * 0.8, 3, 2.2, if i % 2 == 0 then MARBLE else SHADE, a, 0.3)
			end
		end)
		within(stone, CFrame.new(3.2, 1.9, 5.4) * CFrame.Angles(0.1, turn + 0.3, PI / 2 + 0.1), function(b)
			for i = 0, 3 do
				add(b, "Part", CFrame.Angles(0, i * PI / 8, 0), V3(4.5, 8, 4.5), if i % 2 == 0 then MARBLE else SHADE)
			end
			for i = 0, 3 do
				blade(b, round(i * PI / 2, 1.2, 3), lean(i * PI / 2, 0.15), 4 - i * 0.5, 2.8, 2.2, SHADE, i, 0.3)
			end
		end)
		lump(stone, V3(-4.6, 0.6, 3), V3(4, 3, 3.6), SHADE, turn, MARBLE)
		return { stone }
	end
end
local BROKEN = { broken(20, 0), broken(11, 2) }

-- Round the planet some are whole and more are broken off.
local function column(parent, x, y, z, rand, i)
	local foot = CFrame.new(x, y, z) * CFrame.Angles(0, rand:NextNumber(0, TAU), 0)
	if i % 3 == 1 then
		local size = rand:NextNumber(0.88, 1.15)
		ShapeKit.stand(parent, "column", whole, foot, size, { shadow = true })
		if i % 2 == 1 then
			light(anchor(parent, foot * CFrame.new(0, (WHOLE + STAR_AT) * size, 0), nil, "Lamp"), C(255, 205, 110), 2.5, 45)
		end
	else
		local kind = 1 + i % #BROKEN
		ShapeKit.stand(parent, `broken column {kind}`, BROKEN[kind], foot, rand:NextNumber(0.85, 1.12), { shadow = true })
	end
end

-- The stone circle: an observatory as large as the planet. Its columns stand at the hours of a clock of 24,
-- where nothing else is, and from each a golden line points to the middle.
local HOURS, HOUR_AT, HOUR_LINE = 24, 214, 30 -- how many, studs from the middle, length of a line
local function buildCircle(parent, id, P, rand)
	local placed = 0
	for hour = 1, HOURS do
		local a = hour / HOURS * TAU
		local out = Vector3.new(math.cos(a), 0, math.sin(a))
		local at = V(P.center) + out * HOUR_AT
		if Layout.isClear(id, at.X, at.Z, 11) then
			placed += 1
			column(parent, at.X, P.groundY, at.Z, rand, placed)
			-- above the patches of the ground, below what counts as an obstacle for a Meteor Shower
			local middle = Vector3.new(at.X, P.groundY + 0.42, at.Z) - out * (8 + HOUR_LINE / 2)
			part(parent, CFrame.lookAt(middle, middle + out), Vector3.new(0.7, 0.06, HOUR_LINE), GOLD, M.Neon, { deco = true, name = "HourLine" })
		end
	end
end

---------------------------------------------------------------- meteors
local ROCK = 14 -- studs: how wide one is drawn
-- It struck at a slant and stuck, torn into horns behind; what is hot in it shows between them. Round it the ground broke.
local function meteor(turn: number)
	return function()
		local rock, glow, rim = body(M.Slate, { solid = "exact" }), body(M.Neon, { glow = true }), body(M.Slate, { solid = "none", name = "Crater" })
		lump(rock, V3(0, 3, 0), V3(ROCK, ROCK * 0.95, ROCK * 0.9), STONE, turn, STONE2)
		for i = 0, 6 do
			local a = turn + i * 2.4
			local dir = lean(a, 0.35 + i % 3 * 0.35) + V3(0.4, 0, 0)
			blade(rock, V3(0, 3.4, 0), dir, ROCK * (0.94 - i % 4 * 0.09), 4.6, 3.4, if i % 2 == 0 then STONE else STONE2, a, 0.45)
			if i % 2 == 0 then
				blade(glow, V3(0, 3, 0), lean(a + 0.5, 0.55 + i % 3 * 0.3), ROCK * 0.7, 2.6, 1.6, C(232, 112, 14), a, 0.6)
			end
		end
		for i = 0, 7 do
			local a = i / 8 * TAU
			HeartShapes.slab(rim, round(a, ROCK * (0.66 + i % 2 * 0.08), 0.5), a, 6.4 - i % 3, 0.42 + i % 2 * 0.14, i, { STONE, SHADE, STONE2 })
		end
		return { rock, glow, rim }
	end
end
local METEORS = { meteor(0), meteor(2.2) }

---------------------------------------------------------------- the orrery
--[[ On a stepped foot a claw of brass holds a small sun, round which three great rings lean, set with thorns, each with
its planets. It stands still: what moves 60 studs of brass would be sent to every player all day. ]]
local SUN_Y = 47
local RINGS = { -- radius, how it leans, thickness, colour, planets: { angle, size, colour, ring of its own }
	{ 38, CFrame.Angles(0.42, 0, 0.16), 2.4, BRASS, { { 0.7, 9, C(66, 92, 176), true }, { 3.6, 6, C(190, 120, 84) } } },
	{ 28, CFrame.Angles(-0.35, 0.5, 0.5), 1.9, BRIGHT, { { 2.3, 7, C(120, 178, 196) } } },
	{ 18, CFrame.Angles(1.15, 0.2, -0.3), 1.6, BRASS, { { 5.1, 4.6, C(214, 206, 190) }, { 1.6, 3.6, C(150, 90, 140) } } },
}
local function hoop(b, r: number, n: number, thick: number, deep: number, color: Color3, second: Color3)
	for i = 0, n - 1 do
		add(b, "Part", CFrame.Angles(0, i / n * TAU, 0) * CFrame.new(r, 0, 0), V3(thick, deep, r * TAU / n * 1.04), if i % 2 == 0 then color else second)
	end
end
-- A world with edges: cubes on their corners, stuck into each other
local function world(b, at: Vector3, d: number, color: Color3)
	for i = 0, 4 do
		add(b, "Part", CFrame.new(at) * CFrame.Angles(i * 1.3, i * 0.9 + 0.4, i * 0.7), V3(d, d, d) * 0.66, color:Lerp(NIGHT, i % 3 * 0.22))
	end
end
-- One of the rings, flat round its middle
local function ringOf(r)
	return function()
		local radius, thick = r[1], r[3]
		local n = math.floor(radius * 0.8)
		local brass, worlds = body(M.Metal, { solid = "exact", name = "Ring" }), body(M.Slate, { solid = "exact", name = "World" })
		hoop(brass, radius, n, thick, thick * 0.6, r[4], BRASS:Lerp(NIGHT, 0.25))
		hoop(brass, radius - thick * 0.7, n, thick * 0.4, thick * 1.3, BRASS:Lerp(NIGHT, 0.4), BRASS)
		for i = 0, 11 do
			local a = i / 12 * TAU + 0.13
			local way = round(a, 1, 0)
			blade(brass, way * (radius + thick * 0.2), way, if i % 3 == 0 then thick * 3 else thick * 1.5, thick * 1.1, thick * 0.6, BRIGHT, 0, 0.25)
		end
		for _, p in r[5] do
			local spot = round(p[1], radius, 0)
			world(worlds, spot, p[2], p[3])
			for k = 0, 2 do -- what holds it
				local a = p[1] + (k - 1) * PI * 0.62
				blade(brass, spot + round(a, p[2] * 0.4, -p[2] * 0.6), V3(math.cos(a) * 0.1, 1, math.sin(a) * 0.1), p[2] * 1.3, p[2] * 0.24, p[2] * 0.16, BRIGHT, -a, 0.4)
			end
			if p[4] then
				within(worlds, CFrame.new(spot) * CFrame.Angles(0.5, 0.3, 0), function(b)
					hoop(b, p[2] * 0.9, 10, 1.6, 0.4, C(206, 180, 120), C(150, 120, 80))
				end)
			end
		end
		return { brass, worlds }
	end
end

-- What carries them: a twisted pillar, and the claws of brass under the sun
local function stand()
	local dark, brass, sun = body(M.Metal, { solid = "exact", name = "Pillar" }), body(M.Metal, { solid = "exact", name = "Claws" }), body(M.Neon, { glow = true, name = "Sun" })
	for i = 0, 4 do
		add(dark, "Part", CFrame.new(0, 7 + i * 5.4, 0) * CFrame.Angles(0, i * 0.35, 0), V3(6.4 - i * 0.4, 6, 6.4 - i * 0.4), if i % 2 == 0 then NIGHT else STONE2)
		add(dark, "Part", CFrame.new(0, 7 + i * 5.4, 0) * CFrame.Angles(0, i * 0.35 + PI / 4, 0), V3(6 - i * 0.4, 5.8, 6 - i * 0.4), STONE2)
	end
	for i = 0, 5 do
		local a = i / 6 * TAU
		claw(brass, round(a, 2, 27), a, 1.35, -0.45, 27, 4.2, BRASS, 6, BRIGHT) -- round the sun
		claw(brass, round(a + 0.5, 2.6, 12), a + 0.5, 0.5, 2.5, 13, 3.4, if i % 2 == 0 then BRASS else BRIGHT, 4) -- the feet
	end
	within(sun, CFrame.new(0, SUN_Y, 0), function(b)
		for i = 0, 25 do
			local up = 1 - (i + 0.5) / 13
			local flat, a = math.sqrt(1 - up * up), i * 2.4
			blade(b, Vector3.zero, V3(math.cos(a) * flat, up, math.sin(a) * flat), if i % 3 == 0 then 10.5 else 7.4, 4.4, 4.4, if i % 3 == 0 then GOLD else C(236, 104, 12), a, 0.5)
		end
	end)
	return { dark, brass, sun }
end

-- The hours round the foot: pointers that lie in the stone
local function hours()
	local b = body(M.Neon, { glow = true, name = "Hours" })
	for i = 0, 11 do
		local a = i / 12 * TAU
		blade(b, round(a, 24, 0), round(a, 1, 0), if i % 3 == 0 then 5.6 else 3, if i % 3 == 0 then 1.7 else 0.9, 0.14, GOLD, 0, 0.3)
	end
	return { b }
end

local function buildOrrery(parent, P)
	local at = V(P.landmark.pos)
	local toward = V(P.center) - at
	local F = CFrame.lookAt(at, at + Vector3.new(toward.X, 0, toward.Z))
	for i, step in { { 30, 1.6 }, { 23, 3.2 }, { 16, 4.8 } } do
		upCyl(parent, F * CFrame.new(0, step[2] / 2, 0), step[2], step[1] * 2, if i == 2 then SHADE else MARBLE, M.Marble, { name = "Step" })
	end
	ShapeKit.stand(parent, "hours", hours, F * CFrame.new(0, 1.66, 0), 1)
	ShapeKit.stand(parent, "orrery", stand, F, 1, { shadow = true })
	light(anchor(parent, F * CFrame.new(0, SUN_Y, 0), nil, "Lamp"), C(255, 205, 110), 4, 60)
	for i, r in RINGS do
		ShapeKit.stand(parent, `ring {i}`, ringOf(r), F * CFrame.new(0, SUN_Y, 0) * r[2], 1, { shadow = true })
	end
end

DecorCelestial.shapes = { figures = figures, kerb = kerb, whole = whole, broken = BROKEN, meteor = METEORS, orrery = stand, hours = hours, ring = { ringOf(RINGS[1]), ringOf(RINGS[2]), ringOf(RINGS[3]) } }

---------------------------------------------------------------- the sky
-- Falling stars: few, long lived and bright, from wide boxes overhead.
local function buildStarfall(parent, P)
	for i = 0, 4 do
		local a = i / 4 * TAU
		local d = if i == 4 then 0 else 150
		local box = anchor(parent, CFrame.new(P.center.x + math.cos(a) * d, P.groundY + 70, P.center.z + math.sin(a) * d), Vector3.new(190, 1, 190), "Starfall")
		local e = sparkles(box, if i % 2 == 0 then C(255, 220, 150) else C(170, 210, 255), 9, 8, 10, 0.55)
		e.EmissionDirection = Enum.NormalId.Bottom
		e.SpreadAngle = Vector2.new(20, 20)
		e.Speed = NumberRange.new(5, 8)
	end
end

-- Comets that hang in the sky, head and tail.
local COMETS = { -- head and end of the tail from the planet's middle (x, y, z), width, colours
	{ { -170, 190, -250 }, { -20, 262, -330 }, 46, C(255, 225, 160), C(120, 90, 220) },
	{ { 210, 225, 170 }, { 330, 285, 40 }, 34, C(180, 220, 255), C(50, 90, 220) },
}
local function buildComets(parent, P)
	for _, c in COMETS do
		local ends = {}
		for k = 1, 2 do
			local at = anchor(parent, CFrame.new(P.center.x + c[k][1], P.groundY + c[k][2], P.center.z + c[k][3]), nil, "Comet")
			ends[k] = Instance.new("Attachment")
			ends[k].Name = "End"
			ends[k].Parent = at
			if k == 1 then
				ShapeKit.stand(parent, "star", HeartShapes.star, at.CFrame, c[3] * 0.2, { colors = { c[4] } })
			end
		end
		local b = Instance.new("Beam")
		b.Name = "Tail"
		b.Attachment0, b.Attachment1 = ends[1], ends[2]
		b.Width0, b.Width1 = c[3] * 0.4, c[3] * 1.5
		b.Segments = 12
		b.FaceCamera = true
		b.LightEmission = 1
		b.LightInfluence = 0
		b.Texture = Assets.textures.cloud_soft
		b.TextureMode = Enum.TextureMode.Stretch
		b.TextureLength = 1
		b.TextureSpeed = 0
		b.Color = ColorSequence.new(c[4], c[5])
		b.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.1), NumberSequenceKeypoint.new(0.5, 0.5), NumberSequenceKeypoint.new(1, 1) })
		b.Parent = ends[1].Parent
	end
end

function DecorCelestial.build(parent, id, P, _theme, rand)
	local function clear(x, z, room)
		return Layout.isClear(id, x, z, room)
	end
	buildMirror(parent, P)
	buildCircle(parent, id, P, rand)
	Parts.scatter(P, rand, 5, 70, 50, 13, clear, function(x, z, i)
		local s, kind = rand:NextNumber(9, 17), 1 + i % #METEORS
		local at = CFrame.new(x, P.groundY, z) * CFrame.Angles(0, rand:NextNumber(0, TAU), 0)
		ShapeKit.stand(parent, `meteor {kind}`, METEORS[kind], at, s / ROCK, { shadow = true })
		if i % 3 == 1 then
			light(anchor(parent, at * CFrame.new(0, s * 0.6, 0), nil, "Lamp"), C(255, 170, 70), 2, 30)
		end
	end)
	buildOrrery(parent, P)
	buildStarfall(parent, P)
	buildComets(parent, P)
end

return DecorCelestial
