-- Builds and shows wing models. Every client builds the wings of every character
-- from the character attributes WingType, Mutation and Stars (set by server Flight), and in the
-- same way the aura (AuraType) and the earned flight trail (Trail).
--
-- Two kinds of wings. Those with meshes of their own (WingRig) bend with bones as WingMotion says. The others, and
-- these too until their meshes are here, are built from plain parts:
--
-- Geometry (in the model's root frame): the root sits between the shoulder blades,
-- +X is the avatar's right, +Y up, +Z backward (away from the back). Each wing is a
-- fan of blade feathers in the XY plane, swept back a little along +Z, hinged to
-- the root by a Weld named LeftHinge / RightHinge whose C0 is animated.
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local FlightController = require(script.Parent.FlightController)
local WingAuras = require(script.Parent.WingAuras)
local WingLooks = require(script.Parent.WingLooks)
local WingMotion = require(script.Parent.WingMotion)
local WingRig = require(script.Parent.WingRig)
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Catalog = require(Shared:WaitForChild("Catalog"))
local TrailRules = require(Shared:WaitForChild("TrailRules"))
local WorldLight = require(Shared:WaitForChild("WorldLight"))

local WingVisuals = {}

-- Flip to true if the WedgePart blades turn out to taper toward the body instead of the tip.
local WEDGE_FLIP = false

local SPARKLE = "rbxasset://textures/particles/sparkles_main.dds"
local SMOKE = "rbxasset://textures/particles/smoke_main.dds"
local FIRE = "rbxasset://textures/particles/fire_main.dds"

local SPAN_BY_RARITY = { common = 6, rare = 8, legendary = 10, mythical = 13, exclusive = 10 }

---------------------------------------------------------------- helpers
local mkPart, weld = WingLooks.part, WingLooks.weld

local function rgb(r, g, b)
	return Color3.fromRGB(r, g, b)
end

local function emitter(parent: Instance, props: { [string]: any }): ParticleEmitter
	local e = Instance.new("ParticleEmitter")
	for k, v in props do
		(e :: any)[k] = v
	end
	e.Parent = parent
	return e
end

-- Emitters that stop while the player asks for reduced motion.
local calm: { [ParticleEmitter]: boolean } = {}

local function calmEmitter(parent: Instance, props: { [string]: any }): ParticleEmitter
	local e = emitter(parent, props)
	e.Enabled = not GuiService.ReducedMotionEnabled
	calm[e] = true
	e.Destroying:Connect(function()
		calm[e] = nil
	end)
	return e
end

-- Those of wings that are folding away; they stay off until the wings are back.
local muted: { [Instance]: boolean } = setmetatable({}, { __mode = "k" }) :: any

local function updateCalm()
	for e in calm do
		if not muted[e] then
			e.Enabled = not GuiService.ReducedMotionEnabled
		end
	end
end

---------------------------------------------------------------- registry (animation)
type Entry = {
	root: BasePart,
	hinges: { { weld: Weld, base: CFrame, side: number } },
	orbiters: { { weld: Weld, radius: number, speed: number, phase: number, height: number, tilt: number } },
	speed: number,
	tips: { { point: Attachment, rest: Vector3 } }, -- the outer end of each wing, right first; rest: without flapping, from the root
	feathers: { { parts: { BasePart }, rest: CFrame, hinge: number } }, -- right and left in turn; rest: as for the tips
	fold: number, -- 0 spread, 1 swept forward to the hands
	smoothSpeed: number,
	time: number,
	orbit: number, -- time of the splinters, which rest under ReducedMotion
	sourceRoot: BasePart?,
	rig: any?, -- wings with bones: hinges and feathers are empty then
	aura: any?, -- of the wings themselves (WingAuras)
	live: any?, -- what WingMotion knows of them, once they are worn
	worn: Worn?,
	due: boolean?, -- its rig has moved since its orbiters did
}
-- What one sees of somebody who wears wings with bones.
type Worn = {
	character: Model, root: BasePart, humanoid: Humanoid?, own: boolean,
	yaw: number?, rise: number, grounded: boolean, looked: number, falling: number,
	waited: number, turn: number, -- seconds since the last step, which makes up for them; steps so far
	pace: number, whole: boolean, seen: boolean, -- somebody else's: how often it is to move now, and what of it
	wasWhole: boolean, wasSeen: boolean, -- the same in its last step
}

local registry: { [Model]: Entry } = setmetatable({}, { __mode = "k" }) :: any

---------------------------------------------------------------- wing geometry
-- The rays of the "star" style. at: where on the arm a ray starts (0 shoulder, 1 wrist); angle: degrees
-- above the outward axis; length and width in spans. ridge: a neon line where the two halves meet.
-- glow: one thin neon blade in the edge colour instead of two halves.
local STAR_RAYS = {
	{ at = 1, angle = 68, length = 0.5, width = 0.13 },
	{ at = 1, angle = 40, length = 0.72, width = 0.17, ridge = true },
	{ at = 0.98, angle = 12, length = 0.6, width = 0.16, ridge = true },
	{ at = 0.86, angle = -14, length = 0.54, width = 0.15, ridge = true },
	{ at = 0.62, angle = -38, length = 0.5, width = 0.14 },
	{ at = 0.34, angle = -62, length = 0.42, width = 0.12 },
	{ at = 1, angle = 54, length = 0.46, width = 0.05, glow = true },
	{ at = 1, angle = 26, length = 0.5, width = 0.05, glow = true },
	{ at = 0.76, angle = -27, length = 0.46, width = 0.05, glow = true },
}

-- Rays and a star at the wrist. Returns the longest ray.
local function buildStar(model: Model, arm: BasePart, pivot: CFrame, armDir: Vector3, armLen: number, s: number, span: number, thick: number, c1: Color3, c2: Color3, edge: Color3, feathers: { { BasePart } }): BasePart
	local longest = arm
	for i, ray in STAR_RAYS do
		local a = math.rad(ray.angle)
		local dir = Vector3.new(s * math.cos(a), math.sin(a), 0.4).Unit
		local length, width = span * ray.length, span * ray.width
		local mid = pivot * (armDir * armLen * ray.at + dir * length / 2)
		local across = dir:Cross(Vector3.zAxis).Unit * s -- toward the ray below, on both wings
		local cf = CFrame.lookAt(mid, mid + dir, across)
		local flipped = cf * CFrame.Angles(0, 0, math.pi)
		if ray.glow then
			local spike = mkPart(model, "WedgePart", "Spike" .. i, Vector3.new(thick * 0.8, width, length), cf, edge, Enum.Material.Neon)
			weld(arm, spike)
			table.insert(feathers, { spike })
			continue
		end
		-- a wedge is thickest at the start of the ray and runs out at its tip
		local upper = mkPart(model, "WedgePart", "Ray" .. i, Vector3.new(thick * 1.3, width * 0.62, length),
			flipped * CFrame.new(0, width * 0.31, 0), c1, Enum.Material.SmoothPlastic)
		local lower = mkPart(model, "WedgePart", "RayEdge" .. i, Vector3.new(thick, width * 0.38, length * 0.94),
			cf * CFrame.new(0, width * 0.19, length * 0.03), c2, Enum.Material.Metal)
		weld(arm, upper)
		weld(upper, lower)
		local feather = { upper, lower }
		table.insert(feathers, feather)
		if ray.ridge then
			local ridge = mkPart(model, "Part", "Ridge" .. i, Vector3.new(thick * 1.7, thick * 0.35, length * 0.97), cf, edge, Enum.Material.Neon)
			weld(upper, ridge)
			table.insert(feather, ridge)
		end
		if longest == arm or ray.length * span > longest.Size.Z then
			longest = upper
		end
	end
	local wrist = CFrame.new(pivot * (armDir * armLen)) * CFrame.Angles(0, 0, math.pi / 4)
	local size = span * 0.1
	local star = mkPart(model, "Part", "Star", Vector3.new(size, size, thick * 3), wrist, c2, Enum.Material.Metal)
	weld(arm, star)
	weld(star, mkPart(model, "Part", "StarLight", Vector3.new(size * 0.55, size * 0.55, thick * 3.8), wrist, edge, Enum.Material.Neon))
	return longest
end

-- Builds one wing at side s (+1 right, -1 left). Returns the arm part (hinge target), the tip attachment part
-- and the parts of each feather, the feather itself first.
local function buildWing(model: Model, root: BasePart, wingType: string, look: any, side: number, span: number, mut: any): (BasePart, BasePart, { { BasePart } })
	local s = side
	local sideName = if s > 0 then "Right" else "Left"
	local thick = math.max(0.08, span * 0.02)

	local c1, c2, edge = WingLooks.colors(wingType, mut)

	local pivot = CFrame.new(s * 0.55, 0.5, 0.25)

	-- Arm: a thin, tapered strut running up and out from the shoulder.
	local armDir = Vector3.new(s * math.cos(math.rad(40)), math.sin(math.rad(40)), 0.45).Unit
	local armLen = span * 0.45
	local armPart = mkPart(model, "Part", sideName .. "Arm", Vector3.new(thick * 1.6, thick * 1.6, armLen),
		pivot * CFrame.lookAt(armDir * armLen / 2, armDir * armLen), c2, if look.style == "crystal" then Enum.Material.Metal else look.mat)
	-- hinge anchor: a tiny part exactly at the pivot so the whole wing rotates around the shoulder
	local anchor = mkPart(model, "Part", sideName .. "Anchor", Vector3.new(0.3, 0.3, 0.3), pivot, c2, Enum.Material.Metal)
	anchor.Transparency = 1
	weld(anchor, armPart)

	local hinge = Instance.new("Weld")
	hinge.Name = sideName .. "Hinge"
	hinge.Part0 = root
	hinge.Part1 = anchor
	hinge.C0 = pivot
	hinge.Parent = anchor

	-- Neon spine along the arm.
	local spine = mkPart(model, "Part", sideName .. "Spine", Vector3.new(0.07, 0.07, armLen * 0.98),
		armPart.CFrame, edge, Enum.Material.Neon)
	weld(armPart, spine)

	local feathers = {}
	if look.style == "star" then
		return armPart, buildStar(model, armPart, pivot, armDir, armLen, s, span, thick, c1, c2, edge, feathers), feathers
	end

	local n: number = look.feathers
	local tipPart = armPart
	for i = 1, n do
		local t = i / n
		-- feather starts along the arm; directions fan from "up and out" (first) to "down and back" (last)
		local startOffset = armDir * (armLen * (1 - 0.82 * (i - 1) / math.max(n - 1, 1)))
		local psi = math.rad(38 - 100 * (i - 1) / math.max(n - 1, 1)) -- angle above the outward axis
		local dir = Vector3.new(s * math.cos(psi), math.sin(psi), 0.55).Unit
		local length = span * (0.3 + 0.4 * math.sin(math.pi * (0.15 + 0.7 * t))) * (1 - 0.15 * t)
		local width = math.max(0.35, span * 0.075) * (if look.style == "plate" then 1.2 else 1)
		local startPos = pivot * startOffset
		local mid = startPos + pivot:VectorToWorldSpace(dir) * length / 2
		local worldDir = pivot:VectorToWorldSpace(dir)
		local up = worldDir:Cross(Vector3.zAxis)
		if up.Magnitude < 1e-3 then
			up = Vector3.yAxis
		end
		local cf = CFrame.lookAt(mid, mid + worldDir, up.Unit)
		local shade = c1:Lerp(c2, 0.35 * t)

		local body: BasePart
		local feather = {}
		if look.style == "plate" then
			-- thin plate with a pointed wedge tip
			local plateLen = length * 0.72
			body = mkPart(model, "Part", "Plate" .. i, Vector3.new(thick, width, plateLen),
				cf * CFrame.new(0, 0, length / 2 - plateLen / 2), shade, look.mat)
			local tipLen = length - plateLen
			local tip = mkPart(model, "WedgePart", "Tip" .. i, Vector3.new(thick, width, tipLen),
				cf * CFrame.new(0, 0, -length / 2 + tipLen / 2) * (if WEDGE_FLIP then CFrame.Angles(0, math.pi, 0) else CFrame.identity), shade, look.mat)
			weld(body, tip)
			feather[2] = tip
			if i == 1 then
				tipPart = tip
			end
		else
			local mat = look.mat
			body = mkPart(model, "WedgePart", "Feather" .. i, Vector3.new(thick, width * 1.4, length),
				cf * (if WEDGE_FLIP then CFrame.Angles(0, math.pi, 0) else CFrame.identity), shade, mat)
			if look.style == "crystal" then
				body.Transparency = 0.25
				body.Reflectance = 0.05
			end
		end
		weld(armPart, body)
		-- the feather's CFrame is in the same frame as armPart's, so welding preserves it

		-- neon vein down the middle of the feather
		local vein = mkPart(model, "Part", "Vein" .. i, Vector3.new(thick * 1.2, 0.05, length * 0.96), cf, edge, Enum.Material.Neon)
		weld(body, vein)
		feather[1] = body
		table.insert(feather, vein)
		table.insert(feathers, feather)
		if i == 1 and tipPart == armPart then
			tipPart = body
		end
	end
	return armPart, tipPart, feathers
end

---------------------------------------------------------------- effects
local function addTrail(parent: BasePart, color0: Color3, color1: Color3, span: number, name: string)
	local a0 = Instance.new("Attachment")
	a0.Name = name .. "A"
	a0.Position = Vector3.new(0, span * 0.1, 0)
	a0.Parent = parent
	local a1 = Instance.new("Attachment")
	a1.Name = name .. "B"
	a1.Position = Vector3.new(0, -span * 0.1, 0)
	a1.Parent = parent
	local trail = Instance.new("Trail")
	trail.Attachment0 = a0
	trail.Attachment1 = a1
	trail.Lifetime = 0.55
	trail.LightEmission = 1
	trail.Color = ColorSequence.new(color0, color1)
	trail.Transparency = NumberSequence.new(0.1, 1)
	trail.WidthScale = NumberSequence.new(1, 0.2)
	trail.Parent = parent
end

local function orbitPlace(o: any, time: number): CFrame
	local a = time * o.speed + o.phase
	local pos = Vector3.new(math.cos(a) * o.radius, o.height + math.sin(a * 1.3) * 0.4 + 0.8, math.sin(a) * o.radius * 0.5 + 1.2)
	return CFrame.new(pos) * CFrame.Angles(a, a * 0.5, o.tilt)
end

local function addOrbiters(model: Model, root: BasePart, entry: Entry, count: number, radius: number, color: Color3, speedBase: number, floaty: boolean)
	for i = 1, count do
		-- a splinter, not a ball
		local star = mkPart(model, "WedgePart", "Orbiter" .. i, Vector3.new(0.07, 0.16, 0.8), root.CFrame, color, Enum.Material.Neon)
		local w = Instance.new("Weld")
		w.Part0 = root
		w.Part1 = star
		w.Parent = star
		local orbiter = {
			weld = w,
			radius = radius * (0.7 + 0.5 * ((i * 37) % 10) / 10),
			speed = speedBase * (if i % 2 == 0 then 1 else -0.8) * (0.8 + 0.1 * (i % 4)),
			phase = (i / count) * math.pi * 2,
			height = if floaty then ((i * 53) % 10 - 5) * 0.25 else 0,
			tilt = ((i * 29) % 10) / 10 * 1.2 - 0.6,
		}
		w.C0 = orbitPlace(orbiter, 0) -- where it stays in a still picture
		table.insert(entry.orbiters, orbiter)
	end
end

-- Particles on an arm: a part, or the bones of a wing, which share them.
local function onArm(arm: any, props: { [string]: any })
	if type(arm) ~= "table" then
		emitter(arm, props)
		return
	end
	for _, bone in arm do
		local own = table.clone(props)
		own.Rate = props.Rate / #arm
		emitter(bone, own)
	end
end

local function applyExtras(model: Model, root: BasePart, entry: Entry, look: any, span: number, arms: { any }, mutation: string)
	local extras = if entry.rig then {} else look.extra or {} -- those with bones have an aura of their own
	for _, ex in extras do
		if ex == "blueTrail" then
			for i, arm in arms do
				addTrail(arm, Color3.fromRGB(80, 190, 255), Color3.fromRGB(30, 60, 255), span, "BlueTrail" .. i)
			end
		elseif ex == "auroraTrail" then
			for i, arm in arms do
				addTrail(arm, Color3.fromRGB(70, 255, 160), Color3.fromRGB(110, 60, 230), span, "AuroraTrail" .. i)
			end
		elseif ex == "acidTrail" then
			for i, arm in arms do
				addTrail(arm, Color3.fromRGB(190, 235, 40), Color3.fromRGB(110, 30, 180), span, "AcidTrail" .. i)
			end
		elseif ex == "cometTrail" then
			for i, arm in arms do
				addTrail(arm, Color3.fromRGB(255, 220, 130), Color3.fromRGB(90, 90, 230), span, "CometTrail" .. i)
			end
		elseif ex == "fireTrail" then
			for i, arm in arms do
				addTrail(arm, Color3.fromRGB(255, 220, 80), Color3.fromRGB(255, 60, 10), span, "FireTrail" .. i)
				emitter(arm, {
					Texture = FIRE, Rate = 18, Lifetime = NumberRange.new(0.4, 0.8), Speed = NumberRange.new(1, 3),
					Size = NumberSequence.new(span * 0.18, 0), LightEmission = 1,
					Color = ColorSequence.new(Color3.fromRGB(255, 200, 60), Color3.fromRGB(255, 50, 0)),
					Transparency = NumberSequence.new(0.2, 1), SpreadAngle = Vector2.new(25, 25),
				})
			end
		elseif ex == "rainbow" then
			for _, arm in arms do
				emitter(arm, {
					Texture = SPARKLE, Rate = 30, Lifetime = NumberRange.new(0.8, 1.4), Speed = NumberRange.new(0.5, 2),
					Size = NumberSequence.new(span * 0.12, 0), LightEmission = 1,
					Color = ColorSequence.new({
						ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 80, 80)),
						ColorSequenceKeypoint.new(0.2, Color3.fromRGB(255, 220, 60)),
						ColorSequenceKeypoint.new(0.4, Color3.fromRGB(80, 255, 120)),
						ColorSequenceKeypoint.new(0.6, Color3.fromRGB(70, 200, 255)),
						ColorSequenceKeypoint.new(0.8, Color3.fromRGB(140, 90, 255)),
						ColorSequenceKeypoint.new(1, Color3.fromRGB(255, 90, 220)),
					}),
					Transparency = NumberSequence.new(0, 1), SpreadAngle = Vector2.new(180, 180),
				})
			end
		elseif ex == "embers" then
			for _, arm in arms do
				emitter(arm, {
					Texture = SPARKLE, Rate = 14, Lifetime = NumberRange.new(1, 2), Speed = NumberRange.new(1, 4),
					Size = NumberSequence.new(span * 0.07, 0), LightEmission = 1, Acceleration = Vector3.new(0, 3, 0),
					Color = ColorSequence.new(Color3.fromRGB(255, 170, 60), Color3.fromRGB(255, 60, 10)),
					Transparency = NumberSequence.new(0, 1), SpreadAngle = Vector2.new(60, 60),
				})
			end
		elseif ex == "sparkles" then
			for _, arm in arms do
				emitter(arm, {
					Texture = SPARKLE, Rate = 16, Lifetime = NumberRange.new(0.8, 1.5), Speed = NumberRange.new(0.5, 2),
					Size = NumberSequence.new(span * 0.1, 0), LightEmission = 1,
					Color = ColorSequence.new(Color3.fromRGB(80, 230, 255), Color3.fromRGB(255, 100, 210)),
					Transparency = NumberSequence.new(0, 1), SpreadAngle = Vector2.new(180, 180),
				})
			end
		elseif ex == "starlight" then
			for _, arm in arms do
				calmEmitter(arm, {
					Texture = SPARKLE, Rate = 14, Lifetime = NumberRange.new(0.7, 1.4), Speed = NumberRange.new(0.5, 2.5),
					Size = NumberSequence.new(span * 0.09, 0), LightEmission = 1,
					Color = ColorSequence.new(Color3.fromRGB(255, 255, 255), Color3.fromRGB(255, 205, 90)),
					Transparency = NumberSequence.new(0, 1), SpreadAngle = Vector2.new(180, 180),
				})
			end
		elseif ex == "stars" then
			addOrbiters(model, root, entry, 7, span * 0.7, Color3.fromRGB(90, 120, 215), 0.35, true)
		end
	end

	-- mutations
	if mutation == "shiny" then
		local light = Instance.new("PointLight")
		light.Color = Color3.fromRGB(255, 215, 120)
		light.Brightness = 0.6
		light.Range = 8 + span * 0.6
		light.Parent = root
		for _, arm in arms do
			onArm(arm, {
				Texture = SPARKLE, Rate = 6, Lifetime = NumberRange.new(0.6, 1.2), Speed = NumberRange.new(0, 1),
				Size = NumberSequence.new(span * 0.08, 0), LightEmission = 1,
				Color = ColorSequence.new(Color3.fromRGB(255, 205, 90)), Transparency = NumberSequence.new(0, 1),
				SpreadAngle = Vector2.new(180, 180),
			})
		end
	elseif mutation == "charged" then
		for _, arm in arms do
			onArm(arm, {
				-- short electric streaks; many large ones on one spot add up to white
				Texture = SPARKLE, Rate = 40, Lifetime = NumberRange.new(0.2, 0.45), Speed = NumberRange.new(5, 11),
				Size = NumberSequence.new(span * 0.17, 0), Orientation = Enum.ParticleOrientation.VelocityParallel, Squash = NumberSequence.new(1.6),
				LightEmission = 0.7, Color = ColorSequence.new(Color3.fromRGB(110, 185, 255), Color3.fromRGB(45, 90, 255)),
				Transparency = NumberSequence.new(0, 1), SpreadAngle = Vector2.new(180, 180),
			})
		end
		local light = Instance.new("PointLight")
		light.Color = Color3.fromRGB(90, 160, 255)
		light.Brightness = 0.6
		light.Range = 8 + span * 0.6
		light.Parent = root
	elseif mutation == "celestial" then
		addOrbiters(model, root, entry, 6, span * 0.9, Color3.fromRGB(215, 150, 50), 1.4, false)
	elseif mutation == "corrupted" then
		for _, arm in arms do
			onArm(arm, {
				Texture = SMOKE, Rate = 12, Lifetime = NumberRange.new(1, 1.8), Speed = NumberRange.new(1, 3),
				Size = NumberSequence.new(span * 0.2, span * 0.4), LightEmission = 0,
				Color = ColorSequence.new(Color3.fromRGB(25, 10, 35)), Transparency = NumberSequence.new(0.4, 1),
				Acceleration = Vector3.new(0, 1.5, 0), SpreadAngle = Vector2.new(40, 40),
			})
		end
		local light = Instance.new("PointLight")
		light.Color = Color3.fromRGB(170, 60, 255)
		light.Brightness = 0.6 -- as the other mutations: beside a stronger one white sleeves burn out
		light.Range = 10 + span * 0.7
		light.Parent = root
	end
