--!nonstrict
-- Generates the space station and has the planets (PlanetBuilder) and the hidden places (PlaceBuilder)
-- built under Workspace.World: a Folder with one Model per region, named by its place id ("station" for
-- the station). The regions stream, so a client only holds the ones near it; SkyView draws the far
-- planets and the stars.
-- Every interactive object is tagged (CollectionService) so other services can attach behaviour.
-- Creator Store models (cleaned by tools/import_assets.py into ServerStorage.StoreAssets) dress
-- it when they are there; without them each thing is built from parts as before.
local CollectionService = game:GetService("CollectionService")
local Lighting = game:GetService("Lighting")
local Workspace = game:GetService("Workspace")

local Layout = require(game.ReplicatedStorage.Shared.Layout)
local Catalog = require(game.ReplicatedStorage.Shared.Catalog)
local Parts = require(script.Parent.WorldParts)
local PlanetBuilder = require(script.Parent.PlanetBuilder)
local PortalBuilder = require(script.Parent.PortalBuilder)

local World = {}

local PI = math.pi
local TAU = math.pi * 2
local C = Color3.fromRGB
local M = Enum.Material
local CYL = Enum.PartType.Cylinder
local V, part, ball, upCyl, light, sign, prompt = Parts.V, Parts.part, Parts.ball, Parts.upCyl, Parts.light, Parts.sign, Parts.prompt
local tag, folder, anchor, ring, arc, storePlate, place = Parts.tag, Parts.folder, Parts.anchor, Parts.ring, Parts.arc, Parts.storePlate, Parts.place
local eachOf = Parts.eachOf

---------------------------------------------------------------- lighting
-- All of it is set here, so that the game looks the same whatever the file of the place brings. A script may not set
-- LightingStyle (Soft) and PrioritizeLightingQuality (on): those two are chosen in Studio.
local function setupLighting()
	-- what the engine does not know is left out, with a warning: the rest of the look and the world come all the same
	local function try(f)
		local ok, err = pcall(f)
		if not ok then
			warn("World: a part of the light is missing: " .. tostring(err))
		end
	end
	local function set(inst, values)
		for name, value in values do
			try(function()
				inst[name] = value
			end)
		end
	end

	-- what the file has, or an earlier start: at this time nobody else has put anything there
	try(function()
		for _, old in Lighting:GetChildren() do
			if old:IsA("PostEffect") or old:IsA("Sky") or old:IsA("Atmosphere") then
				old:Destroy()
			end
		end
	end)
	-- Daytime clock gives a directional "sun" with shadows; the sky itself is black.
	set(Lighting, {
		ClockTime = 14,
		GeographicLatitude = 0,
		Brightness = 2,
		ColorShift_Top = C(20, 16, 6),
		ColorShift_Bottom = C(0, 0, 0),
		ShadowSoftness = 0.2,
		FogEnd = 100000,
		Ambient = C(92, 92, 96),
		OutdoorAmbient = C(96, 96, 100),
		ExposureCompensation = 0,
		EnvironmentDiffuseScale = 0.3,
		EnvironmentSpecularScale = 0.3,
		GlobalShadows = true,
	})

	try(function()
		local terrain = Workspace.Terrain
		for _, c in terrain:GetChildren() do
			if c:IsA("Clouds") then
				c:Destroy()
			end
		end
		local clouds = Instance.new("Clouds")
		set(clouds, { Cover = 0, Density = 0 })
		clouds.Parent = terrain
	end)

	try(function()
		local sky = Instance.new("Sky")
		sky.Name = "SpaceSky"
		for _, f in { "SkyboxBk", "SkyboxDn", "SkyboxFt", "SkyboxLf", "SkyboxRt", "SkyboxUp" } do
			set(sky, { [f] = "rbxasset://textures/blackBkg_square.png" })
		end
		set(sky, { CelestialBodiesShown = false })
		sky.Parent = Lighting
	end)

	try(function()
		local bloom = Instance.new("BloomEffect")
		bloom.Name = "SpaceBloom"
		set(bloom, { Intensity = 0.4, Size = 30, Threshold = 1.4 })
		bloom.Parent = Lighting
	end)

	-- the other one, Retro, greys the colours and lifts the dark: the red marks of a guardian stand out less on it
	try(function()
		local grading = Instance.new("ColorGradingEffect")
		grading.Name = "SpaceGrading"
		grading.TonemapperPreset = Enum.TonemapperPreset.Default
		grading.Parent = Lighting
	end)

	try(function()
		local cc = Instance.new("ColorCorrectionEffect")
		cc.Name = "SpaceColor"
		set(cc, { Contrast = 0.05, Saturation = 0, Brightness = 0, TintColor = C(255, 255, 255) })
		cc.Parent = Lighting
	end)
end

