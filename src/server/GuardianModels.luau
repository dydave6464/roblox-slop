-- The bodies of the guardians: our own models, imported into StoreAssets, or until then ones built here from
-- parts. A new guardian works without a builder of its own: it gets the plain one.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local BossRig = require(ReplicatedStorage.Shared.BossRig)
local WorldLight = require(ReplicatedStorage.Shared.WorldLight)

local GuardianModels = {}

local function part(model, class, size, cf, color, material, transparency)
	local p = Instance.new(class)
	p.Anchored = true
	p.CanCollide = false
	p.CanTouch = false
	p.CastShadow = false
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = material
	p.Transparency = transparency or 0
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = model
	return p
end

-- A pointed blade (two wedges back to back) standing on cf, pointing along cf's +Y.
local function shard(model, cf, w, len, color, material, transparency)
	local mid = cf * CFrame.new(0, len / 2, 0)
	local size = Vector3.new(w, len, w * 0.5)
	part(model, "WedgePart", size, mid * CFrame.new(0, 0, -w * 0.25), color, material, transparency)
	part(model, "WedgePart", size, mid * CFrame.Angles(0, math.pi, 0) * CFrame.new(0, 0, -w * 0.25), color, material, transparency)
end

local function glow(p, color, brightness, range)
	local l = Instance.new("PointLight")
	l.Color = color
	l.Brightness = brightness
	l.Range = range
	l.Shadows = false
	l.Parent = p
end

local function newModel(name)
	local model = Instance.new("Model")
	model.Name = name
	local root = Instance.new("Part")
	root.Name = "Root"
	root.Size = Vector3.new(1, 1, 1)
	root.Transparency = 1
	root.Anchored = true
	root.CanCollide = false
	root.CanTouch = false
	root.CanQuery = false
	root.CFrame = CFrame.new()
	root.Parent = model
	model.PrimaryPart = root
	return model
end

-- Local origin = the body centre, front = -Z, feet at -height/2.
local function buildGolem()
	local model = newModel("Crystal Golem")
	local rock = Color3.fromRGB(62, 54, 112)
	local rockDark = Color3.fromRGB(40, 34, 78)
	local crystal = Color3.fromRGB(120, 205, 255)
	local crystalDeep = Color3.fromRGB(150, 110, 255)
	local core = Color3.fromRGB(190, 250, 255)
	for _, s in { -1, 1 } do
		part(model, "Part", Vector3.new(7, 12, 8), CFrame.new(s * 6, -9, 0) * CFrame.Angles(0, 0, s * 0.08), rock, Enum.Material.Slate)
		part(model, "WedgePart", Vector3.new(9, 3, 12), CFrame.new(s * 6.5, -13.5, -1.5), rockDark, Enum.Material.Slate)
		shard(model, CFrame.new(s * 8, -4, -3) * CFrame.Angles(-0.5, 0, s * -0.5), 3, 8, crystal, Enum.Material.Glass, 0.1)
		-- shoulders and arms
		shard(model, CFrame.new(s * 12, 6, 0) * CFrame.Angles(0, 0, s * -0.7), 6, 14, crystal, Enum.Material.Glass, 0.1)
		shard(model, CFrame.new(s * 10, 7, -2) * CFrame.Angles(-0.3, 0, s * -1.1), 4, 10, crystalDeep, Enum.Material.Glass, 0.1)
		part(model, "Part", Vector3.new(5, 15, 5), CFrame.new(s * 14, -1, 0) * CFrame.Angles(0, 0, s * 0.12), rock, Enum.Material.Slate)
		shard(model, CFrame.new(s * 15, -8, -2) * CFrame.Angles(math.pi, 0, 0), 5, 9, crystal, Enum.Material.Glass, 0.1)
		shard(model, CFrame.new(s * 16.5, -7, 1) * CFrame.Angles(math.pi + 0.4, 0, s * 0.5), 3.5, 7, crystalDeep, Enum.Material.Glass, 0.1)
	end
	part(model, "Part", Vector3.new(20, 13, 13), CFrame.new(0, 1, 0), rock, Enum.Material.Slate)
	part(model, "WedgePart", Vector3.new(20, 6, 13), CFrame.new(0, -6.5, 0) * CFrame.Angles(math.pi, 0, 0), rockDark, Enum.Material.Slate)
	-- chest plates
	for i = -1, 1 do
		shard(model, CFrame.new(i * 6, 5, -6.5) * CFrame.Angles(-1.0, 0, i * 0.3), 4, 9, crystal, Enum.Material.Glass, 0.1)
	end
	-- back crystals
	for i = -2, 2 do
		shard(model, CFrame.new(i * 4, 6, 6.5) * CFrame.Angles(0.6 + math.abs(i) * 0.1, 0, i * 0.25), 4.5, 13 - math.abs(i) * 2, crystalDeep, Enum.Material.Glass, 0.1)
	end
	-- head
	part(model, "Part", Vector3.new(8, 6, 8), CFrame.new(0, 11, -1), rockDark, Enum.Material.Slate)
	for _, s in { -1, 1 } do
		shard(model, CFrame.new(s * 2.5, 13, -1) * CFrame.Angles(0, 0, s * -0.35), 2.5, 7, crystal, Enum.Material.Glass, 0.1)
		part(model, "Part", Vector3.new(1.8, 0.8, 0.6), CFrame.new(s * 2, 11.5, -5.1), core, Enum.Material.Neon)
	end
	-- glowing core
	local c = part(model, "Part", Vector3.new(6, 6, 6), CFrame.new(0, 2, -6.6), core, Enum.Material.Neon)
	c.Shape = Enum.PartType.Ball
	c.Name = "Core"
	glow(c, core, 1.2, 20)
	local halo = part(model, "Part", Vector3.new(8.5, 8.5, 8.5), CFrame.new(0, 2, -6.6), crystal, Enum.Material.Glass, 0.6)
	halo.Shape = Enum.PartType.Ball
	return model
