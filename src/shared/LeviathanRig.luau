-- The body of the Rift Leviathan: its joints, its poses, and where a shot can hit it. BossRig takes the model
-- and the moves from here, so that BossAnim poses it like any other guardian. Pure tables and numbers.
--
-- Model space is that of BossRig, with one difference: the body lies round the whole arena, so x = 0, z = 0
-- is the middle of the arena's floor, and the floor is FLOOR studs over the lowest point (y = 0). It looks to
-- -Z from beyond the edge at +Z, its body goes round outside over +X, its tail comes up beyond the edge
-- at -Z. The pivots of neck and tail lie in the plane x = 0: the poses below count on that.
-- In the world +Z is Layout.starArena.far: it lies on the side away from the station.
local Layout = require("./Layout")

local LeviathanRig = {}

local FLOOR = 20
LeviathanRig.FLOOR = FLOOR
LeviathanRig.RADIUS = 100 -- of the floor it is made for
LeviathanRig.MOUTH = 104 -- from the middle to the place under its head where its breath and its roar begin
LeviathanRig.TAIL = 112 -- from the middle to the root of its tail
LeviathanRig.TAIL_REACH = 152 -- from there to the tip of the tail, when it lies on the floor
LeviathanRig.TAIL_TURN = 60 -- degrees to either side
LeviathanRig.SWEEP = 1.5 -- seconds of the breath
LeviathanRig.SLAM_GAP = 1.5 -- seconds from the first slam to the second
LeviathanRig.ARRIVAL = 4 -- seconds until it is all there

LeviathanRig.model = {
	height = 110,
	breath = 6,
	reach = 190, -- how far its furthest piece is from its middle, for BossAnim
	legs = { "LeftArm", "RightArm", "Coil1", "Coil2", "Coil_Rift", "Tail1", "Rift" }, -- they stay where they are
	joints = {
		{ name = "Torso", parent = nil, pos = { 0, 26, 124 } },
		{ name = "Core", parent = "Torso", pos = { 0, 34, 112 } },
		{ name = "Torso_Rift", parent = "Torso", pos = { 0, 26, 124 } },
		{ name = "Neck1", parent = "Torso", pos = { 0, 44, 128 } },
		{ name = "Neck2", parent = "Neck1", pos = { 0, 64, 138 } },
		{ name = "Neck_Rift", parent = "Neck2", pos = { 0, 64, 138 } },
		{ name = "Neck3", parent = "Neck2", pos = { 0, 82, 126 } },
		{ name = "Head", parent = "Neck3", pos = { 0, 82, 104 } },
		{ name = "Eyes", parent = "Head", pos = { 0, 82, 104 } },
		{ name = "Head_Rift", parent = "Head", pos = { 0, 82, 104 } },
		{ name = "Jaw", parent = "Head", pos = { 0, 78.286, 106.742 } },
		{ name = "LeftJaw", parent = "Jaw", pos = { -7.884, 77.227, 107.984 } },
		{ name = "RightJaw", parent = "Jaw", pos = { 7.884, 77.227, 107.984 } },
		{ name = "LeftArm", parent = "Torso", pos = { -27, 32, 118 } },
		{ name = "LeftForearm", parent = "LeftArm", pos = { -63, 50, 125 } },
		{ name = "RightArm", parent = "Torso", pos = { 27, 32, 118 } },
		{ name = "RightForearm", parent = "RightArm", pos = { 63, 50, 125 } },
		{ name = "Coil1", parent = "Torso", pos = { 84, 15, 92 } },
		{ name = "Coil2", parent = "Torso", pos = { 119, 15, -10 } },
		{ name = "Coil_Rift", parent = "Torso", pos = { 84, 15, 92 } },
		{ name = "Tail1", parent = "Torso", pos = { 0, 14, -112 } },
		{ name = "Tail2", parent = "Tail1", pos = { 0, 40, -124 } },
		{ name = "Tail3", parent = "Tail2", pos = { 0, 66, -122 } },
		{ name = "Tail_Rift", parent = "Tail3", pos = { 0, 66, -122 } },
		{ name = "Tail4", parent = "Tail3", pos = { 0, 88, -108 } },
		{ name = "Tail5", parent = "Tail4", pos = { 0, 98, -84 } },
		{ name = "Rift", parent = "Torso", pos = { 0, 24, 132 } },
	},
}

