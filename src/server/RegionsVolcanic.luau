-- What stands in the four regions of the Volcanic Planet: Lava River, Basalt Steps, Ash Dunes and Broken
-- Forge, and in the wilds between them (SIGHTS). The ground itself (the river's bed, the terraces, the dunes, and in
-- the wilds the great arch, the chimneys and the stone giant) is in shared/OutlandsVolcanic. Lava is amber, never red: red are the marks of a fight. It hurts nobody; one wades.
local Shared = game:GetService("ReplicatedStorage").Shared
local Layout = require(Shared.Layout)
local OutlandsVolcanic = require(Shared.OutlandsVolcanic)
local Parts = require(script.Parent.WorldParts)

local RegionsVolcanic = {}

local PI = math.pi
local TAU = math.pi * 2
local C = Color3.fromRGB
local M = Enum.Material
local V, part, ball, upCyl = Parts.V, Parts.part, Parts.ball, Parts.upCyl
local light, sparkles, anchor = Parts.light, Parts.sparkles, Parts.anchor

-- How high each landmark rises over the ground it stands on, in studs. The planet's volcano is higher.
local HIGH = { river = 66, steps = 70, dunes = 62, forge = 70 }

local LAVA, HOT = C(204, 78, 6), C(236, 138, 24) -- Neon shows far paler
local EDGE = C(148, 56, 4) -- of a curtain of lava, where it cools
local ROCK, DARK, PALE = C(50, 46, 54), C(30, 27, 34), C(68, 62, 68)
local OBSIDIAN = C(26, 20, 34)
local BONE, OLD_BONE = C(168, 152, 132), C(128, 114, 100)
local IRON, RUST, BRICK = C(48, 45, 52), C(94, 66, 52), C(66, 50, 47)
local ASIDE = Vector3.new(0.3, 0.1, 0.9) -- "up" for what may point straight up itself

-- The ground under a point of the planet (local x, z), in the world.
local function groundAt(P, x: number, z: number): Vector3
	local wx, wz = P.center.x + x, P.center.z + z
	return Vector3.new(wx, Layout.groundHeight(P.id, wx, wz), wz)
end

-- The turn that makes "up" point from a to b.
local function toward(a: Vector3, b: Vector3): CFrame
	return CFrame.lookAt(a, b, ASIDE).Rotation * CFrame.Angles(-PI / 2, 0, 0)
end

---------------------------------------------------------------- shapes of this planet
-- A column with six sides, `f` studs from side to side: three blocks. Their tops differ by a hair, or they flicker.
local function hex(parent, foot: CFrame, h: number, f: number, color: Color3, o)
	local first = nil
	for i = 0, 2 do
		local tall = h - i * 0.04
		local block = part(parent, foot * CFrame.Angles(0, i * PI / 3, 0) * CFrame.new(0, tall / 2, 0), Vector3.new(f / math.sqrt(3), tall, f), color, o and o.material or M.Basalt, o)
		first = first or block
	end
	return first
end

-- A curved horn of rock along the points: thorns that grow out of each other, each thinner than the last.
local function horn(parent, points: { Vector3 }, w: number, color: Color3, Kit, o)
	local n = #points - 1
	for i = 1, n do
		local a, b = points[i], points[i + 1]
		local wide = w * (1 - 0.72 * (i - 1) / n)
		local reach = (b - a).Magnitude * (if i == n then 1 else 2.5)
		Kit.spike(parent, a - (b - a).Unit * wide * 0.3, toward(a, b), reach + wide * 0.3, wide, color, { fine = true, material = o.material, t = o.t or 0, solid = i <= 2, core = if o.core and i <= 2 then o.core else nil })
	end
end

-- A bone along the points: long rounds that run into each other, thinner toward its end, which is a point when it is `sharp`.
local function bone(parent, points: { Vector3 }, w0: number, w1: number, color: Color3, Kit, sharp: boolean?)
	local n = #points - 1
	for i = 1, n do
		local a, b = points[i], points[i + 1]
		local wide = w0 + (w1 - w0) * (i - 1) / math.max(n - 1, 1)
		local long = (b - a).Magnitude
		if i == n and sharp then
			Kit.spike(parent, a - (b - a) * 0.3, toward(a, b), long * 1.3, wide * 1.25, color, { material = M.Limestone, t = 0, fine = true })
		else
			ball(parent, CFrame.lookAt((a + b) / 2, b, ASIDE), Vector3.new(wide, wide * 1.15, long * 2.2), color, M.Limestone, { deco = true })
		end
	end
end

-- A chain that hangs from a to b: links turned against each other.
local function chain(parent, a: Vector3, b: Vector3, sag: number, links: number, size: number)
	local function at(t)
		return a:Lerp(b, t) - Vector3.new(0, sag * 4 * t * (1 - t), 0)
	end
	for i = 1, links do
		local from, to = at((i - 1) / links), at(i / links)
		ball(parent, CFrame.lookAt((from + to) / 2, to, ASIDE) * CFrame.Angles(0, 0, if i % 2 == 0 then PI / 2 else 0), Vector3.new(size, size * 0.42, (to - from).Magnitude * 1.3), IRON, M.CorrodedMetal, { deco = true })
	end
end

-- One large and two small spikes of black glass from one root.
local function shards(parent, foot: Vector3, h: number, turn: number, Kit, glow: boolean?)
	local base = foot - Vector3.new(0, 1.5, 0)
	for k = 0, 2 do
		local lean = CFrame.Angles(0, turn + k * 2.2, 0) * CFrame.Angles(0.12 + k * 0.2, 0, 0)
		Kit.spike(parent, base, lean, h / (1 + k * 0.55), h * 0.24 / (1 + k * 0.2), OBSIDIAN, { fine = k == 0, t = 0.05, solid = k == 0, core = if k == 0 and glow then LAVA else nil })
	end
end

local function embers(parent, at: Vector3, rate: number, high: number, size: number)
	local e = sparkles(anchor(parent, CFrame.new(at), nil, "EmberVent"), HOT, rate, high, 4, size)
	e.EmissionDirection = Enum.NormalId.Top
	e.SpreadAngle = Vector2.new(22, 22)
	return e
end

---------------------------------------------------------------- Lava River
local SURFACE = 2.2 -- of the lava over its bed: to the knees
local WIDE = 28 -- its sheets run on into the banks, so that these draw its outline
-- The sheets of the flow along the points of its surface, with crust that drifts on it.
local function flow(parent, course: { Vector3 }, rand, Kit)
	for i = 1, #course - 1 do
		local a, b = course[i], course[i + 1]
		local cf, long = CFrame.lookAt((a + b) / 2, b), (b - a).Magnitude
		part(parent, cf * CFrame.new(0, -0.2, 0), Vector3.new(WIDE, 0.4, long), LAVA, M.Neon, { deco = true, name = "Lava" })
		upCyl(parent, CFrame.new(b - Vector3.new(0, 0.24, 0)), 0.4, WIDE, LAVA, M.Neon, { deco = true, name = "Lava" })
		-- the hottest of it, in the middle
		ball(parent, cf * CFrame.new(rand:NextNumber(-2, 2), 0, 0), Vector3.new(8, 0.5, long * 1.05), HOT, M.Neon, { deco = true, name = "Lava" })
		-- cooled crust that drifts on it
		local model = Instance.new("Model")
		model.Name = "Crust"
		local s = rand:NextNumber(5, 8)
		local plate = ball(model, cf * CFrame.new((if i % 2 == 1 then -1 else 1) * rand:NextNumber(4, 7), 0, rand:NextNumber(-0.3, 0.3) * long) * CFrame.Angles(0, rand:NextNumber(0, TAU), 0), Vector3.new(s, 1.1, s * 1.7), DARK, M.Basalt, { deco = true })
		model.PrimaryPart = plate
		model.Parent = parent
		Kit.floater(model, 0.3, 4 + i % 4)
	end
end

-- The surface of the lava over a bed { x, z, y } of the data.
local function surfaceOf(P, bed): { Vector3 }
	local course = {}
	for i, p in bed do
		course[i] = V(P.center) + Vector3.new(p[1], p[3] + SURFACE, p[2])
	end
	return course
end

