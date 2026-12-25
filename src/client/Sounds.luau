-- All of the game's sound: pooled effects, looping handles, music by area, and the Settings window behind the Sound button.
-- A sound that is missing or does not load stays silent; nothing here errors or waits.
-- Ui and UiKit require this module, so they are required only inside start().
local ContentProvider = game:GetService("ContentProvider")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Assets = require(Shared:WaitForChild("Assets"))
local SoundRules = require(Shared:WaitForChild("SoundRules"))

local MUSIC_CHECK = 0.25
local MODE_WAIT = 10 -- seconds the music waits at most for what the player chose the last time
local RESUME_WINDOW = 30 -- seconds a faded-out loop keeps its place
local CUT_FADE = 0.2
local ROLL_OFF = { min = 12, max = 180 }
local ROLL_OFFS = {
	boss_roar = { min = 60, max = 600 },
	vault_open = { min = 20, max = 200 },
	vault_close = { min = 20, max = 200 },
	meteor_fall = { min = 20, max = 400 },
	meteor_impact = { min = 25, max = 500 },
	nomad_arrive = { min = 150, max = 1500 },
	nomad_leave = { min = 150, max = 1500 },
	nomad_hum = { min = 30, max = 250 },
	shot_rifle = { min = 15, max = 300 },
	shot_gatling = { min = 15, max = 260 },
	shot_scatter = { min = 15, max = 260 },
	shot_lance = { min = 20, max = 350 },
	shot_launcher = { min = 20, max = 350 },
	shot_carbine = { min = 15, max = 300 },
	gun_hit = { min = 20, max = 300 },
}

local MUSIC = {} -- Assets.sounds name -> true for the music tracks
for _, track in SoundRules.tracks do
	MUSIC[track] = true
end

local Sounds = {}

local mode = "all"
local modeKnown = false -- the saved one has come, or the player has chosen
local modeListeners: { (string) -> () } = {}
local showMode: (() -> ())? = nil -- marks it on the button and in the window
local groups: { [string]: SoundGroup } = {}
local folder: Folder? = nil
local pools: { [string]: { any } } = {}
local lastStart: { [string]: number } = {}
local loops: { [string]: any } = {}
local bosses: { [string]: boolean } = {}
local warned = false

-- Sound must never break the caller.
local function safely(fn, ...)
	local ok, err = pcall(fn, ...)
	if not ok and not warned then
		warned = true
		warn("Sounds: " .. tostring(err))
	end
end

local function group(name: string): SoundGroup
	local existing = groups[name]
	if existing and existing.Parent then
		return existing
	end
	local created = Instance.new("SoundGroup")
	created.Name = name
	local music, effects = SoundRules.groupVolumes(mode)
	created.Volume = if name == "Music" then music else effects
	created.Parent = SoundService
	groups[name] = created
	return created
end

local function home(): Folder
	if folder and folder.Parent then
		return folder
	end
	local created = Instance.new("Folder")
	created.Name = "PooledSounds"
	created.Parent = SoundService
	folder = created
	return created
end

local function newSound(name: string, def, groupName: string): Sound
	local sound = Instance.new("Sound")
	sound.Name = name
	sound.SoundId = def.id
	sound.Volume = def.volume
	sound.Looped = def.looped
	sound.SoundGroup = group(groupName)
	return sound
end

-- How a sound in the world fades with the distance.
local function rollOff(name: string, sound: Sound)
	local range = ROLL_OFFS[name] or ROLL_OFF
	sound.RollOffMode = Enum.RollOffMode.InverseTapered
	sound.RollOffMinDistance = range.min
	sound.RollOffMaxDistance = range.max
end

---------------------------------------------------------------- effects
local function newVoice(name: string, def, spatial: boolean)
	local voice = { sound = newSound(name, def, "Effects"), holder = nil :: Attachment?, startedAt = 0, token = 0, fade = nil :: Tween? }
	if spatial then
		local holder = Instance.new("Attachment")
		holder.Name = "SoundAt_" .. name
		holder.Parent = workspace.Terrain
		rollOff(name, voice.sound)
		voice.sound.Parent = holder
		voice.holder = holder
	else
		voice.sound.Parent = home()
	end
	return voice
end

