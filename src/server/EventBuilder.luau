--!nonstrict
-- Builds what the events leave in the world: the Nomad's ship and the minerals of a meteor. Building
-- only; Events decides when and where.
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local PlanetLooks = require(ReplicatedStorage.Shared.PlanetLooks)
local WorldLight = require(ReplicatedStorage.Shared.WorldLight)

local EventBuilder = {}

EventBuilder.MAX_PARTS = 250

local PI, TAU = math.pi, math.pi * 2
local C = Color3.fromRGB
local M = Enum.Material
local V = Vector3.new

local HULL = { C(27, 25, 34), C(36, 32, 42), C(21, 20, 28), C(44, 36, 42) }
local BLADE = C(17, 16, 22)
local BRASS = C(122, 84, 44)
local WARM = C(255, 138, 40)
local LANTERN = C(255, 190, 95)
local EMBER = C(220, 92, 14) -- what glows itself: as Neon a paler colour is plain yellow
local SEAM = 1.2 -- width of the lit lines: thinner ones are lost from a few hundred studs

---------------------------------------------------------------- helpers
-- o: class, shape, t (transparency), deco (drawn only: nothing collides or answers rays), name
local function part(parent, cf, size, color, material, o)
	o = o or {}
	local p = Instance.new(o.class or "Part")
	p.Anchored = true
	if o.shape then
		p.Shape = o.shape
	end
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = material
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Transparency = o.t or 0
	p.CanTouch = false
	if o.deco then
		p.CanCollide = false
		p.CanQuery = false
		p.CastShadow = false
	end
	p.Name = o.name or p.Name
	p.Parent = parent
	return p
end

-- A flat plate with the corners a, b, c (in base's frame), from two wedges.
local function plate(parent, base, a, b, c, thick, color, material, o)
	o = o and table.clone(o) or {}
	o.class = "WedgePart"
	local ab, ac, bc = b - a, c - a, c - b
	local abd, acd, bcd = ab:Dot(ab), ac:Dot(ac), bc:Dot(bc)
	if abd > acd and abd > bcd then
		c, a = a, c
	elseif acd > bcd and acd > abd then
		a, b = b, a
	end
	ab, ac, bc = b - a, c - a, c - b -- bc is now the longest side
	local right = ac:Cross(ab).Unit
	local up = bc:Cross(right).Unit
	local back = bc.Unit
	local height = math.abs(ab:Dot(up))
	for _, half in { { ab, (a + b) / 2, 1 }, { ac, (a + c) / 2, -1 } } do
		local depth = math.abs(half[1]:Dot(back))
		if depth > 0.05 then
			local cf = CFrame.fromMatrix(half[2], right * half[3], up, back * half[3])
			part(parent, base * cf, V(thick, height, depth), color, material, o)
		end
	end
end

-- A bar from a to b.
local function bar(parent, base, a, b, width, color, material, o)
	local up = if math.abs((b - a).Unit.Y) > 0.98 then Vector3.xAxis else Vector3.yAxis
	return part(parent, base * CFrame.lookAt((a + b) / 2, b, up), V(width, width, (b - a).Magnitude), color, material, o)
end

local function glow(p, color, brightness, range)
	local l = Instance.new("PointLight")
	l.Color = color
	l.Brightness = WorldLight.of(brightness)
	l.Range = range
	l.Shadows = false
	l.Parent = p
end

local function sparks(p, color, rate, speed, life, size, spread)
	local e = Instance.new("ParticleEmitter")
	e.Color = ColorSequence.new(color)
	e.LightEmission = 1
	e.Rate = rate
	e.Lifetime = NumberRange.new(life * 0.6, life)
	e.Speed = NumberRange.new(speed * 0.6, speed)
	e.SpreadAngle = Vector2.new(spread, spread)
	e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, size), NumberSequenceKeypoint.new(1, 0) })
	e.Parent = p
	return e
end

---------------------------------------------------------------- the ship
-- In the ship's frame the deck's top is y = 0 and the prow points to -Z.
EventBuilder.COUNTER = V(0, 3, 9.5) -- where the prompt is
EventBuilder.LANDING = V(0, 4, -12) -- a character's middle, standing on the deck