local function river(place, P, _theme, _rand, Kit)
	local parent, region = place.folder, place.region
	local rand = Random.new(1101)
	local mark = V(region.landmark.pos)
	local course = surfaceOf(P, OutlandsVolcanic.river)
	flow(parent, course, rand, Kit)
	light(part(parent, CFrame.new(course[4] + Vector3.new(0, 5, 0)), Vector3.new(1, 1, 1), LAVA, M.Neon, { deco = true, t = 1 }), C(255, 140, 50), 1.6, 58)
	light(part(parent, CFrame.new(course[6] + Vector3.new(0, 5, 0)), Vector3.new(1, 1, 1), LAVA, M.Neon, { deco = true, t = 1 }), C(255, 140, 50), 1.6, 58)
	embers(parent, course[3], 8, 9, 0.6)
	embers(parent, course[5], 8, 9, 0.6)

	-- its spring: a gate of horns that bend over a boiling pool
	local front = ((course[2] - mark) * Vector3.new(1, 0, 1)).Unit
	-- the gate looks half down the river, half to whoever lands
	local seen = ((V(region.pads[1].pos) - mark) * Vector3.new(1, 0, 1)).Unit
	front = (front + seen).Unit
	local side = front:Cross(Vector3.yAxis)
	local high = HIGH.river
	upCyl(parent, CFrame.new(mark + Vector3.new(0, 0.5, 0)), 0.6, 25, LAVA, M.Neon, { deco = true, name = "Lava" })
	ball(parent, CFrame.new(mark + Vector3.new(0, 0.4, 0)), Vector3.new(15, 4, 15), HOT, M.Neon, { deco = true, name = "Lava" })
	do -- it runs out of the pool into the bed
		local from, to = mark + (course[2] - mark).Unit * 10 + Vector3.new(0, 0.6, 0), course[1]:Lerp(course[2], 0.55)
		ball(parent, CFrame.lookAt((from + to) / 2, to), Vector3.new(16, 2.2, (to - from).Magnitude * 1.3), LAVA, M.Neon, { deco = true, name = "Lava" })
	end
	for _, s in { -1, 1 } do
		local function at(out, up, along)
			return mark + side * s * out + Vector3.new(0, up, 0) + front * along
		end
		horn(parent, { at(15, -3, 0), at(24, high * 0.17, 0), at(29, high * 0.38, -1), at(28, high * 0.6, -2), at(20, high * 0.8, -3), at(3, high, -4) }, 14, ROCK, Kit, { material = M.Basalt, core = nil })
		horn(parent, { at(13, -3, -12), at(21, high * 0.17, -17), at(24, high * 0.36, -21), at(17, high * 0.55, -25) }, 9, DARK, Kit, { material = M.Basalt })
	end
	local heart = Instance.new("Model") -- a great piece of Fire Glass hangs between them
	heart.Name = "Shard"
	local at = mark + Vector3.new(0, high * 0.42, 0)
	local body = Kit.crystal(heart, at, CFrame.new(), high * 0.24, 8, C(255, 120, 30), { fine = true, deco = true, core = HOT, t = 0.3 })
	Kit.crystal(heart, at, CFrame.Angles(PI, 0, 0), high * 0.16, 8, C(255, 120, 30), { fine = true, deco = true, t = 0.3 })
	heart.PrimaryPart = body
	heart.Parent = parent
	Kit.floater(heart, 2.4, 6)
	light(body, C(255, 170, 100), 1, 60)
	embers(parent, mark + Vector3.new(0, 1, 0), 26, 22, 0.9)

	for i, s in { { 262, -222, 15 }, { 322, -270, 18 }, { 372, -262, 13 }, { 282, -346, 16 } } do
		if P.relief.inside(s[1], s[2]) > 14 and Layout.isClear(P.id, P.center.x + s[1], P.center.z + s[2], 2) then
			shards(parent, groundAt(P, s[1], s[2]), s[3], i * 1.7, Kit, i % 2 == 0)
		end
	end
	-- a geyser of lava throws one up to the chest
	local spring = OutlandsVolcanic.geyser
	Kit.geyser(parent, groundAt(P, spring[1], spring[2]), {
		height = 58, every = 6, color = LAVA, rock = PALE, rockMat = M.Basalt, radius = 6,
		to = V(region.spot.chest) + Vector3.new(-9, 0, 4),
	})
end

---------------------------------------------------------------- Basalt Steps
local GREYS = { C(58, 54, 62), C(46, 43, 50), C(70, 65, 70) }

-- Where a terrace begins, seen from the middle of the terraces toward `angle` degrees: the outermost place that is
-- `level` high.
local function brink(P, angle: number, level: number): (number, number, Vector3)
	local middle = OutlandsVolcanic.steps.middle
	local ux, uz = math.cos(math.rad(angle)), math.sin(math.rad(angle))
	for d = 130, 10, -1 do
		if groundAt(P, middle[1] + ux * d, middle[2] + uz * d).Y >= P.groundY + level - 0.6 then
			return middle[1] + ux * d, middle[2] + uz * d, Vector3.new(ux, 0, uz)
		end
	end
	error("no terrace " .. level)
end

local function steps(place, P, _theme, _rand, Kit)
	local parent, region = place.folder, place.region
	local rand = Random.new(1102)
	local data = OutlandsVolcanic.steps
	local mark = V(region.landmark.pos)
	-- the Giant's Organ: columns that wind upward round the highest one. Each is one step higher than the last
	local f = 8.4
	local cells = {}
	for q = -2, 2 do
		for r = -2, 2 do
			local ring = math.max(math.abs(q), math.abs(r), math.abs(q + r))
			if ring <= 2 then
				local x, z = f * (q + r / 2), f * r * math.sqrt(3) / 2
				table.insert(cells, { x = x, z = z, ring = ring, angle = (math.atan2(z, x) + 0.1) % TAU })
			end
		end
	end
	table.sort(cells, function(a, b)
		if a.ring ~= b.ring then
			return a.ring > b.ring
		end
		return a.angle < b.angle
	end)
	local high = 0
	local rise = HIGH.steps / #cells
	for n, cell in cells do
		high = n * rise
		hex(parent, CFrame.new(mark + Vector3.new(cell.x, -3, cell.z)) * CFrame.Angles(0, PI / 6, 0), high + 3, f, GREYS[1 + (n * 2 + cell.ring) % 3], { name = "Column" })
	end
	-- fire between the columns, and on the highest
	for i = 0, 5 do
		local a = i / 6 * TAU + PI / 6
		local at = mark + Vector3.new(math.cos(a), 0, math.sin(a)) * f * 1.53
		part(parent, CFrame.new(at + Vector3.new(0, 12 + i * 3.4, 0)) * CFrame.Angles(0, -a, 0), Vector3.new(1.5, 24 + i * 6.8, 0.7), LAVA, M.Neon, { deco = true })
	end
	local crown = Kit.spike(parent, mark + Vector3.new(0, high - 1, 0), CFrame.Angles(0.06, 0, 0.04), 9, 3.4, C(255, 120, 30), { fine = true, core = HOT, t = 0.3 })
	light(crown, C(255, 170, 100), 1.1, 60)
	embers(parent, mark + Vector3.new(0, high + 3, 0), 10, 10, 0.6)

	-- stairs of columns, up from terrace to terrace
	for i, stair in { { 122, 1 }, { 132, 2 }, { 146, 3 }, { 186, 4 }, { 60, 4 } } do
		local top = data.foot + stair[2] * data.step
		local x, z, out = brink(P, stair[1], top)
		local along = out:Cross(Vector3.yAxis)
		for k = 0, 2 do
			local at = Vector3.new(P.center.x + x, P.groundY + top - data.step - 4, P.center.z + z) + out * (1.5 + k * 4.6) + along * (k * 3.6)
			hex(parent, CFrame.new(at) * CFrame.Angles(0, i, 0), data.step * (1 - k / 3) + 4.1, 7, GREYS[1 + (i + k) % 3], { name = "Step" })
		end
	end
	-- a column that rises out of the ground lifts one from the gully to the third terrace
	local lift = OutlandsVolcanic.lift
	local low = groundAt(P, lift[1], lift[2])
	local top = P.groundY + data.foot + 3 * data.step
	local cage = Instance.new("Model")
	cage.Name = "RisingColumn"
	local floor = upCyl(cage, CFrame.new(low + Vector3.new(0, 0.5, 0)), 0.8, 12.6, PALE, M.Basalt, { name = "Floor" })
	upCyl(cage, CFrame.new(low + Vector3.new(0, 0.1, 0)), 0.5, 13.4, HOT, M.Neon, { deco = true })
	hex(cage, CFrame.new(low - Vector3.new(0, 27, 0)), 26.8, 11.6, GREYS[2], { deco = true })
	cage.PrimaryPart = floor
	cage.Parent = parent
	Kit.lift(cage, top - low.Y - 0.6, { travel = 6, rest = 4 })
	local inward = ((mark - low) * Vector3.new(1, 0, 1)).Unit
	for k = -1, 1 do -- what one steps over onto the terrace
		local dir = CFrame.Angles(0, k * 0.85, 0):VectorToWorldSpace(inward)
		hex(parent, CFrame.new(low + dir * 11.4 - Vector3.new(0, 4, 0)) * CFrame.Angles(0, math.atan2(dir.X, dir.Z), 0), top - low.Y + 4 - 0.2 * math.abs(k), 9.4, GREYS[2 + k], { name = "Step" })
	end
	hex(parent, CFrame.new(low + inward * 20 - Vector3.new(0, 4, 0)) * CFrame.Angles(0, math.atan2(inward.X, inward.Z), 0), top - low.Y + 4, 9.4, GREYS[1], { name = "Step" })
	-- broken groups of columns round the terraces
	for i, g in { { -196, -304, 24 }, { -300, -186, 20 }, { -374, -214, 27 }, { -232, -352, 22 } } do
		if P.relief.inside(g[1], g[2]) > 16 and Layout.isClear(P.id, P.center.x + g[1], P.center.z + g[2], 8) then
			local lean = CFrame.Angles(rand:NextNumber(-0.12, 0.12), i, rand:NextNumber(-0.12, 0.12))
			for k = 0, 2 do
				local a = k * TAU / 3 + i
				local at = groundAt(P, g[1] + math.cos(a) * 4, g[2] + math.sin(a) * 4) - Vector3.new(0, 4, 0)
				hex(parent, CFrame.new(at) * lean, g[3] * (1 - k * 0.27) + 4, 7, GREYS[1 + (i + k) % 3])
			end
		end
	end
end