end

local function buildTitan()
	local model = newModel("Lava Titan")
	local basalt = Color3.fromRGB(38, 36, 42)
	local basaltLight = Color3.fromRGB(58, 54, 60)
	local lava = Color3.fromRGB(255, 110, 30)
	local lavaHot = Color3.fromRGB(255, 190, 70)
	for _, s in { -1, 1 } do
		part(model, "Part", Vector3.new(9, 16, 10), CFrame.new(s * 7, -12, 0) * CFrame.Angles(0, 0, s * 0.06), basalt, Enum.Material.Basalt)
		part(model, "WedgePart", Vector3.new(11, 4, 14), CFrame.new(s * 7.5, -18, -2), basaltLight, Enum.Material.Basalt)
		part(model, "Part", Vector3.new(0.7, 12, 0.5), CFrame.new(s * 7 + s * 0.5, -12, -5.2) * CFrame.Angles(0, 0, s * 0.1), lava, Enum.Material.Neon)
		-- shoulders, arms, fists
		part(model, "Part", Vector3.new(12, 8, 12), CFrame.new(s * 16, 12, 0) * CFrame.Angles(0, 0, s * -0.25), basaltLight, Enum.Material.Basalt)
		shard(model, CFrame.new(s * 16, 15, 0) * CFrame.Angles(0, 0, s * -0.6), 6, 13, basalt, Enum.Material.Basalt)
		shard(model, CFrame.new(s * 20, 13, -2) * CFrame.Angles(-0.2, 0, s * -1.1), 4, 10, basalt, Enum.Material.Basalt)
		part(model, "Part", Vector3.new(7, 20, 7), CFrame.new(s * 18, 0, 0) * CFrame.Angles(0, 0, s * 0.15), basalt, Enum.Material.Basalt)
		part(model, "Part", Vector3.new(0.6, 14, 0.5), CFrame.new(s * 18, 1, -3.6) * CFrame.Angles(0, 0, s * 0.15), lava, Enum.Material.Neon)
		part(model, "Part", Vector3.new(10, 9, 10), CFrame.new(s * 19, -12, 0), basaltLight, Enum.Material.Basalt)
		shard(model, CFrame.new(s * 19, -17, -3) * CFrame.Angles(math.pi, 0, 0), 4, 8, lavaHot, Enum.Material.Neon)
	end
	part(model, "Part", Vector3.new(18, 6, 12), CFrame.new(0, -3, 0), basalt, Enum.Material.Basalt)
	part(model, "Part", Vector3.new(26, 18, 15), CFrame.new(0, 7, 0), basalt, Enum.Material.Basalt)
	part(model, "WedgePart", Vector3.new(26, 5, 15), CFrame.new(0, 17.5, 0), basaltLight, Enum.Material.Basalt)
	-- lava cracks on the chest and belly
	local cracks = {
		{ 0, 7, 0.8, 16, 0 },
		{ -5, 9, 0.6, 9, 0.5 },
		{ 5, 6, 0.6, 10, -0.5 },
		{ -9, 4, 0.5, 8, -0.3 },
		{ 9, 11, 0.5, 7, 0.4 },
		{ 0, -2.5, 4, 0.5, 0 },
	}
	for _, k in cracks do
		part(model, "Part", Vector3.new(k[3], k[4], 0.5), CFrame.new(k[1], k[2], -7.7) * CFrame.Angles(0, 0, k[5]), lava, Enum.Material.Neon)
	end
	local core = part(model, "Part", Vector3.new(5, 5, 5), CFrame.new(0, 8, -7.9), lavaHot, Enum.Material.Neon)
	core.Shape = Enum.PartType.Ball
	core.Name = "Core"
	glow(core, lava, 1.4, 24)
	-- back spikes
	for i = -2, 2 do
		shard(model, CFrame.new(i * 5, 13, 7.5) * CFrame.Angles(0.7, 0, i * 0.2), 5, 14 - math.abs(i) * 2, basalt, Enum.Material.Basalt)
	end
	-- head, horns, eyes
	part(model, "Part", Vector3.new(10, 8, 10), CFrame.new(0, 17.5, -1), basaltLight, Enum.Material.Basalt)
	for _, s in { -1, 1 } do
		shard(model, CFrame.new(s * 4, 20, -1) * CFrame.Angles(0, 0, s * -0.5), 3.5, 11, basalt, Enum.Material.Basalt)
		part(model, "Part", Vector3.new(2.4, 0.8, 0.6), CFrame.new(s * 2.6, 18, -6.1) * CFrame.Angles(0, 0, s * -0.3), lavaHot, Enum.Material.Neon)
	end
	part(model, "Part", Vector3.new(5, 0.5, 0.5), CFrame.new(0, 15.2, -6.1), lava, Enum.Material.Neon)
	return model
