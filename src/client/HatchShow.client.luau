-- Into the sky: what happens when a rare core is opened. Everyone sees the core rise, grow and explode;
-- its owner also gets the cutscene: the camera, the night, the odds. Only for looks: the server brings the robot.
-- The times and sizes are in Hatch (shared).
local CollectionService = game:GetService("CollectionService")
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Hatch = require(ReplicatedStorage:WaitForChild("Game"):WaitForChild("Hatch"))
local DayClock = require(ReplicatedStorage.Game:WaitForChild("DayClock"))
local player = Players.LocalPlayer
local random = Random.new()

local SEE = 400 -- studs; further away the show is skipped
local AFTER = 3 -- seconds the owner looks at the new robot
local SPARKLE = "rbxasset://textures/particles/sparkles_main.dds"
local STEP_COLORS = { "ffffff", "7fe3ff", "c58bff", "ffd84a" } -- the last step has the colour of the rarity
local PIECES = 26
local NIGHT = Color3.fromRGB(70, 70, 70) -- light in the shadows while the sun is down

local function smooth(u)
	u = math.clamp(u, 0, 1)
	return u * u * (3 - 2 * u)
end

local function emitter(parent, properties)
	local e = Instance.new("ParticleEmitter")
	e.Texture, e.LightEmission, e.LightInfluence, e.Rate = SPARKLE, 0.8, 0, 0
	e.SpreadAngle, e.Rotation = Vector2.new(180, 180), NumberRange.new(0, 360)
	for key, value in properties do
		e[key] = value
	end
	e.Parent = parent
	return e
end