---------------------------------------------------------------- station
local function buildBoothDecor(kind, parent, base, accent)
	local function L(x, y, z)
		return base * CFrame.new(x, y, z)
	end
	local metal = C(50, 56, 74)
	if kind == "wing" then
		for _, s in { -1, 1 } do
			for i = 0, 5 do
				local phi = 0.05 + i * 0.26
				local len = 12.5 - i * 1.15
				local mid = Vector3.new(s * 2.2 + s * math.cos(phi) * len / 2, 5 + math.sin(phi) * len / 2, 6.6)
				part(parent, base * CFrame.new(mid) * CFrame.Angles(0, 0, s * phi), Vector3.new(len, 0.9, 0.35), i % 2 == 0 and accent or C(235, 240, 255), i % 2 == 0 and M.Neon or M.Glass, { deco = true })
			end
		end
	elseif kind == "pickaxe" then
		upCyl(parent, L(0, 8, 6.8) * CFrame.Angles(0, 0, 0.35), 14, 0.9, C(120, 90, 60), M.Wood, { deco = true })
		arc(parent, L(1.2, 12.6, 6.6), 6.5, 0.7, 2.45, 7, Vector3.new(2.2, 1.2, 0.9), accent, M.Neon, { deco = true })
		arc(parent, L(1.2, 12.6, 6.6), 5.7, 0.7, 2.45, 7, Vector3.new(2.2, 0.7, 0.7), C(210, 215, 230), M.Metal, { deco = true })
	elseif kind == "upgrade" then
		upCyl(parent, L(0, 10, 6.7) * CFrame.Angles(PI / 2, 0, 0), 1, 6.4, metal, M.Metal, { deco = true }) -- gear hub, axis along Z
		for i = 0, 11 do
			local a = i / 12 * TAU
			part(parent, L(math.cos(a) * 3.5, 10 + math.sin(a) * 3.5, 6.7) * CFrame.Angles(0, 0, a), Vector3.new(1.3, 1.1, 1), accent, M.Neon, { deco = true })
		end
		for k = 0, 2 do
			for _, s in { -1, 1 } do
				part(parent, L(s * 1.0, 1.8 + k * 1.7, 5.2) * CFrame.Angles(0, 0, s * 0.8), Vector3.new(2.6, 0.55, 0.5), C(120, 255, 170), M.Neon, { deco = true })
			end
		end
	elseif kind == "lab" then
		local cols = { C(90, 255, 210), C(255, 110, 230), C(120, 180, 255) }
		-- the reactor takes the middle tube's place
		local machine = place(parent, L(0, 0.8, 2.8), "lab_machine")
		for i = 1, 3 do
			local x = (i - 2) * 5.2
			if i ~= 2 or not machine then
				upCyl(parent, L(x, 6, 5.4), 9, 3.6, C(200, 230, 255), M.Glass, { t = 0.55, deco = true })
				upCyl(parent, L(x, 6, 5.4), 7.6, 2.4, cols[i], M.Neon, { t = 0.3, deco = true })
			end
		end
		for i = 0, 17 do
			for s = 0, 1 do
				local a = i * 0.6 + s * PI
				ball(parent, L(math.cos(a) * 1.4, 9.5 + i * 0.28 - 2.5, 7.3 + math.sin(a) * 0.8), Vector3.new(0.5, 0.5, 0.5), s == 0 and C(80, 220, 255) or C(255, 100, 220), M.Neon, { deco = true })
			end
		end
	end
end

-- Store props for each booth: { folder, name, side }. One stands on each front corner of the floor,
-- between the counter and the canopy pillar (side -1 or 1), following the counter's curve. All stay
-- inside the booth floor, so no path round the station changes.
local CORNER_ANGLE, CORNER_RADIUS = 0.8, 9
local PROP_YAW = math.rad(17) -- turned outward only a little: their sides are plain black
local BOOTH_PROPS = {
	wing = { { "props", "cell", -1 }, { "props", "terminal", 1 } },
	pickaxe = { { "kit", "crate", -1 }, { "kit", "barrel", 1 } },
	upgrade = { { "props", "reactor", -1 }, { "props", "robot", 1 } },
	lab = { { "props", "terminal", -1 }, { "props", "cell", 1 } },
}

