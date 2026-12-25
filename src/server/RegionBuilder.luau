-- Builds the outlands of a planet: in each region its landing pads, its chest and its minerals, and what the
-- planet's own module (`builder` in its data, e.g. RegionsCrystal) puts there. Also the moving things those
-- modules use. A moving thing is an ordinary part with a tag; Movers (client) moves it.
local Shared = game:GetService("ReplicatedStorage").Shared
local Catalog = require(Shared.Catalog)
local Layout = require(Shared.Layout)
local Outlands = require(Shared.Outlands)
local Parts = require(script.Parent.WorldParts)
local NodeBuilder = require(script.Parent.NodeBuilder)

local RegionBuilder = {}

local PI = math.pi
local TAU = math.pi * 2
local C = Color3.fromRGB
local M = Enum.Material
local V, part, ball, upCyl, standing = Parts.V, Parts.part, Parts.ball, Parts.upCyl, Parts.standing
local light, sparkles, tag, folder, anchor, ring, atomic = Parts.light, Parts.sparkles, Parts.tag, Parts.folder, Parts.anchor, Parts.ring, Parts.atomic

---------------------------------------------------------------- shapes
-- A crystal that stands on `foot`, leaning by the rotation `lean`: a prism with a pointed tip, `h` studs
-- high in all. A glowing core when `core` is given. Three parts, or four; a `shard` ends in one slope and
-- has one part less, a `fine` one ends in a pyramid and has two more.
function RegionBuilder.crystal(parent, foot: Vector3, lean: CFrame, h: number, w: number, color: Color3, o)
	o = o or {}
	local base = CFrame.new(foot) * lean * CFrame.Angles(0, PI / 4, 0)
	local tip = math.min(w * 1.5, h * 0.4)
	local mat, t = o.material or M.Glass, o.t or 0.18
	local body = part(parent, base * CFrame.new(0, (h - tip) / 2, 0), Vector3.new(w, h - tip, w), color, mat, { t = t, refl = 0.08, deco = o.deco, shadow = o.shadow, name = o.name })
	if o.shard then
		part(parent, base * CFrame.new(0, h - tip / 2, 0), Vector3.new(w, tip, w), color, mat, { class = "WedgePart", t = t, refl = 0.08, deco = true })
	end
	for i = 0, if o.fine then 3 else -1 do -- four corners that meet in one point
		part(parent, base * CFrame.Angles(0, i * PI / 2, 0) * CFrame.new(-w / 4, h - tip / 2, w / 4), Vector3.new(w / 2, tip, w / 2), color, mat, { class = "CornerWedgePart", t = t, refl = 0.08, deco = true })
	end
	for i = 0, if o.fine or o.shard then -1 else 1 do -- two slopes that meet in an edge
		part(parent, base * CFrame.Angles(0, i * PI, 0) * CFrame.new(0, h - tip / 2, -w / 4), Vector3.new(w, tip, w / 2), color, mat, { class = "WedgePart", t = t, refl = 0.08, deco = true })
	end
	if o.core then
		part(parent, base * CFrame.new(0, (h - tip) * 0.48, 0), Vector3.new(w * 0.36, (h - tip) * 0.9, w * 0.36), o.core, M.Neon, { deco = true })
	end
	return body
end

-- A crystal that tapers from its foot to one point: with `fine` a needle with four sides of four parts, or half
-- of one, flat at its back, of two. `core`: a glowing one inside, two more parts.
function RegionBuilder.spike(parent, foot: Vector3, lean: CFrame, h: number, w: number, color: Color3, o)
	o = o or {}
	local base = CFrame.new(foot) * lean * CFrame.Angles(0, PI / 4, 0)
	local first = nil
	local function sides(count: number, wide: number, high: number, tint: Color3, material, clear: number, solid: boolean)
		for i = 0, count - 1 do
			local side = part(parent, base * CFrame.Angles(0, i * PI / 2, 0) * CFrame.new(-wide / 4, high / 2, wide / 4), Vector3.new(wide / 2, high, wide / 2), tint, material, {
				class = "CornerWedgePart",
				t = clear,
				refl = if material == M.Neon then nil else 0.08,
				deco = not solid,
			})
			first = first or side
		end
	end
	sides(if o.fine then 4 else 2, w, h, color, o.material or M.Glass, o.t or 0.2, o.solid == true)
	if o.core then
		sides(2, w * 0.45, h * 0.8, o.core, M.Neon, 0, false)
	end
	return first
