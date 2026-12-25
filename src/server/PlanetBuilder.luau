-- Builds one planet from its data: Layout (where things are), PlanetLooks (colours, materials, which
-- decoration) and Catalog (minerals). What only one planet has stands in its decoration module.
local Shared = game:GetService("ReplicatedStorage").Shared
local Catalog = require(Shared.Catalog)
local Layout = require(Shared.Layout)
local PlanetLooks = require(Shared.PlanetLooks)
local Ground = require(script.Parent.Ground)
local Parts = require(script.Parent.WorldParts)
local NodeBuilder = require(script.Parent.NodeBuilder)
local PortalBuilder = require(script.Parent.PortalBuilder)
local RegionBuilder = require(script.Parent.RegionBuilder)
local SpotBuilder = require(script.Parent.SpotBuilder)

local PlanetBuilder = {}

local PI = math.pi
local TAU = math.pi * 2
local C = Color3.fromRGB
local M = Enum.Material
local V, part, ball, upCyl, standing, light, sparkles = Parts.V, Parts.part, Parts.ball, Parts.upCyl, Parts.standing, Parts.light, Parts.sparkles
local sign, prompt, atomic, tag, folder, anchor, ring = Parts.sign, Parts.prompt, Parts.atomic, Parts.tag, Parts.folder, Parts.anchor, Parts.ring
local arc, place, eachOf = Parts.arc, Parts.place, Parts.eachOf

-- The planet's look with Roblox types.
local COLORS = { "top", "rock", "under", "accent", "accent2", "signCol", "labConcrete" }
local HEART_DRAWS = 1123 -- see PlanetBuilder.build
local function themeOf(planetId)
	local look = PlanetLooks.of(planetId)
	local theme = { name = Layout.places[planetId].name, topMat = M[look.topMat], rockMat = M[look.rockMat], deposit = look.deposit, patch = {} }
	for _, key in COLORS do
		theme[key] = C(table.unpack(look[key]))
	end
	theme.depositFloor = if look.depositFloor then C(table.unpack(look.depositFloor)) else theme.accent2:Lerp(C(0, 0, 0), 0.6)
	theme.arena = if look.arena then C(table.unpack(look.arena)) else theme.top:Lerp(C(20, 20, 30), 0.45)
	for i, color in look.patch do
		theme.patch[i] = C(table.unpack(color))
	end
	return theme
end

-- The ground itself is Terrain (Ground). Of parts are only what glows in its underside, eight rocks on its
-- edge, the loose rocks round it and its name.
local function buildLandmass(parent, id, P, theme, rand)
	local c = V(P.center)
	-- glowing veins on the boulders under the edge, so that they show from afar
	local boulders = Ground.body(id, Parts.restNow)
	for i = 1, Ground.rimBalls(id), 2 do
		local b = boulders[i]
		local middle = Vector3.new(b[1], b[2], b[3])
		local out = ((middle - c) * Vector3.new(1, 0, 1)).Unit
		local at = middle + (out + Vector3.new(0, 0.25, 0)).Unit * (b[4] - 1)
		local cf = CFrame.lookAt(at, middle) * CFrame.Angles(0, 0, rand:NextNumber(-0.7, 0.7))
		ball(parent, cf, Vector3.new(b[4] * 0.16, b[4] * rand:NextNumber(0.9, 1.3), 5), theme.accent, M.Neon, { deco = true })
	end
	local far = P.landRadius - 50
	for i = 1, 8 do
		local a = i / 8 * TAU + rand:NextNumber(-0.03, 0.03)
		local edge = P.relief.inside(math.cos(a) * far, math.sin(a) * far) + far - 6
		local x, z = c.X + math.cos(a) * edge, c.Z + math.sin(a) * edge
		local s = rand:NextNumber(26, 40)
		local cf = CFrame.new(x, Layout.groundHeight(id, x, z), z) * CFrame.Angles(rand:NextNumber(-0.5, 0.5), rand:NextNumber(0, TAU), rand:NextNumber(-0.5, 0.5))
		local rock = ball(parent, cf, Vector3.new(s, s * 0.7, s * rand:NextNumber(0.7, 1.1)), theme.rock, theme.rockMat, { collide = false })
		tag(rock, "PlanetRim", { PlanetId = id }) -- tells SkyView that the edge is loaded all round
	end
	-- floating rocks around the island
	for i = 1, 22 do
		local a = rand:NextNumber(0, TAU)
		local d = rand:NextNumber(P.landRadius + 30, P.landRadius + 210)
		local s = rand:NextNumber(12, 46)
		local cf = CFrame.new(c.X + math.cos(a) * d, c.Y + rand:NextNumber(-90, 100), c.Z + math.sin(a) * d) * CFrame.Angles(rand:NextNumber(0, PI), rand:NextNumber(0, PI), 0)
		ball(parent, cf, Vector3.new(s, s * 0.6, s * 0.85), theme.rock, theme.rockMat, { collide = false })
	end
	-- planet label visible from far away
	local lbl = anchor(parent, CFrame.new(c.X, c.Y + 200, c.Z), nil, "PlanetLabel")
	sign(lbl, theme.name:upper(), 0, 190, 33, theme.signCol, P.landRadius + 900) -- not visible from the other planet or the station