local function dressBooth(key, model, base)
	for _, prop in BOOTH_PROPS[key] or {} do
		local s = prop[3]
		local x, z = s * math.sin(CORNER_ANGLE) * CORNER_RADIUS, -math.cos(CORNER_ANGLE) * CORNER_RADIUS
		place(model, base * CFrame.new(x, 0.8, z) * CFrame.Angles(0, -s * PROP_YAW, 0), prop[1], prop[2])
	end
	if key == "pickaxe" then
		place(model, base * CFrame.new(6.6, 0.8, 1.6) * CFrame.Angles(0, 0.35, 0), "props", "supply")
	end
	-- a wall panel on each side of the backdrop (the wing display covers the Wing Shop's)
	if key ~= "wing" then
		for _, s in { -1, 1 } do
			local wall = base * CFrame.new(s * 7.6, 5, 7.2) * CFrame.Angles(0, -s * 0.5, 0)
			place(model, wall * CFrame.new(0, 0, -0.95), "props", "panel")
		end
	end
end

local function buildBooth(parent, tagName, key, spec, accent)
	local pos = V(spec.pos)
	local base = CFrame.lookAt(pos, Vector3.new(0, pos.Y, 0))
	local model = Instance.new("Model")
	model.Name = spec.name
	local function L(x, y, z)
		return base * CFrame.new(x, y, z)
	end
	local metal, dark = C(84, 92, 118), C(56, 62, 84)
	local floor = upCyl(model, L(0, 0.4, 0), 0.8, 21, dark, M.Metal)
	ring(model, L(0, 0.9, 0), 10, 24, 2.7, 0.2, 0.5, accent, M.Neon, { deco = true })
	-- curved backdrop
	part(model, L(0, 8, 8.4), Vector3.new(10, 16, 1.2), metal, M.Metal)
	for _, s in { -1, 1 } do
		part(model, L(s * 7.6, 8, 7.2) * CFrame.Angles(0, -s * 0.5, 0), Vector3.new(6, 16, 1.2), metal, M.Metal)
		part(model, L(s * 7.6, 8, 6.55) * CFrame.Angles(0, -s * 0.5, 0), Vector3.new(0.4, 16, 0.3), accent, M.Neon, { deco = true })
	end
	part(model, L(0, 8, 7.7), Vector3.new(9, 12, 0.3), C(70, 92, 134), M.Glass, { t = 0.3 })
	part(model, L(0, 14.2, 7.6), Vector3.new(10, 0.4, 0.5), accent, M.Neon, { deco = true })
	-- counter
	for i = 0, 6 do
		local ang = -1.0 + i / 6 * 2.0
		local wp = (L(math.sin(ang) * 6.6, 1.9, -math.cos(ang) * 6.6)).Position
		local target = (L(0, 1.9, 0)).Position
		part(model, CFrame.lookAt(wp, target), Vector3.new(3.1, 3.8, 1.4), metal, M.Metal)
		part(model, CFrame.lookAt(wp + Vector3.new(0, 1.95, 0), target + Vector3.new(0, 1.95, 0)), Vector3.new(3.2, 0.25, 1.6), accent, M.Neon, { deco = true })
	end
	-- canopy
	upCyl(model, L(0, 16.6, 2), 0.7, 21, C(150, 170, 220), M.Glass, { t = 0.5 })
	ring(model, L(0, 17, 2), 10.4, 28, 2.4, 0.35, 0.5, accent, M.Neon, { deco = true })
	for _, s in { -1, 1 } do
		upCyl(model, L(s * 9, 8.2, -3.5), 16.4, 0.9, metal, M.Metal)
		ball(model, L(s * 9, 16.7, -3.5), Vector3.new(1.4, 1.4, 1.4), accent, M.Neon, { deco = true })
	end
	buildBoothDecor(key, model, base, accent)
	dressBooth(key, model, base)
	light(floor, accent, 1.2, 28)
	local trigger = anchor(model, L(0, 3, -4), Vector3.new(5, 5, 3), "PromptPart")
	prompt(trigger, "Open", spec.name, 14)
	local sp = anchor(model, L(0, 21, 2), nil, "SignPart")
	sign(sp, spec.name:upper(), 0, 22, 4.5, accent, 90)
	-- upright, unrotated pivot (the floor cylinder is rotated)
	model.PrimaryPart = anchor(model, base, nil, "Pivot")
	model.Parent = parent
	tag(model, tagName)
	return model
end

---------------------------------------------------------------- aura zone
-- The Aura Zone: a glowing floor ring, slow rising particles and a sign, all non-colliding so
-- players can walk and meditate in it, plus the Aura Shop kiosk standing just outside the ring.
local AURA_COLOR = C(170, 120, 255)

local function buildAuraShopKiosk(parent, pos, lookAt)
	local base = CFrame.lookAt(pos, Vector3.new(lookAt.X, pos.Y, lookAt.Z))
	local model = Instance.new("Model")
	model.Name = "Aura Shop"
	local function L(x, y, z)
		return base * CFrame.new(x, y, z)
	end
	local metal, dark = C(84, 92, 118), C(56, 62, 84)
	local floor = upCyl(model, L(0, 0.5, 0), 1, 9, dark, M.Metal)
	ring(model, L(0, 1.05, 0), 4, 14, 2, 0.15, 0.4, AURA_COLOR, M.Neon, { deco = true })
	upCyl(model, L(0, 3.2, 0), 4.4, 1.4, metal, M.Metal)
	upCyl(model, L(0, 5.6, 0), 0.6, 4.6, dark, M.Metal)
	local orb = ball(model, L(0, 7.3, 0), Vector3.new(2.4, 2.4, 2.4), C(125, 75, 215), M.Neon, { deco = true, t = 0.25 })
	ring(model, L(0, 7.3, 0), 2.4, 12, 1.3, 0.2, 0.3, C(190, 170, 235), M.Metal, { deco = true })
	light(orb, AURA_COLOR, 0.6, 14)
	local trigger = anchor(model, L(0, 3, -2), Vector3.new(4, 4, 3), "PromptPart")
	prompt(trigger, "Open", "Aura Shop", 14)
	local sp = anchor(model, L(0, 11.5, 0), nil, "SignPart")
	sign(sp, "AURA SHOP", 0, 11, 2.3, AURA_COLOR, 90)
	-- upright, unrotated pivot (the cylinders are rotated)
	model.PrimaryPart = anchor(model, base, nil, "Pivot")
	model.Parent = parent
	tag(model, "AuraShop")
	return model
end

local function buildAuraZoneInner(parent)
	local Z = Layout.station.auraZone
	local zc = V(Z.center)
	local top = 500.3 -- just above the deck inlays
	local zone = folder(parent, "AuraZone")
	-- faint floor disc, a bright ring on the edge and a thin inner ring (all non-colliding)
	upCyl(zone, CFrame.new(zc.X, top, zc.Z), 0.04, (Z.radius - 1) * 2, C(60, 40, 110), M.SmoothPlastic, { deco = true, t = 0.7 })
	ring(zone, CFrame.new(zc.X, top + 0.1, zc.Z), Z.radius - 1.5, 44, 4.5, 0.12, 0.7, AURA_COLOR, M.Neon, { deco = true })
	ring(zone, CFrame.new(zc.X, top + 0.1, zc.Z), Z.radius * 0.55, 28, 3.4, 0.1, 0.4, C(120, 200, 255), M.Neon, { deco = true })
	-- slow upward particles from a few spots on the floor
	for i = 0, 7 do
		local a = i / 8 * TAU
		local r = if i % 2 == 0 then Z.radius * 0.7 else Z.radius * 0.35
		local spot = anchor(zone, CFrame.new(zc.X + math.cos(a) * r, top + 0.3, zc.Z + math.sin(a) * r), Vector3.new(2, 0.2, 2), "Rise" .. i)
		local e = Instance.new("ParticleEmitter")
		e.Color = ColorSequence.new(AURA_COLOR, C(150, 220, 255))
		e.LightEmission = 0.6
		e.Rate = 2
		e.Lifetime = NumberRange.new(4, 6)
		e.Speed = NumberRange.new(1.5, 3)
		e.EmissionDirection = Enum.NormalId.Top
		e.SpreadAngle = Vector2.new(10, 10)
		e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.5), NumberSequenceKeypoint.new(1, 0) })
		e.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.3), NumberSequenceKeypoint.new(1, 1) })
		e.Parent = spot
	end
	-- the rune disc lies almost flush with the deck (walk-through)
	place(zone, CFrame.new(zc.X, top + 0.16, zc.Z), "meditation")
	local mid = anchor(zone, CFrame.new(zc.X, top + 6, zc.Z), nil, "ZoneLight")
	light(mid, AURA_COLOR, 0.6, 22)
	local signPart = anchor(zone, CFrame.new(zc.X, top + 17, zc.Z), nil, "ZoneSign")
	sign(signPart, "Aura Zone: meditate here for Aura points", 0, 32, 3.2, AURA_COLOR, 160)
	-- the Aura Shop stands outside the ring on the side nearest the spawn pad
	local dir = Vector3.new(math.sin(math.rad(55)), 0, math.cos(math.rad(55)))
	buildAuraShopKiosk(zone, Vector3.new(zc.X, 500, zc.Z) + dir * (Z.radius + 4), zc)
