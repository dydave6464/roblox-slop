-- The body in a dodge roll, as numbers only: how far the knees, chin and arms are drawn in at a moment
-- of the roll, how far the body has turned, and from that the Transform of every joint. The height comes
-- from the body itself: at every moment its lowest part just touches the floor, so nothing sinks in or
-- floats, whatever the avatar's size. RollController runs it.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GunRules = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("GunRules"))

local RollPose = {}

local ROLL = GunRules.ROLL
RollPose.SECONDS = ROLL.seconds + ROLL.after -- the body stands up again while nobody may shoot yet

local BLEND_IN = 0.06 -- seconds from the animation into the pose
local TURN_FROM, TURN_TO = 0.03, 0.44 -- the full turn
local FACE_IN = 0.1 -- seconds until the body looks where it rolls
local FACE_OUT = 0.44 -- from here it turns back to where the character looks
local CLEAR = 0.12 -- studs between the drawn-in body and the floor, so that it does not catch on it

-- joint -> the joint whose part it hangs on, parents first
local CHAIN = {
	{ "Root" },
	{ "Waist", "Root" },
	{ "Neck", "Waist" },
	{ "LeftShoulder", "Waist" },
	{ "LeftElbow", "LeftShoulder" },
	{ "LeftWrist", "LeftElbow" },
	{ "RightShoulder", "Waist" },
	{ "RightElbow", "RightShoulder" },
	{ "RightWrist", "RightElbow" },
	{ "LeftHip", "Root" },
	{ "LeftKnee", "LeftHip" },
	{ "LeftAnkle", "LeftKnee" },
	{ "RightHip", "Root" },
	{ "RightKnee", "RightHip" },
	{ "RightAnkle", "RightKnee" },
}
RollPose.CHAIN = CHAIN

-- Degrees. hip, knee: how far the leg is drawn up and folded; foot: toes up; split: one leg ahead of the
-- other; waist, neck: forward; arm: upper arms forward; across: the forearms laid over the chest; elbow:
-- folded. With both near 90 the gun lies along the axis of the roll and turns on the spot. The arms
-- never hang down in between, or the gun would swing through the floor.
type Shape = { hip: number, knee: number, foot: number, split: number, waist: number, neck: number, arm: number, across: number, elbow: number }
local STAND: Shape = { hip = 0, knee = 0, foot = 0, split = 0, waist = 0, neck = 0, arm = 28, across = 60, elbow = 90 }
local TUCK: Shape = { hip = 120, knee = 135, foot = -10, split = 6, waist = 35, neck = 42, arm = 24, across = 88, elbow = 90 }
local CROUCH: Shape = { hip = 92, knee = 112, foot = 20, split = 10, waist = 22, neck = -10, arm = 28, across = 60, elbow = 90 }

-- time, shape
local ROLLING = { { 0, STAND }, { 0.11, TUCK }, { 0.33, TUCK }, { 0.45, CROUCH }, { 0.5, CROUCH }, { RollPose.SECONDS, STAND } }
-- without the turn, for ReducedMotion
local SLIDING = { { 0, STAND }, { 0.12, CROUCH }, { 0.46, CROUCH }, { RollPose.SECONDS, STAND } }

local function smooth(share: number): number
	share = math.clamp(share, 0, 1)
	return share * share * (3 - 2 * share)
end

local function shapeAt(frames, t: number): Shape
	for i = 2, #frames do
		local a, b = frames[i - 1], frames[i]
		if t <= b[1] or i == #frames then
			local share = smooth((t - a[1]) / (b[1] - a[1]))
			local shape: any = {}
			for name, from in a[2] do
				shape[name] = from + (b[2][name] - from) * share
			end
			return shape
		end
	end
	return STAND
end

