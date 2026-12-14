-- Shows the Power Core effects. Only for looks, so it runs on each player's own device.
-- It handles every model tagged "Core": on the road, on display, and carried by players.
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local CoreEffects = require(ReplicatedStorage:WaitForChild("Game"):WaitForChild("CoreEffects"))
local TraitLooks = require(ReplicatedStorage.Game:WaitForChild("TraitLooks"))
local EventPieces = require(ReplicatedStorage.Game:WaitForChild("EventPieces"))
local Hatch = require(ReplicatedStorage.Game:WaitForChild("Hatch"))
local random = Random.new()

local function glowingPart(core)
	for _, part in core:GetChildren() do
		if part:IsA("BasePart") and string.match(part.Name, "_Glow$") then
			return part
		end
	end
	return nil
end

local function point(part, frame)
	local attachment = Instance.new("Attachment")
	attachment.Parent = part
	attachment.WorldCFrame = frame
	return attachment
end

local function makeParticles(spec, parents, color)
	local e = Instance.new("ParticleEmitter")
	e.Texture = spec.texture
	e.Color = ColorSequence.new(if spec.color then Color3.fromHex(spec.color) else color)
	e.Rate = spec.rate or 0
	e.Lifetime = NumberRange.new(spec.life[1], spec.life[2])
	e.Speed = NumberRange.new(spec.speed[1], spec.speed[2])
	e.Size = NumberSequence.new(spec.size[1], spec.size[2])
	e.Transparency = NumberSequence.new(spec.clear or 0, 1)
	e.Acceleration = Vector3.new(0, spec.fall or 0, 0)
	e.SpreadAngle = Vector2.new(spec.spread, spec.spread)
	e.Rotation = NumberRange.new(0, 360)
	e.EmissionDirection = if spec.down then Enum.NormalId.Bottom else Enum.NormalId.Top
	e.LightEmission = if spec.dull then 0 else spec.shine or 0.4
	e.LightInfluence = if spec.dull then 1 else 0
	if spec.streak then
		e.Orientation = Enum.ParticleOrientation.VelocityParallel
		e.Rotation = NumberRange.new(0)
		e.Squash = NumberSequence.new(1.5)
	end
	if spec.inward then
		e.Shape = Enum.ParticleEmitterShape.Sphere
		e.ShapeStyle = Enum.ParticleEmitterShapeStyle.Surface
		e.ShapeInOut = Enum.ParticleEmitterShapeInOut.Inward
	end
	e.Parent = parents[spec.at]
	return e
end

local function makeBeam(from, to, width, color, clear)
	local beam = Instance.new("Beam")
	beam.Attachment0, beam.Attachment1 = from, to
	beam.Width0, beam.Width1 = width, width
	beam.Color = ColorSequence.new(color)
	beam.Transparency = clear
	beam.FaceCamera = true
	beam.LightEmission, beam.LightInfluence = 0.5, 0
	beam.Parent = from
	return beam
end

-- Shapes that belong to the effect. They are made on this device only.
local function shape(kind, color, size, glow, clear)
	local part = Instance.new("Part")
	part.Anchored, part.CanCollide, part.CanTouch, part.CanQuery, part.CastShadow = true, false, false, false, false
	part.Color, part.Transparency = Color3.fromHex(color), clear or 0
	part.Material = if glow then Enum.Material.Neon else Enum.Material.SmoothPlastic
	if kind == "Ball" then
		part.Shape = Enum.PartType.Ball
	elseif kind == "Coin" then
		part.Shape = Enum.PartType.Cylinder
	end
	part.Size = if kind == "Coin" then Vector3.new(size * 0.15, size, size) else Vector3.one * size
	return part
end

-- Coins spin, rocks roll over
local function tumble(kind, t, i)
	if kind == "Coin" then
		return CFrame.Angles(0, t * 4, 0)
	elseif kind == "Rock" then
		return CFrame.Angles(i * 1.3 + t * 0.7, i * 2.1, i * 0.8 + t * 0.5)
	end
	return CFrame.identity