local MIRROR = { 1, -1 }
-- The lights that reach whoever stands on the deck: there are five, so each is far below WorldLight.MAX, or white
-- clothes burn out between them. The fires look as bright as ever, that is their Neon.
local ON_DECK = 0.28

local function buildHull(model, base)
	-- the outline of the deck, the widest line below it, and the keel
	local nose = V(0, -3, -62)
	local keelA, keelB, keelC = V(0, -11, -30), V(0, -17, 8), V(0, -8, 46)
	for _, s in MIRROR do
		local function P(x, y, z)
			return V(s * x, y, z)
		end
		local deck = { P(4, -0.6, -40), P(14, -0.6, -18), P(15, -0.6, 18), P(9, -0.6, 44) }
		local edge = { P(9, -5, -34), P(20, -6, -12), P(20, -7, 20), P(11, -5, 48) }
		local function hull(i, a, b, c)
			plate(model, base, a, b, c, 0.7, HULL[i], M.Metal)
		end
		hull(1, nose, deck[1], edge[1])
		hull(2, deck[1], deck[2], edge[1])
		hull(3, deck[2], edge[1], edge[2])
		hull(1, deck[2], deck[3], edge[2])
		hull(4, deck[3], edge[2], edge[3])
		hull(2, deck[3], deck[4], edge[3])
		hull(3, deck[4], edge[3], edge[4])
		hull(4, nose, edge[1], keelA)
		hull(2, edge[1], edge[2], keelA)
		hull(3, edge[2], keelA, keelB)
		hull(1, edge[2], edge[3], keelB)
		hull(2, edge[3], keelB, keelC)
		hull(3, edge[3], edge[4], keelC)
		-- lit seams along the widest line
		bar(model, base, nose, edge[1], SEAM, EMBER, M.Neon, { deco = true })
		bar(model, base, edge[1], edge[2], SEAM, EMBER, M.Neon, { deco = true })
		bar(model, base, edge[2], edge[3], SEAM, EMBER, M.Neon, { deco = true })

		-- mandibles beside the prow
		plate(model, base, P(9, -5, -34), P(13, -6, -26), P(8, -9, -80), 1.1, BLADE, M.Metal)
		plate(model, base, P(9, -5, -34), P(10, -10, -28), P(8, -9, -80), 0.9, HULL[4], M.Metal)
		bar(model, base, P(10, -6.6, -46), P(8.3, -8.7, -76), 0.35, EMBER, M.Neon, { deco = true })

		-- the wings: scythes that sweep out and then forward
		local rootA, rootB = P(19, -6, -4), P(18, -7, 26)
		local knee, heel, tip = P(42, -11, 14), P(45, -12, 26), P(56, -15, -34)
		plate(model, base, rootA, rootB, knee, 1, HULL[3], M.Metal)
		plate(model, base, rootB, knee, heel, 1, HULL[1], M.Metal)
		plate(model, base, knee, heel, tip, 0.9, BLADE, M.Metal)
		bar(model, base, heel, tip, SEAM * 0.8, EMBER, M.Neon, { deco = true })
		bar(model, base, rootA, knee, 0.8, BRASS, M.Metal, { deco = true })

		-- tail blades above and below
		plate(model, base, P(11, -2, 20), P(9, -2, 45), P(25, 36, 66), 0.9, BLADE, M.Metal)
		plate(model, base, P(11, -2, 20), P(12, 10, 33), P(25, 36, 66), 0.7, HULL[2], M.Metal)
		bar(model, base, P(9.4, -1, 46), P(25, 36, 66), SEAM * 0.8, EMBER, M.Neon, { deco = true })
		plate(model, base, P(5, -13, 14), P(4, -9, 42), P(15, -38, 58), 0.8, BLADE, M.Metal)
	end
	plate(model, base, keelB, keelC, V(0, -46, 34), 0.9, BLADE, M.Metal)
	bar(model, base, keelB, V(0, -46, 34), SEAM * 0.8, EMBER, M.Neon, { deco = true })
end

