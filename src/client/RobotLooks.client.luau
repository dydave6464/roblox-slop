-- Shows what an event did to a robot: a new skin, things that grow on it, a crown from tier 3 and
-- an aura (glowing edge, sparks, mist, lightning, flames). The server already made it bigger.
-- Designed in robots/build/mutation.py. Only for looks. It handles every model tagged "Robot"
-- with a "Trait". The skin is on all of them, the rest only on the nearest ones.
-- Rare robots also have an aura, from an event or not: dragon scales of light, flat on their skin (Scales, ScaleSpots).
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Game")
local Config = require(Shared:WaitForChild("Config"))
local Spots = require(Shared:WaitForChild("MutationSpots"))
local Scales = require(Shared:WaitForChild("Scales"))
local Skins = require(Shared:WaitForChild("Skins"))
local ScaleSpots = require(Shared:WaitForChild("ScaleSpots"))

local NEAR = 160 -- studs; robots further away only keep their skin and size
local MOST, MOST_TOUCH = 10, 5 -- so many of the nearest event robots get everything; fewer on a phone
local SCALED, SCALED_TOUCH = 10, 5 -- and so many of the nearest rare robots that are not from an event
local SHADES = 9 -- steps between a calm and a bright scale
local COUNT = { 3, 6, 10, 15 } -- growths for each tier
local BIG = { 1, 1.15, 1.3, 1.4 } -- size of the growths for each tier

local SPARKLE = "rbxasset://textures/particles/sparkles_main.dds"
local SMOKE = "rbxasset://textures/particles/smoke_main.dds"
local FIRE = "rbxasset://textures/particles/fire_main.dds"

-- color: edge and light. second: the colour it changes to and back, if it has one.
-- effects: from which tier, and what. Sizes and speeds are for a robot 10 studs tall.
-- bolts: lightning over the body, for each tier. feet: flames round its feet, for each tier.
local EVENTS = {
	storm = { color = "ffe94a", second = "59c8ff", bolts = { 1, 2, 3, 4 }, effects = {
		{ tier = 1, texture = SPARKLE, color = "fff2a0", rate = 12, life = { 0.2, 0.4 }, speed = { 6, 12 }, size = { 1, 0 } },
		{ tier = 3, texture = SPARKLE, color = "59c8ff", rate = 14, life = { 0.2, 0.5 }, speed = { 10, 18 }, size = { 0.9, 0 } },
	} },
	freeze = { color = "8ff0ff", effects = {
		{ tier = 1, texture = SMOKE, color = "d8f3ff", rate = 5, life = { 1.5, 2.5 }, speed = { 0.5, 1.5 }, size = { 2, 5 }, clear = 0.75, fall = -1 },
		{ tier = 2, texture = SPARKLE, color = "ffffff", rate = 10, life = { 1.2, 2 }, speed = { 1, 2 }, size = { 0.9, 0.2 }, fall = -3 },
		{ tier = 4, texture = SPARKLE, color = "8ff0ff", rate = 24, life = { 1, 1.6 }, speed = { 4, 7 }, size = { 1.2, 0 }, fall = -4 },
	} },
	dark = { color = "3dffd2", second = "ff3df0", effects = {
		{ tier = 1, texture = SPARKLE, color = "3dffd2", rate = 8, life = { 0.5, 0.9 }, speed = { 0, 1 }, size = { 1.3, 0 } },
		{ tier = 2, texture = SPARKLE, color = "ff3df0", rate = 10, life = { 0.5, 0.9 }, speed = { 1, 3 }, size = { 1.1, 0 } },
		{ tier = 4, texture = SMOKE, color = "1a0b2e", rate = 9, life = { 1, 1.8 }, speed = { 2, 4 }, size = { 2, 5 }, clear = 0.5, dull = true },
	} },
	gold = { color = "ffd54a", effects = {
		{ tier = 1, texture = SPARKLE, color = "fff2a6", rate = 8, life = { 0.5, 0.9 }, speed = { 0, 0.6 }, size = { 1.8, 0 } },
		{ tier = 2, texture = SPARKLE, color = "ffd54a", rate = 12, life = { 0.9, 1.4 }, speed = { 3, 6 }, size = { 0.9, 0 }, fall = -9 },
		{ tier = 4, texture = SPARKLE, color = "ffe27a", rate = 26, life = { 1, 1.5 }, speed = { 8, 13 }, size = { 1.1, 0.2 }, fall = -16 },
	} },
	meteor = { color = "ff7a1f", feet = { 0, 0, 6, 8 }, effects = {
		{ tier = 1, texture = SPARKLE, color = "ffb13a", rate = 9, life = { 0.8, 1.4 }, speed = { 1, 3 }, size = { 0.9, 0 }, fall = 6 },
		{ tier = 2, texture = SMOKE, color = "3d3432", rate = 5, life = { 1.2, 2 }, speed = { 1, 3 }, size = { 1.5, 4 }, clear = 0.55, fall = 4, dull = true },
		{ tier = 3, texture = FIRE, color = "ff8a24", rate = 16, life = { 0.4, 0.8 }, speed = { 2, 4 }, size = { 2.4, 0.4 }, fall = 6 },
		{ tier = 4, texture = FIRE, color = "ffd27a", rate = 18, life = { 0.5, 0.9 }, speed = { 4, 7 }, size = { 2, 0.2 }, fall = 8 },
	} },
}

