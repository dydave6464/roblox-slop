-- The mining swing of the body, for every character this client sees: a two-handed blow over the right
-- shoulder toward the mineral, and the pickaxe carried in the hand between the blows.
-- The poses are laid out by what the hands and the haft do; the arms follow with a two-bone IK, so
-- they fit every avatar. The pickaxe hangs on the hand by the server's weld "PickaxeGrip" (its Part1
-- frame is the fist's place on the haft, +Y toward the head, the picks along Z): this client only
-- turns it there. Joints writes the pose.
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")

local Joints = require(script.Parent.Joints)

local MiningPose = {}

local PRIORITY = 10

---------------------------------------------------------------- key poses
-- x, y, z: the right fist, in studs of a blocky avatar from the middle between the shoulders (x right,
--   z back), scaled to the avatar's arms and shoulders
-- pitch: the haft, 0 level forward, 90 upright, more: back over the shoulder; lean: its top to the right
-- turn, bend: the upper body, to the left and back
-- aim: how much of the way up or down to the mineral the hands go along
-- left: the left hand on the haft; weight: of the whole pose over the animation
local POSES = {
	low = { x = 1.4, y = -1.35, z = -0.45, pitch = 5, lean = 0, turn = 0, bend = 0, aim = 0, left = 0, weight = 0 },
	windup = { x = 1.1, y = 0.85, z = -0.7, pitch = 122, lean = 20, turn = -30, bend = 6, aim = 0.35, left = 1, weight = 1 },
	strike = { x = 0.3, y = -0.25, z = -1.35, pitch = -12, lean = 0, turn = 18, bend = -16, aim = 1, left = 1, weight = 1 },
	rebound = { x = 0.4, y = 0.05, z = -1.25, pitch = 28, lean = 2, turn = 8, bend = -8, aim = 0.9, left = 1, weight = 1 },
	ready = { x = 1.05, y = 0.15, z = -1.05, pitch = 82, lean = 14, turn = -14, bend = 0, aim = 0.5, left = 1, weight = 1 },
}

local EASE = {
	out = function(u) -- off at once, arrives gently
		return math.sin(u * math.pi / 2)
	end,
	fast = function(u) -- slow, then faster and faster into the mineral
		return u * u * u
	end,
	rise = function(u) -- still moving at its end: the next wind-up goes on from there
		return u * u
	end,
	settle = function(u) -- first a little further up, then down
		return u * u * (3 - 2 * u) - 0.4 * u * (1 - u) ^ 3
	end,
}

