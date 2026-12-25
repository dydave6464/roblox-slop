--!nonstrict
-- Builds the four hidden places from parts. Building only: the play rules are in Places, which
-- finds what it needs by tag. Positions people use come from PlaceRules, in each place's frame.
--
-- The region model is streamed. Parts that need each other (a wreck with its prompt, a power cell
-- on its pedestal, the reactor, the vault) sit in Atomic models of their own.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local PlaceRules = require(Shared.PlaceRules)
local WorldLight = require(Shared.WorldLight)

local PlaceBuilder = {}

PlaceBuilder.MAX_PARTS = 700

local PI, TAU = math.pi, math.pi * 2
local C = Color3.fromRGB
local M = Enum.Material
local UP = Vector3.yAxis
local WHITE = C(255, 255, 255)

---------------------------------------------------------------- helpers
local function vec(p)
	return Vector3.new(p[1], p[2], p[3])
end

local function frameOf(placeId)
	local f = PlaceRules.frame(placeId)
	local right = Vector3.new(-f.look.z, 0, f.look.x)
	return CFrame.fromMatrix(Vector3.new(f.center.x, f.center.y, f.center.z), right, UP)
end

local function lookingAlong(at, dir, up)
	up = up or UP
	if math.abs(dir.Unit:Dot(up.Unit)) > 0.98 then
		up = if math.abs(dir.Unit.X) < 0.9 then Vector3.xAxis else Vector3.zAxis
	end
	return CFrame.lookAt(at, at + dir, up)
end

local rest = nil -- called before each part: the server gets its next frame in between (World)

-- o: class, shape, t (transparency), deco (drawn only: nothing collides or answers rays), name
local function part(parent, cf, size, color, material, o)
	o = o or {}
	if rest then
		rest()
	end
	local p = Instance.new(o.class or "Part")
	p.Anchored = true
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = material
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	if o.shape then
		p.Shape = o.shape
	end
	p.Transparency = o.t or 0
	p.CanTouch = false
	if o.deco then
		p.CanCollide = false
		p.CanQuery = false
		p.CastShadow = false
	end
	if o.name then
		p.Name = o.name
	end
	p.Parent = parent
	return p
end

-- A slab from point a to point b; `up` is the direction its flat side faces.
local function beam(parent, frame, a, b, width, thick, color, material, up, o)
	local dir = b - a
	local cf = lookingAlong((a + b) / 2, dir, up)
	return part(parent, frame * cf, Vector3.new(width, thick, dir.Magnitude), color, material, o)
end

-- A flat blade that starts `width` wide at `from` and ends in a point: one wedge. `edge` is the
-- side its straight back lies toward; `thick` its thickness.
local function blade(parent, frame, from, dir, length, width, thick, color, material, edge, o)
	o = table.clone(o or {})
	o.class = "WedgePart"
	local cf = lookingAlong(from + dir.Unit * (length / 2), dir, edge)
	return part(parent, frame * cf, Vector3.new(thick, width, length), color, material, o)
end

-- A blade with its point in the middle: two wedges back to back.
local function spear(parent, frame, from, dir, length, width, thick, color, material, edge, o)
	o = table.clone(o or {})
	o.class = "WedgePart"
	local cf = lookingAlong(from + dir.Unit * (length / 2), dir, edge)
	local size = Vector3.new(thick, width / 2, length)
	part(parent, frame * cf * CFrame.new(0, width / 4, 0), size, color, material, o)
	return part(parent, frame * cf * CFrame.Angles(0, 0, PI) * CFrame.new(0, width / 4, 0), size, color, material, o)
end

-- A spike that is pointed from every side: two spears crossed.
local function spike(parent, frame, from, dir, length, width, color, material, edge, o)
	local across = dir:Cross(edge)
	spear(parent, frame, from, dir, length, width, width * 0.2, color, material, edge, o)
	-- a little further back, so that the two blunt ends are not in one plane
	spear(parent, frame, from - dir.Unit * 0.1, dir, length, width * 0.8, width * 0.2, color, material, across, o)
end

-- Six-sided ground, `across` studs from side to side, its top at cf: three slabs turned by 60
-- degrees, a hair apart in height so that they do not flicker.
local function hexagon(parent, cf, across, thick, color, material)
	for i = 0, 2 do
		part(parent, cf * CFrame.Angles(0, i * PI / 3, 0) * CFrame.new(0, -thick / 2 - i * 0.05, 0), Vector3.new(across, thick, across * 0.578), color, material, { name = "Ground" })
	end
end

-- A crystal: a four-sided shaft with a roof-shaped point.
local function crystal(parent, frame, from, dir, length, width, color, material, o)
	local shaft = length * 0.62
	local cf = lookingAlong(from, dir) * CFrame.Angles(0, 0, PI / 4)
	local main = part(parent, frame * cf * CFrame.new(0, 0, -shaft / 2), Vector3.new(width, width, shaft), color, material, o)
	spear(parent, frame * cf, Vector3.new(0, 0, -shaft), Vector3.new(0, 0, -1), length - shaft, width, width, color, material, UP, o)
	return main
end

local function light(p, color, brightness, range)
	local l = Instance.new("PointLight")
	l.Color = color
	l.Brightness = WorldLight.of(brightness)
	l.Range = range
	l.Shadows = false
	l.Parent = p
	return l
end

local function sparkles(p, color, rate, speed, life, size)
	local e = Instance.new("ParticleEmitter")
	e.Color = ColorSequence.new(color)
	e.LightEmission = 1
	e.Rate = rate
	e.Lifetime = NumberRange.new(life * 0.6, life)
	e.Speed = NumberRange.new(speed * 0.5, speed)
	e.SpreadAngle = Vector2.new(180, 180)
	e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, size), NumberSequenceKeypoint.new(1, 0) })
	e.Parent = p
	return e
end

local function prompt(parent, action, object, hold)
	local p = Instance.new("ProximityPrompt")
	p.Name = "Prompt"
	p.ActionText = action
	p.ObjectText = object
	p.HoldDuration = hold or 0
	p.MaxActivationDistance = 12
	p.RequiresLineOfSight = false
	p.Parent = parent
	return p
end

local function tag(inst, name, attributes)
	for key, value in attributes or {} do
		inst:SetAttribute(key, value)
	end
	inst:AddTag(name) -- last: Places looks at the attributes and the prompt when the tag appears
	return inst
end

local function group(parent, name, atomic)
	local m = Instance.new("Model")
	m.Name = name
	if atomic then
		m.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
	end
	m.Parent = parent
	return m
end

-- rand() is 0 to 1; between(a, b) and a unit direction from it
-- (a generator of its own: every shape was looked at and must not change with another module)
local function dice(seed)
	local state = (seed * 73856093 + 4451 * 19349663 + 83492791) % 2147483647
	local function rand()
		state = (state * 48271) % 2147483647
		return state / 2147483647
	end
	for _ = 1, 3 do
		rand() -- the first values of neighbouring seeds are alike
	end
	local function between(a, b)
		return a + (b - a) * rand()
	end
	local function direction()
		local y = between(-1, 1)
		local a, r = rand() * TAU, math.sqrt(1 - y * y)
		return Vector3.new(math.cos(a) * r, y, math.sin(a) * r)
	end
	return between, direction
end

---------------------------------------------------------------- Hollow Moon
local MOON = {
	pale = C(176, 182, 198),
	mid = C(120, 126, 146),
	dark = C(58, 62, 80),
	rock = C(44, 46, 62),
	glow = C(120, 225, 255),
	heart = C(205, 160, 255),
	gem = C(78, 36, 235), -- the crystals: any paler, these burn out to white in the light of the cave
	shard = C(84, 40, 150),
	ice = C(40, 84, 130),
}

-- The crack: a jagged gash up the front. Returns its middle (radians of longitude) and half
-- width in studs at a latitude.
local CRACK_LOW, CRACK_HIGH = math.rad(-26), math.rad(86)
local function crackAt(lat)
	if lat < CRACK_LOW or lat > CRACK_HIGH then
		return 0, 0
	end
	local s = (lat - CRACK_LOW) / (CRACK_HIGH - CRACK_LOW)
	local zigzag = math.abs((s * 3.5) % 2 - 1) - 0.5
	return zigzag * 0.44, 19 * math.sin(PI * math.min(s * 0.9 + 0.2, 1)) ^ 0.7 + 3