-- The balls a shot can hit: the piece each belongs to, its middle at rest and its radius. Measured on the model.
local BALLS = {
	{ joint = "Torso", at = { 0, 32, 126 }, radius = 25 },
	{ joint = "Neck1", at = { 0, 54, 134 }, radius = 18 },
	{ joint = "Neck2", at = { 0, 76, 137 }, radius = 18 },
	{ joint = "Neck3", at = { 0, 87, 117 }, radius = 17 },
	{ joint = "Head", at = { 0, 85, 102 }, radius = 17 },
	{ joint = "Head", at = { 0, 72, 76 }, radius = 14 }, -- the snout
	{ joint = "Tail1", at = { 0, 28, -120 }, radius = 13 },
	{ joint = "Tail2", at = { 0, 54, -125 }, radius = 12 },
	{ joint = "Tail3", at = { 0, 78, -116 }, radius = 12 },
	{ joint = "Tail4", at = { 0, 94, -96 }, radius = 11 },
	{ joint = "Tail5", at = { 0, 92, -68 }, radius = 11 },
}
for _, side in { -1, 1 } do
	local name = if side < 0 then "LeftForearm" else "RightForearm"
	table.insert(BALLS, { joint = name, at = { side * 69, 57, 128 }, radius = 13 }) -- the elbow
	table.insert(BALLS, { joint = name, at = { side * 48, 33, 92 }, radius = 9 }) -- the claw on the edge
end
for i, distance in { 131, 121, 119, 122, 122, 120, 123, 122 } do -- the body round the edge
	local a = math.rad(14 + 18 * i)
	table.insert(BALLS, { joint = if i <= 3 then "Coil1" else "Coil2", at = { math.sin(a) * distance, 20, math.cos(a) * distance }, radius = 17 })
end

---------------------------------------------------------------- numbers
local function smooth(t: number): number
	t = math.clamp(t, 0, 1)
	return t * t * (3 - 2 * t)
end

-- u seconds after `from`, as 0..1 over `time`
local function ramp(u: number, from: number, time: number): number
	return smooth((u - from) / time)
end

-- A blow: slowly away, then faster and faster, landing at `at`.
local BLOW = 0.35
local function fall(u: number, at: number): number
	return math.clamp((u - at + BLOW) / BLOW, 0, 1) ^ 2
end

local function mix(a: number, b: number, w: number): number
	return a + (b - a) * w
end

-- A joint tilted by `rx` and then turned by `ry` about the upright axis: the angles of BossRig turn first.
local function turned(rx: number, ry: number)
	local x, y = math.rad(rx), math.rad(ry)
	local cx, sx, cy, sy = math.cos(x), math.sin(x), math.cos(y), math.sin(y)
	return {
		rx = math.deg(math.atan2(sx, cy * cx)),
		ry = math.deg(math.asin(math.clamp(sy * cx, -1, 1))),
		rz = math.deg(math.atan2(-sy * sx, cy)),
	}
end

---------------------------------------------------------------- neck and tail
-- lean: degrees back (above 0) or forward for the three pieces of the neck; head: the same, nose up;
-- turn: degrees to its own left, most of it by the whole neck; spread: 0..1, the halves of the lower jaw apart.
local SPREAD = 12
local function neck(pose, lean: { number }, head: number, jaw: number, turn: number, shake: number?, spread: number?)
	pose.Neck1 = turned(lean[1], turn * 0.6)
	pose.Neck2 = { rx = lean[2] }
	pose.Neck3 = { rx = lean[3] }
	pose.Head = turned(head, turn * 0.4)
	pose.Head.rz += shake or 0
	pose.Jaw = { rx = -jaw }
	pose.LeftJaw, pose.RightJaw = { ry = SPREAD * (spread or 0) }, { ry = -SPREAD * (spread or 0) }
	return pose