-- Seconds after the start of a swing. A swing begins in whatever pose the last one is in, so while the
-- button is held (a hit every 0.43 s) the wind-up grows out of the rise after the rebound.
local STRIKE = 0.18
local KEYS = {
	{ at = 0.10, pose = POSES.windup, ease = EASE.out },
	{ at = STRIKE, pose = POSES.strike, ease = EASE.fast },
	{ at = 0.21, pose = POSES.strike, ease = EASE.out }, -- it sticks for a moment
	{ at = 0.29, pose = POSES.rebound, ease = EASE.out },
	{ at = 0.46, pose = POSES.ready, ease = EASE.rise },
	{ at = 0.84, pose = POSES.low, ease = EASE.settle },
}
MiningPose.STRIKE = STRIKE
MiningPose.SECONDS = KEYS[#KEYS].at
MiningPose.POSES = POSES

-- The pose `t` seconds after the start of a swing that began in the pose `from`.
function MiningPose.sample(t: number, from: any?): any
	local before, startsAt = from or POSES.low, 0
	for _, key in KEYS do
		if t < key.at then
			local u = key.ease(math.clamp((t - startsAt) / (key.at - startsAt), 0, 1))
			local pose = {}
			for name, value in key.pose do
				pose[name] = before[name] + (value - before[name]) * u
			end
			pose.weight, pose.left = math.clamp(pose.weight, 0, 1), math.clamp(pose.left, 0, 1)
			return pose
		end
		before, startsAt = key.pose, key.at
	end
	return table.clone(POSES.low)
end

---------------------------------------------------------------- mathematics
local PITCH_UP, PITCH_DOWN, YAW = 40, 55, 40 -- degrees the blow goes from straight ahead

-- Yaw (to the left) and pitch (up) in degrees toward a point seen from the chest; `limited` for the
-- blow, which cannot go behind the back.
function MiningPose.aim(offset: Vector3): (number, number, number)
	local flat = math.sqrt(offset.X * offset.X + offset.Z * offset.Z)
	local yaw = if flat < 0.5 then 0 else math.deg(math.atan2(-offset.X, -offset.Z))
	local pitch = math.deg(math.atan2(offset.Y, math.max(flat, 1)))
	if yaw ~= yaw or pitch ~= pitch then
		return 0, 0, 0
	end
	return math.clamp(yaw, -YAW, YAW), math.clamp(pitch, -PITCH_DOWN, PITCH_UP), yaw
end

local function turned(x: number, y: number, z: number): CFrame
	return CFrame.Angles(0, math.rad(y), 0) * CFrame.Angles(0, 0, math.rad(z)) * CFrame.Angles(math.rad(x), 0, 0)
end

local function rotation(cf: CFrame): CFrame
	return cf - cf.Position
end

--[[ The Transforms of a shoulder and an elbow (a hinge about X, bending forward) that bring the fist to
`target`. frames: { shoulder = {C0, C1}, elbow = {C0, C1} }; reach: the fist in the elbow's frame;
target in the frame of the UpperTorso; pole: the way the elbow points, there too. Out of reach the arm
stretches toward the target. ]]
local BEND_MIN, BEND_MAX = math.rad(4), math.rad(140)
function MiningPose.solveArm(frames: any, reach: Vector3, target: Vector3, pole: Vector3): (CFrame, CFrame)
	local elbow = frames.shoulder[2]:Inverse() * frames.elbow[1]
	local turn = rotation(elbow)
	local upper = turn:Inverse() * elbow.Position
	local inJoint = frames.shoulder[1]:Inverse()
	local to = inJoint * target
	pole = inJoint:VectorToWorldSpace(pole)

	-- |upper + Rx(bend) * reach| is to be the distance
	local a = upper.Y * reach.Y + upper.Z * reach.Z
	local b = upper.Z * reach.Y - upper.Y * reach.Z
	local rest = upper.X * reach.X
	local want = (to:Dot(to) - upper:Dot(upper) - reach:Dot(reach)) / 2 - rest
	local size = math.max(math.sqrt(a * a + b * b), 1e-6)
	local bend = math.atan2(b, a) + math.acos(math.clamp(want / size, -1, 1))
	bend = math.clamp((bend + math.pi) % (2 * math.pi) - math.pi, BEND_MIN, BEND_MAX)

	local fist = upper + CFrame.Angles(bend, 0, 0) * reach
	local along, toward = fist.Unit, if to.Magnitude > 1e-4 then to.Unit else -Vector3.yAxis
	-- the hinge stands across the line from shoulder to fist and across the way the elbow points
	local function frame(axis: Vector3, side: Vector3): CFrame
		local x = side - axis * side:Dot(axis)
		x = if x.Magnitude > 1e-4 then x.Unit else axis:Cross(if math.abs(axis.X) < 0.9 then Vector3.xAxis else Vector3.zAxis).Unit
		return CFrame.fromMatrix(Vector3.zero, x, axis, x:Cross(axis))
	end
	local swing = frame(toward, pole:Cross(toward)) * frame(along, Vector3.xAxis):Inverse()
	return swing * turn:Inverse(), CFrame.Angles(bend, 0, 0)
end

local WRIST = math.rad(35)

-- One arm whose fist holds the haft: Transforms of shoulder, elbow and wrist, and the hand's CFrame in
-- the UpperTorso. fist: the grip's place in the hand; haft: the haft's direction.
local function holdArm(frames: any, fist: Vector3, target: Vector3, pole: Vector3, haft: Vector3)
	local wrist = 0
	local shoulder, elbow, hand
	for _ = 1, 3 do -- the wrist moves the fist a little
		local bent = CFrame.Angles(wrist, 0, 0)
		local inLower = frames.elbow[2]:Inverse() * frames.wrist[1] * bent * frames.wrist[2]:Inverse()
		shoulder, elbow = MiningPose.solveArm(frames, inLower * fist, target, pole)
		local lower = frames.shoulder[1] * shoulder * frames.shoulder[2]:Inverse() * frames.elbow[1] * elbow * frames.elbow[2]:Inverse()
		hand = lower * frames.wrist[1] * bent * frames.wrist[2]:Inverse()
		local held = (lower * frames.wrist[1]):VectorToObjectSpace(haft)
		wrist = math.clamp(math.atan2(held.Y, -held.Z), -WRIST, WRIST)
	end
	return shoulder, elbow, CFrame.Angles(wrist, 0, 0), hand
end

local ARM, SHOULDER = 1.91, 1 -- of the blocky avatar the poses are written for
local LEFT_BELOW = 0.85 -- studs between the fists
local RIGHT_POLE, LEFT_POLE = Vector3.new(0.75, -0.6, 0.3), Vector3.new(-0.6, -0.8, 0.1)

--[[ The Transforms by joint name and the grip's C0 for a pose. body = { right = frames, left = frames,
rightFist, leftFist }, all as measured on the character. arms: only the arms move, the upper body stays
as the animation has it; then yaw and pitch are seen from the UpperTorso, else from the root. ]]
function MiningPose.solve(pose: any, body: any, yaw: number, pitch: number, arms: boolean): ({ [string]: CFrame }, CFrame)
	local out = {}
	local up = pitch * pose.aim
	local waist = CFrame.new()
	if not arms then
		waist = turned(pose.bend + up * 0.35, pose.turn + yaw * 0.6, 0)
		out.Waist = waist
		out.Neck = waist:Inverse() * turned(pitch * 0.5, yaw, 0)
	end
	-- `right.shoulder[1]` is where the shoulder sits in the UpperTorso
	local rightAt, leftAt = body.right.shoulder[1].Position, body.left.shoulder[1].Position
	local middle = (rightAt + leftAt) / 2
	local wide = math.max((rightAt.X - leftAt.X) / 2, 0.1) / SHOULDER
	local f = body.right
	local long = ((f.shoulder[2]:Inverse() * f.elbow[1]).Position.Magnitude
		+ (f.elbow[2]:Inverse() * f.wrist[1] * f.wrist[2]:Inverse() * body.rightFist).Magnitude) / ARM

	local aim = waist:Inverse() * turned(up, yaw, 0)
	local haft = aim * turned(pose.pitch - 90, 0, -pose.lean)
	local fist = middle + aim * Vector3.new(pose.x * wide, pose.y * long, pose.z * long)
	local hand
	out.RightShoulder, out.RightElbow, out.RightWrist, hand = holdArm(body.right, body.rightFist, fist, RIGHT_POLE, haft.UpVector)
	fist = hand * body.rightFist -- where it really is
	local below = fist - haft.UpVector * LEFT_BELOW * long
	out.LeftShoulder, out.LeftElbow, out.LeftWrist = holdArm(body.left, body.leftFist, below, LEFT_POLE, haft.UpVector)
	return out, CFrame.new(body.rightFist) * (rotation(hand):Inverse() * haft)
