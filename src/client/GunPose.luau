-- How a fighter holds the gun, on every client for every character it sees: the right hand on the grip,
-- the left on the gun, the upper body and the head turned to the aim. The legs keep their animation.
-- The gun is welded to the right hand; the arms are worked out each frame from the joints themselves
-- (two bones to a point), so they fit any R15 body, with Motor6Ds or AnimationConstraints. An R6 body
-- just holds the gun in front of it.
--
-- Everything is measured in the aim frame: the root of the character turned to the aim, -Z along the
-- barrel, +X to the right, +Y up. HOLDS has the numbers of each gun, in studs of a normal body (they
-- grow and shrink with its arms).
local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Joints = require(script.Parent.Joints)
local GunModels = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("GunModels"))

local GunPose = {}

-- twist: degrees the chest is turned away to the right, so that the left hand reaches the gun
-- grip: where the grip is, from the right shoulder: as far forward as the arm goes with the elbow still bent
-- stock: how far the gun goes back from the grip, at its common size. An arm that is long enough does not
--   push the grip further than puts this end into the shoulder. Large for a gun that does not end there
-- cheek: 1 for a gun with its stock at the cheek: it goes further out where the head leaves too little room; else 0
-- cant: degrees the gun leans over to the left
-- wrist: degrees the right hand is bent on the grip, down is less than 0
-- left: how far the left hand is from the gun's LeftGrip, along the gun
-- leftFrom, leftTo: the Z between which the left hand is on the gun and clear of the right one; it moves along
--   there when the arm is too short for its place
-- rightElbow, leftElbow: where the elbows point
-- lean: how much of the pitch the chest takes; head: degrees the head leans to the stock
-- idleDrop, idlePitch, idleTurn: the gun lowered between fights: studs, degrees down, degrees to the left
type Hold = {
	twist: number, grip: Vector3, stock: number, cheek: number, cant: number, wrist: number, left: Vector3, leftFrom: number, leftTo: number,
	rightElbow: Vector3, leftElbow: Vector3, lean: number, head: number,
	idleDrop: number, idlePitch: number, idleTurn: number,
}
local SHOULDERED: Hold = {
	twist = 46, grip = Vector3.new(-0.12, -0.62, -1.58), stock = 1.6, cheek = 1, cant = 0, wrist = 5, left = Vector3.new(0, 0, 0.7), leftFrom = -2, leftTo = -0.5,
	rightElbow = Vector3.new(0.4, -1, 0.1), leftElbow = Vector3.new(-0.4, -1, 0), lean = 0.45, head = 4,
	idleDrop = 0.2, idlePitch = 16, idleTurn = 8,
}
local function hold(changes: { [string]: any }): Hold
	local own: any = table.clone(SHOULDERED)
	for key, value in changes do
		own[key] = value
	end
	return own
end
local HOLDS: { [string]: Hold } = {
	rifle = hold({}),
	scatter = hold({ grip = Vector3.new(0.05, -0.72, -1.56), stock = 1.5, left = Vector3.new(0, 0, 0.55) }),
	lance = hold({ grip = Vector3.new(-0.14, -0.64, -1.6), stock = 1.75 }),
	carbine = hold({ grip = Vector3.new(-0.16, -0.6, -1.6), stock = 1.75, left = Vector3.new(0, 0, 0.2) }),
	-- low at the right hip, the left hand on the handle on top
	gatling = hold({
		twist = 45, grip = Vector3.new(0.4, -1.45, -1.1), stock = 3, cheek = 0, cant = 32, wrist = -25, left = Vector3.new(0, 0, 0.1), leftFrom = -1.6, leftTo = -0.15,
		rightElbow = Vector3.new(1, -0.3, 0.2), leftElbow = Vector3.new(-1, -2, 0.3), lean = 0.4, head = 0,
		idleDrop = 0.1, idlePitch = 10,
	}),
	-- its tube on the shoulder, the left hand under it beside the cell
	launcher = hold({
		twist = 50, grip = Vector3.new(0.55, 0.08, -1.3), stock = 1.4, cheek = 0, wrist = 25, left = Vector3.new(0, 0, 0.6),
		leftElbow = Vector3.new(-0.3, -1, -0.2), lean = 0.58, head = -10, idleDrop = 0.1, idlePitch = 12,
	}),
}
GunPose.HOLDS = HOLDS

