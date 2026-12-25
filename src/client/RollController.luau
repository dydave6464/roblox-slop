-- The dodge roll on the client: key Q or RollController.roll() in a guardian's fight. The own character
-- moves at once and the store is counted ahead; the server's attributes (RollCharges, RollAt) correct
-- it. The body of everybody who rolls is posed here, their own from the key and the others' from
-- RollAt, with a thin trail and a ring of dust. The poses themselves are in RollPose.
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Joints = require(script.Parent.Joints)
local Remotes = require(script.Parent.Remotes)
local RollPose = require(script.Parent.RollPose)
local Sounds = require(script.Parent.Sounds)
local Ui = require(script.Parent.Ui)
local Shared = ReplicatedStorage:WaitForChild("Shared")
local FlightRules = require(Shared:WaitForChild("FlightRules"))
local GunRules = require(Shared:WaitForChild("GunRules"))
local TrailRules = require(Shared:WaitForChild("TrailRules"))

local RollController = {}

local ROLL = GunRules.ROLL
local PRIORITY = 30 -- above the mining swing and the hold of the gun
local PUSH = 3000 -- studs/s2 the roll pushes with: enough for the way, and a wall still stops it
local DROP = GunRules.JUMP -- studs: one rolls down no deeper than one falls after a jump
local LOOK_AHEAD = 2 -- studs in front of the body where there has to be ground
local R6_LEGS = 2 -- an R6 Humanoid's HipHeight leaves its legs out
local ANSWER = 1 -- seconds to wait for the server before its attributes count again
local STALE = 1 -- seconds after which somebody's roll is not shown any more
local TRAIL_SECONDS = 0.25
local DUST_SECONDS = 0.5
local SMOKE = "rbxasset://textures/particles/smoke_main.dds"
local DUST = Color3.fromRGB(165, 160, 170)

local player = Players.LocalPlayer
local rollRemote: RemoteEvent? = nil

local function rootOf(character: Model): (BasePart?, Humanoid?)
	local root = character:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil, character:FindFirstChildOfClass("Humanoid")
end

-- From the middle of the root part to the soles.
local function heightOf(root: BasePart, humanoid: Humanoid): number
	return root.Size.Y / 2 + humanoid.HipHeight + (if humanoid.RigType == Enum.HumanoidRigType.R6 then R6_LEGS else 0)
end

local function flatUnit(v: Vector3): Vector3?
	local flat = Vector3.new(v.X, 0, v.Z)
	return if flat.Magnitude > 0.05 then flat.Unit else nil
end

---------------------------------------------------------------- store
local fullAt = 0 -- see GunRules.rollCharges; by this client's clock
local lastStart: number? = nil
local waitingUntil: number? = nil -- a roll of ours the server has not answered yet
local unanswered = 0
local foughtSince: number? = nil -- when the present fight began; nil outside
local storeOf: string? = nil -- the planet in whose fight the store was used last
local listeners: { () -> () } = {}

-- Tells the listeners, and again when the next roll is back.
local telling = 0
local function tell()
	telling += 1
	local mine = telling
	for _, fn in listeners do
		task.spawn(fn)
	end
	local _, progress = GunRules.rollCharges(fullAt, os.clock())
	if progress < 1 then
		task.delay((1 - progress) * ROLL.recharge + 0.01, function()
			if telling == mine then
				tell()
			end
		end)
	end
end

-- The server's number counts, but not while it cannot know yet of a roll made here.
local function correct()
	local now = os.clock()
	if unanswered > 0 and waitingUntil and now < waitingUntil then
		return
	end
	unanswered, waitingUntil = 0, nil
	local character = player.Character
	local corrected = GunRules.correctRolls(fullAt, now, character and character:GetAttribute("RollCharges"))
	if corrected ~= fullAt then
		fullAt = corrected
		tell()
	end
end

-- The rolls in store, and how far the next one is (0 to 1).
function RollController.charges(): (number, number)
	return GunRules.rollCharges(fullAt, os.clock())
end

-- fn(): whenever the number of rolls changes.
function RollController.onChange(fn: () -> ())
	table.insert(listeners, fn)
end

---------------------------------------------------------------- the bodies
type Body = {
	character: Model,
	root: BasePart,
	startedAt: number,
	direction: Vector3,
	still: boolean, -- ReducedMotion: crouched, without the turn
	floor: number, -- in the root part's frame
	angle: number?,
	layer: any,
	skeleton: RollPose.Skeleton?,
}

local bodies: { [Model]: Body } = {}
local stopPosing: (() -> ())? = nil