end

---------------------------------------------------------------- moving things
-- Throws whoever stands in it `height` studs up, once in `every` seconds, and carries them toward `to`
-- (a world point, optional: a ledge that is `to.Y` high).
function RegionBuilder.geyser(parent, at: Vector3, o)
	local radius, rim = o.radius or 6, o.rock or C(80, 76, 100)
	for i = 0, 6 do
		local a = i / 7 * TAU
		local s = radius * (0.55 + 0.2 * (i % 3))
		ball(parent, CFrame.new(at + Vector3.new(math.cos(a) * (radius + 0.6), 0, math.sin(a) * (radius + 0.6))) * CFrame.Angles(0, -a, 0), Vector3.new(s * 0.8, s * 0.7, s * 1.3), rim, o.rockMat or M.Slate, { deco = true })
	end
	local pool = upCyl(parent, CFrame.new(at + Vector3.new(0, 0.2, 0)), 0.4, radius * 2, o.color, M.Neon, { deco = true, t = 0.25, name = "Geyser" })
	local jet = sparkles(anchor(parent, CFrame.new(at + Vector3.new(0, 1, 0)), nil, "Jet"), o.color, 0, 60, 1.1, 3)
	jet.Name = "Jet"
	jet.EmissionDirection = Enum.NormalId.Top
	jet.SpreadAngle = Vector2.new(7, 7)
	jet.Speed = NumberRange.new(45, 70)
	jet.Acceleration = Vector3.new(0, -60, 0)
	tag(pool, "Geyser", { Height = o.height, Every = o.every or 6, Lasts = o.lasts or 1.4, Radius = radius, Target = o.to })
	return pool
end

-- Whoever lands on it is thrown `height` studs up. `cap`: a part that is there already.
function RegionBuilder.bouncer(cap, height: number)
	tag(cap, "Bouncer", { Height = height })
	return cap
end

-- A platform (`model`, its PrimaryPart is the floor) that goes up and down by `rise` studs.
function RegionBuilder.lift(model, rise: number, o)
	o = o or {}
	atomic(model)
	tag(model, "Lift", { Rise = rise, Travel = o.travel or 6, Rest = o.rest or 4 })
	return model
end

-- A thing (`model`, with its PrimaryPart) that hangs in the air and rises and sinks by `rise` studs in `seconds`.
function RegionBuilder.floater(model, rise: number, seconds: number)
	atomic(model)
	tag(model, "Floater", { Rise = rise, Seconds = seconds })
	return model
end

-- An anchored part that carries whoever stands on it the way it looks, by `speed` studs a second. The velocity may not come
-- along when it is streamed in: Movers gives it again, from the attribute.
function RegionBuilder.carry(slab, speed: number)
	slab.AssemblyLinearVelocity = slab.CFrame.LookVector * speed
	tag(slab, "Slide", { Speed = speed })
end