end

-- A failure here must not stop the rest of the station.
local function buildAuraZone(parent)
	local ok, err = pcall(buildAuraZoneInner, parent)
	if not ok then
		warn("World: could not build the Aura Zone: " .. tostring(err))
	end
end

---------------------------------------------------------------- trading area
-- A marked spot to meet: one floor ring and a sign, both walk-through. Trading itself works
-- anywhere. Placed like the shops, by angle and distance from the station centre.
local TRADING_ANGLE, TRADING_DISTANCE, TRADING_RADIUS = 165, 62, 16
local TRADING_COLOR = C(90, 230, 170)

local function buildTradingAreaInner(parent)
	local c = V(Layout.station.center)
	local a = math.rad(TRADING_ANGLE)
	local x, z = c.X + math.cos(a) * TRADING_DISTANCE, c.Z + math.sin(a) * TRADING_DISTANCE
	local top = 500.3 -- just above the deck inlays
	local area = folder(parent, "TradingArea")
	ring(area, CFrame.new(x, top + 0.1, z), TRADING_RADIUS - 1.5, 30, 3.4, 0.12, 0.7, TRADING_COLOR, M.Neon, { deco = true })
	place(area, CFrame.new(x, top - 0.1, z), "trading") -- walk-through
	local signPart = anchor(area, CFrame.new(x, top + 13, z), nil, "TradingSign")
	sign(signPart, "TRADING AREA", 0, 18, 3, TRADING_COLOR, 160)
end

-- A failure here must not stop the rest of the station.
local function buildTradingArea(parent)
	local ok, err = pcall(buildTradingAreaInner, parent)
	if not ok then
		warn("World: could not build the trading area: " .. tostring(err))
	end
end

-- The leaderboards have a builder of their own; without them the station still stands.
local function buildBoards(parent)
	local ok, err = pcall(function()
		require(script.Parent.BoardBuilder).build(parent)
	end)
	if not ok then
		warn("World: could not build the leaderboards: " .. tostring(err))
	end
end

local function buildAscensionGate(parent)
	local ok, err = pcall(function()
		require(script.Parent.AscensionBuilder).build(parent)
	end)
	if not ok then
		warn("World: could not build the ascension gate: " .. tostring(err))
	end
end

local function buildRecycler(parent)
	local ok, err = pcall(function()
		require(script.Parent.RecyclerBuilder).build(parent)
	end)
	if not ok then
		warn("World: could not build the Star Recycler: " .. tostring(err))
	end
end

local function buildCore(parent)
	local ok, err = pcall(function()
		require(script.Parent.CoreBuilder).build(parent)
	end)
	if not ok then
		warn("World: could not build the Core: " .. tostring(err))
	end
end

-- BEGIN plot placement (plain numbers and Layout only; tests/plots.spec.luau runs this part)
-- Plot dimensions, local to each plot (x across, z toward the station is negative).
local PLOT_W, PLOT_D = 56, 36
local CUBE_SIZE, CUBE_STEP = 7, 9
local PEDESTAL_RADIUS = 3.2
local WALKWAY_W = 10
local WALKWAY_FROM = 106 -- radius where a walkway starts, just inside the deck rim
local LAMP_COUNT, LAMP_RADIUS = 24, 104.5 -- the deck's lamp pillars (0.7 wide, bulb 1.7)
local LAMP_GATE_CLEAR = 5 -- no lamp this close to a gate's axis: it would show in the middle of the portal