-- What only the owner sees. Returns a function for every frame, and one that puts everything back.
local function cutscene(info)
	local gui = Instance.new("ScreenGui")
	gui.Name, gui.IgnoreGuiInset, gui.DisplayOrder, gui.ResetOnSpawn = "HatchShow", true, 20, false
	local function bar(y, anchor)
		local frame = Instance.new("Frame")
		frame.Size, frame.Position, frame.AnchorPoint = UDim2.fromScale(1, 0), UDim2.fromScale(0, y), Vector2.new(0, anchor)
		frame.BackgroundColor3, frame.BorderSizePixel = Color3.new(), 0
		frame.Parent = gui
		return frame
	end
	local top, bottom = bar(0, 0), bar(1, 1)
	local function words(y, height)
		local label = Instance.new("TextLabel")
		label.AnchorPoint, label.Position, label.Size = Vector2.new(0.5, 0.5), UDim2.fromScale(0.5, y), UDim2.fromScale(0.9, height)
		label.BackgroundTransparency, label.Font, label.TextScaled = 1, Enum.Font.GothamBlack, true
		label.TextStrokeTransparency, label.Text = 0.2, ""
		local scale = Instance.new("UIScale")
		scale.Parent = label
		label.Parent = gui
		return label, scale
	end
	local odds, oddsScale = words(0.2, 0.11)
	local name, nameScale = words(0.76, 0.1)
	local below = words(0.84, 0.05)
	local skip = Instance.new("TextButton")
	skip.AnchorPoint, skip.Position, skip.Size = Vector2.new(1, 1), UDim2.new(1, -16, 1, -16), UDim2.fromOffset(110, 48)
	skip.BackgroundColor3, skip.TextColor3 = Color3.fromRGB(57, 66, 79), Color3.new(1, 1, 1)
	skip.Font, skip.TextSize, skip.Text = Enum.Font.GothamBold, 18, "Skip"
	local corner = Instance.new("UICorner")
	corner.CornerRadius, corner.Parent = UDim.new(0, 10), skip
	skip.Parent = gui
	local flash = Instance.new("ColorCorrectionEffect")
	flash.Parent = Lighting

	local hidden = {}
	for _, other in player.PlayerGui:GetChildren() do
		if other:IsA("ScreenGui") and other.Enabled and (other.Name == "Hud" or other.Name == "AdminPanel" or other.Name == "EventLine") then
			other.Enabled = false
			table.insert(hidden, other)
		end
	end
	for _, tag in { "Robot", "Core" } do -- names of other robots and cores would spoil the picture
		for _, model in CollectionService:GetTagged(tag) do
			local label = model:FindFirstChild("NameTag")
			if label and label:IsA("BillboardGui") and label.Enabled then
				label.Enabled = false
				table.insert(hidden, label)
			end
		end
	end
	local lamp = Instance.new("Part") -- beside the camera: at night the core and the robot would be black
	lamp.Size, lamp.Transparency, lamp.Anchored, lamp.CanCollide, lamp.CanTouch, lamp.CanQuery = Vector3.one, 1, true, false, false, false
	local shine = Instance.new("PointLight")
	shine.Range, shine.Brightness, shine.Shadows, shine.Parent = 60, 0, false, lamp
	lamp.Parent = workspace
	gui.Parent = player.PlayerGui
	player:SetAttribute("Cutscene", true) -- Hatching hides the times above the other cores
	ProximityPromptService.Enabled = false
	local camera = workspace.CurrentCamera
	local first, clock, light = camera.CFrame, Lighting.ClockTime, Lighting.Brightness
	-- The days are bright (tools/build_look.py), so the night needs less light everywhere, and no clouds
	local clouds = workspace.Terrain:FindFirstChildOfClass("Clouds")
	local ambient, outdoor, cover = Lighting.Ambient, Lighting.OutdoorAmbient, if clouds then clouds.Cover else 0
	-- Day can become night while this plays (NightView): then it goes back to the new light
	local function refresh()
		local now = DayClock.Light
		if now then
			clock, light, ambient, outdoor, cover = now.clock, now.brightness, now.ambient, now.outdoor, now.cover
		end
		if clock < 12 then
			clock += 24 -- it is night already: stay there, instead of going through a whole day
		end
	end
	camera.CameraType = Enum.CameraType.Scriptable
	local ladder = info.odds and Hatch.ladder(info.odds, info.steps)
	-- Beside the player, so they don't stand in the picture
	local side = (first.Position - info.ground) * Vector3.new(1, 0, 1)
	local angle = math.atan2(side.X, side.Z) + 0.9

	local over = false
	local function stop()
		if over then
			return
		end
		over = true
		player:SetAttribute("Cutscene", nil)
		gui:Destroy()
		flash:Destroy()
		lamp:Destroy()
		for _, other in hidden do
			other.Enabled = true
		end
		ProximityPromptService.Enabled = true
		refresh()
		Lighting.ClockTime, Lighting.Brightness = clock % 24, light
		Lighting.Ambient, Lighting.OutdoorAmbient = ambient, outdoor
		if clouds then
			clouds.Cover = cover
		end
		camera.CameraType = Enum.CameraType.Custom
	end
	skip.Activated:Connect(stop)

	local function step(t, show, at, color)
		if over then
			return
		end
		local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
		local b = t - info.plan.boom
		if b > AFTER or not humanoid or humanoid.Health <= 0 then
			stop()
			return
		end
		local bars = 0.11 * smooth(t / 0.5) * (1 - smooth((b - AFTER + 0.5) / 0.5))
		top.Size, bottom.Size = UDim2.fromScale(1, bars), UDim2.fromScale(1, bars)
		-- The sun goes down, and after the burst it comes back
		refresh()
		local night = smooth((t - 0.3) / 2) * (1 - smooth((b - 0.2) / 1.3))
		Lighting.ClockTime = (clock + (24 - clock) * night) % 24
		Lighting.Brightness = light + (0.8 - light) * night
		Lighting.Ambient, Lighting.OutdoorAmbient = ambient:Lerp(NIGHT, night), outdoor:Lerp(NIGHT, night)
		if clouds then
			clouds.Cover = cover * (1 - night)
		end
		shine.Brightness = 6 * night
		flash.Brightness = if b > 0 then 0.35 * math.max(0, 1 - b / 0.45) else 0

		local shake, look, distance
		local wide = if camera.ViewportSize.X < camera.ViewportSize.Y then 1.5 else 1
		if b < 0 then
			shake = if show.step > 1 and show.into < 0.4 then 0.5 * (1 - show.into / 0.4) * (0.4 + show.step * 0.35) else 0
			look, distance = at + Vector3.yAxis * show.size * 0.16, 16 + show.size * 0.95
			if t > info.plan.last then
				distance = info.lastDistance or distance -- stays back while the core shrinks
			else
				info.lastDistance = distance
			end
		else
			shake = 1.4 * math.max(0, 1 - b / 0.6) * info.steps / 4
			local down, tall = smooth(b / 0.7), info.robotHeight or 14
			look = at:Lerp(info.ground + Vector3.yAxis * tall * 0.5, down)
			distance = (info.lastDistance or 26) + (math.max(tall * 1.75 + 10, 24) - (info.lastDistance or 26)) * down
		end
		distance *= wide
		local turn = angle + t * 0.07
		local eye = look + Vector3.new(math.sin(turn) * distance, distance * (0.05 + 0.17 * (if b > 0 then smooth(b / 0.7) else 0)), math.cos(turn) * distance)
		eye = Vector3.new(eye.X, math.max(eye.Y, info.ground.Y + 2), eye.Z) + shake * Vector3.new(math.sin(t * 61), math.sin(t * 53), 0)
		lamp.Position = eye + Vector3.yAxis * 4 + (look - eye) * 0.35
		camera.CFrame = first:Lerp(CFrame.lookAt(eye, look), smooth(t / 1))

		odds.Visible = t > info.plan.intro and b < 0 and not show.quiet
		if odds.Visible then
			odds.Text = if ladder then "1 in " .. Hatch.number(ladder[show.step]) elseif show.step == info.steps then info.rarity else "?"
			odds.TextColor3 = color
			oddsScale.Scale = 1 + 0.6 * (1 - smooth(show.into / 0.22)) + 0.06 * show.part
		end
		local named = b > 0.5
		name.Visible, below.Visible = named, named
		if named then
			name.Text, name.TextColor3, below.TextColor3 = info.title, info.color, info.color
			below.Text = info.rarity .. (if ladder then "  ·  1 in " .. Hatch.number(ladder[info.steps]) else "")
			nameScale.Scale = 1 + 0.5 * (1 - smooth((b - 0.5) / 0.25))
		end
	end
	return step, stop