end

-- Returns a function that moves everything. at: middle of the core. ground: the road below it.
local function extras(look, height, folder)
	local steps = {}
	if look.orbit then
		local o, parts = look.orbit, {}
		for i = 1, o.n do
			parts[i] = shape(o.shape, o.color, o.size * height * (0.85 + 0.3 * (i * 0.618 % 1)), o.glow, o.clear)
			if o.long then
				parts[i].Size *= Vector3.new(1, 1, o.long)
			end
			parts[i].Parent = folder
		end
		table.insert(steps, function(t, at)
			-- pulse: slowly out, then slams back
			local u = if o.pulse then t / o.pulse % 1 else 1
			local far = if o.pulse then (if u < 0.8 then 0.35 + 0.65 * math.sin(u / 0.8 * math.pi / 2) else 1 - 0.65 * ((u - 0.8) / 0.2) ^ 2) else 1
			for i, part in parts do
				local angle = (t * o.turn + i / o.n) * 2 * math.pi
				local up = height * (o.up + 0.12 * math.sin(t * 1.7 + i * 2))
				part.CFrame = CFrame.new(at) * CFrame.Angles(0, angle, 0) * CFrame.new(o.radius * height * far, if o.long then height * o.up else up, 0) * tumble(o.shape, t, i)
			end
		end)
	end
	if look.spikes then
		local s, parts = look.spikes, {}
		for i = 1, s.n do
			-- Two wedges back to back make a point
			parts[i] = {}
			for half = 1, 2 do
				local wedge = Instance.new("WedgePart")
				wedge.Anchored, wedge.CanCollide, wedge.CanTouch, wedge.CanQuery, wedge.CastShadow = true, false, false, false, false
				wedge.Color, wedge.Material, wedge.Transparency = Color3.fromHex(s.color), Enum.Material.SmoothPlastic, 0.15
				wedge.Parent = folder
				parts[i][half] = wedge
			end
		end
		table.insert(steps, function(t, _, ground)
			local u = t / s.every % 1
			local grown = math.clamp(math.min(u / 0.12, (1 - u) / 0.2), 0, 1)
			for i, part in parts do
				local tall = height * s.height * (0.6 + 0.4 * (i * 0.618 % 1))
				local place = CFrame.new(ground) * CFrame.Angles(0, i / s.n * 2 * math.pi, 0) * CFrame.new(s.radius * height, tall * (grown - 0.55), 0) * CFrame.Angles(0, 0, -0.35)
				for half, wedge in part do
					wedge.Size = Vector3.new(tall * 0.2, tall, tall * 0.13)
					wedge.CFrame = place * CFrame.Angles(0, half * math.pi, 0) * CFrame.new(0, 0, -tall * 0.065)
				end
			end
		end)
	end
	if look.wave then
		local w = look.wave
		local ring = shape("Coin", look.color, 1, true, 1)
		ring.Parent = folder
		table.insert(steps, function(t, _, ground)
			local u = t / w.every % 1
			local wide = math.max(0.1, w.radius * 2 * math.min(u / 0.6, 1))
			ring.Size = Vector3.new(0.12, wide, wide)
			ring.Transparency = if u < 0.6 then 0.55 + 0.45 * u / 0.6 else 1
			ring.CFrame = CFrame.new(ground + Vector3.yAxis * 0.15) * CFrame.Angles(0, 0, math.pi / 2)
		end)
	end
	if look.strike then
		local bolt = shape("Block", "fffbd0", 1, true, 1)
		bolt.Parent = folder
		table.insert(steps, function(t, at)
			bolt.Transparency = if t % look.strike.every < 0.18 then 0 else 1
			bolt.Size = Vector3.new(0.7, 90, 0.7)
			bolt.CFrame = CFrame.new(at + Vector3.yAxis * 45) * CFrame.Angles(0.04, 0, -0.04)
		end)
	end
	if look.shell then
		local ball = shape("Ball", look.shell.color, 1, false, look.shell.clear)
		ball.Parent = folder
		table.insert(steps, function(t, at)
			-- Closes round the core, then bursts
			local u = t / look.shell.every % 1
			local size = if u < 0.85 then 1.15 * math.min(u / 0.2, 1) else 1.15 + (u - 0.85) * 5
			ball.Size = Vector3.one * math.max(0.05, height * size)
			ball.Transparency = if u < 0.85 then look.shell.clear else look.shell.clear + (1 - look.shell.clear) * (u - 0.85) / 0.15
			ball.CFrame = CFrame.new(at)
		end)
	end
	return function(...)
		for _, step in steps do
			step(...)
		end
	end