end

---------------------------------------------------------------- wings with bones
local SHOWN = 0.45 -- how far folded a pair is that is only looked at (0 as wide as it is, 1 as on the ground)

local function buildRigged(model: Model, root: BasePart, entry: Entry, wingType: string, look: any, mut: string, scale: number)
	local rig = WingRig.build(model, root, wingType, mut, scale)
	entry.rig = rig
	WingRig.still(rig, SHOWN)
	local middle, size = WingRig.box(rig) -- for pictures (WingPicture); a copy of the model keeps them
	model:SetAttribute("SeenAt", middle)
	model:SetAttribute("SeenSize", size)
	for i, tip in rig.points.Tip do
		entry.tips[i] = { point = tip, rest = Vector3.zero }
	end
	local span = WingRig.span(wingType) * scale
	applyExtras(model, root, entry, look, span, { WingRig.hosts(rig, 1), WingRig.hosts(rig, 2) }, mut)
	entry.aura = WingAuras.build(rig, mut, calmEmitter, function(count, radius, color, speed)
		addOrbiters(model, root, entry, count, span * radius, color, speed, true)
	end)
end

---------------------------------------------------------------- public: build / attach
function WingVisuals.build(wingType: string, mutation: string?, stars: number?): Model
	local look = WingLooks.of(wingType)
	local def = Catalog.wings[wingType]
	local rarity = if def then def.rarity else "common"
	local starCount = math.clamp(stars or 0, 0, 3)
	local span = (look.span or SPAN_BY_RARITY[rarity] or 6) * (1 + 0.05 * starCount)
	local mut = mutation or "normal"

	local model = Instance.new("Model")
	model.Name = "Wings"
	local root = Instance.new("Part")
	root.Name = "WingRoot"
	root.Size = Vector3.new(0.4, 0.4, 0.2)
	root.Transparency = 1
	root.CFrame = CFrame.new()
	root.Anchored = false
	root.CanCollide = false
	root.CanQuery = false
	root.CanTouch = false
	root.Massless = true
	root.CastShadow = false
	root.Parent = model
	model.PrimaryPart = root

	local entry: Entry = {
		root = root, hinges = {}, orbiters = {}, tips = {}, feathers = {}, fold = 0, speed = 0, smoothSpeed = 0, time = math.random() * 10, orbit = 0,
	}
	registry[model] = entry
	model.Destroying:Connect(function()
		registry[model] = nil
	end)
	if WingRig.ready(wingType) then
		local ok, err = pcall(buildRigged, model, root, entry, wingType, look, mut, 1 + 0.05 * starCount)
		if ok then
			return model
		end
		-- nobody is left without wings: away with what there is of them, and on with the plain ones
		warn(`Wings {wingType} could not be built: {err}`)
		for _, holder in { model, root } :: { Instance } do
			for _, child in holder:GetChildren() do
				if child ~= root then
					child:Destroy()
				end
			end
		end
		entry.rig, entry.aura, entry.tips, entry.orbiters = nil, nil, {}, {}
	end
	WingRig.ask(wingType) -- for the next time; who wears them gets them as soon as they are here

	local arms, sides = {}, {}
	for _, side in { 1, -1 } do
		local arm, tip, feathers = buildWing(model, root, wingType, look, side, span, mut)
		table.insert(arms, arm)
		table.insert(sides, feathers)
		local point = Instance.new("Attachment")
		point.Name = "WingTip"
		point.Position = Vector3.new(0, 0, -tip.Size.Z / 2) -- its parts point along -Z
		point.Parent = tip
		table.insert(entry.tips, { point = point, rest = tip.CFrame * point.Position }) -- the root is still at the origin
	end
	for i = 1, #sides[1] do
		for hinge, feathers in sides do
			table.insert(entry.feathers, { parts = feathers[i], rest = feathers[i][1].CFrame, hinge = hinge })
		end
	end
	-- trails and emitters sit on the arms, which is where the wing tip travels
	applyExtras(model, root, entry, look, span, arms, mut)

	for _, side in { 1, -1 } do
		local name = if side > 0 then "RightHinge" else "LeftHinge"
		local anchor = model:FindFirstChild(if side > 0 then "RightAnchor" else "LeftAnchor") :: BasePart
		local hinge = anchor:FindFirstChild(name) :: Weld
		table.insert(entry.hinges, { weld = hinge, base = hinge.C0, side = side })
	end
	return model