local PRIORITY = 20 -- above mining; a roll lies over it, and the arms still hold the gun as it ends
local PITCH_UP, PITCH_DOWN = 60, 40 -- degrees the gun is raised and lowered at most
local TURN_LEFT, TURN_RIGHT = 70, 35 -- degrees the gun is turned from the body at most; the body follows the aim
local WAIST = 85 -- degrees the chest is turned from the hips at most
local BEHIND = 150 -- degrees: an aim nearly behind stays on the side it is on
local AIM_TAU = 0.06 -- seconds in which the gun follows the aim
local RAISE_SECONDS, LOWER_SECONDS = 0.25, 0.3 -- the hands to the gun and back
local IDLE_AFTER = 2 -- seconds without a shot
local IDLE_TAU, READY_TAU = 0.25, 0.04
local SWAP_SECONDS = 0.2 -- from the hold of one gun to that of the next
local RETRY = 0.25 -- seconds between two looks for the joints of somebody who is still streaming in
local KICK_TAU = 0.07
local KICK_BACK, KICK_UP = 0.22, 4 -- studs and degrees of a kick of strength 1
local KICK_MOST = 1.5
local ARM = 1.48 -- studs from shoulder to wrist of the body HOLDS is written for
local STRAIGHT = 0.985 -- an arm is never quite straight
local BUTT = 0.1 -- studs behind the shoulder joint where a stock ends: inside the shoulder, not out at the back
local ROOM = 0.36 -- studs between the head and the shoulder joint for which the grips are written
local UP_ASIDE = 0.28 -- studs further out when aiming steeply up, for the head leans back beside the stock
local SHRUG = 0.3 -- studs the shoulder comes along when the arm is too short
local LEFT_SHRUG = 0.42 -- the left one, which reaches across; so the body need not bend back so far when aiming up

---------------------------------------------------------------- pure mathematics
local function approach(dt: number, tau: number): number
	return 1 - math.exp(-dt / tau)
end

-- Yaw (left is positive) and pitch in degrees of a direction in the character's own frame, within what
-- the body can do. `current` is the yaw at the moment. nil for a direction that is none.
function GunPose.limit(direction: Vector3, current: number): (number?, number?)
	local length = direction.Magnitude
	if not (length > 1e-4 and length < math.huge) then
		return nil, nil
	end
	local pitch = math.deg(math.asin(math.clamp(direction.Y / length, -1, 1)))
	local yaw = current
	if math.abs(direction.X) + math.abs(direction.Z) > length * 0.02 then -- straight up or down has no side
		yaw = math.deg(math.atan2(-direction.X, -direction.Z))
		if math.abs(yaw) > BEHIND and current ~= 0 then
			yaw = math.abs(yaw) * math.sign(current)
		end
	end
	return math.clamp(yaw, -TURN_RIGHT, TURN_LEFT), math.clamp(pitch, -PITCH_DOWN, PITCH_UP)
end

-- `value` on its way to `goal`: most of it in `tau` seconds, the same for every frame rate.
function GunPose.smooth(value: number, goal: number, dt: number, tau: number): number
	return value + (goal - value) * approach(dt, tau)
end

-- Two axes as a rotation: the first exactly, the second as near as it goes.
local function basis(first: Vector3, second: Vector3): CFrame
	local x = first.Unit
	local z = x:Cross(second)
	z = if z.Magnitude > 1e-5 then z.Unit else x:Cross(if math.abs(x.Y) < 0.9 then Vector3.yAxis else Vector3.xAxis).Unit
	return CFrame.fromMatrix(Vector3.zero, x, z:Cross(x), z)
end