local function emit(name: string, position: Vector3?, props)
	local def = Assets.sounds[name]
	if not def or mode == "allOff" then
		return
	end
	-- a sound too far away to be heard must not take a voice or start the gap
	if position then
		local camera = workspace.CurrentCamera
		if camera and (camera.CFrame.Position - position).Magnitude > (ROLL_OFFS[name] or ROLL_OFF).max then
			return
		end
	end
	local key = if position then name .. "@" else name
	local pool = pools[key]
	if not pool then
		pool = {}
		pools[key] = pool
	end
	local states = {}
	for i, voice in pool do
		states[i] = { playing = voice.sound.Parent ~= nil and voice.sound.IsPlaying, startedAt = voice.startedAt }
	end
	local now = os.clock()
	local index = SoundRules.claim(states, SoundRules.limit(name), now, lastStart[key])
	if not index then
		return
	end
	local voice = pool[index]
	if not voice or not voice.sound.Parent or (voice.holder and not voice.holder.Parent) then
		voice = newVoice(name, def, position ~= nil)
		pool[index] = voice
	end
	lastStart[key] = now
	voice.startedAt = now
	voice.token += 1
	if voice.fade then
		voice.fade:Cancel()
		voice.fade = nil
	end
	local sound = voice.sound
	if voice.holder and position then
		voice.holder.WorldPosition = position
	end
	sound:Stop()
	sound.Volume = props.volume or def.volume
	sound.PlaybackSpeed = props.speed or SoundRules.speed(name, math.random())
	sound.TimePosition = def.startAt or 0
	sound:Play()
	if def.stopAfter then
		local token = voice.token
		task.delay(math.max(def.stopAfter - CUT_FADE, 0), function()
			if voice.token ~= token then
				return
			end
			local fade = TweenService:Create(sound, TweenInfo.new(CUT_FADE), { Volume = 0 })
			voice.fade = fade
			fade:Play()
			task.delay(CUT_FADE, function()
				if voice.token == token then
					sound:Stop()
				end
			end)
		end)
	end
end

-- A sound heard the same everywhere. props: volume.
function Sounds.play(name: string, props: any?)
	safely(emit, name, nil, props or {})
end

-- A sound in the world, at a Vector3 or where a part or model is now. props: volume, speed (its pitch).
function Sounds.playAt(name: string, at: any, props: any?)
	safely(function()
		local position = if typeof(at) == "Vector3" then at elseif typeof(at) == "Instance" then at:GetPivot().Position else nil
		if position then
			emit(name, position, props or {})
		end
	end)
end

---------------------------------------------------------------- loops
--[[ Sounds.loop(name) -> { start(fadeSeconds?), stop(fadeSeconds?) }
One handle per name. A stopped loop keeps its place for a while, so starting it again soon
goes on where it was. ]]
function Sounds.loop(name: string)
	local existing = loops[name]
	if existing then
		return existing
	end
	local sound: Sound? = nil
	local tween: Tween? = nil
	local token = 0
	local paused = false -- IsPaused is also true for a sound that never played

	local function fadeTo(volume: number, seconds: number)
		if tween then
			tween:Cancel()
		end
		tween = TweenService:Create(sound :: Sound, TweenInfo.new(seconds, Enum.EasingStyle.Linear), { Volume = volume })
		tween:Play()
	end

	local handle = {}
	function handle.start(seconds: number?)
		safely(function()
			local def = Assets.sounds[name]
			if not def then
				return
			end
			if not sound or not sound.Parent then
				local groupName = if MUSIC[name] then "Music" else "Effects"
				local created = newSound(name, def, groupName)
				created.Looped = true
				created.Volume = 0
				created.Parent = home()
				sound = created
			end
			token += 1
			local current = sound :: Sound
			if paused then
				paused = false
				current:Resume()
			elseif not current.IsPlaying then
				current.Volume = 0
				current:Play()
			end
			fadeTo(def.volume, seconds or 0.3)
		end)
	end
	function handle.stop(seconds: number?)
		safely(function()
			if not sound then
				return
			end
			token += 1
			local mine = token
			local duration = seconds or 0.3
			fadeTo(0, duration)
			task.delay(duration, function()
				if token ~= mine or not sound then
					return
				end
				sound:Pause()
				paused = true
				task.delay(RESUME_WINDOW, function()
					if token == mine and sound then
						paused = false
						sound:Stop()
					end
				end)
			end)
		end)
	end
	loops[name] = handle
	return handle