-- Cube k's spot on its plot: two rows, the second row on taller pedestals.
local function cubeSpot(k)
	local perRow = Catalog.constants.plotCubes
	local row2 = k > perRow
	local col = (k - 1) % perRow + 1
	-- cube 1 on the left of a player walking out from the station
	return ((perRow + 1) / 2 - col) * CUBE_STEP, if row2 then 10 else -2, if row2 then 5.5 else 2, row2
end

local function pointToSegment(px, pz, ax, az, bx, bz)
	local dx, dz = bx - ax, bz - az
	local t = math.clamp(((px - ax) * dx + (pz - az) * dz) / (dx * dx + dz * dz), 0, 1)
	local ex, ez = px - ax - t * dx, pz - az - t * dz
	return math.sqrt(ex * ex + ez * ez)
end

-- Distance in the deck plane from segment a-b to the box |x| <= hw, |z| <= hd (0 if they cross).
local function segmentToBox(ax, az, bx, bz, hw, hd)
	local t0, t1 = 0, 1
	for _, s in { { ax, bx - ax, hw }, { az, bz - az, hd } } do
		local from, step, half = s[1], s[2], s[3]
		if math.abs(step) < 1e-9 then
			if math.abs(from) > half then
				t0, t1 = 1, 0
			end
		else
			local u, v = (-half - from) / step, (half - from) / step
			t0, t1 = math.max(t0, math.min(u, v)), math.min(t1, math.max(u, v))
		end
	end
	if t0 <= t1 then
		return 0
	end
	local best = math.huge
	for _, p in { { ax, az }, { bx, bz } } do
		local ex, ez = math.max(math.abs(p[1]) - hw, 0), math.max(math.abs(p[2]) - hd, 0)
		best = math.min(best, math.sqrt(ex * ex + ez * ez))
	end
	for _, x in { -hw, hw } do
		for _, z in { -hd, hd } do
			best = math.min(best, pointToSegment(x, z, ax, az, bx, bz))
		end
	end
	return best
end

-- The smallest distance from any real gate-to-planet line to any platform or pedestal when the
-- first plot stands at `offset` degrees.
local function flightClearance(layout, offset)
	local ring = layout.station.plotRing
	local centre = layout.station.center
	local worst = math.huge
	for _, gate in layout.station.gates do
		local planet = layout.planets[gate.planetId]
		if planet then
			for i = 0, ring.count - 1 do
				local a = math.rad(offset + i * 360 / ring.count)
				local ox, oz = math.cos(a), math.sin(a) -- local +z, away from the station
				local rx, rz = math.sin(a), -math.cos(a) -- local +x
				local px, pz = centre.x + ox * ring.radius, centre.z + oz * ring.radius
				local function toLocal(x, z)
					local dx, dz = x - px, z - pz
					return dx * rx + dz * rz, dx * ox + dz * oz
				end
				local ax, az = toLocal(gate.pos.x, gate.pos.z)
				local bx, bz = toLocal(planet.center.x, planet.center.z)
				worst = math.min(worst, segmentToBox(ax, az, bx, bz, PLOT_W / 2, PLOT_D / 2))
				for k = 1, Catalog.constants.plotCubesPass do
					local x, z = cubeSpot(k)
					worst = math.min(worst, pointToSegment(x, z, ax, az, bx, bz) - PEDESTAL_RADIUS)
				end
			end
		end
	end
	return worst
end

-- The ring's rotation with the most room around the flight lines.
local function plotAngleOffset(layout)
	local best, bestClearance = 0, -math.huge
	local step = 360 / layout.station.plotRing.count
	for offset = 0, step - 0.25, 0.25 do
		local c = flightClearance(layout, offset)
		if c > bestClearance then
			best, bestClearance = offset, c
		end
	end
	return best, bestClearance
end

-- Lamp i's angle (radians), i from 0. The lamps follow the plot ring: a walkway axis always falls
-- midway between two lamps, so no pillar can stand in a walkway's mouth.
local function lampAngle(offset, i)
	local step = 360 / LAMP_COUNT
	return math.rad((offset + step / 2) % step + i * step)
end

-- The deck lamps to build for a ring turned by `offset`: { x, z, i }, i being the lamp's number.
local function lampSpots(layout, offset)
	local centre = layout.station.center
	local spots = {}
	for i = 0, LAMP_COUNT - 1 do
		local a = lampAngle(offset, i)
		local dx, dz = math.cos(a) * LAMP_RADIUS, math.sin(a) * LAMP_RADIUS
		local behindGate = false
		for _, gate in layout.station.gates do
			local g = math.rad(gate.angle)
			local along, across = dx * math.cos(g) + dz * math.sin(g), dx * math.sin(g) - dz * math.cos(g)
			behindGate = behindGate or (along > 0 and math.abs(across) < LAMP_GATE_CLEAR)
		end
		if not behindGate then
			table.insert(spots, { x = centre.x + dx, z = centre.z + dz, i = i })
		end
	end
	return spots
end
-- END plot placement

-- Neon this dark still glows, and keeps its colour and its round shape; near white it burns out.
local LAMP_COLOR, LAMP_LIGHT = C(88, 112, 136), C(200, 220, 245)

