-- What stands in the four regions of the Toxic Planet: Giant Mushrooms, Acid Marsh, Drowned Laboratory and
-- Hive Hills, and the twelve sights of its wilds. Its ground, and all that is made of ground (stems, roots, the hives, the Maw's neck), is in
-- shared/OutlandsToxic. The acid is sheets of glass laid into hollows of the ground: one wades through it.
local Shared = game:GetService("ReplicatedStorage").Shared
local Layout = require(Shared.Layout)
local Data = require(Shared.OutlandsToxic)
local Parts = require(script.Parent.WorldParts)

local RegionsToxic = {}

local PI = math.pi
local TAU = math.pi * 2
local C = Color3.fromRGB
local M = Enum.Material
local V, part, ball, upCyl, light, sparkles, tag, anchor = Parts.V, Parts.part, Parts.ball, Parts.upCyl, Parts.light, Parts.sparkles, Parts.tag, Parts.anchor

-- Neon shows far paler than its colour: deep tones. Nothing here has the bright yellow-green of the Hydra's acid
local DEEP_GREEN, DEEP_VIOLET, DEEP_AMBER = C(26, 92, 16), C(96, 10, 112), C(140, 92, 6)
local SHEETS = { acid = C(88, 142, 30), bile = C(150, 122, 30), rot = C(112, 48, 124), sulphur = C(204, 172, 34), amber = C(190, 100, 18), rust = C(120, 48, 20) }
local CAP, CAP_PALE, BONE = C(64, 28, 58), C(88, 42, 72), C(132, 120, 84)
local STEEL, RUST, CONCRETE = C(56, 62, 60), C(104, 70, 46), C(92, 98, 84)
local WOOD, WOOD_DARK = C(78, 64, 46), C(54, 46, 36)

-- A point of the planet (local numbers) in the world.
local function at(P, x: number, y: number, z: number): Vector3
	return V(P.center) + Vector3.new(x, P.groundY - P.center.y + y, z)
end

local function groundAt(P, x: number, z: number): Vector3
	local wx, wz = P.center.x + x, P.center.z + z
	return Vector3.new(wx, Layout.groundHeight(P.id, wx, wz), wz)
end

---------------------------------------------------------------- shapes
-- A flat triangle of any shape, from two wedges.
local function tri(parent, a: Vector3, b: Vector3, c: Vector3, thick: number, color: Color3, material, o)
	local ab, ac, bc = b - a, c - a, c - b
	if ab:Dot(ab) > ac:Dot(ac) and ab:Dot(ab) > bc:Dot(bc) then
		a, c = c, a
	elseif ac:Dot(ac) > bc:Dot(bc) then
		a, b = b, a
	end
	ab, ac, bc = b - a, c - a, c - b -- now bc is the longest side
	local right = ac:Cross(ab).Unit
	local up, back = bc:Cross(right).Unit, bc.Unit
	local high = math.abs(ab:Dot(up))
	o = o or {}
	o.class = "WedgePart"
	part(parent, CFrame.fromMatrix((a + b) / 2, right, up, back), Vector3.new(thick, high, math.abs(ab:Dot(back))), color, material, o)
	part(parent, CFrame.fromMatrix((a + c) / 2, -right, up, -back), Vector3.new(thick, high, math.abs(ac:Dot(back))), color, material, o)
end

-- One blade under a slope that runs from `from` down to `to`: `high` at `from`, nothing at `to`.
local function blade(parent, from: Vector3, to: Vector3, high: number, thick: number, color: Color3, material)
	local back = (from - to).Unit
	local right = back:Cross(Vector3.yAxis).Unit
	local up = back:Cross(right).Unit
	if up.Y > 0 then
		up, right = -up, -right
	end
	part(parent, CFrame.fromMatrix((from + to) / 2 + up * high / 2, up:Cross(back), up, back), Vector3.new(thick, high, (from - to).Magnitude), color, material, { class = "WedgePart", deco = true })
end

-- A bar between two points.
local function bar(parent, a: Vector3, b: Vector3, thick: number, color: Color3, material, o)
	return part(parent, CFrame.lookAt((a + b) / 2, b, if math.abs((b - a).Unit.Y) > 0.98 then Vector3.xAxis else Vector3.yAxis), Vector3.new(thick, thick, (b - a).Magnitude + thick * 0.4), color, material, o)
end

-- Threads that hang from points: beams, no parts. holder: any part near them.
local function threads(holder, points: { Vector3 }, long: () -> number, wide: number, color: Color3)
	for _, p in points do
		local top, low = Instance.new("Attachment"), Instance.new("Attachment")
		local to = p - Vector3.new(0, long(), 0)
		top.CFrame, low.CFrame = holder.CFrame:ToObjectSpace(CFrame.new(p)), holder.CFrame:ToObjectSpace(CFrame.new(to))
		top.Parent, low.Parent = holder, holder
		local thread = Instance.new("Beam")
		thread.Attachment0, thread.Attachment1 = top, low
		thread.Width0, thread.Width1 = wide, wide * 0.25
		thread.FaceCamera = true
		thread.Segments = 1
		thread.LightEmission = 0.4
		thread.LightInfluence = 0.5
		thread.Color = ColorSequence.new(color)
		thread.Transparency = NumberSequence.new(0.1)
		thread.Parent = holder
	end
end

-- A sheet of acid; the ground round it covers its rim.
local function sheet(parent, middle: Vector3, radius: number, color: Color3)
	return upCyl(parent, CFrame.new(middle - Vector3.new(0, 0.2, 0)), 0.4, radius * 2, color, M.Glass, { deco = true, t = 0.26, name = "Acid" })
end

local function bubbles(parent, where: Vector3, wide: number, color: Color3)
	local source = anchor(parent, CFrame.new(where), Vector3.new(wide, 0.4, wide), "Bubbles")
	local e = sparkles(source, color, 5, 2, 1.6, 0.8)
	e.EmissionDirection = Enum.NormalId.Top
	e.SpreadAngle = Vector2.new(12, 12)
	e.LightEmission = 0.3
end

---------------------------------------------------------------- Giant Mushrooms
--[[ A torn cap over the shoulder of a stem: slabs that fall from a blunt point to a ragged rim. shoulders: a second
ring, so that the cap bends; count: slabs round it; small: it casts no shadow. Answers its rim. ]]
local function cap(parent, top: Vector3, radius: number, o, rand)
	local n, thick = o.count, o.thick
	local slab = { name = if o.small then nil else "CapSlab", shadow = not o.small }
	local rise = radius * 0.36
	local lean = CFrame.new(top) * CFrame.Angles(rand:NextNumber(-0.1, 0.1), rand:NextNumber(0, TAU), rand:NextNumber(-0.1, 0.1))
	local apex = (lean * CFrame.new(radius * 0.05, rise, 0)).Position
	local shoulder, rim = {}, {}
	for i = 0, n - 1 do
		local a = (i + rand:NextNumber(-0.22, 0.22)) / n * TAU
		-- lobes that hang far out and low, and tears between them
		local far = radius * (if i % 2 == 0 then rand:NextNumber(0.98, 1.1) else rand:NextNumber(0.7, 0.82))
		local low = radius * (if i % 2 == 0 then rand:NextNumber(0.24, 0.42) else rand:NextNumber(-0.02, 0.1))
		rim[i] = (lean * CFrame.new(math.cos(a) * far, -low, math.sin(a) * far)).Position
		shoulder[i] = (lean * CFrame.new(math.cos(a) * radius * 0.54, rise * rand:NextNumber(0.66, 0.8), math.sin(a) * radius * 0.54)).Position
	end
	for i = 0, n - 1 do
		local k = (i + 1) % n
		local color = if i % 3 == 1 then CAP_PALE else CAP
		local a, b = rim[i], rim[k]
		if not o.shoulders then
			tri(parent, apex, a, b, thick, color, M.Slate, slab)
		else
			tri(parent, apex, shoulder[i], shoulder[k], thick, color, M.Slate, slab)
			tri(parent, shoulder[i], a, shoulder[k], thick, color, M.Slate, slab)
			if i ~= o.torn then
				tri(parent, a, b, shoulder[k], thick, color, M.Slate, slab)
			end
		end
		-- a shred that hangs from the rim
		if i ~= o.torn and (o.shoulders or radius > 21 and i % 3 == 0) then
			local low = a:Lerp(b, 0.4) + (top - a:Lerp(b, 0.5)) * Vector3.new(0.12, 0, 0.12) - Vector3.new(0, radius * rand:NextNumber(0.16, 0.32), 0)
			tri(parent, a:Lerp(b, 0.05), a:Lerp(b, 0.8), low, thick * 0.6, CAP_PALE, M.Slate, { deco = true })
		end
	end
	-- gills from the stem to the rim, some of them glow
	for i = 0, o.gills - 1 do
		local a = i / o.gills * TAU
		local function under(share: number)
			local slope = if o.shoulders then (if share < 0.54 then 1 - 0.5 * share else 0.73 - 1.9 * (share - 0.54)) else 1 - 1.5 * share
			return (lean * CFrame.new(math.cos(a) * radius * share, rise * slope - thick - radius * (0.03 + 0.09 * share), math.sin(a) * radius * share)).Position
		end
		local glows = i % 3 == 0
		blade(parent, under(0.1), under(if o.shoulders then 0.66 else 0.6), radius * (if glows then 0.2 else 0.26), if glows then 0.7 else 0.5, if glows then DEEP_VIOLET else BONE, if glows then M.Neon else M.SmoothPlastic)
	end
	local holder = anchor(parent, CFrame.new(top), nil, "Threads")
	local points = {}
	for i = 0, n - 1 do
		table.insert(points, rim[i])
		table.insert(points, rim[i]:Lerp(top, 0.35) + Vector3.new(0, radius * 0.06, 0))
	end
	threads(holder, points, function()
		return radius * rand:NextNumber(0.3, 0.9)
	end, if radius > 30 then 0.6 else 0.34, C(150, 170, 96))
	return holder
end

-- A low mushroom with a skin stretched over it that throws one up.
local function drum(parent, foot: Vector3, height: number, rand, Kit)
	local middle = foot + Vector3.new(0, 0.9, 0)
	for i = 0, 5 do -- its torn collar
		local a = i / 6 * TAU
		local out = Vector3.new(math.cos(a), 0, math.sin(a))
		blade(parent, middle + out * 4.6 + Vector3.new(0, 0.2, 0), middle + out * rand:NextNumber(9, 12) + Vector3.new(0, rand:NextNumber(0.4, 2.6), 0), 2.6, 4.6, if i % 2 == 0 then CAP else CAP_PALE, M.Slate)
	end
	upCyl(parent, CFrame.new(middle - Vector3.new(0, 1.7, 0)), 3, 9, CAP, M.Slate)
	local skin = upCyl(parent, CFrame.new(middle), 0.8, 11, DEEP_VIOLET, M.Neon, { name = "Drum" })
	Kit.bouncer(skin, height)
end

local function forest(place, P, rand, Kit)
	local parent = place.folder
	local function capOf(m): Vector3
		return at(P, m.x + m.lean[1], m.y + m.h, m.z + m.lean[2])
	end
	for i, m in Data.mushrooms do
		local top = capOf(m)
		if i == 1 then
			local holder = cap(parent, top, m.r, { count = 8, thick = 2.4, shoulders = true, torn = 3, gills = 12 }, rand)
			light(holder, C(176, 176, 150), 1.3, 60)
			sparkles(holder, C(170, 190, 90), 10, 5, 7, 0.7).Name = "Spores"
		else
			cap(parent, top, m.r, { count = if m.r > 21 then 7 else 6, thick = 1.3, gills = if m.r > 21 then 6 else 5, small = m.r <= 21 }, rand)
		end
	end
	-- from the ground onto the first cap, from there onto the giant's
	local first, giant = Data.mushrooms[2], Data.mushrooms[1]
	drum(parent, groundAt(P, 252, -234), 60, rand, Kit)
	local away = (capOf(first) - capOf(giant)) * Vector3.new(1, 0, 1)
	drum(parent, capOf(first) + away.Unit * 7 + Vector3.new(0, first.r * 0.18, 0), 62, rand, Kit)
end

---------------------------------------------------------------- Acid Marsh
--[[ One jaw: a hollow shell on a hinge that opens toward -Z of `hinge`; `side` 1 for the upper, -1 for the lower.
fine: a lining of flesh with glowing veins. ]]
local function jaw(parent, hinge: CFrame, long: number, wide: number, side: number, teeth: number, fine: boolean, Kit)
	local deep = long * 0.34 * side
	local function rim(s: number): Vector3 -- s from -1 to 1 along the lip
		local a = s * PI / 2
		return (hinge * CFrame.new(math.sin(a) * wide / 2, math.cos(a) ^ 2 * long * 0.1 * side, -math.cos(a) ^ 0.8 * long)).Position
	end
	local bowl = (hinge * CFrame.new(0, deep, -long * 0.42)).Position
	local inside = (hinge * CFrame.new(0, deep * 0.72, -long * 0.42)).Position
	local n = if fine then 6 else 4
	for i = 0, n do
		local a, b = rim(i / n * 2 - 1), rim(if i == n then -1 else (i + 1) / n * 2 - 1)
		tri(parent, bowl, a, b, 1.2, if i % 2 == 0 then C(58, 72, 34) else C(46, 58, 30), M.Slate, { name = "JawSlab" })
		if fine and i < n then
			tri(parent, inside, a:Lerp(inside, 0.06), b:Lerp(inside, 0.06), 0.5, if i % 2 == 0 then C(104, 22, 66) else C(82, 16, 56), M.Slate, { deco = true })
			if i > 0 and side > 0 then
				bar(parent, inside:Lerp(a, 0.12) - hinge.UpVector * 0.4 * side, a:Lerp(inside, 0.22) - hinge.UpVector * 0.4 * side, 0.5, C(130, 10, 84), M.Neon, { deco = true })
			end
		end
	end
	local lips = {}
	for i = 1, teeth do
		local s = (i - 0.5) / teeth * 1.7 - 0.85
		local foot = rim(s)
		-- long ones in front, leaning outward over the lip
		local out = (foot - (hinge * CFrame.new(0, 0, -long * 0.45)).Position).Unit
		local dir = (out * 0.45 - hinge.UpVector * side).Unit
		local h = long * (if i % 2 == 0 then 0.36 else 0.26)
		local lean = CFrame.lookAt(foot, foot + dir, out).Rotation * CFrame.Angles(-PI / 2, 0, 0)
		Kit.spike(parent, foot - dir * 0.8, lean, h, long * 0.09, C(168, 158, 112), { material = M.SmoothPlastic, t = 0 })
		table.insert(lips, foot)
	end
	return lips
end

local function marsh(place, P, rand, Kit)
	local parent = place.folder
	local m = Data.marsh
	sheet(parent, at(P, m.x, m.level, m.z), m.sheet, SHEETS.acid)
	for _, b in { { -324, -254 }, { -258, -274 }, { -352, -222 } } do
		bubbles(parent, at(P, b[1], m.level, b[2]), 12, C(120, 150, 60))
	end

	-- the Maw: two jaws on a neck, open toward the heartland
	local maw = Data.maw
	local head = at(P, maw.x, maw.y + maw.neck[2], maw.z)
	local toward = Vector3.new(P.center.x, head.Y, P.center.z)
	local hinge = CFrame.lookAt(head, toward) * CFrame.new(0, 4, 5)
	local upper = jaw(parent, hinge * CFrame.Angles(0.86, 0, 0), 40, 42, 1, 9, true, Kit)
	jaw(parent, hinge * CFrame.Angles(-0.16, 0, 0), 34, 40, -1, 8, true, Kit)
	local throat = Kit.spike(parent, (hinge * CFrame.new(0, -5, -7)).Position, (hinge * CFrame.Angles(-0.7, 0, 0)).Rotation, 22, 6, C(120, 24, 88), { fine = true, core = C(190, 30, 120) })
	light(throat, C(214, 190, 170), 1.1, 60)
	threads(throat, upper, function()
		return rand:NextNumber(7, 20)
	end, 0.5, C(150, 176, 90))
	-- thorns down the neck
	for i = 0, 5 do
		local s = i / 5
		local p = head - Vector3.new(0, 6 + s * 34, 0) + hinge.LookVector * -(6 + 9 * math.sin(s * PI))
		local lean = CFrame.lookAt(p, p - hinge.LookVector + Vector3.new(0, 0.7, 0)).Rotation * CFrame.Angles(-PI / 2, 0, 0)
		Kit.spike(parent, p, lean, 13 - 3 * s, 4, C(66, 70, 40), { material = M.Slate, t = 0 })
	end

	-- boardwalk: decks on crooked posts, from the end of the way to the island
	local from, to = groundAt(P, -249, -246), at(P, maw.x + 9, maw.y, maw.z + 9)
	local side = (to - from):Cross(Vector3.yAxis).Unit
	local last = from + Vector3.new(0, 0.3, 0)
	for i = 1, 7 do
		local s = i / 7
		local wind = math.sin(s * PI * 2) * 6
		local next = Vector3.new(from.X + (to.X - from.X) * s, math.max(from.Y + 1.6 + (to.Y - from.Y - 1.4) * s, 0), from.Z + (to.Z - from.Z) * s) + side * wind * (if i == 7 then 0 else 1)
		local cf = CFrame.lookAt((last + next) / 2, next) * CFrame.Angles(0, 0, rand:NextNumber(-0.05, 0.05))
		part(parent, cf * CFrame.new(0, -0.3, 0), Vector3.new(7, 0.6, (next - last).Magnitude + 1.6), WOOD, M.WoodPlanks, { name = "Boardwalk" })
		if i % 3 ~= 1 then
			for _, k in { -1, 1 } do
				local foot = next + side * k * 3.8
				bar(parent, foot - Vector3.new(0, 7, 0), foot + Vector3.new(rand:NextNumber(-0.8, 0.8), rand:NextNumber(0.6, 4.5), rand:NextNumber(-0.8, 0.8)), 0.9, WOOD_DARK, M.Wood)
			end
		end
		last = next
	end
	local b = Data.bridge
	Kit.bridge(parent, at(P, b.from[1], b.from[2] + 0.4, b.from[3]), at(P, b.to[1], b.to[2] + 0.4, b.to[3]), { width = 7, sag = 2.4, color = WOOD, rope = C(120, 128, 78) })

	-- drowned trees, bare and clawed
	for i, spot in { { -240, -330 }, { -350, -262 }, { -257, -209 } } do
		local foot = groundAt(P, spot[1], spot[2]) - Vector3.new(0, 2, 0)
		local h = rand:NextNumber(26, 38)
		local lean = CFrame.Angles(0, i * 1.7, 0) * CFrame.Angles(rand:NextNumber(0.12, 0.3), 0, 0)
		local trunk = Kit.spike(parent, foot, lean, h, 4.6, WOOD_DARK, { material = M.Wood, t = 0, solid = true })
		local tips = {}
		for k = 1, 2 do
			local up = CFrame.new(foot) * lean * CFrame.new(0, h * (0.22 + 0.22 * k), 0)
			local arm = up.Rotation * CFrame.Angles(0, k * 2.3 + i, 0) * CFrame.Angles(0.95, 0, 0)
			Kit.spike(parent, up.Position, arm, h * (0.5 - k * 0.07), 2, WOOD_DARK, { material = M.Wood, t = 0 })
			table.insert(tips, (CFrame.new(up.Position) * arm * CFrame.new(0, h * 0.3, 0)).Position)
		end
		threads(trunk, tips, function()
			return rand:NextNumber(5, 11)
		end, 0.4, C(120, 140, 80))
	end
end

---------------------------------------------------------------- Drowned Laboratory
-- A pipe along points, with collars where it bends.
local function pipe(parent, points: { Vector3 }, wide: number, color: Color3)
	for i = 1, #points - 1 do
		local a, b = points[i], points[i + 1]
		local cf = CFrame.lookAt((a + b) / 2, b) * CFrame.Angles(PI / 2, 0, 0)
		upCyl(parent, cf, (b - a).Magnitude + wide * 0.3, wide, color, M.CorrodedMetal)
		if wide > 6 or i == 1 then
			upCyl(parent, cf * CFrame.new(0, (b - a).Magnitude / 2 - 1, 0), 2.4, wide * 1.22, STEEL, M.Metal, { deco = true })
		end
	end
end

-- A tank of glass on a foot of steel, half full, sunk and leaning.
local function vat(parent, foot: Vector3, lean: CFrame, h: number, wide: number, whole: boolean)
	local base = CFrame.new(foot) * lean
	upCyl(parent, base * CFrame.new(0, 0.5, 0), 4, wide * 1.24, STEEL, M.CorrodedMetal)
	upCyl(parent, base * CFrame.new(0, 2 + h * 0.26, 0), h * 0.52, wide * 0.82, DEEP_GREEN, M.Neon, { deco = true })
	upCyl(parent, base * CFrame.new(0, 2 + h / 2, 0), h, wide, C(96, 130, 96), M.Glass, { t = 0.55, refl = 0.1 })
	if whole then
		upCyl(parent, base * CFrame.new(0, 2 + h, 0), 1.8, wide * 1.16, STEEL, M.CorrodedMetal)
		upCyl(parent, base * CFrame.new(0, 3.6 + h, 0), 2.4, wide * 0.5, RUST, M.CorrodedMetal, { deco = true })
	else -- broken: shards stand up from its rim
		for i = 0, 3 do
			local a = i / 4 * TAU
			local r = wide * 0.46
			local function edge(b: number, y: number): Vector3
				return (base * CFrame.new(math.cos(b) * r, 2 + h + y, math.sin(b) * r)).Position
			end
			tri(parent, edge(a, -0.4), edge(a + 1.1, -0.4), edge(a + 0.4, h * (0.2 + 0.14 * (i % 3))), 0.4, C(96, 130, 96), M.Glass, { t = 0.4, deco = true })
		end
	end
end

local STOREYS = { -- from, to along the tower, its radius there, the panels that are gone
	{ -8, 21, 14.5, { [2] = true } },
	{ 23, 45, 13.2, { [5] = true, [6] = true } },
	{ 47, 68, 11.4, { [1] = true, [4] = true } },
	{ 70, 84, 10.6, { [0] = true, [2] = true, [5] = true, [7] = true } },
}
local GALLERY = 46 -- how high along the tower the gallery runs
local GALLERY_WIDE = 23 -- its radius
local function laboratory(place, P, rand, Kit)
	local parent = place.folder
	local lab = Data.lab
	sheet(parent, at(P, lab.x, lab.level, lab.z), lab.sheet, SHEETS.acid)
	local foot = V(place.region.landmark.pos)
	-- it leans along the shore, so that one sees it from the heartland: its -Z looks to the heartland
	local face = CFrame.lookAt(foot, Vector3.new(P.center.x, foot.Y, P.center.z))
	local tower = face * CFrame.Angles(0, 0, lab.lean)
	local function inTower(angle: number, r: number, y: number): Vector3
		return (tower * CFrame.Angles(0, angle, 0) * CFrame.new(0, y, -r)).Position
	end
	-- walls: eight panels a storey, some torn out
	for s, storey in STOREYS do
		local low, high, r, gone = storey[1], storey[2], storey[3], storey[4]
		for k = 0, 7 do
			if not gone[k] then
				local wall = tower * CFrame.Angles(0, k * PI / 4, 0) * CFrame.new(0, (low + high) / 2, -r)
				local size = Vector3.new(r * 0.84, high - low, 1.6)
				if s == 4 then -- the broken crown: slanted, and higher on one side
					part(parent, wall * CFrame.new(0, 1, 0) * CFrame.Angles(0, PI / 2, 0), Vector3.new(1.6, high - low + 5 * (k % 3), r * 0.84), CONCRETE, M.Concrete, { class = "WedgePart", name = "Crown" })
				else
					part(parent, wall, size, if (k + s) % 3 == 0 then C(78, 86, 70) else CONCRETE, M.Concrete)
				end
				if s < 4 and (k + s) % 2 == 0 then -- rows of windows, still lit
					part(parent, wall * CFrame.new(0, (high - low) * 0.18, -0.4), Vector3.new(r * 0.56, 2.2, 1.2), DEEP_GREEN, M.Neon, { deco = true })
				end
			end
		end
	end
	-- ribs of steel up the corners, running on over the broken top as claws
	for k = 0, 7 do
		local a = (k + 0.5) * PI / 4
		local top = if k % 3 == 1 then 97 elseif k % 2 == 0 then 86 else 74
		bar(parent, inTower(a, 17.2, -8), inTower(a, 12.6, top), 1.9, if k % 2 == 0 then RUST else STEEL, M.CorrodedMetal)
	end
	for _, y in { 22, 69 } do
		upCyl(parent, tower * CFrame.new(0, y, 0), 2, if y == 22 then 33 else 27, STEEL, M.CorrodedMetal)
	end
	-- the gallery
	upCyl(parent, tower * CFrame.new(0, GALLERY, 0), 1.4, GALLERY_WIDE * 2, STEEL, M.DiamondPlate, { name = "Gallery" })
	for k = 0, 11 do -- its rail, open where one is thrown in (front) and where the slide begins (the low side)
		local a = k / 12 * TAU
		if k ~= 0 and k ~= 3 and k ~= 7 then
			part(parent, tower * CFrame.Angles(0, a, 0) * CFrame.new(0, GALLERY + 2.6, -GALLERY_WIDE + 0.4) * CFrame.Angles(0, 0, if k % 4 == 1 then 0.2 else 0), Vector3.new(11.6, 3, 0.4), RUST, M.CorrodedMetal)
		end
	end
	-- light through the torn walls
	local glow = upCyl(parent, tower * CFrame.new(0, 24, 0), 1, 20, DEEP_GREEN, M.Neon, { deco = true })
	light(glow, C(150, 220, 120), 1.3, 44)
	-- on top the great tank with what was grown in it
	local tank = tower * CFrame.new(0, 72, 0)
	local glass = upCyl(parent, tank * CFrame.new(0, 14, 0), 27, 15, C(70, 120, 60), M.Glass, { t = 0.5, refl = 0.12 })
	light(glass, C(150, 220, 120), 1.5, 60)
	upCyl(parent, tank * CFrame.new(0, 28, 0), 2.4, 17, STEEL, M.CorrodedMetal)
	upCyl(parent, tank * CFrame.new(3.2, 13, 4), 23, 1.4, DEEP_GREEN, M.Neon, { deco = true })
	upCyl(parent, tank * CFrame.new(-3.6, 13, 3.6), 23, 1.1, DEEP_GREEN, M.Neon, { deco = true })
	local dark = C(22, 26, 20)
	for i, limb in { { 0, 6, 0, 0.1, 17, 5 }, { 0, 17, 0.6, -2.5, 9, 3.4 }, { -1, 15, 1.9, 1.9, 9, 1.8 }, { 1, 14, -1.9, 2.2, 10, 1.8 }, { 0, 8, 2.4, 2.5, 8, 1.6 }, { 0, 8, -2.4, 2.4, 8, 1.6 } } do
		Kit.spike(parent, (tank * CFrame.new(limb[1], limb[2], 0)).Position, tank.Rotation * CFrame.Angles(0, limb[3], 0) * CFrame.Angles(limb[4], 0, 0), limb[5], limb[6], dark, { material = M.SmoothPlastic, t = 0, fine = i == 1 })
	end
	bar(parent, (tank * CFrame.new(2, 28, 0)).Position, (tank * CFrame.new(3, 44, 1)).Position, 0.9, STEEL, M.Metal, { deco = true })
	bar(parent, (tank * CFrame.new(3, 44, 1)).Position, (tank * CFrame.new(9, 47, 2)).Position, 0.7, STEEL, M.Metal, { deco = true })

	-- the burst main throws one up to the gallery
	local mouth = at(P, Data.burst[1], Data.burst[3], Data.burst[2])
	local land = inTower(0, 18.4, GALLERY + 0.7)
	Kit.geyser(parent, mouth, { height = land.Y - mouth.Y + 13, every = 6, color = C(34, 110, 26), rock = RUST, rockMat = M.CorrodedMetal, radius = 5.5, to = land })
	-- the drain one slides down on, off the gallery's low side to the shore
	local low = inTower(PI / 2, GALLERY_WIDE + 1, GALLERY + 0.5)
	local away = (low - foot) * Vector3.new(1, 0, 1)
	away = away.Unit
	local across = away:Cross(Vector3.yAxis)
	local function shore(d: number, s: number, y: number): Vector3
		return foot + away * d + across * s + Vector3.new(0, y - foot.Y + P.groundY, 0)
	end
	Kit.slide(parent, { low, shore(50, 5, 25), shore(66, 15, 13), shore(80, 27, 7.6) }, 8, 30, RUST, M.CorrodedMetal)
	-- pipes that ran from it over the steps of the pit
	local function round(degrees: number, d: number, y: number): Vector3
		local a = math.rad(degrees)
		return at(P, lab.x + math.cos(a) * d, y, lab.z + math.sin(a) * d)
	end
	pipe(parent, { round(300, 14, 3), round(300, 42, 1), round(306, 64, 4), round(304, 84, 9) }, 6.5, RUST)
	pipe(parent, { round(20, 13, -1), round(26, 40, -2), round(18, 60, 3) }, 5, STEEL)
	-- the tanks round the pit
	for i, v in { { 330, 70, 15, 9.5, true }, { 352, 52, 12, 9, false }, { 60, 72, 17, 10, true }, { 44, 54, 11, 9, false } } do
		local p = round(v[1], v[2], 0)
		p = groundAt(P, p.X - P.center.x, p.Z - P.center.z) - Vector3.new(0, 1.5, 0)
		vat(parent, p, CFrame.Angles(0, i * 1.9, 0) * CFrame.Angles(0.2 + 0.1 * (i % 3), 0, 0), v[3], v[4], v[5])
	end
	bubbles(parent, mouth + Vector3.new(6, -1.4, 10), 14, C(120, 150, 60))
end

---------------------------------------------------------------- Hive Hills
-- A six-sided plate, from three bars that cross: its face looks along -Z of cf.
local function comb(parent, cf: CFrame, size: number, thick: number, color: Color3, material)
	for i = 0, 2 do
		part(parent, cf * CFrame.Angles(0, 0, i * PI / 3), Vector3.new(size, size * 1.732, thick), color, material, { deco = true })
	end
end

local function hives(place, P, rand, Kit)
	local parent = place.folder
	-- comb in every mouth, a rim of wax round the great ones; they breathe out spores
	for i, m in Data.mouths do
		local middle = at(P, m.x, m.y, m.z)
		local look = CFrame.lookAt(middle, middle + Vector3.new(math.cos(m.angle), 0, math.sin(m.angle)))
		comb(parent, look, m.r, 1, DEEP_AMBER, M.Neon)
		if i <= 4 then
			for k = 0, 5 do
				part(parent, look * CFrame.Angles(0, 0, k * PI / 3) * CFrame.new(0, m.r * 0.98, -1.4) * CFrame.Angles(0.35, 0, 0), Vector3.new(m.r * 1.24, 1.5, 3.6), C(92, 62, 34), M.Slate, { deco = true })
			end
			local breath = anchor(parent, look * CFrame.new(0, 0, -2), nil, "Breath")
			local e = sparkles(breath, C(220, 150, 60), 6, 7, 2.6, 1.3)
			e.EmissionDirection = Enum.NormalId.Front
			e.SpreadAngle = Vector2.new(16, 16)
			e.LightEmission = 0.5
			if i == 1 then
				light(breath, C(255, 196, 110), 1.5, 60)
			end
		end
	end
	-- inside: comb on the walls, cocoons under the vault, and the breath that throws one out of the top
	local hall = at(P, table.unpack(Data.hive.hall))
	for i, w in { { 80, 7, 5 }, { 112, 6, 5 }, { 141, 8, 4.8 }, { 234, 7, 5 }, { 265, 6, 4.8 } } do
		local a = math.rad(w[1])
		local out = Vector3.new(math.cos(a), 0, math.sin(a))
		local p = hall + out * (20.5 - w[2] * 0.22) + Vector3.new(0, w[2], 0)
		comb(parent, CFrame.lookAt(p, hall + Vector3.new(0, w[2] * 0.6, 0)) * CFrame.Angles(0, 0, i * 0.3), w[3], 2, if i % 2 == 0 then C(120, 78, 26) else DEEP_AMBER, if i % 2 == 0 then M.Slate else M.Neon)
	end
	for i, c in { { -12, 7, 11 }, { -4, 13, 9 }, { -15, -4, 8 }, { 3, 12, 7 } } do
		local lean = CFrame.Angles(PI + rand:NextNumber(-0.12, 0.12), i, 0)
		local pod = Kit.spike(parent, hall + Vector3.new(c[1], 20, c[2]), lean, c[3], 4.4, C(150, 96, 30), { fine = true, core = DEEP_AMBER })
		if i == 1 then
			light(pod, C(255, 196, 110), 1.2, 40)
		end
	end
	local vent = at(P, table.unpack(Data.hive.shaft))
	Kit.geyser(parent, vent, { height = Data.hive.throw, every = 6, color = C(150, 78, 10), rock = C(70, 58, 76), radius = Data.hive.vent, to = at(P, Data.hive.land[1], Data.hive.y, Data.hive.land[2]) })
	-- jaws of horn on both sides of the ways in
	for _, gate in { { -231, 228, -218, 215 }, { -345, 253, -360, 241 } } do
		local p, out = groundAt(P, gate[1], gate[2]), groundAt(P, gate[3], gate[4])
		local cf = CFrame.lookAt(p, Vector3.new(out.X, p.Y, out.Z))
		for _, s in { -1, 1 } do
			local root = cf * CFrame.new(s * 10.5, -1, 0)
			Kit.spike(parent, root.Position, root.Rotation * CFrame.Angles(0, 0, s * 0.2) * CFrame.Angles(-0.25, 0, 0), 26, 5, C(52, 40, 46), { material = M.Slate, t = 0, solid = true })
		end
	end
end

-- What each region is built by, and the seed of its own numbers: a region looks the same whatever is built
-- before it, and also alone. The mushrooms' seed was chosen: the air over both skins is free, and each throw ends
-- on a cap (outlands_toxic.spec).
local BUILDERS = { giant_mushrooms = forest, acid_marsh = marsh, drowned_laboratory = laboratory, hive_hills = hives }
RegionsToxic.SEEDS = { giant_mushrooms = 12, acid_marsh = 2, hive_hills = 3, drowned_laboratory = 1 }

-- Repeatable numbers as Random gives them, but the same in the tests as in the engine.
local function numbers(seed: number)
	local state = seed * 7919 + 13
	local function roll(): number
		state = (state * 48271) % 2147483647
		return state / 2147483647
	end
	for _ = 1, 4 do -- the first ones of neighbouring seeds are alike
		roll()
	end
	return {
		NextNumber = function(_, from: number, to: number): number
			return from + (to - from) * roll()
		end,
	}
end

-- Only large shapes cast a shadow: hundreds of thin bars and small balls cost frames and nobody misses theirs. What the
-- region builder puts there itself (minerals, chest, landing pads) is not ours.
local OTHERS = { Nodes = true, Chest = true, RestPad = true }
-- A shape of many slabs is one shape: all of it casts, by these names, or a shadow with holes would lie on the ground. Where
-- none of it shall cast, its parts are made with `shadow = false`.
local WHOLE = { CapSlab = true, JawSlab = true, Crown = true, Slide = true, WalkerLeg = true, WalkerHead = true, Snout = true }
local function calm(folder)
	for _, child in folder:GetChildren() do
		if not OTHERS[child.Name] then
			if child:IsA("BasePart") and WHOLE[child.Name] then
				child.CastShadow = true
			elseif child:IsA("BasePart") and child.CastShadow then
				local x, y, z = child.Size.X, child.Size.Y, child.Size.Z
				local long = math.max(x, y, z)
				child.CastShadow = long >= 20 and x + y + z - long - math.min(x, y, z) >= 6 and child.Material ~= M.Neon
			end
			calm(child)
		end
	end
end

-- places: the regions to build, one or all of them.
function RegionsToxic.build(places, P, _theme, _rand, Kit)
	for id, place in places do
		BUILDERS[id](place, P, numbers(RegionsToxic.SEEDS[id]), Kit)
		for i, pool in Data.pools do
			local angle = math.deg(math.atan2(pool.z, pool.x)) % 360
			if angle >= place.region.from and angle < place.region.to then
				local middle = at(P, pool.x, pool.level, pool.z)
				sheet(place.folder, middle, pool.sheet, SHEETS[pool.kind])
				if i % 2 == 0 then
					bubbles(place.folder, middle, pool.r * 0.8, SHEETS[pool.kind]:Lerp(Color3.new(1, 1, 1), 0.3))
				end
			end
		end
		calm(place.folder)
	end
end

---------------------------------------------------------------- the wilds
-- One function for each sight of the wilds (`sights` in the data). P is the planet itself here, all numbers are real.
RegionsToxic.SIGHTS = {}

local function point(list): Vector3
	return Vector3.new(list[1], list[2], list[3])
end
-- A turn whose up looks along `dir`.
local function along(dir: Vector3): CFrame
	return CFrame.lookAt(Vector3.zero, dir, if math.abs(dir.Unit.Y) > 0.98 then Vector3.xAxis else Vector3.yAxis) * CFrame.Angles(-PI / 2, 0, 0)
end
-- A round beam between two points.
local function pole(parent, a: Vector3, b: Vector3, wide: number, color: Color3, material, o)
	return upCyl(parent, CFrame.new((a + b) / 2) * along(b - a), (b - a).Magnitude + wide * 0.2, wide, color, material, o)
end
-- A point that starts `wide` at a and ends in b. The great ones (fine) are firm, the small ones let everybody through.
local function claw(parent, a: Vector3, b: Vector3, wide: number, color: Color3, material, Kit, fine: boolean?)
	return Kit.spike(parent, a, along(b - a), (b - a).Magnitude, wide, color, { material = material, t = 0, fine = fine, solid = fine })
end
-- A claw of four pieces, all with this name.
local function namedClaw(name: string, parent, ...)
	local before = #parent:GetChildren()
	claw(parent, ...)
	local all = parent:GetChildren()
	for i = before + 1, #all do
		all[i].Name = name
	end
end
-- A flat strip between two points.
local function strip(parent, a: Vector3, b: Vector3, wide: number, thick: number, color: Color3, material, t: number?)
	return part(parent, CFrame.lookAt((a + b) / 2, b), Vector3.new(wide, thick, (b - a).Magnitude), color, material, { deco = true, t = t })
end
local function archPoint(one, t: number): Vector3
	return point(one.from):Lerp(point(one.to), t) + Vector3.new(0, one.rise * 4 * t * (1 - t) - one.r, 0)
end

-- What belongs to the great shapes of the ground near a sight: the sheets of its pools, the points of its horns.
local TIP = { thorn_hooks = C(196, 170, 120), sulphur_horns = C(214, 176, 52) }
local function shared(place, P, Kit)
	local parent, id = place.folder, place.sight.id
	for i, pool in Data.wildPools do
		if pool.sight == id then
			local middle = at(P, pool.x, pool.level, pool.z)
			sheet(parent, middle, pool.sheet, SHEETS[pool.kind])
			if i % 5 == 0 then
				bubbles(parent, middle, pool.r * 0.8, SHEETS[pool.kind]:Lerp(Color3.new(1, 1, 1), 0.35))
			end
		end
	end
	local origin = at(P, 0, 0, 0)
	for _, tip in Data.tips do
		if tip.sight == id then
			local from, to = origin + point(tip.from), origin + point(tip.to)
			local dir = (to - from).Unit
			claw(parent, from - dir * 2, from + dir * tip.long, tip.r * 2.7, TIP[id] or TIP.thorn_hooks, M.Slate, Kit, tip.long > 26)
		end
	end
	return parent
end

-- hooked thorns on the loops of the Great Bramble between two of them
local function bramble(parent, P, first: number, last: number, Kit)
	local origin = at(P, 0, 0, 0)
	for i = first, last do
		local one = Data.loops[i]
		local side = (point(one.to) - point(one.from)):Cross(Vector3.yAxis).Unit
		for k = 1, 4 do
			local t = 0.1 + k * 0.17
			local p = origin + archPoint(one, t)
			local out = (Vector3.yAxis * 0.9 + side * (if k % 2 == 0 then 0.8 else -0.8)).Unit
			local ahead = (archPoint(one, t + 0.05) - archPoint(one, t)).Unit
			claw(parent, p + out * one.r * 0.7, p + out * (one.r + 18 + (i * 5 + k * 3) % 11) + ahead * 13, one.r * 1.15, TIP.thorn_hooks, M.Slate, Kit)
		end
	end
end

function RegionsToxic.SIGHTS.fallen_walker(place, P, _theme, rand, Kit)
	local parent = shared(place, P, Kit)
	local foot = V(place.sight.flats[1].pos)
	local base = CFrame.lookAt(foot, Vector3.new(P.center.x, foot.Y, P.center.z)) * CFrame.Angles(0, -0.5, 0)
	local hull = base * CFrame.new(0, 27, 0) * CFrame.Angles(0.2, 0, -0.24)
	-- a shell of armour on a dark belly, fins down its back
	ball(parent, hull, Vector3.new(33, 19, 56), C(74, 78, 70), M.Metal)
	ball(parent, hull * CFrame.new(0, -4, -2), Vector3.new(26, 18, 48), C(30, 32, 34), M.SmoothPlastic, { deco = true })
	for i = 0, 4 do
		local s = i / 4 * 2 - 1
		local root = hull * CFrame.new(0, 8.6 * math.sqrt(1 - s * s * 0.6), s * 20)
		Kit.spike(parent, root.Position - root.UpVector * 2, root.Rotation * CFrame.Angles(0.7, 0, 0), 15 - math.abs(s) * 5, 7, RUST, { material = M.Metal, t = 0 })
	end
	-- the head hangs, one row of eyes still burns, two drills before it
	local head = hull * CFrame.new(0, -4, -31) * CFrame.Angles(-0.35, 0, 0)
	ball(parent, head, Vector3.new(20, 13, 22), C(62, 66, 60), M.Metal, { deco = true, name = "WalkerHead" })
	for i = -2, 2 do
		if i ~= 1 then
			part(parent, head * CFrame.new(i * 3.2, 1.4 - math.abs(i) * 0.5, -10.4 + math.abs(i) * 0.9) * CFrame.Angles(0, i * -0.2, 0.2 * i), Vector3.new(2.4, 1.3, 1.6), DEEP_GREEN, M.Neon, { deco = true })
		end
	end
	for _, side in { -1, 1 } do
		local root = (head * CFrame.new(side * 6, -4, -6)).Position
		claw(parent, root, (head * CFrame.new(side * 3, -9 - side * 4, -30)).Position, 6, C(150, 146, 128), M.Metal, Kit, true)
	end
	-- six legs: some still hold it, one is folded under it, one is torn off
	local function onGround(cf: CFrame): Vector3
		return Vector3.new(cf.X, Layout.groundHeight(P.id, cf.X, cf.Z) - 2, cf.Z)
	end
	for i, leg in {
		{ -1, -17, 41, 58, 62, 1.7 }, { -1, 2, 46, 63, 70, 1.1 }, { -1, 18, 37, 50, 58, 1.8 }, { 1, -15, 34, 30, 58, 1.9 }, { 1, 4, 42, 46, 62, 1.3 }, { 1, 19, 34, 52, 0, 1.6 },
	} do
		local side, z = leg[1], leg[2]
		local hip = (hull * CFrame.new(side * 13, 0, z)).Position
		local knee = (base * CFrame.new(side * leg[3], leg[4], z * leg[6] * 0.8)).Position
		pole(parent, hip, knee, 5.4, C(66, 70, 66), M.Metal, { name = "WalkerLeg" })
		pole(parent, hip:Lerp(knee, 0.3) - Vector3.new(0, 4, 0), hip:Lerp(knee, 0.8) - Vector3.new(0, 3, 0), 2, RUST, M.CorrodedMetal, { deco = true })
		ball(parent, CFrame.new(knee), Vector3.new(9, 9, 9), RUST, M.CorrodedMetal)
		if leg[5] > 0 then
			namedClaw("WalkerLeg", parent, knee + Vector3.new(0, 4, 0), onGround(base * CFrame.new(side * leg[5], 0, z * leg[6] * 1.25)), 7, C(56, 60, 58), M.Metal, Kit, true)
		else
			local a, b = onGround(base * CFrame.new(side * 40, 0, z * 1.7)), onGround(base * CFrame.new(side * 26, 0, z * 1.7 + 44))
			namedClaw("WalkerLeg", parent, a + Vector3.new(0, 3, 0), b + Vector3.new(0, 4, 0), 7, C(56, 60, 58), M.Metal, Kit, true)
			threads(anchor(parent, CFrame.new(knee), nil, "Threads"), { knee + Vector3.new(2, 0, 1), knee - Vector3.new(1, 0, 2), knee + Vector3.new(0, 0, 3) }, function()
				return rand:NextNumber(6, 13)
			end, 0.6, C(40, 42, 44))
		end
	end
	-- a wound in its side that still drips
	local wound = hull * CFrame.new(-14.5, 1, 4)
	local glow = ball(parent, wound, Vector3.new(6, 7, 15), DEEP_AMBER, M.Neon, { deco = true })
	light(glow, C(255, 196, 110), 1.4, 50)
	threads(glow, { wound.Position, wound.Position + hull.LookVector * 4, wound.Position - hull.LookVector * 5 }, function()
		return rand:NextNumber(9, 20)
	end, 0.8, C(200, 130, 40))
	for i = 0, 3 do
		local a = hull * CFrame.new(-15, 1 + (i - 1.5) * 3, 4 + (i % 2 * 2 - 1) * 7)
		claw(parent, a.Position, (a * CFrame.new(-7, 2 - i, (i % 2 * 2 - 1) * 4)).Position, 5, C(74, 78, 70), M.Metal, Kit)
	end
end

function RegionsToxic.SIGHTS.sulphur_horns(place, P, _theme, _rand, Kit)
	local parent = shared(place, P, Kit)
	-- the pool in the grip of the claw smokes, and glows between the horns
	local pool = nil
	for _, one in Data.wildPools do
		pool = if one.sight == "sulphur_horns" then one else pool -- the last one
	end
	local hot = at(P, pool.x, pool.level, pool.z)
	local fire = upCyl(parent, CFrame.new(hot - Vector3.new(0, 0.7, 0)), 0.4, pool.r * 1.5, DEEP_AMBER, M.Neon, { deco = true })
	light(fire, C(255, 206, 120), 1.5, 60)
	local steam = anchor(parent, CFrame.new(hot + Vector3.new(0, 2, 0)), Vector3.new(12, 0.4, 12), "Steam")
	local e = sparkles(steam, C(226, 206, 120), 10, 15, 6, 6)
	e.EmissionDirection = Enum.NormalId.Top
	e.SpreadAngle = Vector2.new(12, 12)
	e.LightEmission = 0.2
	for i = 0, 5 do -- crusts round it
		local a = i / 6 * TAU + 0.4
		local out = Vector3.new(math.cos(a), 0, math.sin(a))
		claw(parent, hot + out * 12 - Vector3.new(0, 1, 0), hot + out * (9 - i % 2 * 3) + Vector3.new(0, 9 + i % 3 * 4, 0), 5, if i % 2 == 0 then C(214, 176, 52) else C(170, 84, 26), M.Slate, Kit)
	end
end

function RegionsToxic.SIGHTS.burst_tanks(place, P, _theme, rand, Kit)
	local parent = shared(place, P, Kit)
	local SHELL, SHELL_DARK = C(150, 136, 100), C(96, 88, 72)
	local pool = nil
	for _, one in Data.wildPools do
		if one.sight == "burst_tanks" and one.level < 14 and not pool then
			pool = one
		end
	end
	local spill = at(P, pool.x, pool.level, pool.z)
	-- torn metal round a mouth: from a ring of radius r in cf's XY plane outward along -Z
	local function shards(cf: CFrame, r: number, count: number, long: number)
		for i = 0, count - 1 do
			local a = i / count * TAU + rand:NextNumber(-0.2, 0.2)
			local root = cf * CFrame.new(math.cos(a) * r, math.sin(a) * r, 1)
			local out = cf * CFrame.new(math.cos(a) * r * 1.35, math.sin(a) * r * 1.35, -long * rand:NextNumber(0.6, 1.1))
			claw(parent, root.Position, out.Position, r * 0.62, if i % 2 == 0 then SHELL else SHELL_DARK, M.Metal, Kit)
		end
	end
	-- the great drum on its side, its end torn open toward the pool
	local foot = V(place.sight.flats[1].pos)
	local cf = CFrame.lookAt(foot + Vector3.new(0, 14, 0), Vector3.new(spill.X, foot.Y + 11, spill.Z)) * CFrame.Angles(0, 0, 0.3)
	upCyl(parent, cf * CFrame.new(0, 0, 4) * CFrame.Angles(PI / 2, 0, 0), 46, 35, SHELL, M.Metal)
	-- its domed end lies flat in its own frame: so the slices that make it solid are round and follow it closely
	ball(parent, cf * CFrame.new(0, 0, 27) * CFrame.Angles(PI / 2, 0, 0), Vector3.new(34.6, 17, 34.6), SHELL_DARK, M.Metal)
	for _, z in { -15, 4, 22 } do
		upCyl(parent, cf * CFrame.new(0, 0, z) * CFrame.Angles(PI / 2, 0, 0), 2.4, 37, RUST, M.CorrodedMetal, { deco = true })
	end
	local mouth = upCyl(parent, cf * CFrame.new(0, 0, -19.4) * CFrame.Angles(PI / 2, 0, 0), 0.6, 30, C(120, 62, 8), M.Neon, { deco = true })
	light(mouth, C(255, 170, 80), 1.4, 50)
	shards(cf * CFrame.new(0, 0, -19), 15.5, 9, 15)
	-- what runs out follows the ground to the pool
	local last = (cf * CFrame.new(-1, -12, -20)).Position
	for i = 1, 4 do
		local p = last:Lerp(spill, i / 4)
		local next = groundAt(P, p.X - P.center.x, p.Z - P.center.z) + Vector3.new(0, 1.3, 0)
		if i == 4 then
			next = spill + Vector3.new(0, 0.3, 0)
		end
		strip(parent, last, next, 15 - i * 1.4, 1.2, SHEETS.amber, M.Glass, 0.15)
		strip(parent, last + Vector3.new(0, 0.6, 0), next + Vector3.new(0, 0.6, 0), 3.4, 0.5, C(150, 80, 8), M.Neon)
		last = next
	end
	-- a tower of a tank that leans, with a wound in its side
	foot = V(place.sight.flats[2].pos)
	local tower = CFrame.lookAt(foot, Vector3.new(spill.X, foot.Y, spill.Z)) * CFrame.new(0, -3, 0) * CFrame.Angles(-0.16, 0, 0.1)
	upCyl(parent, tower * CFrame.new(0, 30, 0), 60, 25, SHELL, M.Metal)
	ball(parent, tower * CFrame.new(0, 60, 0), Vector3.new(25, 13, 25), SHELL_DARK, M.Metal)
	for _, y in { 8, 28, 52 } do
		upCyl(parent, tower * CFrame.new(0, y, 0), 2, 27, RUST, M.CorrodedMetal, { deco = true })
	end
	local wound = tower * CFrame.new(0, 40, 0) * CFrame.Angles(0, 0.35, 0) * CFrame.new(0, 0, -12.2)
	ball(parent, wound, Vector3.new(11, 15, 2.4), C(120, 62, 8), M.Neon, { deco = true })
	shards(wound, 6, 6, 9)
	strip(parent, (wound * CFrame.new(0, -6, -0.6)).Position, (wound * CFrame.new(1, -37, -0.6)).Position, 5, 0.8, SHEETS.amber, M.Glass, 0.15)
	-- the ball that fell from its legs
	foot = V(place.sight.flats[3].pos)
	local middle = foot + Vector3.new(0, 20, 0)
	ball(parent, CFrame.new(middle), Vector3.new(34, 34, 34), C(96, 84, 74), M.Metal)
	upCyl(parent, CFrame.new(middle) * CFrame.Angles(0.5, 0, 0.3), 2.4, 36, RUST, M.CorrodedMetal, { deco = true })
	for i = 0, 5 do
		local a = i / 6 * TAU
		local out = Vector3.new(math.cos(a), 0, math.sin(a))
		pole(parent, middle + out * 16 + Vector3.new(0, 4 - i, 0), foot + out * (if i % 2 == 0 then 24 else 17) - Vector3.new(0, 2, 0), 2.6, SHELL_DARK, M.Metal)
	end
	ball(parent, CFrame.lookAt(middle, spill) * CFrame.new(-7, 3, -15.4), Vector3.new(5, 15, 3.4), C(120, 62, 8), M.Neon, { deco = true })
	-- pipes that tore
	pipe(parent, { (tower * CFrame.new(9, 14, 2)).Position, foot:Lerp((tower * CFrame.new(0, 0, 0)).Position, 0.62) + Vector3.new(0, 20, 0), (cf * CFrame.new(6, 13, 12)).Position }, 4.4, RUST)
	pipe(parent, { middle + Vector3.new(0, 15, 0), middle + Vector3.new(-10, 27, 6), middle + Vector3.new(-24, 25, 12) }, 4, SHELL_DARK)
end

function RegionsToxic.SIGHTS.thorn_hooks(place, P, _theme, _rand, Kit)
	local parent = shared(place, P, Kit)
	bramble(parent, P, 1, 3, Kit)
	-- the greatest of them carries thorns of its own and hangs full of threads
	local origin = at(P, 0, 0, 0)
	local tip = Data.tips[1]
	local top = origin + point(tip.from)
	local holder = anchor(parent, CFrame.new(top), nil, "Threads")
	local points = {}
	for i = 0, 6 do
		table.insert(points, top + Vector3.new(-i * 3.4, 3 + i * 2, i * 2.2))
	end
	threads(holder, points, function()
		return 16 + #holder:GetChildren() * 1.7 % 21
	end, 0.8, C(170, 150, 110))
	local e = sparkles(holder, C(210, 150, 90), 6, 3, 6, 0.9)
	e.LightEmission = 0.4
end

function RegionsToxic.SIGHTS.beast_bones(place, P, _theme, _rand, Kit)
	local parent = shared(place, P, Kit)
	bramble(parent, P, 7, 9, Kit)
	-- the skull lies beside the end of its neck and looks along the path
	local way = Data.bones.way
	local a, b = groundAt(P, way[2][1], way[2][2]), groundAt(P, way[1][1], way[1][2])
	local dir = ((a - b) * Vector3.new(1, 0, 1)).Unit
	local side = dir:Cross(Vector3.yAxis)
	local spot = a + dir * 22 + side * 27
	local ground = groundAt(P, spot.X - P.center.x, spot.Z - P.center.z)
	local skull = CFrame.lookAt(ground + Vector3.new(0, 18, 0), ground + Vector3.new(0, 14, 0) + dir * 20 - side * 8) * CFrame.Angles(0, 0, 0.16)
	ball(parent, skull * CFrame.new(0, 2, 8), Vector3.new(28, 24, 32), BONE, M.Slate)
	ball(parent, skull * CFrame.new(0, 0, -12), Vector3.new(19, 14, 38), C(146, 134, 96), M.Slate, { deco = true, name = "Snout" })
	for _, s in { -1, 1 } do
		ball(parent, skull * CFrame.new(s * 9.6, 3, -4), Vector3.new(8, 8, 10), C(20, 12, 18), M.SmoothPlastic, { deco = true })
		local eye = ball(parent, skull * CFrame.new(s * 11, 3, -5.6), Vector3.new(4.4, 3, 4.4), DEEP_VIOLET, M.Neon, { deco = true })
		if s == 1 then
			light(eye, C(200, 120, 220), 1.2, 40)
		end
		-- horns in two sweeps
		local root, bend = (skull * CFrame.new(s * 10, 9, 12)).Position, (skull * CFrame.new(s * 29, 22, 20)).Position
		pole(parent, root, bend, 6, C(98, 84, 62), M.Slate)
		ball(parent, CFrame.new(bend), Vector3.new(6.4, 6.4, 6.4), C(98, 84, 62), M.Slate, { deco = true })
		claw(parent, bend, (skull * CFrame.new(s * 33, 40, -10)).Position, 6, C(98, 84, 62), M.Slate, Kit, true)
		-- the lower jaw, fallen open
		local hinge, chin = (skull * CFrame.new(s * 9, -5, 6)).Position, (skull * CFrame.new(s * 3, -12, -30)).Position
		pole(parent, hinge, chin, 4, BONE, M.Slate, { deco = true })
		for i = 0, 4 do
			local t = i / 4
			claw(parent, (skull * CFrame.new(s * (8.4 - t * 3), -4 + t * 0.6, -10 - t * 18)).Position, (skull * CFrame.new(s * (9 - t * 3), -12 + t * 1.5, -11 - t * 18)).Position, 3, C(186, 176, 136), M.SmoothPlastic, Kit)
		end
	end
	-- thorns down its back and its tail
	for i, p in Data.bones.tail do
		if i < 6 then
			local q = Data.bones.tail[i + 1]
			local on = at(P, p[1], p[2] + 3, p[3])
			local away = Vector3.new(q[1] - p[1], 0, q[3] - p[3]).Unit
			claw(parent, on, on + Vector3.new(0, 17 - i * 1.8, 0) + away * 9, 5.6 - i * 0.5, C(146, 134, 96), M.Slate, Kit)
		end
	end
end

function RegionsToxic.SIGHTS.shed_skin(place, P, _theme, rand, Kit)
	local parent = shared(place, P, Kit)
	bramble(parent, P, 4, 6, Kit)
	-- the empty shell of a beast like those that built the hives: rings of plates, split along the back
	local foot = V(place.sight.flats[1].pos)
	local base = CFrame.lookAt(foot, Vector3.new(P.center.x, foot.Y, P.center.z)) * CFrame.Angles(0, 0.7, 0)
	local SKIN, SKIN_DARK = C(158, 92, 26), C(96, 52, 26)
	local function ring(i: number): (CFrame, number)
		local s = i / 8
		local r = 7 + 17 * math.sin(math.pi * (0.16 + 0.72 * s))
		local cf = base * CFrame.new(math.sin(s * 3.4) * 9, 0, -46 + s * 92)
		return CFrame.new(cf.X, Layout.groundHeight(P.id, cf.X, cf.Z) + r * 0.5, cf.Z) * cf.Rotation * CFrame.Angles((s - 0.5) * 0.5, math.cos(s * 3.4) * -0.33, 0), r
	end
	for i = 0, 8 do
		local cf, r = ring(i)
		-- shells that lie over each other like roof tiles, a dark hoop at the end of each: one walks through them, so they
		-- are as clear as a window
		if i % 3 ~= 2 then
			ball(parent, cf * CFrame.new(0, r * 0.1, 0) * CFrame.Angles(0.14, 0, 0), Vector3.new(r * 2.1, r * 1.9, 21), if i % 2 == 0 then SKIN else C(178, 116, 40), M.Glass, { t = 0.7, deco = true })
		end
		for k = -1, 1 do
			local a, b = k * 0.95 - 0.52, k * 0.95 + 0.52
			local function on(angle: number): Vector3
				return (cf * CFrame.Angles(0, 0, angle) * CFrame.new(0, r * 1.06, 4)).Position
			end
			strip(parent, on(a), on(b), 3.2, 1, SKIN_DARK, M.Slate)
		end
		claw(parent, (cf * CFrame.new(0, r - 0.6, 3)).Position, (cf * CFrame.new(0, r + 9 + i % 3 * 3, 13)).Position, 5, SKIN_DARK, M.Slate, Kit)
		if i % 2 == 1 and i < 8 then -- legs that still stand, thin as they are
			for _, s in { -1, 1 } do
				local hip = (cf * CFrame.new(s * r * 0.8, -r * 0.1, 0)).Position
				local knee = (cf * CFrame.new(s * (r + 15), r * 0.75 + rand:NextNumber(0, 6), -5)).Position
				pole(parent, hip, knee, 2.8, SKIN_DARK, M.Slate, { deco = true })
				local toe = cf * CFrame.new(s * (r + 21), 0, 4)
				claw(parent, knee + Vector3.new(0, 1, 0), Vector3.new(toe.X, Layout.groundHeight(P.id, toe.X, toe.Z) - 1, toe.Z), 3.4, SKIN, M.Slate, Kit, true)
			end
		end
	end
	local neck = ring(0)
	local head = neck * CFrame.new(0, 3, -15) * CFrame.Angles(-0.3, 0, 0)
	ball(parent, head, Vector3.new(21, 16, 24), SKIN, M.Glass, { t = 0.18, shadow = false })
	for _, s in { -1, 1 } do
		ball(parent, head * CFrame.new(s * 7.6, 3, -6), Vector3.new(6, 7, 7), C(26, 14, 20), M.SmoothPlastic, { deco = true })
		claw(parent, (head * CFrame.new(s * 6, -4, -9)).Position, (head * CFrame.new(s * 1.6, -8, -25)).Position, 4.6, SKIN_DARK, M.Slate, Kit, true)
		local bend = (head * CFrame.new(s * 13, 19, -14)).Position
		pole(parent, (head * CFrame.new(s * 4, 6, -7)).Position, bend, 1.2, SKIN_DARK, M.Slate, { deco = true })
		claw(parent, bend, (head * CFrame.new(s * 27, 24, -34)).Position, 1.6, SKIN_DARK, M.Slate, Kit)
	end
	local inside = anchor(parent, base * CFrame.new(0, 12, 0), nil, "Glow")
	light(inside, C(255, 186, 96), 1.5, 50)
	local e = sparkles(inside, C(230, 160, 70), 6, 3, 4, 0.8)
	e.LightEmission = 0.5
end

function RegionsToxic.SIGHTS.hungry_grove(place, P, _theme, rand, Kit)
	local parent = shared(place, P, Kit)
	-- jugs whose bodies are ground: acid in them, fangs that hang from the lip, a tongue of a lid behind it
	for i, jug in Data.jugs do
		local top, r = at(P, jug.top[1], jug.top[2], jug.top[3]), jug.r
		-- firm, so that nobody sinks into the jug
		local acid = upCyl(parent, CFrame.new(top - Vector3.new(0, 1.2, 0)), 1, r * 1.5, DEEP_GREEN, M.Neon)
		if i == 1 then
			light(acid, C(160, 230, 110), 1.4, 60)
			bubbles(parent, top, r, C(150, 200, 90))
		end
		local face = CFrame.lookAt(top, Vector3.new(P.center.x, top.Y, P.center.z)) * CFrame.Angles(0, (i - 1) * 0.5 - (i // 3) * 1.4, 0)
		local fangs = if i == 1 then 7 else 5
		for k = 0, fangs - 1 do
			local a = (k - (fangs - 1) / 2) * 0.46
			local out = (face * CFrame.Angles(0, a, 0)).LookVector
			local root = top + out * r * 0.98 + Vector3.new(0, 0.5, 0)
			claw(parent, root, root + out * r * 0.34 - Vector3.new(0, r * (0.7 + 0.35 * (k % 2)), 0), r * 0.24, C(186, 176, 130), M.SmoothPlastic, Kit)
		end
		-- the lid: a leaf folded along its middle, high over the mouth, its point toward one's face
		local function leaf(x: number, y: number, z: number): Vector3
			return (face * CFrame.new(x * r, y * r, z * r)).Position
		end
		local spine = { leaf(0, 0.2, 0.9), leaf(0, 1.35, 1.05), leaf(0, 2.05, 0.35), leaf(0, 2.1, -0.75) }
		for _, s in { -1, 1 } do
			local edge = { leaf(s * 0.75, 1.5, 0.75), leaf(s * 0.95, 1.95, 0.05) }
			tri(parent, spine[1], spine[2], edge[1], 0.8, C(96, 26, 70), M.Slate, { deco = true })
			tri(parent, spine[2], spine[3], edge[1], 0.8, C(116, 32, 78), M.Slate, { deco = true })
			tri(parent, edge[1], edge[2], spine[3], 0.8, C(96, 26, 70), M.Slate, { deco = true })
			tri(parent, edge[2], spine[3], spine[4], 0.8, C(116, 32, 78), M.Slate, { deco = true })
		end
		-- veins that glow down its belly
		for k = -1, 1 do
			local out = (face * CFrame.Angles(0, k * 0.7, 0)).LookVector
			local low = at(P, jug.belly[1], jug.belly[2], jug.belly[3]) + out * r * 0.98
			ball(parent, CFrame.lookAt(low, low + out), Vector3.new(r * 0.13, r * 1.15, r * 0.16), DEEP_VIOLET, M.Neon, { deco = true })
		end
	end
	-- feelers with drops of glue
	for i, f in { { -22, -32, 34, 0.9 }, { 30, -24, 26, 2.4 }, { -58, -8, 24, 5 }, { 8, 48, 30, 4 } } do
		local p = groundAt(P, place.sight.pos.x - P.center.x + f[1], place.sight.pos.z - P.center.z + f[2]) - Vector3.new(0, 1, 0)
		local dir = Vector3.new(math.cos(f[4]), 0, math.sin(f[4]))
		local last = p
		for k = 1, 5 do -- it rises and curls in
			local s = k / 5
			local next = p + Vector3.new(0, f[3] * math.sin(s * 2.2), 0) + dir * f[3] * (0.9 * s ^ 2 - (if k == 5 then 0.28 else 0))
			local wide = 3.4 - s * 2.2
			pole(parent, last, next, wide, C(112, 40, 64), M.SmoothPlastic, { deco = k > 2 })
			ball(parent, CFrame.new(next + Vector3.new(0, wide * 0.6 + 0.6, 0) + dir * rand:NextNumber(-0.5, 0.5)), Vector3.new(1, 1, 1) * (3.4 - s * 1.2), if i % 2 == 0 then DEEP_GREEN else DEEP_VIOLET, M.Neon, { deco = true })
			last = next
		end
	end
end

function RegionsToxic.SIGHTS.vine_arch(place, P, _theme, rand, Kit)
	local parent = shared(place, P, Kit)
	local origin = at(P, 0, 0, 0)
	for i, span in Data.spans do
		local holder = anchor(parent, CFrame.new(origin + archPoint(span, 0.5)), nil, "Vines")
		local side = (point(span.to) - point(span.from)):Cross(Vector3.yAxis).Unit
		local points = {}
		for k = 1, if i == 1 then 17 else 11 do
			local t = 0.12 + 0.76 * k / (if i == 1 then 18 else 12)
			table.insert(points, origin + archPoint(span, t) + side * rand:NextNumber(-0.8, 0.8) * span.r - Vector3.new(0, span.r * 0.4, 0))
		end
		threads(holder, points, function()
			return rand:NextNumber(12, 38)
		end, if i == 1 then 1.5 else 1, if i == 2 then C(120, 150, 60) else C(74, 128, 52))
		-- teeth of stone under it, and seeds that glow
		for k = 1, if i == 1 then 4 else 2 do
			local p = origin + archPoint(span, 0.2 + k * 0.14 + i * 0.03) - Vector3.new(0, span.r * 0.6, 0)
			claw(parent, p, p - Vector3.new(rand:NextNumber(-2, 2), rand:NextNumber(13, 22), rand:NextNumber(-2, 2)), span.r * 0.8, C(132, 118, 84), M.Slate, Kit)
			local pod = p - Vector3.new(4, rand:NextNumber(15, 26), 3)
			Kit.spike(parent, pod, CFrame.Angles(PI, k, 0), 7, 3.6, C(120, 60, 130), { fine = true, core = if k == 1 then C(150, 20, 150) else nil })
			threads(holder, { pod + Vector3.new(0, 14, 0) }, function()
				return 14
			end, 0.7, C(74, 128, 52))
		end
	end
	local one = Data.gorge[5]
	bubbles(parent, at(P, (one.from[1] + one.to[1]) / 2, one.level, (one.from[2] + one.to[2]) / 2), 26, C(130, 170, 70))
	-- roots that clasp both ends of the first bridge
	for _, e in { Data.spans[1].from, Data.spans[1].to } do
		local foot = groundAt(P, e[1], e[3])
		for k = 0, 2 do
			local a = k * 2.1 + 0.5
			local to = groundAt(P, e[1] + math.cos(a) * 26, e[3] + math.sin(a) * 26)
			claw(parent, foot + Vector3.new(0, 7, 0), to + Vector3.new(0, 1, 0), 5, C(66, 78, 40), M.Slate, Kit, true)
		end
	end
end

function RegionsToxic.SIGHTS.acid_falls(place, P, _theme, rand, Kit)
	local parent = shared(place, P, Kit)
	local first = Data.gorge[1]
	local pool = nil
	for _, one in Data.wildPools do
		pool = if one.sight == "acid_falls" then one else pool
	end
	-- over the rim of the upper pool and down the wall into the gorge
	local from, to = at(P, pool.x, pool.level, pool.z), at(P, first.from[1], first.level, first.from[2])
	local dir = ((to - from) * Vector3.new(1, 0, 1)).Unit
	local side = dir:Cross(Vector3.yAxis)
	local function height(d: number): number
		local p = from + dir * d
		return Layout.groundHeight(P.id, p.X, p.Z)
	end
	local lip = pool.r
	while height(lip) > from.Y - 1.5 and lip < 70 do
		lip += 1
	end
	local low = lip
	while height(low) > to.Y + 2 and low < 110 do
		low += 1
	end
	local crest = from + dir * (pool.r - 3)
	for i, s in { { -9, 9, 0 }, { 1, 12, 1.4 }, { 11, 8, 0.5 } } do
		local a = crest + side * s[1] + Vector3.new(0, 0.2, 0)
		local b = from + dir * (lip + s[3]) + side * s[1] * 1.1 + Vector3.new(0, 1.9, 0)
		local c = from + dir * (low + 1 + s[3]) + side * s[1] * 1.25 + Vector3.new(0, to.Y - from.Y - 0.5, 0)
		strip(parent, a, b + dir * 0.4, s[2], 1.2, SHEETS.acid, M.Glass, 0.22)
		strip(parent, b, c, s[2] * 1.15, 1.4, SHEETS.acid, M.Glass, 0.22)
		strip(parent, b + side * 1.5 + dir * 0.7, c + side * rand:NextNumber(-2, 2) + dir * 0.9, 1.6, 0.6, DEEP_GREEN, M.Neon)
		strip(parent, b - side * 2.5 + dir * 0.7, c - side * rand:NextNumber(1, 4) + dir * 0.9, 0.9, 0.6, C(60, 120, 30), M.Neon)
		local spray = anchor(parent, CFrame.new(c + dir * 3 + Vector3.new(0, 1, 0)), Vector3.new(9, 0.4, 5), "Spray")
		local e = sparkles(spray, C(170, 210, 110), 9, 9, 1.6, 2.6)
		e.EmissionDirection = Enum.NormalId.Top
		e.SpreadAngle = Vector2.new(35, 35)
		e.LightEmission = 0.2
		if i == 2 then
			light(spray, C(170, 230, 120), 1.4, 60)
		end
	end
	-- fangs of rock on both sides of the falls
	for _, s in { -1, 1 } do
		for k = 0, 2 do
			local p = from + dir * (lip - 3 + k * 2) + side * s * (20 + k * 8)
			local foot = Vector3.new(p.X, Layout.groundHeight(P.id, p.X, p.Z) - 4, p.Z)
			claw(parent, foot, foot + Vector3.new(0, 30 - k * 7, 0) + dir * (12 - k * 2) + side * s * 4, 9 - k * 1.5, C(126, 112, 80), M.Slate, Kit, true)
		end
	end
end

function RegionsToxic.SIGHTS.spore_chimneys(place, P, _theme, rand, Kit)
	local parent = shared(place, P, Kit)
	local origin = at(P, 0, 0, 0)
	for i, c in Data.chimneys do
		local top = origin + point(c.top)
		local fire = upCyl(parent, CFrame.new(top + Vector3.new(0, 1.6, 0)), 1, c.r * 1.05, DEEP_VIOLET, M.Neon) -- firm: nobody falls into the chimney
		-- a torn collar, and gills under it
		local n = if i == 1 then 8 else 6
		for k = 0, n - 1 do
			local a = (k + 0.2 * (k % 2)) / n * TAU
			local out = Vector3.new(math.cos(a), 0, math.sin(a))
			claw(parent, top + out * c.r * 0.62 - Vector3.new(0, 1, 0), top + out * c.r * (if k % 2 == 0 then 1.7 else 1.35) + Vector3.new(0, c.r * (if k % 2 == 0 then 0.55 else 0.95), 0), c.r * 0.5, if k % 2 == 0 then C(150, 62, 120) else C(92, 34, 96), M.Slate, Kit)
			if k % 2 == 0 then
				blade(parent, top + out * c.r * 0.7 - Vector3.new(0, 3, 0), top + out * c.r * 1.2 - Vector3.new(0, c.r * 0.7, 0), c.r * 0.7, 0.7, DEEP_VIOLET, M.Neon)
			end
		end
		-- shelves of fungus up the stem
		for k = 1, if i == 1 then 6 else 3 do
			local s = k / (if i == 1 then 7 else 4)
			local a = k * 2.2 + i
			local out = Vector3.new(math.cos(a), 0, math.sin(a))
			local stem = Vector3.new(origin.X + c.x, origin.Y + c.y + c.h * s, origin.Z + c.z):Lerp(Vector3.new(top.X, origin.Y + c.y + c.h * s, top.Z), s)
			local wide = c.r * (1.25 - 0.5 * s)
			upCyl(parent, CFrame.new(stem + out * c.r * (0.95 - 0.3 * s)) * CFrame.Angles(0.12, 0, rand:NextNumber(-0.12, 0.12)), 1.6, wide * 1.5, if k % 2 == 0 then C(176, 108, 40) else C(120, 52, 116), M.Slate, { name = "Shelf", shadow = false })
		end
		local smoke = anchor(parent, CFrame.new(top + Vector3.new(0, 3, 0)), Vector3.new(c.r * 0.7, 0.4, c.r * 0.7), "Spores")
		local e = sparkles(smoke, C(176, 110, 200), if i == 1 then 10 else 5, 16, 6, if i == 1 then 6 else 4)
		e.EmissionDirection = Enum.NormalId.Top
		e.SpreadAngle = Vector2.new(13, 13)
		e.LightEmission = 0.25
		if i < 3 then
			light(fire, C(214, 130, 230), 1.4, 60)
		end
	end
end

-- the corners of a football, and which of them are joined: { x, y, z } on a ball of radius 1
local function lattice()
	local f = (1 + math.sqrt(5)) / 2
	local ico = {}
	for _, a in { -1, 1 } do
		for _, b in { -f, f } do
			table.insert(ico, Vector3.new(0, a, b))
			table.insert(ico, Vector3.new(a, b, 0))
			table.insert(ico, Vector3.new(b, 0, a))
		end
	end
	local corners = {}
	for i, p in ico do
		for k, q in ico do
			if i ~= k and (p - q).Magnitude < 2.1 then
				table.insert(corners, (p:Lerp(q, 1 / 3)).Unit)
			end
		end
	end
	local edges = {}
	for i = 1, #corners do
		for k = i + 1, #corners do
			if (corners[i] - corners[k]).Magnitude < 0.44 then
				table.insert(edges, { corners[i], corners[k] })
			end
		end
	end
	return corners, edges
end

function RegionsToxic.SIGHTS.cage_fungus(place, P, _theme, rand, Kit)
	local parent = shared(place, P, Kit)
	-- a cage of flesh with slime in it: one flies in through its windows
	local foot = V(place.sight.flats[1].pos)
	local turn = CFrame.new(foot + Vector3.new(0, 25, 0)) * CFrame.Angles(0.24, 0.5, 0.1)
	local corners, edges = lattice()
	local function real(p: Vector3): Vector3
		local swell = 1 + 0.09 * math.sin(p.X * 7 + p.Z * 5)
		return (turn * CFrame.new(p.X * 33 * swell, p.Y * 41 * swell, p.Z * 33 * swell)).Position
	end
	local FLESH, FLESH_DARK = C(176, 84, 34), C(132, 48, 44)
	for i, e in edges do
		local a, b = real(e[1]), real(e[2])
		if math.max(a.Y, b.Y) > foot.Y then
			pole(parent, a, b, 4.2, if i % 3 == 0 then FLESH_DARK else FLESH, M.Slate)
		end
	end
	for _, c in corners do
		local p = real(c)
		if p.Y > foot.Y + 1 then
			ball(parent, CFrame.new(p), Vector3.new(6.2, 6.2, 6.2), FLESH_DARK, M.Slate, { deco = true })
		end
	end
	-- the slime in the middle, drawn out into points
	local heart = ball(parent, CFrame.new(foot + Vector3.new(0, 14, 0)), Vector3.new(17, 24, 15), C(30, 74, 22), M.Neon)
	light(heart, C(170, 230, 120), 1.5, 60)
	for i = 0, 5 do
		local a = i / 6 * TAU
		local root = foot + Vector3.new(math.cos(a) * 5, 16 + i % 3 * 5, math.sin(a) * 5)
		claw(parent, root, root + Vector3.new(math.cos(a) * 15, 9 + i % 2 * 9, math.sin(a) * 15), 5, C(50, 96, 30), M.Glass, Kit)
	end
	threads(heart, { real(corners[3]), real(corners[17]), real(corners[29]), real(corners[41]), real(corners[8]), real(corners[52]) }, function()
		return rand:NextNumber(8, 20)
	end, 1, C(120, 170, 70))
end

function RegionsToxic.SIGHTS.rotten_stump(place, P, _theme, rand, Kit)
	local parent = shared(place, P, Kit)
	local stump = Data.stump
	local middle = V(place.sight.pos)
	-- shelves of fungus wind up its bark, one step apart
	local count = 9
	for i = 0, count - 1 do
		local a = stump.tear + 0.62 + i * 0.4
		local out = Vector3.new(math.cos(a), 0, math.sin(a))
		local y = P.groundY + stump.y + 3 + i * 5.1
		local d = stump.r + 26
		while d > stump.r - 6 and Layout.groundHeight(P.id, middle.X + out.X * d, middle.Z + out.Z * d) < y do
			d -= 0.5
		end
		local cf = CFrame.new(middle.X + out.X * (d + 3), y, middle.Z + out.Z * (d + 3))
		local wide = 21 - i * 0.4
		upCyl(parent, cf, 1.8, wide, if i % 2 == 0 then C(188, 112, 40) else C(150, 66, 104), M.Slate, { name = "Shelf", shadow = false })
		upCyl(parent, cf * CFrame.new(-out.X * 1.4, -1.5, -out.Z * 1.4), 1.6, wide - 4.5, C(150, 136, 96), M.SmoothPlastic, { deco = true })
	end
	-- what feeds in its hollow
	local floor = groundAt(P, stump.x, stump.z)
	for i, s in { { -5, -3, 26, 7, 0.2 }, { 4, -6, 18, 5.4, -0.3 }, { 1, 5, 13, 4.6, 0.4 } } do
		local tall = Kit.spike(parent, floor + Vector3.new(s[1], -1, s[2]), CFrame.Angles(s[5], i, s[5]), s[3], s[4], C(120, 60, 130), { fine = true, core = DEEP_VIOLET })
		if i == 1 then
			light(tall, C(214, 130, 230), 1.4, 50)
		end
	end
	-- splinters along its torn rim
	for i = 0, 8 do
		local a = stump.tear + 0.7 + i * 0.62
		local x, z = middle.X + math.cos(a) * (stump.r - 3), middle.Z + math.sin(a) * (stump.r - 3)
		local foot = Vector3.new(x, Layout.groundHeight(P.id, x, z) - 4, z)
		claw(parent, foot, foot + Vector3.new(math.cos(a) * rand:NextNumber(-2, 7), rand:NextNumber(17, 32), math.sin(a) * rand:NextNumber(-2, 7)), rand:NextNumber(6, 10), if i % 2 == 0 then C(84, 66, 84) else C(64, 50, 70), M.Wood, Kit)
	end
end

for id, build in RegionsToxic.SIGHTS do
	RegionsToxic.SIGHTS[id] = function(place, ...)
		build(place, ...)
		calm(place.folder)
	end
end

return RegionsToxic
