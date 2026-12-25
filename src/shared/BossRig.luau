-- Joint data and pose maths for our own boss and merchant models. Pure tables and numbers: the
-- import tool builds the Motor6D rig from the same JSON this data was taken from, and the client
-- (BossAnim) turns a pose into joint offsets.
--
-- Model space: feet at the origin, front -Z, the model's own left at -X. A pose is
-- { [joint] = { rx, ry, rz, px, py, pz } } with every field optional: angles in degrees about the
-- joint (+rx swings a hanging arm or leg forward and lifts the nose, +ry turns to its own left,
-- +rz raises the right arm sideways) and offsets as a fraction of the model's height.
local LeviathanRig = require("./LeviathanRig")

local BossRig = {}

-- legs: the joints of what stands on the ground, if not the two legs alone.
-- Joints in parent-first order; pos is relative to the point between the feet. breath: seconds of one
-- breath. toeLift: how far the leg swung back is lifted, by what its toes would otherwise sink, which
-- depends on the shape of the foot; more would leave the planted foot in the air.
BossRig.models = {
	crystal_golem = {
		height = 42,
		breath = 3.4,
		toeLift = 0.036,
		joints = {
			{ name = "Torso", parent = nil, pos = { 0, 14.618, 0.936 } },
			{ name = "Core", parent = "Torso", pos = { 0, 14.618, 0.936 } },
			{ name = "Torso_Crystals", parent = "Torso", pos = { 0, 14.618, 0.936 } },
			{ name = "Head", parent = "Torso", pos = { 0, 28.36, -4.55 } },
			{ name = "Jaw", parent = "Head", pos = { 0, 27.948, -7.433 } },
			{ name = "Eyes", parent = "Head", pos = { 0, 28.36, -4.55 } },
			{ name = "Head_Crystals", parent = "Head", pos = { 0, 28.36, -4.55 } },
			{ name = "Jaw_Crystals", parent = "Jaw", pos = { 0, 27.948, -7.433 } },
			{ name = "LeftArm", parent = "Torso", pos = { -9.174, 27.724, 0.468 } },
			{ name = "LeftArm_Crystals", parent = "LeftArm", pos = { -9.174, 27.724, 0.468 } },
			{ name = "LeftForearm", parent = "LeftArm", pos = { -13.667, 18.924, 0 } },
			{ name = "LeftForearm_Crystals", parent = "LeftForearm", pos = { -13.667, 18.924, 0 } },
			{ name = "RightArm", parent = "Torso", pos = { 9.174, 27.724, 0.468 } },
			{ name = "RightArm_Crystals", parent = "RightArm", pos = { 9.174, 27.724, 0.468 } },
			{ name = "RightForearm", parent = "RightArm", pos = { 13.667, 18.924, 0 } },
			{ name = "RightForearm_Crystals", parent = "RightForearm", pos = { 13.667, 18.924, 0 } },
			{ name = "LeftLeg", parent = "Torso", pos = { -4.119, 13.682, 1.123 } },
			{ name = "LeftLeg_Crystals", parent = "LeftLeg", pos = { -4.119, 13.682, 1.123 } },
			{ name = "RightLeg", parent = "Torso", pos = { 4.119, 13.682, 1.123 } },
			{ name = "RightLeg_Crystals", parent = "RightLeg", pos = { 4.119, 13.682, 1.123 } },
		},
	},
	lava_titan = {
		height = 56,
		breath = 4.2,
		toeLift = 0.024,
		joints = {
			{ name = "Torso", parent = nil, pos = { 0, 23.026, 0.868 } },
			{ name = "Core", parent = "Torso", pos = { 0, 23.026, 0.868 } },
			{ name = "Torso_Lava", parent = "Torso", pos = { 0, 23.026, 0.868 } },
			{ name = "Head", parent = "Torso", pos = { 0, 42.023, -1.076 } },
			{ name = "Jaw", parent = "Head", pos = { 0, 42.023, -3.826 } },
			{ name = "Eyes", parent = "Head", pos = { 0, 42.023, -1.076 } },
			{ name = "Head_Lava", parent = "Head", pos = { 0, 42.023, -1.076 } },
			{ name = "Jaw_Lava", parent = "Jaw", pos = { 0, 42.023, -3.826 } },
			{ name = "LeftArm", parent = "Torso", pos = { -9.2, 36.913, 0.521 } },
			{ name = "LeftArm_Lava", parent = "LeftArm", pos = { -9.2, 36.913, 0.521 } },
			{ name = "LeftForearm", parent = "LeftArm", pos = { -14.581, 26.845, 0.174 } },
			{ name = "LeftForearm_Lava", parent = "LeftForearm", pos = { -14.581, 26.845, 0.174 } },
			{ name = "RightArm", parent = "Torso", pos = { 9.2, 36.913, 0.521 } },
			{ name = "RightArm_Lava", parent = "RightArm", pos = { 9.2, 36.913, 0.521 } },
			{ name = "RightForearm", parent = "RightArm", pos = { 14.581, 26.845, 0.174 } },
			{ name = "RightForearm_Lava", parent = "RightForearm", pos = { 14.581, 26.845, 0.174 } },
			{ name = "LeftLeg", parent = "Torso", pos = { -3.819, 22.158, 1.042 } },
			{ name = "LeftLeg_Lava", parent = "LeftLeg", pos = { -3.819, 22.158, 1.042 } },
			{ name = "RightLeg", parent = "Torso", pos = { 3.819, 22.158, 1.042 } },
			{ name = "RightLeg_Lava", parent = "RightLeg", pos = { 3.819, 22.158, 1.042 } },
		},
	},
	frost_guardian = {
		height = 70,
		breath = 4.6,
		toeLift = 0.03,
		joints = {
			{ name = "Torso", parent = nil, pos = { 0, 28.539, 1.202 } },
			{ name = "Core", parent = "Torso", pos = { 0, 28.539, 1.202 } },
			{ name = "Torso_Ice", parent = "Torso", pos = { 0, 28.539, 1.202 } },
			{ name = "Cloak", parent = "Torso", pos = { 0, 49.067, 1.502 } },
			{ name = "Head", parent = "Torso", pos = { 0, 49.019, -9.1 } },
			{ name = "Jaw", parent = "Head", pos = { 0, 47.673, -11.568 } },
			{ name = "Eyes", parent = "Head", pos = { 0, 49.019, -9.1 } },
			{ name = "LeftArm", parent = "Torso", pos = { -10.414, 47.064, -3.004 } },
			{ name = "LeftForearm", parent = "LeftArm", pos = { -15.621, 34.647, 0.601 } },
			{ name = "RightArm", parent = "Torso", pos = { 10.414, 47.064, -3.004 } },
			{ name = "RightForearm", parent = "RightArm", pos = { 15.621, 34.647, 0.601 } },
			{ name = "RightForearm_Ice", parent = "RightForearm", pos = { 15.621, 34.647, 0.601 } },
			{ name = "LeftLeg", parent = "Torso", pos = { -3.805, 28.038, 2.203 } },
			{ name = "LeftLeg_Ice", parent = "LeftLeg", pos = { -3.805, 28.038, 2.203 } },
			{ name = "RightLeg", parent = "Torso", pos = { 3.805, 28.038, 2.203 } },
			{ name = "RightLeg_Ice", parent = "RightLeg", pos = { 3.805, 28.038, 2.203 } },
		},
	},
	-- its front legs are the arms, so four feet stand on the ground
	blight_hydra = {
		height = 80,
		breath = 4.4,
		legs = { "LeftLeg", "RightLeg", "LeftArm", "RightArm" },
		joints = {
			{ name = "Torso", parent = nil, pos = { 0, 15.917, 9.041 } },
			{ name = "Core", parent = "Torso", pos = { 0, 15.917, 9.041 } },
			{ name = "Torso_Sacs", parent = "Torso", pos = { 0, 15.917, 9.041 } },
			{ name = "Neck", parent = "Torso", pos = { 0, 23.954, -2.009 } },
			{ name = "Neck_Sacs", parent = "Neck", pos = { 0, 23.954, -2.009 } },
			{ name = "NeckTop", parent = "Neck", pos = { 1.507, 46.934, 8.288 } },
			{ name = "NeckTop_Sacs", parent = "NeckTop", pos = { 1.507, 46.934, 8.288 } },
			{ name = "Head", parent = "NeckTop", pos = { -0.289, 63.222, -7.433 } },
			{ name = "Eyes", parent = "Head", pos = { -0.289, 63.222, -7.433 } },
			{ name = "Head_Sacs", parent = "Head", pos = { -0.289, 63.222, -7.433 } },
			{ name = "Jaw", parent = "Head", pos = { -1.968, 62.062, -8.627 } },
			{ name = "Neck1", parent = "Torso", pos = { -16.073, 17.926, -2.009 } },
			{ name = "Neck1_Sacs", parent = "Neck1", pos = { -16.073, 17.926, -2.009 } },
			{ name = "Head1", parent = "Neck1", pos = { -32.147, 28.349, -0.628 } },
			{ name = "Head1_Sacs", parent = "Head1", pos = { -32.147, 28.349, -0.628 } },
			{ name = "Neck2", parent = "Torso", pos = { -9.041, 22.447, -4.018 } },
			{ name = "Neck2_Sacs", parent = "Neck2", pos = { -9.041, 22.447, -4.018 } },
			{ name = "Head2", parent = "Neck2", pos = { -17.706, 41.597, 4.646 } },
			{ name = "Head2_Sacs", parent = "Head2", pos = { -17.706, 41.597, 4.646 } },
			{ name = "Neck3", parent = "Torso", pos = { 9.041, 22.447, -4.018 } },
			{ name = "Neck3_Sacs", parent = "Neck3", pos = { 9.041, 22.447, -4.018 } },
			{ name = "Head3", parent = "Neck3", pos = { 19.966, 37.076, 2.763 } },
			{ name = "Head3_Sacs", parent = "Head3", pos = { 19.966, 37.076, 2.763 } },
			{ name = "Neck4", parent = "Torso", pos = { 16.073, 17.424, -3.014 } },
			{ name = "Neck4_Sacs", parent = "Neck4", pos = { 16.073, 17.424, -3.014 } },
			{ name = "Head4", parent = "Neck4", pos = { 33.403, 24.394, -4.772 } },
			{ name = "Head4_Sacs", parent = "Head4", pos = { 33.403, 24.394, -4.772 } },
			{ name = "LeftArm", parent = "Torso", pos = { -11.05, 13.406, -7.032 } },
			{ name = "LeftForearm", parent = "LeftArm", pos = { -24.11, 16.42, -9.041 } },
			{ name = "LeftLeg", parent = "Torso", pos = { -10.046, 13.406, 11.05 } },
			{ name = "RightArm", parent = "Torso", pos = { 11.05, 13.406, -7.032 } },
			{ name = "RightForearm", parent = "RightArm", pos = { 24.11, 16.42, -9.041 } },
			{ name = "RightLeg", parent = "Torso", pos = { 10.046, 13.406, 11.05 } },
			{ name = "Tail", parent = "Torso", pos = { 0, 12.904, 16.073 } },
			{ name = "TailTip", parent = "Tail", pos = { -9.789, 7.583, 36.694 } },
			{ name = "Tail_Sacs", parent = "Tail", pos = { 0, 12.904, 16.073 } },
		},
	},
	-- it floats: what hangs free of its body stays where it is while the body moves, as feet do
	star_warden = {
		height = 90,
		breath = 5,
		legs = { "Sword1", "Sword2", "Sword3", "Sword4", "Sword5", "Sword6", "Halo" },
		joints = {
			{ name = "Torso", parent = nil, pos = { 0, 35.325, 1.59 } },
			{ name = "Core", parent = "Torso", pos = { 0, 46.806, -3.179 } },
			{ name = "Torso_Light", parent = "Torso", pos = { 0, 35.325, 1.59 } },
			{ name = "Trail", parent = "Torso", pos = { 0, 32.676, 1.59 } },
			{ name = "Trail_Light", parent = "Trail", pos = { 0, 32.676, 1.59 } },
			{ name = "Orbit", parent = "Torso", pos = { 0, 20.753, 3.179 } },
			{ name = "Halo", parent = "Torso", pos = { 0, 68.001, 4.416 } },
			{ name = "Halo2", parent = "Torso", pos = { 0, 68.001, 5.829 } },
			{ name = "Halo_Light", parent = "Halo", pos = { 0, 68.001, 4.416 } },
			{ name = "Head", parent = "Torso", pos = { 0, 63.055, -1.855 } },
			{ name = "Jaw", parent = "Head", pos = { 0, 63.585, -6.094 } },
			{ name = "Eyes", parent = "Head", pos = { 0, 63.055, -1.855 } },
			{ name = "Head_Light", parent = "Head", pos = { 0, 63.055, -1.855 } },
			{ name = "LeftArm", parent = "Torso", pos = { -12.894, 53.871, 0.353 } },
			{ name = "LeftArm_Light", parent = "LeftArm", pos = { -12.894, 53.871, 0.353 } },
			{ name = "LeftForearm", parent = "LeftArm", pos = { -21.725, 43.627, 1.766 } },
			{ name = "LeftForearm_Light", parent = "LeftForearm", pos = { -21.725, 43.627, 1.766 } },
			{ name = "LeftGuard", parent = "Torso", pos = { -8.655, 42.39, -1.943 } },
			{ name = "RightArm", parent = "Torso", pos = { 12.894, 53.871, 0.353 } },
			{ name = "RightArm_Light", parent = "RightArm", pos = { 12.894, 53.871, 0.353 } },
			{ name = "RightForearm", parent = "RightArm", pos = { 21.725, 43.627, 1.766 } },
			{ name = "RightForearm_Light", parent = "RightForearm", pos = { 21.725, 43.627, 1.766 } },
			{ name = "RightGuard", parent = "Torso", pos = { 8.655, 42.39, -1.943 } },
			{ name = "Sword1", parent = "Torso", pos = { -30.742, 67.994, 29.447 } },
			{ name = "Sword1_Light", parent = "Sword1", pos = { -30.742, 67.994, 29.447 } },
			{ name = "Sword2", parent = "Torso", pos = { 30.742, 65.875, 29.447 } },
			{ name = "Sword2_Light", parent = "Sword2", pos = { 30.742, 65.875, 29.447 } },
			{ name = "Sword3", parent = "Torso", pos = { -42.148, 59.557, 7.69 } },
			{ name = "Sword3_Light", parent = "Sword3", pos = { -42.148, 59.557, 7.69 } },
			{ name = "Sword4", parent = "Torso", pos = { 42.148, 57.437, 7.69 } },
			{ name = "Sword4_Light", parent = "Sword4", pos = { 42.148, 57.437, 7.69 } },
			{ name = "Sword5", parent = "Torso", pos = { -33.521, 34.896, -26.361 } },
			{ name = "Sword5_Light", parent = "Sword5", pos = { -33.521, 34.896, -26.361 } },
			{ name = "Sword6", parent = "Torso", pos = { 33.521, 32.777, -26.361 } },
			{ name = "Sword6_Light", parent = "Sword6", pos = { 33.521, 32.777, -26.361 } },
		},
	},
	alien_merchant = {
		height = 7,
		joints = {
			{ name = "Torso", parent = nil, pos = { 0, 2.804, 0.097 } },
			{ name = "Torso_Trim", parent = "Torso", pos = { 0, 2.804, 0.097 } },
			{ name = "Head", parent = "Torso", pos = { 0, 4.834, -0.841 } },
			{ name = "Eyes", parent = "Head", pos = { 0, 4.834, -0.841 } },
			{ name = "RightArm", parent = "Torso", pos = { 0.793, 4.467, -0.603 } },
			{ name = "RightForearm", parent = "RightArm", pos = { 1.209, 3.5, -0.429 } },
			{ name = "RightForearm_Trim", parent = "RightForearm", pos = { 1.209, 3.5, -0.429 } },
			{ name = "LeftArm", parent = "Torso", pos = { -0.793, 4.467, -0.603 } },
			{ name = "LeftForearm", parent = "LeftArm", pos = { -1.373, 3.5, -0.255 } },
			{ name = "LeftForearm_Trim", parent = "LeftForearm", pos = { -1.373, 3.5, -0.255 } },
			{ name = "LeftLeg", parent = "Torso", pos = { -0.29, 2.804, 0.097 } },
			{ name = "LeftLeg_Trim", parent = "LeftLeg", pos = { -0.29, 2.804, 0.097 } },
			{ name = "RightLeg", parent = "Torso", pos = { 0.29, 2.804, 0.097 } },
			{ name = "RightLeg_Trim", parent = "RightLeg", pos = { 0.29, 2.804, 0.097 } },
		},
	},
}