local function buildStation(root)
	local S = Layout.station
	local st = folder(root, "Station")
	local c = V(S.center)
	local hull = C(72, 80, 104)
	local deck = upCyl(st, CFrame.new(c.X, 497, c.Z), 6, S.deckRadius * 2, hull, M.Metal, { name = "Deck" })
	upCyl(st, CFrame.new(c.X, 500.1, c.Z), 0.2, 200, C(62, 70, 96), M.Concrete, { deco = true })
	-- inlays and rim trim
	ring(st, CFrame.new(c.X, 500.25, c.Z), 104, 72, 9.2, 0.15, 0.9, C(60, 170, 255), M.Neon, { deco = true })
	ring(st, CFrame.new(c.X, 500.25, c.Z), 80, 56, 9.2, 0.15, 0.6, C(150, 90, 255), M.Neon, { deco = true })
	ring(st, CFrame.new(c.X, 500.25, c.Z), 28, 36, 5.2, 0.15, 0.6, C(60, 220, 255), M.Neon, { deco = true })
	ring(st, CFrame.new(c.X, 501.1, c.Z), 109.2, 96, 7.3, 1.2, 1.4, C(70, 210, 255), M.Neon, { deco = true })
	ring(st, CFrame.new(c.X, 500.5, c.Z), 110.6, 96, 7.3, 1, 1.2, C(30, 36, 52), M.Metal, { deco = true })
	-- hull underside
	upCyl(st, CFrame.new(c.X, 491, c.Z), 10, 190, C(36, 42, 58), M.Metal, { collide = false })
	upCyl(st, CFrame.new(c.X, 481, c.Z), 12, 140, C(30, 35, 50), M.Metal, { collide = false })
	upCyl(st, CFrame.new(c.X, 470, c.Z), 12, 84, C(26, 30, 44), M.Metal, { collide = false })
	ball(st, CFrame.new(c.X, 462, c.Z), Vector3.new(70, 44, 70), C(34, 40, 56), M.Metal, { collide = false })
	ring(st, CFrame.new(c.X, 487, c.Z), 96, 40, 12, 1, 0.8, C(60, 170, 255), M.Neon, { deco = true })
	for i = 0, 11 do
		local a = i / 12 * TAU + 0.13
		local p1 = c + Vector3.new(math.cos(a) * 106, -2, math.sin(a) * 106)
		local p2 = c + Vector3.new(math.cos(a) * 58, -26, math.sin(a) * 58)
		part(st, CFrame.lookAt((p1 + p2) / 2, p2), Vector3.new(3.4, 3.4, (p1 - p2).Magnitude), C(40, 46, 62), M.Metal, { collide = false })
	end
	for i = 0, 5 do
		local a = i / 6 * TAU
		local p = c + Vector3.new(math.cos(a) * 62, -33, math.sin(a) * 62)
		upCyl(st, CFrame.new(p), 8, 7, C(34, 38, 52), M.Metal, { collide = false })
		upCyl(st, CFrame.new(p + Vector3.new(0, -4.2, 0)), 0.8, 5.4, C(90, 200, 255), M.Neon, { deco = true })
	end
	-- lamps
	for _, spot in lampSpots(Layout, (plotAngleOffset(Layout))) do
		local i = spot.i
		local p = Vector3.new(spot.x, c.Y, spot.z)
		local pole = upCyl(st, CFrame.new(p + Vector3.new(0, 2.5, 0)), 5, 0.7, C(36, 40, 56), M.Metal)
		-- the store lamp's arm reaches -X: turn it toward the middle of the station
		local lamp = place(st, CFrame.lookAt(p, c) * CFrame.Angles(0, -PI / 2, 0), "lamp")
		if lamp then
			pole.Transparency = 1 -- the old pillar stays as its collider
			pole.CastShadow = false
			eachOf(lamp, "BasePart", function(p)
				if p.Material == M.Neon then
					p.Color = LAMP_COLOR
				end
			end)
			eachOf(lamp, "Light", function(l)
				if i % 3 == 0 then
					l.Color, l.Brightness, l.Range = LAMP_LIGHT, 0.6, 26
				else
					l:Destroy()
				end
			end)
		else
			local bulb = ball(st, CFrame.new(p + Vector3.new(0, 5.4, 0)), Vector3.new(1.7, 1.7, 1.7), LAMP_COLOR, M.Neon, { deco = true })
			if i % 3 == 0 then
				light(bulb, LAMP_LIGHT, 0.6, 26)
			end
		end
	end
	-- spawn pad
	local pad = upCyl(st, CFrame.new(c.X, 500.5, c.Z), 1, S.pad.radius * 2, C(62, 70, 96), M.Metal, { name = "StationPad" })
	-- The pad cylinder is rotated (its X size is its height); TopY and Radius say what that means.
	tag(pad, "LandingPad", { PlanetId = "station", TopY = 501, Radius = S.pad.radius })
	ring(st, CFrame.new(c.X, 501.05, c.Z), 13.2, 28, 3.1, 0.15, 0.7, C(60, 220, 255), M.Neon, { deco = true })
	local spawn = Instance.new("SpawnLocation")
	spawn.Name = "StationSpawn"
	spawn.Anchored = true
	spawn.Shape = CYL
	spawn.Size = Vector3.new(0.4, 10, 10)
	spawn.CFrame = CFrame.new(c.X, 501.2, c.Z) * CFrame.Angles(0, 0, PI / 2)
	spawn.Color = C(40, 120, 220)
	spawn.Material = M.Neon
	spawn.Transparency = 0.45
	spawn.Neutral = true
	spawn.Duration = 0
	spawn.AllowTeamChangeOnTouch = false
	spawn.CanCollide = true
	spawn.Parent = st
	-- four lamps, turned so that the Star Arena is seen between two of them from everywhere on the pad
	local far = Layout.starArena.far
	for i = 0, 3 do
		local a = i / 4 * TAU + PI / 4 + math.atan2(far.z, far.x)
		local p = c + Vector3.new(math.cos(a) * 20, 0, math.sin(a) * 20)
		upCyl(st, CFrame.new(p + Vector3.new(0, 7, 0)), 14, 1.4, C(36, 42, 58), M.Metal)
		upCyl(st, CFrame.new(p + Vector3.new(0, 7, 0)), 13, 0.5, C(60, 200, 255), M.Neon, { deco = true })
		local cap = ball(st, CFrame.new(p + Vector3.new(0, 14.8, 0)), Vector3.new(1.1, 3.4, 1.1), LAMP_COLOR, M.Neon, { deco = true })
		light(cap, C(235, 240, 250), 0.6, 24)
	end
	local title = anchor(st, CFrame.new(c.X, 530, c.Z), nil, "TitleSign")
	sign(title, "SPACE STATION", 0, 48, 9, C(120, 215, 255), 300)

	-- shops
	local accents = { wing = C(255, 190, 70), pickaxe = C(255, 120, 90), upgrade = C(110, 255, 160), lab = C(120, 220, 255) }
	local tags = { wing = "WingShop", pickaxe = "PickaxeShop", upgrade = "UpgradeShop", lab = "Lab" }
	for key, spec in S.shops do
		buildBooth(st, tags[key], key, spec, accents[key])
	end
	buildAuraZone(st)
	buildTradingArea(st)
	buildBoards(st)
	buildAscensionGate(st)
	buildRecycler(st)
	buildCore(st)
	-- gates
	for _, g in S.gates do
		PortalBuilder.gate(st, g)
	end
	local arena = script.Parent:FindFirstChild("ArenaBuilder")
	if arena then
		require(arena).board(st)
	end
	return deck
