-- Client side of meditation: the Meditate button, ending it from input, the seated pose and floating
-- wings on every meditating character, and the local vignette and drifting particles.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Ui = require(script.Parent.Ui)
local State = require(script.Parent.State)
local Remotes = require(script.Parent.Remotes)
local FlightController = require(script.Parent.FlightController)
local WingVisuals = require(script.Parent.WingVisuals)
local MiningController = require(script.Parent.MiningController)
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Catalog = require(Shared:WaitForChild("Catalog"))
local Format = require(Shared:WaitForChild("Format"))
local Layout = require(Shared:WaitForChild("Layout"))
local Rules = require(Shared:WaitForChild("Rules"))

local MeditationController = {}

local player = Players.LocalPlayer
local IDLE_TEXT = "Meditate"
local INPUT_GRACE = 0.4 -- seconds after starting in which input does not end it
local MOVE_THRESHOLD = 0.1
local LANDING_WAIT = 4 -- seconds to fall to the floor after stopping flight

local button: TextButton? = nil
local meditateFn: RemoteFunction? = nil
local busy = false
local startedAt = 0

---------------------------------------------------------------- helpers
local function localCharacter(): Model?
	return player.Character
end

local function isMeditating(): boolean
	local character = localCharacter()
	return character ~= nil and character:GetAttribute("Meditating") == true
end

local function insideZone(): boolean
	local character = localCharacter()
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not root or not root:IsA("BasePart") then
		return false
	end
	local zone = Layout.station.auraZone
	local dx, dz = root.Position.X - zone.center.x, root.Position.Z - zone.center.z
	return math.sqrt(dx * dx + dz * dz) <= zone.radius
end

-- art says whether a press starts meditating or the button is showing the income
local function setButton(text: string, art: string, on: boolean)
	if button then
		button.Text = text
		button:SetAttribute("Art", art)
		button:SetAttribute("On", on)
	end
end

local function refreshButton()
	if not isMeditating() then
		setButton(IDLE_TEXT, "meditate", false)
		return
	end
	local profile = State.get()
	if insideZone() then
		local points = if profile and profile.passes and profile.passes.meditation2x then 2 else 1
		setButton("+" .. Format.short(points * 60 / Catalog.constants.auraPointSeconds) .. "/min", "aura", true)
	else
		local rate = if profile then math.floor(Rules.meditationRate(profile)) else 0
		setButton("+" .. Format.short(rate) .. "/min", "coins", true)
	end
end

local function requestStop()
	if not isMeditating() or busy then
		return
	end
	busy = true
	task.spawn(function()
		pcall(function()
			(meditateFn :: RemoteFunction):InvokeServer(false)
		end)
		busy = false
	end)
end

-- After flight stops the character still has to drop to the floor before it can sit down.
local function waitForFloor(): boolean
	local deadline = os.clock() + LANDING_WAIT
	while os.clock() < deadline do
		local character = localCharacter()
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		if not humanoid then
			return false
		end
		if humanoid.FloorMaterial ~= Enum.Material.Air then
			task.wait(0.3) -- let the server see the landing
			return true
		end
		task.wait(0.1)
	end
	return false
end

-- Why the server said no.
local REASONS: { [string]: string } = {
	fight = "You can't meditate in a guardian fight.",
	floor = "Stand on the ground to meditate.",
	defeated = "You can't meditate while you are defeated.",
	soon = "Wait a moment, then meditate again.",
}

local function toggle()
	if busy then
		return
	end
	if isMeditating() then
		requestStop()
		return
	end
	if FlightController.isOverOpenSpace() then
		Ui.notify("Land first, then meditate.", "bad") -- there is no floor to wait for
		return
	end
	if Ui.anyOpen() then
		Ui.closeAll()
	end
	local wasFlying = FlightController.isFlying()
	if wasFlying then
		FlightController.stop()
	end
	busy = true
	task.spawn(function()
		if wasFlying and not waitForFloor() then
			busy = false
			Ui.notify("Land first, then meditate.", "bad")
			return
		end
		local ok, accepted, reason = pcall(function()
			return (meditateFn :: RemoteFunction):InvokeServer(true)
		end)
		busy = false
		if ok and accepted then
			startedAt = os.clock()
		else
			Ui.notify(if ok then REASONS[reason] or "That did not work. Try again." else "That did not work. Try again.", "bad")
		end
	end)