BossRig.models.rift_leviathan = LeviathanRig.model

local FIELDS = { "rx", "ry", "rz", "px", "py", "pz" }
local LEGS = { "LeftLeg", "RightLeg" }

-- The attack timeline, in seconds relative to the moment the attack lands.
BossRig.STRIKE = 0.18 -- the blow itself
BossRig.HOLD = 0.35 -- held after landing
BossRig.RECOVER = 1.6 -- back to rest
BossRig.ROAR = 2
BossRig.STAGGER = 1.1

local function smooth(t)
	t = math.clamp(t, 0, 1)
	return t * t * (3 - 2 * t)
end

-- a + (b - a) * w, over the joints of both
function BossRig.blend(a, b, w)
	local out = {}
	for _, pose in { a, b } do
		for name in pose do
			if not out[name] then
				local from, to, joint = a[name] or {}, b[name] or {}, {}
				for _, f in FIELDS do
					joint[f] = (from[f] or 0) + ((to[f] or 0) - (from[f] or 0)) * w
				end
				out[name] = joint
			end
		end
	end
	return out
end

-- a + b * w
function BossRig.add(a, b, w)
	local out = {}
	for _, pose in { a, b } do
		for name in pose do
			if not out[name] then
				local from, extra, joint = a[name] or {}, b[name] or {}, {}
				for _, f in FIELDS do
					joint[f] = (from[f] or 0) + (extra[f] or 0) * (w or 1)
				end
				out[name] = joint
			end
		end
	end
	return out