end

local function buildPad(parent, id, P, theme)
	local p = V(P.pad.pos)
	local pad = upCyl(parent, CFrame.new(p.X, p.Y + 0.5, p.Z), 1, P.pad.radius * 2, C(62, 68, 92), M.Metal, { name = "LandingPad" })
	ring(parent, CFrame.new(p.X, p.Y + 1.05, p.Z), P.pad.radius - 1, 28, 3.2, 0.15, 0.7, theme.accent2, M.Neon, { deco = true })
	ring(parent, CFrame.new(p.X, p.Y + 0.4, p.Z), P.pad.radius + 0.4, 28, 3.3, 0.8, 0.8, theme.accent, M.Neon, { deco = true })
	for i = 0, 3 do
		local a = i / 4 * TAU + PI / 4
		local q = p + Vector3.new(math.cos(a) * (P.pad.radius + 3), 0, math.sin(a) * (P.pad.radius + 3))
		upCyl(parent, CFrame.new(q + Vector3.new(0, 4, 0)), 8, 1.2, C(36, 40, 56), M.Metal)
		local b = ball(parent, CFrame.new(q + Vector3.new(0, 8.6, 0)), Vector3.new(2, 2, 2), theme.accent2, M.Neon, { deco = true })
		light(b, theme.accent2, 0.4, 30)
	end
	-- The pad cylinder is rotated (its X size is its height); TopY and Radius say what that means.
	tag(pad, "LandingPad", { PlanetId = id, TopY = p.Y + 1, Radius = P.pad.radius })
	return pad
end

-- The alien's parts that stop the camera: it passes through parts without collision, and through
-- invisible ones. Both sit about where the collider already stops players, so nobody snags on them.
local MERCHANT_BLOCKERS = { Torso = true, Head = true }

-- Stands the imported alien with its feet at `feet`, whatever its pivot is, with a simple solid
-- collider the size of the robed figure for players. False when there is no such model.
local function standMerchant(model, feet)
	local alien = place(model, feet, "alien_merchant")
	if not alien then
		return false
	end
	local box, size = alien:GetBoundingBox()
	alien:PivotTo(alien:GetPivot() + (feet.Position + Vector3.new(0, size.Y / 2, 0) - box.Position))
	eachOf(alien, "BasePart", function(p)
		p.Anchored = true
		p.CanCollide = MERCHANT_BLOCKERS[p.Name] == true
		p.CanQuery = p.CanCollide
		p.CanTouch = false
	end)
	upCyl(model, feet * CFrame.new(0, 2.5, 0), 5, 2.8, C(70, 40, 90), M.Fabric, { t = 1, shadow = false, name = "MerchantCollider" })
	return true
end

