-- The Whisper Nebula as this player sees and hears it: fog near it, three whispers of which only
-- the true one grows toward the heart, and faint lights that drift the same way for players who
-- hear nothing. It also plays the sounds of the derelict ship. Everything here is local, made on arriving and removed on leaving. It uses
-- positions from PlaceRules only and never looks for the nebula's parts, which may not be loaded.
local GuiService = game:GetService("GuiService")
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Assets = require(Shared:WaitForChild("Assets"))
local Layout = require(Shared:WaitForChild("Layout"))
local PlaceRules = require(Shared:WaitForChild("PlaceRules"))
local WorldLight = require(Shared:WaitForChild("WorldLight"))

local Remotes = require(script.Parent.Remotes)
local Sounds = require(script.Parent.Sounds)

local PlaceFx = {}

local NEBULA = "whisper_nebula"
local CHECK = 0.1
local FOG_COLOR, FOG_DECAY = Color3.fromRGB(176, 96, 200), Color3.fromRGB(62, 40, 130)
local FOG_DENSITY, FOG_HAZE = 0.62, 6
local STILL_SHARE = 0.45 -- of the fog, under ReducedMotion
local SMOKE = "rbxasset://textures/particles/smoke_main.dds" -- comes with the engine

local WHISPER_LOUDNESS = 5 -- times the sound's own volume: both recordings are very quiet
local WHISPERS = { { at = PlaceRules.nebula.heart, isTrue = true, name = "whisper_true", speed = 1 } }
for i, at in PlaceRules.nebula.falseSources do
	table.insert(WHISPERS, { at = at, isTrue = false, name = "whisper_false", speed = if i == 1 then 0.8 else 1.15 })
end

local LIGHT_EVERY = 2.6
local LIGHT_SECONDS = 2.2
local LIGHT_NEAR, LIGHT_FAR = 16, 40 -- studs ahead of the player

local function vec(p): Vector3
	return Vector3.new(p.x, p.y, p.z)
end

local centre = vec(Layout.places[NEBULA].center)
local heart = vec(PlaceRules.toWorld(NEBULA, PlaceRules.nebula.heart))

---------------------------------------------------------------- fog
local fog: Atmosphere? = nil
local mist: Part? = nil

local function clearMist()
	if mist then
		mist:Destroy()
		mist = nil
	end
end

local function updateFog(eye: Vector3, still: boolean)
	local depth = PlaceRules.fogDepth((eye - centre).Magnitude)
	if depth <= 0 then
		if fog then
			fog:Destroy()
			fog = nil
		end
		clearMist()
		return
	end
	local air = fog
	if not air or not air.Parent then
		air = Instance.new("Atmosphere")
		air.Name = "WhisperFog"
		air.Color = FOG_COLOR
		air.Decay = FOG_DECAY
		air.Glare = 0
		air.Offset = 0
		fog = air
	end
	local share = depth * (if still then STILL_SHARE else 1)
	air.Density = FOG_DENSITY * share
	air.Haze = FOG_HAZE * share
	air.Parent = Lighting

	if still then
		clearMist()
		return
	end
	local cloud = mist
	if not cloud or not cloud.Parent then
		cloud = Instance.new("Part")
		cloud.Name = "WhisperMist"
		cloud.Anchored = true
		cloud.CanCollide = false
		cloud.CanQuery = false
		cloud.CanTouch = false
		cloud.Transparency = 1
		cloud.Size = Vector3.new(110, 60, 110)
		local e = Instance.new("ParticleEmitter")
		e.Name = "Mist"
		e.Texture = SMOKE
		e.Color = ColorSequence.new(Color3.fromRGB(255, 130, 225), Color3.fromRGB(110, 120, 255))
		e.LightEmission = 0.35
		e.LightInfluence = 0
		e.Lifetime = NumberRange.new(5, 9)
		e.Speed = NumberRange.new(1, 4)
		e.SpreadAngle = Vector2.new(180, 180)
		e.Rotation = NumberRange.new(0, 360)
		e.RotSpeed = NumberRange.new(-12, 12)
		e.Size = NumberSequence.new(10)
		e.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(0.35, 0.8),
			NumberSequenceKeypoint.new(1, 1),
		})
		e.Parent = cloud
		cloud.Parent = workspace
		mist = cloud
	end
	cloud.CFrame = CFrame.new(eye)
	local emitter = cloud:FindFirstChildOfClass("ParticleEmitter")
	if emitter then
		emitter.Rate = 22 * depth
	end
end

---------------------------------------------------------------- whispers
local voices: { { sound: Sound, holder: Attachment, at: Vector3, isTrue: boolean, loud: number } } = {}