end

---------------------------------------------------------------- the pickaxe in the hand
local function gripOf(character: Model): any
	local pickaxe = character:FindFirstChild("Pickaxe")
	local grip = pickaxe and pickaxe:FindFirstChild("PickaxeGrip", true)
	return if grip and grip:IsA("Weld") then grip else nil
end

-- How the server put it there: the carry.
local function carried(grip: any): CFrame
	local base = grip:GetAttribute("BaseC0")
	if not base then
		base = grip.C0
		grip:SetAttribute("BaseC0", base)
	end
	return base
end

-- Out of sight in a fight (the wings are a gun then), as it was afterwards.
local hidden: { [Model]: { [Instance]: { [string]: any } } } = {}

local function hide(saved, d: Instance)
	local property, off
	if d:IsA("BasePart") or d:IsA("Decal") then
		property, off = "Transparency", 1
	elseif d:IsA("Light") or d:IsA("ParticleEmitter") or d:IsA("Beam") or d:IsA("Trail") or d:IsA("BillboardGui") then
		property, off = "Enabled", false
	end
	if property and not saved[d] then
		saved[d] = { [property] = (d :: any)[property] };
		(d :: any)[property] = off
	end
end

local function updateHidden(character: Model)
	local saved = hidden[character]
	if character:GetAttribute("Fighting") ~= nil then
		saved = saved or {}
		hidden[character] = saved
		local pickaxe = character:FindFirstChild("Pickaxe")
		for _, d in if pickaxe then pickaxe:GetDescendants() else {} do
			hide(saved, d)
		end
	elseif saved then
		hidden[character] = nil
		for d, values in saved do
			for name, value in values do
				(d :: any)[name] = value
			end
		end
	end