end

local function torsoOf(character: Model): (BasePart?, boolean)
	local upper = character:FindFirstChild("UpperTorso")
	if upper and upper:IsA("BasePart") then
		return upper, true
	end
	local torso = character:FindFirstChild("Torso")
	if torso and torso:IsA("BasePart") then
		return torso, false
	end
	return nil, false
end

-- What each character wears, by model name ("Wings", "Aura", "FlightTrail"). A model can stream out
-- apart from its character; it is then no longer a child, but still has to be destroyed.
local wearing: { [Model]: { [string]: Model } } = {}

local function takeOff(character: Model, name: string)
	local worn = wearing[character]
	if worn and worn[name] then
		worn[name]:Destroy()
		worn[name] = nil
		if next(worn) == nil then
			wearing[character] = nil
		end
	end
	for _, child in character:GetChildren() do
		if child:IsA("Model") and child.Name == name then
			child:Destroy()
		end
	end
end

local function putOn(character: Model, model: Model)
	local worn = wearing[character] or {}
	wearing[character] = worn
	worn[model.Name] = model
	model.Parent = character
end

-- The player's saved graphics level, 1 to 10, or 0 for automatic.
local function savedQuality(): number
	local ok, level = pcall(function()
		return (UserSettings() :: any).GameSettings.SavedQualityLevel.Value
	end)
	return if ok and type(level) == "number" then level else 0