end

-- A loop that belongs to a thing in the world (a part or an attachment): it moves and goes away
-- with it. Asked again for the same thing, it returns the sound that is there.
function Sounds.attach(name: string, parent: Instance): Sound?
	local sound: Sound? = nil
	safely(function()
		local def = Assets.sounds[name]
		if not def then
			return
		end
		local there = parent:FindFirstChild(name)
		if there and there:IsA("Sound") then
			if not there.IsPlaying then
				there:Play() -- it came back with a model that streamed out
			end
			sound = there
			return
		end
		local created = newSound(name, def, "Effects")
		created.Looped = true
		rollOff(name, created)
		created.Parent = parent
		created:Play()
		sound = created
	end)
	return sound
end

---------------------------------------------------------------- music
local area: string? = nil

-- Told by BossFx whether a planet's guardian is out.
function Sounds.setBoss(planetId: string, out: boolean)
	bosses[planetId] = out
end

local function updateMusic()
	local character = Players.LocalPlayer.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local position = nil
	if root and root:IsA("BasePart") then
		local p = root.Position
		position = { x = p.X, y = p.Y, z = p.Z }
	end
	local nextArea = SoundRules.areaFor({
		position = position,
		meditating = character ~= nil and character:GetAttribute("Meditating") == true,
		bosses = bosses,
		current = area,
	})
	if nextArea == area then
		return
	end
	local fade = SoundRules.fadeFor(area, nextArea)
	if area then
		Sounds.loop(SoundRules.tracks[area]).stop(fade)
	end
	area = nextArea
	Sounds.loop(SoundRules.tracks[nextArea]).start(fade)
end

---------------------------------------------------------------- character sounds
-- The default footsteps, jumps and landings have no SoundGroup, so muting would miss them.
local function toEffects(instance: Instance)
	if instance:IsA("Sound") and instance.SoundGroup == nil then
		instance.SoundGroup = group("Effects")
	end
end

local function watchCharacters()
	-- one connection per player, replaced on respawn and dropped when the player leaves
	local watching: { [Player]: RBXScriptConnection } = {}
	local function watch(player: Player, character: Model)
		if watching[player] then
			watching[player]:Disconnect()
		end
		watching[player] = character.DescendantAdded:Connect(toEffects)
		for _, descendant in character:GetDescendants() do
			toEffects(descendant)
		end
	end
	local function join(player: Player)
		player.CharacterAdded:Connect(function(character)
			watch(player, character)
		end)
		-- one that was too far away to be there yet
		player:GetPropertyChangedSignal("Character"):Connect(function()
			if player.Character then
				watch(player, player.Character)
			end
		end)
		if player.Character then
			watch(player, player.Character)
		end
	end
	Players.PlayerAdded:Connect(join)
	Players.PlayerRemoving:Connect(function(player)
		if watching[player] then
			watching[player]:Disconnect()
			watching[player] = nil
		end
	end)
	for _, player in Players:GetPlayers() do
		join(player)
	end
end

---------------------------------------------------------------- settings
local MODES = { { mode = "all", text = "All on" }, { mode = "musicOff", text = "Music off" }, { mode = "allOff", text = "All off" } }
local UI_SIZES = { { size = 0.9, text = "90%" }, { size = 1, text = "100%" }, { size = 1.15, text = "115%" } }

local function applyMode()
	local music, effects = SoundRules.groupVolumes(mode)
	group("Music").Volume = music
	group("Effects").Volume = effects
	if showMode then
		showMode()
	end
end

-- "all", "musicOff" or "allOff". saved: it comes from the server and need not be sent there.
function Sounds.setMode(new: string, saved: boolean?)
	mode, modeKnown = new, true
	safely(applyMode)
	if not saved then
		for _, f in modeListeners do
			task.spawn(f, new)
		end
	end
end

-- f(mode) runs when the player has chosen one.
function Sounds.onMode(f: (string) -> ())
	table.insert(modeListeners, f)
end

