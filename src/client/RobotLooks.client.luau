-- Shows what an event did to a robot: a new skin, things that grow on it, a crown from tier 3 and
-- an aura (glowing edge, sparks, mist, lightning, flames). The server already made it bigger.
-- Designed in robots/build/mutation.py. Only for looks. It handles every model tagged "Robot"
-- with a "Trait". The skin is on all of them, the rest only on the nearest ones.
-- Rare robots also have an aura, from an event or not: a soft edge of light on their skin (Aura).
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Game")
local Config = require(Shared:WaitForChild("Config"))
local Spots = require(Shared:WaitForChild("MutationSpots"))
local Aura = require(Shared:WaitForChild("Aura"))
local Skins = require(Shared:WaitForChild("Skins"))

local NEAR = 160 -- studs; robots further away only keep their skin and size
local MOST, MOST_TOUCH = 10, 5 -- so many of the nearest event robots get everything; fewer on a phone
local RARE, RARE_TOUCH = 10, 5 -- and so many of the nearest rare robots that are not from an event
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

-- The aura: a copy of every bigger piece of the robot, as thin light on its skin. RobotMotion moves everything
-- in the folder "Mutation"; a copy moves like the mesh in its attribute Of.
local function addAura(robot, folder, rarity)
	local root = robot.PrimaryPart.CFrame
	local _, box = robot:GetBoundingBox()
	local length, list = math.max(box.X, box.Y, box.Z), {}
	for _, part in robot:GetChildren() do
		if part:IsA("MeshPart") and part.Material ~= Enum.Material.Neon and Aura.covers(part.Size, length) then
			local edge = part:Clone()
			edge:ClearAllChildren() -- its texture
			edge.Material, edge.CastShadow = Enum.Material.ForceField, false
			edge.Size = (part:GetAttribute("OwnSize") or part.Size) + Vector3.one * Aura.Above -- a sleeping one may be breathing in
			edge:SetAttribute("OwnSize", edge.Size)
			edge:SetAttribute("Of", part.Name)
			edge.Parent = folder
			local at = root:PointToObjectSpace(part.Position)
			table.insert(list, { piece = edge, along = math.clamp(-at.Z / length, -0.5, 0.5), up = math.clamp(at.Y / box.Y, 0, 1) })
		end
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
	local rare = Aura.Looks[rarity]
	if not (look or rare) or not biggest or not robot.PrimaryPart then
		return false
	end
	if not look then -- no event: only the aura
		return { robot = robot, middle = biggest, rarity = rarity, start = math.random() * 10, calm = Color3.fromHex(rare.color), hot = Color3.fromHex(rare.hot) }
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
	local made = { color = color, second = look.second and Color3.fromHex(look.second), event = event, tier = tier, start = math.random() * 10, light = light, middle = biggest, rarity = rare and rarity, calm = rare and Color3.fromHex(rare.color), hot = color, effects = {}, bolts = {}, size = size, robot = robot }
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
			look.edges = addAura(look.robot, look.grown, look.rarity)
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
			look.edges = if look.rarity then addAura(look.robot, look.grown, look.rarity) else nil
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
	if robot:IsDescendantOf(workspace) and (robot:GetAttribute("Trait") or Aura.Looks[robot:GetAttribute("Rarity")]) then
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
	-- The wave of the aura. Each robot every second frame
	turn += 1
	local nth = 0
	for _, look in robots do
		if look and look.on and look.edges then
			nth += 1
			if (nth + turn) % 2 == 0 then
				for _, edge in look.edges do
					local light = Aura.light(edge.along, edge.up, now + look.start)
					edge.piece.Transparency = Aura.clear(look.rarity, light)
					edge.piece.Color = look.calm:Lerp(look.hot, light * light)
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
	for _, group in { { fromEvent, if touch then MOST_TOUCH else MOST }, { normal, if touch then RARE_TOUCH else RARE } } do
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
