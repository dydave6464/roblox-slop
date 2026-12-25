-- The aura of each wing with bones: what falls, burns and shines around it, in the wing's own colours. More of it the
-- rarer the wing is: one kind of piece for common ones, up to four for mythical ones. It is part of the wings, beside
-- the aura a player wears for meditation (WingVisuals).
--
-- Nothing here may cover the player: whatever is behind the back leaves its middle open, for the player's own camera
-- looks through it. No round dots, no pictures of its own. Neon only in the colour of the edges, never near white.
-- Under ReducedMotion there are no particles, nothing falls and nothing turns.
local WingLooks = require(script.Parent.WingLooks)
local WingRig = require(script.Parent.WingRig)

local WingAuras = {}

local SPARKLE = "rbxasset://textures/particles/sparkles_main.dds"
local SMOKE = "rbxasset://textures/particles/smoke_main.dds"
local rad = math.rad

---------------------------------------------------------------- the table
-- motes: particles. at: points of WingModels, else the bones of the arm; rate: a second, for the pair; life: seconds;
--     speed: studs/s; rise: studs/s^2; long: how much of a streak; colors: "edge", "second", "body" or a Color3
-- ring: shards behind the shoulders. from, to: studs from its middle; rays: they point outward, else along the ring;
--     spin: degrees/s
-- orbit: splinters that circle the wings
-- fall: loose blades that come off the feathers and sail down. fall: studs/s; size: thick, wide, long
-- jet: a flame along the engines. at: points; length: studs in full flight
-- arcs: lightning from one point to the next
-- ground: on the floor while the player stands or walks. shape: "flames", "cracks" or "spiral"
-- chart: a sign of stars. points: its stars, which light up one after the other, each with a line from the one before;
--     width: of the lines
-- pulse: the light of the wing grows with each stroke. Not for wings whose light is more than lines (galaxy).
local function rgb(r, g, b)
	return Color3.fromRGB(r, g, b)
end
local EMBERS = { kind = "motes", rate = 8, life = { 0.9, 1.7 }, speed = { 0.5, 2 }, size = 0.3, rise = 4, long = 1.2, colors = { "edge", "second" } }
local DARK_SMOKE = { kind = "motes", smoke = true, rate = 4, life = { 1, 1.8 }, speed = { 0.4, 1.2 }, size = 1.1, rise = 1.5, long = 0, colors = { rgb(30, 22, 24) } }

local DRIPS = { kind = "motes", rate = 8, life = { 0.5, 0.9 }, speed = { 0, 0.4 }, size = 0.26, rise = -14, long = 1.6, colors = { "edge" } }
local FUMES = { kind = "motes", smoke = true, rate = 5, life = { 1.2, 2 }, speed = { 0.2, 0.7 }, size = 1, rise = 0.6, long = 0, colors = { "edge", "second" } }

local function like(piece: any, changes: any): any
	local made = table.clone(piece)
	for key, value in changes do
		made[key] = value
	end
	return made
end