end

local function onSphere(lat, lon)
	return Vector3.new(math.sin(lon) * math.cos(lat), math.sin(lat), -math.cos(lon) * math.cos(lat))
end

local function buildMoon(region)
	local F = frameOf("hollow_moon")
	local R, floorY = PlaceRules.moon.radius, PlaceRules.moon.floorY
	local between, direction = dice(11)
	local shell, cave = group(region, "Shell"), group(region, "Cave")

	-- three great craters, away from the crack
	local craters = {
		{ dir = onSphere(math.rad(24), math.rad(62)), r = 21 },
		{ dir = onSphere(math.rad(-14), math.rad(-58)), r = 25 },
		{ dir = onSphere(math.rad(40), math.rad(-150)), r = 27 },
	}
	-- the shell: overlapping broken plates, each turned its own way
	local count = 232
	for i = 0, count - 1 do
		local y = 1 - 2 * (i + 0.5) / count
		local a = i * PI * (3 - math.sqrt(5))
		local flat = math.sqrt(1 - y * y)
		local dir = Vector3.new(math.cos(a) * flat, y, math.sin(a) * flat)
		local lat, lon = math.asin(y), math.atan2(dir.X, -dir.Z)
		local middle, half = crackAt(lat)
		local off = R * math.cos(lat) * math.abs(lon - middle)
		local open = half > 0 and off < half + 13
		-- nothing stands in front of the ledge
		open = open or (y * R > -50 and y < 0 and math.abs(lon) * R < 31)
		for _, crater in craters do
			open = open or math.acos(math.clamp(dir:Dot(crater.dir), -1, 1)) * R < crater.r + 2
		end
		if not open then
			local lift, color = between(-1, 1), if between(0, 1) < 0.25 then MOON.mid else MOON.pale
			local lean = 0.05
			if half > 0 and off < half + 26 then
				-- the torn lip stands out
				lift, color, lean = between(1, 3), MOON.mid, 0.1
			end
			local tilt = CFrame.Angles(between(-lean, lean), between(-lean, lean), between(0, TAU))
			local cf = lookingAlong(dir * (R - 5 + lift), dir) * tilt
			local w, h = between(26, 31), between(26, 31)
			if lean == 0.05 then
				part(shell, F * cf, Vector3.new(w, h, 9), color, M.Slate)
			else
				-- the lip is splintered: each plate split across, the halves at odds
				for k = 0, 1 do
					local half = CFrame.Angles(between(-0.12, 0.12), between(-0.12, 0.12), 0) * CFrame.new(0, 0, -k * 1.5) * CFrame.Angles(0, PI / 2, 0) * CFrame.Angles(k * PI, 0, 0)
					part(shell, F * cf * half, Vector3.new(9, h, w), if k == 0 then color else MOON.pale, M.Slate, { class = "WedgePart" })
				end
				-- splinters across it, pointing away from the crack
				local away = Vector3.new(math.cos(lon), 0, math.sin(lon)) * (if lon > middle then 1 else -1)
				spear(shell, F, dir * (R + lift - 1) - away * 9, (away + dir * between(0.15, 0.4) + UP * between(-0.7, 0.7)).Unit, between(24, 34), between(9, 14), 4, if i % 2 == 0 then MOON.dark else MOON.pale, M.Slate, dir:Cross(away), { deco = true })
			end
		end
	end
	for _, crater in craters do
		local base = lookingAlong(Vector3.zero, crater.dir)
		local d = crater.r * 2 + 18
		part(shell, F * base * CFrame.new(0, 0, -(R - 13)) * CFrame.Angles(0, PI / 2, 0), Vector3.new(6, d, d), MOON.dark, M.Slate, { shape = Enum.PartType.Cylinder, name = "Crater" })
		for i = 0, 10 do
			local a = i / 11 * TAU + between(-0.1, 0.1)
			local out = (base * CFrame.Angles(0, 0, a)).RightVector
			local at = (crater.dir * R + out * crater.r).Unit * (R - 4)
			spear(shell, F, at, (crater.dir + out * 1.5).Unit, between(9, 14), between(14, 18), 5, MOON.pale, M.Slate, crater.dir:Cross(out), { deco = true })
		end
	end
	-- both lips of the crack: a line of light with teeth of rock over it
	local LIP = 13
	local function lip(k, side)
		local lat = CRACK_LOW + (CRACK_HIGH - CRACK_LOW) * (0.03 + 0.9 * k / LIP)
		local middle, half = crackAt(lat)
		return onSphere(lat, middle + side * (half + 3) / (R * math.cos(lat)))
	end
	for _, side in { -1, 1 } do
		for k = 0, LIP - 1 do
			local a, b = lip(k, side), lip(k + 1, side)
			beam(shell, F, a * (R - 3), b * (R - 3), 3.2, 9, MOON.glow, M.Neon, a, { deco = true })
			local across = (b - a):Cross(a).Unit * -side
			if k % 2 == 0 then
				spear(shell, F, a * (R + 1) + across * 4, (a * 0.9 - across * between(0.1, 0.5) + (b - a) * 2).Unit, between(11, 19), between(8, 12), 2.4, MOON.dark, M.Slate, (b - a).Unit, { deco = true })
			end
		end
	end
	-- glowing cracks running round the moon from the gash
	for v, start in { { 0.45, 0.5, 1 }, { -0.1, 0.55, 1 }, { 0.75, -0.5, -1 }, { 0.12, -0.5, -1 } } do
		local lat, lon = start[1], start[2]
		for _ = 1, 7 do
			local lat2 = lat + between(-0.2, if v % 2 == 0 then 0.06 else 0.2)
			local lon2 = lon + start[3] * between(0.13, 0.22) / math.cos(lat)
			beam(shell, F, onSphere(lat, lon) * (R + 1.2), onSphere(lat2, lon2) * (R + 1.2), between(1.2, 2.6), 3.5, MOON.glow, M.Neon, onSphere(lat, lon), { deco = true })
			lat, lon = lat2, lon2
		end
	end

	-- what burst out of it hangs in front and above, bigger near the moon
	local debris = group(region, "Debris")
	for i = 1, 38 do
		local far = (i / 38) ^ 1.2
		local lat = between(0.35, 1.3)
		local middle = crackAt(lat)
		local side = if i % 2 == 0 then 1 else -1
		local dir = onSphere(lat, middle + side * between(0.22, 0.8) * (0.5 + far))
		local size = between(5, 13) * (1.25 - far)
		spear(debris, F, dir * (R + 10 + far * 26), direction(), size * 2, size, size * 0.28, if i % 3 == 0 then MOON.dark else MOON.pale, M.Slate, direction(), { deco = true })
	end

	-- the cave: a broken floor that runs out through the crack as a landing ledge
	part(cave, F * CFrame.new(0, floorY - 6, 0) * CFrame.Angles(0, 0, PI / 2), Vector3.new(12, 132, 132), MOON.rock, M.Slate, { shape = Enum.PartType.Cylinder, name = "Floor" })
	part(cave, F * CFrame.new(0, floorY - 4.1, -76), Vector3.new(34, 8, 46), MOON.rock, M.Slate, { name = "Ledge" })
	for i = -2, 2 do
		blade(cave, F, Vector3.new(i * 7.4, floorY - 4.2, -98), Vector3.new(i * 0.12, -0.12, -1), 16 - math.abs(i) * 4 + between(0, 4), 7.4, 7, MOON.rock, M.Slate, Vector3.xAxis, { deco = true })
	end
	for i = 1, 12 do
		local a, r = i / 12 * TAU, 16 + (i % 3) * 17
		part(cave, F * CFrame.new(math.cos(a) * r, floorY - 1.2, math.sin(a) * r) * CFrame.Angles(between(-0.03, 0.03), a * 1.7, between(-0.03, 0.03)), Vector3.new(between(17, 25), 3, between(15, 22)), if i % 2 == 0 then MOON.dark else C(52, 54, 72), M.Slate)
	end
	-- fissures of light in the ground
	for i = 0, 5 do
		local a = i / 6 * TAU + 0.35
		local p = Vector3.new(math.cos(a) * 9, floorY + 0.9, math.sin(a) * 9)
		for _ = 1, 3 do
			a += between(-0.35, 0.35)
			local q = p + Vector3.new(math.cos(a), 0, math.sin(a)) * between(9, 14)
			beam(cave, F, p, q, between(0.7, 1.5), 0.5, MOON.glow, M.Neon, UP, { deco = true })
			p = q
		end
	end
	-- crystals along the wall, leaning in; fangs of rock from above
	for i = 0, 17 do
		local a = math.rad(-58) + i / 17 * math.rad(296)
		local at = Vector3.new(math.cos(a) * between(53, 57), floorY - 2, math.sin(a) * between(53, 57))
		if at.Z > -36 then
			local lean = Vector3.new(-at.X, between(70, 120), -at.Z) + Vector3.new(between(-20, 20), 0, between(-20, 20))
			local c = crystal(cave, F, at, lean, between(15, 38), between(4, 7.5), if i % 3 == 0 then MOON.gem else MOON.ice, if i % 3 == 0 then M.Neon else M.Glass)
			if i % 3 == 0 then
				light(c, MOON.heart, 1.4, 40)
			end
		end
	end
	for _ = 1, 20 do
		local a, lat = between(0, TAU), between(0.75, 1.45)
		local dir = onSphere(lat, a)
		if math.abs(math.atan2(dir.X, -dir.Z)) > 0.75 or dir.Z > 0 then
			spear(cave, F, dir * 73, Vector3.new(-dir.X * 0.25, -1, -dir.Z * 0.25), between(14, 34), between(6, 11), between(4, 7), MOON.dark, M.Slate, direction(), { deco = true })
		end
	end
	-- the moon's heart
	local heart = Vector3.new(0, 14, 12)
	for i = 0, 3 do
		local edge = Vector3.new(math.cos(i * PI / 4), 0, math.sin(i * PI / 4))
		if i % 2 == 0 then
			spear(cave, F, heart, UP, 26, 13, 3.4, MOON.glow, M.Neon, edge, { deco = true })
			spear(cave, F, heart, -UP, 17, 13, 3.4, MOON.glow, M.Neon, edge, { deco = true })
		else
			spear(cave, F, heart - UP * 1, UP, 17, 17, 2, MOON.heart, M.Glass, edge, { deco = true, t = 0.25 })
		end
	end
	local core = part(cave, F * CFrame.new(heart), Vector3.new(4, 4, 4), WHITE, M.Neon, { deco = true, name = "MoonHeart" })
	light(core, MOON.glow, 3, 60)
	sparkles(core, MOON.glow, 10, 9, 4, 0.7)
	for i = 0, 8 do
		local a = i / 9 * TAU
		local out = Vector3.new(math.cos(a), 0, math.sin(a))
		blade(cave, F, heart + out * 14 + UP * math.sin(a * 2) * 2, Vector3.new(-out.Z, 0.35, out.X), 11, 5, 1.6, MOON.dark, M.Slate, out, { deco = true })
	end
	local lamp = part(cave, F * CFrame.new(0, 30, -48), Vector3.new(1, 1, 1), WHITE, M.Neon, { deco = true, t = 1 })
	light(lamp, MOON.glow, 2.5, 60)

	-- nodes: Mining pays the visitor's own special mineral (ByVisitor)
	for i, p in PlaceRules.moon.nodes do
		local lean = CFrame.Angles(between(-0.16, 0.16), i * 1.3, between(-0.16, 0.16))
		local node = part(cave, F * CFrame.new(vec(p) + UP * 5) * lean, Vector3.new(4.6, 11, 4.6), MOON.gem, M.Neon, { name = "MoonNode" })
		light(node, MOON.heart, 2.4, 26)
		sparkles(node, MOON.heart, 5, 3, 2, 0.4)
		for k = 0, 3 do
			local a = k / 4 * TAU + 0.4
			local out = Vector3.new(math.cos(a), 0, math.sin(a))
			blade(node, F, vec(p) + out * 2.4 - UP * 0.5, out * 0.55 + UP, 8 + k, 4, 2.6, MOON.shard, M.Glass, out, { deco = true })
		end
		blade(node, node.CFrame, Vector3.new(0, 5.4, 0), UP, 5, 4.6, 4.6, MOON.gem, M.Neon, Vector3.xAxis, { deco = true })
		tag(node, "OreNode", { ByVisitor = true, Hidden = true })
	end

	-- the chest under two horns of rock
	local chest = group(cave, "MoonChest", true)
	local at = F * CFrame.new(vec(PlaceRules.moon.chest))
	local body = part(chest, at * CFrame.new(0, 2.3, 0), Vector3.new(5.6, 2.8, 3.6), C(38, 40, 58), M.Metal, { name = "Body" })
	part(chest, at * CFrame.new(0, 0.45, 0), Vector3.new(9, 0.9, 7), MOON.dark, M.Slate)
	for _, side in { -1, 1 } do
		part(chest, at * CFrame.new(0, 4.3, side * 0.9) * CFrame.Angles(0, if side < 0 then 0 else PI, 0), Vector3.new(5.8, 1.4, 1.9), C(62, 66, 92), M.Metal, { class = "WedgePart", deco = true })
		blade(chest, at, Vector3.new(side * 6.5, -1, 1), Vector3.new(-side * 0.18, 1, 0), 17, 5, 3, MOON.dark, M.Slate, Vector3.new(side, 0, 0), { deco = true })
		part(chest, at * CFrame.new(side * 2, 2.6, 0), Vector3.new(0.5, 3.1, 3.8), MOON.glow, M.Neon, { deco = true })
	end
	light(body, MOON.glow, 1.6, 18)
	prompt(body, "Open", "Moon Chest", 0.4)
	tag(body, "MoonChest")
	chest.PrimaryPart = body