local PARTS = {
	Root = "LowerTorso", Waist = "UpperTorso", Neck = "Head",
	LeftShoulder = "LeftUpperArm", LeftElbow = "LeftLowerArm", LeftWrist = "LeftHand",
	RightShoulder = "RightUpperArm", RightElbow = "RightLowerArm", RightWrist = "RightHand",
	LeftHip = "LeftUpperLeg", LeftKnee = "LeftLowerLeg", LeftAnkle = "LeftFoot",
	RightHip = "RightUpperLeg", RightKnee = "RightLowerLeg", RightAnkle = "RightFoot",
}

-- Needs a layer on the character. nil if it is not whole.
local function measure(character: Model): RollPose.Skeleton?
	local skeleton: RollPose.Skeleton = {}
	for joint, name in PARTS do
		local c0, c1 = Joints.frames(character, joint)
		local part = character:FindFirstChild(name)
		if c0 and c1 and part and part:IsA("BasePart") then
			skeleton[joint] = { c0 = c0, c1 = c1, size = part.Size }
		end
	end
	return if skeleton.Root then skeleton else nil
end

local function endBody(body: Body)
	if bodies[body.character] == body then
		bodies[body.character] = nil
	end
	if body.layer then
		body.layer:remove()
	end
	if next(bodies) == nil and stopPosing then
		stopPosing()
		stopPosing = nil
	end
end

local function poseBodies()
	for _, body in table.clone(bodies) do
		local t = os.clock() - body.startedAt
		-- a layer ends with its character's life or its place in the world, and the roll with it
		if t >= RollPose.SECONDS or not body.root:IsDescendantOf(workspace) or (body.layer and body.layer.gone) then
			endBody(body)
		elseif body.layer and body.skeleton then
			local moment = RollPose.at(t, body.still)
			local angle = RollPose.angleTo(body.root.CFrame.LookVector, body.direction, body.angle)
			body.angle = angle
			for joint, transform in RollPose.solve(body.skeleton, moment, angle, body.floor) do
				body.layer:set(joint, transform, moment.weight)
			end
		end
	end
end

-- True from the start of a roll until the body stands again: nobody shoots then.
function RollController.isRolling(character: Model?): boolean
	local body = if character then bodies[character] else nil
	return body ~= nil and os.clock() - body.startedAt < RollPose.SECONDS
end

---------------------------------------------------------------- trail and dust
-- The player's saved graphics level, 1 to 10, or 0 for automatic.
local function savedQuality(): number
	local ok, level = pcall(function()
		return (UserSettings() :: any).GameSettings.SavedQualityLevel.Value
	end)
	return if ok and type(level) == "number" then level else 0
end

local function attachmentAt(root: BasePart, cframe: CFrame): Attachment
	local a = Instance.new("Attachment")
	a.Name = "RollFx"
	a.CFrame = cframe
	a.Parent = root
	return a
end

local function dust(root: BasePart, floor: number, light: boolean)
	-- its Y axis lies flat and its X axis stands up: the spread about X makes the ring
	local at = attachmentAt(root, CFrame.fromMatrix(Vector3.new(0, floor + 0.3, 0), Vector3.yAxis, -Vector3.zAxis, -Vector3.xAxis))
	local e = Instance.new("ParticleEmitter")
	e.Enabled = false
	e.Texture = SMOKE
	e.Color = ColorSequence.new(DUST)
	e.LightInfluence = 1
	e.Lifetime = NumberRange.new(DUST_SECONDS * 0.6, DUST_SECONDS)
	e.Speed = NumberRange.new(8, 11)
	e.Drag = 5
	e.SpreadAngle = Vector2.new(180, 0)
	e.Rotation = NumberRange.new(0, 360)
	e.Size = NumberSequence.new(0.7, 2)
	e.Transparency = NumberSequence.new(0.55, 1)
	e.Parent = at
	e:Emit(if light then 7 else 14)
	task.delay(DUST_SECONDS + 0.1, function()
		at:Destroy()
	end)
end

-- In the colour of the wing that is the gun now.
local function trail(character: Model, root: BasePart, floor: number, light: boolean)
	local wing = character:GetAttribute("GunWing")
	if type(wing) ~= "string" then
		return
	end
	local _, _, edge = require(script.Parent.WingLooks).colors(wing, character:GetAttribute("GunMutation"))
	local top = attachmentAt(root, CFrame.new(0, floor + 1.7, 0))
	local bottom = attachmentAt(root, CFrame.new(0, floor + 1.3, 0))
	local t = Instance.new("Trail")
	t.Attachment0, t.Attachment1 = top, bottom
	t.Color = ColorSequence.new(edge)
	t.Transparency = NumberSequence.new(0.35, 1)
	t.WidthScale = NumberSequence.new(1, 0.2)
	t.Lifetime = if light then TRAIL_SECONDS * 0.6 else TRAIL_SECONDS
	t.MinLength = 0.5
	t.LightEmission = 0.3
	t.FaceCamera = true
	t.Parent = top
	task.delay(ROLL.seconds, function()
		t.Enabled = false
		task.wait(TRAIL_SECONDS)
		top:Destroy()
		bottom:Destroy()
	end)
