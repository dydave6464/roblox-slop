-- Builds the small finds of open space: looks only, no rules. Every find is one model of at most
-- FindRules.MAX_PARTS parts whose pivot looks along the find's direction. Parts named "Glow" change colour, those
-- with the attribute "Sways" (the chest) sway, and those with "Moves" (their place in the model's attribute "Base") turn slowly, both on the
-- client (FindFx).
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local FindRules = require(ReplicatedStorage.Shared.FindRules)
local Space = require(ReplicatedStorage.Shared.Space)
local WorldLight = require(ReplicatedStorage.Shared.WorldLight)

local FindBuilder = {}

local PI = math.pi
local C = Color3.fromRGB
local M = Enum.Material

local HULL, HULL_DARK = C(46, 50, 72), C(26, 28, 44)
local GOLD, GOLD_HOT = C(205, 105, 14), C(240, 150, 50) -- as Neon the first is still gold, a paler one plain yellow
local CHEST = C(150, 70, 44)
local ROCK = { C(52, 46, 66), C(66, 58, 82), C(40, 36, 52) }
local VEIN, VEIN_HOT = C(200, 70, 255), C(255, 130, 235)
local ASLEEP = C(255, 48, 64)
local STREAM, STREAM_HOT = C(30, 200, 255), C(170, 245, 255)

-- options: class, name, solid (collides and answers rays), moves (the CFrame it turns about)
local function part(parent, cf, size, color, material, options)
	local p = Instance.new((options and options.class) or "Part")
	p.Anchored = true
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = material
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	local solid = options ~= nil and options.solid == true
	p.CanCollide = solid
	p.CanQuery = solid
	p.CanTouch = false
	p.CastShadow = false
	if options and options.name then
		p.Name = options.name
	end
	if options and options.moves then
		p:SetAttribute("Moves", options.moves:ToObjectSpace(cf))
	end
	p.Parent = parent
	return p
end

-- A wedge is full height at its back (+Z) and runs out to an edge at the bottom of its front (-Z).
local function wedge(parent, cf, size, color, material, options)
	options = options or {}
	options.class = "WedgePart"
	return part(parent, cf, size, color, material, options)
end

local function light(parent, color, brightness, range)
	local l = Instance.new("PointLight")
	l.Color = color
	l.Brightness = WorldLight.of(brightness)
	l.Range = range
	l.Shadows = false
	l.Parent = parent
	return l
end

local function prompt(parent, action, object, distance)
	local p = Instance.new("ProximityPrompt")
	p.Name = "Prompt"
	p.ActionText = action
	p.ObjectText = object
	p.HoldDuration = 0
	p.MaxActivationDistance = distance
	p.RequiresLineOfSight = false
	p.Parent = parent
	return p
end

local function attachment(parent, cf)
	local a = Instance.new("Attachment")
	a.CFrame = cf
	a.Parent = parent
	return a
end

-- A ray of light between two points in the part's own space, clear at `from` or `to` by t0 and t1.
local function beam(parent, from, to, color, width0, width1, t0, t1)
	local b = Instance.new("Beam")
	b.Attachment0 = attachment(parent, CFrame.new(from))
	b.Attachment1 = attachment(parent, CFrame.new(to))
	b.Color = ColorSequence.new(color)
	b.Transparency = NumberSequence.new(t0, t1)
	b.Width0 = width0
	b.Width1 = width1
	b.LightEmission = 1
	b.LightInfluence = 0
	b.FaceCamera = true
	b.Segments = 1
	b.Parent = parent
	return b
end

---------------------------------------------------------------- Drift Chest
-- An armoured treasure chest in a broken ring of golden shards. The chest hangs tilted and sways a
-- little (attribute "Sways"); FindFx turns what belongs to the "Lid" round the model's "Hinge". As
-- nothing that moves may block anybody, an unseen box in its place does.
local function buildChest(model, base)
	local tilt = base * CFrame.Angles(0.16, 0, 0.12)
	local flip = CFrame.Angles(0, PI, 0)
	local hinge = CFrame.new(0, 2.6, 4.6)
	model:SetAttribute("Hinge", base:ToObjectSpace(tilt * hinge)) -- the lid opens round its X
	local function own(make, cf, size, color, material, name, lid)
		local p = make(model, tilt * cf, size, color, material, { name = name })
		p:SetAttribute("Sways", base:ToObjectSpace(tilt * cf))
		if lid then
			p:SetAttribute("Lid", true)
		end
		return p
	end
	local box = part(model, tilt * CFrame.new(0, 0.7, 0), Vector3.new(14, 10.4, 9.2), HULL, M.Metal, { name = "Hull", solid = true })
	box.Transparency = 1
	own(part, CFrame.new(0, -0.7, 0), Vector3.new(14, 6.6, 9.2), CHEST, M.WoodPlanks, "Body")
	-- what shows when the lid is open: a dark hollow
	own(part, CFrame.new(0, 2.45, 0), Vector3.new(12.4, 0.5, 7.6), C(6, 6, 12), M.SmoothPlastic, "Hollow")
	-- iron-bound corners that glow
	for _, s in { -1, 1 } do
		own(part, CFrame.new(s * 5, -0.8, 0), Vector3.new(1.4, 6.8, 9.7), GOLD, M.Neon, "Glow")
		own(part, CFrame.new(s * 5, 4.65, 0), Vector3.new(1.4, 3.2, 4), GOLD, M.Neon, "Glow", true)
	end
	-- the lid: a ridge between two slopes, its lit edge and the lock
	own(part, CFrame.new(0, 4.6, 0), Vector3.new(14, 3, 3.6), CHEST, M.WoodPlanks, "Lid", true)
	own(wedge, CFrame.new(0, 4.6, -3.2), Vector3.new(14, 3, 2.8), CHEST, M.WoodPlanks, "Lid", true)
	own(wedge, CFrame.new(0, 4.6, 3.2) * flip, Vector3.new(14, 3, 2.8), CHEST, M.WoodPlanks, "Lid", true)
	local seam = own(part, CFrame.new(0, 2.85, 0), Vector3.new(14.6, 0.6, 9.8), GOLD, M.Neon, "Glow", true)
	own(part, CFrame.new(0, 2.4, -5) * CFrame.Angles(0, 0, PI / 4), Vector3.new(2.6, 2.6, 1), GOLD_HOT, M.Neon, "Glow", true)
	light(seam, GOLD, 2, 36)

	-- { angle, length, height, tilt }; the gap between the last and the first is where it broke
	local shards = { { 40, 5.5, 1.8, 0.1 }, { 95, 8, 2.4, -0.16 }, { 165, 5, 1.6, 0.3 }, { 225, 7, 2.2, 0.12 } }
	local tilted = base * CFrame.Angles(0.35, 0, -0.2)
	for _, s in shards do
		local cf = tilted * CFrame.Angles(0, math.rad(s[1]), 0) * CFrame.new(0, 0, -19) * CFrame.Angles(s[4], PI / 2, 0)
		wedge(model, cf, Vector3.new(1.2, s[3], s[2]), GOLD, M.Neon, { name = "Glow", moves = base })
	end
	return { prompt = prompt(box, "Open", "Drift Chest", FindBuilder.PROMPT_RANGE.drift_chest) }
end

---------------------------------------------------------------- Star Ore
-- A jagged asteroid with glowing veins. The big rock is the node; everything else is inside it, so
-- that Mining hides and shows it as a whole.
local function buildOre(model, base, rand)
	local function between(low, high)
		return low + rand() * (high - low)
	end
	local turn = CFrame.Angles(between(-0.4, 0.4), between(0, PI * 2), between(-0.4, 0.4))
	local middle = base * turn
	local rock = part(model, middle, Vector3.new(21, 15, 17), ROCK[1], M.Slate, { name = "StarOre", solid = true })
	-- two more blocks through the first one, turned against it: broken faces all round
	part(rock, middle * CFrame.new(3, 2, 0) * CFrame.Angles(0.7, 0.5, 0.55), Vector3.new(17, 14, 15), ROCK[2], M.Slate, { solid = true })
	part(rock, middle * CFrame.new(-4, -1, 1) * CFrame.Angles(-0.6, 0.9, 0.7), Vector3.new(15, 13, 16), ROCK[3], M.Slate, { solid = true })
	-- fangs of rock: { heading, rise, length }
	for i, f in { { 0.3, 0.6, 14 }, { 2.5, -0.4, 14 }, { 4.6, 0.3, 14 } } do
		local out = middle * CFrame.Angles(0, f[1] + between(-0.25, 0.25), 0) * CFrame.Angles(f[2], 0, 0)
		wedge(rock, out * CFrame.new(0, 0, -9) * CFrame.Angles(0, 0, i * 1.3), Vector3.new(6, 8, f[3]), ROCK[1 + i % 3], M.Slate, { solid = true })
	end
	-- veins: crystal blades that break through the rock
	for i, s in { { 0.95, 0.9, 21 }, { 1.7, 0, 22 }, { 3.2, 0.35, 23 }, { 3.9, -0.5, 20 }, { 5.4, 0.9, 21 }, { 6.0, -0.2, 24 } } do
		local out = middle * CFrame.Angles(0, s[1] + between(-0.2, 0.2), 0) * CFrame.Angles(s[2], 0, 0)
		-- a tap on a crystal counts as one on the rock, but nobody stands on it
		local vein = wedge(rock, out * CFrame.new(0, 0, -12.5) * CFrame.Angles(0, 0, i * 0.9), Vector3.new(3, 7.5, s[3]), if i % 2 == 0 then VEIN_HOT else VEIN, M.Neon)
		vein.CanQuery = true
		if i == 1 then
			light(vein, VEIN, 2.5, 40)
		end
	end
	return { node = rock }
end

---------------------------------------------------------------- Lost Beacon
-- A tall dark blade with four claws round its heart. Asleep it glows red; FindFx lights it for
-- the player it calls back.
local function buildBeacon(model, base)
	-- the broad sides of the blade, with the glowing slits, face the two ways of the route
	local blade = base * CFrame.Angles(0, PI / 2, 0)
	local function L(x, y, z)
		return blade * CFrame.new(x, y, z)
	end
	local flip = CFrame.Angles(0, PI, 0)
	local down = CFrame.Angles(0, 0, PI)
	wedge(model, L(0, 23, -2.75), Vector3.new(3.4, 38, 5.5), HULL_DARK, M.Metal, { solid = true })
	wedge(model, L(0, 23, 2.75) * flip, Vector3.new(3.4, 38, 5.5), HULL, M.Metal, { solid = true })
	wedge(model, L(0, -15, -2.25) * down, Vector3.new(3, 22, 4.5), HULL_DARK, M.Metal, { solid = true })
	wedge(model, L(0, -15, 2.25) * flip * down, Vector3.new(3, 22, 4.5), HULL, M.Metal, { solid = true })
	local heart = part(model, L(0, 0, 0) * CFrame.Angles(PI / 4, 0, 0) * CFrame.Angles(0, 0, PI / 4), Vector3.new(8, 8, 8), ASLEEP, M.Neon, { name = "Glow", solid = true })
	for _, s in { -1, 1 } do
		part(model, L(s * 1.75, 19, 0), Vector3.new(0.6, 26, 2.6), ASLEEP, M.Neon, { name = "Glow" })
	end
	part(model, L(0, 46, 0) * CFrame.Angles(0, PI / 4, 0), Vector3.new(2.4, 13, 2.4), ASLEEP, M.Neon, { name = "Glow" })
	for i = 0, 3 do
		-- upright, its sharp edge outward, leaning out like an open claw
		local cf = base * CFrame.Angles(0, PI / 4 + i * PI / 2, 0) * CFrame.new(0, 4, -10) * CFrame.Angles(-0.3, 0, 0) * CFrame.Angles(PI / 2, 0, 0)
		wedge(model, cf, Vector3.new(1.8, 6, 24), HULL, M.Metal, { moves = base })
	end
	local glow = light(heart, ASLEEP, 3, 48)
	glow.Name = "GlowLight"
	-- `heart` is turned, so the ray is given in the world's up direction
	local up = heart.CFrame:VectorToObjectSpace(Vector3.yAxis)
	local ray = beam(heart, up * 46, up * 460, ASLEEP, 5, 2, 0.15, 1)
	ray.Name = "Ray"
	ray.Enabled = false
	return { prompt = prompt(heart, "Light", "Lost Beacon", FindBuilder.PROMPT_RANGE.lost_beacon) }
end

---------------------------------------------------------------- Slipstream Ring
-- A turbine of blades that all point the way to fly, with light streaming through.
local BLADES = 12
local function buildRing(model, base)
	local R = FindRules.RING_RADIUS
	for i = 0, BLADES - 1 do
		local a = i / BLADES * PI * 2
		local radial = base * CFrame.Angles(0, 0, a)
		-- Y points out from the middle, -Z along the way; turned about Y the blades follow each other
		local cf = radial * CFrame.new(0, R + 5, 0) * CFrame.Angles(0, -0.5, 0)
		local blade = wedge(model, cf, Vector3.new(2.6, 11, 30), if i % 2 == 0 then STREAM else STREAM_HOT, M.Neon, { moves = base })
		if i == 0 then
			light(blade, STREAM, 2, 40)
		end
		if i % 3 == 0 then
			-- a streak through the ring, narrowing and brightening the way it leads
			local from, to = radial * Vector3.new(0, R - 4, 45), radial * Vector3.new(0, 9, -75)
			beam(blade, blade.CFrame:PointToObjectSpace(from), blade.CFrame:PointToObjectSpace(to), STREAM, 2.5, 0.8, 1, 0.25)
		end
	end
	return {}
end

---------------------------------------------------------------- entry
-- How near a player must be for the prompt, in studs from its part's middle.
FindBuilder.PROMPT_RANGE = { drift_chest = 26, lost_beacon = 28 }

local BUILDERS = {
	drift_chest = buildChest,
	star_ore = buildOre,
	lost_beacon = buildBeacon,
	slipstream_ring = buildRing,
}

-- Builds a find without a parent: { model, prompt (chest, beacon), node (ore, not tagged yet) }.
function FindBuilder.build(find)
	local pos = Vector3.new(find.pos.x, find.pos.y, find.pos.z)
	local base = CFrame.lookAt(pos, pos + Vector3.new(find.facing.x, 0, find.facing.z))
	local model = Instance.new("Model")
	model.Name = find.kind
	model.ModelStreamingMode = Enum.ModelStreamingMode.Atomic -- never half a find on a client
	model:SetAttribute("FindId", find.id)
	model:SetAttribute("Base", base) -- what the moving parts turn about
	local built = BUILDERS[find.kind](model, base, Space.generator(math.floor(find.pos.x), math.floor(find.pos.z)))
	local parts = 0
	for _, d in model:GetDescendants() do
		parts += if d:IsA("BasePart") then 1 else 0
	end
	model:SetAttribute("Parts", parts) -- the client waits until it has them all
	built.model = model
	return built
end

return FindBuilder