local function buildMerchant(parent, id, P, theme)
	local pos = V(P.merchant.pos)
	local base = CFrame.lookAt(pos, V(P.pad.pos) * Vector3.new(1, 0, 1) + Vector3.new(0, pos.Y, 0))
	local function L(x, y, z)
		return base * CFrame.new(x, y, z)
	end
	local model = Instance.new("Model")
	model.Name = "Merchant"
	local metal = C(48, 52, 70)
	local floor = upCyl(model, L(0, 0.3, 0), 0.6, 17, C(34, 38, 52), M.Metal)
	ring(model, L(0, 0.65, 0), 8.2, 20, 2.6, 0.15, 0.5, theme.accent2, M.Neon, { deco = true })
	for i = 0, 4 do
		local ang = -0.8 + i / 4 * 1.6
		local wp = L(math.sin(ang) * 5.2, 1.6, -math.cos(ang) * 5.2).Position
		part(model, CFrame.lookAt(wp, L(0, 1.6, 0).Position), Vector3.new(3.4, 3.2, 1.3), metal, M.Metal)
		part(model, CFrame.lookAt(wp + Vector3.new(0, 1.65, 0), L(0, 3.25, 0).Position), Vector3.new(3.5, 0.2, 1.5), theme.accent2, M.Neon, { deco = true })
	end
	-- awning: tilted slabs
	part(model, L(0, 9.6, 3.2) * CFrame.Angles(-0.28, 0, 0), Vector3.new(15, 0.6, 11), C(40, 44, 62), M.Metal)
	part(model, L(0, 9.1, -2.2) * CFrame.Angles(-0.28, 0, 0), Vector3.new(15, 0.3, 0.6), theme.accent2, M.Neon, { deco = true })
	for _, s in { -1, 1 } do
		upCyl(model, L(s * 6.5, 4.5, 6.5), 9, 0.8, metal, M.Metal)
	end
	-- the merchant: our own alien (StoreAssets.alien_merchant, front -Z), or a robed figure
	if not standMerchant(model, L(0, 0.6, 2.2)) then
		upCyl(model, L(0, 2.8, 2.2), 5, 2.8, C(70, 40, 90), M.Fabric)
		ball(model, L(0, 5.9, 2.2), Vector3.new(2.3, 2.3, 2.3), C(215, 215, 225), M.SmoothPlastic)
		part(model, L(0, 6.0, 1.15), Vector3.new(1.7, 0.45, 0.3), theme.accent2, M.Neon, { deco = true })
		part(model, L(0, 4.6, 2.2), Vector3.new(3.4, 0.5, 2.2), theme.accent, M.Neon, { deco = true })
	end
	-- ore on the counter and crates
	local oreCols = { theme.accent, theme.accent2, C(240, 240, 250) }
	for i = 1, 3 do
		ball(model, L(-1.6 + i * 1.2, 3.55, -4.3), Vector3.new(1.0, 1.0, 1.0), oreCols[i], M.Neon, { deco = true })
	end
	part(model, L(-5.5, 1, 4.5) * CFrame.Angles(0, 0.4, 0), Vector3.new(2.4, 2, 2.4), C(80, 72, 90), M.Metal)
	part(model, L(5.2, 0.8, 4.6) * CFrame.Angles(0, -0.5, 0), Vector3.new(2, 1.6, 2), C(80, 72, 90), M.Metal)
	light(floor, theme.accent2, 0.5, 28)
	local trigger = anchor(model, L(0, 3, -3.2), Vector3.new(4, 5, 3), "PromptPart")
	prompt(trigger, "Sell", "Merchant", 12)
	local sp = anchor(model, L(0, 13.5, 2), nil, "SignPart")
	sign(sp, "MERCHANT", 0, 13, 3, theme.accent2, 90)
	model.PrimaryPart = anchor(model, base, nil, "Pivot")
	atomic(model) -- merchant
	model.Parent = parent
	tag(model, "Merchant", { PlanetId = id })
end