-- The arm: `shoulder` is the frame of the shoulder joint, `upper` the elbow and `lower` the hand's point,
-- each seen from the joint before it; both joints bend around their X axis like an R15's. Answers the
-- turns of the two joints that bring the hand to `target` with the elbow toward `pole`, and how far the
-- shoulder itself comes along where the arm is too short.
function GunPose.reach(shoulder: CFrame, elbowRest: CFrame, upper: Vector3, lower: Vector3, target: Vector3, pole: Vector3, shrug: number): (CFrame, CFrame)
	local a, b = upper.Magnitude, lower.Magnitude
	local toTarget = target - shoulder.Position
	local distance = toTarget.Magnitude
	local way = if distance > 1e-4 then toTarget / distance else -shoulder.UpVector
	local most = (a + b) * STRAIGHT
	local shift = way * math.clamp(distance - most, 0, shrug)
	distance = math.clamp(distance - shift.Magnitude, math.abs(a - b) + 1e-3, most)
	local aside = pole - way * pole:Dot(way)
	if aside.Magnitude < 1e-3 then
		aside = way:Cross(if math.abs(way.X) < 0.9 then Vector3.xAxis else Vector3.yAxis)
	end
	aside = aside.Unit
	local along = (a * a - b * b + distance * distance) / (2 * distance)
	local out = math.sqrt(math.max(a * a - along * along, 0))
	local elbow = way * along + aside * out
	local fore = way * distance - elbow
	local hinge = aside:Cross(way)
	local upperTurn = basis(elbow, hinge) * basis(upper, Vector3.xAxis):Inverse() -- in the space of `shoulder`'s parent
	local shoulderTurn = shoulder.Rotation:Inverse() * upperTurn
	local lowerTurn = basis(fore, hinge) * basis(lower, Vector3.xAxis):Inverse()
	local elbowTurn = (upperTurn * elbowRest.Rotation):Inverse() * lowerTurn
	return CFrame.new(shoulder:VectorToObjectSpace(shift)) * shoulderTurn, elbowTurn
end

-- How far along the gun (`back`, a unit vector) from `place` a hand has to go until it is within `reach` of
-- its shoulder: as little as possible, back at most `most` and forward at most `least` (less than 0). Where
-- no place is near enough, to the nearest.
function GunPose.slide(shoulder: Vector3, place: Vector3, back: Vector3, reach: number, least: number, most: number): number
	local way = place - shoulder
	local along, over = way:Dot(back), way:Dot(way) - reach * reach
	if over <= 0 then
		return 0
	end
	local short = math.sqrt(math.max(along * along - over, 0))
	return math.clamp(if along < 0 then -along - short else short - along, math.min(least, 0), math.max(most, 0))
end

---------------------------------------------------------------- fighters
type Fighter = {
	character: Model, weld: Weld, inHand: CFrame,
	hold: Hold, leftGoal: Vector3, left: Vector3,
	before: { hold: Hold, inHand: CFrame }?, swapped: number, -- the hold it comes from, and how far (0 to 1)
	aim: Vector3?, yaw: number, pitch: number, fresh: boolean,
	raised: number, stopping: boolean,
	kick: number, idle: number, quiet: number, layer: any, retryIn: number,
	resting: boolean, -- too far from the camera for a pose
}
local fighters: { [Model]: Fighter } = {}
local stopStep: (() -> ())? = nil

local function eased(x: number): number
	return x * x * (3 - 2 * x)
end

-- The hold and the grip in the hand now: on the way from one gun to the next something between them.
local function holdNow(f: Fighter): (any, CFrame)
	local before = f.before
	if not before then
		return f.hold, f.inHand
	end
	local x = eased(f.swapped)
	local mixed: any = {}
	for key, goal in f.hold :: any do
		local from = (before.hold :: any)[key]
		mixed[key] = from + (goal - from) * x
	end
	return mixed, before.inHand:Lerp(f.inHand, x)
end