end

---------------------------------------------------------------- seated pose (R15 only)
-- Joint offsets are not replicated, so every client poses every meditating character itself and puts the
-- saved values back afterwards. A joint is a Motor6D (C0) or, on avatars with the upgraded joints, an
-- AnimationConstraint (its Attachment0). An R6 or unexpected rig gets no pose.
type Joint = { instance: Instance, property: string }
type Posed = { { joint: Joint, original: CFrame } }
local posed: { [Model]: Posed } = {}

local POSE_WAIT = 5 -- seconds to wait for a streaming character's joints

local function jointByName(character: Model, name: string): Joint?
	for _, d in character:GetDescendants() do
		if d.Name == name then
			if d:IsA("Motor6D") then
				return { instance = d, property = "C0" }
			elseif d:IsA("AnimationConstraint") and d.Attachment0 then
				return { instance = d.Attachment0, property = "CFrame" }
			end
		end
	end
	return nil
end

local function turn(x: number, y: number, z: number): CFrame
	return CFrame.Angles(math.rad(x), math.rad(y), math.rad(z))
end

-- Cross-legged: thighs level and splayed, rolled so the knees fold the shins inward across each other.
local function poseDeltas(hipHeight: number): { [string]: CFrame }
	return {
		LeftHip = turn(0, 48, 0) * turn(96, 0, 0) * turn(0, 90, 0),
		RightHip = turn(0, -48, 0) * turn(86, 0, 0) * turn(0, -90, 0),
		LeftKnee = turn(-138, 0, 0),
		RightKnee = turn(-138, 0, 0),
		LeftShoulder = turn(22, 0, -10),
		RightShoulder = turn(22, 0, 10),
		LeftElbow = turn(40, 0, 0),
		RightElbow = turn(40, 0, 0),
		Root = CFrame.new(0, -0.78 * hipHeight, 0),
	}
end

local REQUIRED = { "Root", "LeftHip", "RightHip", "LeftKnee", "RightKnee" }

local function applyPose(character: Model)
	if posed[character] then
		return
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if not humanoid or humanoid.RigType ~= Enum.HumanoidRigType.R15 then
		return
	end
	local deltas = poseDeltas(humanoid.HipHeight)
	local joints: { [string]: Joint? } = {}
	for name in deltas do
		joints[name] = jointByName(character, name)
	end
	for _, name in REQUIRED do
		if not joints[name] then
			return -- not the rig we expect (or still streaming): stay standing
		end
	end
	local saved: Posed = {}
	for name, delta in deltas do
		local joint = joints[name]
		if joint then
			local target: any = joint.instance
			local original = target[joint.property]
			table.insert(saved, { joint = joint, original = original })
			target[joint.property] = if name == "Root" then delta * original else original * delta
		end
	end
	posed[character] = saved
end

local function clearPose(character: Model)
	local saved = posed[character]
	if not saved then
		return
	end
	posed[character] = nil
	for _, entry in saved do
		-- also when it is out of the world: a joint that streamed out can come back as it was left
		local target: any = entry.joint.instance
		target[entry.joint.property] = entry.original
	end
end

-- Another player's character can stream in already meditating, before all its joints are there.
local function poseWhenReady(character: Model)
	local deadline = os.clock() + POSE_WAIT
	while character.Parent and character:GetAttribute("Meditating") == true and os.clock() < deadline do
		local ok, err = pcall(applyPose, character)
		if not ok then
			warn("MeditationController pose failed: " .. tostring(err))
			return
		end
		if posed[character] then
			return
		end
		task.wait(0.25)
	end
end