local function emitter(spec, size, parent)
	local e = Instance.new("ParticleEmitter")
	e.Texture, e.Color = spec.texture, ColorSequence.new(Color3.fromHex(spec.color))
	e.Rate, e.Lifetime = spec.rate, NumberRange.new(spec.life[1], spec.life[2])
	e.Speed = NumberRange.new(spec.speed[1] * size, spec.speed[2] * size)
	e.Size = NumberSequence.new(spec.size[1] * size, spec.size[2] * size)
	e.Transparency = NumberSequence.new(spec.clear or 0, 1)
	e.Acceleration = Vector3.new(0, (spec.fall or 0) * size, 0)
	e.SpreadAngle, e.Rotation = Vector2.new(180, 180), NumberRange.new(0, 360)
	e.LightEmission, e.LightInfluence = if spec.dull then 0 else 0.8, if spec.dull then 1 else 0
	e.Enabled = false
	e.Parent = parent
	return e
end

-- Copies of the uploaded growths and crown. RobotMotion moves them with the part they sit on.
local function grow(robot, event, tier)
	local models = ReplicatedStorage:FindFirstChild("CoreModels")
	local source = models and models:FindFirstChild("grow-" .. event)
	local spots = Spots[string.match(robot:GetAttribute("RobotId") or "", "^[^:]+")]
	local folder = Instance.new("Folder")
	folder.Name = "Mutation"
	if not source or not spots then
		return folder
	end
	local scale = robot:GetAttribute("Scale") or 1
	local function put(kind, part, place, size)
		for _, mesh in source:GetChildren() do
			if mesh:GetAttribute("Part") == kind then
				local copy = mesh:Clone()
				copy.Size *= size
				copy:SetAttribute("Part", part)
				copy:SetAttribute("Rest", place * CFrame.new(mesh.Position * size))
				copy.Parent = folder
			end
		end
	end
	local list = if tier > 2 then spots.many else spots.few
	for i = 1, COUNT[tier] do
		local n = list[i]
		local up = Vector3.new(n[4], n[5], n[6]).Unit
		local right = up:Cross(if math.abs(up.Y) < 0.9 then Vector3.yAxis else Vector3.xAxis).Unit
		local place = CFrame.fromMatrix(Vector3.new(n[1], n[2], n[3]) * scale, right, up) * CFrame.Angles(0, i * 2.4, 0)
		put("g" .. (i - 1) % 3, spots.body, place, (if i % 3 == 1 then 0.95 else 0.68) * BIG[tier] * spots.grow * scale)
	end
	if tier > 2 then
		local n = spots.crown
		put("crown", spots.head, CFrame.new(n[1] * scale, n[2] * scale, n[3] * scale), n[4] * scale)
	end
	return folder
end