end

-- Fewer particles on touch and low graphics, most of all on the others, who may be many. Models that
-- are only looked at (the shop, the inventory) are not worn and keep theirs.
local OWN_SHARE, OTHERS_SHARE = 0.6, 0.25
local thinned: { [ParticleEmitter]: { full: number, share: number } } = {} -- every worn emitter

local function isLight(): boolean
	return TrailRules.isLight(UserInputService.TouchEnabled, savedQuality())
end

local function thin(model: Model, character: Model)
	local light = isLight()
	local share = if character == Players.LocalPlayer.Character then OWN_SHARE else OTHERS_SHARE
	for _, d in model:GetDescendants() do
		if d:IsA("ParticleEmitter") then
			local full = d.Rate
			thinned[d] = { full = full, share = share }
			d.Destroying:Connect(function()
				thinned[d] = nil
			end)
			d.Rate = if light then full * share else full
		end
	end
end

function WingVisuals.detach(character: Model)
	takeOff(character, "Wings")
end

---------------------------------------------------------------- folding (guardian fights)
-- fold(character, true) sweeps the worn wings forward while their feathers leave one after the other;
-- then the model is out of the world until fold(character, false) brings everything back in reverse. The
-- state belongs to the character, not to a model: wings that are rebuilt or put on meanwhile take it over.
type Fold = {
	alpha: number, -- 0 spread, 1 gone
	goal: number,
	speed: number, -- alpha per second
	fade: boolean, -- ReducedMotion: only fades
	model: Model?,
	was: { [Instance]: any }?, -- its transparencies and switches while they are changed
	parked: boolean, -- out of the world
}
local folds: { [Model]: Fold } = {}

local FOLD_FADE = 0.2 -- seconds, under ReducedMotion
local FOLD_SWEEP, FOLD_DROP = math.rad(100), math.rad(35) -- forward, and down to the hands
local FOLD_STAGGER = 0.55 / 23 -- from one feather to the next, as the pieces of a gun follow each other (GunVisuals)
local FOLD_ARMS = 0.7 -- when what is left of the wings starts to fade
local FOLD_BONES = 0.4 -- the same for wings with bones, whose feathers cannot leave one by one

local function hingeTurn(side: number, fold: number, flap: number): CFrame
	if fold == 0 then
		return CFrame.Angles(0, 0, side * flap)
	end
	return CFrame.Angles(0, side * FOLD_SWEEP * fold, 0) * CFrame.Angles(0, 0, side * (flap * (1 - fold) - FOLD_DROP * fold))
end

local function sweepAt(alpha: number): number
	return alpha * alpha * (3 - 2 * alpha)
end

local function wornWings(character: Model): Model?
	local worn = wearing[character]
	return worn and worn.Wings
end

-- Where each feather leaves the wings, or comes back to them, in the world.
local function featherPlaces(character: Model): { CFrame }
	local model = wornWings(character)
	local entry = model and registry[model]
	local mount = entry and entry.root:FindFirstChild("WingMount")
	local torso = torsoOf(character)
	local places = {}
	if entry and mount and torso then
		local root = torso.CFrame * (mount :: Weld).C0
		if entry.rig then
			for i, at in WingRig.feathers(entry.rig) do
				places[i] = root * at
			end
			return places
		end
		for i, feather in entry.feathers do
			local hinge = entry.hinges[feather.hinge]
			local turn = hingeTurn(hinge.side, sweepAt((i - 1) * FOLD_STAGGER), 0)
			places[i] = root * hinge.base * turn * hinge.base:Inverse() * feather.rest
		end
	end
	return places
end

-- Brings the wings back as they were before the fold.
local function showWings(model: Model, state: Fold)
	for d, value in state.was or {} do
		if d:IsA("BasePart") then
			(d :: BasePart).Transparency = value
		else
			muted[d] = nil
			;(d :: any).Enabled = if calm[d :: any] then not GuiService.ReducedMotionEnabled else value
		end
	end
	state.was = nil
	local entry = registry[model]
	if entry then
		entry.fold = 0
		if entry.aura then
			WingAuras.putBack(entry.aura)
		end
	end
end

local function unpark(character: Model, model: Model, state: Fold)
	if state.parked then
		state.parked = false
		local mount = model.PrimaryPart and model.PrimaryPart:FindFirstChild("WingMount")
		local torso = torsoOf(character)
		if mount and torso then
			model:PivotTo(torso.CFrame * (mount :: Weld).C0)
		end
		model.Parent = character
	end
end

-- Gives the worn wings the look of this moment.
local function applyFold(character: Model, state: Fold)
	local model = wornWings(character)
	if model ~= state.model then
		state.model, state.was, state.parked = model, nil, false
	end
	local entry = model and registry[model]
	if model and entry then
		if state.alpha >= 1 then
			state.parked = true
			model.Parent = nil
			return
		end
		unpark(character, model, state)
		if state.alpha <= 0 and state.goal == 0 then
			showWings(model, state)
		else
			local was = state.was
			if not was then
				was = {} :: { [Instance]: any }
				state.was = was
				for _, d in model:GetDescendants() do
					if d:IsA("BasePart") then
						was[d] = d.Transparency
					elseif d:IsA("ParticleEmitter") or d:IsA("PointLight") or d:IsA("Trail") then
						was[d] = (d :: any).Enabled ~= false
						muted[d] = true
						;(d :: any).Enabled = false
					end
				end
			end
			entry.fold = if state.fade then 0 else sweepAt(state.alpha)
			local from = if entry.rig then FOLD_BONES else FOLD_ARMS
			local rest = if state.fade then 1 - state.alpha else 1 - math.clamp((state.alpha - from) / (1 - from), 0, 1)
			for d, value in was do
				if d:IsA("BasePart") then
					(d :: BasePart).Transparency = 1 - (1 - value) * rest
				end
			end
			if not state.fade then
				for i, feather in entry.feathers do
					if state.alpha > (i - 1) * FOLD_STAGGER then
						for _, part in feather.parts do
							part.Transparency = 1
						end
					end
				end
			end
		end
	end
	if state.alpha <= 0 and state.goal == 0 then
		folds[character] = nil
	end
end

-- Answers where the feathers leave (or come back), right and left in turn: {} without wings.
function WingVisuals.fold(character: Model, on: boolean, seconds: number): { CFrame }
	local state = folds[character]
	if not state then
		if not on then
			return featherPlaces(character)
		end
		state = { alpha = 0, goal = 1, speed = 0, fade = false, parked = false }
		folds[character] = state
	end
	state.goal = if on then 1 else 0
	state.fade = GuiService.ReducedMotionEnabled
	if seconds > 0 then
		-- what is left of the way takes the whole time, as the pieces of the gun do
		state.speed = math.abs(state.goal - state.alpha) / (if state.fade then FOLD_FADE else seconds)
	else
		state.alpha = state.goal
	end
	local places = featherPlaces(character)
	applyFold(character, state)
	return places
end

local function stepFold(dt: number)
	for character, state in folds do
		if not character.Parent then
			-- gone for now: as it was, so that nothing is lost if the same one comes back
			local model = wornWings(character)
			if model and model == state.model then
				unpark(character, model, state)
				showWings(model, state)
			end
			folds[character] = nil
		elseif state.alpha ~= state.goal then
			local change = dt * state.speed
			state.alpha = if state.goal > state.alpha then math.min(state.goal, state.alpha + change) else math.max(state.goal, state.alpha - change)
			applyFold(character, state)
		end
	end
end

-- The fight is over: whoever hid the wings shows them again. If that went wrong, they still come back.
local FOLD_LATE = 1
local function unfoldLate(character: Model)
	task.delay(FOLD_LATE, function()
		local state = folds[character]
		if state and state.goal == 1 and character:GetAttribute("Fighting") == nil then
			WingVisuals.fold(character, false, 0.7)
		end
	end)
end

function WingVisuals.attach(character: Model, model: Model)
	WingVisuals.detach(character)
	local torso = torsoOf(character)
	local root = model.PrimaryPart
	if not torso or not root then
		model:Destroy()
		return
	end
	local offset = CFrame.new(0, 0.25, torso.Size.Z / 2 + 0.1)
	model:PivotTo(torso.CFrame * offset)
	local w = Instance.new("Weld")
	w.Name = "WingMount"
	w.Part0 = torso
	w.Part1 = root
	w.C0 = offset
	w.Parent = root
	local entry = registry[model]
	if entry and entry.aura then
		WingAuras.wear(entry.aura)
	end
	thin(model, character)
	putOn(character, model)
	if folds[character] then
		applyFold(character, folds[character])
	end
	if entry then
		local hrp = character:FindFirstChild("HumanoidRootPart")
		entry.sourceRoot = if hrp and hrp:IsA("BasePart") then hrp else nil
		if entry.rig then
			entry.live = WingMotion.new(entry.rig.kind, entry.rig.seed)
			entry.worn = {
				character = character, root = entry.sourceRoot or torso, humanoid = character:FindFirstChildOfClass("Humanoid"),
				own = character == Players.LocalPlayer.Character, rise = 0, grounded = true, looked = 0, falling = 0, waited = math.random() * 0.1, turn = 0, -- not all in the same frame
				pace = 0, whole = true, seen = true, wasWhole = false, wasSeen = false,
			}
		end
	end