WingAuras.LOOKS = {
	-- common
	starter = { { kind = "fall", count = 3, fall = 1.6, size = { 0.04, 0.2, 0.7 }, colors = { "body", "second" } } },
	mechanical = {
		{ kind = "jet", at = { "Engine" }, length = 2.4, width = 0.5 },
		{ kind = "motes", at = { "Engine" }, rate = 6, life = { 0.25, 0.5 }, speed = { 4, 8 }, size = 0.16, rise = -14, long = 2, colors = { "edge" } },
	},
	advanced_mechanical = {
		{ kind = "jet", at = { "Engine1", "Engine2" }, length = 2.8, width = 0.5 },
		{ kind = "arcs", points = { "Arc1", "Arc2", "Arc3", "Arc4", "Arc5" }, width = 0.12 },
	},
	shard = { { kind = "motes", rate = 5, life = { 0.4, 0.8 }, speed = { 0.2, 0.8 }, size = 0.22, rise = -1, long = 0.6, colors = { "edge" } } },
	ember = { like(EMBERS, { at = { "Edge" }, rate = 4 }), like(DARK_SMOKE, { at = { "Edge" }, rate = 3, size = 0.8 }) },

	-- rare
	fire = { like(EMBERS, { rate = 11 }), { kind = "fall", count = 3, fall = 1.8, size = { 0.04, 0.16, 0.6 }, colors = { "edge", "body" }, glow = true } },
	solar = {
		{ kind = "ring", count = 12, from = 1.9, to = 2.9, width = 0.16, rays = true, spin = 6 },
		{ kind = "motes", rate = 7, life = { 1, 2 }, speed = { 0.2, 0.7 }, size = 0.2, rise = -0.6, long = 0.6, colors = { "edge" } },
	},
	crystal_wings = { { kind = "orbit", count = 5, radius = 0.6, speed = 0.4 }, { kind = "motes", rate = 5, life = { 0.4, 0.8 }, speed = { 0.2, 0.8 }, size = 0.26, rise = 0, long = 0.6, colors = { "edge" } } },
	prismatic = { {
		kind = "motes", rate = 14, life = { 0.8, 1.5 }, speed = { 0.4, 1.4 }, size = 0.28, rise = 0.5, long = 0.8,
		colors = { rgb(235, 80, 90), rgb(235, 190, 60), rgb(80, 220, 120), rgb(70, 170, 235), rgb(170, 90, 235) },
	} },
	inferno = { like(EMBERS, { at = { "Edge" }, rate = 9 }), { kind = "pulse", amount = 0.25 } },
	hellfire = { like(EMBERS, { at = { "Edge" }, rate = 9, rise = 7, long = 1.8 }), like(DARK_SMOKE, { at = { "Edge" } }) },

	-- common, of the Frozen, Toxic and Celestial Planet
	frost = { { kind = "motes", rate = 7, life = { 1.2, 2.2 }, speed = { 0.2, 0.8 }, size = 0.24, rise = -1.2, long = 0, colors = { "edge" } } },
	spore = { { kind = "motes", at = { "Edge", "Tip" }, rate = 7, life = { 1.4, 2.4 }, speed = { 0.2, 0.7 }, size = 0.24, rise = 0.5, long = 0, colors = { "edge", "body" } } },
	comet = { { kind = "motes", at = { "Head" }, rate = 8, life = { 0.4, 0.8 }, speed = { 3, 6 }, size = 0.2, rise = 0, long = 2, colors = { "edge", "second" } } },

	-- rare, of these planets
	frozen = { like(DRIPS, { at = { "Drip" }, rate = 6 }), { kind = "orbit", count = 5, radius = 0.6, speed = 0.3 } },
	absolute_zero = {
		{ kind = "motes", smoke = true, at = { "Mist1", "Mist2", "Mist3" }, rate = 9, life = { 1.2, 2 }, speed = { 0.2, 0.6 }, size = 1, rise = -0.8, long = 0, colors = { "edge", "second" } },
		{ kind = "orbit", count = 7, radius = 0.6, speed = -0.35 }, { kind = "pulse", amount = 0.25 },
	},
	venom = { like(DRIPS, { at = { "Drip", "Edge" }, rate = 9 }), like(FUMES, { at = { "Edge" }, rate = 4 }) },
	pandemic = { like(DRIPS, { at = { "Drip" }, rate = 8 }), like(FUMES, { at = { "Edge" }, rate = 7, colors = { "edge", "body" } }), { kind = "pulse", amount = 0.3 } },
	starlight = {
		{ kind = "chart", points = { "Star1", "Star2", "Star3", "Star4", "Star5", "Star6" }, width = 0.1 },
		{ kind = "motes", rate = 6, life = { 0.8, 1.6 }, speed = { 0.1, 0.5 }, size = 0.2, rise = 0, long = 0, colors = { "edge" } },
	},
	supernova = {
		{ kind = "motes", at = { "Core" }, rate = 14, life = { 0.4, 0.9 }, speed = { 3, 7 }, size = 0.24, rise = 0, long = 1.8, colors = { "edge", "second" } },
		{ kind = "orbit", count = 7, radius = 0.65, speed = 0.45 }, { kind = "pulse", amount = 0.25 },
	},

	-- legendary and exclusive
	glacier = {
		{ kind = "ring", count = 11, from = 2, to = 2.8, width = 0.24, rays = true, spin = -4 },
		{ kind = "motes", smoke = true, at = { "Deep" }, rate = 7, life = { 1.2, 2 }, speed = { 0.2, 0.7 }, size = 1.2, rise = -0.9, long = 0, colors = { "edge", "second" } },
		{ kind = "fall", count = 4, fall = 2.2, size = { 0.06, 0.18, 0.7 }, colors = { "edge", "body" }, glow = true },
	},
	ancient_frost = {
		{ kind = "ring", count = 9, from = 2.1, to = 2.35, width = 0.24, spin = -7 },
		like(EMBERS, { at = { "Lamp" }, rate = 7, colors = { "edge" } }),
		{ kind = "motes", at = { "Tip" }, rate = 6, life = { 1.2, 2.2 }, speed = { 0.2, 0.8 }, size = 0.22, rise = -1.2, long = 0, colors = { rgb(96, 160, 204) } },
	},
	blight = {
		{ kind = "fall", count = 6, fall = 1.2, size = { 0.04, 0.3, 0.6 }, colors = { "second", "body" } },
		{ kind = "motes", at = { "Joint", "Edge" }, rate = 10, life = { 1.2, 2.2 }, speed = { 0.2, 0.7 }, size = 0.24, rise = 0.5, long = 0, colors = { "edge" } },
		{ kind = "ground", shape = "cracks", count = 9, radius = 3 },
	},
	ancient_toxic = {
		{ kind = "ring", count = 8, from = 2.1, to = 2.4, width = 0.28, spin = 9 },
		like(FUMES, { at = { "Smoke" }, rate = 9, rise = 2, size = 1.1 }), like(DRIPS, { at = { "Edge" }, rate = 7 }),
	},
	eclipse = {
		like(EMBERS, { rate = 11, rise = 1.5 }), { kind = "fall", count = 5, fall = 1.6, size = { 0.05, 0.22, 0.95 }, colors = { "body", "edge" }, glow = true },
		{ kind = "orbit", count = 7, radius = 0.65, speed = 0.3 },
	},
	ancient_star = {
		{ kind = "orbit", count = 8, radius = 0.65, speed = 0.35 },
		{ kind = "motes", at = { "Star" }, rate = 9, life = { 0.5, 1 }, speed = { 0.5, 1.6 }, size = 0.26, rise = 0, long = 1, colors = { "edge" } },
		{ kind = "ring", count = 12, from = 2.1, to = 2.3, width = 0.16, spin = 5 },
	},
	geode = { { kind = "orbit", count = 7, radius = 0.65, speed = 0.5 }, { kind = "motes", at = { "Glow" }, rate = 6, life = { 0.6, 1.2 }, speed = { 0.3, 1 }, size = 0.26, rise = 0.6, long = 0.8, colors = { "edge" } } },
	ancient_shard = {
		{ kind = "ring", count = 10, from = 2.1, to = 2.35, width = 0.22, spin = -9 },
		{ kind = "motes", at = { "Runes" }, rate = 6, life = { 0.8, 1.4 }, speed = { 0.2, 0.6 }, size = 0.22, rise = 1.2, long = 1, colors = { "edge" } },
	},
	magma = {
		{ kind = "motes", at = { "Edge" }, rate = 8, life = { 0.6, 1 }, speed = { 0, 0.6 }, size = 0.3, rise = -16, long = 1.6, colors = { "edge", "second" } },
		{ kind = "ground", shape = "cracks", count = 9, radius = 3 }, { kind = "pulse", amount = 0.35 },
	},
	ancient_magma = { { kind = "ring", count = 9, from = 2.1, to = 2.4, width = 0.26, spin = 8 }, like(EMBERS, { rate = 9 }), { kind = "pulse", amount = 0.2 } },
	void = {
		{ kind = "motes", smoke = true, at = { "Hem_a", "Hem_b", "Hem_c", "Hem_d", "Hem_e" }, rate = 14, life = { 1, 1.8 }, speed = { 0.3, 1 }, size = 1.2, rise = -0.6, long = 0, colors = { rgb(20, 10, 34), "edge" } },
		{ kind = "orbit", count = 6, radius = 0.6, speed = -0.45 },
	},
	galaxy = {
		{ kind = "orbit", count = 7, radius = 0.7, speed = 0.35 }, { kind = "ground", shape = "spiral", count = 14, radius = 3.2 },
		{ kind = "motes", at = { "Star1", "Star2", "Star3", "Star4", "Star5" }, rate = 9, life = { 0.5, 1 }, speed = { 0, 0.4 }, size = 0.32, rise = 0, long = 0, colors = { "edge" } },
	},
	pathfinder = {
		{ kind = "ring", count = 8, from = 1.9, to = 2.7, width = 0.18, rays = true, spin = 5 },
		{ kind = "motes", rate = 12, life = { 1, 2 }, speed = { 0.2, 0.8 }, size = 0.22, rise = -0.8, long = 0.6, colors = { "edge", "second" } },
	},
	fortune = { -- no pulse: its wheels are light enough
		{ kind = "motes", at = { "Tip", "Tip2", "Tip3" }, rate = 16, life = { 0.6, 1.3 }, speed = { 2, 5 }, size = 0.3, rise = -1.2, long = 0, colors = { "body", "edge" } },
		{ kind = "fall", count = 6, fall = 2.2, size = { 0.08, 0.3, 0.3 }, colors = { "body", "edge" }, glow = true },
		{ kind = "ring", count = 14, from = 2.1, to = 2.9, width = 0.18, rays = true, spin = 12 },
	},
	nebula = {
		{ kind = "motes", smoke = true, at = { "End_a", "End_b", "End_c", "End_d", "End_e", "End_f" }, rate = 9, life = { 1.2, 2 }, speed = { 0.2, 0.7 }, size = 1.3, rise = 0.2, long = 0, colors = { "body", "second" } },
		-- at the ends too: with its one arm bone they would all burn on the heart
		{ kind = "motes", at = { "End_a", "End_b", "End_c", "End_d", "End_e", "End_f" }, rate = 9, life = { 0.6, 1.2 }, speed = { 0.3, 1 }, size = 0.26, rise = 0, long = 0.6, colors = { "edge", "body" } },
	},

	-- mythical
	aurora = {
		{ kind = "motes", at = { "Curtain", "Tip" }, rate = 14, life = { 1.2, 2.2 }, speed = { 0.2, 0.8 }, size = 0.3, rise = 1, long = 1.4, colors = { "edge", rgb(70, 170, 204), rgb(110, 90, 204) } },
		{ kind = "fall", count = 7, fall = 1.2, size = { 0.04, 0.2, 1 }, colors = { "edge", "second" }, glow = true },
		{ kind = "ground", shape = "spiral", count = 14, radius = 3.2 },
		{ kind = "orbit", count = 7, radius = 0.6, speed = 0.3 },
	},
	hydra = {
		like(DRIPS, { at = { "Jaw" }, rate = 11 }), like(FUMES, { at = { "Edge" }, rate = 7 }),
		{ kind = "ground", shape = "cracks", count = 12, radius = 3.4 },
		{ kind = "fall", count = 6, fall = 2, size = { 0.05, 0.26, 0.5 }, colors = { "body", "second" } },
	},
	seraph = {
		{ kind = "ring", count = 16, from = 2.2, to = 3.4, width = 0.18, rays = true, spin = 5 },
		{ kind = "fall", count = 8, fall = 1.4, size = { 0.05, 0.26, 1.05 }, colors = { "body", "second" } },
		{ kind = "ground", shape = "spiral", count = 12, radius = 3 },
		{ kind = "motes", rate = 14, life = { 0.9, 1.8 }, speed = { 0.2, 0.9 }, size = 0.26, rise = 0.8, long = 0.8, colors = { "second", "edge" } },
	},
	phoenix = {
		{ kind = "fall", count = 7, fall = 2.4, size = { 0.05, 0.26, 1.05 }, colors = { "edge", "body", "second" }, glow = true },
		{ kind = "ring", count = 14, from = 2, to = 3.3, width = 0.2, rays = true, spin = 8 },
		{ kind = "ground", shape = "flames", count = 12, radius = 2.7 },
		like(EMBERS, { rate = 14 }),
	},
	diamond = {
		{ kind = "ring", count = 12, from = 2, to = 2.7, width = 0.24, rays = true, spin = -6 },
		{ kind = "orbit", count = 6, radius = 0.6, speed = 0.5 },
		{ kind = "motes", rate = 12, life = { 0.25, 0.5 }, speed = { 0, 0.3 }, size = 0.6, rise = 0, long = 0, colors = { "edge" } },
	},
}