end

---------------------------------------------------------------- Wingfall Graveyard
local STYLES = {
	pale = { bone = C(46, 52, 66), feather = C(168, 186, 198), covert = C(84, 98, 116), glow = C(90, 255, 225), material = M.Metal },
	ember = { bone = C(40, 28, 30), feather = C(92, 58, 58), covert = C(54, 38, 42), glow = C(255, 120, 45), material = M.Slate },
	void = { bone = C(26, 22, 44), feather = C(82, 74, 128), covert = C(46, 40, 78), glow = C(190, 110, 255), material = M.Metal },
}

-- A broken wing `span` studs long. In `frame` it runs along +x from its torn root, feathers
-- hang toward -y and its face looks along z.
local function buildWing(parent, frame, span, styleName, seed, detail)
	local style = STYLES[styleName]
	local between = dice(seed)
	local m = group(parent, "BrokenWing")
	local function at(x, y, z)
		return Vector3.new(x * span, y * span, (z or 0) * span)
	end
	local root, elbow, wrist, hand = at(0, 0), at(0.2, 0.17), at(0.44, 0.25), at(0.62, 0.19)
	local Z = Vector3.zAxis
	local thick = 0.02 * span
	local function bone(a, b, w1, share)
		beam(m, frame, a, b, thick * 2.4 * share, w1 * span, style.bone, style.material, (b - a):Cross(Z))
	end
	bone(root, elbow, 0.085, 1) -- each thinner than the last: they overlap at the joints
	bone(elbow, wrist, 0.07, 0.94)
	bone(wrist, hand, 0.05, 0.88)
	-- claws on the joints and armour along the front edge
	spear(m, frame, wrist - Vector3.new(0, 0.02 * span, 0), Vector3.new(-0.25, 1, 0), 0.2 * span, 0.06 * span, thick * 2, style.bone, style.material, Vector3.xAxis)
	blade(m, frame, elbow, Vector3.new(-0.6, 1, 0), 0.13 * span, 0.06 * span, thick * 2, style.bone, style.material, Vector3.xAxis)
	blade(m, frame, hand, Vector3.new(1, -0.12, 0), 0.2 * span, 0.05 * span, thick * 2, style.bone, style.material, UP)

	local function feather(from, angle, length, width, i, broken)
		local z = (if i % 2 == 0 then 1 else -1) * thick * 0.45 + math.sin(i * 0.7) * thick * 0.5
		local dir = Vector3.new(math.cos(angle), math.sin(angle), math.sin(i * 0.9) * 0.05)
		local side = dir:Cross(Z)
		from += Vector3.new(0, 0, z)
		local shaft = length * (if broken then between(0.25, 0.45) else 0.62)
		beam(m, frame, from, from + dir * shaft, width, thick * 0.8, style.feather, style.material, Z)
		if broken then
			-- snapped off: a short jagged end that still glows
			blade(m, frame, from + dir * shaft, dir, width * 1.3, width * 0.95, thick * 0.6, style.glow, M.Neon, side, { deco = true })
		else
			blade(m, frame, from + dir * shaft, dir, length - shaft, width, thick * 0.8, style.feather, style.material, -side)
			if i % 2 == 1 then
				beam(m, frame, from + dir * length * 0.12, from + dir * length * 0.72, width * 0.13, thick * 1.7, style.glow, M.Neon, Z, { deco = true })
			end
		end
	end
	-- long feathers fan out from the hand, shorter ones hang from the arm
	for i = 0, detail - 1 do
		local s = i / (detail - 1)
		feather(hand:Lerp(wrist, s * 0.95), math.rad(8 - 88 * s), span * (0.33 - 0.02 * s + 0.03 * math.sin(s * PI)), span * 0.062, i, between(0, 1) < 0.2)
	end
	for i = 0, detail - 2 do
		local s = i / (detail - 2)
		local from = if s < 0.5 then wrist:Lerp(elbow, s * 2) else elbow:Lerp(root, s * 2 - 1)
		feather(from, math.rad(-84 - 24 * s), span * (0.35 - 0.12 * s), span * 0.066, i + 1, between(0, 1) < 0.33)
	end
	-- the layer of short feathers over them
	for i = 0, detail - 1 do
		local s = i / (detail - 1)
		local from = if s < 0.33 then hand:Lerp(wrist, s * 3) elseif s < 0.66 then wrist:Lerp(elbow, s * 3 - 1) else elbow:Lerp(root, s * 3 - 2)
		local a = math.rad(-25 - 75 * s)
		blade(m, frame, from + Vector3.new(0, 0, -thick * (1.3 + i % 2 * 0.12)), Vector3.new(math.cos(a), math.sin(a), 0), span * between(0.15, 0.2), span * 0.075, thick * 0.6, style.covert, style.material, Vector3.new(-math.sin(a), math.cos(a), 0), { deco = true })
	end
	-- where it was torn off
	for i = 1, 4 do
		local a = math.rad(150 + i * 26)
		blade(m, frame, root + Vector3.new(0.01 * span, 0, (i - 2.5) * thick * 0.7), Vector3.new(math.cos(a), math.sin(a), 0), span * between(0.06, 0.12), span * 0.035, thick * 0.8, if i % 2 == 0 then style.glow else style.bone, if i % 2 == 0 then M.Neon else style.material, UP, { deco = true })
	end
	local lamp = part(m, frame * CFrame.new(wrist + Vector3.new(0, -0.1 * span, -4)), Vector3.new(1, 1, 1), WHITE, M.Neon, { deco = true, t = 1 })
	light(lamp, style.glow, 2, 60)
	return m