-- Works out the whole pose; `weight` is how much of it shows.
local function pose(f: Fighter, weight: number)
	local layer, c = f.layer, f.character
	local rootC0, rootC1, rootNow = Joints.frames(c, "Root")
	local waistC0, waistC1 = Joints.frames(c, "Waist")
	local shoulderC0, shoulderC1 = Joints.frames(c, "RightShoulder")
	local elbowC0, elbowC1 = Joints.frames(c, "RightElbow")
	local wristC0, wristC1 = Joints.frames(c, "RightWrist")
	if not (rootC0 and rootC1 and rootNow and waistC0 and waistC1 and shoulderC0 and shoulderC1 and elbowC0 and elbowC1 and wristC0 and wristC1) then
		return
	end
	local h, inHand = holdNow(f)
	if f.before and f.weld.Parent then
		f.weld.C0 = inHand
	end
	local pitch, yaw = f.pitch - h.idlePitch * f.idle, f.yaw + h.idleTurn * f.idle
	local aim = CFrame.Angles(0, math.rad(yaw), 0) * CFrame.Angles(math.rad(pitch), 0, 0)

	-- the chest: turned to the aim and away from it by the twist, bent by a part of the pitch
	local lowerTorso = rootC0 * rootNow * rootC1:Inverse()
	local waist = lowerTorso * waistC0
	local chestTurn = CFrame.Angles(0, math.rad(yaw), 0)
		* CFrame.Angles(math.rad(pitch * h.lean), 0, 0)
		* CFrame.Angles(0, math.rad(math.clamp(yaw - h.twist, -WAIST, WAIST) - yaw), 0)
	local waistTurn = waist.Rotation:Inverse() * chestTurn * waistC1.Rotation
	layer:set("Waist", waistTurn, weight)
	local chest = waist * waistTurn * waistC1:Inverse()

	local neckC0, neckC1 = Joints.frames(c, "Neck")
	if neckC0 and neckC1 then
		local head = CFrame.Angles(0, math.rad(f.yaw), 0) * CFrame.Angles(math.rad(f.pitch * 0.8), 0, math.rad(-h.head * (1 - f.idle)))
		layer:set("Neck", (chest * neckC0).Rotation:Inverse() * head * neckC1.Rotation, weight)
	end

	-- the gun, and the right hand where it holds it
	local upper, lower = (shoulderC1:Inverse() * elbowC0).Position, (elbowC1:Inverse() * wristC0).Position
	local scale = (upper.Magnitude + lower.Magnitude) / ARM
	local shoulder = chest * shoulderC0
	local at = (h.grip - Vector3.yAxis * h.idleDrop * f.idle) * scale
	local head = c:FindFirstChild("Head")
	local room = if head and head:IsA("BasePart") then math.abs(shoulderC0.X) - head.Size.X / 2 else ROOM
	local aside = math.clamp(ROOM - room, 0, ROOM) + UP_ASIDE * math.clamp(pitch / PITCH_UP, 0, 1)
	at = Vector3.new(at.X + aside * h.cheek, at.Y, math.max(at.Z, BUTT * scale - h.stock))
	local gun = CFrame.new(shoulder.Position + aim:VectorToWorldSpace(at))
		* aim
		* CFrame.new(0, 0, f.kick * KICK_BACK)
		* CFrame.Angles(math.rad(f.kick * KICK_UP), 0, 0)
		* CFrame.Angles(0, 0, math.rad(h.cant))
	local wrist = gun * inHand:Inverse() * wristC1
	local shoulderTurn, elbowTurn = GunPose.reach(shoulder, shoulderC1:Inverse() * elbowC0, upper, lower, wrist.Position, aim:VectorToWorldSpace(h.rightElbow), SHRUG * scale)
	layer:set("RightShoulder", shoulderTurn, weight)
	layer:set("RightElbow", elbowTurn, weight)
	local forearm = shoulder * shoulderTurn * shoulderC1:Inverse() * elbowC0 * elbowTurn * elbowC1:Inverse()
	layer:set("RightWrist", (forearm * wristC0).Rotation:Inverse() * wrist.Rotation, weight)

	-- the left hand, straight on its forearm, at the gun
	local leftC0, leftC1 = Joints.frames(c, "LeftShoulder")
	local leftElbowC0, leftElbowC1 = Joints.frames(c, "LeftElbow")
	local leftWristC0, leftWristC1 = Joints.frames(c, "LeftWrist")
	if leftC0 and leftC1 and leftElbowC0 and leftElbowC1 and leftWristC0 and leftWristC1 then
		local palm = c:FindFirstChild("LeftHand")
		local mark = palm and palm:FindFirstChild("LeftGripAttachment")
		local inPalm = if mark and mark:IsA("Attachment") then mark.CFrame.Position else Vector3.zero
		local arm = (leftElbowC1:Inverse() * leftWristC0 * leftWristC1:Inverse()) * inPalm
		local leftShoulder, leftUpper = chest * leftC0, (leftC1:Inverse() * leftElbowC0).Position
		local reach = (leftUpper.Magnitude + arm.Magnitude) * STRAIGHT + LEFT_SHRUG * scale
		local slide = GunPose.slide(leftShoulder.Position, gun * f.left, gun.ZVector, reach, h.leftFrom - f.left.Z, h.leftTo - f.left.Z)
		local target = gun * (f.left + Vector3.new(0, 0, slide))
		local turn, bend = GunPose.reach(leftShoulder, leftC1:Inverse() * leftElbowC0, leftUpper, arm, target, aim:VectorToWorldSpace(h.leftElbow), LEFT_SHRUG * scale)
		layer:set("LeftShoulder", turn, weight)
		layer:set("LeftElbow", bend, weight)
		layer:set("LeftWrist", CFrame.new(), weight)
	end