end

-- A tall, stooped knight of ice in old armour: antlers, a cloak of icicles, a blade grown on its right arm.
local function buildFrost()
	local model = newModel("Frost Guardian")
	local steel, dark = Color3.fromRGB(61, 77, 104), Color3.fromRGB(28, 38, 58)
	local ice, deep = Color3.fromRGB(150, 205, 240), Color3.fromRGB(62, 128, 196)
	local cold = Color3.fromRGB(20, 150, 235)
	local function limb(from, to, w, color, material)
		local cf = CFrame.lookAt((from + to) / 2, to, Vector3.zAxis)
		part(model, "Part", Vector3.new(w, w, (to - from).Magnitude + w * 0.4), cf, color, material)
	end
	for _, s in { -1, 1 } do
		-- thin legs, plated below the knee
		limb(Vector3.new(s * 3.4, -5, 1), Vector3.new(s * 4.6, -14, -1), 3, dark, Enum.Material.Metal)
		limb(Vector3.new(s * 4.6, -14, -1), Vector3.new(s * 4.8, -23, 1), 3.8, steel, Enum.Material.Metal)
		part(model, "WedgePart", Vector3.new(5, 2.4, 8), CFrame.new(s * 4.8, -23.8, -1.4), steel, Enum.Material.Metal)
		shard(model, CFrame.new(s * 4.6, -14, -3) * CFrame.Angles(-0.4, 0, 0), 2.4, 5, ice, Enum.Material.Glass, 0.1)
		-- shoulder plates with ice on them, arms
		part(model, "Part", Vector3.new(8, 4, 9), CFrame.new(s * 9.5, 12, -2) * CFrame.Angles(0, 0, s * -0.4), steel, Enum.Material.Metal)
		shard(model, CFrame.new(s * 9.5, 13.5, -1) * CFrame.Angles(0, 0, s * -0.5), 4, 10, ice, Enum.Material.Glass, 0.1)
		shard(model, CFrame.new(s * 12, 12.5, 0) * CFrame.Angles(0.2, 0, s * -0.95), 3, 7, deep, Enum.Material.Glass, 0.1)
		limb(Vector3.new(s * 10, 10, -2), Vector3.new(s * 13, 0, 0), 3.2, dark, Enum.Material.Metal)
		limb(Vector3.new(s * 13, 0, 0), Vector3.new(s * 13, -10, -4), 3.8, steel, Enum.Material.Metal)
		-- antlers
		shard(model, CFrame.new(s * 2, 17.5, -7) * CFrame.Angles(0.35, 0, s * -0.7), 1.6, 9, ice, Enum.Material.Glass, 0.05)
		shard(model, CFrame.new(s * 5, 20, -6) * CFrame.Angles(0.1, 0, s * -0.1), 1.2, 5, ice, Enum.Material.Glass, 0.05)
		part(model, "Part", Vector3.new(1.7, 0.6, 0.5), CFrame.new(s * 1.4, 14.9, -11.1) * CFrame.Angles(0, 0, s * 0.25), cold, Enum.Material.Neon)
	end
	-- hips, narrow waist, chest bent forward, a light behind the breastplate
	part(model, "Part", Vector3.new(9, 4, 6), CFrame.new(0, -4.5, 1), steel, Enum.Material.Metal)
	part(model, "Part", Vector3.new(5, 7, 4.4), CFrame.new(0, 0.5, 1) * CFrame.Angles(-0.1, 0, 0), dark, Enum.Material.Metal)
	part(model, "Part", Vector3.new(16, 10, 9), CFrame.new(0, 8, -1) * CFrame.Angles(-0.3, 0, 0), steel, Enum.Material.Metal)
	local core = part(model, "Part", Vector3.new(4.2, 4.2, 4.2), CFrame.new(0, 7, -5.6), cold, Enum.Material.Neon)
	core.Shape = Enum.PartType.Ball
	core.Name = "Core"
	glow(core, Color3.fromRGB(110, 210, 255), 1.4, 24)
	for _, s in { -1, 1 } do
		shard(model, CFrame.new(s * 2.4, 3.5, -5.6) * CFrame.Angles(-0.2, 0, s * -0.3), 2.2, 8, deep, Enum.Material.Glass, 0.15)
	end
	-- head, low between the shoulders, with a crown of icicles
	part(model, "Part", Vector3.new(6, 6.5, 6.5), CFrame.new(0, 14.5, -7.6), dark, Enum.Material.Metal)
	part(model, "WedgePart", Vector3.new(5, 3, 3), CFrame.new(0, 11.4, -9.6) * CFrame.Angles(math.pi, 0, 0), steel, Enum.Material.Metal)
	for i = -1, 1 do
		shard(model, CFrame.new(i * 1.8, 17.5, -8.5) * CFrame.Angles(-0.1, 0, i * -0.25), 1.6, 6.5 - math.abs(i) * 1.6, ice, Enum.Material.Glass, 0.05)
	end
	-- cloak: long icicles hanging from the shoulders behind
	for i = -3, 3 do
		shard(model, CFrame.new(i * 2.7, 11, 4.4) * CFrame.Angles(math.pi - 0.12, 0, i * -0.05), 3.4, 27 - math.abs(i) * 2.6, if i % 2 == 0 then deep else ice, Enum.Material.Glass, 0.15)
	end
	-- the blade on the right arm (its right is +X), the left hand's claws
	shard(model, CFrame.new(13, -8, -4) * CFrame.Angles(math.pi + 0.55, 0, 0), 6.5, 19, deep, Enum.Material.Glass, 0.05)
	shard(model, CFrame.new(13, -8.5, -5) * CFrame.Angles(math.pi + 0.55, 0, 0), 2, 15, cold, Enum.Material.Neon)
	for i = -1, 1 do
		shard(model, CFrame.new(-13 + i * 1.4, -10.5, -4.5) * CFrame.Angles(math.pi + 0.3, 0, i * 0.2), 1.2, 5, ice, Enum.Material.Glass, 0.05)
	end
	return model