end

-- position, turn (degrees about y, x, z), span, style, feathers
local WINGS = {
	{ { 16, -78, 0 }, { -10, -6, 52 }, 140, "pale", 8 }, -- these two rise as one torn pair
	{ { -16, -78, 6 }, { 192, 5, 46 }, 126, "pale", 8 },
	{ { -150, -30, 70 }, { 35, 12, 68 }, 104, "void", 7 },
	{ { 170, 74, 60 }, { 150, -14, -38 }, 96, "ember", 7 },
	{ { 78, -46, -120 }, { -30, 74, 12 }, 84, "ember", 6 },
	{ { -70, 84, 110 }, { 20, 30, -24 }, 72, "void", 6 },
	{ { -96, -8, -110 }, { -40, -20, 100 }, 60, "pale", 6 },
}
local WRECK_STYLES = { "pale", "void", "ember" }

local function buildWreck(parent, F, index, p)
	local style = STYLES[WRECK_STYLES[index]]
	local between = dice(60 + index)
	local m = group(parent, "Wreck" .. index, true)
	local base = F * CFrame.new(vec(p)) * CFrame.Angles(0, index * 0.9, 0)
	-- ground: a splintered plate of the machine the wings belonged to
	hexagon(m, base, 30, 3, style.covert, M.Metal)
	for i = 0, 8 do
		local a = i / 9 * TAU + between(-0.15, 0.15)
		local out = Vector3.new(math.cos(a), between(-0.45, 0.05), math.sin(a))
		blade(m, base, Vector3.new(out.X * 13, -2, out.Z * 13), out, between(12, 25), between(8, 13), 2.6, if i % 2 == 0 then style.bone else style.covert, M.Metal, Vector3.new(-out.Z, 0, out.X), { deco = true })
	end
	for i = 0, 4 do
		spike(m, base, Vector3.new(between(-7, 7), -2, between(-8, 8)), Vector3.new(between(-0.3, 0.3), -1, between(-0.3, 0.3)), between(14, 34), between(9, 13), style.bone, M.Slate, Vector3.new(math.cos(i), 0, math.sin(i)), { deco = true })
	end
	-- broken ribs closing over a core that still burns
	for i = 0, 3 do
		for _, side in { -1, 1 } do
			local z = -3 + i * 3.6
			local knee = Vector3.new(side * (7.5 - i * 0.6), 8 - i * 0.7, 4 + z)
			beam(m, base, Vector3.new(side * 5, -0.5, 4 + z), knee, 1.4, 1.6, style.bone, M.Metal, Vector3.zAxis, { deco = true })
			if not (i == 1 and side == 1) then
				blade(m, base, knee, Vector3.new(-side * 0.75, 1, 0.12), 8 - i * 0.8, 1.8, 1.3, style.feather, M.Metal, Vector3.new(side, 0, 0), { deco = true })
			end
		end
	end
	local core = part(m, base * CFrame.new(0, 3.4, 5) * CFrame.Angles(0.6, 0.4, 0.7), Vector3.new(4.2, 4.2, 4.2), style.glow, M.Neon, { name = "Core" })
	part(m, base * CFrame.new(0, 3.2, 5) * CFrame.Angles(0.2, 1.1, 0.3), Vector3.new(5, 4.6, 5), style.bone, M.Glass, { deco = true, t = 0.45 })
	light(core, style.glow, 3, 38)
	sparkles(core, style.glow, 9, 8, 3, 0.6)
	prompt(core, "Search", "Wreck", 1.2)
	tag(core, "PlaceWreck", { Wreck = index })
	m.PrimaryPart = core
end

local function buildGraveyard(region)
	local F = frameOf("wingfall_graveyard")
	for i, w in WINGS do
		local turn = w[2]
		local cf = F * CFrame.new(vec(w[1])) * CFrame.Angles(0, math.rad(turn[1]), 0) * CFrame.Angles(math.rad(turn[2]), 0, 0) * CFrame.Angles(0, 0, math.rad(turn[3]))
		buildWing(region, cf, w[3], w[4], 20 + i, w[5]).Name = "BrokenWing" .. i
	end
	for i, p in PlaceRules.graveyard.wrecks do
		buildWreck(region, F, i, p)
	end
	-- torn feathers adrift, thick below the great pair
	local between, direction = dice(77)
	local drift = group(region, "Drift")
	for i = 1, 70 do
		local a, r = i * 2.4, 40 + 175 * math.sqrt(i / 70)
		local at = Vector3.new(math.cos(a) * r, between(-110, 90) * (1 - r / 420), math.sin(a) * r)
		local glowing = i % 7 == 0
		local style = STYLES[WRECK_STYLES[i % 3 + 1]]
		blade(drift, F, at, direction(), between(7, 22), between(2, 5), 0.8, if glowing then style.glow else style.feather, if glowing then M.Neon else M.Metal, direction(), { deco = true })
	end