local function onMeditatingChanged(character: Model)
	local on = character:GetAttribute("Meditating") == true
	if on then
		task.spawn(poseWhenReady, character)
	else
		pcall(clearPose, character)
	end
	WingVisuals.float(character, on)
	if character == localCharacter() then
		refreshButton()
	end
end

local tracked: { [Model]: boolean } = {} -- one set of connections, however often it is announced

local function track(character: Model)
	if tracked[character] then
		if character:GetAttribute("Meditating") == true and not posed[character] then
			onMeditatingChanged(character)
		end
		return
	end
	tracked[character] = true
	character:GetAttributeChangedSignal("Meditating"):Connect(function()
		onMeditatingChanged(character)
	end)
	-- far away characters stream out, and come back without their pose
	character.AncestryChanged:Connect(function()
		if not character:IsDescendantOf(workspace) then
			pcall(clearPose, character)
		elseif character:GetAttribute("Meditating") == true and not posed[character] then
			onMeditatingChanged(character)
		end
	end)
	character.Destroying:Connect(function()
		tracked[character] = nil
		posed[character] = nil
	end)
	if character:GetAttribute("Meditating") == true then
		task.spawn(onMeditatingChanged, character)
	end
end

-- the character last seen of each player, so that an old one's entries do not stay behind
local followed: { [Player]: Model } = {}

local function forgetPlayer(other: Player)
	local old = followed[other]
	followed[other] = nil
	if old then
		tracked[old] = nil
		posed[old] = nil
	end
end

local function follow(other: Player, character: Model)
	if followed[other] ~= character then
		forgetPlayer(other)
		followed[other] = character
	end
	track(character)
end

local function trackPlayer(other: Player)
	other.CharacterAdded:Connect(function(character)
		follow(other, character)
	end)
	-- one that was too far away to be there yet
	other:GetPropertyChangedSignal("Character"):Connect(function()
		if other.Character then
			follow(other, other.Character)
		end
	end)
	if other.Character then
		task.spawn(follow, other, other.Character)
	end
end

---------------------------------------------------------------- local effects: vignette and drifting particles
local effects: ScreenGui? = nil
local vignette: Frame? = nil
local particleTimer = 0
local particleCount = 0
local MAX_PARTICLES = 24

local function buildEffects()
	local gui = Ui.screen("MeditationFx", 0)
	gui.IgnoreGuiInset = true
	local holder = Instance.new("Frame")
	holder.Name = "Vignette"
	holder.BackgroundTransparency = 1
	holder.Size = UDim2.fromScale(1, 1)
	holder.Visible = false
	holder.Active = false
	holder.Parent = gui
	-- four edge bands fading to clear toward the middle
	local bands = {
		{ UDim2.new(1, 0, 0.3, 0), UDim2.fromScale(0, 0), 90 },
		{ UDim2.new(1, 0, 0.3, 0), UDim2.fromScale(0, 0.7), 270 },
		{ UDim2.new(0.25, 0, 1, 0), UDim2.fromScale(0, 0), 0 },
		{ UDim2.new(0.25, 0, 1, 0), UDim2.fromScale(0.75, 0), 180 },
	}
	for _, def in bands do
		local band = Instance.new("Frame")
		band.BorderSizePixel = 0
		band.BackgroundColor3 = Color3.fromRGB(20, 12, 50)
		band.Size = def[1]
		band.Position = def[2]
		band.Parent = holder
		local gradient = Instance.new("UIGradient")
		gradient.Rotation = def[3]
		gradient.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.45),
			NumberSequenceKeypoint.new(1, 1),
		})
		gradient.Parent = band
	end
	effects, vignette = gui, holder
end