local function buildDeck(model, base)
	local floor, plank = C(40, 37, 48), C(52, 46, 56)
	part(model, base * CFrame.new(0, -0.6, 0), V(28, 1.2, 36), floor, M.DiamondPlate, { name = "Deck" })
	-- the pointed fore deck and the narrower stern, flush with it
	plate(model, base, V(-14, -0.6, -18), V(14, -0.6, -18), V(0, -0.6, -48), 1.2, floor, M.DiamondPlate)
	part(model, base * CFrame.new(0, -0.6, 31), V(20, 1.2, 26), floor, M.DiamondPlate)
	-- landing mark: a sharp star of four blades in a ring
	for i = 0, 11 do
		local a = i / 12 * TAU
		local at = CFrame.new(0, 0.05, -12) * CFrame.Angles(0, a, 0) * CFrame.new(0, 0, -9)
		part(model, base * at, V(3.4, 0.12, 0.5), EMBER, M.Neon, { deco = true })
	end
	for i = 0, 3 do
		local at = CFrame.new(0, 0.04, -12) * CFrame.Angles(0, i * PI / 2, 0)
		plate(model, base * at, V(-1.6, 0, -1.6), V(1.6, 0, -1.6), V(0, 0, -7.5), 0.1, plank, M.Metal, { deco = true })
	end
	-- claws along the rail, each with a lantern
	for _, s in MIRROR do
		for i, z in { -14, 0 } do
			local foot, bend, top = V(s * 14.2, -1, z), V(s * 17.5, 4, z - 1), V(s * 15.5, 9.5, z - 5)
			bar(model, base, foot, bend, 1.1, BLADE, M.Metal)
			bar(model, base, bend, top, 0.7, BLADE, M.Metal)
			local lamp = part(model, base * CFrame.new(top - V(0, 0.9, 0)), V(1.3, 1.3, 1.3), EMBER, M.Neon, { shape = Enum.PartType.Ball, deco = true })
			if i == 1 then
				glow(lamp, LANTERN, ON_DECK, 26)
			end
		end
	end
end

-- The bridge behind the stall looks down on the deck like a face.
local function buildBridge(model, base)
	local z = 22
	local brow, crown = V(0, 12, z + 1), V(0, 19, z + 12)
	for _, s in MIRROR do
		local function P(x, y, dz)
			return V(s * x, y, z + dz)
		end
		local jaw, cheek, temple = P(5, 0, 0), P(10, 3, 5), P(9, 12, 7)
		local chin = V(0, 0, z - 1.5)
		plate(model, base, chin, jaw, brow, 0.8, HULL[1], M.Metal)
		plate(model, base, jaw, brow, temple, 0.8, HULL[2], M.Metal)
		plate(model, base, jaw, cheek, temple, 0.8, HULL[3], M.Metal)
		plate(model, base, jaw, cheek, P(10, 0, 8), 0.8, HULL[1], M.Metal)
		plate(model, base, brow, temple, crown, 0.8, HULL[4], M.Metal)
		plate(model, base, cheek, temple, P(8, 2, 24), 0.8, HULL[1], M.Metal)
		plate(model, base, temple, crown, P(8, 2, 24), 0.8, HULL[3], M.Metal)
		plate(model, base, crown, P(8, 2, 24), V(0, 6, z + 25), 0.8, HULL[2], M.Metal)
		-- narrow slanted eyes
		plate(model, base, P(1.3, 7.2, -0.6), P(6.6, 10.6, 2.6), P(5.2, 7.6, 1.2), 0.5, EMBER, M.Neon, { deco = true })
		-- horns
		bar(model, base, temple, P(13, 19, 3), 1.2, BLADE, M.Metal)
		bar(model, base, P(13, 19, 3), P(12, 27, -7), 0.8, BLADE, M.Metal)
		bar(model, base, P(12, 27, -7), P(9.5, 31, -15), SEAM * 0.8, EMBER, M.Neon, { deco = true })
	end
	local eyes = part(model, base * CFrame.new(0, 9, z - 3), V(1, 1, 1), WARM, M.SmoothPlastic, { t = 1, deco = true, name = "EyeLight" })
	glow(eyes, WARM, ON_DECK, 34)
end

-- What makes the ship readable from afar: lit slits along the hull, lamps at every tip, and on a mast
-- over the bridge a great lantern in a cage of claws.
EventBuilder.LANTERN = V(0, 52, 36)