end

-- A swamp beast on four legs with five necks: the tallest in the middle, horned; acid shows through its
-- throats and its chest, the tail lies behind it.
local function buildHydra()
	local model = newModel("Blight Hydra")
	local hide, dark = Color3.fromRGB(62, 48, 72), Color3.fromRGB(42, 34, 52)
	local bone, maw = Color3.fromRGB(150, 140, 112), Color3.fromRGB(110, 36, 140)
	local acid = Color3.fromRGB(80, 190, 10)
	local slate, neon, smooth = Enum.Material.Slate, Enum.Material.Neon, Enum.Material.SmoothPlastic
	local function limb(from, to, w, color, material)
		local cf = CFrame.lookAt((from + to) / 2, to, Vector3.xAxis)
		part(model, "Part", Vector3.new(w, w, (to - from).Magnitude + w * 0.4), cf, color, material)
	end
	-- the body, low and wide, its chest a glowing sac behind ribs
	part(model, "Part", Vector3.new(20, 14, 26), CFrame.new(0, -11, 3) * CFrame.Angles(0.12, 0, 0), hide, slate)
	part(model, "Part", Vector3.new(16, 10, 10), CFrame.new(0, -6, -9) * CFrame.Angles(0.3, 0, 0), hide, slate)
	local core = part(model, "Part", Vector3.new(9, 9, 9), CFrame.new(0, -12, -12), acid, neon)
	core.Shape = Enum.PartType.Ball
	core.Name = "Core"
	glow(core, Color3.fromRGB(150, 255, 60), 0.7, 24)
	for i = -1, 1 do
		shard(model, CFrame.new(i * 3, -7.5, -16) * CFrame.Angles(math.pi - 0.15, 0, i * -0.2), 1.6, 10, bone, smooth)
	end
	for _, s in { -1, 1 } do
		-- legs, claws
		for _, z in { -8, 13 } do
			limb(Vector3.new(s * 9, -9, z), Vector3.new(s * 16, -13, z - 2), 6, hide, slate)
			limb(Vector3.new(s * 16, -13, z - 2), Vector3.new(s * 17, -25, z - 1), 5, dark, slate)
			for i = -1, 1 do
				shard(model, CFrame.new(s * 17 + i * 2, -26, z - 3) * CFrame.Angles(-math.pi / 2 - 0.12, 0, 0), 1.6, 5, bone, smooth)
			end
		end
	end
	-- spines down the back, and the tail
	for i = 0, 3 do
		shard(model, CFrame.new(0, -5 - i * 0.6, 2 + i * 4) * CFrame.Angles(0.5, 0, 0), 2.4, 7 - i, bone, smooth)
	end
	limb(Vector3.new(0, -12, 15), Vector3.new(4, -21, 28), 7, hide, slate)
	limb(Vector3.new(4, -21, 28), Vector3.new(13, -24, 38), 4.5, dark, slate)
	for i = -1, 1 do
		shard(model, CFrame.new(13, -24, 38) * CFrame.Angles(math.pi / 2, 0, 0) * CFrame.Angles(0, 0, i * 0.7 - 0.6), 1.8, 6, bone, smooth)
	end
	-- the necks: foot, bend, head, thickness
	for i, n in {
		{ Vector3.new(0, -2, -7), Vector3.new(0, 12, 1), Vector3.new(0, 21, -9), 5 },
		{ Vector3.new(-5, -3, -8), Vector3.new(-13, 7, -4), Vector3.new(-13, 12, -15), 4 },
		{ Vector3.new(5, -3, -8), Vector3.new(13, 8, -4), Vector3.new(12, 14, -14), 4 },
		{ Vector3.new(-8, -6, -8), Vector3.new(-20, -1, -9), Vector3.new(-22, -4, -20), 3.4 },
		{ Vector3.new(8, -6, -8), Vector3.new(20, 0, -9), Vector3.new(21, -2, -20), 3.4 },
	} do
		local foot, bend, head, w = n[1], n[2], n[3], n[4]
		limb(foot, bend, w, hide, slate)
		limb(bend, head, w * 0.85, hide, slate)
		-- the throat glows on its front
		part(model, "Part", Vector3.new(w * 0.6, w * 0.6, (bend - foot).Magnitude * 0.7), CFrame.lookAt((foot + bend) / 2, bend, Vector3.xAxis) + Vector3.new(0, 0, -w * 0.4), acid, neon)
		local at = CFrame.new(head) * CFrame.Angles(-0.12, 0, 0)
		part(model, "Part", Vector3.new(w * 1.25, w * 0.75, w * 1.9), at * CFrame.new(0, w * 0.25, -w * 0.6), hide, slate)
		part(model, "Part", Vector3.new(w, w * 0.35, w * 1.6), at * CFrame.new(0, -w * 0.55, -w * 0.4) * CFrame.Angles(-0.35, 0, 0), dark, slate)
		part(model, "Part", Vector3.new(w * 0.8, w * 0.3, w * 1.2), at * CFrame.new(0, -w * 0.2, -w * 0.5) * CFrame.Angles(-0.15, 0, 0), maw, smooth)
		for _, s in { -1, 1 } do
			part(model, "Part", Vector3.new(0.4, w * 0.18, w * 0.5), at * CFrame.new(s * w * 0.62, w * 0.35, -w * 0.8) * CFrame.Angles(-0.3, 0, 0), Color3.fromRGB(190, 200, 20), neon)
			shard(model, at * CFrame.new(s * w * 0.4, -w * 0.1, -w * 1.35) * CFrame.Angles(math.pi, 0, 0), w * 0.2, w * 0.6, bone, smooth)
			-- only the tallest has a crown of horns
			shard(model, at * CFrame.new(s * w * 0.4, w * 0.5, 0) * CFrame.Angles(0.7, 0, s * -0.4), w * 0.3, if i == 1 then 7.5 else w * 0.9, bone, smooth)
		end
	end
	return model