end

local TAIL = { "Tail1", "Tail2", "Tail3", "Tail4", "Tail5" }
-- How steep each piece of the tail stands at rest: degrees up from the way to the head (+Z).
local REST = {}
do
	local at = {}
	for _, joint in LeviathanRig.model.joints do
		at[joint.name] = joint.pos
	end
	for i = 1, #TAIL - 1 do
		local from, to = at[TAIL[i]], at[TAIL[i + 1]]
		REST[i] = math.deg(math.atan2(to[2] - from[2], to[3] - from[3]))
	end
	REST[5] = -28 -- it hangs
end
local HIGH = { 78, 84, 92, 100, 112 } -- up, before it falls
local FLAT = { 32, -5, -3, -1, 0 } -- on the floor, over the edge

-- Every piece as steep as `steep` says, the whole turned by `turn` degrees from the way to the head to +X.
local function tail(pose, steep: { number }, turn: number)
	local before = 0
	for i, name in TAIL do
		local tilt = REST[i] - steep[i]
		pose[name] = if i == 1 then turned(tilt, turn) else { rx = tilt - before }
		before = tilt
	end
	return pose
end

local function between(a: { number }, b: { number }, w: number): { number }
	local list = {}
	for i in a do
		list[i] = mix(a[i], b[i], w)
	end
	return list
end

-- Every zone of the breath and the tail says as `turn` how far the neck turns to its own left, or the tail
-- from the way to the head to +X, in degrees (LeviathanAttacks).
local function turnOf(zone): number
	return if zone and type(zone.turn) == "number" then zone.turn else 0
end

---------------------------------------------------------------- between the attacks
local moves = {}
LeviathanRig.moves = moves

-- Gentle: `balls` leaves it out, so what one sees may not sway far from where a shot can hit.
function moves.breathe(seconds: number, period: number)
	local s = math.sin(seconds / period * 2 * math.pi)
	local slow, look = math.sin(seconds * 0.5), math.sin(seconds * 0.31)
	local pose = neck({}, { 2 * s, 3 * slow, -3 * slow }, -2 * s, 5 + 4 * s, 7 * look)
	pose.Torso = { rx = 0.8 * s, py = 0.004 * s }
	-- the body breathes along, one piece after the other
	pose.Coil1 = { py = 0.006 * math.sin(seconds * 1.05 - 0.8) }
	pose.Coil_Rift = pose.Coil1
	pose.Coil2 = { py = 0.006 * math.sin(seconds * 1.05 - 1.6) }
	for i, name in TAIL do
		pose[name] = { rx = 1 * math.sin(seconds * 0.8 - i * 0.7), ry = 1.4 * math.sin(seconds * 0.55 - i * 0.6) }
	end
	pose.Rift = { rz = 4 * math.sin(seconds * 0.4) }
	return pose
end

-- It never walks.
function moves.walk()
	return {}
end

-- It comes out of the rift: chest, neck and head, then the claws on the edge, the body, and the tail last.
function moves.roar(age: number)
	local long = LeviathanRig.ARRIVAL
	if age <= 0 or age >= long then
		return nil
	end
	local up = ramp(age, 0.1, 1.5)
	local roars = ramp(age, 1.5, 0.4) * (1 - ramp(age, 3.1, 0.7))
	local pose = neck({}, { 14 * roars, 10 * roars, 4 * roars }, 28 * roars, 6 + 38 * roars, 0, 2 * roars * math.sin(age * 40), roars)
	pose.Torso = { py = -1.05 * (1 - up) }
	for _, arm in { "LeftArm", "RightArm" } do
		pose[arm] = { py = -0.6 * (1 - ramp(age, 1.1, 0.5)), rx = 50 * (1 - ramp(age, 1.2, 0.4)) }
	end
	pose.Coil1 = { py = -0.5 * (1 - ramp(age, 0.8, 1)) }
	pose.Coil_Rift = pose.Coil1
	pose.Coil2 = { py = -0.5 * (1 - ramp(age, 1.2, 1)) }
	pose.Tail1 = { py = -1.05 * (1 - ramp(age, 1.8, 1.2)) }
	return pose, 1 - ramp(age, long - 0.8, 0.8)