end

-- A pose's rotation as a matrix: CFrame.Angles order, X then Y then Z.
local function rotation(joint)
	local x, y, z = math.rad(joint.rx or 0), math.rad(joint.ry or 0), math.rad(joint.rz or 0)
	local cx, sx, cy, sy, cz, sz = math.cos(x), math.sin(x), math.cos(y), math.sin(y), math.cos(z), math.sin(z)
	return {
		{ cy * cz, -cy * sz, sy },
		{ cx * sz + sx * sy * cz, cx * cz - sx * sy * sz, -sx * cy },
		{ sx * sz - cx * sy * cz, sx * cz + cx * sy * sz, cx * cy },
	}
end

local function jointOf(data, name)
	for _, joint in data.joints do
		if joint.name == name then
			return joint
		end
	end
	return nil
end

-- The legs hang from the torso. Puts each one where its own pose would have it with the torso
-- still, by undoing the torso's whole transform about the torso joint, so the feet stay put.
-- kind: the model, for where its joints are.
function BossRig.plant(pose, kind)
	local torso = pose.Torso
	if not torso then
		return pose
	end
	local data = BossRig.models[kind]
	local out = table.clone(pose)
	local t = rotation(torso)
	local at = jointOf(data, "Torso").pos
	local move = { (torso.px or 0) * data.height, (torso.py or 0) * data.height, (torso.pz or 0) * data.height }
	for _, name in data.legs or LEGS do
		local joint, own = jointOf(data, name).pos, pose[name] or {}
		local r = rotation(own)
		local rel = { joint[1] - at[1], joint[2] - at[2], joint[3] - at[3] }
		local offset = { (own.px or 0) * data.height, (own.py or 0) * data.height, (own.pz or 0) * data.height }
		-- rotation: torso^-1 * own. offset: torso^-1 * (rel + own offset - torso offset) - rel
		local m, p = {}, {}
		for i = 1, 3 do
			m[i] = {}
			p[i] = -rel[i]
			for j = 1, 3 do
				m[i][j] = t[1][i] * r[1][j] + t[2][i] * r[2][j] + t[3][i] * r[3][j]
				p[i] += t[j][i] * (rel[j] + offset[j] - move[j])
			end
		end
		out[name] = {
			rx = math.deg(math.atan2(-m[2][3], m[3][3])),
			ry = math.deg(math.asin(math.clamp(m[1][3], -1, 1))),
			rz = math.deg(math.atan2(-m[1][2], m[1][1])),
			px = p[1] / data.height,
			py = p[2] / data.height,
			pz = p[3] / data.height,
		}
	end
	return out