end

-- A legless guard that floats round a caged star: plates of night blue and ivory edged with gold, a broken
-- halo behind a mask of eyes, six swords hanging about it.
local function buildWarden()
	local model = newModel("Star Warden")
	local night, void = Color3.fromRGB(40, 60, 138), Color3.fromRGB(18, 24, 54)
	local ivory, gold = Color3.fromRGB(226, 214, 190), Color3.fromRGB(190, 134, 52)
	local sun, cold = Color3.fromRGB(240, 165, 40), Color3.fromRGB(60, 160, 240)
	local metal, neon, smooth = Enum.Material.Metal, Enum.Material.Neon, Enum.Material.SmoothPlastic
	-- the star, in a cage of two hoops and four ribs
	local core = part(model, "Part", Vector3.new(7, 7, 7), CFrame.new(0, 3, -3), sun, neon)
	core.Shape = Enum.PartType.Ball
	core.Name = "Core"
	glow(core, Color3.fromRGB(255, 215, 130), 1.4, 24)
	for i = 0, 7 do
		local a = i / 8 * math.pi * 2
		for _, tilt in { 0.35, -0.5 } do
			part(model, "Part", Vector3.new(5.4, 0.9, 1.2), CFrame.new(0, 3, -3) * CFrame.Angles(tilt, 0, tilt) * CFrame.Angles(0, a, 0) * CFrame.new(0, 0, 6), gold, metal)
		end
	end
	for _, s in { -1, 1 } do
		-- chest plates round the star, shoulders, arms with ivory cuffs, long hands
		part(model, "Part", Vector3.new(4, 13, 7), CFrame.new(s * 7.4, 4, 0) * CFrame.Angles(0, 0, s * 0.14), night, metal)
		part(model, "Part", Vector3.new(9, 3, 8), CFrame.new(s * 10, 12.5, 0) * CFrame.Angles(0, 0, s * -0.3), ivory, smooth)
		shard(model, CFrame.new(s * 13, 12.5, 0) * CFrame.Angles(0, 0, s * -0.7), 4, 9, night, metal)
		part(model, "Part", Vector3.new(2.6, 12, 2.8), CFrame.new(s * 14, 5, -1) * CFrame.Angles(0, 0, s * 0.12), void, metal)
		part(model, "Part", Vector3.new(4, 8, 4.2), CFrame.new(s * 14.6, -4, -3) * CFrame.Angles(0.35, 0, 0), ivory, smooth)
		part(model, "Part", Vector3.new(4.6, 1, 4.8), CFrame.new(s * 14.6, -1, -2) * CFrame.Angles(0.35, 0, 0), gold, metal)
		for i = -1, 1 do
			shard(model, CFrame.new(s * 14.6 + i * 1.2, -7.4, -4.6) * CFrame.Angles(math.pi + 0.3, 0, i * 0.12), 1, 5, gold, metal)
		end
		-- the swords: three on each side, points down, the light in their blades
		for i = 0, 2 do
			local at = CFrame.new(s * (18 + i * 3.6), 9 - i * 5.5, 5 + i * 1.5) * CFrame.Angles(0, 0, s * (0.16 + i * 0.12))
			shard(model, at * CFrame.Angles(math.pi, 0, 0), 2.4, 17, night, metal)
			part(model, "Part", Vector3.new(0.5, 13, 1.5), at * CFrame.new(0, -7, 0), cold, neon)
			part(model, "Part", Vector3.new(5, 0.9, 1.4), at * CFrame.new(0, 0.6, 0), gold, metal)
			part(model, "Part", Vector3.new(0.9, 4, 0.9), at * CFrame.new(0, 3, 0), void, metal)
		end
	end
	part(model, "Part", Vector3.new(13, 4, 6), CFrame.new(0, 11.5, 0.6), night, metal)
	part(model, "Part", Vector3.new(11, 12, 2), CFrame.new(0, 3.5, 4), void, metal)
	-- below the star it narrows to a point: a skirt of long plates
	part(model, "Part", Vector3.new(8, 5, 5.4), CFrame.new(0, -5.5, 0.6), gold, metal)
	for i = 0, 5 do
		local a = (i + 0.5) / 6 * math.pi * 2
		shard(model, CFrame.new(math.sin(a) * 3.6, -5, 0.6 + math.cos(a) * 2.6) * CFrame.Angles(math.pi, 0, 0) * CFrame.Angles(math.cos(a) * 0.1, 0, math.sin(a) * 0.1), 4.6, 17 + (i % 2) * 5, if i % 2 == 0 then night else ivory, if i % 2 == 0 then metal else smooth)
	end
	-- head: an ivory mask with a column of eyes, a crown, and the halo with a gap in it
	part(model, "Part", Vector3.new(3, 4, 3), CFrame.new(0, 14.5, -0.5), void, metal)
	part(model, "Part", Vector3.new(5.4, 8, 4.8), CFrame.new(0, 19.5, -1.4), ivory, smooth)
	for i = 0, 2 do
		for _, s in { -1, 1 } do
			part(model, "Part", Vector3.new(1.5, 0.5, 0.4), CFrame.new(s * (1.5 - i * 0.3), 21.6 - i * 1.7, -3.9) * CFrame.Angles(0, 0, s * 0.3), sun, neon)
		end
	end
	for i = -1, 1 do
		shard(model, CFrame.new(i * 1.9, 23, -1.4) * CFrame.Angles(0, 0, i * -0.35), 1.6, 5.5 - math.abs(i) * 1.5, gold, metal)
	end
	for i = 0, 12 do
		if i ~= 3 and i ~= 4 then
			local a = i / 13 * math.pi * 2
			part(model, "Part", Vector3.new(4.6, 1.3, 1), CFrame.new(math.cos(a) * 9, 20 + math.sin(a) * 9, 3) * CFrame.Angles(0, 0, a + math.pi / 2), gold, metal)
		end
	end
	return model