local function buildLights(model, base)
	for _, s in MIRROR do
		-- slits: long and slanted, between the deck and the widest line
		for _, slit in { { V(12.6, -3.4, -23), V(16.4, -3.6, -13) }, { V(18.2, -3.7, -5), V(18.3, -3.8, 8) }, { V(18.2, -3.9, 12), V(15.6, -3.4, 27) } } do
			local a, b = slit[1], slit[2]
			bar(model, base, V(s * a.X, a.Y, a.Z), V(s * b.X, b.Y, b.Z), 1.5, EMBER, M.Neon, { deco = true, name = "Slit" })
		end
		for _, tip in { V(56, -15, -34), V(25, 36, 66) } do
			part(model, base * CFrame.new(s * tip.X, tip.Y, tip.Z), V(3, 3, 3), EMBER, M.Neon, { shape = Enum.PartType.Ball, deco = true, name = "TipLamp" })
		end
		bar(model, base, V(s * 1.2, 18, 33), V(s * 5, 45, 37), 1.1, BLADE, M.Metal, { deco = true })
		bar(model, base, V(s * 5, 45, 37), V(s * 4.4, 58, 35.5), 0.9, BLADE, M.Metal, { deco = true })
	end
	local lamp = part(model, base * CFrame.new(EventBuilder.LANTERN) * CFrame.Angles(PI / 4, 0, PI / 4), V(5, 5, 5), EMBER, M.Neon, { deco = true, name = "Lantern" })
	glow(lamp, LANTERN, 3, 60)
end

-- The lantern's glow and its beam as they show from any distance, also where the ship itself is not
-- loaded: they hang on two attachments, which the caller puts into the Terrain and takes away again.
-- A planet's stand-in from afar (SkyView) can hide them, in about 0.7 % of visits; that is accepted.
function EventBuilder.farLight(base, glowImage)
	local low, high = Instance.new("Attachment"), Instance.new("Attachment")
	low.Name, high.Name = "NomadLight", "NomadLight"
	low.CFrame = CFrame.new((base * CFrame.new(EventBuilder.LANTERN)).Position)
	high.CFrame = low.CFrame * CFrame.new(0, 420, 0)
	local gui = Instance.new("BillboardGui")
	gui.Name = "Glow"
	gui.LightInfluence = 0
	-- never smaller than this many pixels, so it is a warm star from the other side of space
	gui.Size = UDim2.new(46, 26, 46, 26)
	local image = Instance.new("ImageLabel")
	image.BackgroundTransparency = 1
	image.Size = UDim2.fromScale(1, 1)
	image.Image = glowImage
	image.ImageColor3 = WARM
	image.ImageTransparency = 0.15
	image.Parent = gui
	gui.Parent = low
	local ray = Instance.new("Beam")
	ray.Attachment0, ray.Attachment1 = low, high
	ray.Color = ColorSequence.new(WARM)
	ray.Transparency = NumberSequence.new(0.5, 1)
	ray.Width0, ray.Width1 = 2.6, 0.8
	ray.LightEmission, ray.LightInfluence = 1, 0
	ray.FaceCamera = true
	ray.Segments = 1
	ray.Parent = low
	return { low, high }
end

local function buildEngines(model, base)
	for _, at in { V(-7, -5, 46), V(7, -5, 46), V(0, -8, 45) } do
		local lying = base * CFrame.new(at) * CFrame.Angles(0, PI / 2, 0) -- a cylinder's length is its X
		part(model, lying, V(8, 6.4, 6.4), BLADE, M.Metal, { shape = Enum.PartType.Cylinder })
		part(model, lying * CFrame.new(-4.1, 0, 0), V(0.4, 7, 7), BRASS, M.Metal, { shape = Enum.PartType.Cylinder, deco = true })
		local fire = part(model, lying * CFrame.new(-4.3, 0, 0), V(0.4, 5, 5), EMBER, M.Neon, { shape = Enum.PartType.Cylinder, deco = true })
		local flame = sparks(fire, C(255, 150, 60), 14, 16, 0.9, 2.4, 8)
		flame.EmissionDirection = Enum.NormalId.Left -- away from the hull
		if at.X == 0 then
			glow(fire, WARM, 2.5, 40)
		end
	end