end

---------------------------------------------------------------- floating (meditation)
-- float(character, true) lets the worn wings leave the back, hover beside the character and turn slowly
-- (angle from the server clock, so every client sees the same turn). float(character, false) eases them back.
-- The wings are rebuilt when the equipped wing changes, so this works on the weld each frame instead of on one model.
local FLOAT_GAP = 1.5 -- studs between the character's middle and the nearest wing tip
local FLOAT_HEIGHT = 1.5
local FLOAT_TURN = 0.6 -- radians per second
local FLOAT_EASE = 2.5 -- alpha per second
local floating: { [Model]: { target: number, alpha: number, wings: Instance?, side: number? } } = {}

function WingVisuals.float(character: Model, on: boolean)
	local entry = floating[character]
	if entry then
		entry.target = if on then 1 else 0
	elseif on then
		floating[character] = { target = 1, alpha = 0 }
	end
end

local function stepFloat(dt: number)
	for character, entry in floating do
		if not character.Parent then
			floating[character] = nil
			continue
		end
		local goal = entry.target
		if entry.alpha < goal then
			entry.alpha = math.min(goal, entry.alpha + dt * FLOAT_EASE)
		elseif entry.alpha > goal then
			entry.alpha = math.max(goal, entry.alpha - dt * FLOAT_EASE)
		end
		local wings = character:FindFirstChild("Wings")
		local rootPart = wings and wings:IsA("Model") and wings.PrimaryPart
		local mount = rootPart and rootPart:FindFirstChild("WingMount")
		local torso = torsoOf(character)
		if mount and mount:IsA("Weld") and torso then
			local home = CFrame.new(0, 0.25, torso.Size.Z / 2 + 0.1)
			-- wrap the clock first: CFrame angles are single precision, too coarse for a raw timestamp
			local angle = (workspace:GetServerTimeNow() % (2 * math.pi / FLOAT_TURN)) * FLOAT_TURN
			-- half the span out, so no wing size turns through the body
			if entry.wings ~= wings then
				-- measured once per model, so flapping does not shake the position
				entry.wings = wings
				local built = registry[wings :: Model]
				-- not from the box for wings with bones: that is the pair spread wide, with blades that fell off it
				local half = if built and built.rig then WingRig.reach(built.rig) else (wings :: Model):GetExtentsSize().X / 2
				entry.side = half + FLOAT_GAP
			end
			local away = CFrame.new(entry.side :: number, FLOAT_HEIGHT, 0) * CFrame.Angles(0, angle, 0)
			local t = entry.alpha * entry.alpha * (3 - 2 * entry.alpha)
			mount.C0 = home:Lerp(away, t)
		end
		if entry.alpha == 0 and entry.target == 0 then
			floating[character] = nil
		end
	end
end

---------------------------------------------------------------- auras
-- One look per aura type: particles (kept to low rates) and a modest point light around the
-- torso and the wings. rate is per emitter; the torso and the wing anchor each get one.
-- orient "stretch" turns the particles into short streaks (arcs); gravity pulls drips down.
type AuraLook = {
	colors: { Color3 },
	texture: string,
	rate: number,
	speed: NumberRange,
	life: NumberRange,
	size: number,
	glow: number, -- LightEmission; 0 keeps dark particles dark
	gravity: number, -- studs/s^2 downwards (negative rises)
	spread: number,
	stretch: boolean?,
	lightColor: Color3,
	lightBrightness: number,
	ring: Color3?, -- a ring of splinters around the waist; it and the particles stop under ReducedMotion
}

local AURA_LOOKS: { [string]: AuraLook } = {
	ember_aura = { colors = { rgb(255, 110, 20), rgb(255, 180, 60) }, texture = SPARKLE, rate = 15, speed = NumberRange.new(2, 4), life = NumberRange.new(0.8, 1.4), size = 0.7, glow = 1, gravity = -3, spread = 70, lightColor = rgb(255, 140, 50), lightBrightness = 0.9 },
	frost_aura = { colors = { rgb(150, 210, 255), rgb(225, 245, 255) }, texture = SPARKLE, rate = 10, speed = NumberRange.new(0.3, 1), life = NumberRange.new(1.5, 2.5), size = 0.6, glow = 0.5, gravity = 1.2, spread = 180, lightColor = rgb(170, 220, 255), lightBrightness = 0.7 },
	storm_aura = { colors = { rgb(255, 225, 40), rgb(255, 250, 170) }, texture = SPARKLE, rate = 16, speed = NumberRange.new(7, 11), life = NumberRange.new(0.2, 0.35), size = 1.7, glow = 1, gravity = 0, spread = 180, stretch = true, lightColor = rgb(255, 235, 90), lightBrightness = 0.9 },
	venom_aura = { colors = { rgb(60, 220, 30), rgb(150, 255, 70) }, texture = SPARKLE, rate = 10, speed = NumberRange.new(0.5, 1), life = NumberRange.new(0.8, 1.2), size = 0.65, glow = 0.4, gravity = 10, spread = 25, stretch = true, lightColor = rgb(100, 240, 60), lightBrightness = 0.9 },
	solar_aura = { colors = { rgb(255, 190, 30), rgb(255, 235, 140) }, texture = SPARKLE, rate = 12, speed = NumberRange.new(1.5, 2.5), life = NumberRange.new(0.8, 1.2), size = 2, glow = 1, gravity = 0, spread = 180, stretch = true, lightColor = rgb(255, 205, 80), lightBrightness = 1 },
	void_aura = { colors = { rgb(100, 20, 190), rgb(170, 60, 255) }, texture = SMOKE, rate = 14, speed = NumberRange.new(0.3, 1), life = NumberRange.new(1.5, 2.5), size = 1.5, glow = 0.3, gravity = -0.5, spread = 180, lightColor = rgb(130, 60, 220), lightBrightness = 0.8 },
	galaxy_aura = { colors = { rgb(255, 70, 190), rgb(70, 130, 255), rgb(60, 255, 200), rgb(255, 210, 70) }, texture = SPARKLE, rate = 16, speed = NumberRange.new(1, 2.5), life = NumberRange.new(1, 2), size = 0.6, glow = 0.6, gravity = 0, spread = 180, lightColor = rgb(170, 150, 255), lightBrightness = 0.9 },
	whisper_aura = { colors = { rgb(150, 70, 215), rgb(70, 45, 170) }, texture = SMOKE, rate = 7, speed = NumberRange.new(0.4, 1.2), life = NumberRange.new(1.6, 2.6), size = 1.7, glow = 0.55, gravity = -0.8, spread = 180, lightColor = rgb(165, 90, 255), lightBrightness = 0.7, ring = rgb(105, 40, 190) },
}

-- A broken ring of thin splinters around the waist, turning slowly. turn: degrees around the ring;
-- length, width and lift (above or below the ring's plane) in studs. The gaps are uneven on purpose.
local RING_RADIUS = 3
local RING_TILT = CFrame.Angles(math.rad(20), 0, math.rad(-14))
local RING_SPEED = 0.35 -- radians per second
local RING_SHARDS = {
	{ turn = 0, length = 2, width = 0.2, lift = 0 },
	{ turn = 34, length = 1.3, width = 0.14, lift = 0.22 },
	{ turn = 58, length = 0.7, width = 0.1, lift = -0.12 },
	{ turn = 112, length = 1.7, width = 0.18, lift = -0.1 },
	{ turn = 140, length = 0.9, width = 0.12, lift = 0.2 },
	{ turn = 196, length = 2.2, width = 0.2, lift = 0.08 },
	{ turn = 233, length = 1.1, width = 0.12, lift = -0.2 },
	{ turn = 258, length = 0.6, width = 0.1, lift = 0.12 },
	{ turn = 307, length = 1.5, width = 0.16, lift = -0.06 },
}
local rings: { [Model]: Weld } = {}

local function auraRing(model: Model, root: BasePart, color: Color3)
	local hub = mkPart(model, "Part", "RingHub", Vector3.new(0.2, 0.2, 0.2), root.CFrame * RING_TILT, color, Enum.Material.SmoothPlastic)
	hub.Transparency = 1
	local turning = weld(root, hub)
	for i, shard in RING_SHARDS do
		local at = hub.CFrame * CFrame.Angles(0, math.rad(shard.turn), 0) * CFrame.new(RING_RADIUS, shard.lift, 0)
		local splinter = mkPart(model, "WedgePart", "RingShard" .. i, Vector3.new(0.06, shard.width, shard.length), at, color, Enum.Material.Neon)
		splinter.Transparency = 0.1
		weld(hub, splinter)
	end
	rings[model] = turning
	model.Destroying:Connect(function()
		rings[model] = nil
	end)
end

local ringAngle = 0
local function stepRings(dt: number)
	if GuiService.ReducedMotionEnabled then
		return
	end
	ringAngle = (ringAngle + dt * RING_SPEED) % (2 * math.pi)
	local turned = RING_TILT * CFrame.Angles(0, ringAngle, 0)
	for _, turning in rings do
		turning.C0 = turned
	end
end

local function colorSequenceOf(colors: { Color3 }): ColorSequence
	if #colors == 1 then
		return ColorSequence.new(colors[1])
	end
	local keys = {}
	for i, c in colors do
		table.insert(keys, ColorSequenceKeypoint.new((i - 1) / (#colors - 1), c))
	end
	return ColorSequence.new(keys)
end

local function auraEmitter(parent: Instance, look: AuraLook)
	local e = (if look.ring then calmEmitter else emitter)(parent, {
		Color = colorSequenceOf(look.colors),
		Texture = look.texture,
		LightEmission = look.glow,
		Rate = look.rate,
		Lifetime = look.life,
		Speed = look.speed,
		SpreadAngle = Vector2.new(look.spread, look.spread),
		Acceleration = Vector3.new(0, -look.gravity, 0),
		Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, look.size), NumberSequenceKeypoint.new(1, 0) }),
		Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.1), NumberSequenceKeypoint.new(1, 1) }),
		Rotation = NumberRange.new(0, 360),
		ZOffset = 0.5,
	})
	if look.stretch then
		e.Orientation = Enum.ParticleOrientation.VelocityParallel
		e.Squash = NumberSequence.new(1.2) -- thin, long streaks (arcs and drips)
		e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, look.size), NumberSequenceKeypoint.new(1, look.size * 0.3) })
		e.Rotation = NumberRange.new(0, 0)
	end