end

---------------------------------------------------------------- plots
-- One plot: a platform on the ring, a walkway to the deck, an owner sign, a panel post and 12 cubes.
local function buildPlot(parent, i, angle, centre)
	local ringSpec = Layout.station.plotRing
	local rad = math.rad(angle)
	local pos = Vector3.new(centre.X + math.cos(rad) * ringSpec.radius, ringSpec.y, centre.Z + math.sin(rad) * ringSpec.radius)
	local base = CFrame.lookAt(pos, Vector3.new(centre.X, pos.Y, centre.Z))
	local function L(x, y, z)
		return base * CFrame.new(x, y, z)
	end
	local accent = Color3.fromHSV((i - 1) / 12, 0.55, 1)
	local model = Instance.new("Model")
	model.Name = "Plot" .. i
	local hull, dark = C(72, 80, 104), C(52, 58, 80)
	part(model, L(0, -1, 0), Vector3.new(PLOT_W, 2, PLOT_D), hull, M.Metal, { name = "Platform" })
	part(model, L(0, 0.05, 0), Vector3.new(PLOT_W - 4, 0.1, PLOT_D - 4), dark, M.Concrete, { deco = true })
	for _, s in { -1, 1 } do
		part(model, L(s * (PLOT_W / 2 - 0.5), 0.15, 0), Vector3.new(0.6, 0.3, PLOT_D), accent, M.Neon, { deco = true })
	end
	part(model, L(0, 0.15, PLOT_D / 2 - 0.5), Vector3.new(PLOT_W, 0.3, 0.6), accent, M.Neon, { deco = true })
	-- walkway from the deck rim to the platform front edge, a little overlap each end
	local wStart, wEnd = WALKWAY_FROM, ringSpec.radius - PLOT_D / 2 + 2
	local wLen = wEnd - wStart
	part(model, L(0, -0.5, -(ringSpec.radius - (wStart + wEnd) / 2)), Vector3.new(WALKWAY_W, 1, wLen), hull, M.Metal, { name = "Walkway" })
	for _, s in { -1, 1 } do
		part(model, L(s * (WALKWAY_W / 2 - 0.3), 0.1, -(ringSpec.radius - (wStart + wEnd) / 2)), Vector3.new(0.5, 0.2, wLen), accent, M.Neon, { deco = true })
	end
	-- owner sign: high over the plot. The arena's board floats before one of them; that one has it low, to be seen
	-- under the board, and beside the way in, over the panel post: in front of the cubes, and not in the owner's face
	local board = Layout.starArena.sign
	local apart = math.deg(math.atan2(board.z - centre.Z, board.x - centre.X)) - angle
	local low = math.abs((apart + 180) % 360 - 180) < 10
	local signPart = anchor(model, if low then L(18, 8.6, -16) else L(0, 22, 6), nil, "SignPart")
	sign(signPart, "Empty plot", 0, if low then 24 else 28, if low then 3.4 else 4.5, accent, 160, "OwnerSign")
	-- panel post with the prompt
	local panel = Layout.plotPanel
	local post = part(model, L(panel.x, 2, panel.z), Vector3.new(2, 4, 2), dark, M.Metal, { name = "PanelPost" })
	part(model, L(panel.x, 4.3, panel.z - 0.2) * CFrame.Angles(-0.35, 0, 0), Vector3.new(2.6, 1.6, 0.4), accent, M.Neon, { deco = true })
	prompt(post, "Open plot", "Plot panel", panel.reach)
	tag(post, "PlotPanel", { PlotIndex = i })
	-- the plate that pays out the plot's Coins
	local pay = Layout.plotPlate
	upCyl(model, L(pay.x, 0.2, pay.z), 0.3, pay.radius * 2 + 1, C(36, 42, 58), M.Metal, { deco = true, name = "CollectRim" })
	local payPlate = upCyl(model, L(pay.x, 0.3, pay.z), 0.3, pay.radius * 2, C(255, 190, 60), M.Neon, { deco = true, name = "CollectPlate" })
	tag(payPlate, "PlotPlate", { PlotIndex = i })
	-- cubes: two rows of six; the second row stands on taller pedestals and starts hidden
	local plate = storePlate()
	for k = 1, Catalog.constants.plotCubesPass do
		local x, z, pedH, row2 = cubeSpot(k)
		local function mark(p, shownT, solid)
			if row2 then
				p:SetAttribute("Row2", true)
				p:SetAttribute("Cube", k)
				p:SetAttribute("ShownT", shownT)
				p:SetAttribute("Solid", solid)
				p.Transparency = 1
				p.CanCollide = false
				p.CanQuery = false -- a hidden pedestal must not stop rays either
			end
		end
		local ped = upCyl(model, L(x, pedH / 2, z), pedH, PEDESTAL_RADIUS * 2, dark, M.Metal, { name = "Pedestal" .. k })
		ped:SetAttribute("Cube", k)
		if plate then
			ped.MaterialVariant = plate
			ped.Color = C(150, 160, 190) -- the plate's picture is multiplied by this
		end
		mark(ped, 0, true)
		-- built, not the store mesh: there are 144 pedestals, and its copies alone cost 197k
		-- triangles in the station's south view
		-- a smaller glow disc leaves the plated rim in sight
		-- darker than the plot's other lights: it must not outshine the wing over it
		local glow = upCyl(model, L(x, pedH + 0.05, z), 0.1, if plate then 4.2 else 5.6, accent:Lerp(C(0, 0, 0), 0.65), M.Neon, { deco = true, name = "PedestalGlow" .. k })
		mark(glow, 0, false)
		local cube = part(model, L(x, pedH + CUBE_SIZE / 2, z), Vector3.new(CUBE_SIZE, CUBE_SIZE, CUBE_SIZE), C(170, 215, 255), M.SmoothPlastic, { t = 0.85, collide = false, shadow = false, name = "Cube" .. k }) -- not Glass: it hides transparent things inside
		mark(cube, 0.85, false)
		tag(cube, "PlotCube", { PlotIndex = i, Cube = k })
	end
	-- upright, unrotated pivot at the plot centre
	model.PrimaryPart = anchor(model, base, nil, "Pivot")
	model:SetAttribute("PlotIndex", i)
	model.Parent = parent
	tag(model, "Plot", { PlotIndex = i })
	return model