end

---------------------------------------------------------------- The Long Silence
local SHIP = {
	hull = C(70, 78, 92),
	plate = C(96, 106, 122),
	outerHull = C(48, 54, 66), -- slate is paler in the sun than the metal inside
	outerPlate = C(66, 73, 88),
	dark = C(30, 34, 44),
	black = C(16, 18, 26),
	red = C(255, 48, 40),
	power = C(80, 220, 255),
	gold = C(255, 205, 100),
}

-- A light that is dead red and comes on when `need` cells are in their sockets.
local function powered(p, need)
	p.Color = SHIP.red
	return tag(p, "ShipPower", { Need = need })
end

-- Half width at the widest, half width of the top and bottom, top, bottom of the hull at z.
local function hullAt(z)
	local s = math.clamp((z + 44) / 100, 0, 1)
	local e = math.clamp((z - 72) / 40, 0, 1)
	return 34 + 13 * s - 9 * e, 16 + 9 * s - 6 * e, 26 + 10 * s - 6 * e, -14 - 6 * s + 5 * e
end

-- The outside is Slate, the windows too: Metal and Glass mirror the sun, and whole plates flash white.
local function buildHull(region, F)
	local between = dice(31)
	local hull = group(region, "Hull")
	local MID = 7
	local step = 17.5
	for z = -44, 78.5, step do
		local w, n, top, bottom = hullAt(z + step / 2)
		local zm = z + step / 2
		-- { from, to, name }: the six faces of the hull, as { x, y } corners
		local faces = {
			{ -n, top, n, top, "top" },
			{ -n, bottom, n, bottom, "keel" },
		}
		for _, s in { -1, 1 } do
			local breach = s == 1 and zm > 24 and zm < 60
			if not breach then
				table.insert(faces, { s * n, top, s * w, MID, "side" })
				table.insert(faces, { s * w, MID, s * n, bottom, "side" })
			end
		end
		for _, f in faces do
			local a, b = Vector3.new(f[1], f[2], zm), Vector3.new(f[3], f[4], zm)
			local across = b - a
			local normal = across:Cross(Vector3.zAxis).Unit
			local mid = (a + b) / 2
			if normal:Dot(mid - Vector3.new(0, MID, zm)) < 0 then
				normal = -normal
			end
			local cf = CFrame.lookAt(mid + normal * between(-0.5, 0.9), mid + normal * between(-0.5, 0.9) + Vector3.zAxis, normal) * CFrame.Angles(between(-0.02, 0.02), 0, between(-0.015, 0.015))
			local color = if between(0, 1) < 0.35 then SHIP.outerPlate else SHIP.outerHull
			part(hull, F * cf, Vector3.new(across.Magnitude + 1.5, 3, step + between(-0.8, 2)), color, M.Slate)
			-- a raised armour plate, swept to the stern
			if f[5] == "side" and between(0, 1) < 0.7 then
				blade(hull, F, mid + normal * 2 + Vector3.new(0, 0, 10), Vector3.new(0, 0, -1), between(19, 27), across.Magnitude * 0.6, 2.2, SHIP.outerPlate, M.Slate, across, { deco = true })
			end
		end
		-- the sharp ridge along both flanks
		for _, s in { -1, 1 } do
			if not (s == 1 and zm > 24 and zm < 60) then
				blade(hull, F, Vector3.new(s * (w - 2), MID, z - 1), Vector3.new(s * 0.42, 0, 1), 26, 11, 2.6, SHIP.dark, M.Slate, Vector3.new(-s, 0, 0.42), { deco = true })
				-- a slit of dying light above it
				local n2 = n + (w - n) * 0.72
				beam(hull, F, Vector3.new(s * (n2 + 2.4), MID + (top - MID) * 0.28 + 1.6, z + 4), Vector3.new(s * (n2 + 2.4), MID + (top - MID) * 0.28 + 1.6, z + 13), 1.6, 0.8, SHIP.red, M.Neon, Vector3.new(s, 0.5, 0), { deco = true })
			end
		end
	end
	-- stern wall
	part(hull, F * CFrame.new(0, 6, 98), Vector3.new(60, 32, 4), SHIP.dark, M.Slate)
	-- a crest of blades that grows toward the stern
	for i = 0, 6 do
		local z = -34 + i * 18
		local _, _, top = hullAt(z)
		local h = 13 + i * i * 1.15
		blade(hull, F, Vector3.new(0, top - 1, z), Vector3.new(0, 1, 0.75), h, 17 + i * 1.5, 3 - i * 0.12, if i % 2 == 0 then SHIP.dark else SHIP.outerHull, M.Slate, Vector3.new(0, -0.75, 1))
		if i >= 3 then
			beam(hull, F, Vector3.new(0, top + 1, z + 3), Vector3.new(0, top + h * 0.55, z + 3 + h * 0.42), 3.4, 0.9, SHIP.red, M.Neon, Vector3.new(0, -0.75, 1), { deco = true })
		end
	end
	-- the bridge: a cracked wedge of a tower on each side of the crest
	for _, s in { -1, 1 } do
		part(hull, F * CFrame.new(s * 11, 43, 58) * CFrame.Angles(0, 0, -s * 0.16), Vector3.new(15, 20, 34), SHIP.outerHull, M.Slate, { class = "WedgePart" })
		part(hull, F * CFrame.new(s * 11.8, 45.6, 52) * CFrame.Angles(0, 0, -s * 0.16) * CFrame.Angles(-0.53, 0, 0), Vector3.new(12, 1.4, 17), SHIP.black, M.Slate, { deco = true })
		spear(hull, F, Vector3.new(s * 14, 50, 72), Vector3.new(s * 0.16, 1, 0.3), 30 + s * 7, 2.6, 1, SHIP.dark, M.Slate, Vector3.zAxis, { deco = true })
	end
	-- keel fins
	blade(hull, F, Vector3.new(0, -15, 60), Vector3.new(0, -1, 0.6), 46, 34, 3.4, SHIP.dark, M.Slate, Vector3.new(0, 0.6, 1))
	blade(hull, F, Vector3.new(0, -13, 12), Vector3.new(0, -1, 0.9), 26, 22, 3, SHIP.outerHull, M.Slate, Vector3.new(0, 0.9, 1))
	-- wings swept forward; the right one is snapped off
	for _, s in { -1, 1 } do
		local from = Vector3.new(s * 38, 4, 82)
		beam(hull, F, from, from + Vector3.new(s * 34, 0, 2), 24, 4, SHIP.dark, M.Slate, UP)
		if s == -1 then
			blade(hull, F, Vector3.new(-72, 4, 80), Vector3.new(-0.42, 0.02, -1), 92, 24, 3.4, SHIP.outerHull, M.Slate, Vector3.new(-1, 0, 0.42))
			beam(hull, F, Vector3.new(-75, 6, 62), Vector3.new(-92, 6, 20), 1.4, 1, SHIP.red, M.Neon, UP, { deco = true })
		else
			for i = 0, 3 do
				blade(hull, F, Vector3.new(71, 4, 74 + i * 6), Vector3.new(1, between(-0.2, 0.2), between(-0.4, 0.4)), between(7, 15), 6, 3, if i == 1 then SHIP.red else SHIP.dark, if i == 1 then M.Neon else M.Slate, Vector3.zAxis, { deco = true })
			end
		end
	end
	-- dead engines
	for i, x in { -22, 0, 22 } do
		local y = if i == 2 then 14 else 4
		part(hull, F * CFrame.new(x, y, 102) * CFrame.Angles(0, PI / 2, 0), Vector3.new(16, 21, 21), SHIP.outerHull, M.Slate, { shape = Enum.PartType.Cylinder })
		part(hull, F * CFrame.new(x, y, 110.2) * CFrame.Angles(0, PI / 2, 0), Vector3.new(0.6, 17.5, 17.5), SHIP.red, M.Neon, { shape = Enum.PartType.Cylinder, deco = true })
		part(hull, F * CFrame.new(x, y, 110.6) * CFrame.Angles(0, PI / 2, 0), Vector3.new(0.6, 16, 16), SHIP.black, M.Slate, { shape = Enum.PartType.Cylinder, deco = true })
	end
	return hull
