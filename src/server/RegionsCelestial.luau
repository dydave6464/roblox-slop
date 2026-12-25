-- What stands in the four regions of the Celestial Planet: Fallen Temple, Star Garden, Floating Steps and Moon
-- Craters. The ground itself (terraces, craters, the hollow, the floating islands, the rock in the god's head) is in
-- shared/OutlandsCelestial.
local Shared = game:GetService("ReplicatedStorage").Shared
local Layout = require(Shared.Layout)
local OutlandsCelestial = require(Shared.OutlandsCelestial)
local Parts = require(script.Parent.WorldParts)

local RegionsCelestial = {}

local PI = math.pi
local TAU = math.pi * 2
local C = Color3.fromRGB
local M = Enum.Material
local V, part, ball, upCyl, light, sparkles, tag, arc, anchor, atomic = Parts.V, Parts.part, Parts.ball, Parts.upCyl, Parts.light, Parts.sparkles, Parts.tag, Parts.arc, Parts.anchor, Parts.atomic

local MARBLE, SHADE, BRASS, NIGHT = C(222, 214, 200), C(170, 162, 156), C(196, 146, 70), C(38, 46, 104)
local GOLD, STAR = C(235, 140, 16), C(40, 120, 235) -- as Neon: deep, for light tones burn out to white
local SKY, VIOLET, ROSE = C(30, 104, 235), C(92, 44, 226), C(206, 40, 160) -- of glass

-- The ground under a point of the planet (local x, z), in the world.
local function groundAt(P, x: number, z: number): Vector3
	local wx, wz = P.center.x + x, P.center.z + z
	return Vector3.new(wx, Layout.groundHeight(P.id, wx, wz), wz)
end

-- A color a little lighter (above 0) or darker.
local function shade(color: Color3, by: number): Color3
	local f = 1 + by
	return Color3.new(math.min(color.R * f, 1), math.min(color.G * f, 1), math.min(color.B * f, 1))
end

-- A flat triangle, `thick` studs deep behind its face; `inside`: a point behind it. Two parts.
local function triangle(parent, a: Vector3, b: Vector3, c: Vector3, inside: Vector3, thick: number, color: Color3, material, o)
	local ab, ac, bc = b - a, c - a, c - b
	if ab:Dot(ab) > ac:Dot(ac) and ab:Dot(ab) > bc:Dot(bc) then -- the longest side between b and c
		a, c = c, a
	elseif ac:Dot(ac) > bc:Dot(bc) then
		a, b = b, a
	end
	ab, ac, bc = b - a, c - a, c - b
	local right = ac:Cross(ab).Unit
	local up = bc:Cross(right).Unit
	local back = bc.Unit
	local high = math.abs(ab:Dot(up))
	local out = if right:Dot((a + b + c) / 3 - inside) < 0 then -right else right
	local shift = out * (-thick / 2)
	o = if o then table.clone(o) else {}
	o.class = "WedgePart"
	part(parent, CFrame.fromMatrix((a + b) / 2 + shift, right, up, back), Vector3.new(thick, high, math.abs(ab:Dot(back))), color, material, o)
	part(parent, CFrame.fromMatrix((a + c) / 2 + shift, -right, up, -back), Vector3.new(thick, high, math.abs(ac:Dot(back))), color, material, o)
end

-- A bar from a to b.
local function beam(parent, a: Vector3, b: Vector3, wide: number, high: number, color: Color3, material, o)
	return part(parent, CFrame.lookAt((a + b) / 2, b), Vector3.new(wide, high, (b - a).Magnitude), color, material, o)
end

---------------------------------------------------------------- Fallen Temple: the face of a god
--[[ Its points: x to the side, y up from the chin, z out of the face; 100 units from chin to hair. Those of the
middle line, then those of one half; the other half is its mirror. ]]
local MIDDLE = {
	{ 0, 0, 21 }, { 0, 7, 31 }, { 0, 13, 25 }, { 0, 18, 29 }, { 0, 22.5, 26 }, { 0, 26.5, 29 }, { 0, 32.5, 28 }, -- 1-7 chin, lips
	{ 0, 36.5, 43 }, { 0, 53, 37 }, { 0, 62, 28 }, { 0, 67, 34 }, { 0, 84, 32 }, { 0, 99, 23 }, -- 8-13 nose, brow, forehead
}
local HALF = {
	{ 10, 1, 20 }, { 9, 9, 27 }, { 13.5, 18.5, 20 }, { 7, 17, 26.5 }, { 4.5, 27.5, 27.5 }, { 8.5, 34, 27 }, { 7.5, 42, 29 }, { 5, 53, 28 }, -- 1-8
	{ 7, 57, 20 }, { 15, 53, 21 }, { 26, 60.5, 14 }, { 16, 59.5, 29 }, { 5.5, 61.5, 36 }, { 17, 68.5, 38 }, { 29, 76, 23 }, { 34, 74, 5 }, -- 9-16 eye, brow
	{ 23, 46, 25 }, { 32.5, 50, 11 }, { 13, 36, 24 }, { 22, 28, 14 }, { 28, 21, 1 }, { 20, 7, 12 }, { 18, 86, 26 }, { 30, 90, 10 }, -- 17-24
	{ 14, 100, 20 }, { 26, 101, 5 }, { 36, 58, -5 }, { 34, 36, -5 }, -- 25-28
}
-- Triangles: a number is a point of HALF, one with a minus of MIDDLE.
local SKIN = {
	{ -2, 22, 2 }, { -2, 2, -3 }, { -3, 2, 4 }, { -3, 4, -4 }, { 2, 3, 4 }, { 2, 22, 3 }, { 22, 20, 3 }, -- chin
	{ -4, 4, -5 }, { 4, 3, -5 }, { -5, 3, 5 }, { -5, 5, -6 }, { -6, 5, -7 }, { 5, 6, -7 }, { 5, 3, 6 }, { 3, 19, 6 }, -- mouth
	{ -7, 6, -8 }, { -8, 6, 7 }, { -8, 7, -9 }, { -9, 7, 8 }, { -9, 8, -10 }, { -10, 8, 9 }, { -10, 9, 13 }, { -10, 13, -11 }, -- nose
	{ 6, 19, 7 }, { 7, 19, 17 }, { 7, 17, 8 }, { 8, 17, 10 }, { 8, 10, 9 }, { 10, 17, 11 }, { 17, 18, 11 }, { 3, 20, 19 }, { 19, 20, 17 }, { 20, 18, 17 }, -- cheek
	{ 9, 12, 13 }, { 12, 14, 13 }, { 12, 11, 14 }, { 11, 15, 14 }, -- under the brow; the eye lies open between 9, 10, 11 and 12
	{ -11, 13, -12 }, { 13, 23, -12 }, { 13, 14, 23 }, { 14, 15, 23 }, { -12, 23, 25 }, { -12, 25, -13 }, { 11, 18, 16 }, { 11, 16, 15 }, -- forehead
	{ 18, 27, 16 },
}
local JAW = { { 22, 21, 20 }, { 20, 21, 18 }, { 18, 21, 28 } } -- broken off on one side
local TEMPLE = { { 15, 24, 23 }, { 23, 24, 25 }, { 24, 26, 25 }, { 15, 16, 24 } } -- and on the other
local INSIDE = Vector3.new(0, 50, -20)
local EYE = { 15.6, 58.2, 18.6 } -- the slit in the hollow of an eye
-- Cracks filled with gold, as ways over the face (x, y).
local CRACKS = {
	{ { -15, 97 }, { -9, 90 }, { -14, 81 }, { -8, 75 }, { -12, 70 } },
	{ { -19, 38 }, { -14, 29 }, { -18, 20 }, { -13, 8 } },
	{ { -9, 90 }, { 1, 86 }, { 6, 91 } }, { { -19, 38 }, { -26, 42 }, { -31, 49 } },
	{ { 20, 29 }, { 15, 33 }, { 17, 41 } }, { { 28, 77 }, { 22, 82 }, { 24, 89 } },
}

local function skinPoint(index: number, side: number): Vector3
	local p = if index < 0 then MIDDLE[-index] else HALF[index]
	return Vector3.new(p[1] * side, p[2], p[3])
end

-- The front of the face at x, y: its depth there and the way it looks. Nil beside it.
local function skinAt(x: number, y: number): (number?, Vector3?)
	local side = if x < 0 then -1 else 1
	local best, normal = nil, nil
	for _, list in { SKIN, JAW, TEMPLE } do
		for _, t in list do
			local a, b, c = skinPoint(t[1], side), skinPoint(t[2], side), skinPoint(t[3], side)
			local area = (b.X - a.X) * (c.Y - a.Y) - (c.X - a.X) * (b.Y - a.Y)
			if math.abs(area) > 1e-6 then
				local u = ((x - a.X) * (c.Y - a.Y) - (c.X - a.X) * (y - a.Y)) / area
				local v = ((b.X - a.X) * (y - a.Y) - (x - a.X) * (b.Y - a.Y)) / area
				local z = a.Z + (b.Z - a.Z) * u + (c.Z - a.Z) * v
				if u >= -1e-6 and v >= -1e-6 and u + v <= 1 + 1e-6 and (not best or z > best) then
					local n = (b - a):Cross(c - a).Unit
					best, normal = z, if n.Z < 0 then -n else n
				end
			end
		end
	end
	return best, normal
end
RegionsCelestial.skinAt = skinAt

-- The ground before the face: `ahead` studs along its look, `side` to its left.
local function before(P, ahead: number, side: number): Vector3
	return groundAt(P, OutlandsCelestial.face.before(ahead, side))
end

local function buildFace(parent, P, rand, Kit)
	local face = OutlandsCelestial.face
	local s = face.scale
	local at = V(P.center) + Vector3.new(face.at[1], face.at[2], face.at[3])
	local F = CFrame.lookAt(at, at - Vector3.new(face.toward[1], 0, face.toward[2])) * CFrame.Angles(-face.lean, 0, face.tilt)
	local function world(p: Vector3): Vector3
		return F:PointToWorldSpace(p * s)
	end
	local function skin(frame: (Vector3) -> Vector3, t, side: number, color: Color3)
		local sharp = false -- thin at nose and lips, or the back of one plate shows through the next
		for _, index in t do
			sharp = sharp or index < 0 and index >= -10
		end
		triangle(parent, frame(skinPoint(t[1], side)), frame(skinPoint(t[2], side)), frame(skinPoint(t[3], side)), frame(INSIDE), if sharp then 0.5 else 2.2, color, M.Marble, { name = "Face" })
	end
	for _, side in { -1, 1 } do
		for _, t in SKIN do
			skin(world, t, side, shade(MARBLE, rand:NextNumber(-0.07, 0.03)))
		end
		-- the eye: a deep dark hollow, and in it a narrow slit that still glows, sunk toward the nose
		ball(parent, F * CFrame.new(Vector3.new(15.6 * side, 61, 8) * s), Vector3.new(27, 25, 19) * s, C(12, 12, 24), M.SmoothPlastic, { deco = true, name = "Eye" })
		ball(parent, F * CFrame.new(Vector3.new(EYE[1] * side, EYE[2], EYE[3]) * s) * CFrame.Angles(0, side * 0.3, side * 0.2), Vector3.new(12, 1.7, 1.8) * s, C(150, 84, 8), M.Neon, { deco = true, name = "EyeSlit" })
	end
	for _, t in JAW do
		skin(world, t, -1, shade(MARBLE, rand:NextNumber(-0.09, 0)))
	end
	for _, t in TEMPLE do
		skin(world, t, 1, shade(MARBLE, rand:NextNumber(-0.09, 0)))
	end
	-- what broke off lies beside the way, face up
	local shard = CFrame.new(before(P, 52, 33) + Vector3.new(0, 1, 0)) * CFrame.Angles(0, 0.6, 0) * CFrame.Angles(-1.25, 0.25, 0)
	for _, t in TEMPLE do
		skin(function(p)
			return shard:PointToWorldSpace((p - Vector3.new(24, 90, 14)) * s)
		end, t, 1, shade(MARBLE, rand:NextNumber(-0.09, 0)))
	end
	-- the gold in its cracks
	for _, way in CRACKS do
		local last, lastNormal = nil, nil
		for _, q in way do
			local z, normal = skinAt(q[1], q[2])
			local p = Vector3.new(q[1], q[2], z)
			if last then
				local up = F:VectorToWorldSpace((normal + lastNormal).Unit)
				local a, b = world(last), world(p)
				part(parent, CFrame.lookAt((a + b) / 2, b, up), Vector3.new(1.1, 0.9, (b - a).Magnitude + 0.5), GOLD, M.Neon, { deco = true, name = "Crack" })
			end
			last, lastNormal = p, normal
		end
	end
	-- the beard: broad pointed locks that reach the ground; a diadem over the brow
	for i = -3, 3 do
		local jaw = Vector3.new(i * 6.4, 13 + math.abs(i) * 3.4, 20 - i * i * 1.7)
		Kit.spike(parent, world(jaw), F.Rotation * CFrame.Angles(PI - 0.3, 0, -i * 0.13), (44 - math.abs(i) * 1.5) * s, (if i % 2 == 0 then 17 else 14) * s, shade(MARBLE, if i % 2 == 0 then -0.04 else -0.17), { t = 0, material = M.Marble, solid = true })
		if math.abs(i) < 3 then
			local x = i * 7.6
			Kit.spike(parent, world(Vector3.new(x, 91.5 - i * i * 0.5, 26.5 - i * i * 1.9)), F.Rotation * CFrame.Angles(-0.2, 0, -i * 0.17), (if i == 0 then 30 elseif i % 2 == 0 then 22 else 17) * s, 9 * s, BRASS, { t = 0, material = M.Metal })
		end
	end
	-- the sun behind the head, broken
	local sun = F * CFrame.new(Vector3.new(0, 70, -8) * s)
	local R = 50 * s
	local from, to, n = -0.45, PI + 0.45, 15
	for i = 0, n - 1 do
		if i ~= 4 and i ~= 5 then
			arc(parent, sun, R, from + (to - from) * i / n, from + (to - from) * (i + 1) / n, 1, Vector3.new(R * (to - from) / n + 0.5, 4.4, 3), BRASS, M.Metal, { name = "Halo" })
		end
		if i % 2 == 0 and i ~= 4 and i ~= 6 and i ~= 8 then
			local a = from + (to - from) * (i + 0.5) / n
			local foot = sun * CFrame.new(math.cos(a) * R, math.sin(a) * R, 0)
			Kit.spike(parent, foot.Position, foot.Rotation * CFrame.Angles(0, 0, a - PI / 2), (if i % 4 == 0 then 14 else 9) * s, 5, BRASS, { t = 0, material = M.Metal })
		end
	end
	-- where the stone broke the night shows, with stars
	for _, star in { { 31, 32, -1 }, { 27, 20, -1 }, { -27, 92, -3 } } do
		ball(parent, F * CFrame.new(Vector3.new(star[1], star[2], star[3] + 3) * s), Vector3.one * (1.5 + (star[2] % 3) * 0.4), if star[2] % 2 == 0 then GOLD else STAR, M.Neon, { deco = true, name = "NightStar" })
	end
	local glow = anchor(parent, CFrame.new(world(Vector3.new(-46, 40, 62))), nil, "FaceLight")
	light(glow, C(255, 220, 170), 1.1, 60)
end

-- A column on `foot`, `h` high; `whole` ones carry a capital, the others end in a slanting break.
local function column(parent, foot: Vector3, lean: CFrame, h: number, whole: boolean)
	local base = CFrame.new(foot - Vector3.new(0, 1.2, 0)) * lean
	upCyl(parent, base * CFrame.new(0, 1.4, 0), 2.8, 9, SHADE, M.Marble)
	upCyl(parent, base * CFrame.new(0, h * 0.3, 0), h * 0.6, 6.4, MARBLE, M.Marble)
	upCyl(parent, base * CFrame.new(0, h * 0.78, 0), h * 0.4, 5.8, shade(MARBLE, -0.05), M.Marble)
	if whole then
		upCyl(parent, base * CFrame.new(0, h * 0.6, 0), 1.1, 7, BRASS, M.Metal, { deco = true })
		upCyl(parent, base * CFrame.new(0, h, 0), 2, 7.6, SHADE, M.Marble)
		part(parent, base * CFrame.new(0, h + 1.9, 0), Vector3.new(9.4, 2, 9.4), MARBLE, M.Marble)
	else
		upCyl(parent, base * CFrame.new(0.4, h - 0.6, 0.3) * CFrame.Angles(0.5, 0, 0.3), 3.6, 5.2, SHADE, M.Marble)
	end
end

local function temple(place, P, _theme, rand, Kit)
	local parent = place.folder
	buildFace(parent, P, rand, Kit)
	-- what is left of the colonnade along the way: from the face, to the side, height
	for i, c in { { 152, -20, 15 }, { 150, 20, 26 }, { 104, -23, 29 }, { 92, 24, 13 }, { 58, -29, 36 }, { 14, 44, 40 } } do
		column(parent, before(P, c[1], c[2]), CFrame.Angles(rand:NextNumber(-0.05, 0.05), i, rand:NextNumber(-0.05, 0.05)), c[3], c[3] >= 24)
	end
	-- wide stairs where the way climbs
	for i = 0, 5 do
		local g, on = before(P, 105 - i * 6, 0), before(P, 95 - i * 6, 0)
		part(parent, CFrame.lookAt(g, Vector3.new(on.X, g.Y, on.Z)) * CFrame.new(0, -0.35, 0), Vector3.new(19 - (i % 3), 2, 6.3), if i % 2 == 0 then MARBLE else SHADE, M.Marble, { name = "Step" })
	end
	-- a column that fell across the terrace, in drums
	for i = 0, 3 do
		local a, b = before(P, 82 + i * 5, 34 + i * 9.6), before(P, 87 + i * 5, 43.6 + i * 9.6)
		local lift = Vector3.new(0, 2.1, 0)
		upCyl(parent, CFrame.lookAt((a + b) / 2 + lift, b + lift) * CFrame.Angles(PI / 2, 0, if i > 1 then 0.12 else 0), 9.4, 6.4 - i * 0.14, if i % 2 == 0 then MARBLE else SHADE, M.Marble)
	end
	-- the lift to the bastion, and the pier it stops at
	local foot = groundAt(P, OutlandsCelestial.lift[1], OutlandsCelestial.lift[2])
	local top = place.region.spot.chest.y
	local disc = Instance.new("Model")
	disc.Name = "MarbleLift"
	local floor = upCyl(disc, CFrame.new(foot + Vector3.new(0, 0.4, 0)), 0.8, 14, MARBLE, M.Marble, { name = "Floor" })
	upCyl(disc, CFrame.new(foot + Vector3.new(0, 0.3, 0)), 0.5, 14.6, GOLD, M.Neon, { deco = true })
	upCyl(disc, CFrame.new(foot + Vector3.new(0, 0.82, 0)), 0.1, 8, BRASS, M.Metal, { deco = true })
	disc.PrimaryPart = floor
	disc.Parent = parent
	Kit.lift(disc, top - foot.Y, { travel = 6, rest = 4 })
	local chest = V(place.region.spot.chest)
	local inward = ((chest - foot) * Vector3.new(1, 0, 1)).Unit
	local edge = Vector3.new(foot.X, top, foot.Z) + inward * 7.9
	local pier = CFrame.lookAt(edge, edge + inward)
	part(parent, pier * CFrame.new(0, -0.6, -10), Vector3.new(11, 2.4, 20), SHADE, M.Marble, { name = "Pier" })
	for _, s in { -1, 1 } do
		part(parent, pier * CFrame.new(s * 3.6, -5.8, -11) * CFrame.Angles(0, PI, 0), Vector3.new(2.2, 8, 14), MARBLE, M.Marble, { class = "WedgePart" })
	end
end

---------------------------------------------------------------- Star Garden
--[[ A flower of glass, shut to a bud, upright on `at`: `count` petals `long` studs long and `wide` at their foot, on
a circle of `room`. Each petal is one hinge: StarFlowers (client) turns its parts by the flower's Open. ]]
local function petals(model, middle: CFrame, o)
	local base = middle * CFrame.new(0, o.lift or 0, 0)
	local shut = math.asin(math.min(o.room / o.long, 1)) * 0.96 -- the tips meet
	for i = 0, o.count - 1 do
		local turn = i / o.count * TAU + (o.turn or 0)
		local leaf = base * CFrame.Angles(0, turn, 0) * CFrame.new(0, 0, -o.room) * CFrame.Angles(shut, 0, 0)
		local before = #model:GetChildren()
		for _, s in { -1, 1 } do
			local color = if (i + s) % 4 < 2 then o.color else o.second
			if o.fold then -- a broad leaf, folded along its middle: widest at a third of its length
				local foot, tip = leaf.Position, leaf:PointToWorldSpace(Vector3.new(0, o.long, 0))
				local side = leaf:PointToWorldSpace(Vector3.new(s * o.wide / 2, o.long * 0.36, o.wide * 0.16))
				triangle(model, foot, side, tip, base:PointToWorldSpace(Vector3.new(0, o.long * 0.3, 0)), 0.7, color, M.Glass, { t = 0.22, refl = 0.08, deco = true })
			else
				part(model, leaf * CFrame.Angles(0, -s * 0.35, 0) * CFrame.new(s * o.wide / 4, o.long / 2, 0) * CFrame.Angles(0, -s * PI / 2, 0), Vector3.new(0.4, o.long, o.wide / 2), color, M.Glass, { class = "WedgePart", t = 0.18, refl = 0.08, deco = true })
			end
		end
		for k, child in model:GetChildren() do
			if k > before then
				child.Name = "Petal"
				for name, value in { Turn = turn, Room = o.room, Lift = o.lift or 0, Shut = shut, Open = o.open } do
					child:SetAttribute(name, value)
				end
			end
		end
	end
end

local function flower(parent, foot: Vector3, h: number, color: Color3, second: Color3, core: Color3, rand, Kit, pitch: number)
	local model = Instance.new("Model")
	model.Name = "StarFlower"
	local lean = CFrame.Angles(rand:NextNumber(-0.12, 0.12), rand:NextNumber(0, TAU), rand:NextNumber(-0.12, 0.12))
	local base = CFrame.new(foot) * lean * CFrame.new(0, h * 0.46, 0)
	upCyl(model, CFrame.new(foot) * lean * CFrame.new(0, h * 0.22, 0), h * 0.5, h * 0.05, C(46, 78, 110), M.Glass, { deco = true })
	local heart = ball(model, base * CFrame.new(0, h * 0.05, 0), Vector3.one * h * 0.17, core, M.Neon, { deco = true, name = "Heart" })
	heart.CFrame = base
	model.PrimaryPart = heart
	petals(model, base, { count = 5, long = h * 0.6, wide = h * 0.3, room = h * 0.1, open = 1.1, color = color, second = second })
	Kit.spike(model, foot - Vector3.new(0, 0.6, 0), lean * CFrame.Angles(0.85, 0, 0), h * 0.42, h * 0.13, C(40, 92, 128), { deco = true })
	atomic(model)
	model.Parent = parent
	tag(model, "StarFlower", { Near = 34, Pitch = pitch })
end

local function garden(place, P, _theme, rand, Kit)
	local parent = place.folder
	local mark = V(place.region.landmark.pos)
	-- the mother of them all: a stem that bends, a head as large as a house
	local giant = Instance.new("Model")
	giant.Name = "StarFlower"
	local stem = { Vector3.new(0, -2, 0), Vector3.new(3.5, 13, 1), Vector3.new(4.5, 27, 1), Vector3.new(2, 40, 0), Vector3.new(0, 47, 0) }
	for i = 1, #stem - 1 do
		local a, b = mark + stem[i], mark + stem[i + 1]
		local d = 7.4 - i * 0.9
		part(giant, CFrame.lookAt((a + b) / 2, b) * CFrame.Angles(0, PI / 2, 0), Vector3.new((b - a).Magnitude + d * 0.4, d, d), C(44, 74, 118), M.Glass, { shape = Enum.PartType.Cylinder, name = "Stem" })
		part(giant, CFrame.lookAt((a + b) / 2, b), Vector3.new(d * 0.42, d * 0.42, (b - a).Magnitude), STAR, M.Neon, { deco = true })
	end
	local base = CFrame.new(mark + Vector3.new(0, 47, 0)) * CFrame.Angles(0.1, 0, 0.16) -- its face a little toward the landing pad
	local heart = ball(giant, base, Vector3.one * 9, GOLD, M.Neon, { deco = true, name = "Heart" })
	giant.PrimaryPart = heart
	light(heart, C(255, 205, 120), 2.4, 60)
	petals(giant, base, { count = 8, long = 38, wide = 17, room = 5.5, open = 1.25, fold = true, color = SKY, second = VIOLET })
	petals(giant, base, { lift = 2, count = 4, long = 28, wide = 13, room = 3.5, open = 0.72, turn = 0.4, color = ROSE, second = VIOLET })
	for i = 0, 4 do -- leaves, and roots that hold on
		local a = i / 5 * TAU + 0.4
		Kit.spike(giant, mark - Vector3.new(0, 1.5, 0), CFrame.Angles(0, a, 0) * CFrame.Angles(1.02, 0, 0), 27 - (i % 2) * 6, 7.5, C(40, 92, 138))
	end
	atomic(giant)
	giant.Parent = parent
	tag(giant, "StarFlower", { Near = 85, Pitch = 0.45, Rest = 0.4 })
	sparkles(heart, C(255, 224, 160), 10, 5, 6, 0.6)
	-- one in each bed between the rays of the star
	local kinds = { { SKY, C(96, 200, 240), GOLD }, { ROSE, VIOLET, GOLD }, { VIOLET, SKY, STAR } }
	for i = 0, 7 do
		local a = math.rad(i * 45 + 22.5)
		local at = groundAt(P, OutlandsCelestial.garden[1] + math.cos(a) * 53, OutlandsCelestial.garden[2] + math.sin(a) * 53)
		local kind = kinds[1 + i % 3]
		flower(parent, at, 15 + (i * 5) % 4 * 2.2, kind[1], kind[2], kind[3], rand, Kit, 0.8 + 0.12 * i)
	end
end

---------------------------------------------------------------- Floating Steps
--[[ One flight of the stairs of light, from a to b: one smooth ramp of glass that carries, and the steps drawn on it.
So nobody trips, and no gap can hold a foot or a tall avatar. ]]
local STAIR = 9
local function stairs(parent, a: Vector3, b: Vector3, color: Color3)
	local cf = CFrame.lookAt((a + b) / 2, b)
	local long = (b - a).Magnitude
	local ramp = part(parent, cf * CFrame.new(0, -0.35, 0), Vector3.new(STAIR, 0.7, long + 1.6), C(90, 150, 230), M.Glass, { t = 0.6, name = "Stairs", shadow = false })
	ramp.CustomPhysicalProperties = PhysicalProperties.new(M.Slate)
	local n = math.floor(long / 5.4)
	local flat = (b - a) * Vector3.new(1, 0, 1)
	for i = 0, n - 1 do
		local p = a:Lerp(b, (i + 0.5) / n)
		part(parent, CFrame.lookAt(p, p + flat) * CFrame.new(0, 0.12, 0), Vector3.new(STAIR - 0.6, 0.5, 1.9), if i % 4 == 0 then GOLD else color, M.Neon, { deco = true, name = "LightStep" })
	end
end

local function steps(place, P, _theme, rand, Kit)
	local parent = place.folder
	local islands = OutlandsCelestial.islands
	local center = V(P.center)
	local at, room = {}, {}
	at[0], room[0] = groundAt(P, islands.start[1], islands.start[2]), 0
	for i, island in ipairs(islands) do
		at[i], room[i] = center + Vector3.new(island.at[1], island.at[2], island.at[3]), island.r - 2.5
	end
	at[#islands + 1], room[#islands + 1] = center + Vector3.new(islands.goal[1], islands.goal[2], islands.goal[3]), 12
	for i = 0, #islands do
		local way = ((at[i + 1] - at[i]) * Vector3.new(1, 0, 1)).Unit
		stairs(parent, at[i] + way * room[i], at[i + 1] - way * room[i + 1], STAR)
	end
	-- the gate on the largest island: a ring of marble and light one walks through
	local big = islands[3]
	local toward = ((at[2] - at[3]) * Vector3.new(1, 0, 1)).Unit
	local gate = at[3] + toward * 10 -- so far toward the way in that the way out runs free of its side
	local R = 19
	local F = CFrame.lookAt(gate + Vector3.new(0, R - 3, 0), gate + Vector3.new(0, R - 3, 0) + toward) * CFrame.Angles(0, 0, 0.12)
	assert(big.r < R, "the ring stands on the island's edges")
	for i = 0, 15 do
		if i ~= 2 then -- one stone is missing
			local a0, a1 = i / 16 * TAU, (i + 1) / 16 * TAU
			arc(parent, F, R, a0, a1, 1, Vector3.new(R * TAU / 16 + 0.9, 5, 4.6), if i % 2 == 0 then MARBLE else SHADE, M.Marble, { name = "Gate" })
		end
	end
	arc(parent, F, R - 3, 0, TAU, 11, Vector3.new((R - 3) * TAU / 11 + 0.6, 0.9, 1.2), STAR, M.Neon, { deco = true })
	for i, a in { 0.25, 0.95, 1.57, 2.3, 2.95 } do
		local foot = F * CFrame.new(math.cos(a) * (R + 1.5), math.sin(a) * (R + 1.5), 0)
		Kit.spike(parent, foot.Position, foot.Rotation * CFrame.Angles(0, 0, a - PI / 2), if i == 3 then 24 else 13, 5.4, BRASS, { t = 0, material = M.Metal })
	end
	light(anchor(parent, F, nil, "GateLight"), C(120, 175, 255), 1, 60)
	-- splinters that hang round the islands
	for i, s in { { -330, 34, 292 }, { -238, 52, 316 }, { -290, 50, 262 }, { -222, 26, 250 } } do
		local model = Instance.new("Model")
		model.Name = "Splinter"
		local p = center + Vector3.new(s[1], s[2], s[3])
		local lean = CFrame.Angles(rand:NextNumber(-0.2, 0.2), i * 1.3, rand:NextNumber(-0.2, 0.2))
		local size = 5 + i % 3 * 1.6
		local rock = Kit.spike(model, p, lean * CFrame.Angles(PI, 0, 0), size * 2.4, size * 1.3, NIGHT, { t = 0, material = M.Slate })
		Kit.spike(model, p, lean, size * 0.9, size * 1.3, MARBLE, { t = 0, material = M.Marble })
		model.PrimaryPart = rock
		model.Parent = parent
		Kit.floater(model, 1.6, 8 + i)
	end
	-- down again from the needle: a slide of glass, flat until the rock falls away under it
	local top = at[#islands + 1]
	local out = Vector3.new(50, 0, -88).Unit
	local points = {}
	for i, p in { { 14, 0.2 }, { 24, -1.4 }, { 56, -27 }, { 84, -46 }, { 102, 0 } } do
		local q = top + out * p[1]
		points[i] = if i < 5 then Vector3.new(q.X, top.Y + p[2], q.Z) else groundAt(P, q.X - center.X, q.Z - center.Z) + Vector3.new(0, 0.4, 0)
	end
	Kit.slide(parent, points, 9, 26, C(110, 160, 240), M.Glass)
end

---------------------------------------------------------------- Moon Craters
local function observatory(parent, P, mark: Vector3, Kit)
	local R, WALL = 21, 13
	upCyl(parent, CFrame.new(mark + Vector3.new(0, 0.4, 0)), 2.4, 50, SHADE, M.Marble, { name = "Step" })
	upCyl(parent, CFrame.new(mark + Vector3.new(0, WALL / 2, 0)), WALL, 43, MARBLE, M.Marble, { name = "Drum" })
	upCyl(parent, CFrame.new(mark + Vector3.new(0, WALL + 0.4, 0)), 1.6, 45.5, BRASS, M.Metal, { name = "Cornice" })
	for i = 0, 5 do -- buttresses that lean on the wall
		local a = (i + 0.5) / 6 * TAU
		part(parent, CFrame.new(mark + Vector3.new(math.cos(a) * 23, WALL / 2 - 0.6, math.sin(a) * 23)) * CFrame.Angles(0, -a - PI / 2, 0), Vector3.new(3.4, WALL - 1, 6), SHADE, M.Marble, { class = "WedgePart" })
	end
	-- the dome: plates between ribs of brass; the side toward the sky it watches has fallen in
	local mid = mark + Vector3.new(0, WALL + 1, 0)
	local aim = Vector3.new(0.30, 0, 0.95).Unit
	local open = math.atan2(aim.Z, aim.X)
	local GORES, BANDS = 11, 4
	local function on(a: number, up: number, r: number): Vector3
		return mid + Vector3.new(math.cos(a) * math.cos(up), math.sin(up), math.sin(a) * math.cos(up)) * r
	end
	for g = 0, GORES - 1 do
		local a = open + PI + (g - (GORES - 1) / 2) / GORES * TAU
		local off = math.abs(g - (GORES - 1) / 2)
		local bands = if off < 3 then BANDS elseif off < 4 then 3 elseif off < 5 then 1 else 0
		for b = 0, bands - 1 do
			local low, high = b / BANDS * PI / 2, (b + 1) / BANDS * PI / 2
			local p = on(a, (low + high) / 2, R * 0.985)
			local wide = 2 * R * math.cos(low + 0.1) * math.tan(PI / GORES)
			part(parent, CFrame.lookAt(p, mid), Vector3.new(wide, R * PI / 2 / BANDS + 0.7, 0.9), if (g + b) % 2 == 0 then NIGHT else shade(NIGHT, 0.28), M.Metal, { name = "Dome" })
			local r0, r1 = on(a - PI / GORES, low, R * 1.03), on(a - PI / GORES, high, R * 1.03)
			if g % 2 == 1 then
				beam(parent, r0, r1, 1.2, 1.2, BRASS, M.Metal, { deco = true })
			end
		end
	end
	-- the fork, and the telescope that searches the sky (Floater turns it to and fro)
	local pivot = mid + Vector3.new(0, 12, 0)
	local across = aim:Cross(Vector3.yAxis).Unit
	for _, s in { -1, 1 } do
		beam(parent, mid + across * s * 14 - Vector3.new(0, 1, 0), pivot + across * s * 9, 3.4, 5, BRASS, M.Metal)
	end
	local scope = Instance.new("Model")
	scope.Name = "Telescope"
	local hub = part(scope, CFrame.new(pivot), Vector3.new(1, 1, 1), BRASS, M.Metal, { t = 1, deco = true, name = "Hub" })
	local tube = CFrame.lookAt(pivot, pivot + aim) * CFrame.Angles(math.rad(48), 0, 0) * CFrame.Angles(0, PI / 2, 0) -- its X runs along it
	local function piece(from: number, to: number, d: number, color: Color3, material, o)
		o = o or {}
		o.deco, o.shape = true, Enum.PartType.Cylinder
		part(scope, tube * CFrame.new((from + to) / 2, 0, 0), Vector3.new(to - from, d, d), color, material, o)
	end
	piece(-17, 6, 11, NIGHT, M.Metal)
	piece(6, 32, 13, MARBLE, M.Marble)
	piece(32, 52, 14.6, shade(NIGHT, 0.2), M.Metal)
	piece(52, 63, 18, MARBLE, M.Marble)
	for _, ring in { { -17.5, 1.6, 12.4 }, { 5, 2.4, 14.8 }, { 31, 2.2, 16.4 }, { 50.6, 2, 18.8 }, { 61.6, 1.8, 19.4 } } do
		piece(ring[1], ring[1] + ring[2], ring[3], BRASS, M.Metal)
	end
	piece(63.2, 63.6, 15.6, STAR, M.Neon, { name = "Lens" })
	piece(-24, -17, 5, BRASS, M.Metal)
	part(scope, tube * CFrame.new(16, 9.4, 0), Vector3.new(26, 3, 3), BRASS, M.Metal, { deco = true, shape = Enum.PartType.Cylinder, name = "Finder" })
	ball(scope, CFrame.new(pivot), Vector3.one * 17, BRASS, M.Metal, { deco = true, name = "Axis" })
	scope.PrimaryPart = hub
	scope.Parent = parent
	Kit.floater(scope, 0, 40)
	light(anchor(parent, CFrame.new(mid + Vector3.new(0, 8, 0)), nil, "DomeLight"), C(255, 205, 130), 0.9, 50)
end

-- A small dome, shut, with a slit of light.
local function dome(parent, foot: Vector3, r: number, turn: number)
	local base = CFrame.new(foot) * CFrame.Angles(0, turn, 0)
	upCyl(parent, base * CFrame.new(0, 2.4, 0), 8, r * 2, MARBLE, M.Marble)
	upCyl(parent, base * CFrame.new(0, 6.6, 0), 1, r * 2 + 1.4, BRASS, M.Metal, { deco = true })
	ball(parent, base * CFrame.new(0, 6.8, 0), Vector3.one * r * 1.94, NIGHT, M.Metal)
	arc(parent, base * CFrame.new(0, 6.8, 0) * CFrame.Angles(0, PI / 2, 0), r * 0.98, 0.3, 1.3, 2, Vector3.new(r * 0.52, 0.5, 1.8), GOLD, M.Neon, { deco = true })
end

local function craters(place, P, _theme, rand, Kit)
	local parent = place.folder
	observatory(parent, P, V(place.region.landmark.pos), Kit)
	dome(parent, groundAt(P, 352, -92), 8, 0.6)
	dome(parent, groundAt(P, 223, -309), 7, 2.4)
	-- comets that struck: splinters of blue glass in the dark floor of the craters
	for i, at in { { 208, -242, 1 }, { 240, -314, 0.8 }, { 328, -272, 1.1 }, { 388, -156, 0.75 } } do
		local foot = groundAt(P, at[1], at[2]) - Vector3.new(0, 1.5, 0)
		local lean = CFrame.Angles(0, i * 2.2, 0)
		Kit.spike(parent, foot, lean * CFrame.Angles(0.3, 0, 0), 24 * at[3], 6.5 * at[3], SKY, { core = STAR })
		for k = -1, if i % 2 == 0 then -1 else 1, 2 do
			Kit.spike(parent, foot, lean * CFrame.Angles(0.3 + k * rand:NextNumber(0.35, 0.5), 0, k * 0.3), 15 * at[3], 5 * at[3], if k == 1 then VIOLET else SKY)
		end
	end
	-- the crater that breathes out dust: it throws one up to the ledge with the chest
	local spot = V(place.region.spot.chest)
	local vent = groundAt(P, 166, -356)
	Kit.geyser(parent, vent, { height = 62, every = 6, color = STAR, rock = SHADE, radius = 6, to = spot + ((vent - spot) * Vector3.new(1, 0, 1)).Unit * 11 })
end

---------------------------------------------------------------- the wilds
--[[ One function for each sight in OutlandsCelestial.wilds: (place = { sight, folder }, P, theme, rand, Kit). P is the real
planet here. The hand, the sunken moon, the hanging islands and the heart of the comet are rock (stamps in the data); here
is what they wear. ]]
local SIGHTS = {}
RegionsCelestial.SIGHTS = SIGHTS
local WHITE = C(214, 210, 214)

-- A rotation whose top points along `up`.
local function rise(up: Vector3): CFrame
	up = up.Unit
	local side = if math.abs(up.Y) > 0.98 then Vector3.xAxis else up:Cross(Vector3.yAxis).Unit
	return CFrame.fromMatrix(Vector3.zero, side, up, side:Cross(up))
end
local function flatAt(angle: number, r: number): Vector3
	return Vector3.new(math.cos(angle) * r, 0, math.sin(angle) * r)
end
-- A place of the data { x, y, z } in the world.
local function placeOf(P, p): Vector3
	return Vector3.new(P.center.x + p[1], P.groundY + p[2], P.center.z + p[3])
end
-- The dark glass of a lake. Its edge lies in the ground (`mirrors` in the data).
local function mirror(parent, P, index: number)
	local lake = OutlandsCelestial.mirrors[index]
	upCyl(parent, CFrame.new(placeOf(P, { lake[1], OutlandsCelestial.mirrors.level - 0.5, lake[2] })), 1, lake[3] * 2, C(30, 24, 70), M.Glass, { t = 0.06, refl = 0.12, shadow = false, name = "Mirror" })
end
-- A star of long points, in glass round a hot middle. It hangs there and sinks and rises.
local function star(parent, at: Vector3, size: number, color: Color3, Kit)
	local model = Instance.new("Model")
	model.Name = "HungStar"
	local heart = ball(model, CFrame.new(at), Vector3.one * size * 0.5, color, M.Neon, { deco = true })
	for i = 0, 7 do
		local a = i / 8 * TAU
		Kit.spike(model, at, CFrame.Angles(0, 0.4, 0) * CFrame.Angles(0, 0, a), size * (if i % 2 == 0 then 1.7 else 0.9), size * 0.42, if i % 2 == 0 then C(250, 214, 140) else color, { t = 0.12 })
	end
	model.PrimaryPart = heart
	model.Parent = parent
	Kit.floater(model, 2, 9)
	light(heart, C(255, 220, 160), 1, 50)
end
-- A blade with a ridge along its middle, from y = `from` to `to` in the frame K, `w0` and `w1` wide at the ends.
local function blade(parent, K: CFrame, from: number, to: number, wide: number, thick: number, color: Color3)
	for _, s in { -1, 1 } do
		for _, h in { -1, 1 } do
			local cf = K * CFrame.fromMatrix(Vector3.new(s * wide / 4, (from + to) / 2, h * thick / 4), Vector3.new(0, -h * s, 0), Vector3.new(0, 0, h), Vector3.new(-s, 0, 0))
			part(parent, cf, Vector3.new(to - from, thick / 2, wide / 2), if h == s then color else shade(color, -0.12), M.Marble, { class = "WedgePart", name = "Blade" })
		end
	end
end

---- south-east
-- A sundial for giants, sunk askew in the dust: its hand is a torn sail of stone with an edge of light.
function SIGHTS.sundial(place, _P, _theme, rand, Kit)
	local parent, mid = place.folder, V(place.sight.flats[1].pos)
	local D = CFrame.new(mid) * CFrame.Angles(0, 0.55, 0) * CFrame.Angles(0.05, 0, -0.04)
	upCyl(parent, D * CFrame.new(0, 0.2, 0), 5, 88, SHADE, M.Marble, { name = "Dial" })
	upCyl(parent, D * CFrame.new(0, 1.7, 0), 3, 80, MARBLE, M.Marble, { name = "Dial" })
	upCyl(parent, D * CFrame.new(0, 3.1, 0), 0.5, 58, NIGHT, M.Marble)
	upCyl(parent, D * CFrame.new(0, 3.2, 0), 0.6, 55, MARBLE, M.Marble)
	for i = 0, 11 do -- the hours
		local at = D * CFrame.Angles(0, i / 12 * TAU, 0)
		local long = if i % 3 == 0 then 13 else 7
		part(parent, at * CFrame.new(0, 3.3, -38 + long / 2), Vector3.new(if i % 3 == 0 then 2.4 else 1.4, 0.5, long), BRASS, M.Metal, { deco = true })
		if i % 3 ~= 1 then -- stones round it, some gone
			local g = (at * CFrame.new(0, 0, -47)).Position
			Kit.spike(parent, Vector3.new(g.X, mid.Y - 4, g.Z), CFrame.Angles(rand:NextNumber(-0.16, 0.16), -i / 12 * TAU, rand:NextNumber(-0.16, 0.16)), 20 + 14 * rand:NextNumber(), 9, if i % 2 == 0 then MARBLE else SHADE, { t = 0, material = M.Marble, solid = true })
		end
	end
	-- the hand: a blade of two layers that rises toward the rim, its top broken off
	local H = D * CFrame.new(0, 2.5, 2)
	local high, long = 70, 58
	part(parent, H * CFrame.new(0, high / 2, 0), Vector3.new(4.4, high, long), MARBLE, M.Marble, { class = "WedgePart", name = "Gnomon" })
	part(parent, H * CFrame.new(0, high * 0.36, long * 0.14), Vector3.new(7.4, high * 0.72, long * 0.72), SHADE, M.Marble, { class = "WedgePart" })
	local a, b = (H * CFrame.new(0, 0, -long / 2)).Position, (H * CFrame.new(0, high, long / 2)).Position
	beam(parent, a, a:Lerp(b, 0.47), 1.6, 1.2, GOLD, M.Neon, { deco = true })
	beam(parent, a:Lerp(b, 0.52), a:Lerp(b, 0.86), 1.6, 1.2, GOLD, M.Neon, { deco = true })
	Kit.spike(parent, b - Vector3.new(0, 9, 0), H.Rotation * CFrame.Angles(0.75, 0, 0.12), 30, 8, MARBLE, { t = 0, material = M.Marble, fine = true })
	-- its shadow is a strip of light
	part(parent, D * CFrame.Angles(0, 0.5, 0) * CFrame.new(0, 3.55, -21), Vector3.new(2.2, 0.3, 36), STAR, M.Neon, { deco = true, name = "Hour" })
	light(anchor(parent, H * CFrame.new(-12, 18, -14), nil, "DialLight"), C(255, 210, 140), 1, 60)
end

-- A globe of brass rings, as the first builders used to follow the stars, half buried.
function SIGHTS.star_sphere(place, _P, _theme, rand, Kit)
	local parent, mid = place.folder, V(place.sight.flats[1].pos) + Vector3.new(0, 33, 0)
	local R = 45
	for i, ring in { { 0, 0.35, 0.1, 5, BRASS }, { 0.9, 1.25, 0, 3.4, WHITE }, { 1.9, 0.5, 0.7, 4.2, BRASS } } do
		local F = CFrame.new(mid) * CFrame.Angles(ring[2], ring[1], ring[3])
		local r = R - (i - 1) * 5.5
		for k = 0, 17 do
			if (k + i * 5) % 18 > 2 then -- a piece is gone from each
				arc(parent, F, r, k / 18 * TAU, (k + 1) / 18 * TAU, 1, Vector3.new(r * TAU / 18 + 0.7, ring[4] * 0.5, ring[4]), ring[5], if i == 2 then M.Marble else M.Metal, { name = "Ring" })
			end
		end
	end
	local axis = CFrame.new(mid) * CFrame.Angles(0.42, 0.7, 0)
	for _, s in { 1, -1 } do
		Kit.spike(parent, mid, axis.Rotation * (if s == 1 then CFrame.new() else CFrame.Angles(PI, 0, 0)), if s == 1 then 62 else 40, 5, BRASS, { t = 0, material = M.Metal, fine = true })
	end
	star(parent, mid, 11, GOLD, Kit)
	for i = 0, 3 do -- small worlds on the rings
		local F = CFrame.new(mid) * CFrame.Angles(1.25, 0.9, 0) * CFrame.Angles(0, 0, i * 1.7 + rand:NextNumber(0, 0.4))
		ball(parent, F * CFrame.new(R - 5.5, 0, 0), Vector3.one * (5 + i * 1.3), if i % 2 == 0 then NIGHT else C(150, 60, 90), M.Glass, { refl = 0.15 })
	end
end

function SIGHTS.god_hand(place, P, _theme, rand, Kit)
	local parent, hand = place.folder, OutlandsCelestial.hand
	local function at(p): Vector3
		return placeOf(P, hand.place(p[1], p[2], p[3]))
	end
	star(parent, at(hand.star), 9, GOLD, Kit)
	for _, finger in hand.fingers do
		if finger.claw then
			local joint, tip = at(finger[2]), at(finger[3])
			local way = (tip - joint).Unit
			Kit.spike(parent, tip - way * 1.5, rise(way - Vector3.yAxis * 0.35), 15, 8, BRASS, { t = 0, material = M.Metal, fine = true })
		end
	end
	-- a bracelet, torn open, with thorns
	local side = (at({ 1, 0, 0 }) - at({ 0, 0, 0 })).Unit
	local front = (at({ 0, 0, 1 }) - at({ 0, 0, 0 })).Unit
	local B = CFrame.fromMatrix(at({ 6, 16, -9 }), side, front, side:Cross(front)) * CFrame.Angles(0.12, 0.1, 0)
	for k = 0, 11 do
		if k ~= 2 and k ~= 3 then
			arc(parent, B, 15.5, k / 12 * TAU, (k + 1) / 12 * TAU, 1, Vector3.new(15.5 * TAU / 12 + 0.9, 2.4, 7), BRASS, M.Metal, { name = "Bracelet" })
			if k % 2 == 0 then
				local a = (k + 0.5) / 12 * TAU
				local foot = B * CFrame.new(math.cos(a) * 16, math.sin(a) * 16, 0)
				Kit.spike(parent, foot.Position, foot.Rotation * CFrame.Angles(0, 0, a - PI / 2), 9, 5, BRASS, { t = 0, material = M.Metal })
			end
		end
	end
	-- the finger that broke lies in the dust, and round the hand stand ribs of glass where the dust melted
	local g = at({ 40, 0, 30 })
	local lying = CFrame.new(groundAt(P, g.X - P.center.x, g.Z - P.center.z) + Vector3.new(0, 4, 0)) * CFrame.Angles(0, 0.7, 0)
	for k = 0, 2 do
		upCyl(parent, lying * CFrame.new(0, -k * 1.1, k * 9.6) * CFrame.Angles(PI / 2 + k * 0.16, 0, 0), 10, 12 - k * 1.6, if k == 1 then SHADE else MARBLE, M.Marble)
	end
	for i = 0, 8 do
		local a = i / 9 * TAU + rand:NextNumber(-0.2, 0.2)
		local d = 34 + (i % 3) * 9
		local foot = groundAt(P, hand.at[1] + math.cos(a) * d, hand.at[3] + math.sin(a) * d) - Vector3.new(0, 2, 0)
		Kit.spike(parent, foot, rise(flatAt(a, 0.5) + Vector3.yAxis), 13 + (i % 3) * 8, 5 + i % 3, C(240, 160, 50), { core = if i % 3 == 0 then GOLD else nil })
	end
end

---- south-west
function SIGHTS.moon_gate(place, P, _theme, rand, Kit)
	local parent, moon = place.folder, OutlandsCelestial.moon
	mirror(parent, P, 1)
	mirror(parent, P, 6)
	local mid = placeOf(P, moon.at)
	local along = Vector3.new(moon.along[1], 0, moon.along[2])
	local F = CFrame.fromMatrix(mid, along, Vector3.yAxis, along:Cross(Vector3.yAxis))
	star(parent, mid + Vector3.new(0, 34, 0), 12, C(224, 60, 110), Kit)
	-- a rim of light inside the sickle, and thorns on its back
	for k = 0, 13 do
		if k ~= 4 and k ~= 9 then
			arc(parent, F, 33, PI + (k + 0.2) / 14 * PI, PI + (k + 0.8) / 14 * PI, 1, Vector3.new(5, 1.4, 1.6), GOLD, M.Neon, { deco = true })
		end
	end
	for k = 0, 6 do
		local a = PI + (k + 0.5) / 7 * PI
		if a < PI * 1.32 or a > PI * 1.68 then
			local foot = F * CFrame.new(math.cos(a) * 52, math.sin(a) * 52, 0)
			Kit.spike(parent, foot.Position, foot.Rotation * CFrame.Angles(0, 0, a - PI / 2), 22, 9, BRASS, { t = 0, material = M.Metal, fine = true })
		end
	end
	-- fangs of rose glass break through the mirror round it
	for i = 0, 9 do
		local a = i / 10 * TAU + 0.3
		local d = 62 + (i % 3) * 11
		local foot = groundAt(P, moon.at[1] + math.cos(a) * d, moon.at[3] + math.sin(a) * d) - Vector3.new(0, 2, 0)
		local h = 17 + (i % 3) * 10
		Kit.spike(parent, foot, rise(flatAt(a, 0.35 + rand:NextNumber(0, 0.25)) + Vector3.yAxis), h, h * 0.3, if i % 2 == 0 then ROSE else VIOLET, { core = if i % 3 == 0 then C(224, 60, 110) else nil })
	end
end

-- A ship of the sky, stranded in the glass. The planks are gone, the ribs stand.
function SIGHTS.star_ship(place, P, _theme, rand, Kit)
	local parent, pos = place.folder, place.sight.pos
	for _, i in { 2, 4, 5 } do
		mirror(parent, P, i)
	end
	-- -Z is ahead
	local S = CFrame.new(pos.x - 2, P.groundY + OutlandsCelestial.mirrors.level - 4, pos.z + 4) * CFrame.Angles(0, -0.75, 0) * CFrame.Angles(0.09, 0, 0.2)
	local function at(x, y, z): Vector3
		return (S * CFrame.new(x, y, z)).Position
	end
	local keel = { { 30, 58 }, { 9, 50 }, { 1, 30 }, { 0, 0 }, { 2, -28 }, { 12, -48 }, { 34, -62 }, { 50, -64 } } -- up, ahead
	for i = 1, #keel - 1 do
		beam(parent, at(0, keel[i][1], keel[i][2]), at(0, keel[i + 1][1], keel[i + 1][2]), 4, 5, NIGHT, M.Marble, { name = "Keel" })
	end
	local function half(z: number): number -- how wide the hull is
		return 17 * math.sqrt(math.max(0, 1 - (z / 62) ^ 2)) + 1.5
	end
	for i = 0, 8 do -- the ribs, one side of some broken off
		local z = 46 - i * 11
		local w, low = half(z), if math.abs(z) > 36 then 6 else 1
		for _, s in { -1, 1 } do
			local whole = not (s == 1 and (i == 3 or i == 4)) and not (s == -1 and i == 6)
			beam(parent, at(0, low, z), at(s * w * 0.8, low + 7, z), 2, 2.6, WHITE, M.Marble, { name = "Rib" })
			beam(parent, at(s * w * 0.8, low + 6.4, z), if whole then at(s * w, 29, z) else at(s * w * 0.9, 15, z), 1.9, 2.4, WHITE, M.Marble, { name = "Rib" })
		end
	end
	for _, s in { -1, 1 } do -- the rail, and what is left of the planks
		for i, span in { { 46, 24, 29 }, { 24, 2, 29 }, { -20, -42, 29 }, { 46, 13, 20 }, { -9, -42, 19 } } do
			if not (s == 1 and i == 2) then
				beam(parent, at(s * half(span[1]), span[3], span[1]), at(s * half(span[2]), span[3], span[2]), 1.2, if i > 3 then 5 else 2.2, if i > 3 then NIGHT else BRASS, if i > 3 then M.Marble else M.Metal, { name = "Plank" })
			end
		end
	end
	-- the sun it followed, at the bow
	local bow = at(0, 47, -66)
	for i = 0, 6 do
		Kit.spike(parent, bow, S.Rotation * CFrame.Angles(0, 0, (i - 3) * 0.62), if i % 2 == 1 then 20 else 13, 5, BRASS, { t = 0, material = M.Metal })
	end
	light(ball(parent, CFrame.new(bow), Vector3.one * 7, GOLD, M.Neon, { deco = true, name = "Figurehead" }), C(255, 210, 140), 1, 46)
	-- three masts and torn sails of glass
	for i, mast in { { 28, 62, 0.1 }, { -2, 84, -0.06 }, { -30, 46, -0.2 } } do
		local M0 = S * CFrame.new(0, 2, mast[1]) * CFrame.Angles(mast[3], 0, 0)
		upCyl(parent, M0 * CFrame.new(0, mast[2] / 2, 0), mast[2], 3.4 - i * 0.2, NIGHT, M.Marble, { name = "Mast" })
		local top, wide = mast[2] * 0.9, mast[2] * 0.36
		beam(parent, (M0 * CFrame.new(-wide, top, 0)).Position, (M0 * CFrame.new(wide, top + 3, 0)).Position, 1.6, 1.6, BRASS, M.Metal)
		for _, s in { -1, 1 } do
			if i < 3 or s == 1 then
				local a, b, c = M0 * CFrame.new(s * wide, top + s * 1.5, 0), M0 * CFrame.new(s * 2, top, 0), M0 * CFrame.new(s * (wide * rand:NextNumber(0.4, 0.7)), top * 0.38, 7)
				triangle(parent, a.Position, b.Position, c.Position, (M0 * CFrame.new(0, top * 0.6, -30)).Position, 0.5, if s == 1 then C(206, 60, 110) else C(150, 60, 190), M.Glass, { t = 0.3, deco = true, name = "Sail" })
			end
		end
	end
end

function SIGHTS.sky_isles(place, P, _theme, rand, Kit)
	local parent = place.folder
	mirror(parent, P, 3)
	mirror(parent, P, 7)
	local glass = OutlandsCelestial.mirrors.level
	for i, isle in OutlandsCelestial.sky do
		local top, r = placeOf(P, isle), isle[4]
		-- under it a root of rose crystal
		for k = 0, if i < 4 then 2 else 1 do
			local a = k / 3 * TAU + i
			Kit.spike(parent, top + flatAt(a, r * 0.3) - Vector3.new(0, r * 1.9, 0), rise(flatAt(a, 0.3) - Vector3.yAxis), r * (1.5 - k * 0.3), r * 0.42, if k == 1 then VIOLET else ROSE, { core = if k == 0 then C(224, 60, 110) else nil })
		end
		-- on it a ruin
		if i == 1 or i == 2 then
			for k = 0, 2 do
				local a = k * 2.1 + i
				column(parent, top + flatAt(a, r * 0.45), CFrame.Angles(rand:NextNumber(-0.08, 0.08), a, rand:NextNumber(-0.08, 0.08)), 13 + k * 5, k == 2)
			end
		end
		-- light runs down from its rim into the lake
		if i <= 3 then
			local a = i * 2.4
			local lip = top + flatAt(a, r * 0.86) - Vector3.new(0, 1, 0)
			local down = Vector3.new(lip.X, P.groundY + glass, lip.Z) + flatAt(a, 5)
			for k, w in { r * 0.42, r * 0.16 } do
				local cf = CFrame.lookAt((lip + down) / 2 + flatAt(a, k * 0.5), down, flatAt(a, 1))
				part(parent, cf, Vector3.new(w, 0.5, (down - lip).Magnitude), if k == 1 then C(196, 70, 130) else C(170, 30, 90), if k == 1 then M.Glass else M.Neon, { t = if k == 1 then 0.4 else 0.6, deco = true, name = "Fall" })
			end
			upCyl(parent, CFrame.new(down + Vector3.new(0, 0.1, 0)), 0.2, r * 0.9, C(170, 30, 90), M.Neon, { t = 0.6, deco = true })
			if i == 1 then
				light(anchor(parent, CFrame.new(down + Vector3.new(0, 6, 0)), nil, "FallLight"), C(255, 150, 190), 1, 50)
			end
		end
	end
end

---- north-west
-- A ring as wide as an arena, upright and half sunk: one flies through.
function SIGHTS.broken_ring(place, _P, _theme, rand, Kit)
	local parent, mid = place.folder, V(place.sight.flats[1].pos)
	local R = 58
	local F = CFrame.new(mid + Vector3.new(0, 42, 0)) * CFrame.Angles(0, 0.5, 0) * CFrame.Angles(-0.16, 0, 0.1)
	local n = 22
	for i = 0, n - 1 do
		if i ~= 3 and i ~= 4 and i ~= 9 then
			local a0, a1 = i / n * TAU, (i + 1) / n * TAU
			local long = R * TAU / n
			arc(parent, F, R, a0, a1, 1, Vector3.new(long + 1.4, 9, 13), if i % 2 == 0 then MARBLE else WHITE, M.Marble, { name = "GreatRing" })
			arc(parent, F, R + 5.4, a0, a1, 1, Vector3.new(long * 0.8, 3, 7), C(112, 92, 160), M.Marble)
			if i % 3 ~= 1 then
				arc(parent, F, R - 4.8, a0, a1, 1, Vector3.new(long * 0.55, 0.8, 2.4), if i % 2 == 0 then C(110, 60, 235) else GOLD, M.Neon, { deco = true })
			end
		end
	end
	for _, a in { 0.35, 0.8, 2.05, 2.9 } do -- horns on its back
		local foot = F * CFrame.new(math.cos(a) * (R + 5), math.sin(a) * (R + 5), 0)
		Kit.spike(parent, foot.Position, foot.Rotation * CFrame.Angles(0, 0, a - PI / 2 + 0.3), 19, 9, C(112, 92, 160), { t = 0, material = M.Marble, fine = true })
	end
	-- the pieces that fell
	for i, p in { { -36, 30, 0.4 }, { -20, 41, 1.5 }, { 34, 24, 2.3 } } do
		part(parent, CFrame.new(mid + Vector3.new(p[1], 3, p[2])) * CFrame.Angles(0.3 * i, p[3], 0.22), Vector3.new(17, 9, 13), if i == 2 then WHITE else MARBLE, M.Marble)
	end
	light(anchor(parent, F * CFrame.new(0, -26, 9), nil, "RingLight"), C(170, 140, 255), 1, 60)
end

-- The sword that felled the god, thrown into the mountain. Its edge still glows.
function SIGHTS.god_sword(place, P, _theme, rand, Kit)
	local parent, foot = place.folder, V(place.sight.flats[1].pos)
	local K = CFrame.new(foot - Vector3.new(0, 6, 0)) * CFrame.Angles(0, 0.75, 0) * CFrame.Angles(0.12, 0, 0.24)
	local STEEL = C(176, 188, 214)
	blade(parent, K, 0, 30, 14, 4.4, STEEL)
	blade(parent, K * CFrame.new(0.7, 0, 0) * CFrame.Angles(0, 0, -0.012), 30.8, 58, 15.4, 4.8, STEEL)
	blade(parent, K * CFrame.new(0.2, 0, 0), 58.8, 80, 17, 5.2, STEEL)
	for _, h in { -1, 1 } do
		part(parent, K * CFrame.new(0.4, 42, h * 2.3), Vector3.new(1.5, 68, 1), C(60, 90, 235), M.Neon, { deco = true, name = "Fuller" })
	end
	for _, y in { 30.4, 58.4 } do -- where it cracked
		part(parent, K * CFrame.new(0.5, y, 0) * CFrame.Angles(0, 0, 0.3), Vector3.new(13, 0.9, 3.4), GOLD, M.Neon, { deco = true })
	end
	for _, s in { -1, 1 } do -- the guard: two wings of brass
		Kit.spike(parent, (K * CFrame.new(-s * 3, 80, 0)).Position, K.Rotation * CFrame.Angles(0, 0, -s * 1.32), 33, 9, BRASS, { t = 0, material = M.Metal, fine = true })
		Kit.spike(parent, (K * CFrame.new(s * 5, 82, 0)).Position, K.Rotation * CFrame.Angles(0, 0, -s * 0.8), 17, 6, BRASS, { t = 0, material = M.Metal })
	end
	ball(parent, K * CFrame.new(0, 82, 0), Vector3.one * 9, BRASS, M.Metal)
	ball(parent, K * CFrame.new(0, 82, 2.8), Vector3.one * 5.4, C(60, 90, 235), M.Neon, { deco = true })
	upCyl(parent, K * CFrame.new(0, 93, 0), 18, 4.4, NIGHT, M.Marble, { name = "Grip" })
	for i = 0, 3 do
		upCyl(parent, K * CFrame.new(0, 87.5 + i * 3.9, 0), 0.9, 5.3, BRASS, M.Metal, { deco = true })
	end
	Kit.spike(parent, (K * CFrame.new(0, 101, 0)).Position, K.Rotation, 9, 8, BRASS, { t = 0, material = M.Metal, fine = true })
	-- the ground it broke: slabs thrown up all round, light in the cracks
	for i = 0, 8 do
		local a = i / 9 * TAU + 0.2
		local d = 15 + (i % 3) * 6
		local g = groundAt(P, foot.X - P.center.x + math.cos(a) * d, foot.Z - P.center.z + math.sin(a) * d)
		Kit.spike(parent, g - Vector3.new(0, 3, 0), rise(flatAt(a, 0.9) + Vector3.yAxis), 15 + (i % 3) * 7, 9, if i % 2 == 0 then MARBLE else C(112, 92, 160), { t = 0, material = M.Marble, solid = true })
		if i % 2 == 0 then
			local p, q = g + Vector3.new(0, 0.2, 0), groundAt(P, foot.X - P.center.x + math.cos(a + 0.3) * 5, foot.Z - P.center.z + math.sin(a + 0.3) * 5) + Vector3.new(0, 0.2, 0)
			beam(parent, p, q, rand:NextNumber(0.9, 1.6), 0.5, GOLD, M.Neon, { deco = true, name = "Crack" })
		end
	end
	light(anchor(parent, CFrame.new(foot + Vector3.new(0, 14, 12)), nil, "SwordLight"), C(160, 180, 255), 1, 56)
end

-- Stairs that wind up into the empty sky, to a door with nothing behind it but stars.
function SIGHTS.lost_stairs(place, _P, _theme, rand, Kit)
	local parent, mid = place.folder, V(place.sight.flats[1].pos)
	local STEPS, RISE, TURN = 42, 1.65, 0.3
	for i = 0, STEPS - 1 do
		local cf = CFrame.new(mid + Vector3.new(0, 0.9 + i * RISE, 0)) * CFrame.Angles(0, -i * TURN, 0)
		part(parent, cf * CFrame.new(17, -1, 0), Vector3.new(18, 2.4, 8.2), if i % 3 == 0 then WHITE elseif i % 3 == 1 then MARBLE else SHADE, M.Marble, { name = "Stair" })
	end
	local top = STEPS * RISE
	for i, drum in { { 0, 15, 15 }, { 15, 34, 13.5 }, { 34, 50, 12 }, { 53, top + 1, 11 } } do -- the column in the middle, one drum has slipped
		upCyl(parent, CFrame.new(mid + Vector3.new(if i == 3 then 0.8 else 0, (drum[1] + drum[2]) / 2 - 1, 0)), drum[2] - drum[1], drum[3], if i % 2 == 0 then SHADE else MARBLE, M.Marble)
	end
	-- the landing and the door
	local L = CFrame.new(mid + Vector3.new(0, top, 0)) * CFrame.Angles(0, -(STEPS + 1) * TURN, 0) * CFrame.new(20, 0, 0)
	part(parent, L * CFrame.new(1, -1.2, -3), Vector3.new(24, 2.8, 18), MARBLE, M.Marble, { name = "Landing" })
	local D = L * CFrame.new(2, 0, -8)
	for _, s in { -1, 1 } do
		upCyl(parent, D * CFrame.new(s * 7.4, 9, 0), 18, 3.6, WHITE, M.Marble)
		part(parent, D * CFrame.new(s * 7.4, 18.8, 0), Vector3.new(5, 1.8, 5), BRASS, M.Metal)
	end
	arc(parent, D * CFrame.new(0, 19, 0), 7.4, 0, PI, 6, Vector3.new(4.6, 3, 4), WHITE, M.Marble)
	part(parent, D * CFrame.new(0, 9.5, 0), Vector3.new(11.4, 19, 0.5), C(16, 12, 44), M.Glass, { refl = 0.2, deco = true, name = "Door" })
	for i = 0, 8 do
		ball(parent, D * CFrame.new(rand:NextNumber(-5, 5), 2 + i * 2, 0.4), Vector3.one * rand:NextNumber(0.4, 1.1), if i % 3 == 0 then GOLD else C(150, 170, 255), M.Neon, { deco = true })
	end
	light(anchor(parent, D * CFrame.new(0, 9, 4), nil, "DoorLight"), C(170, 170, 255), 1, 40)
	-- two arches left of a bridge
	for i = 2, 3 do
		local at = V(place.sight.flats[i].pos)
		local A = CFrame.lookAt(at, Vector3.new(mid.X, at.Y, mid.Z)) * CFrame.Angles(0, PI / 2 + 0.3, 0)
		local h = if i == 2 then 32 else 22
		for _, s in { -1, 1 } do
			part(parent, A * CFrame.new(s * 11, h / 2 - 1.5, 0), Vector3.new(5, h + 3, 7), if s == 1 then MARBLE else WHITE, M.Marble)
		end
		for k = 0, 6 do
			if i == 2 or k > 1 then
				arc(parent, A * CFrame.new(0, h, 0), 11, k / 7 * PI, (k + 1) / 7 * PI, 1, Vector3.new(5.8, 5, 7), if k % 2 == 0 then MARBLE else SHADE, M.Marble)
			end
		end
		Kit.spike(parent, (A * CFrame.new(0, h + 11, 0)).Position, A.Rotation * CFrame.Angles(0, 0, 0.1), 15, 5, BRASS, { t = 0, material = M.Metal })
	end
end

---- north-east
-- Crystals as high as towers, grown from one root.
function SIGHTS.star_spires(place, P, _theme, rand, Kit)
	local parent, mid = place.folder, V(place.sight.flats[1].pos)
	for i, s in { { 0.4, 3, 0.07, 112, 21 }, { 1.9, 13, 0.26, 84, 16 }, { 3.3, 14, 0.36, 66, 13 }, { 4.5, 13, 0.22, 92, 16 }, { 5.6, 17, 0.5, 50, 11 } } do
		Kit.spike(parent, mid + flatAt(s[1], s[2]) - Vector3.new(0, 7, 0), rise(flatAt(s[1], s[3]) + Vector3.yAxis), s[4], s[5], if i % 2 == 1 then SKY else VIOLET, { fine = true, core = if i % 2 == 1 then STAR else C(110, 60, 235), solid = true })
	end
	for i = 0, 9 do
		local a = i / 10 * TAU + rand:NextNumber(-0.15, 0.15)
		local d = 27 + (i % 3) * 8
		local g = groundAt(P, mid.X - P.center.x + math.cos(a) * d, mid.Z - P.center.z + math.sin(a) * d) - Vector3.new(0, 3, 0)
		local h = 14 + (i * 7 % 4) * 8
		Kit.spike(parent, g, rise(flatAt(a, 0.55) + Vector3.yAxis), h, h * 0.3, if i % 3 == 0 then C(24, 150, 190) elseif i % 3 == 1 then SKY else VIOLET, { core = if i % 5 == 0 then STAR else nil })
	end
	light(anchor(parent, CFrame.new(mid + Vector3.new(16, 16, 16)), nil, "SpireLight"), C(130, 170, 255), 1, 60)
end

function SIGHTS.comet(place, P, _theme, rand, Kit)
	local parent, furrow = place.folder, OutlandsCelestial.furrow
	local heart = placeOf(P, { 868, 2, -874 })
	local from = furrow[1]
	local back = Vector3.new(P.center.x + from[1] - heart.X, 0, P.center.z + from[2] - heart.Z).Unit
	local side = back:Cross(Vector3.yAxis)
	-- its tail froze in the moment it struck: long needles that stream back over the furrow
	for i, q in { { 0, 0.62, 96, 17 }, { 0.24, 0.4, 78, 13 }, { -0.26, 0.45, 82, 13 }, { 0.5, 0.75, 58, 11 }, { -0.52, 0.82, 54, 11 }, { 0.08, 1.1, 62, 12 }, { -0.12, 0.24, 66, 10 }, { 0.75, 0.4, 40, 9 }, { -0.8, 0.45, 38, 9 } } do
		Kit.spike(parent, heart - back * 6 + side * q[1] * 14, rise(back + side * q[1] + Vector3.yAxis * q[2]), q[3], q[4], if i % 3 == 0 then VIOLET elseif i % 3 == 1 then C(120, 200, 240) else SKY, { fine = i < 4, core = if i < 7 then STAR else nil })
	end
	for i = 0, 6 do -- the ice that burst out in front
		local a = (i / 6 - 0.5) * 2.6
		local dir = (-back * math.cos(a) + side * math.sin(a))
		Kit.spike(parent, heart + dir * 9 - Vector3.new(0, 4, 0), rise(dir + Vector3.yAxis * (0.35 + (i % 3) * 0.3)), 18 + (i % 3) * 8, 8, if i % 2 == 0 then C(150, 214, 240) else SKY, { solid = true })
	end
	local glow = ball(parent, CFrame.new(heart + Vector3.new(0, 7, 0)) * rise(back + Vector3.yAxis * 0.7), Vector3.new(9, 22, 9), STAR, M.Neon, { deco = true, name = "Core" })
	light(glow, C(140, 200, 255), 1, 60)
	sparkles(glow, C(150, 210, 255), 14, 9, 3, 1.4)
end

-- The floor of the rift is glass, and under it are the stars.
function SIGHTS.star_rift(place, P, _theme, rand, Kit)
	local parent, fault = place.folder, OutlandsCelestial.fault
	for i = 1, #fault - 1 do
		local a, b = placeOf(P, { fault[i][1], fault[i][3], fault[i][2] }), placeOf(P, { fault[i + 1][1], fault[i + 1][3], fault[i + 1][2] })
		local cf, long = CFrame.lookAt((a + b) / 2, b), (b - a).Magnitude
		part(parent, cf * CFrame.new(0, 0.5 + i * 0.12, 0), Vector3.new(66, 1, long + 22), C(10, 8, 30), M.Glass, { t = 0.04, refl = 0.24, shadow = false, name = "Night" })
		for k = 1, 11 do -- stars, small and large, thicker along the middle
			local x = (rand:NextNumber() ^ 1.6) * 24 * (if k % 2 == 0 then 1 else -1)
			local d = if k == 1 then 4.6 else rand:NextNumber(0.7, 2.2)
			ball(parent, cf * CFrame.new(x, 1.1 + i * 0.12, rand:NextNumber(-0.5, 0.5) * long), Vector3.new(d, 0.35, d), if k % 4 == 0 then C(224, 60, 110) elseif k % 4 == 1 then GOLD else C(110, 150, 255), M.Neon, { deco = true, name = "RiftStar" })
		end
		-- crystals that grow out of the walls, over whoever flies through
		for _, s in { -1, 1 } do
			local foot = (cf * CFrame.new(s * 33, 6 + (i % 2) * 5, (i % 3 - 1) * long * 0.25)).Position
			Kit.spike(parent, foot, rise(cf.RightVector * -s * 0.8 + Vector3.yAxis), 28 - i * 2, 7, if s == 1 then SKY else VIOLET, { core = if i % 2 == 1 then STAR else nil })
		end
		if i == 2 or i == 3 then
			light(anchor(parent, cf * CFrame.new(0, 7, 0), nil, "RiftLight"), C(140, 160, 255), 1, 55)
		end
	end
end

-- Only a big shape throws a shadow: a plate, a drum or a step costs as much for it as a tower. NodeBuilder decides for the
-- minerals.
local SHADOW = 10
local function calm(folder)
	for _, d in folder:GetDescendants() do
		if d:IsA("BasePart") and d.CastShadow and not d:FindFirstAncestor("Nodes") then
			local x, y, z = d.Size.X, d.Size.Y, d.Size.Z
			d.CastShadow = x + y + z - math.max(x, y, z) - math.min(x, y, z) >= SHADOW
		end
	end
end
for id, make in SIGHTS do
	SIGHTS[id] = function(place, ...)
		make(place, ...)
		calm(place.folder)
	end
end

-- Each region with numbers of its own from a fixed seed, so that no change in one moves anything in another.
local REGIONS = {
	{ id = "fallen_temple", build = temple, seed = 9101 },
	{ id = "star_garden", build = garden, seed = 9102 },
	{ id = "floating_steps", build = steps, seed = 9103 },
	{ id = "moon_craters", build = craters, seed = 9104 },
}
function RegionsCelestial.build(places, P, theme, _rand, Kit)
	for _, region in REGIONS do
		if places[region.id] then
			region.build(places[region.id], P, theme, Random.new(region.seed), Kit)
			calm(places[region.id].folder)
		end
	end
end

return RegionsCelestial