end

-- Builds the aura of one type: an unparented Model whose PrimaryPart is a small invisible part
-- at the torso, with a second invisible part behind it for the wings. All parts are massless,
-- non-colliding and welded (not anchored).
function WingVisuals.buildAura(auraType: string): Model
	local look = AURA_LOOKS[auraType]
	if not look then
		error("unknown aura type " .. tostring(auraType))
	end
	local model = Instance.new("Model")
	model.Name = "Aura"
	local root = mkPart(model, "Part", "AuraRoot", Vector3.new(4.5, 5, 3), CFrame.new(), look.colors[1], Enum.Material.SmoothPlastic)
	root.Transparency = 1
	model.PrimaryPart = root
	local wings = mkPart(model, "Part", "AuraWings", Vector3.new(8, 5, 1), CFrame.new(0, 0.3, 1.6), look.colors[1], Enum.Material.SmoothPlastic)
	wings.Transparency = 1
	weld(root, wings)
	auraEmitter(root, look)
	auraEmitter(wings, look)
	local l = Instance.new("PointLight")
	l.Color = look.lightColor
	l.Brightness = WorldLight.of(look.lightBrightness)
	l.Range = 10
	l.Shadows = false
	l.Parent = root
	if look.ring then
		auraRing(model, root, look.ring)
	end
	return model
end

-- Shows the aura on a character (auraType nil or unknown removes it).
function WingVisuals.attachAura(character: Model, auraType: string?)
	takeOff(character, "Aura")
	if type(auraType) ~= "string" or not AURA_LOOKS[auraType] then
		return
	end
	local torso = torsoOf(character)
	if not torso then
		return -- the torso streams in later: ChildAdded in track() retries
	end
	local model = WingVisuals.buildAura(auraType)
	local root = model.PrimaryPart
	if not root then
		model:Destroy()
		return
	end
	model:PivotTo(torso.CFrame)
	local w = Instance.new("Weld")
	w.Name = "AuraMount"
	w.Part0 = torso
	w.Part1 = root
	w.C0 = CFrame.new()
	w.Parent = root
	thin(model, character)
	putOn(character, model)
end

---------------------------------------------------------------- flight trails
-- An earned trail: ribbons and sparks behind a flying player, for everybody to see. Whether it
-- shows is decided on each client from how fast the character moves (TrailRules). A long fall is
-- as fast; only for the own character is it known that this is no flight.
-- A name twice would silently hide the first drawing (tests/trail_sources.spec.luau).
local TRAILS = {
	stardust = {
		ribbon = { rgb(255, 210, 130), rgb(190, 105, 235), rgb(100, 45, 230) },
		sparks = { rgb(255, 214, 130), rgb(190, 120, 230), rgb(110, 70, 230) },
	},
	aurora = {
		ribbon = { rgb(70, 255, 150), rgb(40, 190, 220), rgb(110, 70, 235) },
		sparks = { rgb(120, 255, 180), rgb(60, 200, 220), rgb(120, 90, 230) },
	},
	spores = {
		ribbon = { rgb(205, 240, 60), rgb(90, 205, 50), rgb(125, 45, 205) },
		sparks = { rgb(215, 245, 110), rgb(130, 215, 70), rgb(140, 80, 210) },
	},
	starfall = {
		ribbon = { rgb(255, 225, 130), rgb(255, 150, 60), rgb(70, 90, 235) },
		sparks = { rgb(255, 235, 170), rgb(255, 180, 90), rgb(110, 130, 235) },
	},
	-- gifts of the collection book
	skyglow = {
		ribbon = { rgb(190, 240, 255), rgb(80, 190, 255), rgb(40, 90, 230) },
		sparks = { rgb(220, 245, 255), rgb(120, 205, 255), rgb(60, 120, 240) },
	},
	prism = {
		ribbon = { rgb(255, 120, 160), rgb(255, 210, 90), rgb(90, 230, 160), rgb(90, 150, 255) },
		sparks = { rgb(255, 150, 190), rgb(255, 225, 130), rgb(140, 200, 255) },
	},
	-- of the first and the fifth ascension (shared Ascension)
	comet = {
		ribbon = { rgb(255, 255, 255), rgb(140, 225, 255), rgb(20, 120, 190) },
		sparks = { rgb(255, 255, 255), rgb(255, 235, 170), rgb(120, 210, 255) },
	},
	halo = {
		ribbon = { rgb(255, 250, 220), rgb(255, 205, 70), rgb(215, 110, 20) },
		sparks = { rgb(255, 255, 240), rgb(255, 225, 120), rgb(255, 170, 50) },
	},
}

type TrailEntry = { root: BasePart, ribbons: { Trail }, sparks: { ParticleEmitter }, state: any, last: Vector3?, source: BasePart?, own: boolean, shown: boolean, character: Model? }
local trails: { [Model]: TrailEntry } = {}

local RIBBON_WIDTH = 0.2 -- studs at the wing tip; it runs out to nothing
local NO_WINGS_AT = 1.1 -- studs beside the back, for a character whose wings are not there

-- Builds the trail, unparented and switched off: one invisible part at the back, and on it for each
-- wing a ribbon and its sparks, which stepTrails keeps at the tip of the wing.
function WingVisuals.buildTrail(trailType: string): Model
	local look = TRAILS[trailType]
	if not look then
		error("unknown trail type " .. tostring(trailType))
	end
	local amount = TrailRules.amount(UserInputService.TouchEnabled, savedQuality())
	local model = Instance.new("Model")
	model.Name = "FlightTrail"
	local root = mkPart(model, "Part", "TrailRoot", Vector3.new(2, 1, 0.4), CFrame.new(), look.sparks[1], Enum.Material.SmoothPlastic)
	root.Transparency = 1
	model.PrimaryPart = root

	local ribbons, sparks = {}, {}
	for i = 1, 2 do
		local ends = {}
		for k = 1, 2 do
			local a = Instance.new("Attachment")
			a.Name = "Ribbon" .. i
			a.Parent = root
			ends[k] = a
		end
		local trail = Instance.new("Trail")
		trail.Name = "Ribbon" .. i
		trail.Attachment0, trail.Attachment1 = ends[1], ends[2]
		trail.Lifetime = amount.lifetime
		trail.MinLength = amount.minLength
		trail.FaceCamera = true
		trail.LightEmission = 1
		trail.LightInfluence = 0
		trail.Color = colorSequenceOf(look.ribbon)
		trail.Transparency = NumberSequence.new(0.2, 1)
		trail.WidthScale = NumberSequence.new(1, 0)
		trail.Enabled = false
		trail.Parent = root
		table.insert(ribbons, trail)
		table.insert(sparks, emitter(ends[1], {
			Name = "Sparks", Texture = SPARKLE, Rate = amount.sparks / 2, Lifetime = NumberRange.new(0.6, 1.4), Speed = NumberRange.new(0.3, 1.5),
			Size = NumberSequence.new(0.34, 0), LightEmission = 0.8, LightInfluence = 0, Color = colorSequenceOf(look.sparks),
			Transparency = NumberSequence.new(0, 1), SpreadAngle = Vector2.new(180, 180), Rotation = NumberRange.new(0, 360), Enabled = false,
		}))
	end

	trails[model] = { root = root, ribbons = ribbons, sparks = sparks, state = TrailRules.new(), own = false, shown = false }
	model.Destroying:Connect(function()
		trails[model] = nil
	end)
	return model
end

-- Moves the start of each ribbon to the tip of its wing. It follows only part of the flapping: a wing
-- beats by several studs, four times a second, which would draw a zigzag instead of a calm line.
local FLAP_SHARE = 0.08
local BONES_SHARE = 0.35 -- wings with bones beat slower, and their tips are far from where they rest
local function placeRibbons(entry: TrailEntry)
	local worn = entry.character and wearing[entry.character]
	local wings = worn and worn.Wings and worn.Wings.Parent and registry[worn.Wings] -- not while they are folded away
	for i, ribbon in entry.ribbons do
		local tip = wings and wings.tips[i]
		local rig = wings and wings.rig
		if tip and rig then
			local rest = WingRig.wide(rig, i)
			local place = entry.root.CFrame:PointToObjectSpace(wings.root.CFrame * rest:Lerp(WingRig.tip(rig, i), BONES_SHARE))
			local half = Vector3.new(0, RIBBON_WIDTH / 2, 0)
			;(ribbon.Attachment0 :: Attachment).Position = place + half
			;(ribbon.Attachment1 :: Attachment).Position = place - half
			continue
		end
		local at = if tip
			then entry.root.CFrame:PointToObjectSpace((wings.root.CFrame * tip.rest):Lerp((tip.point.Parent :: BasePart).CFrame * tip.point.Position, FLAP_SHARE))
			else Vector3.new((3 - i * 2) * NO_WINGS_AT, 0, 0)
		local half = Vector3.new(0, RIBBON_WIDTH / 2, 0)
		;(ribbon.Attachment0 :: Attachment).Position = at + half
		;(ribbon.Attachment1 :: Attachment).Position = at - half
	end