-- The Sound button opens Settings. Its page "Sound" also has the size of the interface, but not on a phone, where
-- another size does not fit or cannot be read.
local function buildSettings()
	local Ui = require(script.Parent.Ui)
	local UiKit = require(script.Parent.UiKit)
	local button: TextButton
	local modeButtons, sizeButtons = {}, {}

	local function mark()
		button:SetAttribute("Crossed", mode == "allOff")
		button:SetAttribute("Art", if mode == "musicOff" then "sound_music_off" else "sound")
		for own, one in modeButtons do
			UiKit.setButton(one, { selected = own == mode, color = if own == mode then "green" else "sky" })
		end
		for own, one in sizeButtons do
			UiKit.setButton(one, { selected = own == Ui.uiSize(), color = if own == Ui.uiSize() then "green" else "sky" })
		end
	end

	-- a row of three buttons
	local function row(body: Frame, y: number, count: number, high: number, wide: number, make: (number, UDim2, UDim2) -> ())
		local step = wide + 14
		for i = 1, count do
			make(i, UDim2.fromOffset(wide, high), UDim2.new(0.5, (i - (count + 1) / 2) * step - wide / 2, 0, y))
		end
	end

	local function show(body: Frame)
		local phone = Ui.view().kind == "phone"
		table.clear(modeButtons)
		table.clear(sizeButtons)
		row(body, if phone then 44 else 24, #MODES, if phone then 124 else 134, if phone then 140 else 160, function(i, size, position)
			local own = MODES[i]
			modeButtons[own.mode] = UiKit.button(body, {
				name = "Mode_" .. own.mode, text = own.text, art = if own.mode == "musicOff" then "sound_music_off" else "sound", stack = true,
				color = "sky", size = size, position = position, textSize = if phone then 20 else 24,
				onClick = function()
					Sounds.setMode(own.mode)
				end,
			})
			if own.mode == "allOff" then
				local bar = UiKit.plate(modeButtons[own.mode], "red", {
					name = "Crossed", size = UDim2.fromOffset(78, 12), position = UDim2.new(0.5, 0, 0, if phone then 44 else 48), anchor = Vector2.new(0.5, 0.5),
					corner = 6, stroke = 3, lip = 3, gloss = false,
				})
				bar.frame.Rotation = -45
				bar.frame.ZIndex = 8
			end
		end)
		if not phone then
			UiKit.text(body, "UI size", { name = "SizeTitle", size = 24, font = "display", ink = "text", box = UDim2.new(1, 0, 0, 32), position = UDim2.fromOffset(0, 184) })
			row(body, 226, #UI_SIZES, 72, 160, function(i, size, position)
				local own = UI_SIZES[i]
				sizeButtons[own.size] = UiKit.button(body, {
					name = "Size_" .. own.text, text = own.text, color = "sky", size = size, position = position, textSize = 30,
					onClick = function()
						Ui.setUiSize(own.size) -- draws this page again if the screen has room for it
						mark()
					end,
				})
			end)
		end
		mark()
	end

	local window = Ui.window("Settings", { title = "Settings", w = 560, h = 420, phone = { w = 480, h = 280 } })
	Ui.addPage("Settings", {
		id = "sound", title = "Sound", art = "sound", order = 1, show = show,
		hide = function()
			table.clear(modeButtons)
			table.clear(sizeButtons)
		end,
	})
	button = Ui.hudButton("sound", "Sound", function()
		if window.isOpen() then
			window.close()
		else
			window.open()
		end
	end)
	showMode = mark
	mark()
end

-- Fetches the effects ahead of their first use. The sounds made for it stay as voices: a new one would be late.
local function preload()
	local made = {}
	local function fill(key: string, name: string, def, count: number, spatial: boolean)
		local pool = pools[key] or {}
		pools[key] = pool
		for i = #pool + 1, count do
			pool[i] = newVoice(name, def, spatial)
			table.insert(made, pool[i].sound)
		end
	end
	for name, def in Assets.sounds do
		if not def.looped then
			local ready, voices = SoundRules.ready[name], SoundRules.limit(name).voices
			fill(name, name, def, if ready then voices else 1, false)
			if ready then
				fill(name .. "@", name, def, voices, true)
			end
		end
	end
	pcall(function()
		ContentProvider:PreloadAsync(made)
	end)
end

function Sounds.start()
	applyMode()
	task.spawn(safely, preload)
	task.spawn(function()
		local latest = os.clock() + MODE_WAIT
		while true do
			if modeKnown or os.clock() >= latest then
				safely(updateMusic)
			end
			task.wait(MUSIC_CHECK)
		end
	end)
	safely(watchCharacters)
	safely(buildSettings)
end

return Sounds