local function clearWhispers()
	for _, voice in voices do
		voice.holder:Destroy()
	end
	table.clear(voices)
end

local function startWhispers()
	for _, w in WHISPERS do
		local def = Assets.sounds[w.name]
		local at = vec(PlaceRules.toWorld(NEBULA, w.at))
		local holder = Instance.new("Attachment")
		holder.Name = "Whisper"
		holder.Parent = workspace.Terrain
		holder.WorldPosition = at
		local sound = Instance.new("Sound")
		sound.SoundId = def.id
		sound.Looped = true
		sound.PlaybackSpeed = w.speed
		sound.Volume = 0
		-- the volume is ours (PlaceRules); the engine only gives the direction
		sound.RollOffMinDistance = 1000
		sound.RollOffMaxDistance = 2000
		local group = SoundService:FindFirstChild("Effects")
		if group and group:IsA("SoundGroup") then
			sound.SoundGroup = group -- so the mute button works
		end
		sound.Parent = holder
		sound:Play()
		table.insert(voices, { sound = sound, holder = holder, at = at, isTrue = w.isTrue, loud = def.volume * WHISPER_LOUDNESS })
	end
end

local function updateWhispers(eye: Vector3)
	if (eye - centre).Magnitude > Layout.places[NEBULA].radius then
		clearWhispers()
		return
	end
	if #voices == 0 then
		startWhispers()
	end
	for _, voice in voices do
		voice.sound.Volume = voice.loud * PlaceRules.whisperVolume(voice.isTrue, (eye - voice.at).Magnitude)
	end
end

---------------------------------------------------------------- lights
local nextLight = 0

-- One faint light ahead of the player, drifting toward the heart; under ReducedMotion it stays
-- where it is and only fades in and out.
local function showLight(from: Vector3, still: boolean)
	local way = heart - from
	local distance = way.Magnitude
	if distance < LIGHT_NEAR * 1.5 then
		return
	end
	local dir = way.Unit
	local start = from + dir * math.min(LIGHT_NEAR, distance)
	local stop = from + dir * math.min(LIGHT_FAR, distance)
	local dot = Instance.new("Part")
	dot.Name = "WhisperLight"
	dot.Shape = Enum.PartType.Ball
	dot.Size = Vector3.one * 1.3
	dot.Material = Enum.Material.Neon
	dot.Color = Color3.fromRGB(255, 225, 250)
	dot.Anchored = true
	dot.CanCollide = false
	dot.CanQuery = false
	dot.CanTouch = false
	dot.CastShadow = false
	dot.Transparency = 1
	dot.Position = if still then start:Lerp(stop, 0.5) else start
	local glow = Instance.new("PointLight")
	glow.Color = Color3.fromRGB(255, 170, 240)
	glow.Range = 14
	glow.Brightness = 0
	glow.Parent = dot
	dot.Parent = workspace
	local half = TweenInfo.new(LIGHT_SECONDS / 2, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, 0, true)
	TweenService:Create(dot, half, { Transparency = 0.3 }):Play()
	TweenService:Create(glow, half, { Brightness = WorldLight.MAX }):Play()
	if not still then
		TweenService:Create(dot, TweenInfo.new(LIGHT_SECONDS, Enum.EasingStyle.Linear), { Position = stop }):Play()
	end
	task.delay(LIGHT_SECONDS + 0.1, function()
		dot:Destroy()
	end)
end

local function updateLights(still: boolean)
	local character = Players.LocalPlayer.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not root or not root:IsA("BasePart") or os.clock() < nextLight then
		return
	end
	if (root.Position - centre).Magnitude <= Layout.places[NEBULA].radius then
		nextLight = os.clock() + LIGHT_EVERY
		showLight(root.Position, still)
	end
end

---------------------------------------------------------------- start
function PlaceFx.start()
	-- the ship's cells and vault: the server tells those aboard what sounds where
	task.spawn(function()
		Remotes.event("PlaceSound").OnClientEvent:Connect(function(name, at)
			Sounds.playAt(name, at)
		end)
	end)
	local since = 0
	local warned = false
	RunService.Heartbeat:Connect(function(dt)
		since += dt
		if since < CHECK then
			return
		end
		since = 0
		local camera = workspace.CurrentCamera
		if not camera then
			return
		end
		local eye = camera.CFrame.Position
		local still = GuiService.ReducedMotionEnabled
		local ok, err = pcall(function()
			updateFog(eye, still)
			updateWhispers(eye)
			updateLights(still)
		end)
		if not ok and not warned then
			warned = true
			warn("PlaceFx: " .. tostring(err))
		end
	end)
end

return PlaceFx