end

-- The shapes of the biomes and the pieces of the events (cores/build/ makes them)

local CoreModels = ReplicatedStorage:FindFirstChild("CoreModels")
local SHAPE_HEIGHT = 4 -- studs, of every shape before scaling
-- Biome on the road -> its shape. A biome that isn't here keeps the core of the rarity.
local SHAPES = { Forest = "core-forest", Lake = "core-lake", Swamp = "core-swamp", Jungle = "core-jungle", Coral = "core-coral", ["Coral Reef"] = "core-coral" }

local function shapeOf(core, position)
	if core:GetAttribute("Egg") then -- a core without an event: its own look (Eggs.look), or the core of its rarity
		local shape = core:GetAttribute("Shape")
		return CoreModels and shape and CoreModels:FindFirstChild(shape)
	end
	local fixed = core:GetAttribute("Biome") -- cores on display say which shape they show
	if fixed then
		return CoreModels and SHAPES[fixed] and CoreModels:FindFirstChild(SHAPES[fixed])
	end
	local road = workspace:FindFirstChild("Road")
	for biome, name in SHAPES do
		local floor = road and road:FindFirstChild(biome)
		if floor and math.abs(position.Z - floor.Position.Z) <= floor.Size.Z / 2 and math.abs(position.X - floor.Position.X) <= floor.Size.X / 2 then
			return CoreModels and CoreModels:FindFirstChild(name)
		end
	end
	return nil
end

-- Shows the shape of the biome in place of the core, in the colours of its rarity.
-- It becomes a part of the core, so it moves, grows and disappears with it.
local function putShape(core, box, height, carried)
	local source = shapeOf(core, box.Position)
	if not source then
		return
	end
	local colors, old = {}, {}
	for _, part in core:GetChildren() do
		if part:IsA("MeshPart") then
			colors[string.match(part.Name, "_(%a+)$") or ""] = part.Color
			table.insert(old, part)
		end
	end
	local model = source:Clone()
	model:ScaleTo(height / SHAPE_HEIGHT)
	model:PivotTo(box * CFrame.new(0, -height / 2, 0))
	for _, part in model:GetChildren() do
		if part:IsA("MeshPart") then
			local kind = string.match(part.Name, "_(%a+)$")
			part.Color = if kind == "Primary" or kind == "Secondary" or kind == "Glow" then colors[kind] or part.Color else part.Color
			part.Name = "Shape"
			if carried then
				local weld = Instance.new("WeldConstraint")
				weld.Part0, weld.Part1, weld.Parent = old[1], part, part
				part.Massless, part.Anchored = true, false
			end
			part.Parent = core
		end
	end
	model:Destroy()
	for _, part in old do
		part.Transparency = 1
	end
end

local LOWER = 1.4 -- studs: how much lower an event core hangs than a normal one