end

function moves.stagger(age: number)
	local long = 1.4
	if age <= 0 or age >= long then
		return nil
	end
	local w = math.min(smooth(age / 0.14), smooth((long - age) / 1))
	local pose = neck({}, { 12, 14, 10 }, -26, 30, -14, 12)
	pose.Torso = { rx = 5 }
	pose.Tail2, pose.Tail3, pose.Tail4 = { rx = -10, ry = 8 }, { rx = -12 }, { rx = -10 }
	return pose, w
end

---------------------------------------------------------------- the attacks
-- Each: (u, lead, zones) -> pose, weight; u seconds from landing, lead: how long before it the warning
-- began, zones: what is marked on the floor, for its `turn`. nil outside the attack.
local attacks = {}
LeviathanRig.attacks = attacks

-- The neck draws back, then a wall of light from the open mouth, from its right to its left.
function attacks.rift_breath(u: number, lead: number, zones)
	local time = LeviathanRig.SWEEP
	if u < -lead or u > time + 1 then
		return nil
	end
	local zone = zones and zones[1]
	local half = (if zone then zone.angle else 34) / 2
	local turn = turnOf(zone) - half + 2 * half * math.clamp(u / time, 0, 1)
	local down = ramp(u, -0.3, 0.3)
	local shake = if u > 0 and u < time then 1.2 * math.sin(u * 50) else 0
	local open = ramp(u, -0.5, 0.45)
	local pose = neck({}, between({ 16, 14, 10 }, { -4, -6, -6 }, down), mix(18, 6, down), mix(10, 42, open), turn, shake, open)
	pose.Torso = { rx = mix(3, -3, down) }
	return pose, math.min(ramp(u, -lead, 0.9), 1 - ramp(u, time, 1))
end

-- The tail stands up, turns, and comes down flat; with a second lane once more.
function attacks.tail_slam(u: number, lead: number, zones)
	local gap = LeviathanRig.SLAM_GAP
	local second = zones and zones[2]
	local last = if second then gap else 0
	if u < -lead or u > last + 1.8 then
		return nil
	end
	local first = turnOf(zones and zones[1])
	local down, turn = fall(u, 0), first
	if second and u > 0.35 then
		down = (1 - ramp(u, 0.35, 0.6)) + fall(u, gap)
		turn = mix(first, turnOf(second), ramp(u, 0.45, 0.7))
	end
	local pose = tail({}, between(HIGH, FLAT, math.min(down, 1)), turn)
	-- it looks where the blow falls
	neck(pose, { 6 - 8 * down, -4, -10 }, -8, 12 + 14 * down, math.clamp(turn, -40, 40) * -0.4)
	return pose, math.min(ramp(u, -lead, 0.8), 1 - ramp(u, last + 0.5, 1.3))
end

-- The head to the sky, the jaw wide open: shards fall out of the rift above.
function attacks.rift_shards(u: number, lead: number)
	if u < -lead or u > 1.8 then
		return nil
	end
	local tremble = math.sin(u * 38)
	local pose = neck({}, { 14, 12, 14 }, 34, 38 + 3 * tremble, 0, 1.5 * tremble)
	pose.Torso = { rx = 4 }
	pose.Tail3, pose.Tail4 = { rx = -8 }, { rx = -10 }
	return pose, math.min(ramp(u, -lead, 0.7), 1 - ramp(u, 0.6, 1.2))
end