end

-- Arms as a mirrored pair: rz is "outward" for both.
local function arms(pose, rx, rz, forearm)
	pose.RightArm = { rx = rx, rz = rz }
	pose.LeftArm = { rx = rx, rz = -rz }
	pose.RightForearm = { rx = forearm }
	pose.LeftForearm = { rx = forearm }
	return pose
end

-- Breathing, at rest. seconds: any running clock; period: of one breath.
function BossRig.breathe(seconds, period)
	local s = math.sin(seconds / period * 2 * math.pi)
	local pose = arms({}, 0, 2 + 2 * s, 5 + 3 * s)
	pose.Torso = { rx = 1.5 * s, py = 0.006 * s }
	pose.Head = { rx = -2 * s, ry = 4 * math.sin(seconds / period * 0.9) }
	pose.Jaw = { rx = -3 - 3 * s }
	return pose
end

-- Heavy steps. phase: radians, one full turn is two steps; amount: 0 standing .. 1 walking;
-- kind: the model.
function BossRig.walk(phase, amount, kind)
	local s, c = math.sin(phase), math.cos(phase)
	local lift = BossRig.models[kind].toeLift
	return BossRig.blend({}, {
		Torso = { rx = -5, ry = 6 * s, rz = 3.5 * c, py = -0.018 * s * s },
		Head = { ry = -6 * s, rz = -3 * c },
		-- elbows bent and arms a little out, so the hanging fists stay above the floor
		RightArm = { rx = -18 * s, rz = 3 },
		LeftArm = { rx = 18 * s, rz = -3 },
		RightForearm = { rx = 22 - 6 * s },
		LeftForearm = { rx = 22 + 6 * s },
		RightLeg = { rx = 24 * s, py = 0.02 * math.max(0, c) + lift * math.max(0, -s) },
		LeftLeg = { rx = -24 * s, py = 0.02 * math.max(0, -c) + lift * math.max(0, s) },
	}, amount)
end

-- The big attacks: the guardian roars with them.
BossRig.roars = { ground_slam = true, lava_wave = true, meteor_rain = true, winter_ring = true, white_breath = true, acid_pools = true, venom_sweep = true, eclipse = true, halo_saw = true, rift_breath = true, rift_shards = true, rift_roar = true }

-- Each attack: the wind-up it holds and the pose it strikes into.
local ATTACKS = {
	-- both arms up, then smash
	ground_slam = {
		windup = arms({ Torso = { rx = 15, py = 0.01 }, Head = { rx = 12 }, Jaw = { rx = -28 } }, 168, 16, 22),
		-- bent far enough over that the fists meet the ground (tests/boss_rig.spec.luau)
		strike = arms({ Torso = { rx = -40, py = -0.065 }, Head = { rx = 18 }, Jaw = { rx = -34 } }, 60, 8, 0),
	},
	-- draw the right arm back and throw
	shard_volley = {
		windup = {
			Torso = { rx = 8, ry = -38 },
			Head = { ry = 32 },
			Jaw = { rx = -14 },
			RightArm = { rx = -62, rz = 48 },
			RightForearm = { rx = 78 },
			LeftArm = { rx = 72, rz = -16 },
			LeftForearm = { rx = 18 },
		},
		strike = {
			Torso = { rx = -18, ry = 30, py = -0.025 },
			Head = { ry = -24, rx = 8 },
			Jaw = { rx = -30 },
			RightArm = { rx = 104, rz = 4 },
			RightForearm = { rx = 4 },
			LeftArm = { rx = -34, rz = -36 },
			LeftForearm = { rx = 30 },
		},
	},
	-- wound up to the right, swept across to the left
	lava_wave = {
		windup = {
			Torso = { rx = 6, ry = -55 },
			Head = { ry = 38 },
			Jaw = { rx = -24 },
			RightArm = { rx = 62, rz = 66 },
			RightForearm = { rx = 30 },
			LeftArm = { rx = 98, rz = 34 },
			LeftForearm = { rx = 40 },
		},
		strike = {
			Torso = { rx = -26, ry = 50, py = -0.04 },
			Head = { ry = -32, rx = 12 },
			Jaw = { rx = -38 },
			RightArm = { rx = 86, rz = -34 },
			RightForearm = { rx = 14 },
			LeftArm = { rx = 48, rz = -68 },
			LeftForearm = { rx = 22 },
		},
	},
	-- arms to the sky, head back, jaw open; the meteors fall as the arms come down
	meteor_rain = {
		windup = arms({ Torso = { rx = 12, py = 0.008 }, Head = { rx = 36 }, Jaw = { rx = -44 } }, 152, 40, 36),
		strike = arms({ Torso = { rx = -16, py = -0.03 }, Head = { rx = 24 }, Jaw = { rx = -40 } }, 82, 58, 18),
	},
	-- the blade over the head, then down in front: a long strip of ground breaks open
	glacier_cleave = {
		windup = {
			Torso = { rx = 16, ry = -14, py = 0.01 },
			Head = { rx = 8, ry = 10 },
			Jaw = { rx = -26 },
			RightArm = { rx = 162, rz = 16 },
			RightForearm = { rx = 26 },
			LeftArm = { rx = 34, rz = -34 },
			LeftForearm = { rx = 26 },
			Cloak = { rx = -8 },
		},
		strike = {
			Torso = { rx = -32, ry = 12, py = -0.07 },
			Head = { rx = 18, ry = -8 },
			Jaw = { rx = -36 },
			RightArm = { rx = 54, rz = -4 },
			RightForearm = { rx = 6 },
			LeftArm = { rx = -30, rz = -34 },
			LeftForearm = { rx = 24 },
			Cloak = { rx = 18 },
		},
	},
	-- drives the blade into the ground at its own feet: the ice rises in a ring further out
	winter_ring = {
		windup = {
			Torso = { rx = 12, py = 0.012 },
			Head = { rx = -10 },
			Jaw = { rx = -14 },
			RightArm = { rx = 84, rz = 10 },
			RightForearm = { rx = 34 },
			LeftArm = { rx = 96, rz = -8 },
			LeftForearm = { rx = 44 },
			Cloak = { rx = -6 },
		},
		strike = {
			Torso = { rx = -20, py = -0.085 },
			Head = { rx = -8 },
			Jaw = { rx = -34 },
			RightArm = { rx = 30, rz = -12 },
			RightForearm = { rx = 8 },
			LeftArm = { rx = 44, rz = 14 },
			LeftForearm = { rx = 30 },
			Cloak = { rx = 11 },
		},
	},
	-- head back to draw breath, then a cone of white cold from the open jaw
	white_breath = {
		windup = {
			Torso = { rx = 18, py = 0.01 },
			Head = { rx = 26 },
			Jaw = { rx = -6 },
			RightArm = { rx = -14, rz = 34 },
			RightForearm = { rx = 30 },
			LeftArm = { rx = -14, rz = -34 },
			LeftForearm = { rx = 30 },
			Cloak = { rx = -8 },
		},
		strike = {
			Torso = { rx = -24, py = -0.03 },
			Head = { rx = 20 },
			Jaw = { rx = -46 },
			RightArm = { rx = -12, rz = 48 },
			RightForearm = { rx = 34 },
			LeftArm = { rx = -12, rz = -48 },
			LeftForearm = { rx = 34 },
			Cloak = { rx = 26 },
		},
	},
}