end

---------------------------------------------------------------- swings under way
type Swing = { character: Model, target: Vector3, startedAt: number, from: any, layer: any, arms: boolean }
local swings: { [Model]: Swing } = {}
local stopStep: (() -> ())? = nil
local told: { (Model, boolean) -> () } = {} -- see MiningPose.onSwing

local function mayPose(character: Model): boolean
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	return humanoid ~= nil
		and humanoid.Health > 0
		and character:IsDescendantOf(workspace)
		and character:GetAttribute("Fighting") == nil
		and character:GetAttribute("Meditating") ~= true
end

local ARM_JOINTS = { "Shoulder", "Elbow", "Wrist" }

local function measure(character: Model, grip: any): any
	local body: any = {}
	for _, side in { "Right", "Left" } do
		local frames = {}
		for _, name in ARM_JOINTS do
			local c0, c1 = Joints.frames(character, side .. name)
			if not c0 or not c1 then
				return nil
			end
			frames[string.lower(name)] = { c0, c1 }
		end
		body[string.lower(side)] = frames
	end
	body.rightFist = carried(grip).Position
	local hand = character:FindFirstChild("LeftHand")
	local place = hand and hand:FindFirstChild("LeftGripAttachment")
	body.leftFist = if place and place:IsA("Attachment") then place.CFrame.Position else body.rightFist
	return body
end

-- In flight the body keeps the flight's pose. PlatformStand is not replicated: that another player flies
-- is only seen by how they move and, when they hover, by the missing floor. Asked once a swing.
local FLYING_SPEED = 28
local FLOOR_REACH = 1.5 -- studs under the feet; a slope or a step is still floor
local function isFlying(character: Model, humanoid: Humanoid, root: BasePart): boolean
	if humanoid.PlatformStand or root.AssemblyLinearVelocity.Magnitude > FLYING_SPEED or root.CFrame.UpVector.Y < 0.95 then
		return true
	elseif Players.LocalPlayer.Character == character then
		return false
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { character }
	params.RespectCanCollide = true
	local reach = humanoid.HipHeight + root.Size.Y / 2 + FLOOR_REACH
	return workspace:Raycast(root.CFrame.Position, Vector3.new(0, -reach, 0), params) == nil
end

-- The own character turns to the mineral while it stands; walking, it goes on where it walks.
local function face(character: Model, humanoid: Humanoid, root: BasePart, yaw: number, dt: number)
	if
		Players.LocalPlayer.Character ~= character
		or humanoid.MoveDirection.Magnitude > 0.05
		or humanoid.FloorMaterial == Enum.Material.Air
		or not humanoid.AutoRotate
		or humanoid.Sit
		or root.Anchored
		or UserInputService.MouseBehavior == Enum.MouseBehavior.LockCenter -- the camera holds the body
		or math.abs(yaw) < 1
	then
		return
	end
	root.CFrame *= CFrame.Angles(0, math.rad(yaw) * (1 - math.exp(-20 * dt)), 0)
end

local function tell(character: Model, isSwinging: boolean)
	for _, fn in told do
		fn(character, isSwinging)
	end
end

local function finish(swing: Swing)
	swings[swing.character] = nil
	tell(swing.character, false)
	if swing.layer then
		swing.layer:remove()
	end
	local grip = gripOf(swing.character)
	if grip then
		grip.C0 = carried(grip)
	end
end