-- Drawn back, then low over the floor with the jaw as wide as it goes: the ring runs out from under it. The jaw
-- stays above whoever stands there, for only the ring hurts.
function attacks.rift_roar(u: number, lead: number)
	if u < -lead or u > 2.4 then
		return nil
	end
	local down = fall(u, 0)
	local tremble = if u > 0 then math.sin(u * 42) * (1 - ramp(u, 0.9, 0.8)) else 0
	local pose = neck({}, between({ 18, 16, 12 }, { -6, -13, -11 }, down), mix(12, 46, down), mix(4, 45, down) + 3 * tremble, 0, 2 * tremble, down)
	pose.Torso = { rx = mix(4, -4, down) }
	return tail(pose, HIGH, 0), math.min(ramp(u, -lead, 0.8), 1 - ramp(u, 1.1, 1.3))
end

---------------------------------------------------------------- where it can be hit
local function rotation(joint)
	local x, y, z = math.rad(joint.rx or 0), math.rad(joint.ry or 0), math.rad(joint.rz or 0)
	local cx, sx, cy, sy, cz, sz = math.cos(x), math.sin(x), math.cos(y), math.sin(y), math.cos(z), math.sin(z)
	return {
		{ cy * cz, -cy * sz, sy },
		{ cx * sz + sx * sy * cz, cx * cz - sx * sy * sz, -sx * cy },
		{ sx * sz - cx * sy * cz, sx * cz + cx * sy * sz, cx * cy },
	}
end

local jointOf = {}
for _, joint in LeviathanRig.model.joints do
	jointOf[joint.name] = joint
end

-- Where a point that belongs to a piece is under a pose, both in model space.
function LeviathanRig.place(pose, name: string, at: { number }): { number }
	local x, y, z = at[1], at[2], at[3]
	local joint = jointOf[name]
	while joint do
		local p = pose[joint.name]
		if p then
			local pos, height = joint.pos, LeviathanRig.model.height
			local m = rotation(p)
			x, y, z = x - pos[1], y - pos[2], z - pos[3]
			x, y, z = m[1][1] * x + m[1][2] * y + m[1][3] * z, m[2][1] * x + m[2][2] * y + m[2][3] * z, m[3][1] * x + m[3][2] * y + m[3][3] * z
			x, y, z = x + pos[1] + (p.px or 0) * height, y + pos[2] + (p.py or 0) * height, z + pos[3] + (p.pz or 0) * height
		end
		joint = jointOf[joint.parent]
	end
	return { x, y, z }
end

-- From model space, but with y counted from the floor, to the world.
function LeviathanRig.toWorld(x: number, y: number, z: number): (number, number, number)
	local arena = Layout.starArena
	local far, center = arena.far, arena.center
	return center.x + far.z * x + far.x * z, arena.floorY + y, center.z - far.x * x + far.z * z
end

-- The balls { x, y, z, radius, joint } in the world at the server time `now`, during `attack` = { kind, landsAt,
-- warning, zones }, else at rest. The breathing in between is left out: it moves no
-- ball by more than half its radius (leviathan.spec).
function LeviathanRig.balls(attack, now: number): { { x: number, y: number, z: number, radius: number, joint: string } }
	local pose = {}
	if attack and attacks[attack.kind] then
		local struck, weight = attacks[attack.kind](now - attack.landsAt, attack.warning, attack.zones)
		for name, joint in struck or {} do
			-- the chest hardly moves, and what stays where it is does not follow it (BossRig.plant)
			if name ~= "Torso" then
				local part = {}
				for field, value in joint do
					part[field] = value * weight
				end
				pose[name] = part
			end
		end
	end
	return LeviathanRig.ballsOf(pose)
end

-- The same for any pose.
function LeviathanRig.ballsOf(pose): { { x: number, y: number, z: number, radius: number, joint: string } }
	local list = {}
	for i, ball in BALLS do
		local at = LeviathanRig.place(pose, ball.joint, ball.at)
		local x, y, z = LeviathanRig.toWorld(at[1], at[2] - FLOOR, at[3])
		list[i] = { x = x, y = y, z = z, radius = ball.radius, joint = ball.joint }
	end
	return list
end

return LeviathanRig