-- Attacks that take longer than one blow have functions of their own, with the same (u, lead, zones).
local LONG = table.clone(LeviathanRig.attacks)

-- The pose of an attack u seconds from landing (negative before it) and how far it replaces the
-- idle pose (0..1). lead: how long before landing the warning began; zones: what it marks on the ground, for
-- one whose body does not turn. nil outside the attack.
function BossRig.attack(kind, u, lead, zones)
	if LONG[kind] then
		return LONG[kind](u, lead, zones)
	end
	local attack = ATTACKS[kind]
	if not attack or u < -lead or u > BossRig.RECOVER then
		return nil
	end
	local weight = math.min(smooth((u + lead) / 0.3), 1 - smooth((u - BossRig.HOLD) / (BossRig.RECOVER - BossRig.HOLD)))
	if u < -BossRig.STRIKE then
		-- anticipation: quickly up, then a slow last stretch with a shudder
		local t = (u + lead) / math.max(lead - BossRig.STRIKE, 0.01)
		local pose = BossRig.blend({}, attack.windup, math.sin(math.clamp(t, 0, 1) * math.pi / 2))
		if t > 0.6 then
			pose = BossRig.add(pose, { Torso = { rz = 1.2 * math.sin(u * 45) }, Head = { rz = 2 * math.sin(u * 52) } }, 1)
		end
		return pose, weight
	elseif u < 0 then
		local t = 1 + u / BossRig.STRIKE
		return BossRig.blend(attack.windup, attack.strike, t * t), weight
	end
	-- the impact shakes, then the pose is let go by the weight
	local shake = math.max(0, 1 - u / BossRig.HOLD)
	return BossRig.add(attack.strike, { Torso = { py = -0.012 * math.abs(math.sin(u * 30)) } }, shake), weight
end

-- 0 -> 1 over `rise`, held, then back to 0 over `fall`, inside [0, length].
local function envelope(age, length, rise, fall)
	if age <= 0 or age >= length then
		return 0
	end
	return math.min(smooth(age / rise), smooth((length - age) / fall))
end

-- The roar on arrival.
function BossRig.roar(age)
	local w = envelope(age, BossRig.ROAR, 0.35, 0.6)
	if w == 0 then
		return nil
	end
	local tremble = math.sin(age * 40)
	local pose = arms({ Torso = { rx = 9 }, Head = { rx = 30, rz = 2 * tremble }, Jaw = { rx = -44 + 4 * tremble } }, 24, 42, 36)
	return pose, w
end

-- Knocked back when its health drops past a threshold.
function BossRig.stagger(age)
	local w = envelope(age, BossRig.STAGGER, 0.12, 0.8)
	if w == 0 then
		return nil
	end
	return arms({ Torso = { rx = 22, ry = 13, pz = 0.02 }, Head = { rx = -26, rz = 10 }, Jaw = { rx = -22 } }, -24, 26, 40), w
end

-- The Blight Hydra: four planted legs (the front ones are the arms), five necks and a tail.
-- Necks from its own right to its left; each has a lower and an upper joint.
local NECKS = {
	{ "Neck4", "Head4" }, { "Neck3", "Head3" }, { "Neck", "NeckTop" }, { "Neck2", "Head2" }, { "Neck1", "Head1" },
}
local REACH = { 0.15, 0.85, 1, 1, 0.55 } -- the outer heads hang low already: they dip less
local SWEEP = { 14, 7, 0, -7, -14 } -- how far each neck stands to the side: fans the heads out

-- low, top: { rx, ry, rz } of the two joints
local function neck(pose, i, low, top)
	pose[NECKS[i][1]] = { rx = low[1], ry = low[2], rz = low[3] }
	pose[NECKS[i][2]] = { rx = top[1], ry = top[2], rz = top[3] }
end

function BossRig.hydraIdle(seconds)
	local s = math.sin(seconds / 4.4 * 2 * math.pi)
	local pose = { Torso = { rx = 0.8 * s, py = 0.004 * s }, Head = { rx = -2 * s }, Jaw = { rx = -4 - 4 * s } }
	for i in NECKS do
		-- never in step with each other
		local a, b = math.sin(seconds * 0.9 + i * 1.9), math.sin(seconds * 0.7 + i * 2.7)
		neck(pose, i, { 3 * a, 0, 3 * b }, { -4 * b, 5 * a, 3 * a })
	end
	pose.Tail = { ry = 7 * math.sin(seconds * 0.6) }
	pose.TailTip = { ry = 12 * math.sin(seconds * 0.6 - 0.9) }
	return pose
end