---------------------------------------------------------------- Ash Dunes
local function dunes(place, P, _theme, _rand, Kit)
	local parent = place.folder
	local rand = Random.new(1103)
	local line = OutlandsVolcanic.beast
	local function along(t: number): (Vector3, Vector3) -- a place on its back, and the way to its head
		local s = math.clamp(t, 0, 0.999) * (#line - 1)
		local i = math.floor(s) + 1
		local a, b = line[i], line[i + 1]
		local at = groundAt(P, a[1] + (b[1] - a[1]) * (s % 1), a[2] + (b[2] - a[2]) * (s % 1))
		return at, Vector3.new(b[1] - a[1], 0, b[2] - a[2]).Unit
	end
	-- its back, half in the ash, with a row of thorns
	for i = 0, 9 do
		local at, ahead = along(i / 9.6)
		local s = 6 + 5 * math.sin(PI * i / 9)
		local middle = at + Vector3.new(0, s * 0.15, 0)
		ball(parent, CFrame.lookAt(middle, middle + ahead), Vector3.new(s * 2, s, 9.5), if i % 2 == 0 then BONE else OLD_BONE, M.Limestone, { deco = true })
		local tip = middle + Vector3.new(0, s * 1.7, 0) - ahead * s * 0.8
		Kit.spike(parent, middle, toward(middle, tip), (tip - middle).Magnitude, s * 0.6, OLD_BONE, { material = M.Limestone, t = 0 })
	end
	-- its ribs, up out of the ground and together over one's head
	local RIBS = { 0.62, 0.8, 0.94, 1, 0.95, 0.84, 0.7 }
	for i, share in RIBS do
		local at, ahead = along(0.16 + 0.64 * (i - 1) / (#RIBS - 1))
		local side = ahead:Cross(Vector3.yAxis)
		local high, wide = HIGH.dunes * share, 20 * (0.6 + 0.4 * share)
		for _, s in { -1, 1 } do
			local points = {}
			local broken = (i == 3 and s == 1) or (i == 6 and s == -1)
			for _, p in { { 0.62, -0.07 }, { 0.95, 0.2 }, { 1.08, 0.46 }, { 0.9, 0.7 }, { 0.55, 0.88 }, { 0.1, 1 } } do
				table.insert(points, Vector3.new(at.X, at.Y + high * p[2], at.Z) + side * s * wide * p[1] - ahead * 9 * p[2] * p[2])
				if broken and #points == 4 then
					break
				end
			end
			bone(parent, points, 6.4 * (0.6 + 0.4 * share), 2, if (i + s) % 3 == 0 then OLD_BONE else BONE, Kit)
			-- what stops one is a post inside its foot
			part(parent, CFrame.lookAt((points[1] + points[2]) / 2, points[2], ASIDE), Vector3.new(3, 3, (points[2] - points[1]).Magnitude), BONE, M.Limestone, { t = 1, name = "Collider" })
		end
	end
	-- its head: it still looks at whoever lands
	local neck, ahead = along(1)
	local side = ahead:Cross(Vector3.yAxis)
	local function at(right: number, up: number, front: number): Vector3
		return neck + side * right + Vector3.new(0, up, 0) + ahead * front
	end
	local function round(right, up, front, size, color, material, tilt, roll)
		local c = at(right, up, front)
		return ball(parent, CFrame.lookAt(c, c + ahead) * CFrame.Angles(tilt or 0, 0, roll or 0), size, color, material or M.Limestone, { deco = true })
	end
	round(0, 9, 12, Vector3.new(21, 17, 24), BONE)
	round(0, 7, 25, Vector3.new(12, 9.5, 27), BONE, nil, -0.14)
	round(0, 5.6, 36, Vector3.new(8.4, 6.6, 15), BONE, nil, -0.2)
	Kit.spike(parent, at(0, 7, 36), toward(at(0, 7, 36), at(0, 18, 43)), 13, 4, OLD_BONE, { material = M.Limestone, t = 0, fine = true })
	round(0, 0.6, 24, Vector3.new(13, 4, 36), OLD_BONE) -- the jaw, in the ash
	for _, s in { -1, 1 } do
		round(s * 6.4, 13.6, 19, Vector3.new(9.5, 3.4, 13), OLD_BONE, nil, -0.3, s * 0.5) -- brows, drawn together
		round(s * 6.2, 10.4, 20, Vector3.new(7.4, 5.4, 8), DARK, M.Basalt, nil, s * 0.5)
		local eye = round(s * 6.4, 10.2, 22.9, Vector3.new(3.4, 1.3, 2.6), HOT, M.Neon, nil, s * 0.5)
		if s == 1 then
			light(eye, C(255, 160, 60), 0.7, 26)
		end
		round(s * 2.7, 7.4, 40, Vector3.new(1.3, 1.5, 4), DARK, M.Basalt, 0.3, s * 0.6)
		bone(parent, { at(s * 7, 13, 7), at(s * 15, 18, 2), at(s * 22, 26, 1), at(s * 24, 36, 7), at(s * 20, 47, 20) }, 7.5, 4, OLD_BONE, Kit, true)
		for k = 0, 4 do
			local root = at(s * (6 - k * 0.65), 5 - k * 0.25, 21 + k * 4.6)
			Kit.spike(parent, root, toward(root, root + Vector3.new(0, -1, 0) + side * s * 0.18), if k == 3 then 7 else 4.6, 2, BONE, { material = M.Limestone, t = 0 })
		end
	end
	part(parent, CFrame.lookAt(at(0, 8, 17), at(0, 8, 30)), Vector3.new(13, 14, 34), BONE, M.Limestone, { t = 1, name = "Collider" })
	light(anchor(parent, CFrame.new(at(0, 24, 44)), nil, "SkullLight"), C(255, 210, 170), 0.55, 60)

	-- a chute of black glass from the top of the hill to the beast's tail
	local chute, points = OutlandsVolcanic.slide, {}
	for i = 0, 6 do
		local t = i / 6
		local x, z = chute[1][1] + (chute[2][1] - chute[1][1]) * t, chute[1][2] + (chute[2][2] - chute[1][2]) * t
		table.insert(points, groundAt(P, x, z) + Vector3.new(0, if i == 1 then 1.7 else 1.1, 0))
	end
	Kit.slide(parent, points, 9, 42, OBSIDIAN, M.Glass)
	-- black glass between the dunes
	for i, s in { { 344, 120, 17 }, { 190, 296, 15 }, { 260, 190, 14 }, { 396, 214, 18 } } do
		if P.relief.inside(s[1], s[2]) > 14 and Layout.isClear(P.id, P.center.x + s[1], P.center.z + s[2], 2) then
			shards(parent, groundAt(P, s[1], s[2]), s[3], i * 1.9 + rand:NextNumber(0, 0.4), Kit)
		end
	end
end

---------------------------------------------------------------- Broken Forge
-- A chimney of `count` courses, each narrower than the one below, broken off at its top. Answers its mouth.
local function chimney(parent, foot: CFrame, count: number, tall: number, f0: number, f1: number)
	for i = 0, count - 1 do
		local f = f0 + (f1 - f0) * i / (count - 1)
		hex(parent, foot * CFrame.new(0, i * tall, 0) * CFrame.Angles(0, i * 0.09, 0), tall + 0.1, f, if i % 3 == 1 then C(56, 44, 43) else BRICK, { material = M.Brick })
		if i % 2 == 0 and i > 0 then
			upCyl(parent, foot * CFrame.new(0, i * tall, 0), 1.3, f * 1.2, RUST, M.CorrodedMetal, { deco = true })
		end
	end
	local mouth = foot * CFrame.new(0, count * tall, 0)
	for i = 0, 5 do -- what is left of the next course
		local h = ({ 9, 4, 7, 2.5, 6, 3.5 })[i + 1]
		part(parent, mouth * CFrame.Angles(0, i * TAU / 6, 0) * CFrame.new(0, h / 2, f1 / 2 - 1), Vector3.new(f1 * 0.55, h, 2), BRICK, M.Brick, { class = "WedgePart", deco = true })
	end
	upCyl(parent, mouth * CFrame.new(0, 0.2, 0), 0.6, f1 * 0.78, LAVA, M.Neon, { deco = true })
	return mouth
end

local function beam(parent, a: Vector3, b: Vector3, wide: number, high: number, color: Color3)
	return part(parent, CFrame.lookAt((a + b) / 2, b), Vector3.new(wide, high, (b - a).Magnitude), color, M.CorrodedMetal, { deco = true })
end

local function forge(place, P, _theme, _rand, Kit)
	local parent, region = place.folder, place.region
	local mark = V(region.landmark.pos)
	local up = Vector3.yAxis
	local stand = groundAt(P, OutlandsVolcanic.anvil[1], OutlandsVolcanic.anvil[2])
	local ahead = ((stand - mark) * Vector3.new(1, 0, 1)).Unit
	local side = ahead:Cross(up)

	-- the great chimney, with iron thorns against its sides
	local tall = (HIGH.forge - 9) / 7
	local mouth = chimney(parent, CFrame.lookAt(mark - up * 1, mark - up + ahead), 7, tall, 20, 12.5)
	light(anchor(parent, mouth * CFrame.new(0, 6, 0), nil, "Fire"), C(255, 160, 80), 1.4, 60)
	embers(parent, mouth.Position + up * 2, 22, 16, 1)
	local smoke = sparkles(anchor(parent, mouth * CFrame.new(0, 3, 0), nil, "Smoke"), C(52, 46, 48), 5, 9, 9, 7)
	smoke.LightEmission, smoke.EmissionDirection, smoke.SpreadAngle = 0, Enum.NormalId.Top, Vector2.new(9, 9)
	for i = 0, 3 do
		local a = (i + 0.5) / 4 * TAU
		local out = ahead * math.cos(a) + side * math.sin(a)
		local foot, tip = mark + out * 17 - up * 3, mark + out * 8.4 + up * (42 + 6 * (i % 2))
		Kit.spike(parent, foot, toward(foot, tip), (tip - foot).Magnitude, 7.5, IRON, { fine = true, material = M.Metal, t = 0, solid = true })
	end
	-- the furnace is a maw
	local maw = mark + ahead * 9.4 + up * 6.5
	local face = CFrame.lookAt(maw, maw + ahead)
	ball(parent, face, Vector3.new(14, 14, 4), DARK, M.CorrodedMetal, { deco = true })
	local fire = ball(parent, face * CFrame.new(0, 0, -0.9), Vector3.new(11, 10.5, 3.4), LAVA, M.Neon, { deco = true })
	light(fire, C(255, 150, 70), 1.2, 44)
	for i = -2, 2 do
		for _, s in { -1, 1 } do
			local reach = 5.2 - 0.6 * math.abs(i)
			local root = (face * CFrame.new(i * 2.1, s * (6.2 - 0.55 * i * i), -2)).Position
			Kit.spike(parent, root, toward(root, root - up * s), reach, 2.2, IRON, { material = M.Metal, t = 0 })
		end
	end
	-- a second one that leans, and a third that fell
	local second = groundAt(P, -322, 298)
	chimney(parent, CFrame.new(second - up * 3) * CFrame.Angles(0, 2.6, 0) * CFrame.Angles(0.19, 0, 0), 5, 8, 12, 8.4)
	local fallen = groundAt(P, -262, 312)
	for i = 0, 2 do
		local cf = CFrame.new(fallen + Vector3.new(-i * 11, 2.6, i * 5)) * CFrame.Angles(0, 0.42 + i * 0.12, 0) * CFrame.Angles(0, 0, PI / 2 + 0.08 * i)
		hex(parent, cf * CFrame.Angles(0, i * 0.4, 0), 9, 10 - i * 1.2, BRICK, { material = M.Brick })
	end

	-- the anvil, as big as a house: its heel points to the slag heap, its horn away from it
	local heap = V(region.spot.chest)
	local long = ((heap - stand) * Vector3.new(1, 0, 1)).Unit
	local a = CFrame.lookAt(stand, stand - long) -- its -z is where the horn points
	local top = heap.Y - stand.Y
	part(parent, a * CFrame.new(0, 1.6, 0), Vector3.new(15, 4, 24), IRON, M.Metal)
	for _, s in { 0, 1 } do
		part(parent, a * CFrame.Angles(0, s * PI, 0) * CFrame.new(0, 6.1, -7.6), Vector3.new(10, 5, 7), IRON, M.Metal, { class = "WedgePart" })
	end
	part(parent, a * CFrame.new(0, top / 2, 0), Vector3.new(8.5, top - 5, 9), IRON, M.Metal)
	part(parent, a * CFrame.new(0, top - 3, 1), Vector3.new(12, 6, 28), C(58, 55, 62), M.Metal, { name = "Anvil" })
	part(parent, a * CFrame.new(0, top - 7.4, 10) * CFrame.Angles(PI, 0, 0), Vector3.new(9, 3, 10), IRON, M.Metal, { class = "WedgePart" })
	local root = (a * CFrame.new(0, top - 3.4, -12)).Position
	Kit.spike(parent, root, toward(root, (a * CFrame.new(0, top - 0.5, -34)).Position), 22, 8.4, C(58, 55, 62), { fine = true, material = M.Metal, t = 0, solid = true })
	-- on it lies a blade that never cooled
	local blade = a * CFrame.new(0, top + 0.35, 0) * CFrame.Angles(0, 0.16, 0)
	part(parent, blade * CFrame.new(0, 0, 1), Vector3.new(3.4, 0.6, 18), LAVA, M.Neon, { deco = true })
	part(parent, blade * CFrame.new(0, 0, -11.5) * CFrame.Angles(0, 0, PI / 2), Vector3.new(0.6, 3.4, 7), LAVA, M.Neon, { class = "WedgePart", deco = true })
	part(parent, blade * CFrame.new(0, 0.1, 10.4), Vector3.new(8, 0.9, 1.6), RUST, M.CorrodedMetal, { deco = true })

	-- a crane out of the chimney; the hammer still rises and falls on its chains
	local arm = HIGH.forge * 0.8
	local from, to = mark + up * arm, stand + up * (arm + mark.Y - stand.Y + 5) + ahead * 9
	beam(parent, from, to, 3, 4, RUST)
	beam(parent, mark + ahead * 6 + up * arm * 0.6, from:Lerp(to, 0.6), 2, 2.4, RUST)
	Kit.spike(parent, to, toward(to, to + ahead * 2 - up), 9, 4, IRON, { fine = true, material = M.CorrodedMetal, t = 0 })
	local hammer = Instance.new("Model")
	hammer.Name = "Hammer"
	local head = stand + up * (top + 19)
	local lying = CFrame.lookAt(head, head + long) * CFrame.Angles(PI / 2, 0, 0)
	local block = hex(hammer, lying * CFrame.new(0, -9, 0), 18, 10.5, IRON, { material = M.Metal, deco = true })
	for _, s in { -1, 1 } do
		hex(hammer, lying * CFrame.new(0, s * 7.4 - 1, 0), 2, 12, RUST, { material = M.CorrodedMetal, deco = true })
	end
	part(hammer, CFrame.new(head + ahead * 13), Vector3.new(2.4, 2.4, 2.4), RUST, M.CorrodedMetal, { deco = true })
	part(hammer, CFrame.lookAt(head + ahead * 12, head + ahead * 20), Vector3.new(2, 2, 22), C(74, 58, 50), M.Wood, { deco = true })
	for _, s in { -1, 1 } do
		chain(hammer, head + long * s * 6 + up * 4, head + up * (to.Y - head.Y - 7), 0, 7, 2.4)
	end
	hammer.PrimaryPart = block
	hammer.Parent = parent
	Kit.floater(hammer, 4, 6)
	-- chains from the great chimney down into the yard
	for i, s in { -1, 1 } do
		local hold = mark - ahead * 8 + side * s * 34
		chain(parent, mark + up * HIGH.forge * 0.72 + side * s * 7, groundAt(P, hold.X - P.center.x, hold.Z - P.center.z), 7 + i * 2, 12, 2.8)
	end
	-- over the swinging bridge one gets from the slag heap onto the anvil
	Kit.bridge(parent, heap - long * 13 + up * 0.3, stand + long * 14.6 + up * (top + 0.2), { width = 7, sag = 3.5, color = C(70, 62, 62), material = M.DiamondPlate, rope = C(84, 74, 72) })
	-- ingots left in their moulds
	for i = 0, 2 do
		local at = CFrame.new(mark + ahead * 24 - side * (12 + i * 5) + up * 0.6) * CFrame.lookAt(Vector3.zero, side).Rotation
		part(parent, at, Vector3.new(7, 1.4, 3.4), DARK, M.CorrodedMetal)
		part(parent, at * CFrame.new(0, 0.6, 0), Vector3.new(5.6, 0.5, 2), LAVA, M.Neon, { deco = true })
	end
end

local BUILD = { lava_river = river, basalt_steps = steps, ash_dunes = dunes, broken_forge = forge }

---------------------------------------------------------------- the wilds
local SIGHTS = {}
RegionsVolcanic.SIGHTS = SIGHTS
local UP = Vector3.yAxis
local FLAT = Vector3.new(1, 0, 1)
local WHITE_HOT = C(246, 176, 70)

-- A blade that stands on `foot`: wide, thin and pointed, four sides. core: fire inside.
local function blade(parent, foot: Vector3, lean: CFrame, h: number, w: number, d: number, color: Color3, o)
	local first = nil
	local function sides(wide, deep, high, tint, material, clear, solid)
		for i = 0, 3 do
			local a, b = wide, deep
			if i % 2 == 1 then
				a, b = deep, wide
			end
			local side = part(parent, CFrame.new(foot) * lean * CFrame.Angles(0, i * PI / 2, 0) * CFrame.new(-a / 4, high / 2, b / 4), Vector3.new(a / 2, high, b / 2), tint, material, { class = "CornerWedgePart", t = clear, refl = if material == M.Glass then 0.12 else nil, deco = not solid })
			first = first or side
		end
	end
	sides(w, d, h, color, o.material or M.Glass, o.t or 0.04, o.solid)
	if o.core then
		sides(w * 0.12, d * 1.5, h * 0.8, o.core, M.Neon, 0, false)
	end
	return first
end

local function smoke(parent, at: Vector3, size: number, dark: Color3?)
	local s = sparkles(anchor(parent, CFrame.new(at), nil, "Smoke"), dark or C(62, 54, 54), 5, 12, 9, size)
	s.LightEmission, s.EmissionDirection, s.SpreadAngle = 0, Enum.NormalId.Top, Vector2.new(9, 9)
	return s
end

-- The nearest place to x, z (real, local) where nothing else stands, on the ground.
local function clearSpot(P, x: number, z: number, room: number): Vector3
	for ring = 0, 8 do
		for k = 0, 7 do
			local a = k / 8 * TAU
			local px, pz = P.center.x + x + math.cos(a) * ring * 6, P.center.z + z + math.sin(a) * ring * 6
			if Layout.isClear(P.id, px, pz, room) then
				return Vector3.new(px, Layout.groundHeight(P.id, px, pz), pz)
			end
		end
	end
	error(`no clear place near {x}, {z}`)
end

local function here(place, x: number, up: number, z: number): Vector3 -- counted from the sight's middle and first flat place, if it has one
	local at, first = place.sight.pos, place.sight.flats[1]
	local floor = if first then first.pos else at
	return Vector3.new(at.x + x, floor.y + up, at.z + z)
end

-- The great river, over which a bridge once led; at the edge of the land it falls into space.
function SIGHTS.broken_bridge(place, P, _theme, rand, Kit)
	local parent = place.folder
	local course = surfaceOf(P, OutlandsVolcanic.course)
	do -- up to the edge
		local last, before = course[#course], course[#course - 1]
		local t = 1
		while t > 0 do
			local at = before:Lerp(last, t)
			if P.relief.inside(at.X - P.center.x, at.Z - P.center.z) > 3 then
				break
			end
			t -= 0.02
		end
		course[#course] = before:Lerp(last, t)
	end
	flow(parent, course, rand, Kit)
	local edge = course[#course]
	local out = ((edge - course[#course - 1]) * FLAT).Unit
	local across = CFrame.lookAt(Vector3.zero, out).Rotation
	for _, drop in { { 0, 74, 17 }, { -9, 46, 12 }, { 9, 58, 13 }, { -4, 62, 9 } } do
		local at = edge + out:Cross(UP) * drop[1]
		while P.relief.inside(at.X - P.center.x, at.Z - P.center.z) < 2 do
			at -= out
		end
		ball(parent, CFrame.new(at - Vector3.new(0, drop[2] / 2 - 5, 0)) * across, Vector3.new(drop[3], drop[2], 13), if drop[1] == 0 then HOT else LAVA, M.Neon, { deco = true, name = "Lava" })
	end
	embers(parent, edge, 20, 16, 1.2)

	local flats = place.sight.flats
	local a, b = V(flats[1].pos), V(flats[2].pos)
	local middle = (a + b) / 2
	local TOP = 27 -- of the road over the towers' feet
	for side, foot in { a, b } do
		local away = ((foot - middle) * FLAT).Unit
		local along = away:Cross(UP)
		-- a gate of four fins: two high, two low, each a wedge against a wedge, leaning over the road
		for _, s in { -1, 1 } do
			local broken = side == 2 and s == 1
			for _, fin in { { 0, if broken then 52 else 92, 26, 7 }, { 11, 44, 20, 5 } } do
				local cf = CFrame.lookAt(foot + along * s * (13.5 + fin[4] / 2) + away * fin[1] - UP * 5, foot + along * s * (13.5 + fin[4] / 2) + away * (fin[1] + 9) - UP * 5) * CFrame.Angles(0, 0, -s * 0.05)
				for _, turn in { 0, PI } do
					part(parent, cf * CFrame.Angles(0, turn, 0) * CFrame.new(0, fin[2] / 2, -fin[3] / 4), Vector3.new(fin[4], fin[2], fin[3] / 2), if fin[1] == 0 then ROCK else DARK, M.Slate, { class = "WedgePart" })
				end
				-- fire has eaten into it
				part(parent, cf * CFrame.new(0, fin[2] * 0.36, 0) * CFrame.Angles(0.3, 0, 0), Vector3.new(fin[4] + 0.3, fin[2] * 0.4, 0.9), LAVA, M.Neon, { deco = true })
			end
			-- thorns on its back, and what still holds the road
			for k = 1, 3 do
				local root = foot + along * s * 17 + UP * (12 + k * 13) + away * (12 - k * 3)
				Kit.spike(parent, root, toward(root, root + away * 2 + UP * 0.8), 15 - k * 2, 5, DARK, { material = M.Slate, t = 0 })
			end
			chain(parent, foot + along * s * 13 + UP * (if broken then 42 else 66), foot + along * s * 9.5 - away * 22 + UP * (TOP + 1), 5, 9, 3)
		end
		if side == 1 then
			local lintel = foot + UP * 60
			part(parent, CFrame.lookAt(lintel, lintel + along), Vector3.new(6, 7, 34), ROCK, M.Slate)
			for k = -1, 1 do
				local root = lintel + along * k * 8 - UP * 3
				Kit.spike(parent, root, toward(root, root - UP), 13 - math.abs(k) * 4, 5, DARK, { material = M.Slate, t = 0 })
			end
		end
		-- the road: up from the land, through the gate, and off in the air
		local last = nil
		local reach = { 112, 94, 76, 58, 44, 28, if side == 1 then 15 else 19 }
		for i, d in reach do
			local at = Vector3.new(middle.X, 0, middle.Z) + away * d
			local ground = Layout.groundHeight(P.id, at.X, at.Z)
			local begin = flats[side + 2].pos.y
			local level = begin + (foot.Y + TOP - begin) * math.clamp((112 - d) / 54, 0, 1)
			at = Vector3.new(at.X, if i == 1 then ground - 0.6 else math.max(level, ground + 0.4), at.Z)
			if last then
				local cf = CFrame.lookAt((last + at) / 2, at)
				local long = (at - last).Magnitude
				part(parent, cf * CFrame.new(0, -1.5, 0), Vector3.new(19 - i * 0.02, 3, long + 0.6), if i % 2 == 0 then C(78, 62, 60) else C(68, 55, 55), M.Cobblestone, { name = "Road" })
				for _, s in { -1, 1 } do
					if (i + s + side) % 4 ~= 0 then -- what is left of its walls
						part(parent, cf * CFrame.new(s * 9.2, 1.1, 0) * CFrame.Angles(0, if s == 1 then 0 else PI, 0), Vector3.new(1.8, 3, long * 0.8), ROCK, M.Slate, { class = "WedgePart" })
					end
				end
				if i >= 6 then -- its ribs hang down torn
					for _, s in { -1, 1 } do
						local root = (cf * CFrame.new(s * 6, -2, -long * 0.2)).Position
						Kit.spike(parent, root, toward(root, root - UP * 2 - away), 13, 5, DARK, { material = M.Slate, t = 0 })
					end
				end
			end
			last = at
		end
	end
	-- the pieces that fell lie in the lava
	for i, p in { { 6, -5, 0.5, 13 }, { -7, 4, -0.42, 11 }, { 2, 13, 0.8, 8 } } do
		local lies = Vector3.new(middle.X, course[4].Y + 1, middle.Z) + Vector3.new(p[1] * 1.6, 0, p[2])
		part(parent, CFrame.new(lies) * CFrame.Angles(p[3], i * 1.3, 0.3), Vector3.new(14, 3.4, p[4]), C(68, 55, 55), M.Cobblestone, { class = "WedgePart", deco = true })
	end
	light(anchor(parent, CFrame.new(middle.X, course[4].Y + 7, middle.Z), nil, "Fire"), C(255, 140, 50), 1.3, 60)
	light(anchor(parent, CFrame.new(edge + UP * 6), nil, "Fire"), C(255, 140, 50), 1.3, 60)
	embers(parent, Vector3.new(middle.X, course[4].Y, middle.Z), 14, 14, 0.9)
end

-- A rock arch over the glowing stream: lava still runs from its crown.
function SIGHTS.lava_arch(place, P, _theme, rand, Kit)
	local parent = place.folder
	local at = place.sight.pos
	local function ground(x, z)
		return groundAt(P, at.x - P.center.x + x, at.z - P.center.z + z)
	end
	-- A curtain of lava: sheets of uneven width that overlap, dark at their edges and brightest in the middle, from
	-- both sides. Each layer is a little thicker than the one round it. { x, width, how far its end stays over the ground }
	local function crown(x)
		return P.groundY + 67 - math.abs(x) * 0.42
	end
	local function sheet(x, wide, over, thick, color)
		local top, low = crown(x), ground(x, 0).Y + over
		local count = math.ceil((top - low) / 20)
		local step = (top - low) / count
		for i = 1, count do
			local y = top - (i - 0.5) * step
			local sway = math.sin(y * 0.11 + x) * wide * 0.07 + rand:NextNumber(-0.05, 0.05) * wide
			ball(parent, CFrame.new(at.x + x * (0.78 + 0.45 * (y - low) / (crown(x) - ground(x, 0).Y)) + sway, y, at.z + math.sin(x * 1.7) * 0.5) * CFrame.Angles(0, 0, rand:NextNumber(-0.05, 0.05)), Vector3.new(wide * rand:NextNumber(0.86, 1.14), step * 2.1, thick), color, M.Neon, { deco = true, name = "Lava" })
		end
	end
	-- a torn end: a tongue that grows thin on its way down
	local function tongue(x, wide, from, long, thick, color)
		ball(parent, CFrame.new(at.x + x, ground(x, 0).Y + from - long * 0.32, at.z) * CFrame.Angles(0, 0, rand:NextNumber(-0.07, 0.07)), Vector3.new(wide, long, thick), color, M.Neon, { deco = true, name = "Lava" })
	end
	for _, d in { { -22, 12, 34 }, { -11, 15, 16 }, { 3, 18, 0 }, { 14, 13, 24 }, { 23, 10, 42 } } do
		sheet(d[1], d[2], d[3], 1.6, EDGE)
	end
	for _, d in { { -11, 9, 21 }, { 2, 13, 0 }, { 13.5, 7.5, 30 } } do
		sheet(d[1], d[2], d[3], 2.6, LAVA)
	end
	for _, d in { { 2.5, 6.5, 0 } } do
		sheet(d[1], d[2], d[3], 3.5, HOT)
	end
	for _, d in { { -21.5, 3.8, 36, 32 }, { -16, 4.4, 27, 34 }, { -8.5, 5, 17, 34 }, { 10, 4.2, 22, 34 }, { 20.5, 4, 44, 36 } } do
		tongue(d[1], d[2], d[3], d[4], 1.5, EDGE)
		if d[2] >= 4 then
			tongue(d[1], d[2] * 0.5, d[3] + 3, d[4] * 0.8, 2.3, LAVA)
		end
	end
	-- the pool where it lands, splashes round it, and drops on their way down
	for _, d in { { 1, 0, 56, 34, 1.5, EDGE }, { -15, 6, 30, 24, 1.3, EDGE }, { 2, 0, 42, 24, 2, LAVA }, { 2, 0, 24, 14, 2.5, HOT } } do
		ball(parent, CFrame.new(Vector3.new(at.x + d[1], ground(1, 0).Y + 0.4, at.z + d[2])) * CFrame.Angles(0, d[1] * 0.1, 0), Vector3.new(d[3], d[5] * 2, d[4]), d[6], M.Neon, { deco = true, name = "Lava" })
	end
	for i, d in { { -13, 5, 6 }, { -10, -5, 9 }, { -3, 6, 5 }, { 2, -6, 10 }, { 9, 5, 8 }, { 13, -4, 5 }, { 16, 3, 10 } } do
		local foot = ground(d[1], d[2])
		ball(parent, CFrame.new(foot + UP * d[3] * 0.4) * CFrame.Angles(d[2] * 0.07, 0, -d[1] * 0.035), Vector3.new(1.6, d[3], 1.6), if i % 3 == 1 then HOT else LAVA, M.Neon, { deco = true, name = "Lava" })
	end
	for _, side in { -1, 1 } do
		local drops = sparkles(anchor(parent, CFrame.new(at.x + side * 9, P.groundY + 58, at.z), nil, "Drops"), HOT, 14, 34, 1.8, 1.1)
		drops.EmissionDirection = Enum.NormalId.Bottom
		drops.SpreadAngle = Vector2.new(9, 9)
	end
	embers(parent, ground(4, 0) + UP * 2, 30, 16, 1.3)
	-- the crown glows where it breaks out
	for i = -1, 1 do
		ball(parent, CFrame.new(at.x + i * 9, P.groundY + 68 - math.abs(i) * 4, at.z) * CFrame.Angles(0, 0, -i * 0.4), Vector3.new(13, 3, 21), LAVA, M.Neon, { deco = true, name = "Lava" })
	end
	-- the claw behind it ends in a point
	local claw = Vector3.new(at.x + 48, P.groundY + 63, at.z + 50)
	Kit.spike(parent, claw, toward(claw, claw + Vector3.new(-3, -0.5, -0.3)), 40, 15, C(62, 52, 54), { fine = true, material = M.Slate, t = 0 })
	-- thorns on the back of the arch
	for _, k in { { -52, 38, -0.9, 20 }, { -38, 60, -0.6, 25 }, { -20, 72, -0.25, 19 }, { 24, 70, 0.3, 21 }, { 42, 56, 0.7, 24 }, { 56, 34, 1, 18 } } do
		Kit.spike(parent, Vector3.new(at.x + k[1], P.groundY + k[2], at.z), CFrame.Angles(0, 0, -k[3]), k[4], 8, ROCK, { fine = true, material = M.Slate, t = 0 })
	end
	for i, s in { { -44, 30, 22 }, { 40, -34, 26 }, { -30, -40, 16 }, { 20, 42, 14 } } do
		shards(parent, clearSpot(P, at.x - P.center.x + s[1], at.z - P.center.z + s[2], 6), s[3], i * 1.3 + rand:NextNumber(0, 0.5), Kit, i <= 2)
	end
	light(anchor(parent, CFrame.new(ground(0, 0) + UP * 10), nil, "Fire"), C(255, 150, 60), 1.4, 60)
	light(anchor(parent, CFrame.new(at.x, P.groundY + 58, at.z + 12), nil, "Fire"), C(255, 150, 60), 0.9, 50)
	embers(parent, ground(0, 0), 26, 22, 1)
end

-- A cargo ship that came down in two pieces: its engines point at the sky, its ram has dug itself in.
local HULL, HULL_DARK, STRIPE = C(92, 82, 80), C(58, 52, 55), C(176, 112, 36)
-- Plates round an axis: rings = { { along, half width, half height } }; open[n] = that plate is torn off.
local function hull(parent, cf: CFrame, rings, open, tint)
	local n, count = 0, 8
	for i = 1, #rings - 1 do
		local p, q = rings[i], rings[i + 1]
		for k = 0, count - 1 do
			n += 1
			if open[n] then
				continue
			end
			local a = (k + 0.5) / count * TAU
			local function on(ring, at)
				return Vector3.new(math.cos(at) * ring[2], math.sin(at) * ring[3], -ring[1])
			end
			local from, to = on(p, a), on(q, a)
			local half = PI / count
			local wide = math.max((on(p, a - half) - on(p, a + half)).Magnitude, (on(q, a - half) - on(q, a + half)).Magnitude)
			local out = Vector3.new(math.cos(a) / p[2], math.sin(a) / p[3], 0).Unit
			part(parent, cf * CFrame.lookAt((from + to) / 2, to, out), Vector3.new(wide * 1.04, 1.6, (to - from).Magnitude + 0.8), if (k + i) % 4 == 1 and tint then STRIPE elseif (k * 3 + i) % 3 == 0 then HULL_DARK else HULL, if k % 3 == 0 then M.CorrodedMetal else M.DiamondPlate)
		end
	end
end
function SIGHTS.cargo_wreck(place, P, _theme, _rand, Kit)
	local parent = place.folder
	-- the stern stands up out of the ground
	local root = here(place, 6, -7, 6)
	local tip = here(place, 40, 62, -22)
	local stern = CFrame.lookAt(root, tip, UP) -- its -z goes up along the ship
	local long = (tip - root).Magnitude
	hull(parent, stern, { { 0, 14, 11 }, { long * 0.34, 17, 13 }, { long * 0.68, 18, 14 }, { long, 13, 11 } }, { [3] = true, [6] = true, [7] = true, [11] = true, [12] = true, [15] = true, [22] = true }, true)
	ball(parent, stern * CFrame.new(0, 0, -long * 0.5), Vector3.new(25, 18, long * 1.06), C(24, 20, 24), M.Metal, { deco = true })
	-- ribs where the plates are gone
	for i = 0, 3 do
		local at = stern * CFrame.new(0, 0, -long * (0.08 + i * 0.13))
		for k = 0, 3 do
			local a = PI * (0.16 + k * 0.2)
			local p, q = Vector3.new(math.cos(a) * 16.4, math.sin(a) * 12.8, 0), Vector3.new(math.cos(a + 0.66) * 16.4, math.sin(a + 0.66) * 12.8, 0)
			part(parent, at * CFrame.lookAt((p + q) / 2, q, Vector3.zAxis), Vector3.new(1.5, 1.8, (q - p).Magnitude * 1.05), RUST, M.CorrodedMetal, { deco = true })
		end
	end
	-- three engines, one of them still burns
	for i, e in { { -8.5, -3, 11 }, { 8.5, -3, 11 }, { 0, 7, 9 } } do
		local at = stern * CFrame.new(e[1], e[2], -long) * CFrame.Angles(-PI / 2, 0, 0)
		upCyl(parent, at * CFrame.new(0, 2, 0), 8, e[3] * 0.8, HULL_DARK, M.Metal)
		upCyl(parent, at * CFrame.new(0, 7, 0), 4, e[3], RUST, M.CorrodedMetal)
		upCyl(parent, at * CFrame.new(0, 9.1, 0), 0.4, e[3] * 0.72, if i == 1 then HOT else C(90, 40, 14), M.Neon, { deco = true })
		if i == 1 then
			local fire = embers(parent, (at * CFrame.new(0, 9, 0)).Position, 26, 18, 1.4)
			fire.EmissionDirection = Enum.NormalId.Top
			light(anchor(parent, at * CFrame.new(0, 13, 0), nil, "Fire"), C(255, 160, 70), 1.2, 56)
			smoke(parent, (at * CFrame.new(0, 12, 0)).Position, 9)
		end
	end
	-- fins, swept back
	for _, s in { -1, 1 } do
		local foot = (stern * CFrame.new(s * 15, 0, -long * 0.62)).Position
		local to = (stern * CFrame.new(s * 40, 4, -long * 1.08)).Position
		blade(parent, foot, toward(foot, to), (to - foot).Magnitude, 26, 3.4, HULL_DARK, { material = M.Metal, t = 0 })
	end
	local keel = (stern * CFrame.new(0, 12, -long * 0.6)).Position
	blade(parent, keel, toward(keel, (stern * CFrame.new(0, 40, -long * 1.12)).Position), 36, 22, 3.4, RUST, { material = M.CorrodedMetal, t = 0 })
	-- the bow lies apart: a ram with a face
	local nose = CFrame.lookAt(here(place, -28, 9, 26), here(place, -74, -2, 60))
	hull(parent, nose, { { 0, 15, 12 }, { 20, 14, 11 }, { 38, 8, 6 } }, { [2] = true, [3] = true, [11] = true }, false)
	ball(parent, nose * CFrame.new(0, 0, -16), Vector3.new(24, 18, 42), C(24, 20, 24), M.Metal, { deco = true })
	for _, s in { -1, 1 } do
		part(parent, nose * CFrame.new(s * 9.6, 6, -27) * CFrame.Angles(-0.3, s * 0.32, s * 0.5), Vector3.new(7, 1.4, 1.6), HOT, M.Neon, { deco = true }) -- its windows, like slit eyes
		for k = 0, 2 do -- torn beams between the two pieces
			local from = (nose * CFrame.new(s * (4 + k * 4), 7 - k * 5, 0)).Position
			Kit.spike(parent, from, toward(from, from + (root - from).Unit * 2 + UP * (0.9 - k * 0.6)), 17 - k * 3, 2.6, RUST, { material = M.CorrodedMetal, t = 0 })
		end
		local jaw = (nose * CFrame.new(s * 5, -1, -34)).Position
		Kit.spike(parent, jaw, toward(jaw, (nose * CFrame.new(s * 2, 1, -60)).Position), 26, 8, HULL_DARK, { fine = true, material = M.Metal, t = 0 })
	end
	-- its cargo
	for i, c in { { -8, 44, 0.2, 0.5 }, { 34, 26, 0.12, 1.2 }, { 30, 38, -0.3, 2.1 }, { -52, 6, 0.4, 0.1 }, { 6, -36, 0.16, 2.6 } } do
		local at = clearSpot(P, place.sight.pos.x - P.center.x + c[1], place.sight.pos.z - P.center.z + c[2], 9)
		local cf = CFrame.new(at + UP * 2.4) * CFrame.Angles(c[3], c[4], c[3] * 0.6)
		part(parent, cf, Vector3.new(8, 7, 15), ({ C(128, 60, 34), C(70, 66, 70), STRIPE })[1 + i % 3], M.CorrodedMetal)
		for _, s in { -1, 1 } do
			part(parent, cf * CFrame.new(0, 0, s * 6.4), Vector3.new(8.6, 7.6, 1.2), HULL_DARK, M.Metal, { deco = true })
		end
	end
end

-- Nine blades of black glass round a pit of fire, all bent toward it.
function SIGHTS.blade_ring(place, _P, _theme, rand, Kit)
	local parent = place.folder
	local HIGHS = { 94, 62, 78, 54, 88, 66, 74, 50, 82 }
	for i, high in HIGHS do
		local a = i / #HIGHS * TAU + 0.3
		local out = Vector3.new(math.cos(a), 0, math.sin(a))
		local foot = here(place, out.X * 50, -5, out.Z * 50)
		-- its wide side looks to the middle; it leans in, then a second point grows out of its back
		local face = CFrame.lookAt(Vector3.zero, out).Rotation
		blade(parent, foot, face * CFrame.Angles(0.3, 0, rand:NextNumber(-0.09, 0.09)), high, 19, 6.5, C(66, 46, 62), { solid = true, core = if i % 2 == 1 then LAVA else nil })
		blade(parent, foot + out * 4 - out:Cross(UP) * 7, face * CFrame.Angles(-0.2, 0, 0.3), high * 0.46, 11, 4.5, C(98, 34, 34), { solid = true })
	end
	-- the pit, and what hangs over it
	upCyl(parent, CFrame.new(here(place, 0, 0.25, 0)), 0.5, 26, LAVA, M.Neon, { deco = true, name = "Lava" })
	ball(parent, CFrame.new(here(place, 0, 0.3, 0)), Vector3.new(16, 3, 16), HOT, M.Neon, { deco = true, name = "Lava" })
	for i = 0, 6 do
		local a = i / 7 * TAU
		local root = here(place, math.cos(a) * 14, -2, math.sin(a) * 14)
		Kit.spike(parent, root, toward(root, root + UP * 1.2 + Vector3.new(math.cos(a), 0, math.sin(a))), 9 + i % 3 * 3, 5, OBSIDIAN, { t = 0.05 })
	end
	local heart = Instance.new("Model")
	heart.Name = "Splinter"
	local at = here(place, 0, 30, 0)
	local body = blade(heart, at, CFrame.new(), 22, 9, 5, C(255, 110, 30), { core = HOT, t = 0.25 })
	blade(heart, at, CFrame.Angles(PI, 0.02, 0), 15, 9, 5, C(255, 110, 30), { t = 0.25 })
	heart.PrimaryPart = body
	heart.Parent = parent
	Kit.floater(heart, 3, 7)
	light(anchor(parent, CFrame.new(here(place, 0, 16, 0)), nil, "Fire"), C(255, 150, 60), 1.4, 60)
	embers(parent, here(place, 0, 1, 0), 24, 24, 1)
end

-- Where lightning struck the desert it left trees of glass that still glow.
function SIGHTS.storm_glass(place, _P, _theme, rand, Kit)
	local parent = place.folder
	for n, flat in place.sight.flats do
		local high = ({ 96, 66, 78, 48 })[n]
		local foot = V(flat.pos) - UP * 4
		local at, wide = foot, high * 0.115
		local turn = n * 1.7
		-- the way of the bolt: from side to side, each stretch thinner
		for k = 1, 4 do
			local side = Vector3.new(math.cos(turn + k * 2.4), 0, math.sin(turn + k * 2.4))
			local to = at + UP * high * (0.3 - 0.025 * k) + side * high * 0.12
			local reach = (to - at).Magnitude
			Kit.spike(parent, at, toward(at, to), reach * (if k == 4 then 1.1 else 1.9), wide, C(255, 206, 128), { fine = k <= 2, t = 0.42, solid = k == 1, core = WHITE_HOT })
			for b = 1, if k == 1 then 1 else 2 do -- its branches fork once more
				local a = turn + k * 2.4 + PI * (if b == 1 then 0.8 else 1.35) + rand:NextNumber(-0.3, 0.3)
				local dir = Vector3.new(math.cos(a), 0.75, math.sin(a)).Unit
				local long = high * (0.34 - k * 0.045)
				local from = at:Lerp(to, 0.75)
				Kit.spike(parent, from - dir * 1.5, toward(from, from + dir), long, wide * 0.62, C(255, 186, 96), { t = 0.3 })
				local fork = from + dir * long * 0.42
				local up = (dir + UP * 1.1).Unit
				Kit.spike(parent, fork, toward(fork, fork + up), long * 0.66, wide * 0.42, WHITE_HOT, { material = M.Neon, t = 0 })
			end
			at, wide = to, wide * 0.72
		end
		-- the ground melted round its foot
		for k = 0, 2 do
			local a = turn + k * 2.1
			ball(parent, CFrame.new(foot + UP * 4.2 + Vector3.new(math.cos(a), 0, math.sin(a)) * 5) * CFrame.Angles(0, -a, 0), Vector3.new(13, 1.2, 3.4), LAVA, M.Neon, { deco = true, name = "Lava" })
		end
	end
	light(anchor(parent, CFrame.new(V(place.sight.flats[1].pos) + UP * 26), nil, "Fire"), C(255, 180, 110), 1.3, 60)
	light(anchor(parent, CFrame.new(V(place.sight.flats[3].pos) + UP * 20), nil, "Fire"), C(255, 180, 110), 1, 50)
	embers(parent, V(place.sight.flats[1].pos), 16, 30, 0.7)
end

-- The giant's rock is ground; here it gets its horns, its claws and the fire that never went out in it.
function SIGHTS.petrified_giant(place, P, _theme, _rand, Kit)
	local parent = place.folder
	local function at(x, up, z)
		return here(place, x, up, z)
	end
	local STONE = C(120, 92, 78)
	-- a point on the rock as one sees it from the front
	local balls = {}
	for _, stamp in OutlandsVolcanic.wilds.stamps do
		local b, middle = stamp.ball, OutlandsVolcanic.giant
		if (b[1] - middle[1]) ^ 2 + (b[3] - middle[2]) ^ 2 < 90 ^ 2 then
			table.insert(balls, { b[1] - middle[1], b[2] + P.groundY - place.sight.flats[1].pos.y, b[3] - middle[2], stamp.r })
		end
	end
	local function skin(x: number, up: number): number
		local z = 40
		for _, b in balls do
			local off = b[4] ^ 2 - (b[1] - x) ^ 2 - (b[2] - up) ^ 2
			if off > 0 then
				z = math.min(z, b[3] - math.sqrt(off))
			end
		end
		return z
	end
	for _, s in { -1, 1 } do
		-- horns, forward and up; one is broken
		local points = { at(s * 8, 84, -15), at(s * 19, 89, -14), at(s * 27, 97, -20), at(s * 27, 107, -30) }
		if s == -1 then
			points[4] = nil
		end
		horn(parent, points, 9, OLD_BONE, Kit, { material = M.Limestone })
		ball(parent, CFrame.new(at(s * 5.6, 81.2, skin(s * 5.6, 81.2) + 0.2)) * CFrame.Angles(0, 0, s * 0.42), Vector3.new(7, 2, 3), HOT, M.Neon, { deco = true })
		for k = 0, 2 do -- teeth of the jaw
			local x = s * (1.5 + k * 2.4)
			local root = at(x, 70.5, skin(x, 70.5) + 0.6)
			Kit.spike(parent, root, toward(root, root + UP - Vector3.zAxis * 0.2), 6 - k, 2.2, OLD_BONE, { material = M.Limestone, t = 0 })
		end
		for k = 0, 2 do -- blades along its forearms
			local root = if s == 1 then at(66, 46 + k * 11, -16 - k * 6) else at(-57, 34 - k * 9, -10 - k * 9)
			Kit.spike(parent, root, toward(root, root + Vector3.new(s, 0.7, 0.5)), 25 - k * 3, 8, DARK, { material = M.Slate, t = 0 })
		end
		for k = 0, 2 do -- plates on its shoulders
			local root = at(s * (28 + k * 8), 60 - k * 5, 3)
			Kit.spike(parent, root, toward(root, root + UP * 1.5 + Vector3.new(s, 0, 0.5)), 38 - k * 5, 13 - k * 2, STONE, { fine = true, material = M.Slate, t = 0 })
		end
	end
	for k = 0, 4 do
		-- the hand toward the sky: claws spread like a crown
		local a = (k / 5) * TAU + 0.4
		local palm = at(62, 90, -37)
		local dir = (Vector3.new(math.cos(a) * 0.75, 1, math.sin(a) * 0.75)).Unit
		local joint = palm + dir * 12
		Kit.spike(parent, palm, toward(palm, joint), 17, 5.4, STONE, { material = M.Slate, t = 0 })
		Kit.spike(parent, joint, toward(joint, joint + UP * 1.3 - Vector3.new(math.cos(a), 0, math.sin(a)) * 0.6), 13, 3.6, DARK, { material = M.Slate, t = 0 })
		-- the fist: claws dug into the ground
		local b = -PI / 2 + (k - 2) * 0.42
		local knuckle = at(-52 + math.cos(b) * 9, 8, -40 + math.sin(b) * 9)
		Kit.spike(parent, knuckle, toward(knuckle, knuckle + Vector3.new(math.cos(b), -0.75, math.sin(b))), 14, 5, DARK, { material = M.Slate, t = 0 })
		-- ridge of its back
		local spine = at(0, 66 - k * 11, 16 + k * 3 - k * k * 0.3)
		Kit.spike(parent, spine, toward(spine, spine + Vector3.new(0, 0.9, 1)), 46 - k * 4, 13, STONE, { fine = true, material = M.Slate, t = 0 })
	end
	-- cracks: fire in its chest, its arms and its knee
	for _, c in { -- x, height, width, length, turn
		{ 6, 55, 2.8, 15, -0.5 }, { 1, 45, 3.4, 15, 0.55 }, { 0, 34, 2.8, 13, -0.35 }, { 3, 24, 2.2, 11, 0.4 }, { -11, 43, 2, 14, 1.15 }, { 12, 40, 2, 12, -1 },
		{ 62, 46, 2.2, 13, 0.4 }, { -57, 24, 2.2, 13, -0.3 }, { 27, 22, 2.4, 12, 0.5 }, { -20, 57, 2, 13, 0.9 },
	} do
		ball(parent, CFrame.new(at(c[1], c[2], skin(c[1], c[2]) + 0.6)) * CFrame.Angles(0, 0, c[5]), Vector3.new(c[3], c[4], 4.4), LAVA, M.Neon, { deco = true, name = "Lava" })
	end
	light(anchor(parent, CFrame.new(at(0, 44, -36)), nil, "Fire"), C(255, 150, 60), 1.1, 50)
	light(anchor(parent, CFrame.new(at(0, 82, -42)), nil, "Fire"), C(255, 200, 150), 0.7, 40)
	embers(parent, at(0, 48, -20), 9, 10, 0.8)
end

-- Chimneys of slag with fire in their mouths.
function SIGHTS.smoking_vents(place, _P, _theme, _rand, Kit)
	local parent = place.folder
	for i, v in OutlandsVolcanic.vents do
		local mouth = here(place, v[1] + v[4], v[3], v[2] + v[5])
		ball(parent, CFrame.new(mouth - UP * 1.2), Vector3.new(8.4, 4.4, 8.4), HOT, M.Neon, { deco = true, name = "Lava" })
		for k = 0, 3 do -- its torn rim
			local a = k / 4 * TAU + i
			local out = Vector3.new(math.cos(a), 0, math.sin(a))
			local root = mouth + out * 3.8 - UP * 4
			Kit.spike(parent, root, toward(root, root + UP * 1.6 + out * (0.5 + k * 0.1)), 9 + (k * 5 + i) % 5, 5, if k % 2 == 0 then ROCK else DARK, { material = M.Slate, t = 0 })
		end
		if v[3] > 40 then -- what ran over runs down its side
			local a = i * 1.9
			local out = Vector3.new(math.cos(a), 0, math.sin(a))
			local low = here(place, v[1] - v[4] * 0.1, v[3] * 0.52, v[2] - v[5] * 0.1) + out * v[6] * 0.62
			local top = mouth + out * 4.4 - UP * 1
			ball(parent, CFrame.lookAt((top + low) / 2, top, ASIDE), Vector3.new(3, 3, (top - low).Magnitude * 1.1), LAVA, M.Neon, { deco = true, name = "Lava" })
			smoke(parent, mouth + UP * 3, 7 + v[3] * 0.05)
		end
		embers(parent, mouth, 7, 12, 0.8)
	end
	local first = OutlandsVolcanic.vents[1]
	light(anchor(parent, CFrame.new(here(place, first[4], first[3] + 6, first[5])), nil, "Fire"), C(255, 150, 60), 1.2, 60)
	light(anchor(parent, CFrame.new(here(place, 12, 14, 20)), nil, "Fire"), C(255, 150, 60), 0.9, 56)
	for i, s in { { 20, 34, 13 }, { -22, -38, 15 }, { 46, 0, 12 } } do
		shards(parent, here(place, s[1], 0, s[2]), s[3], i * 1.4, Kit, i == 1)
	end
end

-- A drill as big as a tower that broke out of the ground from below.
function SIGHTS.giant_drill(place, _P, _theme, _rand, Kit)
	local parent = place.folder
	local foot, tip = here(place, -9, -10, 0), here(place, 40, 88, -8)
	local axis = CFrame.new(foot) * toward(foot, tip) -- its +y goes to the tip
	local long = (tip - foot).Magnitude
	local COLLAR = 0.36 -- up to here it is the shaft
	upCyl(parent, axis * CFrame.new(0, long * COLLAR / 2, 0), long * COLLAR, 21, IRON, M.Metal)
	for i, r in { { 0.14, 25 }, { 0.25, 24 }, { 0.36, 31 } } do
		upCyl(parent, axis * CFrame.new(0, long * r[1], 0), if i == 3 then 5 else 3, r[2], RUST, M.CorrodedMetal)
	end
	-- the bit: courses that turn and taper
	local COURSES = 7
	local function wide(t) -- half its width, t from the collar to the tip
		return 14.5 * (1 - t) ^ 0.85 + 1
	end
	for i = 0, COURSES - 1 do
		local t = i / COURSES
		local h = long * (1 - COLLAR) / COURSES
		hex(parent, axis * CFrame.new(0, long * COLLAR + i * h, 0) * CFrame.Angles(0, i * 0.35, 0), h + 0.5, wide(t) * 1.72, if i % 2 == 0 then C(86, 78, 80) else IRON, { material = M.Metal })
	end
	Kit.spike(parent, (axis * CFrame.new(0, long * 0.93, 0)).Position, axis.Rotation, 15, 7, C(150, 140, 136), { fine = true, material = M.Metal, t = 0 })
	-- two spirals of teeth, like a screw
	for n = 0, 25 do
		local t = (n // 2) / 13
		local a = (n // 2) * 0.62 + (n % 2) * PI
		local r = wide(t)
		local cf = axis * CFrame.new(0, long * (COLLAR + (1 - COLLAR) * t * 0.94), 0) * CFrame.Angles(0, a, 0)
		local root, to = (cf * CFrame.new(r * 0.7, 0, 0)).Position, (cf * CFrame.new(r * 0.7 + 8, 4, 5)).Position
		Kit.spike(parent, root, toward(root, to), 8 + r * 0.72, 3 + r * 0.42, if n % 4 < 2 then RUST else C(118, 104, 98), { material = M.CorrodedMetal, t = 0 })
	end
	-- slabs of the ground it broke through stand round it, tilted outward; under them it still glows
	for i = 0, 8 do
		local a = i / 9 * TAU + 0.2
		local out = Vector3.new(math.cos(a), 0, math.sin(a))
		local root = here(place, out.X * 26, -6, out.Z * 26)
		blade(parent, root, CFrame.lookAt(Vector3.zero, out).Rotation * CFrame.Angles(-0.42 - i % 3 * 0.12, 0, (i % 2 - 0.5) * 0.4), 24 + i * 7 % 13, 17, 7, if i % 3 == 0 then C(118, 62, 42) else ROCK, { material = M.Slate, t = 0, solid = true })
	end
	for i = 0, 4 do
		local a = i / 5 * TAU + 0.5
		ball(parent, CFrame.new(here(place, math.cos(a) * 15 - 4, 0.4, math.sin(a) * 15)) * CFrame.Angles(0, -a, 0), Vector3.new(5, 3, 14), LAVA, M.Neon, { deco = true, name = "Lava" })
	end
	for i, s in { -1, 1 } do
		local from = (axis * CFrame.new(s * 12, long * COLLAR, 0)).Position
		chain(parent, from, here(place, 14 + i * 9, 1, s * 33), 6, 10, 3)
	end
	light(anchor(parent, CFrame.new(here(place, 8, 9, 16)), nil, "Fire"), C(255, 150, 60), 1.3, 56)
	embers(parent, here(place, -4, 1, 0), 16, 16, 0.9)
	smoke(parent, here(place, -12, 4, -6), 9)
end

-- Hot springs: blue water in rings of coloured ground (OutlandsVolcanic).
function SIGHTS.hot_springs(place, P, _theme, _rand, Kit)
	local parent = place.folder
	for i, spring in OutlandsVolcanic.springs do
		if i <= 3 then
			local steam = smoke(parent, Vector3.new(place.sight.pos.x + spring[1], P.groundY + spring[4], place.sight.pos.z + spring[2]), 6 + spring[3] * 0.18, C(196, 190, 184))
			steam.Rate = 3 + spring[3] * 0.08
		end
	end
	-- the smallest but one throws whoever stands in it into the air
	local geyser = OutlandsVolcanic.springs[4]
	Kit.geyser(parent, Vector3.new(place.sight.pos.x + geyser[1], P.groundY + geyser[4] + 0.1, place.sight.pos.z + geyser[2]), {
		height = 55, every = 7, color = C(70, 190, 190), rock = C(196, 158, 72), rockMat = M.Sandstone, radius = 6,
	})
	light(anchor(parent, CFrame.new(here(place, 0, 8, 0)), nil, "Glow"), C(110, 220, 220), 1, 56)
	-- crust of sulphur grew into thorns round the towers
	for i, s in { { -52, -30, 26 }, { -84, -18, 18 }, { -48, -66, 20 }, { 46, -66, 16 }, { 16, -70, 13 } } do
		local root = here(place, s[1], -3, s[2])
		for k = 0, 2 do
			local lean = CFrame.Angles(0, i * 1.3 + k * 2.1, 0) * CFrame.Angles(0.14 + k * 0.2, 0, 0)
			Kit.spike(parent, root, lean, s[3] / (1 + k * 0.5), s[3] * 0.34, if k == 0 then C(204, 160, 62) else C(176, 118, 50), { fine = k == 0, material = M.Sandstone, t = 0, solid = k == 0 })
		end
	end
	for _, tower in { { -70, 76, -40 }, { -62, 40, -54 }, { 34, 36, -71 } } do -- they smoke, and glow yellow at their mouths
		local mouth = Vector3.new(place.sight.pos.x + tower[1], P.groundY + tower[2] - 5, place.sight.pos.z + tower[3])
		ball(parent, CFrame.new(mouth), Vector3.new(6, 3, 6), HOT, M.Neon, { deco = true, name = "Lava" })
		smoke(parent, mouth + UP * 2, 6, C(196, 180, 130))
	end
end

-- Two fans of basalt columns, each spread like a hand; between them one goes through.
function SIGHTS.column_gate(place, _P, _theme, rand, Kit)
	local parent = place.folder
	local TONES = { C(84, 68, 66), C(62, 52, 54), C(104, 80, 66) }
	for _, s in { -1, 1 } do
		-- { place along the fan, depth, lean outward, length }
		for i, c in {
			{ -5, 0, -0.17, 98 }, { 1.5, 5, -0.03, 90 }, { 2, -4.5, -0.1, 74 }, { 8, 0.5, 0.12, 82 }, { 9, 9, 0.2, 58 }, { 14.5, -4, 0.3, 66 }, { 15, 5, 0.42, 50 },
			{ 21, 0, 0.58, 52 }, { 24, 8, 0.78, 34 }, { 25, -6, 0.86, 38 },
		} do
			local foot = here(place, s * (32 + c[1]), -7, c[2])
			hex(parent, CFrame.new(foot) * CFrame.Angles(c[2] * 0.012, 0, -s * c[3]) * CFrame.Angles(0, i * 0.4, 0), c[4] + rand:NextNumber(-3, 3), 9.4, TONES[1 + i % 3], { name = "Column" })
		end
		-- broken stumps before and behind it, high enough to climb from one to the next
		for k = 0, 3 do
			local foot = here(place, s * (24 + k * 8), -4, (if k % 2 == 0 then 1 else -1) * (17 + k * 1.5))
			hex(parent, CFrame.new(foot) * CFrame.Angles(0, k * 0.5, 0), 8 + k * 3.6, 8.4, TONES[1 + (k + 1) % 3], { name = "Stump" })
		end
		-- fire between the columns
		for k = 0, 2 do
			local lean = -0.12 + k * 0.3
			local foot = here(place, s * (32 + k * 7), 0, 5 - k)
			part(parent, CFrame.new(foot) * CFrame.Angles(0, 0, -s * lean) * CFrame.new(0, 27 - k * 5, 0), Vector3.new(1.5, 50 - k * 9, 12), LAVA, M.Neon, { deco = true })
		end
		light(anchor(parent, CFrame.new(here(place, s * 24, 26, 20)), nil, "Fire"), C(255, 160, 80), 1, 56)
	end
	-- a stone too large to fall through hangs between the two highest
	local key = here(place, 0, 84, 0)
	for k = 0, 2 do
		local lean = CFrame.Angles(0.3 * k, k * 2.1, 0.5 - k * 0.3)
		Kit.spike(parent, key + UP * 4, lean * CFrame.Angles(PI, 0, 0), 24 - k * 5, 19 - k * 3, TONES[1 + k], { fine = true, material = M.Slate, t = 0 })
		Kit.spike(parent, key + UP * 4, lean, 13 - k * 2, 19 - k * 3, TONES[1 + k], { fine = true, material = M.Slate, t = 0 })
	end
	embers(parent, here(place, 0, 0, 0), 10, 18, 0.7)
end

-- Only large shapes cast a shadow: hundreds of small ones cost frames and nobody misses them. Minerals are not ours.
local function calm(folder)
	for _, child in folder:GetChildren() do
		if child.Name ~= "Nodes" then
			for _, d in { child, table.unpack(child:GetDescendants()) } do
				if d:IsA("BasePart") and d.CastShadow then
					local x, y, z = d.Size.X, d.Size.Y, d.Size.Z
					local long = math.max(x, y, z)
					local wide = x + y + z - long - math.min(x, y, z)
					d.CastShadow = long >= 20 and wide >= 6 and d.Material ~= M.Neon
				end
			end
		end
	end
end
for id, build in SIGHTS do
	SIGHTS[id] = function(place, ...)
		build(place, ...)
		calm(place.folder)
	end
end

-- Only the regions that are in `places`: on a wide land each is built alone.
function RegionsVolcanic.build(places, P, theme, rand, Kit)
	for id, place in places do
		BUILD[id](place, P, theme, rand, Kit)
		calm(place.folder)
	end
end

return RegionsVolcanic