end

-- The imported alien with its feet at `feet`; false when the place does not have it.
local function standAlien(model, feet)
	local store = ServerStorage:FindFirstChild("StoreAssets")
	local found = store and store:FindFirstChild("alien_merchant")
	if not found then
		return false
	end
	local alien = WorldLight.limit(found:Clone())
	alien:PivotTo(feet)
	local box, size = alien:GetBoundingBox()
	alien:PivotTo(alien:GetPivot() + (feet.Position + V(0, size.Y / 2, 0) - box.Position))
	for _, d in alien:GetDescendants() do
		if d:IsA("BasePart") then
			d.Anchored = true
			d.CanCollide = false
			d.CanQuery = false
			d.CanTouch = false
		end
	end
	alien.Parent = model
	return true
end

local function buildStall(model, base)
	-- a counter like an axe blade, with goods and a brazier at each end
	plate(model, base, V(-6, 1.5, 9.5), V(6, 1.5, 9.5), V(0, 1.5, 7), 0.4, BRASS, M.Metal)
	part(model, base * CFrame.new(0, 1.5, 10.4), V(12, 3, 1.6), HULL[2], M.Metal)
	part(model, base * CFrame.new(0, 3.1, 10.2), V(13, 0.3, 2.6), BRASS, M.Metal)
	part(model, base * CFrame.new(0, 2.2, 9.55), V(11, 0.25, 0.2), EMBER, M.Neon, { deco = true })
	for _, s in MIRROR do
		bar(model, base, V(s * 7.6, 0, 9.4), V(s * 8.4, 4.6, 8.6), 0.9, BLADE, M.Metal)
		local bowl = part(model, base * CFrame.new(s * 8.4, 4.9, 8.6), V(1.8, 0.8, 1.8), BRASS, M.Metal)
		local fire = part(model, base * CFrame.new(s * 8.4, 5.7, 8.6), V(1.2, 1.2, 1.2), EMBER, M.Neon, { shape = Enum.PartType.Ball, deco = true })
		glow(fire, LANTERN, ON_DECK, 18)
		sparks(bowl, LANTERN, 6, 4, 1, 0.5, 20)
		-- cargo lashed to the deck
		part(model, base * CFrame.new(s * 11, 1.6, 14) * CFrame.Angles(0, s * 0.35, 0), V(3.2, 3.2, 3.6), HULL[4], M.Metal)
		part(model, base * CFrame.new(s * 11, 1.6, 14) * CFrame.Angles(0, s * 0.35, 0), V(3.4, 0.35, 3.8), BRASS, M.Metal, { deco = true })
		part(model, base * CFrame.new(s * 10.6, 4.1, 14.4) * CFrame.Angles(0, s * 0.9, 0), V(1.9, 1.8, 1.9), HULL[2], M.Metal)
	end
	-- goods: a shard and a core
	plate(model, base, V(-3.8, 3.2, 10), V(-3, 3.2, 10), V(-3.2, 5.2, 10), 0.4, C(150, 110, 255), M.Neon, { deco = true })
	part(model, base * CFrame.new(3.4, 3.9, 10), V(1.2, 1.2, 1.2), C(80, 225, 255), M.Neon, { shape = Enum.PartType.Ball, deco = true })

	local feet = base * CFrame.new(0, 0, 14.5)
	if not standAlien(model, feet) then
		-- a tall hooded figure
		local robe = C(38, 22, 30)
		for i = 0, 3 do
			local side = feet * CFrame.Angles(0, i * PI / 2, 0)
			plate(model, side, V(-1.7, 0, -1.7), V(1.7, 0, -1.7), V(0, 7, -0.2), 0.3, robe, M.Fabric, { deco = true })
		end
		part(model, feet * CFrame.new(0, 6.2, 0), V(1.7, 1.9, 1.7), C(12, 10, 16), M.SmoothPlastic, { deco = true })
		plate(model, feet, V(-1.5, 6, -1), V(1.5, 6, -1), V(0, 8.6, 0.6), 0.3, robe, M.Fabric, { deco = true })
		for _, s in MIRROR do
			plate(model, feet, V(s * 0.15, 6.1, -0.95), V(s * 0.75, 6.6, -0.95), V(s * 0.65, 6.15, -0.95), 0.15, EMBER, M.Neon, { deco = true })
		end
	end
	part(model, feet * CFrame.new(0, 3, 0), V(3, 6, 2.6), BLADE, M.SmoothPlastic, { t = 1, name = "MerchantCollider" }).CastShadow = false