-- Crawling: the legs in crossed pairs, the body low and swaying.
local LIFT = 0.016
function BossRig.hydraWalk(phase)
	local s, c = math.sin(phase), math.cos(phase)
	local function leg(sign)
		return { rx = 8 * sign * s, py = 0.03 * math.max(0, sign * c) + LIFT * math.abs(s) }
	end
	return {
		Torso = { ry = 3 * s, rz = 1.5 * c, py = -0.01 },
		RightArm = leg(1), LeftLeg = leg(1), LeftArm = leg(-1), RightLeg = leg(-1),
		Neck = { rz = -3 * c, rx = 2 * s }, Tail = { ry = -8 * s }, TailTip = { ry = -10 * s },
	}
end

local function all(torso, head, jaw, low, top, spread, tail)
	local pose = { Torso = torso, Head = head, Jaw = jaw, Tail = tail, TailTip = tail }
	for i in NECKS do
		local k = if low < 0 then REACH[i] else 1
		neck(pose, i, { low * k, 0, SWEEP[i] * spread }, { top * k, 0, SWEEP[i] * spread * 0.5 })
	end
	return pose
end

local HYDRA_ATTACKS = {
	-- heads drawn back over the body, throats out, then all emptied forward
	acid_pools = {
		windup = all({ rx = 7, py = 0.012 }, { rx = 24 }, { rx = -4 }, 14, 16, 0.3, { rx = -8 }),
		strike = all({ rx = -9, py = -0.02 }, { rx = -2 }, { rx = -30 }, -20, -16, 0.6, { rx = 4 }),
	},
	-- every neck bent to its right, then across to its left
	venom_sweep = {
		windup = all({ rx = 3, ry = -16 }, { ry = -22, rx = 4 }, { rx = -10 }, 2, -6, 0.2, { ry = 16 }),
		strike = all({ rx = -5, ry = 16, py = -0.012 }, { ry = 22 }, { rx = -30 }, -14, -12, 0.2, { ry = -16 }),
	},
}
for name, turn in { windup = -26, strike = 26 } do
	for i in NECKS do
		HYDRA_ATTACKS.venom_sweep[name][NECKS[i][1]].ry = turn
		HYDRA_ATTACKS.venom_sweep[name][NECKS[i][2]].ry = turn * 0.8
	end
end

-- The five bites land one after another from its right to its left, GAP seconds apart.
BossRig.HYDRA_GAP = 0.3
local BITE = { -- lower and upper joint when the head is down: { rx, ry, rz }
	{ { -32, 0, 0 }, { 30, 0, 0 } }, { { -88, 0, 0 }, { 30, 0, 0 } }, { { -96, 0, 0 }, { 27, 0, 0 } },
	{ { -92, 0, 0 }, { 27, 0, 0 } }, { { -68, 0, 0 }, { 18, 0, 0 } },
}
-- u: seconds from the first bite. Pose and weight, nil outside, like BossRig.attack.
function BossRig.hydraBites(u, lead)
	if u < -lead or u > 2.2 then
		return nil
	end
	local pose = { Torso = { rx = -4, py = -0.02 }, Head = {}, Jaw = {}, Tail = { rx = -4 } }
	for i in NECKS do
		local v = u - (i - 1) * BossRig.HYDRA_GAP -- seconds from this head's own bite
		local back = smooth((u + lead) / 0.5) * (1 - smooth((v + 0.22) / 0.2)) -- drawn back
		local down = smooth((v + 0.2) / 0.2) * (1 - smooth((v - 0.25) / 0.6))
		local low, top = BITE[i][1], BITE[i][2]
		neck(pose, i,
			{ 16 * back + low[1] * down, 0, low[3] * down },
			{ 18 * back + top[1] * down, 0, top[3] * down })
		if i == 3 then
			pose.Head = { rx = 10 * back + 26 * down }
			pose.Jaw = { rx = -26 * back - 6 * down }
		end
	end
	return pose, math.min(smooth((u + lead) / 0.3), 1 - smooth((u - 1.6) / 0.6))
end

-- The spray crosses from its right to its left in SWEEP_TIME seconds from landing on.
BossRig.HYDRA_SWEEP_TIME = 1.2
function BossRig.hydraSweep(u, lead)
	local time = BossRig.HYDRA_SWEEP_TIME
	if u < -lead or u > time + 0.8 then
		return nil
	end
	local a = HYDRA_ATTACKS.venom_sweep
	local pose = BossRig.blend(a.windup, a.strike, smooth(u / time))
	return pose, math.min(smooth((u + lead) / 0.6), 1 - smooth((u - time) / 0.8))
end

-- The arrival and the blow it takes when its health drops, for a body with a tail behind it.
function BossRig.hydraRoar(age)
	local w = envelope(age, BossRig.ROAR, 0.35, 0.6)
	if w == 0 then
		return nil
	end
	local tremble = math.sin(age * 40)
	local pose = all({ rx = 6, py = 0.01 }, { rx = 20, rz = 2 * tremble }, { rx = -24 + 3 * tremble }, 8, 10, 0.9, { rx = -9 })
	return pose, w
end

function BossRig.hydraStagger(age)
	local w = envelope(age, BossRig.STAGGER, 0.12, 0.8)
	if w == 0 then
		return nil
	end
	return all({ rx = 7, ry = 9, pz = 0.02 }, { rx = -16, rz = 14 }, { rx = -20 }, 20, 14, -0.5, { rx = -10, ry = -10 }), w
end
ATTACKS.acid_pools = HYDRA_ATTACKS.acid_pools
LONG.hydra_bites, LONG.venom_sweep = BossRig.hydraBites, BossRig.hydraSweep

-- The Star Warden: no legs, it floats. Its six swords and the great halo hang free of the body, so they
-- are in `legs`: BossRig.plant keeps them where their own pose puts them, whatever the torso does.
-- Swords in the order of the clock, from the front round its right side to the back and on to the front.
-- reach: from the joint down to the point, in studs; turn: brings the flat of the blade to face outward.
local WARDEN = "star_warden"
local SWORDS = {
	{ name = "Sword6", reach = 13.3, turn = -30 }, { name = "Sword4", reach = 15.3, turn = -58.8 }, { name = "Sword2", reach = 18.8, turn = 26.4 },
	{ name = "Sword1", reach = 18.8, turn = -26.4 }, { name = "Sword3", reach = 15.3, turn = 58.8 }, { name = "Sword5", reach = 13.3, turn = 30 },
}