---------------------------------------------------------------- building
type Aura = {
	rig: any, look: any, colors: { [string]: Color3 }, shown: boolean, clock: number,
	hubs: { { weld: Weld, home: CFrame, spin: number, angle: number } },
	falling: { any }, jets: { any }, arcs: { any }, chart: any?, ground: any?, ground_shown: number, pulse: number,
	faded: { [BasePart]: number }, folded: boolean, -- transparency written last; folding in the last step
}

local function colorOf(aura: Aura, which: any): Color3
	return if type(which) == "string" then aura.colors[which] else which
end

local function sequence(aura: Aura, colors: { any }): ColorSequence
	if #colors == 1 then
		return ColorSequence.new(colorOf(aura, colors[1]))
	end
	local keys = {}
	for i, which in colors do
		table.insert(keys, ColorSequenceKeypoint.new((i - 1) / (#colors - 1), colorOf(aura, which)))
	end
	return ColorSequence.new(keys)
end

-- Seen in Studio: a sparkle of the size written above, shrinking from the start, was lost in the dark and inside the
-- wings. So it is bigger, brightest a while after it is born, and drawn before the wings. From 5 on they turn white.
local BIGGER, BRIGHT = 2.2, 3.5
local SMOKE_BIGGER, SMOKE_BRIGHT, SMOKE_CLEAR = 1.3, 1.5, 0.6 -- thicker, that of Nebula hides the legs
local function curve(a: number, at: number, b: number, c: number): NumberSequence
	return NumberSequence.new({ NumberSequenceKeypoint.new(0, a), NumberSequenceKeypoint.new(at, b), NumberSequenceKeypoint.new(1, c) })
end

local function motes(aura: Aura, piece: any, emit: (Instance, { [string]: any }) -> ParticleEmitter)
	local hosts = {}
	for _, name in piece.at or {} do
		for _, point in aura.rig.points[name] or {} do
			table.insert(hosts, point)
		end
	end
	if not hosts[1] then
		for i = 1, 2 do
			for _, bone in WingRig.hosts(aura.rig, i) do
				table.insert(hosts, bone)
			end
		end
	end
	local size = piece.size * aura.rig.scale * (if piece.smoke then SMOKE_BIGGER else BIGGER)
	for _, host in hosts do
		local props: { [string]: any } = {
			Texture = if piece.smoke then SMOKE else SPARKLE, Rate = piece.rate / #hosts, LightEmission = if piece.smoke then 0.3 else 1,
			Lifetime = NumberRange.new(piece.life[1], piece.life[2]), Speed = NumberRange.new(piece.speed[1], piece.speed[2]),
			Acceleration = Vector3.new(0, piece.rise, 0), SpreadAngle = Vector2.new(180, 180), Color = sequence(aura, piece.colors),
			Size = if piece.smoke then NumberSequence.new(size * 0.5, size) else curve(size * 0.5, 0.25, size, 0),
			Transparency = if piece.smoke then curve(1, 0.2, SMOKE_CLEAR, 1) else curve(0, 0.6, 0.1, 1),
			Brightness = if piece.smoke then SMOKE_BRIGHT else BRIGHT, LightInfluence = 0, ZOffset = 1,
		}
		if piece.long > 0 then
			props.Orientation = Enum.ParticleOrientation.VelocityParallel
			props.Squash = NumberSequence.new(piece.long)
		end
		emit(host, props)
	end
end

local function shard(aura: Aura, hub: BasePart, name: string, size: Vector3, at: CFrame, color: Color3): BasePart
	local part = WingLooks.part(aura.rig.model, "WedgePart", name, size, hub.CFrame * at, color, Enum.Material.Neon)
	WingLooks.weld(hub, part)
	return part
end

local function hubAt(aura: Aura, name: string, home: CFrame): (BasePart, Weld)
	local hub = WingLooks.part(aura.rig.model, "Part", name, Vector3.new(0.2, 0.2, 0.2), aura.rig.root.CFrame * home, aura.colors.edge, Enum.Material.SmoothPlastic)
	hub.Transparency = 1
	return hub, WingLooks.weld(aura.rig.root, hub)
end

-- Uneven on purpose: every second shard is shorter, and none is in the way of the head.
local function ring(aura: Aura, piece: any)
	local at = aura.rig.points.Aura
	local home = CFrame.new((if at then at[1].Position else Vector3.new(0, 0.8, 0.6)) + Vector3.new(0, 0, 0.25))
	local hub, hubWeld = hubAt(aura, "RingHub", home)
	local scale = aura.rig.scale
	for i = 1, piece.count do
		local turn = CFrame.Angles(0, 0, rad(360 * i / piece.count))
		local from, to = piece.from * scale, piece.to * scale
		if piece.rays then
			local length = (to - from) * (if i % 2 == 0 then 0.6 else 1)
			-- a wedge is thick at its +Z end, which lies inside
			local out = CFrame.new(0, from + length / 2, 0) * CFrame.Angles(math.pi / 2, 0, 0)
			shard(aura, hub, "RingShard" .. i, Vector3.new(piece.width, 0.06, length), turn * out, aura.colors.edge).Transparency = 0.25
		else
			local length = 2 * math.pi * from / piece.count * (if i % 3 == 0 then 0.35 else 0.7)
			local along = CFrame.new(0, (from + to) / 2, 0) * CFrame.Angles(0, math.pi / 2, 0)
			shard(aura, hub, "RingShard" .. i, Vector3.new(0.06, piece.width, length), turn * along, aura.colors.edge).Transparency = 0.2
		end
	end
	table.insert(aura.hubs, { weld = hubWeld, home = home, spin = rad(piece.spin), angle = 0 })
end

-- The sparkles of the stars; the lines between them come with wearing.
local function chart(aura: Aura, piece: any, emit: (Instance, { [string]: any }) -> ParticleEmitter)
	local stars = {}
	for i, name in piece.points do
		stars[i] = {}
		for side, point in aura.rig.points[name] do
			stars[i][side] = emit(point, {
				Texture = SPARKLE, Rate = 0, LightEmission = 1, Lifetime = NumberRange.new(0.9, 1.2), Speed = NumberRange.new(0, 0.2),
				SpreadAngle = Vector2.new(180, 180), Color = sequence(aura, { "edge" }), Size = curve(0.3 * aura.rig.scale, 0.2, 1.3 * aura.rig.scale, 0),
				Transparency = curve(0, 0.6, 0.1, 1), Brightness = BRIGHT, LightInfluence = 0, ZOffset = 1,
			})
		end
	end
	aura.chart = { stars = stars, lines = {}, lit = 0, clear = 1 }
end

-- What is there on every pair, also on one that is only looked at. emit: makes an emitter that stops under
-- ReducedMotion; orbit(count, radius, color, speed): puts splinters around the wings.
function WingAuras.build(rig: any, mutation: string?, emit: (Instance, { [string]: any }) -> ParticleEmitter, orbit: (number, number, Color3, number) -> ()): Aura
	local body, second = WingLooks.colors(rig.wingType, mutation)
	local aura: Aura = {
		rig = rig, look = WingAuras.LOOKS[rig.wingType] or {}, colors = { body = body, second = second, edge = rig.light }, shown = false, clock = 0,
		hubs = {}, falling = {}, jets = {}, arcs = {}, ground_shown = 0, pulse = 0, faded = {}, folded = false,
	}
	for _, piece in aura.look do
		if piece.kind == "motes" then
			motes(aura, piece, emit)
		elseif piece.kind == "ring" then
			ring(aura, piece)
		elseif piece.kind == "orbit" then
			orbit(piece.count, piece.radius, rig.light, piece.speed)
		elseif piece.kind == "chart" then
			chart(aura, piece, emit)
		elseif piece.kind == "pulse" then
			aura.pulse = piece.amount
		end
	end
	return aura
end

local function beam(aura: Aura, a: Attachment, b: Attachment, width: number, tip: number, color: Color3, clear: number): Beam
	local made = Instance.new("Beam")
	made.Attachment0, made.Attachment1 = a, b
	made.Width0, made.Width1 = width, tip
	made.Color = ColorSequence.new(color)
	made.Transparency = NumberSequence.new(clear, if tip == 0 then 1 else clear)
	made.LightEmission = 0.8
	made.LightInfluence = 0
	made.FaceCamera = true
	made.Segments = if tip == 0 then 4 else 6
	made.Enabled = false
	made.Parent = a
	return made
end

local function jet(aura: Aura, piece: any)
	for _, name in piece.at do
		for i, point in aura.rig.points[name] or {} do
			local tail = Instance.new("Attachment")
			tail.Name = "FlameEnd"
			tail.Position = point.Position
			tail.Parent = point.Parent
			local flames = {
				beam(aura, point, tail, piece.width * aura.rig.scale, 0, aura.colors.edge, 0.35),
				beam(aura, point, tail, piece.width * 0.45 * aura.rig.scale, 0, aura.colors.edge:Lerp(aura.colors.second, 0.4), 0.1),
			}
			table.insert(aura.jets, { point = point, tail = tail, flames = flames, length = piece.length * aura.rig.scale, phase = i * 2.1 })
		end
	end
end

local function arcs(aura: Aura, piece: any)
	for k = 2, #piece.points do
		local from, to = aura.rig.points[piece.points[k - 1]], aura.rig.points[piece.points[k]]
		for i = 1, if from and to then 2 else 0 do
			table.insert(aura.arcs, { beam = beam(aura, from[i], to[i], piece.width, piece.width, aura.colors.edge, 0.15), key = k * 7 + i })
		end
	end
end

local function chartLines(aura: Aura, piece: any)
	for k = 2, #piece.points do
		local from, to = aura.rig.points[piece.points[k - 1]], aura.rig.points[piece.points[k]]
		local pair = {}
		for i = 1, 2 do
			pair[i] = beam(aura, from[i], to[i], piece.width * aura.rig.scale, piece.width * aura.rig.scale, aura.colors.edge, 0.2)
		end
		aura.chart.lines[k - 1] = pair
	end
end

local function falling(aura: Aura, piece: any)
	local size = Vector3.new(piece.size[1], piece.size[2], piece.size[3]) * aura.rig.scale
	for i = 1, piece.count do
		local which = piece.colors[(i - 1) % #piece.colors + 1]
		local neon = piece.glow and which == "edge"
		local part = WingLooks.part(aura.rig.model, "WedgePart", "Falling" .. i, size, aura.rig.root.CFrame, colorOf(aura, which), if neon then Enum.Material.Neon else Enum.Material.SmoothPlastic)
		part.Transparency = 1
		part.Anchored = true -- it stays behind in the world while the player goes on
		table.insert(aura.falling, { part = part, fall = piece.fall, age = -i * 0.6, life = 2.6 + 0.2 * (i % 3), spin = i * 1.7, from = Vector3.zero })
	end
end

-- Writes the transparency only when one could see the change: with twelve players near each other these are many parts.
local function fade(aura: Aura, part: BasePart, clear: number)
	local was = aura.faded[part]
	if was == clear or (was and clear < 1 and math.abs(was - clear) < 0.04) then
		return
	end
	aura.faded[part] = clear
	part.Transparency = clear
end

local GROUND_CLEAR = 0.3
local function ground(aura: Aura, piece: any)
	local hub, hubWeld = hubAt(aura, "GroundHub", CFrame.new(0, -3.4, 0))
	local made = { weld = hubWeld, piece = piece, parts = {} }
	for i = 1, piece.count do
		local turn = 2 * math.pi * i / piece.count
		local at, size
		if piece.shape == "flames" then
			local height = if i % 2 == 0 then 0.9 else 0.55
			size = Vector3.new(0.08, 0.5, height)
			-- upright, its thick end on the floor
			at = CFrame.Angles(0, turn, 0) * CFrame.new(0, height / 2, piece.radius) * CFrame.Angles(math.pi / 2, 0, 0) * CFrame.Angles(0, 0, math.pi / 2)
		elseif piece.shape == "cracks" then
			local length = piece.radius * (if i % 3 == 0 then 0.35 else 0.6)
			size = Vector3.new(0.16, 0.05, length)
			at = CFrame.Angles(0, turn + 0.3 * (i % 2), 0) * CFrame.new(0, 0.03, -piece.radius + length / 2) * CFrame.Angles(0, 0.35 * (i % 3 - 1), 0)
		else -- two arms that wind outward
			local along = math.ceil(i / 2) / math.ceil(piece.count / 2)
			local a = (i % 2) * math.pi + along * 3.4
			size = Vector3.new(0.14, 0.05, 0.5 + 0.6 * along)
			at = CFrame.Angles(0, a, 0) * CFrame.new(0, 0.03, -piece.radius * (0.35 + 0.65 * along)) * CFrame.Angles(0, math.pi / 2 - 0.3, 0)
		end
		local part = shard(aura, hub, "Ground" .. i, size, at, aura.colors.edge)
		part.Transparency = 1
		made.parts[i] = part
	end
	aura.ground = made
end

-- What only a pair that is worn has.
function WingAuras.wear(aura: Aura)
	for _, piece in aura.look do
		if piece.kind == "jet" then
			jet(aura, piece)
		elseif piece.kind == "arcs" then
			arcs(aura, piece)
		elseif piece.kind == "chart" then
			chartLines(aura, piece)
		elseif piece.kind == "fall" then
			falling(aura, piece)
		elseif piece.kind == "ground" then
			ground(aura, piece)
		end
	end
	aura.shown = true
	WingAuras.hide(aura)
end

---------------------------------------------------------------- each frame
-- After the fold for the gun, which put the parts back as they were when it began: a pair that is hidden since then has
-- to be hidden again.
function WingAuras.putBack(aura: Aura)
	table.clear(aura.faded)
	aura.shown = true
end

-- Far away, and under ReducedMotion: nothing moves, and what lives by moving is gone.
function WingAuras.hide(aura: Aura)
	if not aura.shown then
		return
	end
	aura.shown = false
	aura.ground_shown = 0
	table.clear(aura.faded) -- the fold for the gun may have written to the parts meanwhile
	for _, one in aura.falling do
		fade(aura, one.part, 1)
		one.new = true -- the wearer is somewhere else when they show again
	end
	for _, one in aura.jets do
		for _, flame in one.flames do
			flame.Enabled = false
		end
	end
	for _, one in aura.arcs do
		one.beam.Enabled = false
	end
	if aura.chart then
		for _, line in aura.chart.lines do
			line[1].Enabled, line[2].Enabled = false, false
		end
	end
	if aura.ground then
		for _, part in aura.ground.parts do
			fade(aura, part, 1)
		end
	end
end

-- One star after the other; the whole sign stays for a while, goes out and starts again.
local STAR, STAY, FADE, DARK = 0.45, 3, 0.8, 0.8 -- seconds
local function stepChart(aura: Aura, sign: any, there: number)
	local count = #sign.stars
	local t = aura.clock % (count * STAR + STAY + FADE + DARK)
	local lit = if t < count * STAR + STAY + FADE then math.min(math.floor(t / STAR) + 1, count) else 0
	if lit > sign.lit and there > 0.6 then
		for i = sign.lit + 1, lit do
			for _, star in sign.stars[i] do
				star:Emit(2)
			end
		end
	end
	sign.lit = lit
	local clear = 0.2 + 0.8 * math.clamp((t - count * STAR - STAY) / FADE, 0, 1)
	local write = math.abs(clear - sign.clear) > 0.04 or (clear == 0.2 and sign.clear ~= 0.2)
	for k, line in sign.lines do -- line k ends at star k + 1
		local on = lit > k and clear < 0.97 and there > 0.6
		for _, one in line do
			if one.Enabled ~= on then
				one.Enabled = on
			end
			if write then
				one.Transparency = NumberSequence.new(clear)
			end
		end
	end
	if write then
		sign.clear = clear
	end
end

local function chance(k: number): number
	local v = math.sin(k * 78.233) * 43758.5453
	return v - math.floor(v)
end

local function stepFalling(aura: Aura, dt: number, there: number)
	local rig = aura.rig
	for i, one in aura.falling do
		one.age += dt
		if one.age > one.life then
			one.age -= one.life
			one.spin += 2.4
		end
		if one.age < 0 or there <= 0 then
			fade(aura, one.part, 1)
			one.new = true
			continue
		end
		if one.new ~= false or one.age < dt then -- off one of the feathers
			local side = rig.sides[i % 2 + 1]
			local joint = side.joints[math.floor(chance(one.spin + i) * #side.joints) + 1]
			one.from = (rig.root.CFrame * WingRig.place(joint, "now")).Position
			one.new = false
		end
		local t = one.age
		local sway = math.sin(t * 2.6 + one.spin)
		one.part.CFrame = CFrame.new(one.from + Vector3.new(0.7 * sway, -one.fall * t, 0.5 * math.cos(t * 2.1 + one.spin)))
			* CFrame.Angles(0.5 * sway, one.spin + t * 1.2, 0.9 * sway)
		fade(aura, one.part, 1 - math.clamp(math.min(t / 0.25, (one.life - t) / 0.7), 0, 1) * 0.9 * there)
	end
end

-- info: fold 0..1, floor: height of the ground in the world or nil, standing: the player stands or walks on it.
function WingAuras.step(aura: Aura, live: any, dt: number, info: any)
	if info.calm then
		WingAuras.hide(aura)
		return
	end
	local back = not aura.shown -- hidden until now: what lies on the ground was there all the time
	aura.shown = true
	aura.clock += dt
	if info.fold > 0 or aura.folded then -- the fold for the gun writes to the same parts, and puts them back at its end
		table.clear(aura.faded)
	end
	aura.folded = info.fold > 0
	local clock, there = aura.clock, 1 - info.fold
	for _, hub in aura.hubs do
		hub.angle = (hub.angle + hub.spin * dt) % (2 * math.pi)
		hub.weld.C0 = hub.home * CFrame.Angles(0, 0, hub.angle)
	end
	stepFalling(aura, dt, there)
	local air = live.fly + live.glide
	for _, one in aura.jets do
		-- a pilot flame on the ground, more when running, all of it on each stroke
		local power = (0.18 + 0.25 * live.run + 0.6 * live.glide + 0.85 * live.fly) * there
		local length = one.length * math.min(power, 1) * (0.9 + 0.1 * math.sin(clock * 47 + one.phase) + 0.06 * math.sin(clock * 81))
		one.tail.Position = one.point.Position + Vector3.new(0, length, 0)
		for _, flame in one.flames do
			flame.Enabled = there > 0.05
		end
	end
	for _, one in aura.arcs do -- each on and off in moments of its own, stronger in flight
		local beat = math.floor(clock * 11 + one.key)
		one.beam.Enabled = there > 0.6 and chance(beat + one.key) < 0.35 + 0.35 * air
		one.beam.CurveSize0, one.beam.CurveSize1 = chance(beat * 3 + one.key) * 1.6 - 0.8, chance(beat * 5 + one.key) * 1.6 - 0.8
	end
	if aura.chart then
		stepChart(aura, aura.chart, there)
	end
	local on = aura.ground
	if on then
		local want = if info.standing and info.floor then 1 else 0
		aura.ground_shown += (want - aura.ground_shown) * (if back then 1 else 1 - math.exp(-dt / 0.2))
		local shown = aura.ground_shown * there
		if shown > 0.02 and info.floor then
			local root = aura.rig.root.CFrame
			local flames = on.piece.shape == "flames"
			-- level and on the floor, however the body leans
			local place = CFrame.new(info.middle.X, info.floor + (if flames then 0 else 0.02), info.middle.Z)
			on.weld.C0 = root:ToObjectSpace(place * CFrame.Angles(0, clock * (if flames then 0.25 elseif on.piece.shape == "spiral" then 0.4 else 0), 0))
			for i, part in on.parts do
				local flicker = if flames then 0.75 + 0.25 * math.sin(clock * 7 + i * 2.3) else 0.85 + 0.15 * math.sin(clock * 2 + i)
				fade(aura, part, 1 - (1 - GROUND_CLEAR) * flicker * shown)
			end
		else
			for _, part in on.parts do
				fade(aura, part, 1)
			end
		end
	end
	if aura.pulse > 0 then -- strongest on the way down
		local down = math.max(0, -aura.rig.sides[1].slots[1].m.v)
		local c, gain = aura.rig.light, 1 - aura.pulse * (1 - down)
		for _, name in { "light_R", "light_L" } do
			local part = aura.rig.parts[name]
			if part then
				part.Color = Color3.new(c.R * gain, c.G * gain, c.B * gain)
			end
		end
	end
end

return WingAuras