end

-- The giant one of the Star Arena stands in a module of its own.
local function buildLeviathan()
	return require(script.Parent.LeviathanModel).build()
end

-- Stands in for a guardian without a builder: a dark figure with a glowing heart.
local function buildPlain()
	local model = newModel("Guardian")
	local stone, heart = Color3.fromRGB(56, 60, 74), Color3.fromRGB(190, 235, 255)
	for _, s in { -1, 1 } do
		part(model, "Part", Vector3.new(6, 12, 7), CFrame.new(s * 5, -9, 0), stone, Enum.Material.Slate)
		part(model, "Part", Vector3.new(5, 16, 5), CFrame.new(s * 12, -1, 0), stone, Enum.Material.Slate)
	end
	part(model, "Part", Vector3.new(18, 14, 11), CFrame.new(0, 3, 0), stone, Enum.Material.Slate)
	part(model, "Part", Vector3.new(7, 6, 7), CFrame.new(0, 12, -1), stone, Enum.Material.Slate)
	local core = part(model, "Part", Vector3.new(5, 5, 5), CFrame.new(0, 3, -5.6), heart, Enum.Material.Neon)
	core.Shape = Enum.PartType.Ball
	core.Name = "Core"
	glow(core, heart, 1.2, 20)
	return model
end

-- height: from the feet to the top; the feet are at -height / 2. rigged: built with the joints of BossRig.
local PLAIN = { build = buildPlain, height = 30 }
local BUILDERS = {
	crystal_golem = { build = buildGolem, height = 30 },
	lava_titan = { build = buildTitan, height = 40 },
	frost_guardian = { build = buildFrost, height = 50 },
	blight_hydra = { build = buildHydra, height = 54 },
	star_warden = { build = buildWarden, height = 58 },
	rift_leviathan = { build = buildLeviathan, height = BossRig.models.rift_leviathan.height, rigged = true },
}

