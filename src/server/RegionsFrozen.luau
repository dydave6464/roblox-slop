-- What stands in the four regions of the Frozen Planet: Glacier Wall, Aurora Peaks, Robot Graveyard and Frozen
-- Sea. The ground itself (wall, gorge, tunnel, mountains, craters, waves) is in shared/OutlandsFrozen.
local Shared = game:GetService("ReplicatedStorage").Shared
local Assets = require(Shared.Assets)
local Layout = require(Shared.Layout)
local OutlandsFrozen = require(Shared.OutlandsFrozen)
local Parts = require(script.Parent.WorldParts)

local RegionsFrozen = {}

local PI = math.pi
local TAU = math.pi * 2
local C = Color3.fromRGB
local M = Enum.Material
local V, part, ball, upCyl, light, sparkles, anchor = Parts.V, Parts.part, Parts.ball, Parts.upCyl, Parts.light, Parts.sparkles, Parts.anchor

local ICE, PALE, SNOW = C(120, 184, 226), C(172, 212, 236), C(196, 212, 230)
local DEEP_BLUE, DEEP_GREEN, DEEP_VIOLET = C(10, 96, 215), C(10, 190, 110), C(96, 40, 220) -- Neon shows far paler

-- Where 0, 0, 0 of the numbers in OutlandsFrozen lies for a region: the planet's middle, or beside it once the
-- region has been moved outward as a whole. What stands in a region is measured from here only.
local function originOf(region): Vector3
	for _, own in OutlandsFrozen.regions do
		if own.id == region.id then
			local mark = own.landmark
			return V(region.landmark.pos) - Vector3.new(mark[1], mark[3], mark[2])
		end
	end
	error("RegionsFrozen: no region " .. region.id)
end

-- The ground under a point (x, z) of a region, in the world.
local function groundAt(P, origin: Vector3, x: number, z: number): Vector3
	local wx, wz = origin.X + x, origin.Z + z
	return Vector3.new(wx, Layout.groundHeight(P.id, wx, wz), wz)
end

-- A block between two points, `w` wide and `h` high; `up`: where its upper side looks.
local function bar(parent, a: Vector3, b: Vector3, w: number, h: number, color: Color3, material, o)
	local up = if o and o.up then o.up else Vector3.yAxis
	if math.abs((b - a).Unit:Dot(up)) > 0.98 then
		up = Vector3.xAxis
	end
	return part(parent, CFrame.lookAt((a + b) / 2, b, up), Vector3.new(w, h, (b - a).Magnitude), color, material, o)
end

-- A round rod between two points.
local function rod(parent, a: Vector3, b: Vector3, d: number, color: Color3, material, o)
	return upCyl(parent, CFrame.lookAt((a + b) / 2, b, if math.abs((b - a).Unit.Y) > 0.98 then Vector3.xAxis else Vector3.yAxis) * CFrame.Angles(PI / 2, 0, 0), (b - a).Magnitude, d, color, material, o)
end

-- The rotation that turns a spike's axis (up) toward `to`.
local function along(from: Vector3, to: Vector3): CFrame
	local away = (to - from).Unit
	return CFrame.lookAt(Vector3.zero, away, if math.abs(away.Y) > 0.98 then Vector3.xAxis else Vector3.yAxis).Rotation * CFrame.Angles(-PI / 2, 0, 0)
end

-- A needle from one point to another.
local function thorn(Kit, parent, from: Vector3, to: Vector3, w: number, color: Color3, o)
	return Kit.spike(parent, from, along(from, to), (to - from).Magnitude, w, color, o)
end

local function rope(from: any, fromAt: Vector3, to: any, toAt: Vector3, width: number, color: Color3)
	local beam = Instance.new("Beam")
	for i, one in { { from, fromAt }, { to, toAt } } do
		local hold = Instance.new("Attachment")
		hold.Name = "Rope"
		hold.CFrame = CFrame.new(one[1].CFrame:PointToObjectSpace(one[2]))
		hold.Parent = one[1]
		if i == 1 then
			beam.Attachment0 = hold
		else
			beam.Attachment1 = hold
		end
	end
	beam.Width0, beam.Width1 = width, width
	beam.FaceCamera = true
	beam.Segments = 1
	beam.Color = ColorSequence.new(color)
	beam.Transparency = NumberSequence.new(0)
	beam.Parent = from
end

-- A band of aurora between two places: it faces the camera and needs no script. `hold`: a part without a turn.
local function curtain(hold, from: Vector3, to: Vector3, w0: number, w1: number, bend: number, low: Color3, high: Color3)
	local ends, middle = {}, hold.CFrame.Position
	local flat = (to - from) * Vector3.new(1, 0, 1)
	for k, where in { from, to } do
		local a = Instance.new("Attachment")
		a.Name = "End"
		a.CFrame = CFrame.lookAt(where - middle, where - middle + flat) * CFrame.Angles(0, PI / 2 + math.sign(bend) * (if k == 1 then 0.5 else -0.5), 0)
		a.Parent = hold
		ends[k] = a
	end
	local b = Instance.new("Beam")
	b.Name = "Curtain"
	b.Attachment0, b.Attachment1 = ends[1], ends[2]
	b.Width0, b.Width1 = w0, w1
	b.CurveSize0, b.CurveSize1 = math.abs(bend), math.abs(bend)
	b.Segments = 20
	b.FaceCamera = true
	b.LightEmission = 1
	b.LightInfluence = 0
	b.Texture = Assets.textures.cloud_soft
	b.TextureMode = Enum.TextureMode.Stretch
	b.TextureLength = 1
	b.TextureSpeed = 0
	b.Color = ColorSequence.new(low, high)
	b.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.5),
		NumberSequenceKeypoint.new(0.3, 0.3),
		NumberSequenceKeypoint.new(0.75, 0.5),
		NumberSequenceKeypoint.new(1, 1),
	})
	b.Parent = hold
end

---------------------------------------------------------------- Glacier Wall
-- The wall has a face: a mouth full of ice fangs, two hollow eyes with a cold light far back in them, and a
-- crown of blades. The tunnel starts in the mouth.
local function wall(place, P, _theme, rand, Kit)
	local parent = place.folder
	local base = originOf(place.region)
	local out = Vector3.new(1, 0, 1).Unit -- from the wall toward the heartland
	local side = Vector3.new(1, 0, -1).Unit
	local function at(s: number, y: number, depth: number): Vector3 -- along the wall, up, and studs from the planet's middle
		return base - out * depth + side * s + Vector3.new(0, y, 0)
	end
	-- upper fangs, longest at the corners, rooted in the lip and leaning out of it; lower ones beside the way
	for _, f in { { -19, 24, 11, 5, 353 }, { -13, 30, 21, 6.5, 357 }, { -6.5, 33, 11, 4.5, 359 }, { 0, 34, 14, 5, 359 }, { 6, 33, 9, 4.5, 359 }, { 12.5, 30, 23, 6.5, 356 }, { 19, 24, 12, 5, 354 } } do
		local foot = at(f[1], f[2] + 5, f[5])
		local long = f[4] > 6
		thorn(Kit, parent, foot, foot + Vector3.new(0, -f[3] - 5, 0) + out * (f[3] * 0.3 + rand:NextNumber(5, 7)), f[4] + 0.6, PALE, { fine = long, t = 0.1, core = if long then DEEP_BLUE else nil })
	end
	for _, f in { { -20, 13, 6 }, { -14.5, 8, 4 }, { 15, 9, 4.5 }, { 20.5, 14, 6 } } do
		local foot = at(f[1], -1.5, 334)
		thorn(Kit, parent, foot, foot + Vector3.new(0, f[2] + 1.5, 0) - side * f[1] * 0.12 + out, f[3], ICE, { fine = true, t = 0.1, solid = true })
	end
	-- eyes: a splinter of light in each socket, under a heavy brow
	for _, s in { -1, 1 } do
		local middle = at(s * 20, 45, 358)
		local eye = Kit.spike(parent, middle + side * s * 6 + Vector3.new(0, 2.6, 0), along(Vector3.zero, side * -s * 12 + Vector3.new(0, -4.5, 0)), 13, 4.6, DEEP_BLUE, { fine = true, material = M.Neon, t = 0 })
		light(eye, C(70, 160, 255), 3, 34)
		thorn(Kit, parent, middle + side * s * 17 + Vector3.new(0, 14, 0) + out * 6, middle - side * s * 11 + Vector3.new(0, 1.5, 0) + out * 10, 9, PALE, { fine = true, t = 0.05 })
	end
	-- the crown, leaning forward over it
	for _, b in { { -36, 30, 9, -0.42 }, { -17, 40, 10, -0.18 }, { 3, 33, 9, 0.05 }, { 20, 42, 10.5, 0.2 }, { 39, 28, 8.5, 0.46 } } do
		local foot = at(b[1], 50, 366)
		thorn(Kit, parent, foot, foot + side * b[4] * b[2] + Vector3.new(0, b[2], 0) + out * b[2] * 0.3, b[3], ICE, { fine = true, t = 0.12, core = if math.abs(b[1]) < 30 and b[1] ~= 3 then DEEP_BLUE else nil })
	end
	-- the hall behind the mouth: icicles from its vault, and lit ice that grows out of its walls
	local hall = base + Vector3.new(-276, 0, -274)
	for i = 0, 4 do
		local a = i / 5 * TAU + 0.5
		local foot = hall + Vector3.new(math.cos(a) * 9, 25.5, math.sin(a) * 9)
		thorn(Kit, parent, foot, foot - Vector3.new(0, rand:NextNumber(8, 13), 0), 3.4, PALE, { t = 0.1 })
	end
	for i, a in { 0.1, 2.2, 5.3 } do
		local foot = hall + Vector3.new(math.cos(a) * 20, -1, math.sin(a) * 20)
		for k = -1, 1 do
			local up = Vector3.new(-math.cos(a) * 0.5 - math.sin(a) * k * 0.55, 1, -math.sin(a) * 0.5 + math.cos(a) * k * 0.55)
			local shard = thorn(Kit, parent, foot, foot + up.Unit * (13 - 4 * math.abs(k)), 4.5, ICE, { core = if k == 0 then DEEP_BLUE else nil })
			if k == 0 and i > 1 then
				light(shard, C(90, 180, 255), 1.6, 40)
			end
		end
	end
	-- a bridge over the gorge, from one half of the wall to the other
	local a, b = groundAt(P, base, -224.2, -313.2), groundAt(P, base, -192.6, -332.4) -- the edges of the gorge
	Kit.bridge(parent, a + Vector3.new(0, 0.4, 0), b + Vector3.new(0, 0.4, 0), { width = 7, sag = 2.5, color = C(92, 78, 70), rope = C(150, 158, 170) })
end