-- Ice or glass one glides down: slabs along the points, each a conveyor; nothing moves, so nobody gets stuck.
-- In a bend the floor reaches as far as its outer side needs, so that no gap is left there, and the walls meet:
-- the outer ones longer, the inner ones shorter, so that none stands in the way. speed: one for all, or of each stretch.
function RegionBuilder.slide(parent, points: { Vector3 }, width: number, speed: number | (stretch: number) -> number, color: Color3, material)
	local function bend(i: number): number -- studs that the left side is longer at point i; below 0: shorter
		if i == 1 or i == #points then
			return 0
		end
		local a, b = points[i] - points[i - 1], points[i + 1] - points[i]
		local angle = math.atan2(a.X * b.Z - a.Z * b.X, a.X * b.X + a.Z * b.Z) -- seen from above; to the right above 0
		return width / 2 * math.tan(math.clamp(angle, -PI / 2, PI / 2) / 2)
	end
	for i = 1, #points - 1 do
		local a, b = points[i], points[i + 1]
		local long, first, last = (b - a).Magnitude, bend(i), bend(i + 1)
		local cf = CFrame.lookAt((a + b) / 2, b)
		local function piece(offset: Vector3, wide: number, high: number, before: number, after: number, o)
			before, after = before + 0.3, after + 0.3
			local size = Vector3.new(wide, high, math.max(long + before + after, 0.2))
			return part(parent, cf * CFrame.new(offset + Vector3.new(0, 0, (before - after) / 2)), size, color, material or M.Ice, o)
		end
		local slab = piece(Vector3.new(0, -0.5, 0), width, 1, math.abs(first), math.abs(last), { name = "Slide", refl = 0.1 })
		slab.CustomPhysicalProperties = PhysicalProperties.new(0.9, 0.02, 0, 100, 1)
		RegionBuilder.carry(slab, if type(speed) == "function" then speed(i) else speed)
		for _, s in { -1, 1 } do
			piece(Vector3.new(s * width / 2, 0.6, 0), 0.8, 2.2, -s * first, -s * last, { t = 0.3 })
		end
	end
end

-- Planks between two points that swing and sag. Ends hold still; the ropes are beams that go along.
function RegionBuilder.bridge(parent, from: Vector3, to: Vector3, o)
	o = o or {}
	local width, sag = o.width or 7, o.sag or 3
	local model = Instance.new("Model")
	model.Name = "SwingBridge"
	local long = (to - from).Magnitude
	local n = math.max(6, math.ceil(long / 3.4))
	local last = nil
	for i = 0, n do
		local t = i / n
		local at = from:Lerp(to, t) - Vector3.new(0, sag * 4 * t * (1 - t), 0)
		local ahead = from:Lerp(to, t + 0.01) - Vector3.new(0, sag * 4 * (t + 0.01) * (0.99 - t), 0)
		local plank = part(model, CFrame.lookAt(at, ahead) * CFrame.new(0, -0.35, 0), Vector3.new(width, 0.7, long / n + 0.25), o.color or C(110, 88, 72), o.material or M.WoodPlanks, { name = "Plank" })
		plank:SetAttribute("Along", t)
		if i % 3 == 0 or i == n then
			local ends = {}
			for _, s in { -1, 1 } do
				local hold = Instance.new("Attachment")
				hold.Name = "Rope"
				hold.CFrame = CFrame.new(s * width / 2, 3.2, 0)
				hold.Parent = plank
				ends[s] = hold
				if last then
					local rope = Instance.new("Beam")
					rope.Attachment0, rope.Attachment1 = last[s], hold
					rope.Width0, rope.Width1 = 0.3, 0.3
					rope.FaceCamera = true
					rope.Segments = 1
					rope.Color = ColorSequence.new(o.rope or C(150, 126, 100))
					rope.Transparency = NumberSequence.new(0)
					rope.Parent = plank
				end
			end
			last = ends
		end
	end
	for _, at in { from, to } do -- posts
		local cf = CFrame.lookAt(at, at + (to - from) * Vector3.new(1, 0, 1))
		for _, s in { -1, 1 } do
			upCyl(parent, cf * CFrame.new(s * (width / 2 + 0.4), 1, 0), 6, 1.1, o.color or C(110, 88, 72), o.material or M.Wood)
		end
	end
	atomic(model)
	model.Parent = parent
	tag(model, "SwingBridge")
	return model
end

---------------------------------------------------------------- what every region has
-- key: what the pad says it belongs to; middle: its lamp stands on the other side
local function buildPad(parent, key: string, middle, pad, theme)
	local p = V(pad.pos)
	local disc = upCyl(parent, CFrame.new(p + Vector3.new(0, 0.3, 0)), 0.6, pad.radius * 2, C(58, 64, 86), M.Metal, { name = "RestPad" })
	ring(parent, CFrame.new(p + Vector3.new(0, 0.64, 0)), pad.radius - 0.8, 12, 3.4, 0.1, 0.45, theme.accent2, M.Neon, { deco = true })
	-- a lamp on a leaning mast: seen over the hills
	local out = Vector3.new(middle.x - p.X, 0, middle.z - p.Z)
	local side = if out.Magnitude > 1 then out.Unit * -(pad.radius + 1.5) else Vector3.new(pad.radius + 1.5, 0, 0)
	standing(parent, p + side - Vector3.new(0, 1, 0), CFrame.new(), 15, 0.8, C(40, 44, 60), M.Metal)
	local lamp = ball(parent, CFrame.new(p + side + Vector3.new(0, 14.6, 0)), Vector3.new(2.2, 2.2, 2.2), theme.accent2, M.Neon, { deco = true })
	light(lamp, theme.accent2, 1.6, 34)
	-- no PlanetId: a planet's own pad stays the one to respawn on; this one only counts as the last pad touched
	tag(disc, "LandingPad", { TopY = p.Y + 0.6, Radius = pad.radius, Region = key })