end

local function finish(f: Fighter)
	if fighters[f.character] == f then
		fighters[f.character] = nil
	end
	if f.layer then
		f.layer:remove()
	end
	if next(fighters) == nil and stopStep then
		stopStep()
		stopStep = nil
	end
end

-- Nobody sees the arms of a fighter this far from the camera: the animation has them until it is nearer.
local REST_AT, WAKE_AT = 150, 140 -- studs

-- Whether the fighter rests. All that follows softly is brought to its end, so that nothing is caught up
-- with afterwards; from there the hands come up as at the start.
local function rest(f: Fighter, root: BasePart, eye: Vector3?): boolean
	local far = eye ~= nil and (root.CFrame.Position - eye).Magnitude > (if f.resting then WAKE_AT else REST_AT)
	if not far then
		f.resting = false
		return false
	end
	if not f.resting then
		f.resting = true
		f.layer:clear()
	end
	f.raised, f.kick, f.fresh = 0, 0, true
	f.left, f.before, f.swapped = f.leftGoal, nil, 1
	f.idle = if f.quiet > IDLE_AFTER then 1 else 0
	if f.weld.Parent then
		f.weld.C0 = f.inHand
	end
	return true
end

local function stepOne(f: Fighter, dt: number, eye: Vector3?)
	local root = f.character:FindFirstChild("HumanoidRootPart")
	if f.stopping then
		f.raised = math.max(f.raised - dt / LOWER_SECONDS, 0)
		if f.raised == 0 then
			finish(f)
			return
		end
	else
		f.raised = math.min(f.raised + dt / RAISE_SECONDS, 1)
	end
	if not f.character:IsDescendantOf(workspace) then
		finish(f)
		return
	end
	f.retryIn -= dt
	if (not f.layer or f.layer.gone) and f.retryIn <= 0 then
		f.layer = Joints.layer(f.character, "gun", PRIORITY)
		f.retryIn = RETRY
	end
	if not f.layer or f.layer.gone or not root or not root:IsA("BasePart") then
		return -- R6, or still streaming in
	end

	f.quiet += dt
	if rest(f, root, eye) then
		return
	end
	f.idle = GunPose.smooth(f.idle, if f.quiet > IDLE_AFTER then 1 else 0, dt, if f.quiet > IDLE_AFTER then IDLE_TAU else READY_TAU)
	f.kick = GunPose.smooth(f.kick, 0, dt, KICK_TAU)
	f.left = f.left:Lerp(f.leftGoal, approach(dt, AIM_TAU))
	if f.before then
		f.swapped = math.min(f.swapped + dt / SWAP_SECONDS, 1)
	end
	local direction = if f.aim then root.CFrame:VectorToObjectSpace(f.aim) else -Vector3.zAxis
	local yaw, pitch = GunPose.limit(direction, f.yaw)
	if yaw and pitch then
		if f.fresh then
			f.yaw, f.pitch, f.fresh = yaw, pitch, false
		else
			f.yaw = GunPose.smooth(f.yaw, yaw, dt, AIM_TAU)
			f.pitch = GunPose.smooth(f.pitch, pitch, dt, AIM_TAU)
		end
	end
	local weight = eased(f.raised)
	if weight < 0.005 then
		f.layer:clear()
	else
		pose(f, weight)
	end
	if f.swapped >= 1 then
		f.before = nil
	end
end

local function step(dt: number)
	local camera = workspace.CurrentCamera
	local eye = if camera then camera.CFrame.Position else nil
	for _, f in table.clone(fighters) do
		stepOne(f, dt, eye)
	end