-- Adds the light, particles and beams to a core. Returns nil while the core is still loading.
local function build(core)
	local look = CoreEffects.Looks[core:GetAttribute("Rarity")]
	local part, trait = glowingPart(core), core:GetAttribute("Trait")
	local event = TraitLooks.get(trait)
	if not look or not part then
		return nil
	end
	local box, size = core:GetBoundingBox()
	local up = Vector3.yAxis * size.Y / 2
	local parents = {
		body = part,
		top = point(part, box + up),
		middle = point(part, box),
		bottom = point(part, box - up),
	}

	local carried = core.Name == "HeldCore"
	local folder, move
	if event then
		folder, move = EventPieces.new(trait, size.Y / SHAPE_HEIGHT)
	end
	if event and not folder then
		for _, other in core:GetChildren() do
			if other:IsA("BasePart") and other ~= part and other.Name ~= "Handle" then
				other.Color = Color3.fromHex(event.body)
			end
		end
	end

	putShape(core, box, size.Y, carried)
	local plain = not event and not CoreEffects.shines(core:GetAttribute("Rarity"))
	if plain then -- an early core without an event does not shine: Neon becomes plastic, same colour
		for _, other in core:GetChildren() do
			if other:IsA("BasePart") and other.Material == Enum.Material.Neon then
				other.Material = Enum.Material.SmoothPlastic
			end
		end
	end
	if core:GetAttribute("Egg") or plain then -- an egg, or an early core on display: no particles, beams or arcs
		look = { range = look.range, particles = {} }
	end

	local light = Instance.new("PointLight")
	light.Color, light.Range, light.Shadows = if folder then Color3.fromHex(event.color) else part.Color, if folder then 9 else look.range, false
	light.Parent = parents.middle

	local state = {
		rarity = core:GetAttribute("Rarity"),
		part = part,
		light = light,
		carried = carried,
		home = core:GetPivot(),
		start = random:NextNumber(0, 60), -- so they don't all move together
		particles = {},
		beams = {},
		arcs = {},
		nextArc = 0,
		trait = if event then trait else nil,
		size = core:GetScale(),
	}
	if folder then
		if carried then
			folder:Destroy() -- only the shape and its light: the player must see where they run
		else
			state.folder, state.piece = folder, move
			-- Closer to the ground, with the front towards home, where players come from
			state.base = CFrame.new(box.Position - up - Vector3.yAxis * LOWER) * CFrame.Angles(0, math.pi, 0)
		end
		event = { particles = {}, color = event.color } -- the piece shows everything, no pillar and no arcs
		look = { range = look.range, particles = {} }
	elseif event and not state.carried then
		state.folder = Instance.new("Folder")
		state.folder.Name = "TraitShapes"
		state.move = extras(event, size.Y, state.folder)
	end
	local specs = table.clone(look.particles)
	for _, spec in if event then event.particles else {} do
		table.insert(specs, spec)
	end
	local glow = if event then Color3.fromHex(event.color) else part.Color
	local beamHeight, beamWidth = event and event.beam or look.beam, look.beamWidth or 2
	local arcs = (look.arcs or 0) + (event and event.arcs or 0)
	for _, spec in specs do
		if spec.at == "arms" then
			for i = 1, 3 do
				local out = CFrame.Angles(0, i / 3 * 2 * math.pi, 0) * CFrame.new(math.max(size.X, size.Z) / 2, 0, 0)
				local parent = { arms = point(part, box * out) }
				table.insert(state.particles, { spec = spec, emitter = makeParticles(spec, parent, part.Color) })
			end
		else
			table.insert(state.particles, { spec = spec, emitter = makeParticles(spec, parents, part.Color) })
		end
	end
	if beamHeight then
		-- A thin bright line inside a soft, wider one
		local top = point(part, box + Vector3.yAxis * beamHeight)
		state.beams = {
			makeBeam(parents.middle, top, beamWidth * 0.3, glow:Lerp(Color3.new(1, 1, 1), 0.4), NumberSequence.new(0.2, 1)),
			makeBeam(parents.middle, top, beamWidth, glow, NumberSequence.new(0.65, 1)),
		}
	end
	for i = 1, arcs do
		local turn = CFrame.Angles(0, i / arcs * 2 * math.pi, 0)
		local top = point(part, (box + up * 0.75) * turn)
		local bottom = point(part, (box - up * 0.75) * turn * CFrame.Angles(0, math.pi, 0)) -- turned round, so both ends bend outwards
		table.insert(state.arcs, makeBeam(top, bottom, 0.2, part.Color, NumberSequence.new(0.1)))
	end
	return state