end

local function buildSign(model, base)
	local at = part(model, base * CFrame.new(0, 30, 4), V(1, 1, 1), WARM, M.SmoothPlastic, { t = 1, deco = true, name = "SignPart" })
	local gui = Instance.new("BillboardGui")
	gui.Name = "Sign"
	gui.Adornee = at
	gui.Size = UDim2.fromScale(26, 5)
	gui.LightInfluence = 0
	gui.MaxDistance = 900
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Text = "THE NOMAD"
	label.TextColor3 = LANTERN
	label.TextStrokeTransparency = 0.3
	label.Font = Enum.Font.GothamBlack
	label.TextScaled = true
	label.Parent = gui
	gui.Parent = at
end

-- The whole ship with its deck at `base`, tagged "NomadShip" with its VisitId. The caller parents it.
function EventBuilder.ship(base, visitId)
	local model = Instance.new("Model")
	model.Name = "NomadShip"
	model.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
	buildHull(model, base)
	buildDeck(model, base)
	buildBridge(model, base)
	buildLights(model, base)
	buildEngines(model, base)
	buildStall(model, base)
	buildSign(model, base)
	local counter = part(model, base * CFrame.new(EventBuilder.COUNTER), V(4, 4, 2), WARM, M.SmoothPlastic, { t = 1, deco = true, name = "PromptPart" })
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "Prompt"
	prompt.ActionText = "Trade"
	prompt.ObjectText = "The Nomad"
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = 14
	prompt.RequiresLineOfSight = false
	prompt.Parent = counter
	model.PrimaryPart = counter
	model:SetAttribute("VisitId", visitId)
	CollectionService:AddTag(model, "NomadShip")
	CollectionService:AddTag(model, "Alien") -- BossAnim moves the alien aboard; not a "Merchant", which buys minerals
	return model
end

---------------------------------------------------------------- a meteor's minerals
local PLAIN = { color = { 190, 220, 255 }, light = { { 190, 220, 255 } }, meteor = { 60, 60, 70 } }

-- A cracked meteorite that Mining treats like any other node (tag and attributes); the rocks around it
-- are its children, so they are hidden and hit with it. rand() gives [0, 1).
function EventBuilder.meteorNode(planetId, mineralId, point, rand)
	local own = PlanetLooks.minerals[mineralId]
	local look = if own and own.meteor then own else PLAIN -- the colours of the planet's own nodes
	local color, light, rock = C(table.unpack(look.color)), C(table.unpack(look.light[1])), C(table.unpack(look.meteor))
	local ground = CFrame.new(point.x, point.y, point.z) * CFrame.Angles(0, rand() * TAU, 0)
	local node = part(nil, ground * CFrame.new(0, 2.6, 0), V(6.5, 6.5, 6.5), color, M.Neon, { shape = Enum.PartType.Ball, name = mineralId })
	glow(node, light, 3, 26)
	sparks(node, light, 5, 3, 2, 0.35, 180)
	for i = 0, 4 do
		local a = i / 5 * TAU
		local out = V(math.cos(a), 0, math.sin(a))
		local side = V(-out.Z, 0, out.X) * (1.9 + rand() * 0.6)
		local foot = out * 4.4 - V(0, 0.4, 0)
		plate(node, ground, foot + side, foot - side, out * 2.6 + V(0, 4.4 + rand() * 2.4, 0), 1, rock, M.Slate)
	end
	node:SetAttribute("MineralId", mineralId)
	node:SetAttribute("PlanetId", planetId)
	node:SetAttribute("Hidden", false)
	node:SetAttribute("Meteor", true)
	CollectionService:AddTag(node, "OreNode")
	return node
end

return EventBuilder