end

local function buildProw(region, F)
	local between = dice(35)
	local prow = group(region, "Prow")
	local P = F * CFrame.new(38, 2, -62) * CFrame.Angles(0, math.rad(-20), 0) * CFrame.Angles(math.rad(-7), 0, 0) * CFrame.Angles(0, 0, math.rad(13))
	local forward = Vector3.new(0, 0, -1)
	-- layers of a dagger: { y, height, width, length, how far its blunt end is set back }
	for _, layer in { { 0, 6, 50, 48, 0 }, { 5, 5, 38, 36, 0.3 }, { -5, 5, 36, 38, 0.6 } } do
		spear(prow, P, Vector3.new(0, layer[1], -layer[5]), forward, layer[4], layer[3], layer[2], if layer[1] == 0 then SHIP.outerHull else SHIP.outerPlate, M.Slate, Vector3.xAxis)
	end
	-- the spine: it falls to the point from above and below
	part(prow, P * CFrame.new(0, 10, -21.9), Vector3.new(15, 13, 42), SHIP.outerHull, M.Slate, { class = "WedgePart" })
	part(prow, P * CFrame.new(0, -9, -20.2) * CFrame.Angles(0, 0, PI), Vector3.new(13, 11, 38), SHIP.dark, M.Slate, { class = "WedgePart" })
	for _, s in { -1, 1 } do
		beam(prow, P, Vector3.new(s * 25.2, 0, 0), Vector3.new(s * 1, 0, -47), 1.2, 1.2, SHIP.red, M.Neon, UP, { deco = true })
	end
	blade(prow, P, Vector3.new(0, 14, -4), Vector3.new(0, 1, 0.9), 22, 15, 2.4, SHIP.dark, M.Slate, Vector3.new(0, -0.9, 1), { deco = true })
	-- where it was torn from the ship: ribs and burning edges on both sides
	for i = 0, 9 do
		local a = i / 10 * TAU
		blade(prow, P, Vector3.new(math.cos(a) * 18, math.sin(a) * 8, -1), Vector3.new(math.cos(a) * 0.25, math.sin(a) * 0.35, 1), between(7, 15), between(5, 8), 2, if i % 3 == 0 then SHIP.red else SHIP.dark, if i % 3 == 0 then M.Neon else M.Slate, Vector3.new(-math.sin(a), math.cos(a), 0), { deco = true })
	end
	for i = 0, 13 do
		local a = i / 14 * TAU + 0.1
		local x, y = math.cos(a) * 30, 6 + math.sin(a) * 19
		blade(prow, F, Vector3.new(x, y, -42), Vector3.new(math.cos(a) * 0.35, math.sin(a) * 0.35, -1), between(9, 21), between(7, 11), 2.4, if i % 4 == 0 then SHIP.red else SHIP.dark, if i % 4 == 0 then M.Neon else M.Slate, Vector3.new(-math.sin(a), math.cos(a), 0), { deco = true })
	end
	-- wreckage between the two halves
	for _ = 1, 16 do
		local at = Vector3.new(between(-46, 14), between(-26, 44), between(-92, -52))
		if math.abs(at.X + 20) > 14 or at.Y > 30 or at.Y < -12 then
			blade(prow, F, at, Vector3.new(between(-1, 1), between(-1, 1), between(-1, 1) + 0.01), between(5, 14), between(3, 7), 1.6, SHIP.outerHull, M.Slate, UP, { deco = true })
		end
	end
end