end

-- The hand that holds the gun and the place of the grip in it.
local function handOf(character: Model): (BasePart?, CFrame?)
	local hand = character:FindFirstChild("RightHand")
	if hand and hand:IsA("BasePart") then
		local mark = hand:FindFirstChild("RightGripAttachment")
		if mark and mark:IsA("Attachment") then
			return hand, mark.CFrame
		end
		return hand, CFrame.new(0, -hand.Size.Y / 2, 0) * CFrame.Angles(-math.pi / 2, 0, 0)
	end
	local arm = character:FindFirstChild("Right Arm")
	if arm and arm:IsA("BasePart") then
		return arm, CFrame.new(0, -arm.Size.Y / 2, 0) -- R6: the muzzle to the front, the arm hangs
	end
	return nil, nil
end

---------------------------------------------------------------- what FightController uses
-- Puts the gun into the right hand and raises it; for a fighter who holds one already, takes the new one
-- instead. Call it before the pieces of the gun start to move: the left hand's place is read here. The
-- model's attribute GunId chooses the hold. False without a hand to put it in.
function GunPose.start(character: Model, gunModel: Model): boolean
	if not character then
		return false -- Main calls the start of every module once
	end
	local grip = gunModel.PrimaryPart
	local hand, inHand = handOf(character)
	if not grip or not hand or not inHand then
		return false
	end
	local gunId = gunModel:GetAttribute("GunId")
	if not HOLDS[gunId] then
		gunId = "rifle"
	end
	local own = table.clone(HOLDS[gunId])
	if hand.Name == "RightHand" then
		inHand = inHand * CFrame.Angles(math.rad(-own.wrist), 0, 0)
	end
	local mark = gunModel:FindFirstChild("LeftGrip", true)
	local left = Vector3.new(0, 0.4, -1.5)
	if mark and mark:IsA("Attachment") and mark.Parent:IsA("BasePart") then
		left = grip.CFrame:PointToObjectSpace(mark.Parent.CFrame * mark.CFrame.Position)
		own.stock *= left.Z / GunModels[gunId].points.LeftGrip[3] -- a rare gun is a little larger
	end
	left += own.left

	gunModel:PivotTo(hand.CFrame * inHand)
	local weld = Instance.new("Weld")
	weld.Name = "GunMount"
	weld.Part0, weld.Part1 = hand, grip
	local f = fighters[character]
	weld.C0 = inHand
	weld.Parent = grip -- goes with the gun
	if f then
		local hold, held = holdNow(f)
		f.before, f.swapped = { hold = hold, inHand = held }, 0
		weld.C0 = held
		f.weld, f.inHand, f.hold, f.leftGoal, f.stopping = weld, inHand, own, left, false
		f.quiet = 0
	else
		fighters[character] = {
			character = character, weld = weld, inHand = inHand,
			hold = own, leftGoal = left, left = left,
			aim = nil, yaw = 0, pitch = 0, fresh = true,
			raised = 0, stopping = false,
			before = nil, swapped = 1,
			kick = 0, idle = 0, quiet = 0, layer = nil, retryIn = 0, resting = false,
		}
	end
	if not stopStep then
		stopStep = Joints.beforeStep(step)
	end
	return true
end

-- Where the gun points, in the world. The hands follow softly.
function GunPose.aim(character: Model, direction: Vector3)
	local f = fighters[character]
	if f then
		f.aim = direction
	end
end

-- The recoil of a shot (1: a heavy one). Also raises a gun that was lowered.
function GunPose.kick(character: Model, strength: number)
	local f = fighters[character]
	if f then
		f.quiet = 0
		if not GuiService.ReducedMotionEnabled then
			f.kick = math.max(f.kick, math.clamp(strength, 0, KICK_MOST))
		end
	end
end

-- The hands let go of the gun, softly or `atOnce`. The gun stays where it is: who made it takes it away.
function GunPose.stop(character: Model, atOnce: boolean?)
	local f = fighters[character]
	if not f then
		return
	end
	f.stopping = true
	if atOnce or not f.layer or f.layer.gone then
		finish(f) -- the engine animates the joints again from the next frame on
	end
end

return GunPose
