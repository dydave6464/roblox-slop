-- Shows the Power Core effects. Only for looks, so it runs on each player's own device.
-- It handles every model tagged "Core": on the road, on display, and carried by players.
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local CoreEffects = require(ReplicatedStorage:WaitForChild("Game"):WaitForChild("CoreEffects"))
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

-- Adds the light, particles and beams to a core. Returns nil while the core is still loading.
local function build(core)
	local look = CoreEffects.Looks[core:GetAttribute("Rarity")]
	local part = glowingPart(core)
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

	local light = Instance.new("PointLight")
	light.Color, light.Range, light.Shadows = part.Color, look.range, false
	light.Parent = parents.middle

	local state = {
		rarity = core:GetAttribute("Rarity"),
		part = part,
		light = light,
		carried = core.Name == "HeldCore",
		home = core:GetPivot(),
		start = random:NextNumber(0, 60), -- so they don't all move together
		particles = {},
		beams = {},
		arcs = {},
		nextArc = 0,
	}
	for _, spec in look.particles do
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
	if look.beam then
		-- A thin bright line inside a soft, wider one
		local top = point(part, box + Vector3.yAxis * look.beam)
		state.beams = {
			makeBeam(parents.middle, top, look.beamWidth * 0.3, part.Color:Lerp(Color3.new(1, 1, 1), 0.4), NumberSequence.new(0.2, 1)),
			makeBeam(parents.middle, top, look.beamWidth, part.Color, NumberSequence.new(0.65, 1)),
		}
	end
	for i = 1, look.arcs or 0 do
		local turn = CFrame.Angles(0, i / look.arcs * 2 * math.pi, 0)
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
	states[core] = nil
end)
for _, core in CollectionService:GetTagged("Core") do
	add(core)
end

RunService.Heartbeat:Connect(function()
	local eye, now = workspace.CurrentCamera.CFrame.Position, os.clock()
	for core, state in states do
		if not state then
			state = build(core)
			if not state then
				continue
			end
			states[core] = state
		end

		local t = now + state.start
		local view = CoreEffects.view(state.rarity, (state.part.Position - eye).Magnitude, state.carried)
		state.light.Enabled = view.light
		for _, beam in state.beams do
			beam.Enabled = view.beam > 0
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
		if not view.light then
			continue
		end

		state.light.Brightness = 1.3 * CoreEffects.glow(state.rarity, t)
		if not state.carried then
			core:PivotTo(state.home * CoreEffects.motion(state.rarity, t))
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