end

local function play(core)
	local openAt = core:GetAttribute("OpenAt")
	local box, size = core:GetBoundingBox()
	if (box.Position - workspace.CurrentCamera.CFrame.Position).Magnitude > SEE then
		return
	end
	local info = {
		steps = core:GetAttribute("Steps"), odds = core:GetAttribute("Odds"), title = core:GetAttribute("Robot"),
		rarity = core:GetAttribute("RarityText"), color = core:GetAttribute("RarityColor"),
	}
	info.plan = Hatch.plan(info.steps)
	local landId, slot, robots = core:GetAttribute("LandId"), core:GetAttribute("Slot"), core.Parent.Parent.Robots
	local start, scale, tall, home = core:GetPivot(), core:GetScale(), size.Y, box.Position
	info.ground = home - Vector3.yAxis * size.Y / 2
	local middle = start:ToObjectSpace(CFrame.new(home)).Position -- of the core, seen from its pivot

	local folder = Instance.new("Folder")
	folder.Name = "HatchShow"
	local heart = Instance.new("Part")
	heart.Size, heart.Transparency, heart.Anchored, heart.CanCollide, heart.CanTouch, heart.CanQuery = Vector3.one, 1, true, false, false, false
	heart.Position = home
	heart.Parent = folder
	local light = Instance.new("PointLight")
	light.Range, light.Shadows, light.Parent = 40, false, heart
	local pulled = emitter(heart, {
		Shape = Enum.ParticleEmitterShape.Sphere, ShapeStyle = Enum.ParticleEmitterShapeStyle.Surface, ShapeInOut = Enum.ParticleEmitterShapeInOut.Inward,
		SpreadAngle = Vector2.zero, Lifetime = NumberRange.new(0.7, 1), Speed = NumberRange.new(14, 20),
		Size = NumberSequence.new(1.2, 0.2), Transparency = NumberSequence.new(0.6, 0),
	})
	local sparks = emitter(heart, {
		Lifetime = NumberRange.new(0.5, 1.3), Speed = NumberRange.new(14, 40), Drag = 2, Acceleration = Vector3.yAxis * -16,
		Size = NumberSequence.new(1.6, 0), Transparency = NumberSequence.new(0, 1),
	})
	local ring = Instance.new("Part")
	ring.Shape, ring.Material, ring.Color, ring.Transparency = Enum.PartType.Cylinder, Enum.Material.Neon, info.color, 1
	ring.Anchored, ring.CanCollide, ring.CanTouch, ring.CanQuery, ring.CastShadow = true, false, false, false, false
	ring.Parent = folder
	local pieces = {}
	local meshes = {}
	for _, part in core:GetChildren() do
		if part:IsA("BasePart") and part.Transparency < 0.5 then
			table.insert(meshes, part)
		end
	end
	for i = 1, PIECES do
		local wedge = Instance.new("WedgePart")
		wedge.Anchored, wedge.CanCollide, wedge.CanTouch, wedge.CanQuery, wedge.CastShadow = true, false, false, false, false
		local from = meshes[(i - 1) % math.max(1, #meshes) + 1]
		wedge.Color, wedge.Material = if from then from.Color else info.color, Enum.Material.SmoothPlastic
		wedge.Size, wedge.Transparency = Vector3.one * random:NextNumber(0.6, 1.8), 1
		wedge.Parent = folder
		local way = random:NextUnitVector()
		pieces[i] = { part = wedge, way = Vector3.new(way.X, math.abs(way.Y), way.Z) * random:NextNumber(14, 24 + info.steps * 6), turn = random:NextUnitVector() * random:NextNumber(4, 10) }
	end
	folder.Parent = workspace

	local frame, stop
	if landId == player:GetAttribute("LandId") then
		frame, stop = cutscene(info)
	end

	local lastStep, burst, top = 1, false, home
	local link
	link = RunService.RenderStepped:Connect(function()
		local t = workspace:GetServerTimeNow() - openAt
		local b = t - info.plan.boom
		local show = Hatch.show(math.max(t, 0), info.steps)
		if b > AFTER + 0.2 or (b < -0.3 and not core.Parent) then -- over, or the core was replaced
			link:Disconnect()
			if stop then
				stop()
			end
			folder:Destroy()
			return
		end
		local color = if show.step == info.steps then info.color else Color3.fromHex(STEP_COLORS[show.step])
		if b < 0 then
			local height = tall + (show.size - tall) * smooth(t / 0.6) -- first to the small size
			if t > info.plan.intro then
				height = show.size
			end
			local at = info.ground + Vector3.yAxis * (height / 2 + show.up)
			if core.Parent then
				local new = math.max(0.02, scale * height / tall)
				core:ScaleTo(new)
				core:PivotTo(CFrame.new(at) * start.Rotation * show.lean * CFrame.new(-middle * new / scale))
			end
			heart.Position, top = at, info.ground + Vector3.yAxis * (14 / 2 + show.up)
			local reach = 12 + show.size
			heart.Size = Vector3.one * reach
			pulled.Color, sparks.Color, light.Color = ColorSequence.new(Color3.new(1, 1, 1), color), ColorSequence.new(Color3.new(1, 1, 1), color), color
			pulled.Speed = NumberRange.new(reach * 0.45, reach * 0.6)
			pulled.Rate = if t < info.plan.intro or show.quiet then 0 else 30 + 110 * show.wild
			light.Brightness = 0.5 + 3 * show.wild
			if show.step > lastStep then
				lastStep = show.step
				sparks:Emit(20 + 15 * show.step)
			end
		else
			if not burst then
				burst = true
				if core.Parent then
					core:PivotTo(CFrame.new(0, -500, 0)) -- the server takes it away in a moment
				end
				pulled.Rate = 0
				sparks.Color = ColorSequence.new(Color3.new(1, 1, 1), info.color)
				heart.Size = Vector3.one
				sparks:Emit(90 + 50 * info.steps)
			end
			light.Brightness, light.Range = 8 * math.max(0, 1 - b / 1.2), 60
			local u = math.min(b / 1, 1)
			local wide = (1 - (1 - u) ^ 2) * 2 * (24 + 8 * info.steps) + 0.1
			ring.Size = Vector3.new(0.2, wide, wide)
			ring.CFrame = CFrame.new(info.ground + Vector3.yAxis * 0.2) * CFrame.Angles(0, 0, math.pi / 2)
			ring.Transparency = 0.5 + 0.5 * u
			for _, piece in pieces do
				local to = heart.Position + piece.way * b - Vector3.yAxis * 24 * b * b
				local under = to.Y < info.ground.Y + 0.4
				piece.part.Transparency = if b > 1.5 then math.min(1, (b - 1.5) * 2.5) else 0
				if not under then
					piece.part.CFrame = CFrame.new(to) * CFrame.Angles(piece.turn.X * b, piece.turn.Y * b, piece.turn.Z * b)
				end
			end
			if not info.robotHeight then
				local robot = robots:FindFirstChild("Robot" .. slot)
				if robot and robot.PrimaryPart then
					local _, full = robot:GetBoundingBox()
					info.robotHeight = full.Y
				end
			end
		end
		if frame then
			frame(t, show, heart.Position, color)
		end
	end)
end

local function watch(core)
	core:GetAttributeChangedSignal("OpenAt"):Connect(function()
		if core:GetAttribute("OpenAt") then
			play(core)
		end
	end)
end
CollectionService:GetInstanceAddedSignal("Hatching"):Connect(watch)
for _, core in CollectionService:GetTagged("Hatching") do
	watch(core)
end