local function spawnParticle()
	if not vignette or particleCount >= MAX_PARTICLES then
		return
	end
	particleCount += 1
	local size = math.random(5, 11)
	local dot = Instance.new("Frame")
	dot.BorderSizePixel = 0
	dot.BackgroundColor3 = Color3.fromRGB(190, 170, 255)
	dot.BackgroundTransparency = 0.5
	dot.Size = UDim2.fromOffset(size, size)
	local x = math.random() * 0.96
	dot.Position = UDim2.fromScale(x, 1.02)
	local round = Instance.new("UICorner")
	round.CornerRadius = UDim.new(1, 0)
	round.Parent = dot
	dot.Parent = vignette
	local life = 5 + math.random() * 3
	local tween = TweenService:Create(dot, TweenInfo.new(life, Enum.EasingStyle.Sine), {
		Position = UDim2.fromScale(math.clamp(x + (math.random() - 0.5) * 0.2, 0, 0.98), -0.05),
		BackgroundTransparency = 1,
	})
	tween:Play()
	task.delay(life + 0.1, function()
		dot:Destroy()
		particleCount -= 1
	end)
end

local function stepEffects(dt: number)
	local on = isMeditating()
	if vignette then
		vignette.Visible = on
	end
	if on then
		particleTimer += dt
		if particleTimer >= 0.3 then
			particleTimer = 0
			spawnParticle()
		end
	end
end

---------------------------------------------------------------- ending from input
local function endFromInput()
	if isMeditating() and os.clock() - startedAt > INPUT_GRACE then
		requestStop()
	end
end

-- Presses on the world (not taken by the interface) that are still down, tracked even while not
-- meditating so that a hold begun earlier counts. The value is the pointer's current position.
local worldHolds: { [InputObject]: Vector2 } = {}

-- Is a held press mining right now? Any other click, tap or camera drag on the world does nothing outside
-- a fight, so it is left alone; in a fight the server ends meditation with the first shot.
local function isMining(): boolean
	local mining = false
	for input, position in worldHolds do
		local state = input.UserInputState
		if state ~= Enum.UserInputState.Begin and state ~= Enum.UserInputState.Change then
			worldHolds[input] = nil -- cancelled without an InputEnded
		elseif not Ui.anyOpen() and MiningController.isMiningTarget(position) then
			mining = true
		end
	end
	return mining
end

local function watchInput()
	UserInputService.InputBegan:Connect(function(input, processed)
		if processed then
			return
		end
		local kind = input.UserInputType
		if kind == Enum.UserInputType.MouseButton1 or kind == Enum.UserInputType.Touch then
			worldHolds[input] = Vector2.new(input.Position.X, input.Position.Y)
		end
	end)
	UserInputService.InputChanged:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.Touch then
			if worldHolds[input] then
				worldHolds[input] = Vector2.new(input.Position.X, input.Position.Y)
			end
		elseif input.UserInputType == Enum.UserInputType.MouseMovement then
			for held in worldHolds do
				if held.UserInputType == Enum.UserInputType.MouseButton1 then
					worldHolds[held] = Vector2.new(input.Position.X, input.Position.Y)
				end
			end
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		worldHolds[input] = nil
		if input.UserInputType == Enum.UserInputType.MouseButton1 then
			-- the release may arrive as another InputObject than the press
			for held in worldHolds do
				if held.UserInputType == Enum.UserInputType.MouseButton1 then
					worldHolds[held] = nil
				end
			end
		end
	end)
	UserInputService.JumpRequest:Connect(endFromInput)

	-- mining, movement keys, the thumbstick and flying
	RunService.Heartbeat:Connect(function(dt)
		if not isMeditating() then
			return
		end
		local character = localCharacter()
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		if
			(humanoid and humanoid.MoveDirection.Magnitude > MOVE_THRESHOLD)
			or FlightController.isFlying()
			or isMining()
		then
			endFromInput()
		end
	end)
end

function MeditationController.start()
	meditateFn = Remotes.fn("Meditate")
	button = Ui.hudButton("meditate", IDLE_TEXT, toggle)
	buildEffects()

	for _, other in Players:GetPlayers() do
		trackPlayer(other)
	end
	Players.PlayerAdded:Connect(trackPlayer)
	Players.PlayerRemoving:Connect(forgetPlayer)

	watchInput()
	RunService.RenderStepped:Connect(stepEffects)
	State.onChange(refreshButton)
	task.spawn(function()
		while true do
			refreshButton() -- the zone edge can change the label without any other event
			task.wait(0.5)
		end
	end)
end

return MeditationController