---------------------------------------------------------------- Aurora Peaks
-- Two horns of ice on the highest summit; between them hangs the heart the aurora comes out of.
local SLIDE_OVER = 1.4 -- studs; over the ground, so that no snow stands in it
local CURTAINS = { -- from the horns to (x, y, z) of the planet, how wide, how it bends, colours
	{ { 420, 210, -60 }, 70, 90, C(40, 255, 150), C(40, 150, 235) },
	{ { 60, 225, -330 }, 80, -100, C(50, 245, 170), C(120, 70, 240) },
	{ { 330, 250, -430 }, 64, 60, C(120, 80, 245), C(40, 235, 160) },
	{ { 150, 190, -150 }, 56, 80, C(60, 255, 140), C(50, 120, 240) },
}
local function peaks(place, _P, _theme, _rand, Kit)
	local parent = place.folder
	local origin, top = originOf(place.region), V(place.region.landmark.pos)
	-- they stand across the view from the heartland
	local toward = (origin - top) * Vector3.new(1, 0, 1)
	local F = CFrame.lookAt(top, top + toward)
	for _, s in { -1, 1 } do
		local last, lastW = nil, 0
		for i = 0, 7 do
			local t = i / 7
			local a = -1.15 + t * 2.35 -- the angle on a ring that is higher than it is wide
			local at = (F * CFrame.new(s * (math.cos(a) * 17 - 1), 21 + math.sin(a) * 24, -5 * t * t)).Position
			if last then
				local w = lastW
				local on = last + (last - at).Unit * 1.5
				if i == 7 then
					thorn(Kit, parent, on, at + (at - last) * 0.6, w * 1.5, PALE, { fine = true, t = 0.08 })
				else
					-- each piece ends wider than the next begins, like the horn of a goat
					bar(parent, on, at, w, w * 0.8, if i % 2 == 0 then ICE else PALE, M.Glass, { t = 0.12, refl = 0.08, up = F.LookVector })
					bar(parent, on, at, w * 0.4, w * 0.86, if i > 3 then DEEP_VIOLET else DEEP_GREEN, M.Neon, { deco = true, up = F.LookVector })
				end
			end
			last, lastW = at, 8.5 - i * 0.85
		end
		-- shards round its foot
		for k = 0, 2 do
			local foot = (F * CFrame.new(s * (7 + k * 2.4), -1, 8 - k * 4)).Position
			thorn(Kit, parent, foot, foot + F.RightVector * s * (3 + k) + Vector3.new(0, 12 - k * 2.5, 0) + F.LookVector * (k - 1) * 3, 4, ICE, { solid = true })
		end
	end
	local heart = Instance.new("Model")
	heart.Name = "AuroraHeart"
	local at = (F * CFrame.new(0, 24, 0)).Position
	local body = Kit.spike(heart, at, CFrame.new(), 11, 6, C(90, 240, 190), { fine = true, core = DEEP_GREEN, t = 0.25 })
	Kit.spike(heart, at, CFrame.Angles(PI, 0, 0), 8, 6, C(90, 240, 190), { fine = true, core = DEEP_VIOLET, t = 0.25 })
	heart.PrimaryPart = body
	heart.Parent = parent
	Kit.floater(heart, 1.6, 9)
	light(body, C(80, 255, 170), 3, 60)
	-- the lights: a few wide bands that face the camera, without a script
	local hold = anchor(parent, CFrame.new(at), nil, "Aurora")
	for _, c in CURTAINS do
		curtain(hold, at + Vector3.new(0, 6, 0), origin + Vector3.new(c[1][1], c[1][2], c[1][3]), 10, c[2], c[3], c[4], c[5])
	end
	-- snow that the wind tears off the summit
	sparkles(anchor(parent, CFrame.new(top + Vector3.new(0, 2, 0)), Vector3.new(20, 1, 20), "Drift"), C(214, 230, 246), 8, 9, 4, 1.4).Acceleration = Vector3.new(6, 1, 3)
	-- the slide: gentle in the bends under the summit, fast on the mountain, slow where it runs out
	local points = {}
	for i, p in OutlandsFrozen.slide do
		points[i] = origin + Vector3.new(p[1], p[3] + (if i == 1 then 0.9 else SLIDE_OVER), p[2])
	end
	local run = Instance.new("Folder")
	run.Name = "SlideRun"
	run.Parent = parent
	local function speedAt(stretch: number): number
		return if stretch < 9 then 22 elseif stretch < #points - 2 then 46 else 20
	end
	Kit.slide(run, points, 9, speedAt, C(108, 178, 226), M.Glass)
	for i, one in run:GetChildren() do -- a floor and two walls for each stretch
		if one.Name ~= "Slide" then
			-- walls so high that no bend throws anybody out; they carry on whoever lands on them
			one.Name = "SlideWall"
			one.Size += Vector3.new(0, 2.8, 0)
			one.CFrame *= CFrame.new(0, 1.4, 0)
			one.Transparency = 0.45
			Kit.carry(one, speedAt((i - 1) // 3 + 1))
		end
	end
end

---------------------------------------------------------------- Robot Graveyard
local STEEL, PLATE, RUST, DARK = C(50, 56, 70), C(92, 104, 122), C(112, 74, 50), C(18, 22, 30)
local GLARE = C(200, 26, 10)
local R = M.CorrodedMetal
-- Rust hides every colour under its own, so only the rust itself is of it.
local function metalOf(color: Color3)
	return if color == RUST then R elseif color == PLATE then M.DiamondPlate else M.Metal
end

-- Armour round an axis: a ring of plates between two ovals. skip: plates that are gone.
local function armour(parent, F: CFrame, low, high, n: number, thick: number, color, skip)
	for i = 0, n - 1 do
		if not skip[i] then
			local function p(ring, k)
				local a = (k + 0.5) / n * TAU
				return (F * CFrame.new(math.cos(a) * ring[1], ring[3], math.sin(a) * ring[2])).Position
			end
			local a, b, c, d = p(low, i), p(low, i + 1), p(high, i), p(high, i + 1)
			local up = ((c + d) - (a + b)) / 2
			local across = ((b - a) + (d - c)) / 2
			local back = up:Cross(across).Unit
			local wide = math.max((b - a).Magnitude, (d - c).Magnitude)
			part(parent, CFrame.fromMatrix((a + b + c + d) / 4, across.Unit, back:Cross(across.Unit).Unit * -1), Vector3.new(wide, up.Magnitude + 0.8, thick), color(i), metalOf(color(i)))
		end
	end
end

-- The Harrower: a war machine that walked on eight legs and went down fighting, one leg still raised to
-- strike. From the middle of its body, x to its right, y over the crater, z to its back: hip, knee and foot, which
-- stands on the ground where it has no y. The seventh is torn off below the knee, the eighth is gone.
local LEGS = {
	{ { -12, 15, -13 }, { -30, 47, -30 }, { -42, nil, -52 } },
	{ { 12, 16, -13 }, { 30, 56, -30 }, { 22, 92, -62 } }, -- the raised one
	{ { -16, 15, -2 }, { -44, 60, -6 }, { -66, nil, -10 } },
	{ { 16, 16, 0 }, { 42, 66, 4 }, { 62, nil, 12 } },
	{ { -15, 15, 9 }, { -38, 72, 28 }, { -52, nil, 48 } },
	{ { 15, 15, 11 }, { 30, 38, 27 } },
	{ { -8, 14, 17 }, { -15, 64, 42 }, { -20, nil, 66 } },
}
local function harrower(parent, P, region, Kit)
	local origin, at = originOf(region), V(region.landmark.pos)
	local toward = (origin - at) * Vector3.new(1, 0, 1)
	local F = CFrame.lookAt(at, at + toward)
	local B = F * CFrame.new(0, 13, 0) * CFrame.Angles(-0.2, 0, 0.16) -- sunk to the front and to one side
	local function plate(i)
		return if i % 3 == 0 then PLATE elseif i % 3 == 1 then C(74, 84, 102) else STEEL
	end
	-- the body: belly, back, and the ridge on it; what is under the plates that are gone is black
	ball(parent, B, Vector3.new(29, 17, 42), DARK, M.Metal, { deco = true })
	armour(parent, B, { 11, 16, -8 }, { 18, 25, 1 }, 9, 1.6, plate, { [2] = true })
	armour(parent, B, { 18.4, 25.5, 0.6 }, { 10, 15, 10 }, 9, 1.8, plate, { [3] = true, [6] = true })
	part(parent, B * CFrame.new(0, 10.6, 0), Vector3.new(15, 1.6, 22), STEEL, metalOf(STEEL))
	for i = 0, 4 do -- spines along the back
		local foot = B * CFrame.new(0, 10, 13 - i * 6)
		Kit.spike(parent, foot.Position, foot.Rotation * CFrame.Angles(0.6, 0, 0), 15 - math.abs(i - 1) * 2, 4, if i % 2 == 0 then RUST else STEEL, { material = M.Metal, t = 0, solid = true })
	end
	for i = 0, 2 do -- ribs in the hole in its back
		local a = (3.6 + i * 0.35) / 9 * TAU
		bar(parent, (B * CFrame.new(math.cos(a) * 16, 1, math.sin(a) * 23)).Position, (B * CFrame.new(math.cos(a) * 9, 9, math.sin(a) * 14)).Position, 1, 1, RUST, R, { deco = true })
	end
	-- the head: a collar, one eye that still glows between two heavy lids, four dead ones, and jaws
	local H = B * CFrame.new(0, -1, -25) * CFrame.Angles(-0.05, 0, 0)
	local lying = CFrame.Angles(PI / 2, 0, 0)
	upCyl(parent, H * CFrame.new(0, 0, 3) * lying, 10, 17, STEEL, metalOf(STEEL))
	upCyl(parent, H * CFrame.new(0, 0, -2.4) * lying, 2, 13.4, DARK, M.Metal, { deco = true })
	local eye = upCyl(parent, H * CFrame.new(0, 0, -3) * lying, 1.6, 8, GLARE, M.Neon, { deco = true, name = "Eye" })
	light(eye, C(255, 70, 30), 4, 60)
	for _, s in { -1, 1 } do
		part(parent, H * CFrame.new(s * 4.4, 5.4, -3.6) * CFrame.Angles(0, 0, s * 0.42), Vector3.new(11, 5.4, 3), PLATE, metalOf(PLATE))
		part(parent, H * CFrame.new(s * 4, -5.8, -3.4) * CFrame.Angles(0, 0, s * -0.3), Vector3.new(9.5, 4, 3), STEEL, metalOf(STEEL))
		ball(parent, H * CFrame.new(s * 9.4, 3, -2), Vector3.one * 3.2, C(46, 22, 22), M.Glass, { deco = true })
		-- jaws: hooks in two pieces that close below the eye
		local a, b, c = (H * CFrame.new(s * 8, -4, 0)).Position, (H * CFrame.new(s * 13, -7, -10)).Position, (H * CFrame.new(s * 3, -10, -20)).Position
		bar(parent, a, b, 3.6, 4.4, RUST, R)
		thorn(Kit, parent, b - (c - b).Unit * 1.5, c, 5, PLATE, { fine = true, material = M.Metal, t = 0, solid = true })
	end
	-- legs
	for i, leg in LEGS do
		local function p(q)
			local w = (F * CFrame.new(q[1], q[2] or 0, q[3])).Position
			if q[2] then
				return w
			end
			return Vector3.new(w.X, Layout.groundHeight(P.id, w.X, w.Z) - 4, w.Z)
		end
		local hip, knee = p(leg[1]), p(leg[2])
		local out = (knee - hip).Unit
		local lift = (Vector3.yAxis - out * out.Y).Unit
		ball(parent, CFrame.new(hip), Vector3.one * 8.5, RUST, R, { deco = true })
		bar(parent, hip, knee, 4, 4.6, STEEL, metalOf(STEEL))
		bar(parent, hip:Lerp(knee, 0.16) + lift * 2.6, hip:Lerp(knee, 0.9) + lift * 3.4, 6.4, 1.6, if i % 2 == 0 then PLATE else C(74, 84, 102), metalOf(C(74, 84, 102)))
		if leg[3] then
			local foot = p(leg[3])
			rod(parent, hip:Lerp(knee, 0.45) - lift * 2.4, knee:Lerp(foot, 0.3), 1.3, C(140, 150, 164), M.Metal, { deco = true })
			rod(parent, knee - F.RightVector * 3.4, knee + F.RightVector * 3.4, 7.4, RUST, R)
			Kit.spike(parent, knee + (knee - foot).Unit * 4.8, along(foot, knee + out * 9), 11, 8.6, RUST, { material = R, t = 0, fine = i % 2 == 1 }) -- the thorn on its knee
			thorn(Kit, parent, knee + (knee - foot).Unit * 5, foot, 8.4, if i % 2 == 0 then C(74, 84, 102) else PLATE, { fine = true, material = M.Metal, t = 0, solid = true })
		end
	end
	-- snow has come to rest on it
	ball(parent, B * CFrame.new(-3, 10.6, 6), Vector3.new(16, 4, 17), SNOW, M.Snow, { deco = true })
	ball(parent, F * CFrame.new(-10, 0.5, 14), Vector3.new(34, 9, 26), SNOW, M.Snow, { deco = true })
	-- the leg that was torn off
	local x, z = 230, 312
	local a, b = groundAt(P, origin, x, z) + Vector3.new(0, 2, 0), groundAt(P, origin, x + 24, z + 10) + Vector3.new(0, 10, 0)
	bar(parent, a, b, 4, 4.6, STEEL, metalOf(STEEL))
	thorn(Kit, parent, b, groundAt(P, origin, x + 44, z + 30) - Vector3.new(0, 2, 0), 8, PLATE, { fine = true, material = M.Metal, t = 0, solid = true })
	return F
end

-- A piston beside the body that still works: it lifts whoever stands on it to the height of the back.
local function piston(parent, foot: Vector3, rise: number, Kit)
	local model = Instance.new("Model")
	model.Name = "Piston"
	local floor = upCyl(model, CFrame.new(foot + Vector3.new(0, 0.5, 0)), 1, 12, C(84, 94, 112), M.DiamondPlate, { name = "Floor" })
	Parts.ring(model, CFrame.new(foot + Vector3.new(0, 1.04, 0)), 5.2, 10, 3.2, 0.1, 0.5, C(30, 150, 210), M.Neon, { deco = true })
	upCyl(model, CFrame.new(foot - Vector3.new(0, rise / 2, 0)), rise, 4, C(140, 150, 164), M.Metal, { deco = true })
	model.PrimaryPart = floor
	model.Parent = parent
	Kit.lift(model, rise, { travel = 4.5, rest = 4 })
	for i = 0, 3 do -- the broken sleeve it runs in
		local a = i / 4 * TAU + 0.5
		local out = Vector3.new(math.cos(a), 0, math.sin(a))
		if i ~= 1 then
			bar(parent, foot + out * 9.4 - Vector3.new(0, 1.5, 0), foot + out * 8 + Vector3.new(0, 9 + i * 4, 0), 3.4, 1.4, RUST, R, { up = out })
		end
	end
end

-- The Jackal: a two-legged gunship on its knees, its nose in the snow, one gun broken.
local function jackal(parent, F: CFrame, Kit)
	local B = F * CFrame.new(0, 9, 0) * CFrame.Angles(-0.36, 0, 0.2)
	part(parent, B * CFrame.new(0, 0, 4), Vector3.new(12, 8, 16), STEEL, metalOf(STEEL))
	part(parent, B * CFrame.new(0, 0, -11) * CFrame.Angles(0, PI, 0), Vector3.new(11.6, 7.6, 15), PLATE, metalOf(PLATE), { class = "WedgePart" })
	part(parent, B * CFrame.new(0, -4.6, -8) * CFrame.Angles(PI, 0, 0), Vector3.new(10, 3, 18), STEEL, metalOf(STEEL), { class = "WedgePart" })
	part(parent, B * CFrame.new(0, 2.7, -8.6) * CFrame.Angles(-0.47, 0, 0), Vector3.new(6, 0.8, 7), C(30, 40, 56), M.Glass, { deco = true })
	for _, s in { -1, 1 } do
		-- swept fins and guns
		thorn(Kit, parent, (B * CFrame.new(s * 5, 3, 8)).Position, (B * CFrame.new(s * 13, 15, 19)).Position, 7, PLATE, { fine = true, material = M.Metal, t = 0, solid = true })
		part(parent, B * CFrame.new(s * 8.6, -0.5, -1), Vector3.new(4.6, 5.4, 11), RUST, R)
		rod(parent, (B * CFrame.new(s * 8.8, -0.5, -6)).Position, (B * CFrame.new(s * 8.8, -0.5, if s < 0 then -22 else -13)).Position, 2, DARK, M.Metal)
		-- legs that bend backward, claws in the snow
		local hip, knee, heel, toe = (B * CFrame.new(s * 7.5, -1, 6)).Position, (F * CFrame.new(s * 13, 16 + s * 2, 18)).Position, (F * CFrame.new(s * 15, 3, 7)).Position, (F * CFrame.new(s * 17, -2, -6)).Position
		bar(parent, hip, knee, 4, 5, STEEL, metalOf(STEEL))
		rod(parent, knee - F.RightVector * 2.6, knee + F.RightVector * 2.6, 6, RUST, R)
		bar(parent, knee, heel, 3, 3.6, PLATE, metalOf(PLATE))
		thorn(Kit, parent, heel + Vector3.new(0, 1, 2), toe, 5, STEEL, { material = M.Metal, t = 0 })
	end
	ball(parent, B * CFrame.new(-1, 4.2, 5), Vector3.new(11, 3, 14), SNOW, M.Snow, { deco = true })
	ball(parent, F * CFrame.new(0, -0.5, -17), Vector3.new(22, 7, 14), SNOW, M.Snow, { deco = true })
end

-- The Warden: only its head is left, half in the snow, its jaw open over the chest.
local function warden(parent, F: CFrame, Kit)
	local H = F * CFrame.new(0, 13, 4) * CFrame.Angles(-0.12, 0, 0.14)
	-- a mask of slanting plates that meet in a keel
	for _, s in { -1, 1 } do
		part(parent, H * CFrame.new(s * 5.4, 4, -3) * CFrame.Angles(0.24, s * -0.5, 0), Vector3.new(13, 10, 3), PLATE, metalOf(PLATE))
		part(parent, H * CFrame.new(s * 5.6, -3, -4.6) * CFrame.Angles(-0.1, s * -0.55, s * 0.26), Vector3.new(12, 5.4, 3), STEEL, metalOf(STEEL))
		part(parent, H * CFrame.new(s * 5.4, 0.7, -5.4) * CFrame.Angles(0, s * -0.5, s * 0.3), Vector3.new(7.4, 1.8, 2.4), DARK, M.Metal, { deco = true }) -- a dead eye
		part(parent, H * CFrame.new(s * 10.4, 1, 6) * CFrame.Angles(0.1, 0, s * 0.12), Vector3.new(3, 15, 14), STEEL, metalOf(STEEL))
		-- the jaw has dropped: two arms, teeth on both sides
		bar(parent, (H * CFrame.new(s * 9.6, -5, 3)).Position, (F * CFrame.new(s * 7.4, 0.4, -11)).Position, 3, 4, RUST, R)
		for k = 0, 2 do
			local up = H * CFrame.new(s * (2.4 + k * 3.1), -5.4, -7.6 + k * 1.7)
			thorn(Kit, parent, up.Position, up * Vector3.new(0, -5.4 + k, -0.8), 2.4, C(150, 158, 168), { material = M.Metal, t = 0 })
		end
		-- horns that sweep back from its brow
		thorn(Kit, parent, (H * CFrame.new(s * 6, 7, 0)).Position, (H * CFrame.new(s * 15, 20, 20)).Position, 6, RUST, { fine = true, material = R, t = 0 })
	end
	thorn(Kit, parent, (H * CFrame.new(0, 5, -6)).Position, (H * CFrame.new(0, 21, 17)).Position, 6.5, STEEL, { fine = true, material = M.Metal, t = 0 })
	part(parent, H * CFrame.new(0, 3, 7), Vector3.new(18, 12, 14), DARK, R)
	ball(parent, F * CFrame.new(2, 0, 16), Vector3.new(34, 13, 22), SNOW, M.Snow, { deco = true })
	ball(parent, H * CFrame.new(-1, 9.4, 6), Vector3.new(15, 4, 13), SNOW, M.Snow, { deco = true })
end

-- An arm that reaches out of the snow beside the furrow, three hooked fingers and a thumb.
local function claw(parent, foot: Vector3, away: Vector3, Kit)
	local side = away:Cross(Vector3.yAxis).Unit
	local wrist = foot + Vector3.new(0, 24, 0) + away * 9
	for _, s in { -1, 1 } do -- two bones and the piston between them
		bar(parent, foot - Vector3.new(0, 4, 0) + side * s * 1.6, wrist + side * s * 3, 3, 5, if s < 0 then STEEL else C(74, 84, 102), metalOf(C(74, 84, 102)))
	end
	rod(parent, foot + Vector3.new(0, 1, 0) + away * 2, wrist + away * 2, 1.4, C(140, 150, 164), M.Metal, { deco = true })
	bar(parent, foot + Vector3.new(0, 5, 0) - away * 3.4, wrist - away * 4.4 - Vector3.new(0, 2, 0), 7.4, 2, PLATE, metalOf(PLATE), { up = away })
	rod(parent, wrist - side * 5, wrist + side * 5, 7, RUST, R)
	local palm = wrist + Vector3.new(0, 6, 0) + away * 2
	bar(parent, wrist, palm + Vector3.new(0, 2, 0), 11, 5, PLATE, metalOf(PLATE), { up = away })
	for i, s in { -1.15, 0, 1.15, 2.4 } do
		local root = palm + side * s * 4 + Vector3.new(0, if i == 4 then -3 else 1, 0)
		local mid = root + Vector3.new(0, 8 - math.abs(s), 0) + side * s * 2.6 - away * 2.5
		local tip = mid + Vector3.new(0, 4 - i, 0) + away * 9 - side * s
		bar(parent, root, mid, 2.8, 3, STEEL, metalOf(STEEL))
		thorn(Kit, parent, mid - (tip - mid).Unit * 1.5, tip, 2.9, PLATE, { fine = true, material = M.Metal, t = 0 })
	end
end

-- A small watcher that never got the order to stop.
local function drone(parent, at: Vector3, Kit)
	local model = Instance.new("Model")
	model.Name = "Drone"
	local body = ball(model, CFrame.new(at), Vector3.new(6, 4, 6), STEEL, M.Metal, { deco = true })
	upCyl(model, CFrame.new(at + Vector3.new(0, 0.3, 0)), 0.8, 8, PLATE, metalOf(PLATE), { deco = true })
	ball(model, CFrame.new(at + Vector3.new(0, -0.6, -2.4)), Vector3.one * 2, C(20, 170, 200), M.Neon, { deco = true })
	for i = 0, 2 do
		local a = i / 3 * TAU + PI / 2
		local out = Vector3.new(math.cos(a), 0, math.sin(a))
		thorn(Kit, model, at + out * 3, at + out * 8 - Vector3.new(0, 5, 0), 2.2, RUST, { material = R, t = 0 })
	end
	model.PrimaryPart = body
	model.Parent = parent
	light(body, C(90, 220, 255), 1.4, 26)
	Kit.floater(model, 2.4, 8)
end

local function graveyard(place, P, _theme, _rand, Kit)
	local parent, region = place.folder, place.region
	local origin = originOf(region)
	local F = harrower(parent, P, region, Kit)
	piston(parent, (F * CFrame.new(26, 0, -10)).Position, 24, Kit)
	local at = groundAt(P, origin, 332, 160)
	jackal(parent, CFrame.lookAt(at, at + Vector3.new(-0.7, 0, 0.8)), Kit)
	local chest = V(region.spot.chest)
	local look = Vector3.new(region.spot.look.x, 0, region.spot.look.z)
	warden(parent, CFrame.lookAt(chest - look * 13, chest), Kit)
	claw(parent, groundAt(P, origin, 252, 196), Vector3.new(-0.8, 0, 0.6), Kit)
	drone(parent, groundAt(P, origin, 226, 250) + Vector3.new(0, 13, 0), Kit)
end

---------------------------------------------------------------- Frozen Sea
-- The ship: broken in two where the ice squeezed it. Each half has its own frame: x to starboard, y up from the
-- keel, z from the break to its end. t: 0 at the break, 1 at the stem or the stern.
local TAR, PLANK, OLD = C(48, 40, 40), C(66, 54, 50), C(96, 80, 68)
local WOOD = M.WoodPlanks
local BEAM, DEEP = 16, 26 -- half as wide as the ship is, and from keel to gunwale

local function hull(bow: boolean, t: number, v: number): (number, number)
	local half = if bow then BEAM * (1 - t ^ 2.6) else BEAM * (1 - 0.34 * t ^ 2)
	local keel = if bow then 15 * t ^ 4 else 5 * t ^ 3
	local rail = DEEP + (if bow then 7 * t ^ 2 else 6 * t ^ 2)
	return half * v ^ 0.42, keel + (rail - keel) * v
end

local STRAKES = { 0.16, 0.36, 0.55, 0.72, 0.87, 1.02 }
local function halfShip(parent, F: CFrame, bow: boolean, long: number, waterline: number, missing)
	local segments = 5
	local dir = if bow then -1 else 1
	local function p(side, t, v)
		local x, y = hull(bow, math.min(t, 1), v)
		return (F * CFrame.new(side * x, y, dir * (t * long + (if bow then (v - 0.3) * 7 * t ^ 3 else 0)))).Position
	end
	for _, side in { -1, 1 } do
		for s = 1, #STRAKES - 1 do
			for k = 0, segments - 1 do
				local a, b = p(side, k / segments, STRAKES[s]), p(side, (k + 1) / segments, STRAKES[s])
				local c, d = p(side, k / segments, STRAKES[s + 1]), p(side, (k + 1) / segments, STRAKES[s + 1])
				if missing[`{side}{s}{k}`] or math.max(a.Y, b.Y, c.Y, d.Y) < waterline then
					continue
				end
				local ahead, up = ((b - a) + (d - c)) / 2, ((c - a) + (d - b)) / 2
				local back = ahead.Unit
				local right = up:Cross(back).Unit
				local color = if s == 5 then OLD elseif s % 2 == 0 then PLANK else TAR
				part(parent, CFrame.fromMatrix((a + b + c + d) / 4, right, back:Cross(right), back), Vector3.new(1.1, math.max((c - a).Magnitude, (d - b).Magnitude) + 0.5, ahead.Magnitude + 0.7), color, WOOD)
			end
		end
		-- ribs that stand out of the break
		for i, t in { -0.05, 0.1 } do
			local last = nil
			for k, v in { 0.12, 0.45, 0.8, 1.16 - i * 0.05 } do
				local x, y = hull(bow, math.max(t, 0), v)
				local at = (F * CFrame.new(side * (x - 1), y, dir * t * long)).Position
				if last and at.Y > waterline and not (k == 4 and side * i * dir == 1) then
					bar(parent, last, at, 1.5, 1.3, OLD, M.Wood, { up = F.LookVector })
				end
				last = at
			end
		end
	end
	-- the deck, in boards across, with a gap or two
	for k = 0, segments - 1 do
		if not missing[`deck{k}`] then
			local t = (k + 0.5) / segments
			local x = hull(bow, t, 0.8)
			local _, y0 = hull(bow, k / segments, 0.8)
			local _, y1 = hull(bow, (k + 1) / segments, 0.8)
			local a, b = (F * CFrame.new(0, y0, dir * k / segments * long)).Position, (F * CFrame.new(0, y1, dir * (k + 1) / segments * long)).Position
			bar(parent, a, b + (b - a).Unit * 0.3, x * 2 - 0.6, 0.9, if k % 2 == 0 then PLANK else OLD, WOOD, { up = F.UpVector, name = "Deck" })
		end
	end
	return p
end

-- Cloth in rags under a yard: thin triangles.
local function rags(parent, yard: CFrame, list)
	for _, r in list do
		part(parent, yard * CFrame.new(r[1], -r[3] / 2, 0) * CFrame.Angles(0, if r[4] then PI / 2 else -PI / 2, 0) * CFrame.Angles(0, 0, PI), Vector3.new(0.3, r[3], r[2]), C(136, 146, 160), M.Fabric, { class = "WedgePart", deco = true })
	end
end

local function mast(parent, F: CFrame, z: number, foot: number, high: number, thick: number): any
	local low, mid, top = (F * CFrame.new(0, foot, z)).Position, (F * CFrame.new(0, foot + high * 0.6, z)).Position, (F * CFrame.new(0, foot + high, z)).Position
	local first = rod(parent, low, mid, thick, OLD, M.Wood)
	rod(parent, mid - F.UpVector * 1.5, top, thick * 0.66, PLANK, M.Wood)
	return first
end

local function sea(place, P, _theme, rand, Kit)
	local parent, region = place.folder, place.region
	local at = V(region.landmark.pos)
	local ice = at.Y
	local spot = V(region.spot.chest)
	local aft = ((spot - at) * Vector3.new(1, 0, 1)).Unit
	-- the stern half lies nearly level, the bow half is thrown up by the ice
	local S = CFrame.lookAt(at + aft * 6 - Vector3.new(0, 5.5, 0), at - aft * 100 - Vector3.new(0, 5.5, 0)) * CFrame.Angles(-0.05, 0, 0.15)
	local N = CFrame.lookAt(at - aft * 5 - Vector3.new(0, 7, 0), at - aft * 100 - Vector3.new(0, 7, 0)) * CFrame.Angles(0.27, 0.12, -0.2)
	local stern = halfShip(parent, S, false, 50, ice, { ["112"] = true, ["122"] = true, ["132"] = true, ["111"] = true, ["121"] = true, ["-143"] = true, ["150"] = true, ["-150"] = true, deck0 = true })
	local prow = halfShip(parent, N, true, 58, ice, { ["120"] = true, ["130"] = true, ["-132"] = true, ["150"] = true, ["-123"] = true, ["143"] = true, deck1 = true })

	-- stem, ram and bowsprit
	local stem = { prow(1, 1, 0.1), prow(1, 1, 0.45), prow(1, 1, 0.8), prow(1, 1, 1.2) }
	for i = 1, 3 do
		bar(parent, stem[i], stem[i + 1], 2.6, 3.4, C(70, 74, 86), M.CorrodedMetal, { up = N.LookVector })
	end
	thorn(Kit, parent, stem[2] - N.LookVector * 3, stem[2] + N.LookVector * 15 - N.UpVector * 3, 6, C(70, 74, 86), { fine = true, material = M.CorrodedMetal, t = 0, solid = true })
	local sprit = thorn(Kit, parent, stem[4] - N.LookVector * 12, stem[4] + N.LookVector * 27 + N.UpVector * 9, 4, OLD, { fine = true, material = M.Wood, t = 0 })
	-- the figurehead: a horned beast with its jaws open
	local head = CFrame.lookAt(stem[4] + N.LookVector * 5 - N.UpVector * 1, stem[4] + N.LookVector * 30 - N.UpVector * 5, N.UpVector)
	local BONE = C(168, 172, 176)
	part(parent, head * CFrame.new(0, 0, 0), Vector3.new(5.4, 5, 7), BONE, M.Slate, { deco = true })
	part(parent, head * CFrame.new(0, 0.6, -6.5) * CFrame.Angles(0, PI, 0), Vector3.new(4.6, 3.4, 7), BONE, M.Slate, { class = "WedgePart", deco = true })
	part(parent, head * CFrame.new(0, -3.6, -4.6) * CFrame.Angles(-0.42, 0, 0), Vector3.new(3.6, 1.3, 9), BONE, M.Slate, { deco = true })
	for _, s in { -1, 1 } do
		local root = head * CFrame.new(s * 2.2, 2, 1)
		thorn(Kit, parent, root.Position, root * Vector3.new(s * 7, 7, 8), 2.8, C(120, 112, 104), { fine = true, material = M.Slate, t = 0 })
		ball(parent, head * CFrame.new(s * 2.7, 1.2, -2.4), Vector3.one * 1.5, C(20, 150, 190), M.Neon, { deco = true })
		thorn(Kit, parent, head * Vector3.new(s * 1.5, -0.8, -8.4), head * Vector3.new(s * 1.5, -4, -8.8), 1.2, SNOW, { material = M.Slate, t = 0 })
	end

	-- masts: the tallest stands at the break, the others are broken off
	local main = mast(parent, S, 10, 6, 88, 3.4)
	local fore = mast(parent, N, -30, 8, 60, 3)
	mast(parent, S, 38, 6, 34, 2.6)
	local top = S * CFrame.new(0, 94, 10)
	local yards = {
		{ S * CFrame.new(0, 76, 9) * CFrame.Angles(0, 0.16, 0.12), 34, { { -11, 11, 21 }, { -3, 7, 13, true }, { 6, 9, 17 }, { 13, 7, 9, true } } },
		{ S * CFrame.new(0, 54, 9) * CFrame.Angles(0, 0.2, -0.3), 42, { { -14, 12, 14, true }, { -4, 8, 23 }, { 11, 12, 11 } } },
		{ N * CFrame.new(0, 54, -31.4) * CFrame.Angles(0, -0.1, 0.24), 32, { { -9, 12, 19 }, { 3, 7, 12, true }, { 11, 8, 20 } } },
	}
	for _, y in yards do
		local c, half = y[1], y[2] / 2
		rod(parent, c * Vector3.new(-half, 0, 0), c * Vector3.new(half, 0, 0), 1.5, PLANK, M.Wood, { deco = true })
		rags(parent, c * CFrame.new(0, -0.5, 0), y[3])
		local tip = c * Vector3.new(half * 0.8, -0.4, 0) -- an icicle
		thorn(Kit, parent, tip, tip - Vector3.new(0, rand:NextNumber(5, 8), 0), 1.7, PALE, { t = 0.1 })
	end
	upCyl(parent, S * CFrame.new(0, 66, 10), 3.4, 8, PLANK, WOOD, { deco = true }) -- the crow's nest
	-- the top of the mizzen has come down over the side
	local fallen = stern(-1, 0.7, 1)
	rod(parent, fallen + S.UpVector * 2 + S.RightVector * 8, fallen - S.RightVector * 21 - Vector3.new(0, fallen.Y - ice - 0.8, 0), 2, OLD, M.Wood)
	-- stays and shrouds
	local ROPE = C(120, 122, 130)
	rope(main, top.Position, fore, (N * CFrame.new(0, 66, -30)).Position, 0.3, ROPE)
	rope(fore, (N * CFrame.new(0, 66, -30)).Position, sprit, stem[4] + N.LookVector * 22 + N.UpVector * 7, 0.3, ROPE)
	for _, s in { -1, 1 } do
		rope(main, (S * CFrame.new(0, 64, 10)).Position, main, stern(s, 0.05, 1), 0.3, ROPE)
		rope(main, (S * CFrame.new(0, 64, 10)).Position, main, stern(s, 0.45, 1), 0.3, ROPE)
		rope(fore, (N * CFrame.new(0, 50, -30)).Position, fore, prow(s, 0.3, 1), 0.3, ROPE)
		rope(fore, (N * CFrame.new(0, 50, -30)).Position, fore, prow(s, 0.65, 1), 0.3, ROPE)
	end

	-- the stern: a flat back with windows in which a light still burns
	local w = hull(false, 1, 1)
	part(parent, S * CFrame.new(0, 19, 50) * CFrame.Angles(0.12, 0, 0), Vector3.new(w * 2, 22, 1.4), TAR, WOOD)
	for i = -1, 1 do
		local pane = part(parent, S * CFrame.new(i * 6, 24, 51.4) * CFrame.Angles(0.12, 0, 0), Vector3.new(4, 5, 0.6), C(196, 104, 24), M.Neon, { deco = true, name = "Window" })
		part(parent, S * CFrame.new(i * 6, 24, 51.8) * CFrame.Angles(0.12, 0, 0), Vector3.new(0.5, 5.4, 0.5), TAR, M.Wood, { deco = true })
		if i == 0 then
			light(pane, C(255, 160, 70), 2, 34)
		end
	end
	bar(parent, stern(-1, 1, 1.14), stern(1, 1, 1.14), 2.4, 2.4, OLD, M.Wood)
	for _, s in { -1, 1 } do -- its corners end in curved tusks
		thorn(Kit, parent, stern(s, 1, 0.95), stern(s, 1, 1.5) + S.RightVector * s * 4 - S.LookVector * 5, 3.4, OLD, { fine = true, material = M.Wood, t = 0 })
	end
	light(anchor(parent, CFrame.new(spot + Vector3.new(0, 9, 0)), nil, "Hold"), C(120, 190, 255), 1.2, 26)

	-- ice that has climbed up its sides and holds it
	for i = 0, 8 do
		local s = if i % 2 == 0 then -1 else 1
		local onBow = i < 5
		local t = 0.15 + (i % 5) * 0.19
		local root = if onBow then prow(s, t, 0.3) else stern(s, t, 0.3)
		local out = (if onBow then N.RightVector else S.RightVector) * s
		if onBow or s < 0 then
			local foot = Vector3.new(root.X, ice - 1.5, root.Z) + out * 4
			for k = 0, if i % 3 == 0 then 0 else 1 do
				thorn(Kit, parent, foot + aft * k * 4, foot + aft * k * 9 - out * (2 - k * 5) + Vector3.new(0, rand:NextNumber(10, 17) - k * 4, 0), 6 - k, ICE, { solid = true, t = 0.1 })
			end
		end
	end
	-- where it breathes: a hole in the ice throws one up onto the deck
	local deck = (S * CFrame.new(0, 26, 30)).Position
	local hole = Vector3.new(deck.X, ice, deck.Z) + S.RightVector * 28
	Kit.geyser(parent, Vector3.new(hole.X, Layout.groundHeight(P.id, hole.X, hole.Z), hole.Z), {
		height = 42, every = 6, color = C(20, 130, 200), rock = C(150, 190, 220), rockMat = M.Ice, radius = 6, to = deck,
	})
end

---------------------------------------------------------------- the wilds
-- The sights of the wide land, one function each (Outlands.wilds, RegionBuilder). x and z count from the planet's middle.
RegionsFrozen.SIGHTS = {}
local SIGHTS = RegionsFrozen.SIGHTS
local TEAL, PALE_TEAL, NIGHT = C(44, 150, 168), C(120, 206, 212), C(34, 40, 66)
local FLAT = Vector3.new(1, 0, 1)

-- The ground of the wilds as a function of x and z, and the sight's middle in the same numbers.
local function landOf(P, sight)
	local origin = V(P.center)
	return function(x: number, z: number): Vector3
		return groundAt(P, origin, x, z)
	end, sight.pos.x - P.center.x, sight.pos.z - P.center.z
end

--[[ A tusk that starts along `up` and bends toward `bend` by `turn` radians: edged pieces, each narrower than the last,
and a needle at its end, from the first of its two colours to the second. n + 4 parts, with `core` n more. Answers its tip. ]]
local function tusk(Kit, parent, foot: Vector3, up: Vector3, bend: Vector3, long: number, w: number, o): Vector3
	up = up.Unit
	bend = (bend - up * bend:Dot(up)).Unit
	local n, turn = o.n or 4, o.turn or 1.1
	local colors = o.colors
	local side = up:Cross(bend).Unit
	local at = foot
	for i = 1, n + 1 do
		local a = turn * (i - 0.5) / (n + 1)
		local dir = up * math.cos(a) + bend * math.sin(a)
		local step = long / (n + 1)
		local wide = w * (1 - 0.72 * (i - 1) / n)
		local color = colors[1]:Lerp(colors[2], (i - 1) / n)
		if i > n then
			thorn(Kit, parent, at - dir * wide * 0.4, at + dir * step * 1.25, wide * 1.42, color, { fine = true, t = o.t or 0.08, material = o.material })
			return at + dir * step * 1.25
		end
		local to = at + dir * step
		local face = (side + dir:Cross(side)).Unit -- an edge looks forward, not a face
		bar(parent, at - dir * wide * 0.12, to + dir * wide * 0.12, wide, wide, color, o.material or M.Glass, { t = o.t or 0.08, refl = if o.material then nil else 0.06, up = face })
		if o.core then
			bar(parent, at, to, wide * 1.06, wide * 0.16, o.core, M.Neon, { deco = true, up = bend })
		end
		at = to
	end
	return at
end

-- A flat blade: a body, a point of two slopes and a bright line down its middle. `face`: where its flat side looks.
local function blade(parent, foot: Vector3, dir: Vector3, face: Vector3, h: number, w: number, thick: number, color: Color3, o)
	dir = dir.Unit
	local right = dir:Cross(face).Unit
	local F = CFrame.fromMatrix(foot, right, dir, right:Cross(dir))
	local tip = math.min(w * 1.7, h * 0.4)
	local mat, t = o.material or M.Glass, o.t or 0.1
	local body = part(parent, F * CFrame.new(0, (h - tip) / 2, 0), Vector3.new(w, h - tip, thick), color, mat, { t = t, refl = o.refl })
	for _, s in { -1, 1 } do -- high at the middle line
		part(parent, F * CFrame.new(s * w / 4, h - tip / 2, 0) * CFrame.Angles(0, -s * PI / 2, 0), Vector3.new(thick, tip, w / 2), color, mat, { class = "WedgePart", t = t, refl = o.refl })
	end
	if o.core then
		part(parent, F * CFrame.new(0, h * 0.44, 0), Vector3.new(w * 0.1, h * 0.84, thick + 0.5), o.core, M.Neon, { deco = true })
	end
	return body
end

-- Splinters of ice round a foot, leaning away from it.
local function shards(Kit, parent, ground, x: number, z: number, d: number, count: number, high: number, color: Color3, rand)
	for i = 1, count do
		local a = i / count * TAU + rand:NextNumber(-0.3, 0.3)
		local out = Vector3.new(math.cos(a), 0, math.sin(a))
		local foot = ground(x + out.X * d, z + out.Z * d) - Vector3.new(0, 3, 0)
		local h = high * rand:NextNumber(0.6, 1.15)
		thorn(Kit, parent, foot, foot + out * h * 0.4 + Vector3.new(0, h, 0), h * 0.3, color, { solid = true, t = 0.08, fine = i % 3 == 0 })
	end
end

-- Two giant fangs grow out of the edges of the rift and meet high over it: one flies through between them.
function SIGHTS.fang_gate(place, P, _theme, rand, Kit)
	local parent = place.folder
	local ground, x, z = landOf(P, place.sight)
	local rift = OutlandsFrozen.rift
	local along = Vector3.new(rift[7][1] - rift[6][1], 0, rift[7][2] - rift[6][2]).Unit
	local side = Vector3.new(-along.Z, 0, along.X)
	for _, s in { -1, 1 } do
		for k = -1, 1 do
			local off, d = along * k * 46, 62 + math.abs(k) * 8
			local foot = ground(x + side.X * s * d + off.X, z + side.Z * s * d + off.Z) - Vector3.new(0, 14, 0)
			local up = Vector3.yAxis + side * s * 0.25 + along * k * 0.2
			tusk(Kit, parent, foot, up, -side * s, if k == 0 then (if s > 0 then 154 else 142) else rand:NextNumber(70, 88), if k == 0 then 25 else 12, {
				n = if k == 0 then 6 else 4, turn = if k == 0 then 1.35 else 0.9, colors = if k == 0 then { C(60, 120, 196), PALE } else { C(44, 104, 178), ICE }, core = if k == 0 then DEEP_BLUE else nil,
			})
		end
		local at = side * s * 82
		shards(Kit, parent, ground, x + at.X, z + at.Z, 15, 4, 20, ICE, rand)
	end
	-- the floor of the rift shines up between them
	local last = nil
	for i = -3, 3 do
		local here = along * i * 30 + side * rand:NextNumber(-6, 6)
		local at = ground(x + here.X, z + here.Z)
		if last then
			local wide = 3 + 2.4 * (3.5 - math.abs(i - 0.5))
			part(parent, CFrame.lookAt((last + at) / 2, at) * CFrame.new(0, 0.2, 0), Vector3.new(wide, 1.6, (at - last).Magnitude + wide * 0.4), DEEP_BLUE, M.Neon, { deco = true, name = "Glow" })
		end
		last = at
	end
	local glow = anchor(parent, CFrame.new(ground(x, z) + Vector3.new(0, 16, 0)), nil, "Glow")
	light(glow, C(60, 150, 255), 2, 60)
	sparkles(glow, C(150, 210, 255), 8, 9, 5, 0.8)
end

-- Eleven blades in a ring, a twelfth has fallen. Nobody knows who set them up; something still turns in their midst.
function SIGHTS.blade_ring(place, P, _theme, rand, Kit)
	local parent = place.folder
	local middle = V(place.sight.flats[1].pos)
	for i = 0, 11 do
		local a = i / 12 * TAU + 0.2
		local out = Vector3.new(math.cos(a), 0, math.sin(a))
		local h = 46 + 30 * ((i * 5) % 12) / 12
		if i == 3 then
			local from = middle + out * 26 + Vector3.new(0, 1.4, 0)
			blade(parent, from, out + Vector3.new(-out.Z, 0.05, out.X) * 0.5, Vector3.yAxis, 56, 13, 4, PALE, { core = DEEP_BLUE })
			continue
		end
		local dir = Vector3.yAxis - out * 0.16 + Vector3.new(-out.Z, 0, out.X) * rand:NextNumber(-0.06, 0.06)
		blade(parent, middle + out * 40 - Vector3.new(0, 6, 0), dir, out, h, 13, 4, if i % 2 == 0 then ICE else PALE, { core = if i % 2 == 0 then DEEP_BLUE else nil })
		if i % 3 == 0 then -- a smaller one behind its shoulder
			blade(parent, middle + out * 47 + Vector3.new(-out.Z, 0, out.X) * 6 - Vector3.new(0, 4, 0), dir + out * 0.4, out, h * 0.5, 7, 3, TEAL, {})
		end
	end
	-- lines in the ground from the blades to the middle
	for i = 0, 5 do
		local a = i / 6 * TAU + 0.2
		local out = Vector3.new(math.cos(a), 0, math.sin(a))
		part(parent, CFrame.lookAt(middle + out * 21, middle + out * 30), Vector3.new(1.1, 0.5, 24), DEEP_BLUE, M.Neon, { deco = true })
	end
	local heart = Instance.new("Model")
	heart.Name = "Heart"
	local at = middle + Vector3.new(0, 15, 0)
	local body = Kit.spike(heart, at, CFrame.new(), 15, 7, PALE, { fine = true, core = DEEP_BLUE, t = 0.25 })
	Kit.spike(heart, at, CFrame.Angles(PI, 0, 0), 11, 7, ICE, { fine = true, core = DEEP_BLUE, t = 0.25 })
	heart.PrimaryPart = body
	heart.Parent = parent
	Kit.floater(heart, 2, 8)
	light(body, C(90, 170, 255), 2, 56)
end

-- The hall in the ice. In its midst a pillar, and in the pillar what the glacier caught as it struck.
function SIGHTS.ice_cave(place, P, _theme, rand, Kit)
	local parent = place.folder
	local cave = OutlandsFrozen.cave
	local floor = V(P.center) + Vector3.new(cave[1], cave[3], cave[2])
	-- the claw: a wrist and five hooks, black, and in them the heart of the light
	local wrist = floor - Vector3.new(0, 2, 0)
	local palm = floor + Vector3.new(1, 11, 0)
	bar(parent, wrist, palm, 5.4, 4.6, NIGHT, M.Slate, { deco = true })
	for i = 0, 4 do
		local a = i / 5 * TAU + 0.4
		local out = Vector3.new(math.cos(a), 0, math.sin(a))
		local joint = palm + Vector3.new(0, 6, 0) + out * 8.5
		bar(parent, palm - Vector3.new(0, 1, 0), joint, 2.4, 2.8, NIGHT, M.Slate, { deco = true })
		thorn(Kit, parent, joint - Vector3.new(0, 1.4, 0), joint + Vector3.new(0, 14, 0) - out * 5.5, 3, C(60, 70, 104), { t = 0, material = M.Slate })
	end
	local heart = palm + Vector3.new(0, 11, 0)
	thorn(Kit, parent, heart, heart + Vector3.new(0, 11, 0), 6.5, C(110, 176, 220), { fine = true, core = DEEP_BLUE, t = 0.25 })
	thorn(Kit, parent, heart, heart - Vector3.new(0, 8, 0), 6.5, C(110, 176, 220), { t = 0.25 })
	for i = 0, 5 do -- the ice it broke out of
		local a = i / 6 * TAU + 0.15
		local out = Vector3.new(math.cos(a), 0, math.sin(a))
		thorn(Kit, parent, floor + out * 5 - Vector3.new(0, 2, 0), floor + out * 13 + Vector3.new(0, 10 + 5 * (i % 3), 0), 4.4, if i % 2 == 0 then ICE else TEAL, { solid = true, t = 0.12 })
	end
	light(anchor(parent, CFrame.new(heart), nil, "Heart"), C(90, 190, 255), 2, 52)
	sparkles(anchor(parent, CFrame.new(floor + Vector3.new(0, 20, 0)), Vector3.new(34, 1, 34), "Frost"), C(200, 230, 255), 7, 1.4, 7, 0.35)
	-- icicles from the vault, lit ice round the wall
	for i = 0, 11 do
		local a, d = i / 12 * TAU, if i % 2 == 0 then 17 else 25
		local top = floor + Vector3.new(math.cos(a) * d, 33 - d * 0.32, math.sin(a) * d)
		thorn(Kit, parent, top, top - Vector3.new(0, rand:NextNumber(8, 15), 0), 3.4, if i % 3 == 0 then TEAL else PALE, { t = 0.1, fine = i % 4 == 0 })
	end
	for _, a in { 1.5, 3.6, 4.7, 5.6 } do
		for k = -1, 1 do
			local b = a + k * 0.14
			local out = Vector3.new(math.cos(b), 0, math.sin(b))
			local foot = floor + out * 34 - Vector3.new(0, 3, 0)
			thorn(Kit, parent, foot, foot - out * (7 - math.abs(k) * 3) + Vector3.new(0, 20 - 7 * math.abs(k), 0), 5.5, if k == 0 then ICE else TEAL, { solid = true, t = 0.1, core = if k == 0 then DEEP_BLUE else nil })
		end
	end
	-- fangs over the way in
	local door = OutlandsFrozen.caveDoor
	local out = Vector3.new(door[1] - cave[1], 0, door[2] - cave[2]).Unit
	local across = Vector3.new(-out.Z, 0, out.X)
	local mouth = V(P.center) + Vector3.new(door[1], door[3], door[2])
	for i = -2, 2 do
		local root = mouth + across * i * 5 + Vector3.new(0, 23 - math.abs(i) * 2.4, 0) - out * 4
		thorn(Kit, parent, root, root - Vector3.new(0, 10 + 3 * math.abs(i), 0) + out * 5, 4, PALE, { fine = true, t = 0.08 })
	end
end

-- A crown of dark claws on a rise. The aurora is caught in it, or comes out of it.
function SIGHTS.aurora_crown(place, P, _theme, rand, Kit)
	local parent = place.folder
	local ground, x, z = landOf(P, place.sight)
	local middle = V(place.sight.flats[1].pos)
	for i = 0, 6 do
		local a = i / 7 * TAU + 0.3
		local out = Vector3.new(math.cos(a), 0, math.sin(a))
		local tip = tusk(Kit, parent, middle + out * 17 - Vector3.new(0, 7, 0), Vector3.yAxis + out * 0.95, Vector3.yAxis - out * 0.5, 74 + 34 * ((i * 3) % 7) / 7, 13, {
			n = 4, turn = 1.0, colors = { NIGHT, C(70, 88, 128) }, material = M.Slate, t = 0, core = if i % 2 == 0 then DEEP_GREEN else nil,
		})
		if i % 2 == 0 then
			ball(parent, CFrame.new(tip), Vector3.one * 2.4, DEEP_GREEN, M.Neon, { deco = true })
		end
	end
	local heart = Kit.spike(parent, middle - Vector3.new(0, 3, 0), CFrame.new(), 38, 13, C(70, 200, 160), { fine = true, core = DEEP_GREEN, t = 0.2, solid = true })
	light(heart, C(80, 255, 170), 2.4, 60)
	shards(Kit, parent, ground, x, z, 10, 6, 17, C(80, 200, 170), rand)
	local hold = anchor(parent, CFrame.new(middle + Vector3.new(0, 34, 0)), nil, "Aurora")
	curtain(hold, hold.CFrame.Position, middle + Vector3.new(190, 175, 60), 14, 78, 80, C(40, 255, 150), C(40, 150, 235))
	curtain(hold, hold.CFrame.Position, middle + Vector3.new(-170, 160, 90), 14, 66, -70, C(50, 245, 170), C(120, 70, 240))
	curtain(hold, hold.CFrame.Position, middle + Vector3.new(-20, 180, -190), 14, 72, 80, C(120, 80, 245), C(40, 235, 160))
end

-- An arch of rock, ice hangs from it like a torn curtain.
function SIGHTS.frost_arch(place, P, _theme, rand, Kit)
	local parent = place.folder
	local arch = OutlandsFrozen.arch
	local a, b = arch.arch[1], arch.arch[2]
	local dir = Vector3.new(b[1] - a[1], 0, b[3] - a[3]).Unit
	local ground, x, z = landOf(P, place.sight)
	for i = 1, 13 do
		local t = 0.14 + 0.72 * i / 14
		local high = a[2] + (b[2] - a[2]) * t + arch.rise * 4 * t * (1 - t) - arch.r * 1.75
		local root = V(P.center) + Vector3.new(a[1] + (b[1] - a[1]) * t, high, a[3] + (b[3] - a[3]) * t) + Vector3.new(-dir.Z, 0, dir.X) * rand:NextNumber(-4, 4)
		local long = (if i % 3 == 1 then 34 else 19) * rand:NextNumber(0.8, 1.15)
		long = math.clamp(root.Y - ground(root.X - P.center.x, root.Z - P.center.z).Y - 11, 5, long) -- nobody walks into its point
		thorn(Kit, parent, root + Vector3.new(0, 5, 0), root - Vector3.new(0, long, 0), if i % 3 == 1 then 7 else 4.6, if i % 2 == 0 then PALE else TEAL, { fine = true, t = 0.1, core = if i % 3 == 1 then DEEP_GREEN else nil })
	end
	light(anchor(parent, CFrame.new(V(place.sight.pos) + Vector3.new(0, 26, 0)), nil, "Glow"), C(90, 240, 190), 1.6, 56)
	for _, s in { -1, 1 } do
		shards(Kit, parent, ground, x + dir.X * s * 78, z + dir.Z * s * 78, 13, 4, 24, TEAL, rand)
	end
end

-- The sword of something far larger than a man, driven into the mountain up to half its blade.
function SIGHTS.giants_sword(place, P, _theme, rand, Kit)
	local parent = place.folder
	local ground, x, z = landOf(P, place.sight)
	local foot = ground(x, z) - Vector3.new(0, 14, 0)
	local dir = Vector3.new(0.2, 1, 0.13).Unit
	local face = (V(P.center) - foot) * FLAT
	local right = dir:Cross(face).Unit
	local F = CFrame.fromMatrix(foot, right, dir, right:Cross(dir))
	local BLADE, EDGE, GRIP = C(74, 88, 118), C(150, 176, 206), C(40, 36, 46)
	-- the blade: a dark middle, bright edges that run together, runes that still burn
	part(parent, F * CFrame.new(0, 48, 0), Vector3.new(15, 100, 5.4), BLADE, M.Metal)
	for _, s in { -1, 1 } do
		part(parent, F * CFrame.new(s * 10.4, 48, 0) * CFrame.Angles(0, s * PI / 2, 0) * CFrame.Angles(PI / 2, 0, 0), Vector3.new(4.4, 6.4, 100), EDGE, M.Metal, { class = "WedgePart" })
		-- the guard: hooks that bend down over the blade
		tusk(Kit, parent, (F * CFrame.new(s * 6, 101, 0)).Position, right * s + dir * 0.35, -dir, 46, 9, { n = 4, turn = 1.5, colors = { GRIP, BLADE }, material = M.Metal, t = 0 })
		thorn(Kit, parent, (F * CFrame.new(s * 4, 104, 0)).Position, (F * CFrame.new(s * 15, 122, 0)).Position, 6, BLADE, { fine = true, material = M.Metal, t = 0 })
	end
	for i = 0, 4 do
		local y = 34 + i * 13
		bar(parent, (F * CFrame.new(-3.6, y - 3, 0)).Position, (F * CFrame.new(3.6, y + 3, 0)).Position, 6, 1, DEEP_BLUE, M.Neon, { deco = true, up = dir })
		bar(parent, (F * CFrame.new(3, y - 5.4, 0)).Position, (F * CFrame.new(3.6, y + 3, 0)).Position, 6, 1, DEEP_BLUE, M.Neon, { deco = true, up = right })
	end
	part(parent, F * CFrame.new(0, 102, 0), Vector3.new(19, 9, 10), GRIP, M.Metal)
	rod(parent, (F * CFrame.new(0, 105, 0)).Position, (F * CFrame.new(0, 140, 0)).Position, 6.4, GRIP, M.Slate)
	for i = 0, 3 do
		upCyl(parent, F * CFrame.new(0, 111 + i * 8, 0) * CFrame.Angles(0.24, 0, 0), 2, 8, BLADE, M.Metal, { deco = true })
	end
	for i = 0, 3 do -- four claws hold the stone of the pommel
		local a = i / 4 * TAU
		local out = right * math.cos(a) + F.ZVector * math.sin(a)
		thorn(Kit, parent, (F * CFrame.new(0, 137, 0)).Position + out * 3, (F * CFrame.new(0, 153, 0)).Position + out * 3.4, 4, BLADE, { material = M.Metal, t = 0 })
	end
	local stone = ball(parent, F * CFrame.new(0, 146, 0), Vector3.one * 8, DEEP_BLUE, M.Neon)
	light(stone, C(70, 160, 255), 1.8, 60)
	-- ice has climbed up the blade
	for i = 0, 6 do
		local a = i / 7 * TAU
		local out = right * math.cos(a) * 11 + F.ZVector * math.sin(a) * 6
		local root = (F * CFrame.new(0, 10, 0)).Position + out
		thorn(Kit, parent, root, root + dir * rand:NextNumber(30, 52) - out * 0.4, 8, if i % 2 == 0 then ICE else PALE, { fine = i % 2 == 0, solid = true, t = 0.12 })
	end
	shards(Kit, parent, ground, x, z, 26, 8, 28, ICE, rand)
end

-- The Aurora Seeker: a star ship that came to look at the lights and ploughed half a mile through the plain.
function SIGHTS.star_wreck(place, P, _theme, rand, Kit)
	local parent = place.folder
	local ground, x, z = landOf(P, place.sight)
	local furrow = OutlandsFrozen.furrow
	local a, b = furrow[#furrow - 1], furrow[#furrow]
	local ahead = Vector3.new(b[1] - a[1], 0, b[2] - a[2]).Unit
	local at = V(place.sight.flats[1].pos)
	local HULL, SHADE, STRIPE = C(176, 188, 204), C(116, 130, 154), C(206, 148, 40)
	local lying = CFrame.Angles(PI / 2, 0, 0)
	-- S: the stern half. x to starboard, y up, -z ahead
	local S = CFrame.lookAt(at - ahead * 34 + Vector3.new(0, 13, 0), at + Vector3.new(0, 7, 0)) * CFrame.Angles(0, 0, 0.32)
	local N = CFrame.lookAt(at + ahead * 40 + Vector3.new(0, 9, 0), at + ahead * 90 - Vector3.new(0, 8, 0)) * CFrame.Angles(0, 0.2, -0.24)
	local function skin(i)
		return if i % 5 == 0 then STRIPE elseif i % 2 == 0 then HULL else SHADE
	end
	-- rings of plates, narrower toward the bow; what lies under the snow is left out
	upCyl(parent, S * lying, 62, 27, DARK, M.Metal)
	armour(parent, S * lying, { 17, 14, -34 }, { 18.4, 15, -12 }, 10, 1.6, skin, { [6] = true })
	armour(parent, S * lying, { 18.4, 15, -12 }, { 17.6, 14.4, 12 }, 10, 1.6, skin, { [2] = true, [7] = true })
	armour(parent, S * lying, { 17.6, 14.4, 12 }, { 15, 12, 31 }, 10, 1.6, skin, { [1] = true, [3] = true, [8] = true, [9] = true })
	armour(parent, N * lying, { 14.6, 11.6, -20 }, { 13, 10, 0 }, 10, 1.6, skin, { [0] = true, [4] = true })
	armour(parent, N * lying, { 13, 10, 0 }, { 5, 4, 30 }, 10, 1.6, skin, {})
	upCyl(parent, N * CFrame.new(0, 0, 2) * lying, 36, 18, DARK, M.Metal)
	part(parent, N * CFrame.new(0, 8.4, -12) * CFrame.Angles(-0.34, 0, 0), Vector3.new(9, 3, 15), C(30, 44, 70), M.Glass, { deco = true, refl = 0.15 })
	for i = 0, 5 do -- ribs stand out where it broke
		local t = i / 6 * TAU + 0.3
		local p = (S * CFrame.new(math.cos(t) * 14, math.sin(t) * 11.6, -29)).Position
		thorn(Kit, parent, p, p + S.LookVector * (10 + 5 * (i % 3)) + (S.RightVector * math.cos(t) + S.UpVector * math.sin(t)) * 4, 2.6, RUST, { material = R, t = 0 })
	end
	-- three fins like sails, one torn off and thrust into the snow
	for i, fin in { { 0, 58, 26 }, { 1.95, 46, 22 }, { -1.95, 40, 22 } } do
		local out = S.UpVector * math.cos(fin[1]) + S.RightVector * math.sin(fin[1])
		local root = (S * CFrame.new(0, 0, 12)).Position + out * 11
		if i < 3 then
			blade(parent, root, out - S.LookVector * 0.62, S.LookVector:Cross(out), fin[2], fin[3], 2.6, HULL, { material = M.Metal, t = 0, core = STRIPE })
			thorn(Kit, parent, root + S.LookVector * 16, root + out * fin[2] * 0.4 - S.LookVector * 14, 7, SHADE, { fine = true, material = M.Metal, t = 0, solid = true })
		else
			local lost = ground(x - ahead.X * 30 - ahead.Z * 58, z - ahead.Z * 30 + ahead.X * 58) - Vector3.new(0, 8, 0)
			blade(parent, lost, Vector3.yAxis + ahead * 0.5, Vector3.new(-ahead.Z, 0, ahead.X), 48, 20, 2.6, SHADE, { material = M.Metal, t = 0, core = STRIPE })
		end
	end
	-- engines: one is dead, one still glimmers
	for i, s in { -1, 1 } do
		local E = S * CFrame.new(s * 10.5, -3, 38) * lying
		upCyl(parent, E, 18, 13, SHADE, M.Metal)
		upCyl(parent, E * CFrame.new(0, 8.4, 0), 2.4, 14.6, STEEL, M.Metal)
		local fire = upCyl(parent, E * CFrame.new(0, 9.4, 0), 1, 10, if i == 1 then DARK else C(20, 140, 190), if i == 1 then M.Metal else M.Neon, { deco = true })
		if i == 2 then
			light(fire, C(90, 220, 255), 1.6, 44)
		end
	end
	-- its ear, still turned to the sky
	local dish = S * CFrame.new(-6, 17, -8) * CFrame.Angles(0.5, 0.4, 0.4)
	rod(parent, (S * CFrame.new(-4, 12, -8)).Position, dish.Position, 1.6, STEEL, M.Metal, { deco = true })
	upCyl(parent, dish * CFrame.new(0, 1, 0), 1.6, 17, HULL, M.Metal, { deco = true })
	thorn(Kit, parent, dish.Position, dish * Vector3.new(0, 11, 0), 2, STRIPE, { material = M.Metal, t = 0 })
	ball(parent, S * CFrame.new(2, 13.4, 8), Vector3.new(26, 7, 34), SNOW, M.Snow, { deco = true })
	-- what it lost on the way
	for i = 1, 6 do
		local side = if i % 2 == 0 then 1 else -1
		local px, pz = x - ahead.X * (60 + i * 9) - ahead.Z * side * (34 + i * 5), z - ahead.Z * (60 + i * 9) + ahead.X * side * (34 + i * 5)
		if P.relief.inside(px, pz) > 20 then
			part(parent, CFrame.new(ground(px, pz) + Vector3.new(0, 1.4, 0)) * CFrame.Angles(0.5 * side, i, 0.35), Vector3.new(10, 1.6, 7), skin(i), M.Metal)
		end
	end
end

-- The Colossus: the greatest of the war machines. It stands up to its chest in the plain and still lifts one hand.
function SIGHTS.buried_titan(place, P, _theme, rand, Kit)
	local parent = place.folder
	local ground, x, z = landOf(P, place.sight)
	local at = V(place.sight.flats[1].pos)
	local toward = (V(P.center) - at) * FLAT
	local F = CFrame.lookAt(at, at + toward) * CFrame.Angles(-0.13, 0, 0.12)
	local function plate(i)
		return if i % 3 == 0 then PLATE elseif i % 3 == 1 then C(74, 84, 102) else STEEL
	end
	local MID = C(74, 84, 102)
	-- the chest: a keel of two slanting shields, a collar, and the hole that felled it
	ball(parent, F * CFrame.new(0, 6, 4), Vector3.new(54, 40, 36), DARK, M.Metal, { deco = true })
	for _, s in { -1, 1 } do -- what makes it solid where a plate is missing
		upCyl(parent, F * CFrame.new(s * 9, 1.8, 4), 33, 34, DARK, M.Metal)
	end
	upCyl(parent, F * CFrame.new(0, 20, 4), 7, 25, DARK, M.Metal)
	armour(parent, F * CFrame.new(0, 0, 4), { 31, 20, -8 }, { 27, 18, 17 }, 11, 2.4, plate, { [2] = true })
	armour(parent, F * CFrame.new(0, 0, 4), { 27, 18, 16.6 }, { 12, 10, 27 }, 11, 2.4, plate, { [2] = true, [7] = true })
	for _, s in { -1, 1 } do
		part(parent, F * CFrame.new(s * 9, 9, -15) * CFrame.Angles(0.16, s * -0.5, s * -0.12), Vector3.new(20, 26, 4), PLATE, metalOf(PLATE))
		-- the pauldrons, three shells one over the other, and a horn on each
		local root = F * CFrame.new(s * 28, 22, 4)
		for k = 0, 2 do
			part(parent, root * CFrame.new(s * k * 3.4, 5 - k * 6, 0) * CFrame.Angles(0, 0, s * (-0.2 - k * 0.24)), Vector3.new(23 - k * 2, 5, 29 - k * 4), plate(k), metalOf(plate(k)))
			thorn(Kit, parent, (root * CFrame.new(s * (8 + k * 3), 6 - k * 6, -10 + k * 9)).Position, (root * CFrame.new(s * (20 + k * 5), 25 - k * 13, -14 + k * 12)).Position, 6.5, RUST, { fine = true, material = R, t = 0, solid = true })
		end
	end
	-- the head: a helmet like the bow of a ship, one slit in which it still glimmers, horns that sweep forward
	local H = F * CFrame.new(-1, 40, -3) * CFrame.Angles(-0.26, 0.22, 0.08)
	upCyl(parent, H * CFrame.new(0, -11, 2), 12, 13, DARK, M.Metal)
	part(parent, H * CFrame.new(0, 3, 3), Vector3.new(17, 21, 19), DARK, M.Metal)
	for _, s in { -1, 1 } do
		part(parent, H * CFrame.new(s * 6.2, 9.6, -6) * CFrame.Angles(0.42, s * -0.62, 0), Vector3.new(15, 11, 3.4), PLATE, metalOf(PLATE)) -- brow
		part(parent, H * CFrame.new(s * 6, -4.4, -8.4) * CFrame.Angles(-0.2, s * -0.62, s * 0.16), Vector3.new(14.6, 10, 3.4), STEEL, metalOf(STEEL)) -- cheek
		part(parent, H * CFrame.new(s * 5.4, 2.6, -8.4) * CFrame.Angles(0, s * -0.62, s * 0.26), Vector3.new(10, 2, 2), C(20, 150, 200), M.Neon, { deco = true }) -- eye
		part(parent, H * CFrame.new(s * 10.6, 3, 5) * CFrame.Angles(0, 0, s * 0.1), Vector3.new(3.4, 23, 18), MID, metalOf(MID))
		tusk(Kit, parent, (H * CFrame.new(s * 10, 9, 4)).Position, H.RightVector * s + H.UpVector * 0.5, H.LookVector * 0.8 + H.UpVector, if s < 0 then 58 else 40, 8, { n = 4, turn = 1.4, colors = { RUST, MID }, material = M.Metal, t = 0 })
		for k = 0, 2 do -- the grille over its mouth
			thorn(Kit, parent, (H * CFrame.new(s * (1.6 + k * 3), -7, -12 + k * 2)).Position, (H * CFrame.new(s * (1.2 + k * 2.6), -17, -12.6 + k * 2)).Position, 2.8, C(150, 158, 168), { material = M.Metal, t = 0 })
		end
	end
	thorn(Kit, parent, (H * CFrame.new(0, 12, -8)).Position, (H * CFrame.new(0, 34, 16)).Position, 9, STEEL, { fine = true, material = M.Metal, t = 0 })
	light(anchor(parent, H * CFrame.new(0, 2, -16), nil, "Eyes"), C(90, 220, 255), 2, 46)
	-- the hand it lifts out of the snow
	local spot = V(place.sight.flats[2].pos)
	local away = ((at - spot) * FLAT).Unit
	local side = away:Cross(Vector3.yAxis).Unit
	local wrist = spot + Vector3.new(0, 44, 0) + away * 9
	for _, s in { -1, 1 } do
		bar(parent, spot - Vector3.new(0, 8, 0) + side * s * 3, wrist + side * s * 5, 5.4, 8, if s < 0 then STEEL else MID, M.Metal)
	end
	rod(parent, spot + away * 4, wrist + away * 3, 2.6, C(140, 150, 164), M.Metal, { deco = true })
	bar(parent, spot + Vector3.new(0, 6, 0) - away * 6, wrist - away * 7 - Vector3.new(0, 4, 0), 14, 3, PLATE, metalOf(PLATE), { up = away })
	thorn(Kit, parent, wrist - away * 7 - Vector3.new(0, 6, 0), wrist - away * 24 - Vector3.new(0, 14, 0), 6, RUST, { fine = true, material = R, t = 0 })
	rod(parent, wrist - side * 9, wrist + side * 9, 12, RUST, R)
	local palm = wrist + Vector3.new(0, 11, 0) + away * 3
	bar(parent, wrist, palm + Vector3.new(0, 4, 0), 20, 8, PLATE, metalOf(PLATE), { up = away })
	for i, s in { -1.3, -0.45, 0.45, 1.3, 2.5 } do
		local root = palm + side * s * 7 + Vector3.new(0, if i == 5 then -8 else 2, 0)
		tusk(Kit, parent, root, Vector3.yAxis + side * s * 0.32 - away * 0.25, away, if i == 5 then 24 else 33 - 3 * math.abs(s), 6, { n = 3, turn = 1.5, colors = { STEEL, PLATE }, material = M.Metal, t = 0 })
	end
	ball(parent, F * CFrame.new(3, 29, 13), Vector3.new(38, 7, 22), SNOW, M.Snow, { deco = true })
	-- ice that holds it
	shards(Kit, parent, ground, x, z, 36, 8, 24, ICE, rand)
end

-- A drill as high as a tower, left by those who looked for what shines under the ice. The hole still glows.
function SIGHTS.drill_tower(place, P, _theme, rand, Kit)
	local parent = place.folder
	local ground, x, z = landOf(P, place.sight)
	local hole = ground(x, z)
	local rim = V(place.sight.flats[1].pos).Y
	local top = Vector3.new(hole.X + 5, rim + 96, hole.Z - 3)
	-- three legs in two joints, one has given way, so the tower leans
	for i = 0, 2 do
		local a = i / 3 * TAU + 0.5
		local out = Vector3.new(math.cos(a), 0, math.sin(a))
		local foot = ground(x + out.X * 40, z + out.Z * 40)
		local knee = foot:Lerp(top, 0.45) + out * (if i == 1 then 13 else 8)
		local head = top + out * 6
		for _, s in { -1, 1 } do
			local side = Vector3.new(-out.Z, 0, out.X) * s
			bar(parent, foot + side * 5 - Vector3.new(0, 3, 0), knee + side * 3.4, 2.4, 2.4, STEEL, M.Metal)
			bar(parent, knee + side * 3.4, head + side * 1.6, 2, 2, C(74, 84, 102), M.Metal)
		end
		for k = 1, 3 do -- struts
			local p = foot:Lerp(knee, k / 3.6)
			local w = Vector3.new(-out.Z, 0, out.X) * (5 - k * 0.4)
			bar(parent, p - w, foot:Lerp(knee, (k + 0.8) / 3.6) + w, 1, 1, RUST, R, { deco = true })
		end
		rod(parent, knee - Vector3.new(-out.Z, 0, out.X) * 6, knee + Vector3.new(-out.Z, 0, out.X) * 6, 6, RUST, R)
		thorn(Kit, parent, foot + Vector3.new(0, 7, 0), foot + out * 15 - Vector3.new(0, 4, 0), 7, PLATE, { fine = true, material = M.Metal, t = 0, solid = true })
	end
	-- the head with its motors, and the shaft
	upCyl(parent, CFrame.new(top), 10, 20, C(74, 84, 102), M.Metal)
	upCyl(parent, CFrame.new(top + Vector3.new(0, 7, 0)), 5, 14, STEEL, M.Metal)
	for i = 0, 4 do
		local a = i / 5 * TAU
		local out = Vector3.new(math.cos(a), 0, math.sin(a))
		thorn(Kit, parent, top + out * 8 + Vector3.new(0, 4, 0), top + out * 15 + Vector3.new(0, 19 + i % 2 * 9, 0), 4.4, RUST, { material = R, t = 0 })
	end
	local bottom = hole + Vector3.new(0, 8, 0)
	rod(parent, top, bottom, 5, C(140, 150, 164), M.Metal)
	-- the bit: teeth in a screw, wide above and narrow below
	local long = rim + 26 - bottom.Y
	for i = 0, 15 do
		local t = i / 15
		local a = i * 0.85
		local out = Vector3.new(math.cos(a), 0, math.sin(a))
		local on = bottom + Vector3.new(0, long * t, 0) + (top - bottom) * FLAT * (long * t / (top.Y - bottom.Y))
		thorn(Kit, parent, on + Vector3.new(0, 1.4, 0), on + out * (5 + 9 * t) - Vector3.new(0, 3, 0) + Vector3.new(-out.Z, 0, out.X) * 3, 4 + 3.4 * t, if i % 2 == 0 then PLATE else C(74, 84, 102), { material = M.Metal, t = 0, solid = true })
	end
	thorn(Kit, parent, bottom + Vector3.new(0, 2, 0), hole - Vector3.new(0, 4, 0), 7, STEEL, { fine = true, material = M.Metal, t = 0 })
	upCyl(parent, CFrame.new(hole + Vector3.new(0, 0.3, 0)), 1.4, 17, DEEP_GREEN, M.Neon, { deco = true, name = "Glow" })
	light(anchor(parent, CFrame.new(hole + Vector3.new(0, 14, 0)), nil, "Glow"), C(80, 255, 170), 2.4, 56)
	-- the crawler that brought it, its tracks torn
	local spot = V(place.sight.flats[2].pos)
	local C0 = CFrame.lookAt(spot, spot + Vector3.new(0.8, 0, 0.6)) * CFrame.new(0, 5, 0) * CFrame.Angles(0.1, 0, -0.14)
	part(parent, C0 * CFrame.new(0, 2, 2), Vector3.new(13, 7, 20), C(176, 130, 44), M.Metal)
	part(parent, C0 * CFrame.new(0, 2, -13) * CFrame.Angles(0, PI, 0), Vector3.new(12.4, 7, 10), C(176, 130, 44), M.Metal, { class = "WedgePart" })
	part(parent, C0 * CFrame.new(0, 7, 4), Vector3.new(10, 4, 12), STEEL, M.Metal)
	thorn(Kit, parent, (C0 * CFrame.new(3, 8, 8)).Position, (C0 * CFrame.new(5, 25, 13)).Position, 1.8, RUST, { material = R, t = 0 })
	for _, s in { -1, 1 } do
		for k = -1, 1 do
			upCyl(parent, C0 * CFrame.new(s * 8.4, -2.4, k * 8) * CFrame.Angles(0, 0, PI / 2), 4, 8, DARK, M.Metal, { deco = k == 0 })
		end
		part(parent, C0 * CFrame.new(s * 8.4, 1.8, 0), Vector3.new(4.4, 1.2, 24), RUST, R)
		thorn(Kit, parent, (C0 * CFrame.new(s * 4, 0, -16)).Position, (C0 * CFrame.new(s * 6, -4, -25)).Position, 4, PLATE, { material = M.Metal, t = 0 })
	end
	shards(Kit, parent, ground, x, z, 30, 5, 16, C(80, 190, 170), rand)
end

-- The Leviathan: it broke through the ice to breathe, and the sea closed round it. Its neck, its back in three arcs,
-- its flukes. -z of F: where it looks.
function SIGHTS.leviathan(place, P, _theme, rand, Kit)
	local parent = place.folder
	local ground, x, z = landOf(P, place.sight)
	local HIDE, BACK, SPINE, TOOTH = C(30, 66, 92), C(20, 42, 66), C(70, 176, 184), C(206, 214, 210)
	local toward = Vector3.new(0.86, 0, -0.5).Unit -- to the path
	local side = Vector3.new(-toward.Z, 0, toward.X)
	-- The body along points { studs ahead, studs up, studs to the side, thickness }: an edged piece with a paler belly and a spine on each.
	local function body(list, first: number)
		local points = {}
		for i, p in list do
			local g = ground(x + toward.X * p[1] + side.X * p[3], z + toward.Z * p[1] + side.Z * p[3])
			points[i] = Vector3.new(g.X, V(place.sight.pos).Y + p[2], g.Z)
		end
		for i = 1, #points - 1 do
			local a, b, w = points[i], points[i + 1], list[i][4]
			local dir = (b - a).Unit
			local up = (Vector3.yAxis - dir * dir.Y)
			up = if up.Magnitude < 0.2 then toward * -1 else up.Unit
			if dir.Y > 0.75 then
				up = (-toward - dir * -toward:Dot(dir)).Unit -- on the neck the spines look back
			end
			local across = dir:Cross(up).Unit
			bar(parent, a - dir * w * 0.2, b + dir * w * 0.2, w, w, if (i + first) % 2 == 0 then HIDE else BACK, M.Slate, { up = (up + across).Unit })
			bar(parent, a, b, w * 0.8, w * 1.1, HIDE, M.Slate, { up = up })
			local on = (a + b) / 2 + up * w * 0.6
			thorn(Kit, parent, on, on + up * w * 0.95 - dir * w * 0.7, w * 0.42, SPINE, { t = 0.05, fine = i % 2 == 0 })
		end
		return points
	end
	local neck = body({ { -8, -12, 0, 26 }, { -4, 14, 0, 25 }, { 1, 38, 0, 22 }, { 10, 60, 0, 19 }, { 26, 74, 0, 16 }, { 42, 78, 0, 14 } }, 0)
	body({ { -30, -10, 4, 24 }, { -42, 14, 6, 25 }, { -60, 26, 10, 24 }, { -78, 14, 14, 22 }, { -88, -10, 16, 20 } }, 1)
	body({ { -106, -10, 14, 17 }, { -114, 9, 10, 17 }, { -128, 14, 4, 16 }, { -141, 6, -4, 15 }, { -148, -10, -8, 14 } }, 0)
	-- its flukes beside it
	for _, s in { -1, 1 } do
		local g = ground(x - toward.X * 62 - side.X * 48, z - toward.Z * 62 - side.Z * 48) - Vector3.new(0, 6, 0)
		tusk(Kit, parent, g, Vector3.yAxis + toward * s * 0.3, toward * s, 58, 13, { n = 4, turn = 1.25, colors = { BACK, C(46, 104, 128) }, material = M.Slate, t = 0 })
	end
	-- the head, jaws open, turned down to whoever comes
	local jaw = neck[#neck]
	local H = CFrame.lookAt(jaw + toward * 4, jaw + toward * 30 - Vector3.new(0, 15, 0))
	part(parent, H * CFrame.new(0, 2, 2), Vector3.new(19, 14, 20), BACK, M.Slate)
	part(parent, H * CFrame.new(0, 3.4, -21) * CFrame.Angles(0, PI, 0), Vector3.new(16, 10, 28), HIDE, M.Slate, { class = "WedgePart" })
	part(parent, H * CFrame.new(0, -9, -13) * CFrame.Angles(-0.5, 0, 0), Vector3.new(13, 4, 30), BACK, M.Slate)
	part(parent, H * CFrame.new(0, -5, -9) * CFrame.Angles(-0.3, 0, 0), Vector3.new(9, 1.4, 20), C(60, 20, 44), M.Slate, { deco = true })
	for _, s in { -1, 1 } do
		for k = 0, 4 do
			local up = H * CFrame.new(s * (7 - k * 0.4), -1.6, -7 - k * 6)
			thorn(Kit, parent, up.Position, up * Vector3.new(0, -8 - (k % 2) * 4, -1), 2.8, TOOTH, { t = 0, material = M.Slate })
			if k < 4 then
				local low = H * CFrame.new(0, -9, -13) * CFrame.Angles(-0.5, 0, 0) * CFrame.new(s * 5.4, 1.6, 5 - k * 6)
				thorn(Kit, parent, low.Position, low * Vector3.new(0, 6 + (k % 2) * 3, 0), 2.4, TOOTH, { t = 0, material = M.Slate })
			end
		end
		ball(parent, H * CFrame.new(s * 8.8, 5.6, -8), Vector3.new(2.6, 3.4, 5), C(20, 170, 190), M.Neon, { deco = true })
		thorn(Kit, parent, (H * CFrame.new(s * 5, 10, -12)).Position, (H * CFrame.new(s * 12, 7.4, 1)).Position, 4.6, BACK, { fine = true, t = 0, material = M.Slate }) -- brow
		tusk(Kit, parent, (H * CFrame.new(s * 7, 7, 6)).Position, H.UpVector * 0.4 - H.LookVector + H.RightVector * s * 0.5, H.UpVector, 34, 6, { n = 3, turn = 1.1, colors = { SPINE, TEAL }, t = 0.05 })
		for k = 0, 2 do -- fins behind the jaw
			thorn(Kit, parent, (H * CFrame.new(s * 9, 0 - k * 3, 7)).Position, (H * CFrame.new(s * (25 - k * 4), 7 - k * 9, 20)).Position, 5, SPINE, { t = 0.15 })
		end
	end
	light(anchor(parent, H * CFrame.new(0, -4, -14), nil, "Throat"), C(80, 230, 230), 1.6, 44)
	-- broken ice where it came through
	for _, spot in { { 0, 0, 24, 9, 30 }, { -30, 4, 15, 4, 20 }, { -88, 16, 14, 5, 20 }, { -62, -48, 10, 4, 18 } } do
		shards(Kit, parent, ground, x + toward.X * spot[1] + side.X * spot[2], z + toward.Z * spot[1] + side.Z * spot[2], spot[3], spot[4], spot[5], if spot[3] > 20 then PALE_TEAL else TEAL, rand)
	end
end

-- The crest of the frozen wave reaches out in claws, and ice hangs from its lip.
function SIGHTS.great_wave(place, P, _theme, rand, Kit)
	local parent = place.folder
	local ground = landOf(P, place.sight)
	local wave = OutlandsFrozen.wave
	local n = 0
	for i = 1, #wave - 1 do
		local a, b = wave[i], wave[i + 1]
		local dir = Vector3.new(b[1] - a[1], 0, b[2] - a[2])
		local steps = math.round(dir.Magnitude / 62)
		dir = dir.Unit
		local inward = Vector3.new(dir.Z, 0, -dir.X)
		for k = 0, steps - 1 do
			n += 1
			local t = (k + rand:NextNumber(0.1, 0.6)) / steps
			if (i == 1 and t < 0.3) or (i == #wave - 1 and t > 0.62) then
				continue
			end
			local x, z = a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t
			local foot = ground(x + inward.X * 8, z + inward.Z * 8) - Vector3.new(0, 6, 0)
			local big = if n % 3 == 0 then 1.35 else 0.85
			for _, s in { 0, if n % 2 == 0 then 1 else -1 } do
				local size = big * (if s == 0 then 1 else 0.62)
				tusk(Kit, parent, foot + dir * s * 13, Vector3.yAxis * 0.8 + inward * 0.7 + dir * s * 0.4, inward - Vector3.yAxis * 0.5, 62 * size, 15 * size, {
					n = if s == 0 then 3 else 2, turn = 1.5, colors = if n % 2 == 0 then { TEAL, SNOW } else { ICE, SNOW }, t = 0.06,
				})
			end
		end
	end
end

-- Tusks as high as towers, all bent the same way: the reef on which ships of the old sea broke.
function SIGHTS.fang_reef(place, P, _theme, rand, Kit)
	local parent = place.folder
	local ground, x, z = landOf(P, place.sight)
	local bend = Vector3.new(0.9, 0, 0.45).Unit
	for i, one in { { 0, 0, 124, 22 }, { -26, 30, 92, 17 }, { 30, -34, 78, 15 }, { -44, -22, 66, 13 }, { 26, 26, 54, 11 }, { -6, 62, 58, 11 }, { 62, -56, 46, 9 }, { -64, 34, 44, 9 }, { 8, -62, 50, 10 } } do
		local foot = ground(x + one[1], z + one[2]) - Vector3.new(0, 9, 0)
		tusk(Kit, parent, foot, Vector3.yAxis - bend * 0.35 + Vector3.new(rand:NextNumber(-0.1, 0.1), 0, rand:NextNumber(-0.1, 0.1)), bend, one[3], one[4], {
			n = if one[3] > 60 then 5 else 3, turn = 1.3, colors = if i % 2 == 0 then { C(30, 104, 132), PALE_TEAL } else { C(26, 86, 124), C(104, 196, 214) }, core = if i <= 2 then C(10, 130, 170) else nil,
		})
		if i <= 4 then
			shards(Kit, parent, ground, x + one[1], z + one[2], one[4] * 0.9, 3, one[3] * 0.2, PALE_TEAL, rand)
		end
	end
	light(anchor(parent, CFrame.new(ground(x + 14, z + 4) + Vector3.new(0, 16, 0)), nil, "Glow"), C(80, 220, 230), 1.8, 60)
end

local REGIONS = { -- each with a Random of its own, so that it is the same whatever else is built
	{ id = "glacier_wall", build = wall, seed = 7401 },
	{ id = "aurora_peaks", build = peaks, seed = 7402 },
	{ id = "robot_graveyard", build = graveyard, seed = 7403 },
	{ id = "frozen_sea", build = sea, seed = 7404 },
}

-- Builds the regions that are in `places`.
function RegionsFrozen.build(places, P, theme, _rand, Kit)
	for _, one in REGIONS do
		if places[one.id] then
			one.build(places[one.id], P, theme, Random.new(one.seed), Kit)
		end
	end
end

return RegionsFrozen