end

-- Shows a roll that begins now.
local function show(character: Model, direction: Vector3?)
	local root, humanoid = rootOf(character)
	if not root or not humanoid or humanoid.Health <= 0 then
		return
	end
	local still = GuiService.ReducedMotionEnabled
	local floor = -heightOf(root, humanoid)
	local layer = Joints.layer(character, "roll", PRIORITY) -- nil for R6, who only slide
	bodies[character] = {
		character = character,
		root = root,
		startedAt = os.clock(),
		direction = direction or flatUnit(root.CFrame.LookVector) or -Vector3.zAxis,
		still = still,
		floor = floor,
		layer = layer,
		skeleton = if layer then measure(character) else nil,
	}
	stopPosing = stopPosing or Joints.beforeStep(poseBodies)
	if character == player.Character then
		Sounds.play("roll") -- apart from the others', which could take its voice
	else
		Sounds.playAt("roll", root.Position)
	end
	if not still then
		local light = TrailRules.isLight(UserInputService.TouchEnabled, savedQuality())
		dust(root, floor, light)
		local ok, err = pcall(trail, character, root, floor, light)
		if not ok then
			warn("RollController: no trail: " .. tostring(err))
		end
	end
end

---------------------------------------------------------------- the own movement
-- Only the flat part of the velocity is held: gravity and the Humanoid keep the feet on the ground.
type Move = { root: BasePart, humanoid: Humanoid, direction: Vector3, startedAt: number, velocity: LinearVelocity, attachment: Attachment, connection: RBXScriptConnection, at: Vector3, mayJump: boolean }
local move: Move? = nil

local groundParams = RaycastParams.new()
groundParams.FilterType = Enum.RaycastFilterType.Exclude
groundParams.RespectCanCollide = true

local function endMove()
	local m = move
	if not m then
		return
	end
	move = nil
	m.connection:Disconnect()
	m.velocity:Destroy()
	m.attachment:Destroy()
	m.humanoid:SetStateEnabled(Enum.HumanoidStateType.Jumping, m.mayJump)
	-- one who runs goes on running out of it, one who stood stands again
	if m.humanoid.MoveDirection.Magnitude < 0.05 and not m.humanoid.PlatformStand then
		m.root.AssemblyLinearVelocity = Vector3.new(0, m.root.AssemblyLinearVelocity.Y, 0)
	end
end

local function groundAhead(m: Move): boolean
	local down = Vector3.new(0, -(heightOf(m.root, m.humanoid) + DROP), 0)
	return workspace:Raycast(m.root.Position + m.direction * LOOK_AHEAD, down, groundParams) ~= nil
end

local function setSpeed(m: Move, speed: number)
	-- at an edge above nothing the roll goes on on the spot
	local v = m.direction * (if groundAhead(m) then speed else 0)
	m.velocity.PlaneVelocity = Vector2.new(v.X, v.Z)
end

local function stepMove(dt: number)
	local m = move
	if not m then
		return
	end
	local elapsed = os.clock() - m.startedAt
	local position = m.root.Position
	-- the end, a death, a flight that begins, or the server has put the player somewhere else
	if
		elapsed >= ROLL.seconds
		or not m.root:IsDescendantOf(workspace)
		or m.humanoid.Health <= 0
		or m.humanoid.PlatformStand
		or m.root.Anchored
		or FlightRules.jumped((position - m.at).Magnitude, ROLL.distance / ROLL.seconds, dt)
	then
		endMove()
		return
	end
	m.at = position
	-- the last frame may reach past the end: it still leaves at running speed
	setSpeed(m, math.max((GunRules.rollWay(elapsed + dt) - GunRules.rollWay(elapsed)) / dt, GunRules.RUN))
end