local function buildInterior(region, F)
	local inside = group(region, "Interior")
	-- a box from corner to corner
	local function box(x0, x1, y0, y1, z0, z1, color, o)
		return part(inside, F * CFrame.new((x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2), Vector3.new(x1 - x0, y1 - y0, z1 - z0), color or SHIP.dark, M.Metal, o)
	end
	-- corridor, open to space at the break; a cabin on its left
	box(-12, 12, -2, 0, -46, 20)
	box(-12, 12, 17, 19, -44, 20)
	box(10, 12, 0, 17, -44, 20)
	box(-12, -10, 0, 17, -44, -18)
	box(-12, -10, 0, 17, -2, 20)
	box(-12, -10, 14, 17, -18, -2)
	box(-28, -12, -2, 0, -20, 0)
	box(-28, -12, 14, 15.5, -20, 0)
	box(-29.5, -28, -2, 15.5, -20, 0)
	box(-28, -12, 0, 14, -20, -18)
	box(-28, -12, 0, 14, -2, 0)
	for z = -40, 16, 8 do
		for _, s in { -1, 1 } do
			if not (s == -1 and z > -20 and z < 0) then
				-- slanting ribs, narrow at the floor
				blade(inside, F, Vector3.new(s * 9.6, 17, z), Vector3.new(0, -1, 0), 17, 3.4, 1.6, SHIP.hull, M.Metal, Vector3.new(s, 0, 0), { deco = true })
			end
		end
		local strip = part(inside, F * CFrame.new(if z % 16 == 0 then -4 else 4, 16.8, z + 4) * CFrame.Angles(0, if z % 16 == 0 then 0.3 else -0.3, 0), Vector3.new(0.7, 0.4, 6), SHIP.red, M.Neon, { deco = true })
		powered(strip, 1)
		if z % 16 == 8 then
			light(strip, SHIP.red, 1.6, 26)
		end
	end
	-- reactor hall; its right side is torn open to space
	box(-26, 26, -2, 0, 20, 64)
	box(-26, 26, 28, 30, 20, 64)
	box(-26, -24, 0, 28, 20, 64)
	box(24, 26, 0, 28, 20, 30)
	box(24, 26, 0, 28, 52, 64)
	box(24, 26, 20, 28, 30, 52)
	for _, s in { -1, 1 } do
		box(math.min(s * 10, s * 24), math.max(s * 10, s * 24), 0, 28, 20, 22)
		box(math.min(s * 8, s * 24), math.max(s * 8, s * 24), 0, 28, 62, 64)
	end
	box(-10, 10, 17, 28, 20, 22)
	box(-8, 8, 16, 28, 62, 64)
	-- the torn edges of that breach
	for i = 0, 9 do
		local z = 30 + (i % 5) * 5.2
		local low = i < 5
		blade(inside, F, Vector3.new(26, (if low then -1 else 20) + i * 0.07, z), Vector3.new(1, if low then -0.35 else 0.35, (i % 3 - 1) * 0.3), 9 + (i * 5) % 9, 6, 1.6, if i % 4 == 1 then SHIP.red else SHIP.dark, if i % 4 == 1 then M.Neon else M.Metal, Vector3.zAxis, { deco = true })
	end
	-- buttresses, leaning in
	for _, z in { 26, 58 } do
		for _, s in { -1, 1 } do
			blade(inside, F, Vector3.new(s * 23, 27, z), Vector3.new(-s * 0.1, -1, 0), 26, 9, 3, SHIP.hull, M.Metal, Vector3.new(s, 0, 0), { deco = true })
		end
	end
	-- the vault room
	box(-16, 16, -2, 0, 64, 92)
	box(-16, 16, 20, 22, 64, 92)
	box(-16, -14, 0, 20, 64, 92)
	box(14, 16, 0, 20, 64, 92)
	box(-14, 14, 0, 20, 90, 92)

	-- the reactor with its three sockets
	local reactor = group(region, "Reactor", true)
	local at = F * CFrame.new(vec(PlaceRules.ship.reactor))
	local core = part(reactor, at * CFrame.new(0, 13, 0) * CFrame.Angles(0, 0, PI / 2), Vector3.new(16, 4.6, 4.6), SHIP.red, M.Neon, { shape = Enum.PartType.Cylinder, name = "Core" })
	powered(core, 3)
	light(core, SHIP.red, 2.5, 46)
	part(reactor, at * CFrame.new(0, 2.5, 0) * CFrame.Angles(0, PI / 4, 0), Vector3.new(9, 5, 9), SHIP.black, M.Metal)
	part(reactor, at * CFrame.new(0, 24.5, 0) * CFrame.Angles(0, PI / 4, 0), Vector3.new(9, 7, 9), SHIP.black, M.Metal)
	for i = 0, 5 do
		local a = i / 6 * TAU
		local out = Vector3.new(math.cos(a), 0, math.sin(a))
		blade(reactor, at, out * 5 + UP * 4, out * -0.1 + UP, 12, 3.6, 1.6, SHIP.plate, M.Metal, out, { deco = true })
		blade(reactor, at, out * 5.4 + UP * 22, out * -0.15 - UP, 10, 3.6, 1.6, SHIP.plate, M.Metal, out, { deco = true })
	end
	-- cells in place, or how long until the ship wakes again (Places writes it)
	local sign = Instance.new("BillboardGui")
	sign.Name = "Sign"
	sign.Size = UDim2.fromScale(15, 2.6)
	sign.StudsOffset = Vector3.new(0, 1, 7) -- toward the camera, out of the column
	sign.LightInfluence = 0
	sign.MaxDistance = 90
	local label = Instance.new("TextLabel")
	label.Name = "Label"
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundColor3 = C(8, 10, 22)
	label.BackgroundTransparency = 0.35
	label.TextColor3 = WHITE
	label.Font = Enum.Font.GothamBlack
	label.TextScaled = true
	label.Text = ""
	label.Parent = sign
	-- close up it would fill the screen
	label.AnchorPoint = Vector2.new(0.5, 0.5)
	label.Position = UDim2.fromScale(0.5, 0.5)
	local limit = Instance.new("UISizeConstraint")
	limit.MaxSize = Vector2.new(300, 52)
	limit.Parent = label
	sign.Parent = core
	tag(core, "ShipSign")
	for i, p in PlaceRules.ship.sockets do
		local s = F * CFrame.new(vec(p))
		part(reactor, s * CFrame.new(0, 1.2, 0) * CFrame.Angles(0, PI / 4, 0), Vector3.new(3.4, 2.4, 3.4), SHIP.plate, M.Metal)
		local cell = part(reactor, s * CFrame.new(0, 4.4, 0) * CFrame.Angles(0, 0, PI / 2), Vector3.new(4, 2, 2), SHIP.power, M.Neon, { shape = Enum.PartType.Cylinder, deco = true, t = 1, name = "Cell" })
		for k = 0, 2 do
			local a = k / 3 * TAU
			local out = Vector3.new(math.cos(a), 0, math.sin(a))
			blade(reactor, s, out * 1.9 + UP * 1.8, UP + out * 0.12, 5, 1.4, 0.7, SHIP.dark, M.Metal, out, { deco = true })
		end
		powered(beam(reactor, F, vec(p) + UP * 0.15, vec(PlaceRules.ship.reactor) + UP * 0.15, 0.8, 0.3, SHIP.red, M.Neon, UP, { deco = true, name = "Cable" }), 3)
		prompt(cell, "Insert", "Power cell socket", 0.5)
		tag(cell, "CellSocket", { Socket = i })
	end
	reactor.PrimaryPart = core

	-- vault door and what lies behind it
	local vault = group(region, "Vault", true)
	local door = PlaceRules.ship.door
	for _, s in { -1, 1 } do
		local leaf = part(vault, F * CFrame.new(s * door.halfWidth / 2, door.height / 2, door.z), Vector3.new(door.halfWidth, door.height, 1.6), SHIP.black, M.Metal, { name = "Door" })
		tag(leaf, "VaultDoor", { Side = s })
		-- a jaw: the teeth of each leaf reach over the seam between those of the other
		local teeth = group(vault, "Teeth")
		for i = 0, 2 do
			local y = (if s < 0 then 2.6 else 5.2) + i * 5.2
			spear(teeth, F, Vector3.new(s * 8.3, math.min(y, 14.1), 60.05), Vector3.new(-s, 0, 0), 12, 3.7, 0.5, SHIP.hull, M.Metal, UP, { deco = true })
		end
		powered(part(teeth, F * CFrame.new(s * 0.3, door.height / 2, 60.15), Vector3.new(0.6, door.height - 0.4, 0.3), SHIP.red, M.Neon, { deco = true }), 3)
		for _, tooth in teeth:GetChildren() do
			tag(tooth, "VaultTooth", { Side = s, Slide = door.halfWidth })
		end
		local frame = blade(vault, F, Vector3.new(s * 11, 0, 61.4), UP, 24, 5, 1.6, SHIP.black, M.Metal, Vector3.new(s, 0, 0), { deco = true })
		frame.Name = "Frame"
		powered(part(vault, F * CFrame.new(s * 8.9, 8, 60.9), Vector3.new(0.5, 15, 0.5), SHIP.red, M.Neon, { deco = true }), 3)
	end
	local lintel = part(vault, F * CFrame.new(0, 17.6, 60.9), Vector3.new(18, 0.7, 0.7), SHIP.red, M.Neon, { deco = true })
	powered(lintel, 3)
	light(lintel, SHIP.red, 1.4, 22)
	local claim = F * CFrame.new(vec(PlaceRules.ship.claim))
	part(vault, claim * CFrame.new(0, 0.6, 0) * CFrame.Angles(0, PI / 4, 0), Vector3.new(9, 1.2, 9), SHIP.black, M.Metal)
	local prize = part(vault, claim * CFrame.new(0, 5.4, 0) * CFrame.Angles(0.6, 0.3, 0.7), Vector3.new(3, 3, 3), SHIP.gold, M.Neon, { name = "Prize" })
	light(prize, SHIP.gold, 2.6, 34)
	sparkles(prize, SHIP.gold, 8, 5, 3, 0.4)
	for i = 0, 5 do
		local a = i / 6 * TAU
		local out = Vector3.new(math.cos(a), 0, math.sin(a))
		blade(vault, claim, out * 4.6, UP - out * 0.1, 9, 2.6, 1.2, SHIP.plate, M.Metal, out, { deco = true })
		-- hoarded crystals along the walls
		crystal(vault, F, Vector3.new(if i % 2 == 0 then -12 else 12, 0, 69 + (i // 2) * 7), Vector3.new(if i % 2 == 0 then 0.25 else -0.25, 1, 0.1), 6 + i, 2.2, if i % 3 == 0 then SHIP.power else SHIP.gold, M.Neon, { deco = true })
	end
	local claimPrompt = prompt(prize, "Claim", "Vault", 0.4)
	claimPrompt.Enabled = false
	tag(prize, "VaultClaim")
	vault.PrimaryPart = prize
end

local function buildShip(region)
	local F = frameOf("long_silence")
	buildHull(region, F)
	buildProw(region, F)
	buildInterior(region, F)
	for i, p in PlaceRules.ship.cells do
		local m = group(region, "PowerCell" .. i, true)
		local at = F * CFrame.new(vec(p))
		if i ~= 2 then -- the second stands on the cabin's floor; this lies just above the wing
			hexagon(m, at * CFrame.new(0, 0.2, 0), 18, 2, SHIP.dark, M.Metal)
		end
		part(m, at * CFrame.new(0, 0.9, 0) * CFrame.Angles(0, PI / 4, 0), Vector3.new(4, 1.8, 4), SHIP.plate, M.Metal)
		for k = 0, 3 do
			local a = k / 4 * TAU
			local out = Vector3.new(math.cos(a), 0, math.sin(a))
			blade(m, at, out * 3, UP + out * 0.25, 7, 2, 0.9, SHIP.hull, M.Metal, out, { deco = true })
		end
		local cell = part(m, at * CFrame.new(0, 4.2, 0) * CFrame.Angles(0, 0, PI / 2), Vector3.new(4, 2, 2), SHIP.power, M.Neon, { shape = Enum.PartType.Cylinder, deco = true, name = "Cell" })
		light(cell, SHIP.power, 3, 34)
		sparkles(cell, SHIP.power, 6, 4, 2, 0.4)
		prompt(cell, "Take", "Power cell", 0.4)
		tag(cell, "PowerCell", { Cell = i })
		m.PrimaryPart = cell
	end
	-- the outer cells stand on something
	local struts = group(region, "Struts")
	local first = vec(PlaceRules.ship.cells[1])
	for i = 0, 3 do
		blade(struts, F, first + Vector3.new(-5 + i * 3.4, -1.5, (i % 2) * 6 - 3), Vector3.new(0, -1, 0), 14, 8, 3, SHIP.dark, M.Metal, Vector3.xAxis, { deco = true })
	end
end

---------------------------------------------------------------- Whisper Nebula
local NEBULA = {
	stone = C(24, 16, 38),
	edge = C(70, 44, 104),
	rose = C(255, 110, 220),
	violet = C(150, 90, 255),
	blue = C(80, 170, 255),
	pale = C(255, 215, 250),
}

local HEART_FREE = 45 -- studs round the heart that thorns and shards keep clear

local function buildNebula(region)
	local F = frameOf("whisper_nebula")
	local between, direction = dice(53)
	local heart = vec(PlaceRules.nebula.heart)

	-- great thorns, all of them bent toward the heart
	local thorns = group(region, "Thorns")
	for i = 0, 27 do
		local y = 1 - 2 * (i + 0.5) / 28
		local a = i * 2.39996
		local flat = math.sqrt(1 - y * y)
		local out = Vector3.new(math.cos(a) * flat, y * 0.8, math.sin(a) * flat)
		local from = out * between(170, 235)
		local length = between(60, 118)
		local toHeart = (heart - from).Unit
		local bend = (toHeart + direction() * 0.32).Unit
		local width = length * between(0.13, 0.19)
		local edge = direction()
		-- two lengths, the second turned further in, like a claw
		local knee = from + bend * length * 0.5
		local tip = (bend + toHeart * 0.7).Unit
		-- none may reach the heart: a claw that would is cut short
		local free = HEART_FREE + width / 2
		local reach = 0
		while reach < length * 0.62 and (knee + tip * (reach + 2) - heart).Magnitude >= free do
			reach += 2
		end
		if reach < 16 or (knee - heart).Magnitude < free then
			continue
		end
		spike(thorns, F, knee + bend * 2, -bend, length * 0.5, width, NEBULA.stone, M.Slate, edge)
		spike(thorns, F, knee - tip * 2, tip, reach, width, NEBULA.stone, M.Slate, edge)
		local glow = if i % 3 == 0 then NEBULA.blue elseif i % 3 == 1 then NEBULA.rose else NEBULA.violet
		spear(thorns, F, knee, tip, reach * 0.9, width * 0.4, width * 0.33, glow, M.Neon, edge, { deco = true })
	end

	-- the clouds are drawn by the client (NebulaView); here only what drifts in them
	local gas = group(region, "Gas")
	local colors = { NEBULA.rose, NEBULA.violet, NEBULA.blue }
	for _ = 1, 26 * 6 do
		between(0, 1) -- keeps every shard where it was looked at: 26 veils of gas took six throws each
	end
	-- shards adrift
	for i = 1, 70 do
		local dir = direction()
		local at = dir * between(60, 235)
		if (at - heart).Magnitude > HEART_FREE then
			blade(gas, F, at, direction(), between(4, 15), between(2, 5), between(1, 2.5), if i % 5 == 0 then colors[i % 3 + 1] else NEBULA.stone, if i % 5 == 0 then M.Neon else M.Slate, direction(), { deco = true })
		end
	end

	-- two silent stones where the false whispers lead
	for k, p in PlaceRules.nebula.falseSources do
		local stone = group(region, "SilentStone" .. k)
		local at = vec(p)
		hexagon(stone, F * CFrame.new(at - UP * 8) * CFrame.Angles(0, 0.6 * k, 0), 24, 3, NEBULA.stone, M.Slate)
		spike(stone, F, at - UP * 9, -UP, 34, 21, NEBULA.stone, M.Slate, Vector3.xAxis)
		for i = 0, 6 do
			local a = i / 7 * TAU
			local out = Vector3.new(math.cos(a), between(-0.5, 0), math.sin(a))
			blade(stone, F, at + Vector3.new(out.X * 10, -9.5, out.Z * 10), out, between(9, 18), between(7, 11), 2.4, NEBULA.stone, M.Slate, Vector3.new(-out.Z, 0, out.X), { deco = true })
		end
		for i = 0, 4 do
			local a = i / 5 * TAU + k
			local out = Vector3.new(math.cos(a), 0, math.sin(a))
			blade(stone, F, at + out * 9 - UP * 9, UP + out * 0.25, between(9, 19), 4.5, 2.4, NEBULA.edge, M.Slate, out)
		end
	end

	-- the heart: a cage of horns, open on all sides, round a light
	local cage = group(region, "Heart", true)
	local H = F * CFrame.new(heart)
	hexagon(cage, H * CFrame.new(0, -8.5, 0), 42, 3, NEBULA.stone, M.Slate)
	for i = 0, 2 do
		spike(cage, H, Vector3.new((i - 1) * 9, -11, (i % 2) * 5), Vector3.new((i - 1) * 0.12, -1, 0), 40 - math.abs(i - 1) * 14, 20, NEBULA.stone, M.Slate, Vector3.new(1, 0, i * 0.5), { deco = true })
	end
	for i = 0, 5 do
		local a = i / 6 * TAU
		local out = Vector3.new(math.cos(a), 0, math.sin(a))
		-- each horn bows out and closes over the light
		local points = { out * 20 - UP * 11, out * 29 + UP * 4, out * 29 + UP * 20, out * 20 + UP * 33 }
		for k = 1, 3 do
			local width = 8 - k * 1.6
			beam(cage, H, points[k], points[k + 1], width * 0.6, width, NEBULA.edge:Lerp(NEBULA.stone, 0.5), M.Slate, out, nil)
			beam(cage, H, points[k] - out * width * 0.45, points[k + 1] - out * width * 0.45, 0.9, 0.7, NEBULA.rose, M.Neon, out, { deco = true })
		end
		spear(cage, H, points[4], (Vector3.new(0, 44, 0) - points[4]).Unit, 17, 4, 2, NEBULA.edge, M.Slate, out, { deco = true })
	end
	for i = 0, 2 do
		local a = i * PI / 3
		local edge = Vector3.new(math.cos(a), 0, math.sin(a))
		spear(cage, H, Vector3.new(0, 8, 0), UP, 13, 6.5, 1.3, NEBULA.pale, M.Neon, edge, { deco = true })
		spear(cage, H, Vector3.new(0, 8, 0), -UP, 9, 6.5, 1.3, NEBULA.pale, M.Neon, edge, { deco = true })
	end
	local core = part(cage, H * CFrame.new(0, 8, 0), Vector3.new(2, 2, 2), WHITE, M.Neon, { deco = true, name = "WhisperHeart" })
	light(core, NEBULA.rose, 4, 60)
	sparkles(core, NEBULA.pale, 14, 10, 4, 0.7)
	cage.PrimaryPart = core
end

---------------------------------------------------------------- entry
local BUILDERS = {
	hollow_moon = buildMoon,
	wingfall_graveyard = buildGraveyard,
	long_silence = buildShip,
	whisper_nebula = buildNebula,
}

-- Fills `region` with the place's parts. An unknown id builds nothing and says so.
function PlaceBuilder.build(placeId: string, region: Model, pause: (() -> ())?)
	local builder = BUILDERS[placeId]
	if not builder then
		warn("PlaceBuilder: no place " .. tostring(placeId))
		return
	end
	rest = pause
	builder(region)
	rest = nil
end

return PlaceBuilder