-- Puts a sword upright on a circle round the Warden. angle: degrees from its front to its right; tip: the
-- height of the point over the ground; edge: turned with its edge outward instead of its flat.
local function sword(pose, i, angle, radius, tip, edge)
	local data = BossRig.models[WARDEN]
	local s = SWORDS[i]
	local at = jointOf(data, s.name).pos
	local a = math.rad(angle)
	pose[s.name] = {
		px = (math.sin(a) * radius - at[1]) / data.height,
		py = (tip + s.reach - at[2]) / data.height,
		pz = (-math.cos(a) * radius - at[3]) / data.height,
		ry = (math.deg(math.atan2(at[1], -at[3])) - angle + s.turn + (if edge then 90 else 0) + 180) % 360 - 180,
	}
end

function BossRig.wardenIdle(seconds, period)
	local s = math.sin(seconds / period * 2 * math.pi)
	local slow = math.sin(seconds * 0.35)
	local pose = arms({}, 3 * s, 4 + 3 * s, 8 + 4 * s)
	pose.Torso = { rx = 1.2 * s, py = 0.022 + 0.012 * s }
	pose.Head = { rx = -2 * s, ry = 5 * math.sin(seconds * 0.5) }
	pose.Jaw = { rx = -2 - 2 * s }
	pose.Core = { rz = 25 * slow, ry = 12 * s }
	pose.Orbit = { ry = 38 * slow }
	pose.Trail = { rx = -3 + 3 * math.sin(seconds * 0.9), ry = 14 * math.sin(seconds * 0.6) }
	pose.Halo = { rz = 7 * slow, py = 0.022 + 0.008 * s }
	pose.Halo2 = { rz = -14 * slow }
	for i, w in SWORDS do
		-- one after another, like a slow wave round it
		pose[w.name] = { py = 0.02 + 0.014 * math.sin(seconds * 1.1 - i * math.pi / 3), ry = 6 * math.sin(seconds * 0.7 - i) }
	end
	return pose
end

-- It glides, leaning forward, with the trail, the arms and the swords behind.
function BossRig.wardenWalk(phase)
	local s, c = math.sin(phase), math.cos(phase)
	local pose = arms({}, -16 + 3 * s, 10, 22)
	pose.Torso = { rx = -9, rz = 2 * s, py = 0.03 + 0.006 * c }
	pose.Head = { rx = 7, rz = -2 * s }
	pose.Trail = { rx = -16 + 3 * c, ry = 8 * s }
	pose.Orbit = { rx = 6, ry = 12 * s }
	pose.Halo = { py = 0.02, pz = -0.03 }
	for i, w in SWORDS do
		pose[w.name] = { rx = -9, py = 0.03 + 0.008 * math.sin(phase - i), pz = 0.02 }
	end
	return pose
end

-- The lower arms open the cage (1) or press it shut (-0.2).
local function guards(pose, open)
	pose.LeftGuard = { ry = 62 * open, rz = -14 * open }
	pose.RightGuard = { ry = -62 * open, rz = 14 * open }
	return pose
end

-- u seconds after `from`, as 0..1 over `time`
local function ramp(u, from, time)
	return smooth((u - from) / time)
end

local RAISED = arms({ Torso = { rx = 9, py = 0.05 }, Head = { rx = 12 }, Jaw = { rx = -12 }, Trail = { rx = 8 } }, 140, 34, 26)
local LOWERED = arms({ Torso = { rx = -14, py = 0.03 }, Head = { rx = 8 }, Jaw = { rx = -24 }, Trail = { rx = 10 } }, 52, 40, 14)

-- Six swords stab the ground all round it like the marks of a clock, then again half a step further.
BossRig.CLOCK_GAP = 1.1 -- seconds from the first blow to the second
local CLOCK = { 30, 90, 150, 210, 270, 330 }
local function starClock(u, lead)
	local gap = BossRig.CLOCK_GAP
	if u < -lead or u > gap + 1.4 then
		return nil
	end
	-- 1 while the swords are up, 0 while they stand in the ground
	local up = if u < 0.4 then 1 - math.clamp((u + BossRig.STRIKE) / BossRig.STRIKE, 0, 1) ^ 2
		else ramp(u, 0.4, 0.3) * (1 - math.clamp((u - gap + BossRig.STRIKE) / BossRig.STRIKE, 0, 1) ^ 2)
	local turn = 30 * ramp(u, 0.5, gap - 0.5 - BossRig.STRIKE)
	local pose = guards(BossRig.blend(LOWERED, RAISED, up), 0)
	for i, angle in CLOCK do
		sword(pose, i, angle + turn, 26, -5 + 21 * up, true)
	end
	pose.Halo = { rz = 30 * (1 - up), py = 0.03 }
	return pose, math.min(ramp(u, -lead, 0.6), 1 - ramp(u, gap + 0.5, 0.9))
end

-- It curls round the star behind a ring of planted swords, then opens the cage: the light hits everything
-- that does not stand in the shadow of a blade.
BossRig.ECLIPSE_LEAD = 2.5
BossRig.ECLIPSE_RING = 32 -- studs from its middle to the swords
local CURLED = guards(arms({ Torso = { rx = -20, py = 0.01 }, Head = { rx = -16 }, Jaw = { rx = 0 }, Trail = { rx = 14 }, Core = { rz = -45 } }, 62, -22, 58), -0.2)
-- the big hands close over the cage
CURLED.RightArm, CURLED.RightForearm = { rx = 34, ry = 34, rz = -6 }, { rx = 42, ry = 52 }
CURLED.LeftArm, CURLED.LeftForearm = { rx = 34, ry = -34, rz = 6 }, { rx = 42, ry = -52 }
local OPEN = guards(arms({ Torso = { rx = 13, py = 0.06 }, Head = { rx = 18 }, Jaw = { rx = -30 }, Trail = { rx = 6 }, Core = { rz = 45 } }, 26, 82, 24), 1)
local function eclipse(u, lead)
	if u < -lead or u > 1.9 then
		return nil
	end
	local open = math.clamp((u + BossRig.STRIKE) / BossRig.STRIKE, 0, 1) ^ 2
	local pose = BossRig.blend(CURLED, OPEN, open)
	if u < 0 then -- the star strains against the cage
		pose = BossRig.add(pose, { Torso = { rz = 1.4 * math.sin(u * 45) }, Head = { rz = 2 * math.sin(u * 52) } }, ramp(u, -lead + 0.8, lead - 0.8))
	end
	local down = math.clamp((u + lead - 0.55) / 0.25, 0, 1) ^ 2 -- planted long before the light comes
	for i, angle in CLOCK do
		sword(pose, i, angle, BossRig.ECLIPSE_RING, 14 - 19 * down)
	end
	pose.Halo = { rz = -20 + 60 * open, py = 0.03 }
	return pose, math.min(ramp(u, -lead, 0.5), 1 - ramp(u, 0.8, 1.1))