local function beginMove(character: Model, root: BasePart, humanoid: Humanoid, direction: Vector3)
	endMove()
	groundParams.FilterDescendantsInstances = { character }
	local attachment = Instance.new("Attachment")
	attachment.Name = "RollAttachment"
	attachment.Parent = root
	local lv = Instance.new("LinearVelocity")
	lv.Name = "RollVelocity"
	lv.Attachment0 = attachment
	lv.RelativeTo = Enum.ActuatorRelativeTo.World
	lv.VelocityConstraintMode = Enum.VelocityConstraintMode.Plane
	lv.PrimaryTangentAxis = Vector3.xAxis
	lv.SecondaryTangentAxis = Vector3.zAxis
	lv.MaxForce = root.AssemblyMass * PUSH
	local m: Move = {
		root = root,
		humanoid = humanoid,
		direction = direction,
		startedAt = os.clock(),
		velocity = lv,
		attachment = attachment,
		connection = RunService.Heartbeat:Connect(stepMove),
		at = root.Position,
		mayJump = humanoid:GetStateEnabled(Enum.HumanoidStateType.Jumping),
	}
	move = m
	humanoid:SetStateEnabled(Enum.HumanoidStateType.Jumping, false)
	setSpeed(m, GunRules.rollWay(1 / 60) * 60)
	lv.Parent = root
end

-- Where one moves, else where one looks.
local function wantedDirection(root: BasePart, humanoid: Humanoid): Vector3?
	local camera = workspace.CurrentCamera
	return flatUnit(humanoid.MoveDirection)
		or (camera and flatUnit(camera.CFrame.LookVector))
		or flatUnit(root.CFrame.LookVector)
end

function RollController.roll()
	local character = player.Character
	local now = os.clock()
	if not character or not rollRemote or not foughtSince or now - foughtSince < GunRules.FORM or Ui.anyOpen() then
		return -- also while the wings still turn into the gun
	end
	local root, humanoid = rootOf(character)
	if not root or not humanoid or humanoid.Health <= 0 or character:GetAttribute("Meditating") == true then
		return
	end
	-- held by flight, floating, the glide into the fight or a journey, or in the air
	if humanoid.PlatformStand or root.Anchored or humanoid.FloorMaterial == Enum.Material.Air then
		return
	end
	local direction = wantedDirection(root, humanoid)
	local ok, after, start = GunRules.mayRoll(fullAt, lastStart, now, 0)
	if not ok or not direction then
		return
	end
	fullAt, lastStart = after, start
	unanswered += 1
	waitingUntil = now + ANSWER
	task.delay(ANSWER + 0.05, correct) -- a refused roll is given back
	rollRemote:FireServer(direction)
	beginMove(character, root, humanoid, direction)
	show(character, direction)
	tell()
end

---------------------------------------------------------------- characters
local function onFighting(character: Model)
	if character ~= player.Character then
		return
	end
	local planetId = character:GetAttribute("Fighting")
	foughtSince = if planetId ~= nil then os.clock() else nil
	if planetId ~= nil and planetId ~= storeOf then
		storeOf = planetId
		fullAt, lastStart, unanswered, waitingUntil = 0, nil, 0, nil
	end
	correct() -- back in the same fight, the store is as one left it
	tell()
end

local function onRollAt(character: Model)
	local at = character:GetAttribute("RollAt")
	if type(at) ~= "number" then
		return
	end
	if character == player.Character then
		unanswered = math.max(unanswered - 1, 0) -- shown already when it was made
		correct()
	elseif workspace:GetServerTimeNow() - at < STALE then
		-- from its beginning, however late the news: the way of the others arrives as late
		local direction = character:GetAttribute("RollDirection")
		show(character, if typeof(direction) == "Vector3" then flatUnit(direction) else nil)
	end
end

local followed: { [Player]: { character: Model, connections: { RBXScriptConnection } } } = {}

local function forget(other: Player)
	local entry = followed[other]
	followed[other] = nil
	if entry then
		for _, c in entry.connections do
			c:Disconnect()
		end
		local body = bodies[entry.character]
		if body then
			endBody(body)
		end
	end
end

local function follow(other: Player, character: Model)
	local entry = followed[other]
	if entry and entry.character == character then
		return
	end
	forget(other)
	local connections = { character:GetAttributeChangedSignal("RollAt"):Connect(function()
		onRollAt(character)
	end) }
	if other == player then
		endMove()
		table.insert(connections, character:GetAttributeChangedSignal("Fighting"):Connect(function()
			onFighting(character)
		end))
		table.insert(connections, character:GetAttributeChangedSignal("RollCharges"):Connect(correct))
	end
	followed[other] = { character = character, connections = connections }
	if other == player then
		onFighting(character)
	end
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
		follow(other, other.Character)
	end
end

function RollController.start()
	for _, other in Players:GetPlayers() do
		trackPlayer(other)
	end
	Players.PlayerAdded:Connect(trackPlayer)
	Players.PlayerRemoving:Connect(forget)
	UserInputService.InputBegan:Connect(function(input, processed)
		if not processed and input.KeyCode == Enum.KeyCode.Q then
			RollController.roll()
		end
	end)
	rollRemote = Remotes.event("Roll") -- last, because it waits for the server's remote
end

return RollController