end

local states = {} -- core -> state, or false until it has loaded

local function add(core)
	if core:IsDescendantOf(workspace) then
		states[core] = states[core] or false
	end
end
CollectionService:GetInstanceAddedSignal("Core"):Connect(add)
CollectionService:GetInstanceRemovedSignal("Core"):Connect(function(core)
	if states[core] and states[core].folder then
		states[core].folder:Destroy()
	end
	states[core] = nil
end)
for _, core in CollectionService:GetTagged("Core") do
	add(core)
end

RunService.Heartbeat:Connect(function()
	local eye, now = workspace.CurrentCamera.CFrame.Position, os.clock()
	for core, state in states do
		if core:GetAttribute("OpenAt") then -- HatchShow moves it now
			if state and state.folder then
				state.folder.Parent = nil
			end
			continue
		end
		if not state then
			state = build(core)
			if not state then
				continue
			end
			states[core] = state
		end

		local t = now + state.start
		local view = CoreEffects.view(state.rarity, (state.part.Position - eye).Magnitude, state.carried)
		local glows = state.trait ~= nil or CoreEffects.NormalGlow
		state.light.Enabled = view.light and glows
		for _, beam in state.beams do
			beam.Enabled = glows and not state.carried and (state.trait ~= nil or view.beam > 0)
		end
		for _, arc in state.arcs do
			arc.Enabled = view.light
		end
		local newTick = state.tick ~= nil and state.tick ~= math.floor(t)
		state.tick = math.floor(t)
		if state.shown ~= view.particles then
			state.shown = view.particles
			for _, p in state.particles do
				p.emitter.Rate = (p.spec.rate or 0) * view.particles
			end
		end
		if now > state.nextArc then
			local color = CoreEffects.color(state.rarity, t)
			if color then
				state.light.Color = color
				for _, beam in state.beams do
					beam.Color = ColorSequence.new(color)
				end
				for _, p in state.particles do
					if p.spec.rainbow then
						p.emitter.Color = ColorSequence.new(color)
					end
				end
			end
			state.nextArc = now + 0.09
			for _, arc in state.arcs do
				arc.CurveSize0, arc.CurveSize1 = random:NextNumber(1.5, 4), random:NextNumber(1.5, 4)
			end
		end
		if state.folder then
			state.folder.Parent = if view.light then workspace.CurrentCamera else nil
		end
		if not view.light then
			continue
		end
		local hatchAt = core:GetAttribute("HatchAt") -- a core on a land shakes before it hatches
		local shake = if hatchAt then Hatch.shake(hatchAt - workspace:GetServerTimeNow(), t) else CFrame.identity
		if state.trait then
			state.light.Brightness = 1.3 * TraitLooks.light(state.trait, t)
			if state.piece then
				-- The core only bobs and turns a little: the movement is in its piece
				core:PivotTo(state.home * CFrame.new(0, 0.12 * math.sin(t * 1.6) - LOWER, 0) * CFrame.Angles(0, t * 0.35, 0) * shake)
				state.piece(t, state.base)
			elseif not state.carried then
				local place, times = state.home * TraitLooks.motion(state.trait, t), TraitLooks.scale(state.trait, t)
				if times ~= 1 or state.times then
					state.times = times
					core:ScaleTo(state.size * times)
				end
				core:PivotTo(place * shake)
				state.move(t, place.Position, state.home.Position - Vector3.yAxis * 2)
			end
		else
			state.light.Brightness = 1.3 * CoreEffects.glow(state.rarity, t)
			if core:GetAttribute("Egg") then -- lies still, and only shakes before it hatches
				if hatchAt and not state.carried then
					core:PivotTo(state.home * shake)
				end
			elseif not state.carried then
				core:PivotTo(state.home * CoreEffects.motion(state.rarity, t) * shake)
			end
		end
		if newTick then
			for _, p in state.particles do
				if p.spec.burst then
					p.emitter:Emit(math.ceil(p.spec.burst * view.particles))
				end
			end
		end
	end
end)