local function buildArena(parent, id, P, theme)
	local c = V(P.arena.center)
	local h = P.arena.height
	local arena = upCyl(parent, CFrame.new(c.X, c.Y + h / 2, c.Z), h, P.arena.radius * 2, theme.arena, M.Metal, { name = "Arena" })
	tag(arena, "Arena", { PlanetId = id, Radius = P.arena.radius, TopY = c.Y + h })
	local y = c.Y + h + 0.06
	ring(parent, CFrame.new(c.X, y, c.Z), P.arena.radius - 1, 64, 7.2, 0.1, 1.3, theme.accent, M.Neon, { deco = true })
	ring(parent, CFrame.new(c.X, y, c.Z), 50, 44, 7.3, 0.1, 0.6, theme.accent2, M.Neon, { deco = true })
	ring(parent, CFrame.new(c.X, y, c.Z), 26, 24, 6.9, 0.1, 0.6, theme.accent, M.Neon, { deco = true })
	-- sigil spokes
	for i = 0, 7 do
		local a = i / 8 * TAU
		local p = c + Vector3.new(math.cos(a) * 38, 0, math.sin(a) * 38)
		part(parent, CFrame.lookAt(Vector3.new(p.X, y, p.Z), Vector3.new(c.X, y, c.Z)), Vector3.new(0.6, 0.1, 24), theme.accent2, M.Neon, { deco = true })
	end
	-- pylons around the edge, rotated so none stands next to the summoning device
	local dev = V(P.device.pos)
	local a0 = math.atan2(dev.Z - c.Z, dev.X - c.X) + PI / 8
	for i = 0, 7 do
		local a = a0 + i / 8 * TAU
		local p = c + Vector3.new(math.cos(a) * (P.arena.radius + 4), 0, math.sin(a) * (P.arena.radius + 4))
		local gy = c.Y
		local lean = CFrame.Angles(0, -a, 0) * CFrame.Angles(0, 0, 0.12)
		local foot = Vector3.new(p.X, gy - 1, p.Z)
		standing(parent, foot, lean, 20, 3.4, theme.rock:Lerp(C(10, 10, 20), 0.3), theme.rockMat)
		local tipPos = foot + (lean * CFrame.new(0, 20.5, 0)).Position -- on the pylon's top
		local tip = ball(parent, CFrame.new(tipPos), Vector3.new(3, 3, 3), theme.accent, M.Neon, { deco = true })
		if i % 2 == 0 then
			light(tip, theme.accent, 2.5, 40)
		end
	end
end

local function buildDevice(parent, id, P, theme)
	local pos = V(P.device.pos)
	local model = Instance.new("Model")
	model.Name = "SummonDevice"
	local function L(x, y, z)
		return CFrame.new(pos.X + x, pos.Y + y, pos.Z + z)
	end
	local metal = C(34, 38, 54)
	local baseP = upCyl(model, L(0, 0.9, 0), 1.8, 14, metal, M.Metal, { name = "Base" })
	ring(model, L(0, 1.85, 0), 6.4, 20, 2.1, 0.15, 0.6, theme.accent, M.Neon, { deco = true })
	-- the store monument in the middle, with the orb over it; or three struts around the orb
	local monument = place(model, L(0, 1.8, 0), "boss_device")
	local orb
	if monument then
		orb = ball(model, L(0, 14.6, 0), Vector3.new(2.8, 2.8, 2.8), theme.accent2, M.Neon, { collide = false, name = "Orb" })
	else
		for i = 0, 2 do
			local a = i / 3 * TAU
			local lean = CFrame.Angles(0, -a, 0) * CFrame.Angles(0, 0, -0.25)
			local foot = Vector3.new(pos.X + math.cos(a) * 4.5, pos.Y + 1.6, pos.Z + math.sin(a) * 4.5)
			standing(model, foot, lean, 11, 1.2, metal, M.Metal)
			ball(model, CFrame.new(foot + (lean * CFrame.new(0, 11.4, 0)).Position), Vector3.new(1.8, 1.8, 1.8), theme.accent2, M.Neon, { deco = true }) -- on the strut tip
		end
		orb = ball(model, L(0, 9, 0), Vector3.new(4.4, 4.4, 4.4), theme.accent2, M.Neon, { collide = false, name = "Orb" })
		ball(model, L(0, 9, 0), Vector3.new(7.2, 7.2, 7.2), C(210, 235, 255), M.Glass, { t = 0.65, deco = true })
	end
	arc(model, L(0, 9, 0) * CFrame.Angles(PI / 2, 0, 0), 5.2, 0, TAU, 16, Vector3.new(2.1, 0.5, 0.6), theme.accent, M.Neon, { deco = true })
	-- round the monument the second ring tilts off the flat one; on its own it stands upright
	local tilt = if monument then PI / 2 + 0.3 else 0.3
	arc(model, L(0, 9, 0) * CFrame.Angles(tilt, 0, 0), 5.6, 0, TAU, 16, Vector3.new(2.2, 0.35, 0.5), theme.accent2, M.Neon, { deco = true })
	light(orb, theme.accent2, 3, 40)
	sparkles(orb, theme.accent2, 12, 4, 3, 0.4)
	prompt(baseP, "Deposit crystals", "Summoning Device", 16)
	sign(baseP, string.format("Energy 0 / %d", Catalog.constants.energyToSummon), if monument then 17.5 else 15, 14, 3, theme.accent2, 160, "Progress")
	local anc = anchor(model, L(0, 29, 0), nil, "TitleAnchor")
	sign(anc, "SUMMONING DEVICE", 0, 18, 3, theme.signCol, 160, "Title")
	model.PrimaryPart = anchor(model, CFrame.new(pos), nil, "Pivot")
	atomic(model) -- device
	model.Parent = parent
	tag(model, "SummonDevice", { PlanetId = id })