end

-- The colours of a trail for a window: { ribbon, sparks }, each from its first colour to its last. Nil for one that
-- this version cannot draw.
function WingVisuals.trailLook(trailType: string): { ribbon: { Color3 }, sparks: { Color3 } }?
	return TRAILS[trailType]
end

-- Gives a character its trail (trailType nil or unknown removes it).
function WingVisuals.attachTrail(character: Model, trailType: string?)
	takeOff(character, "FlightTrail")
	local torso = torsoOf(character)
	if not trailType or not TRAILS[trailType] or not torso then
		return -- a torso that streams in later: ChildAdded in track() retries
	end
	local model = WingVisuals.buildTrail(trailType)
	local root = model.PrimaryPart :: BasePart
	local offset = CFrame.new(0, -0.6, torso.Size.Z / 2 + 0.5)
	model:PivotTo(torso.CFrame * offset)
	local w = Instance.new("Weld")
	w.Name = "TrailMount"
	w.Part0 = torso
	w.Part1 = root
	w.C0 = offset
	w.Parent = root
	putOn(character, model)
	trails[model].source = torso
	trails[model].character = character
	placeRibbons(trails[model])
	trails[model].own = character == Players.LocalPlayer.Character
end

local function stepTrails(dt: number)
	local still = GuiService.ReducedMotionEnabled
	for _, entry in trails do
		local source = entry.source
		if not source then
			continue
		end
		local here = source.Position
		local far = entry.last ~= nil and TrailRules.jumped((here - entry.last).Magnitude, dt)
		entry.last = here
		if far then
			entry.state = TrailRules.new()
			for _, ribbon in entry.ribbons do
				ribbon:Clear()
			end
		end
		local speed = if entry.own and not FlightController.isFlying() then 0 else source.AssemblyLinearVelocity.Magnitude
		local shown = TrailRules.step(entry.state, speed, dt, still)
		if shown then
			placeRibbons(entry)
		end
		if shown ~= entry.shown then
			entry.shown = shown
			for _, sparks in entry.sparks do
				sparks.Enabled = shown
			end
			for _, ribbon in entry.ribbons do
				ribbon.Enabled = shown
			end
		end
	end
end

-- The graphics level or the touch screen changed: the rates of everything worn and the length
-- of the ribbons follow at once.
local light = false -- isLight(), which asks the engine for the settings: not in every frame
local function updateRates()
	light = isLight()
	for e, rate in thinned do
		e.Rate = if light then rate.full * rate.share else rate.full
	end
	local amount = TrailRules.amount(UserInputService.TouchEnabled, savedQuality())
	for _, entry in trails do
		for _, e in entry.sparks do
			e.Rate = amount.sparks / 2
		end
		for _, ribbon in entry.ribbons do
			ribbon.Lifetime, ribbon.MinLength = amount.lifetime, amount.minLength
		end
	end
end

---------------------------------------------------------------- animation loop
local function step(dt: number)
	local still = GuiService.ReducedMotionEnabled
	for model, entry in registry do
		local src = entry.sourceRoot
		if src then
			if src.Parent then
				entry.speed = src.AssemblyLinearVelocity.Magnitude
			else
				entry.sourceRoot = nil
			end
		end
		entry.smoothSpeed += (entry.speed - entry.smoothSpeed) * math.min(1, dt * 6)
		local fast = math.clamp(entry.smoothSpeed / 70, 0, 1)
		local freq = 1.1 + 3.2 * fast
		local amp = math.rad(10 + 20 * fast)
		entry.time += dt
		local flap = math.sin(entry.time * freq * math.pi * 2) * amp
		for _, h in entry.hinges do
			h.weld.C0 = h.base * hingeTurn(h.side, entry.fold, flap)
		end
		if not still then
			entry.orbit += dt
			if not entry.worn or entry.worn.own or entry.due then -- what circles somebody else moves with their wings
				for _, o in entry.orbiters do
					o.weld.C0 = orbitPlace(o, entry.orbit)
				end
			end
		end
		entry.due = false
	end
end

---------------------------------------------------------------- wings with bones, each frame
-- One's own pair moves in every frame, and so do up to CROWD others as far as NEAR. Where there are more, those who are
-- CLOSE move 30 times a second, and the rest as far as MIDDLE 15 times, their feathers in every second of these. Further
-- away only the arms move, 10 times; very far, or out of the picture, in a slow beat. On touch and low graphics never
-- more than the arms, and at most 20 times.
local CLOSE, NEAR, MIDDLE, FAR = 40, 70, 120, 250 -- studs from the camera
local CROWD = 4
local ASIDE = 0.2 -- cosine of the widest angle from the middle of the picture: every screen shows less
local LATE = 1.5 -- times its pace that a pair waits at most, however many others do
local crowd = 0 -- others that were NEAR and in view in the last frame
local LOOK = 0.15 -- seconds between two looks for the ground under somebody else
local REACH = 4.6 -- studs from the middle of a body to the ground it stands on, with some slack
local FALLING = -80 -- studs/s^2: nothing but a fall loses height as fast
local FAST = 30 -- studs/s; nobody walks that fast in the air

local seeing = RaycastParams.new()
seeing.FilterType = Enum.RaycastFilterType.Exclude

local input = { speed = 0, rise = 0, turning = 0, grounded = true, flying = false, meditating = false, busy = false, calm = false, fold = 0 }

-- What the wearer does, as far as this client can see it.
local function readWearer(entry: Entry, worn: Worn, dt: number)
	local root, character = worn.root, worn.character
	local velocity = root.AssemblyLinearVelocity
	local rise = velocity.Y
	input.speed = math.sqrt(velocity.X * velocity.X + velocity.Z * velocity.Z)
	input.rise = rise
	local look = root.CFrame.LookVector
	local yaw = if math.abs(look.X) + math.abs(look.Z) > 0.05 then math.atan2(-look.X, -look.Z) else worn.yaw or 0
	local turned = yaw - (worn.yaw or yaw)
	worn.yaw = yaw
	input.turning = ((turned + math.pi) % (2 * math.pi) - math.pi) / dt
	if worn.own then
		input.flying = FlightController.isFlying()
		local humanoid = worn.humanoid
		input.grounded = not input.flying and (humanoid == nil or humanoid.FloorMaterial ~= Enum.Material.Air)
	else
		-- flight itself is not told to other clients: in the air and not falling is flying
		worn.looked -= dt
		if worn.looked <= 0 then
			worn.looked = LOOK
			seeing.FilterDescendantsInstances = { character }
			worn.grounded = workspace:Raycast(root.Position, Vector3.new(0, -REACH, 0), seeing) ~= nil
		end
		worn.falling = if (rise - worn.rise) / dt < FALLING then 0.2 else math.max(worn.falling - dt, 0)
		worn.rise = rise
		input.grounded = worn.grounded and input.speed < FAST
		input.flying = not input.grounded and (input.speed >= FAST or (worn.falling == 0 and rise > -40))
	end
	input.meditating = character:GetAttribute("Meditating") == true
	input.busy = character:GetAttribute("Fighting") ~= nil
	input.calm = GuiService.ReducedMotionEnabled
	input.fold = entry.fold
	if input.meditating then
		input.grounded, input.flying, input.speed = true, false, 0
	end
end

-- The next goal of the player, for wings with a compass; nil: none.
local goal: Vector3? = nil
function WingVisuals.pointTo(place: Vector3?)
	goal = place
end

-- Where the ground is under somebody who stands on it.
local function floorOf(worn: Worn): number?
	local root, humanoid = worn.root, worn.humanoid
	if not humanoid then
		return nil
	end
	local legs = if humanoid.RigType == Enum.HumanoidRigType.R6 then 2 else humanoid.HipHeight
	return root.Position.Y - root.Size.Y / 2 - legs
end

local around = { calm = false, fold = 0, standing = false, floor = nil :: number?, middle = Vector3.zero }

-- Seconds between two steps of somebody else's wings, and whether all of their bones move.
local function paceOf(away: number, seen: boolean, light: boolean): (number, boolean)
	if away > MIDDLE or not seen then
		return if away > FAR or not seen then 0.2 else 0.1, false -- WingMotion takes at most 0.1 at once: they beat half as fast
	elseif light then
		return if away > CLOSE then 1 / 12 else 1 / 20, false
	elseif away <= NEAR and crowd <= CROWD then
		return 0, true
	end
	return if away > CLOSE then 1 / 15 else 1 / 30, true
end