end

-- The great halo drops in front of it and rolls out like a saw, across, and back along another lane.
-- The way: angle from its front to its right, distance. Straight from point to point at SAW_SPEED.
BossRig.SAW_SPEED = 90 -- studs a second
BossRig.SAW_PATH = { { 0, 30 }, { 0, 120 }, { -40, 120 }, { -40, 30 } }
local SAW_HIGH, SAW_RADIUS = 17.5, 15.6 -- of the hub when it rolls; the rays cut into the ground

-- Where the hub is after `gone` studs, and how long the whole way is.
local function sawAt(gone)
	local length, x, z = 0, nil, nil
	local path = BossRig.SAW_PATH
	for i = 1, #path - 1 do
		local a, b = math.rad(path[i][1]), math.rad(path[i + 1][1])
		local x0, z0 = math.sin(a) * path[i][2], -math.cos(a) * path[i][2]
		local x1, z1 = math.sin(b) * path[i + 1][2], -math.cos(b) * path[i + 1][2]
		local step = math.sqrt((x1 - x0) ^ 2 + (z1 - z0) ^ 2)
		if not x and (gone <= length + step or i == #path - 1) then
			local t = math.clamp((gone - length) / step, 0, 1)
			x, z = x0 + (x1 - x0) * t, z0 + (z1 - z0) * t
		end
		length += step
	end
	return x, z, length
end

local function haloSaw(u, lead)
	local _, _, length = sawAt(0)
	local time = length / BossRig.SAW_SPEED
	if u < -lead or u > time + 1 then
		return nil
	end
	local gone = math.clamp(u, 0, time) * BossRig.SAW_SPEED
	local x, z = sawAt(gone)
	local x0, z0 = sawAt(math.max(gone - 6, 0))
	local x1, z1 = sawAt(math.min(gone + 6, length))
	local data = BossRig.models[WARDEN]
	local at = jointOf(data, "Halo").pos
	-- up and forward over its head, then down on the lane
	local rise, drop = ramp(u, -lead, lead * 0.6), math.clamp((u + 0.3) / 0.3, 0, 1) ^ 2
	local raised = { 0, at[2] + 14, -14 }
	local hub = { raised[1] + (x - raised[1]) * drop, raised[2] + (SAW_HIGH - raised[2]) * drop, raised[3] + (z - raised[3]) * drop }
	local pose = BossRig.blend(RAISED, LOWERED, drop)
	guards(pose, 0)
	pose.RightArm, pose.RightForearm = { rx = 150 - 62 * drop, rz = 10 - 6 * drop }, { rx = 20 - 12 * drop }
	pose.LeftArm, pose.LeftForearm = { rx = 20, rz = -42 }, { rx = 40 }
	-- head and body follow the saw; ry turns to its left
	local look = -math.deg(math.atan2(x, -z)) * drop
	pose.Head.ry, pose.Torso.ry = look * 0.5, look * 0.5
	pose.Halo = {
		px = (hub[1] - at[1]) / data.height * rise, py = (hub[2] - at[2]) / data.height * rise, pz = (hub[3] - at[3]) / data.height * rise,
		ry = math.deg(math.atan2(-(z1 - z0), x1 - x0)) * rise,
		rz = (-math.deg(gone / SAW_RADIUS) - 540 * ramp(u, -lead * 0.7, lead * 0.7) + 180) % 360 - 180,
	}
	return pose, math.min(ramp(u, -lead, 0.35), 1 - ramp(u, time + 0.05, 0.95))
end

function BossRig.wardenRoar(age)
	local w = envelope(age, BossRig.ROAR, 0.35, 0.6)
	if w == 0 then
		return nil
	end
	local tremble = math.sin(age * 40)
	local pose = guards(arms({ Torso = { rx = 10, py = 0.05 }, Head = { rx = 20, rz = 2 * tremble }, Jaw = { rx = -28 + 3 * tremble }, Trail = { rx = 8 } }, 34, 62, 40), 1)
	pose.Halo, pose.Halo2 = { rz = 24, py = 0.04 }, { rz = -30 }
	for i, angle in CLOCK do -- the swords spring apart
		sword(pose, i, angle, 46, 30 + 2 * tremble)
	end
	return pose, w
end

-- Thrown back; for a moment it loses its hold of the swords and the halo.
function BossRig.wardenStagger(age)
	local w = envelope(age, BossRig.STAGGER, 0.12, 0.8)
	if w == 0 then
		return nil
	end
	local pose = guards(arms({ Torso = { rx = 20, ry = 12, py = 0.02, pz = 0.04 }, Head = { rx = -24, rz = 12 }, Jaw = { rx = -20 }, Trail = { rx = 14 } }, -14, 30, 46), 0.4)
	pose.Halo = { rz = 26, rx = 8, py = -0.01, pz = 0.05 }
	for i, s in SWORDS do
		pose[s.name] = { py = if i % 2 == 0 then -0.07 else -0.03, rx = if i % 2 == 0 then 16 else -12, rz = 14 }
	end
	return pose, w
end

LONG.star_clock, LONG.eclipse, LONG.halo_saw = starClock, eclipse, haloSaw

-- The moves between the attacks: breathe(seconds, period), walk(phase, amount, kind), roar(age), stagger(age).
local MOVES = { breathe = BossRig.breathe, walk = BossRig.walk, roar = BossRig.roar, stagger = BossRig.stagger }
local OWN_MOVES = {
	blight_hydra = { breathe = BossRig.hydraIdle, walk = BossRig.hydraWalk, roar = BossRig.hydraRoar, stagger = BossRig.hydraStagger },
	star_warden = { breathe = BossRig.wardenIdle, walk = BossRig.wardenWalk, roar = BossRig.wardenRoar, stagger = BossRig.wardenStagger },
	rift_leviathan = LeviathanRig.moves,
}
function BossRig.moves(kind)
	return OWN_MOVES[kind] or MOVES
end

-- The merchant: breathing, a slow glance to either side and the offering (right) hand.
function BossRig.merchant(seconds)
	local breath = math.sin(seconds * 1.7)
	local glance = math.sin(seconds * 0.45) ^ 3
	return {
		Torso = { rx = 1.2 * breath, py = 0.006 * breath },
		Head = { rx = -1.5 * breath, ry = 20 * glance },
		RightArm = { rx = 4 * math.sin(seconds * 0.9) },
		RightForearm = { rx = 6 * math.sin(seconds * 0.9 + 0.8) },
		LeftArm = { rz = -1.5 * breath },
	}
end

return BossRig