end

local function buildPlotsInner(root)
	local ringSpec = Layout.station.plotRing
	local c = V(Layout.station.center)
	local plots = folder(root, "Plots")
	local offset = plotAngleOffset(Layout)
	for i = 1, math.min(ringSpec.count, Catalog.constants.plotCount) do
		buildPlot(plots, i, offset + (i - 1) * 360 / ringSpec.count, c)
	end
end

-- One plot failing must not stop the planets.
local function buildPlots(root)
	local ok, err = pcall(buildPlotsInner, root)
	if not ok then
		warn("World: could not build plots: " .. tostring(err))
	end
end

---------------------------------------------------------------- regions
-- Every region to build, in order: { id, kind = "station" | "planet" | "hidden" | "arena" }.
local function regionList(layout)
	local list = { { id = "station", kind = "station" } }
	for _, id in layout.placeOrder do
		local place = layout.places[id]
		if not place.soon then
			table.insert(list, { id = id, kind = place.kind })
		end
	end
	return list
end

-- The station's gate to a planet that is not there.
local function removeGate(root, planetId)
	for _, d in root:GetDescendants() do
		if d:GetAttribute("PlanetId") == planetId and (CollectionService:HasTag(d, "PlanetGate") or CollectionService:HasTag(d, "ComingSoonGate")) then
			d:Destroy()
		end
	end
end

function World.start()
	local old = Workspace:FindFirstChild("World")
	if old then
		old:Destroy()
	end
	setupLighting()
	local root = Instance.new("Folder")
	root.Name = "World"
	local placeBuilder = script.Parent:FindFirstChild("PlaceBuilder")
	local arenaBuilder = script.Parent:FindFirstChild("ArenaBuilder")
	local build = {
		station = function(region)
			buildStation(region)
			buildPlots(region)
		end,
		planet = PlanetBuilder.build,
		hidden = placeBuilder and function(region, id)
			require(placeBuilder).build(id, region, Parts.rest)
		end,
		arena = arenaBuilder and function(region)
			require(arenaBuilder).build(region)
		end,
	}
	for _, entry in regionList(Layout) do
		if not build[entry.kind] then
			continue -- its builder is not there
		end
		-- streamed in the default way, part by part: only what is near a player is on their client
		local region = Instance.new("Model")
		region.Name = entry.id
		-- The station is there at once, because players arrive on it. The others follow over the next seconds, a few
		-- milliseconds a frame, and each comes into the world when it is whole.
		if entry.kind == "station" then
			region.Parent = root
		end
		Parts.breathe(entry.kind ~= "station")
		-- one bad region must not take the others with it
		local ok, err = pcall(build[entry.kind], region, entry.id)
		if not ok then
			warn("World: could not build " .. entry.id .. ": " .. tostring(err))
			if entry.kind ~= "station" then -- half a station is better than none
				region:Destroy()
				removeGate(root, entry.id)
				continue
			end
		end
		region.Parent = root
		root.Parent = Workspace
	end
	Parts.breathe(false)
end

return World