local function move(entry: Entry, worn: Worn)
	local live, whole = entry.live, worn.whole
	entry.due = true
	worn.turn += 1
	readWearer(entry, worn, worn.waited)
	WingMotion.advance(live, worn.waited, input)
	if worn.own then
		entry.rig.compass = if goal then goal - worn.root.Position else nil
	end
	-- all of the feathers at once when they were left out until now: they are where they were then
	WingRig.step(entry.rig, live, whole and (worn.pace < 1 / 20 or not worn.wasWhole or worn.turn % 2 == 0), worn.waited)
	if whole then
		around.calm, around.fold, around.middle = input.calm, entry.fold, worn.root.Position
		around.standing = input.grounded and not input.meditating and input.speed < 24
		around.floor = floorOf(worn)
		WingAuras.step(entry.aura, live, worn.waited, around)
	else
		WingAuras.hide(entry.aura)
	end
	worn.waited, worn.wasWhole, worn.wasSeen = 0, whole, worn.seen
end

local function laterFirst(a: Entry, b: Entry): boolean
	local x, y = a.worn :: Worn, b.worn :: Worn
	return x.waited / x.pace > y.waited / y.pace
end

local waiting: { Entry } = {} -- those whose turn it is, filled anew in every frame

local function stepRigs(dt: number)
	if dt <= 0 then
		return
	end
	local camera = workspace.CurrentCamera
	local view = if camera then camera.CFrame else CFrame.identity
	local near, load = 0, 0
	table.clear(waiting)
	for model, entry in registry do
		local worn = entry.worn
		if not entry.live or not worn or not model.Parent or not worn.root.Parent then
			continue
		end
		worn.waited += dt
		if not worn.own then
			local to = worn.root.Position - view.Position
			local away = to.Magnitude
			worn.seen = away <= CLOSE or to:Dot(view.LookVector) > ASIDE * away
			near += if worn.seen and away <= NEAR then 1 else 0
			worn.pace, worn.whole = paceOf(away, worn.seen, light)
		end
		local pace = worn.pace
		-- who comes into the picture, or near, moves at once: the last pose is an old one
		if pace == 0 or (worn.seen and not worn.wasSeen) or (worn.whole and not worn.wasWhole) then
			move(entry, worn)
			continue
		end
		load += 1 / math.max(math.ceil(pace / dt - 0.5), 1) -- it moves in every so manieth frame
		if worn.waited >= pace - dt / 2 then
			table.insert(waiting, entry)
		else
			WingRig.hold(entry.rig)
		end
	end
	-- so many in one frame as have to on average, not all together; who has waited longest goes first
	table.sort(waiting, laterFirst)
	local places = math.ceil(load - 1e-6)
	for i, entry in waiting do
		local worn = entry.worn :: Worn
		if i <= places or worn.waited >= LATE * worn.pace then
			move(entry, worn)
		else
			WingRig.hold(entry.rig)
		end
	end
	crowd = near
end

---------------------------------------------------------------- per-character management
local function rebuild(character: Model)
	local wingType = character:GetAttribute("WingType")
	if type(wingType) ~= "string" or not Catalog.wings[wingType] then
		WingVisuals.detach(character)
		return
	end
	local mutation = character:GetAttribute("Mutation")
	local stars = character:GetAttribute("Stars")
	local model = WingVisuals.build(wingType, if type(mutation) == "string" then mutation else "normal", if type(stars) == "number" then stars else 0)
	WingVisuals.attach(character, model)
	if character:GetAttribute("Fighting") ~= nil and not folds[character] then
		WingVisuals.fold(character, true, 0) -- they are a gun just now
	end
end

-- character -> puts its wings, aura and trail on again. A character that streams back in can be announced
-- again; it must not get a second set of connections.
local tracked: { [Model]: () -> () } = {}
local again: { [Model]: () -> () } = {} -- puts only the wings on again

-- The meshes of some wings are here: whoever wears them as plain parts gets the real ones.
local arrivals: { (string) -> () } = {}

-- Calls f(wingType) once wings that were built from plain parts have their meshes: still pictures can be made again.
function WingVisuals.onArrived(f: (string) -> ())
	table.insert(arrivals, f)
end

local function wingsArrived(wingType: string)
	for _, f in arrivals do
		task.spawn(f, wingType)
	end
	for character, schedule in again do
		local wings = wornWings(character)
		local entry = wings and registry[wings]
		if character:GetAttribute("WingType") == wingType and not (entry and entry.rig) then
			schedule()
		end
	end
end

local function track(character: Model)
	local refreshAll = tracked[character]
	if refreshAll then
		refreshAll()
		return
	end
	local pending = false
	local mountConnection: RBXScriptConnection? = nil
	local worn: Instance? = nil -- the wings put on last
	local schedule

	local function attachMountWatch()
		if mountConnection then
			mountConnection:Disconnect()
			mountConnection = nil
		end
		local wings = wornWings(character) -- also those that are folded away
		worn = wings
		local mount = wings and wings.PrimaryPart and wings.PrimaryPart:FindFirstChild("WingMount")
		if mount and mount:IsA("Weld") then
			-- the torso was removed (streaming): rebuild when it comes back
			mountConnection = mount:GetPropertyChangedSignal("Part0"):Connect(function()
				if mount.Part0 == nil then
					schedule()
				end
			end)
		end
	end

	schedule = function()
		if pending then
			return
		end
		pending = true
		task.defer(function()
			pending = false
			if worn and worn.Parent ~= character then
				worn:Destroy() -- streamed out apart from the character, which gets new ones
				worn = nil
			end
			if not character.Parent then
				return
			end
			if not torsoOf(character) then
				-- no torso yet (streaming): ChildAdded below retries when it arrives
				WingVisuals.detach(character)
				WingVisuals.attachAura(character, nil)
				WingVisuals.attachTrail(character, nil)
				return
			end
			local ok, err = pcall(rebuild, character)
			if not ok then
				warn("WingVisuals rebuild failed: " .. tostring(err))
			end
			attachMountWatch()
		end)
	end

	local function applyAura()
		local auraType = character:GetAttribute("AuraType")
		local ok, err = pcall(WingVisuals.attachAura, character, if type(auraType) == "string" then auraType else nil)
		if not ok then
			warn("WingVisuals aura failed: " .. tostring(err))
		end
	end

	local function applyTrail()
		local trailType = character:GetAttribute("Trail")
		local ok, err = pcall(WingVisuals.attachTrail, character, if type(trailType) == "string" then trailType else nil)
		if not ok then
			warn("WingVisuals trail failed: " .. tostring(err))
		end
	end

	for _, attr in { "WingType", "Mutation", "Stars" } do
		character:GetAttributeChangedSignal(attr):Connect(schedule)
	end
	character:GetAttributeChangedSignal("Fighting"):Connect(function()
		if character:GetAttribute("Fighting") == nil then
			unfoldLate(character)
		end
	end)
	character:GetAttributeChangedSignal("AuraType"):Connect(applyAura)
	character:GetAttributeChangedSignal("Trail"):Connect(applyTrail)
	character.ChildAdded:Connect(function(child)
		if child.Name == "UpperTorso" or child.Name == "Torso" then
			schedule()
			task.defer(applyAura)
			task.defer(applyTrail)
		end
	end)
	again[character] = schedule
	character.Destroying:Connect(function()
		tracked[character], again[character] = nil, nil
		WingVisuals.detach(character)
		WingVisuals.attachAura(character, nil)
		WingVisuals.attachTrail(character, nil)
	end)
	local function refresh()
		schedule()
		applyAura()
		applyTrail()
	end
	tracked[character] = refresh
	refresh()
end

-- the character last seen of each player, so that an old one's entries do not stay behind
local followed: { [Player]: Model } = {}

local function forgetPlayer(player: Player)
	local old = followed[player]
	followed[player] = nil
	if old then
		tracked[old], again[old] = nil, nil
		WingVisuals.detach(old)
		WingVisuals.attachAura(old, nil)
		WingVisuals.attachTrail(old, nil)
	end
end

local function follow(player: Player, character: Model)
	if followed[player] ~= character then
		forgetPlayer(player)
		followed[player] = character
	end
	track(character)
end

local function trackPlayer(player: Player)
	player.CharacterAdded:Connect(function(character)
		follow(player, character)
	end)
	-- one that was too far away to be there yet
	player:GetPropertyChangedSignal("Character"):Connect(function()
		if player.Character then
			follow(player, player.Character)
		end
	end)
	if player.Character then
		task.spawn(follow, player, player.Character)
	end
	player.CharacterRemoving:Connect(function(character)
		WingVisuals.detach(character)
		WingVisuals.attachAura(character, nil)
		WingVisuals.attachTrail(character, nil)
	end)
end

function WingVisuals.start()
	for _, player in Players:GetPlayers() do
		trackPlayer(player)
	end
	Players.PlayerAdded:Connect(trackPlayer)
	Players.PlayerRemoving:Connect(forgetPlayer)
	RunService.RenderStepped:Connect(step)
	RunService.RenderStepped:Connect(stepFold)
	RunService.RenderStepped:Connect(stepFloat)
	RunService.RenderStepped:Connect(stepRings)
	RunService.RenderStepped:Connect(stepTrails)
	light = isLight()
	RunService.PreSimulation:Connect(stepRigs) -- after the Animator, which clears the bones
	WingRig.onReady(wingsArrived)
	GuiService:GetPropertyChangedSignal("ReducedMotionEnabled"):Connect(updateCalm)
	UserInputService:GetPropertyChangedSignal("TouchEnabled"):Connect(updateRates)
	pcall(function()
		(UserSettings() :: any).GameSettings:GetPropertyChangedSignal("SavedQualityLevel"):Connect(updateRates)
	end)
end

return WingVisuals