-- The only place that knows how a scale holds on to a robot: RobotMotion moves everything in the folder "Mutation"
-- with the part in its attribute Part, at its place Rest.
local function addScales(robot, folder, rarity)
	local id = string.match(robot:GetAttribute("RobotId") or "", "^[^:]+")
	local info, look = ScaleSpots[id], Scales.Looks[rarity]
	local shape = ReplicatedStorage:FindFirstChild("AuraScale")
	if not info or not look or not shape then
		return {}
	end
	local scale, list = robot:GetAttribute("Scale") or 1, {}
	for i = 1, Scales.count(rarity, #info.spots) do
		local s = info.spots[i]
		local up = Vector3.new(s[4], s[5], s[6]).Unit
		local lean = Vector3.new(0, 1, 0.35) -- they point up and to the tail
		local long = lean - up * lean:Dot(up)
		long = if long.Magnitude > 0.1 then long.Unit else up:Cross(Vector3.xAxis).Unit
		local wide = s[7] * 2 * Scales.Bigger * scale
		local piece = shape:Clone()
		piece.Size = Vector3.new(wide * 0.87, wide * 0.1, wide)
		piece:SetAttribute("Part", s[8])
		piece:SetAttribute("Rest", CFrame.fromMatrix(Vector3.new(s[1], s[2], s[3]) * scale - up * 0.015 * wide, -- half sunk in, so its edges touch the skin
			 up:Cross(long), up, long))
		piece.Parent = folder
		list[i] = { piece = piece, along = -s[3] / info.length, up = s[2] / info.height, shade = 0 }
	end
	return list
end

-- From dark to bright. hot: the colour in the middle of the wave
local function shades(color, hot)
	local list = {}
	for i = 1, SHADES do
		local light = i / SHADES
		local mixed = color:Lerp(hot, light * light)
		list[i] = Color3.new():Lerp(mixed, math.min(1, 0.2 + 0.9 * light)):Lerp(Color3.new(1, 1, 1), math.max(0, light - 0.75) * 0.7)
	end
	return list
end

local robots = {} -- model -> { things to switch on and off }, or false until it has loaded

local function dress(robot)
	local event, number = string.match(robot:GetAttribute("Trait") or "", "^(%a+)(%d)$")
	local look, tier = EVENTS[event or ""], tonumber(number)
	local meshes, biggest, most = {}, nil, 0
	for _, part in robot:GetChildren() do
		if part:IsA("MeshPart") then
			table.insert(meshes, part)
			local volume = part.Size.X * part.Size.Y * part.Size.Z
			if volume > most then
				biggest, most = part, volume
			end
		end
	end
	local rarity = robot:GetAttribute("Rarity")
	local rare = Scales.Looks[rarity]
	if not (look or rare) or not biggest or not robot.PrimaryPart then
		return false
	end
	if not look then -- no event: only the scales
		Skins.darken(meshes)
		return { robot = robot, middle = biggest, rarity = rarity, start = math.random() * 10, shades = shades(Color3.fromHex(rare.color), Color3.fromHex(rare.hot)) }
	end
	local _, box = robot:GetBoundingBox()
	if string.match(robot:GetAttribute("RobotId"), "^[^:]+") ~= Config.Traits[event].robot then
		Skins.paint(meshes, event, tier) -- the event's own robot was made in its colours
	end
	local size = math.clamp(box.Y / 10, 0.5, 2.5)
	local color = Color3.fromHex(look.color)
	local light = Instance.new("PointLight")
	light.Color, light.Range, light.Shadows, light.Enabled = color, math.min((5 + 2 * tier) * size, 22), false, false
	light.Parent = biggest
	local made = { color = color, second = look.second and Color3.fromHex(look.second), event = event, tier = tier, start = math.random() * 10, light = light, middle = biggest, rarity = rare and rarity, shades = rare and shades(Color3.fromHex(rare.color), color), effects = {}, bolts = {}, size = size, robot = robot }
	for _, spec in look.effects do
		if spec.tier <= tier then
			table.insert(made.effects, emitter(spec, size, biggest))
		end
	end
	local flames = (look.feet or {})[tier] or 0
	for i = 1, flames do
		local spot = Instance.new("Attachment")
		local angle = 2 * math.pi * i / flames
		spot.Position = Vector3.new(math.cos(angle) * box.X * 0.5, 0.3, math.sin(angle) * box.Z * 0.5)
		spot.Parent = robot.PrimaryPart -- it stands at the robot's feet
		local fire = emitter({ texture = FIRE, color = "ff9a2a", rate = 7, life = { 0.5, 0.8 }, speed = { 3, 5 }, size = { 1.8, 0 }, fall = 3 }, size, spot)
		fire.EmissionDirection, fire.SpreadAngle = Enum.NormalId.Top, Vector2.new(8, 8)
		table.insert(made.effects, fire)
	end
	-- Lightning: beams between two points that glide round the body
	for i = 1, (look.bolts or {})[tier] or 0 do
		local ends = {}
		for k = 1, 2 do
			ends[k] = Instance.new("Attachment")
			ends[k].Parent = robot.PrimaryPart
		end
		local beam = Instance.new("Beam")
		beam.Attachment0, beam.Attachment1, beam.Width0, beam.Width1 = ends[1], ends[2], 0.35 * size, 0.2 * size
		beam.Color, beam.FaceCamera, beam.LightEmission, beam.LightInfluence = ColorSequence.new(if i % 2 == 0 then made.second else made.color), true, 1, 0
		beam.Segments, beam.Enabled = 12, false
		beam.Parent = biggest
		table.insert(made.bolts, beam)
	end
	made.box = box
	return made
end

local function switch(look, on)
	look.on = on
	if not look.event then
		if on and not look.grown then
			look.grown = Instance.new("Folder")
			look.grown.Name = "Mutation"
			look.scales = addScales(look.robot, look.grown, look.rarity)
		end
		if look.grown then
			look.grown.Parent = if on then look.robot else nil
		end
		return
	end
	look.light.Enabled = on
	for _, effect in look.effects do
		effect.Enabled = on
	end
	for _, bolt in look.bolts do
		bolt.Enabled = on
	end
	if on then
		if not look.grown then
			look.grown = grow(look.robot, look.event, look.tier)
			look.scales = if look.rarity then addScales(look.robot, look.grown, look.rarity) else nil
		end
		look.grown.Parent = look.robot
		local glow = Instance.new("Highlight")
		glow.DepthMode, glow.OutlineTransparency = Enum.HighlightDepthMode.Occluded, 0
		glow.FillColor, glow.OutlineColor, glow.FillTransparency = look.color, look.color, 0.92
		glow.Adornee, glow.Parent = look.robot, look.light.Parent
		look.glow = glow
	else
		if look.grown then
			look.grown.Parent = nil
		end
		if look.glow then
			look.glow:Destroy()
			look.glow = nil
		end
	end
end

local function add(robot)
	if robot:IsDescendantOf(workspace) and (robot:GetAttribute("Trait") or Scales.Looks[robot:GetAttribute("Rarity")]) then
		robots[robot] = robots[robot] or false
	end
end
CollectionService:GetInstanceAddedSignal("Robot"):Connect(add)
CollectionService:GetInstanceRemovedSignal("Robot"):Connect(function(robot)
	local look = robots[robot]
	if look and look.grown then
		look.grown:Destroy()
	end
	robots[robot] = nil
end)
for _, robot in CollectionService:GetTagged("Robot") do
	add(robot)
end

local turn = 0
RunService.Heartbeat:Connect(function()
	local now = os.clock()
	-- The wave over the scales. Each robot every fourth frame, and only the scales that change
	turn += 1
	local nth = 0
	for _, look in robots do
		if look and look.on and look.scales then
			nth += 1
			if (nth + turn) % 4 == 0 then
				for _, scale in look.scales do
					local shade = math.clamp(math.ceil(Scales.light(scale.along, scale.up, now + look.start) * SHADES), 1, SHADES)
					if shade ~= scale.shade then
						scale.shade = shade
						scale.piece.Color = look.shades[shade]
					end
				end
			end
		end
	end
	for _, look in robots do
		if look and look.glow then
			local t = now + look.start
			local pulse = 0.5 + 0.5 * math.sin(t * 2.2) -- slow: nothing may flash
			local color = if look.second then look.color:Lerp(look.second, 0.5 + 0.5 * math.sin(t * 1.3)) else look.color
			look.glow.FillColor, look.glow.OutlineColor = color, color
			look.glow.FillTransparency = 0.9 + 0.06 * pulse
			look.light.Color, look.light.Brightness = color, (0.4 + 0.15 * look.tier) * (1 - 0.35 * pulse)
			for i, bolt in look.bolts do
				local turn, box = t * (if i % 2 == 0 then 0.9 else -0.9) + i * 2.4, look.box
				bolt.Attachment0.Position = Vector3.new(math.cos(turn) * box.X * 0.5, box.Y * (0.25 + 0.15 * math.sin(t * 1.1 + i)), math.sin(turn) * box.Z * 0.5)
				bolt.Attachment1.Position = Vector3.new(math.cos(turn + 1.9) * box.X * 0.5, box.Y * (0.75 + 0.2 * math.sin(t * 0.8 + i * 2)), math.sin(turn + 1.9) * box.Z * 0.5)
				bolt.CurveSize0, bolt.CurveSize1 = 4 * math.sin(t * 2.3 + i) * look.size, 4 * math.sin(t * 1.9 + i * 3) * look.size
			end
		end
	end
end)

-- Twice a second: who is near enough for everything
while true do
	local view = workspace.CurrentCamera.CFrame
	local touch = UserInputService.PreferredInput == Enum.PreferredInput.Touch
	local fromEvent, normal = {}, {} -- they don't compete: robots without an event never take the place of one with it
	for robot, look in robots do
		look = look or dress(robot)
		robots[robot] = look
		if look then
			local away = look.middle.Position - view.Position
			look.far = if away.Magnitude > 25 and away:Dot(view.LookVector) < 0 then math.huge else away.Magnitude
			table.insert(if look.event then fromEvent else normal, look)
		end
	end
	for _, group in { { fromEvent, if touch then MOST_TOUCH else MOST }, { normal, if touch then SCALED_TOUCH else SCALED } } do
		table.sort(group[1], function(a, b)
			return a.far < b.far
		end)
		for i, look in group[1] do
			local on = look.far < NEAR and i <= group[2]
			if on ~= (look.on == true) then
				switch(look, on)
			end
		end
	end
	task.wait(0.5)
end