-- height: of the body that stands there. hitRadius: what a shot has to hit.
local function sizesOf(height, rigged)
	return { height = height, hitRadius = height / 2, rigged = rigged }
end

-- How bright and how wide a guardian's strongest light may be: chosen in Studio, white clothes beside it stay
-- readable. The chest of the hydra hangs as low as the players' heads, and its green is the brightest colour.
local LIGHT, LIGHT_PLAIN = { crystal_golem = { 1.2, 20 }, blight_hydra = { 0.7, 24 }, rift_leviathan = { 1.2, 24 } }, { 1.4, 24 }

-- Our own model (an anchored Root, the rest hung on it by Motor6Ds) with its sizes. Without it, or
-- without its joints in BossRig, the one built above.
function GuardianModels.of(bossId)
	local assets = ServerStorage:FindFirstChild("StoreAssets")
	local stored = assets and assets:FindFirstChild(bossId)
	local root = stored and stored:IsA("Model") and stored:FindFirstChild("Root")
	local limit = LIGHT[bossId] or LIGHT_PLAIN
	if BossRig.models[bossId] and root and root:IsA("BasePart") and stored:FindFirstChild("Torso") then
		-- one imported before its lights were lowered (tools/import_models.py) gets them right here
		local model = WorldLight.limitGuardian(stored:Clone(), limit[1], limit[2])
		model.PrimaryPart = model:FindFirstChild("Root")
		return model, sizesOf(BossRig.models[bossId].height, true)
	end
	local own = BUILDERS[bossId] or PLAIN
	return WorldLight.limitGuardian(own.build(), limit[1], limit[2]), sizesOf(own.height, own.rigged == true)
end

return GuardianModels