local function pose(swing: Swing, dt: number)
	local character = swing.character
	local t = os.clock() - swing.startedAt
	local root = character:FindFirstChild("HumanoidRootPart")
	local grip = gripOf(character)
	if t >= MiningPose.SECONDS or not mayPose(character) or not root or not grip then
		finish(swing)
		return
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid") :: Humanoid
	local now = MiningPose.sample(t, swing.from)
	local base = carried(grip)
	if not swing.layer or swing.layer.gone then
		swing.layer = Joints.layer(character, "mining", PRIORITY)
	end
	local torso = character:FindFirstChild("UpperTorso")
	local body = if swing.layer and torso then measure(character, grip) else nil
	if not body then -- R6, or still streaming in: only the pickaxe turns in the hand
		grip.C0 = base * CFrame.Angles(math.rad(now.pitch - POSES.low.pitch) * 0.6 * now.weight, 0, 0)
		return
	end
	local offset
	if swing.arms then
		offset = torso.CFrame:PointToObjectSpace(swing.target)
	else
		offset = root.CFrame:VectorToObjectSpace(swing.target - torso.CFrame.Position)
	end
	local yaw, pitch, whole = MiningPose.aim(offset)
	if not swing.arms and t < STRIKE then
		face(character, humanoid, root, whole, dt)
	end
	local transforms, held = MiningPose.solve(now, body, yaw, pitch, swing.arms)
	for name, transform in transforms do
		local weight = now.weight * (if string.sub(name, 1, 4) == "Left" then now.left else 1)
		swing.layer:set(name, transform, weight)
	end
	grip.C0 = base:Lerp(held, now.weight)
end

local function step(dt: number)
	for _, swing in table.clone(swings) do
		pose(swing, dt)
	end
	if next(swings) == nil and stopStep then
		stopStep()
		stopStep = nil
	end
end

-- One blow toward a point in the world; it lands MiningPose.STRIKE seconds from now. false if this
-- character swings nothing now: in a fight, while meditating, dead.
function MiningPose.swing(character: Model, targetPosition: Vector3): boolean
	local root = character:FindFirstChild("HumanoidRootPart")
	if not root or not mayPose(character) then
		return false
	end
	local now = os.clock()
	local last = swings[character]
	local humanoid = character:FindFirstChildOfClass("Humanoid") :: Humanoid
	local arms = GuiService.ReducedMotionEnabled or isFlying(character, humanoid, root :: BasePart)
	local layer = if last then last.layer else nil
	if last and last.arms ~= arms and layer and not layer.gone then
		layer:clear("Waist")
		layer:clear("Neck")
	end
	swings[character] = {
		character = character,
		target = targetPosition,
		startedAt = now,
		from = if last then MiningPose.sample(now - last.startedAt, last.from) else table.clone(POSES.low),
		layer = layer,
		arms = arms,
	}
	stopStep = stopStep or Joints.beforeStep(step)
	tell(character, true)
	return true
end

-- fn(character, isSwinging): with each swing of somebody, and as they end (PickaxeFx).
function MiningPose.onSwing(fn: (Model, boolean) -> ())
	table.insert(told, fn)
end

-- Ends a swing at once: the pickaxe is only carried.
function MiningPose.carry(character: Model)
	local swing = swings[character]
	if swing then
		finish(swing)
	end
end

---------------------------------------------------------------- fights
local watched: { [Model]: { RBXScriptConnection } } = {}

-- Called for every character this client sees, once.
function MiningPose.watch(character: Model)
	local links = {}
	watched[character] = links
	table.insert(links, character:GetAttributeChangedSignal("Fighting"):Connect(function()
		if character:GetAttribute("Fighting") ~= nil then
			MiningPose.carry(character)
		end
		updateHidden(character)
	end))
	-- a better pickaxe, or one that streams in, in the middle of a fight
	table.insert(links, character.DescendantAdded:Connect(function(d)
		local saved = hidden[character]
		local pickaxe = saved and character:FindFirstChild("Pickaxe")
		if saved and pickaxe and d:IsDescendantOf(pickaxe) then
			hide(saved, d)
		end
	end))
	updateHidden(character)
end

-- For a character that is gone: it was destroyed or replaced, or its player has left.
function MiningPose.forget(character: Model)
	for _, link in watched[character] or {} do
		link:Disconnect()
	end
	watched[character], hidden[character] = nil, nil
	MiningPose.carry(character)
end

return MiningPose