end

-- Neutral decoration for a planet with no look of its own: scattered rocks.
local function buildPlainDecor(parent, id, P, theme, rand)
	local placed, tries = 0, 0
	while placed < 60 and tries < 4000 do
		tries += 1
		local a = rand:NextNumber(0, TAU)
		local d = rand:NextNumber(40, P.landRadius - 12)
		local x, z = P.center.x + math.cos(a) * d, P.center.z + math.sin(a) * d
		if Layout.isClear(id, x, z, 8) then
			local sz = rand:NextNumber(4, 12)
			ball(parent, CFrame.new(x, P.groundY + sz * 0.15, z) * CFrame.Angles(0, rand:NextNumber(0, PI), 0), Vector3.new(sz, sz * 0.6, sz * 0.8), theme.rock, theme.rockMat)
			placed += 1
		end
	end
end

function PlanetBuilder.build(region, id)
	local P = Layout.planets[id]
	Layout.prepare(id, nil, Parts.rest)
	local look, theme = PlanetLooks.of(id), themeOf(id)
	local rand = Random.new(P.seed.x * 7 + 11)
	buildLandmass(folder(region, "Landmass"), id, P, theme, Random.new(P.seed.x * 7 + 12))
	-- what stands in the heartland keeps the places it had when the ground was built from parts, with so many draws
	for _ = 1, HEART_DRAWS do
		rand:NextNumber()
	end
	local decor = folder(region, "Decor")
	buildPad(region, id, P, theme)
	PortalBuilder.home(region, id)
	buildMerchant(region, id, P, theme)
	buildArena(region, id, P, theme)
	buildDevice(region, id, P, theme)
	SpotBuilder.build(region, id, P, theme, rand)
	-- its decoration fills the heartland only: to it that is the whole planet
	local heart = table.clone(P)
	heart.landRadius = P.heartRadius
	if look.decor then
		require(script.Parent[look.decor]).build(decor, id, heart, theme, rand)
	else
		buildPlainDecor(decor, id, heart, theme, rand)
	end
	-- mining field
	local nodes = folder(region, "Nodes")
	local mats = Catalog.planets[id].minerals
	local nrand = Random.new(P.seed.z + 99)
	for _, tier in { "common", "uncommon", "special" } do
		for _, p in P.nodes[tier] do
			NodeBuilder.node(nodes, id, mats[tier], p, nrand, false)
		end
	end
	for _, p in P.nodes.energy do
		NodeBuilder.energyNode(nodes, id, p, nrand)
	end
	RegionBuilder.build(region, id, P, theme)
end

return PlanetBuilder