-- The moment `t` seconds after the start. turn: degrees forward, 0 to 360; face: how far the body looks
-- where it rolls (0 to 1); weight: how much of the animation the pose hides. `still`: without the turn.
function RollPose.at(t: number, still: boolean): { shape: Shape, turn: number, face: number, weight: number }
	local weight = smooth(t / BLEND_IN) * (1 - smooth((t - ROLL.seconds) / ROLL.after))
	if still then
		return { shape = shapeAt(SLIDING, t), turn = 0, face = 0, weight = weight }
	end
	return {
		shape = shapeAt(ROLLING, t),
		turn = 360 * smooth((t - TURN_FROM) / (TURN_TO - TURN_FROM)),
		face = smooth(t / FACE_IN) * (1 - smooth((t - FACE_OUT) / (RollPose.SECONDS - FACE_OUT))),
		weight = weight,
	}
end

-- The angle from where the root part looks to `direction` (flat), radians about its Y axis. The one
-- nearest to `before`: straight behind, it must not jump from one side to the other.
function RollPose.angleTo(look: Vector3, direction: Vector3, before: number?): number
	local angle = math.atan2(look.X * direction.Z - look.Z * direction.X, look.X * direction.X + look.Z * direction.Z)
	angle = -angle -- a positive turn about Y goes from -Z to -X
	if before then
		angle += math.round((before - angle) / (2 * math.pi)) * 2 * math.pi
	end
	return angle
end

local function turned(x: number, y: number): CFrame
	return CFrame.Angles(math.rad(x), 0, 0) * CFrame.Angles(0, math.rad(y), 0)
end

local function transforms(s: Shape): { [string]: CFrame }
	return {
		Waist = turned(-s.waist, 0),
		Neck = turned(-s.neck, 0),
		LeftHip = turned(s.hip + s.split, 0),
		RightHip = turned(s.hip - s.split, 0),
		LeftKnee = turned(-s.knee, 0),
		RightKnee = turned(-s.knee, 0),
		LeftAnkle = turned(s.foot - s.split, 0), -- both soles alike
		RightAnkle = turned(s.foot + s.split, 0),
		RightShoulder = turned(s.arm, s.across),
		LeftShoulder = turned(s.arm, -s.across * 0.8),
		RightElbow = turned(s.elbow, 0),
		LeftElbow = turned(s.elbow, 0),
		LeftWrist = CFrame.new(),
		RightWrist = CFrame.new(),
	}
end

export type Bone = { c0: CFrame, c1: CFrame, size: Vector3 } -- the joint in its two parts, and the child's size
export type Skeleton = { [string]: Bone } -- by joint; "Root" is needed, others may be missing

-- The Transform of every joint for one moment. angle: from RollPose.angleTo; floor: height of the floor
-- in the root part's frame.
function RollPose.solve(skeleton: Skeleton, moment, angle: number, floor: number): { [string]: CFrame }
	local out = transforms(moment.shape)
	local root = skeleton.Root
	-- the parts around an unturned root part, and the middle of the body
	local parts: { [string]: CFrame } = { Root = root.c0 * root.c1:Inverse() }
	local middle, volume = Vector3.zero, 0
	for _, link in CHAIN do
		local name, on = link[1], link[2]
		local bone = skeleton[name]
		if bone and on and parts[on] then
			parts[name] = parts[on] * bone.c0 * out[name] * bone.c1:Inverse()
		end
		if parts[name] then
			local share = bone.size.X * bone.size.Y * bone.size.Z
			middle += parts[name].Position * share
			volume += share
		end
	end
	middle /= volume
	-- the body turns around its middle, which stays over or under the root part's
	local turn = CFrame.Angles(0, angle * moment.face, 0) * CFrame.Angles(-math.rad(moment.turn), 0, 0) * CFrame.new(-middle)
	local lowest = math.huge
	for name, frame in parts do
		local at, size = turn * frame, skeleton[name].size
		local half = (math.abs(at.RightVector.Y) * size.X + math.abs(at.UpVector.Y) * size.Y + math.abs(at.LookVector.Y) * size.Z) / 2
		lowest = math.min(lowest, at.Position.Y - half)
	end
	local clear = CLEAR * math.min(moment.shape.knee / CROUCH.knee, 1)
	local body = CFrame.new(0, floor + clear - lowest, 0) * turn
	out.Root = root.c0:Inverse() * body * root.c0
	return out
end

return RollPose