end

local function buildNodes(parent, planetId, region, rand)
	local planet = Catalog.planets[planetId]
	local nodes = folder(parent, "Nodes")
	for _, tier in { "common", "uncommon", "special", "outland" } do
		for _, p in region.nodes[tier] or {} do
			NodeBuilder.node(nodes, planetId, planet.minerals[tier] or planet[tier], p, rand, false)
		end
	end
end

-- The sights of the wilds and the resting pads there (Outlands.wilds). A sight is built by the function SIGHTS[id] of the
-- planet's module: (place = { sight, folder }, P, theme, rand, Kit). Its numbers come from the sight's own seed, so no
-- other sight changes it.
local function buildWilds(all, module, planetId: string, P, theme)
	local own = folder(all, "Wilds")
	for _, pad in P.wilds.pads do
		buildPad(own, pad.id, P.center, pad, theme)
	end
	for _, sight in P.wilds.sights do
		local place = { sight = sight, folder = folder(own, sight.id) }
		local rand = Random.new(sight.seed)
		buildNodes(place.folder, planetId, sight, rand)
		local make = module and module.SIGHTS and module.SIGHTS[sight.id]
		if make then
			make(place, P, theme, rand, RegionBuilder)
		else
			warn(`RegionBuilder: nobody builds the sight {sight.key}`)
		end
	end
end

-- The lights and sparks that only somebody near needs (NearOnly, on the client). Not those of minerals and chests:
-- whoever mines and opens them switches them.
local function sleepers(parent)
	for _, child in parent:GetChildren() do
		if child.Name ~= "Nodes" and child.Name ~= "Chest" then
			if child:IsA("Light") or child:IsA("ParticleEmitter") then
				tag(child, "NearOnly")
			end
			sleepers(child)
		end
	end
end

-- world: the planet's model; theme: see PlanetBuilder.
function RegionBuilder.build(world, planetId: string, P, theme)
	if #P.regions == 0 then
		return
	end
	local rand = Random.new(P.seed.x * 3 + P.seed.z + 41)
	local all = folder(world, "Outlands")
	local places = {} -- [region id]
	for _, region in P.regions do
		local own = folder(all, region.id)
		places[region.id] = { region = region, folder = own }
		for _, pad in region.pads do
			buildPad(own, region.key, region.middle, pad, theme)
		end
		local chest = region.spot
		NodeBuilder.chest(own, planetId, region.id, chest.chest, theme, {
			x = chest.chest.x + chest.look.x * 10,
			z = chest.chest.z + chest.look.z * 10,
		})
		buildNodes(own, planetId, region, rand)
	end
	local builder = Outlands.data(planetId).builder
	if builder then
		local module = require(script.Parent[builder])
		if not P.relief.inner then
			module.build(places, P, theme, rand, RegionBuilder)
			return
		end
		-- a wide land: its regions lie further out than their numbers say, so each gets a planet whose middle lies as
		-- much further out, and is built alone
		for _, region in P.regions do
			local id, place = region.id, places[region.id]
			local shift = region.shift
			local own = table.clone(P)
			own.center = { x = P.center.x + shift.x, y = P.center.y, z = P.center.z + shift.z }
			own.relief = P.relief.inner
			module.build({ [id] = place }, own, theme, rand, RegionBuilder)
		end
	end
	if P.wilds then
		buildWilds(all, builder and require(script.Parent[builder]), planetId, P, theme)
	end
	sleepers(all)
end

return RegionBuilder
