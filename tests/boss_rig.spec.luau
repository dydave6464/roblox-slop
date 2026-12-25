-- The rig data matches the model JSON, and the poses do what the attacks need.
local fs = require("@lune/fs")
local serde = require("@lune/serde")
local roblox = require("@lune/roblox")

local BossRig = require("../src/shared/BossRig")

local LEAD = 1.5

-- the vertices of each part, in Roblox axes with the feet at the origin, from the GLB
local function vertices(name)
	local data = fs.readFile(`assets/models/{name}/{name}.glb`)
	local length = string.unpack("<I4", data, 13)
	local doc = serde.decode("json", string.sub(data, 21, 20 + length))
	local bin = 20 + length + 8
	local out = {}
	for _, node in doc.nodes do
		local t = node.translation or { 0, 0, 0 }
		local list = {}
		for _, prim in doc.meshes[node.mesh + 1].primitives do
			local accessor = doc.accessors[prim.attributes.POSITION + 1]
			local view = doc.bufferViews[accessor.bufferView + 1]
			local start = bin + (view.byteOffset or 0) + (accessor.byteOffset or 0)
			for i = 0, accessor.count - 1 do
				local x, y, z = string.unpack("<fff", data, start + i * (view.byteStride or 12) + 1)
				table.insert(list, roblox.Vector3.new(-(x + t[1]), y + t[2], -(z + t[3])))
			end
		end
		out[node.name] = list
	end
	return out
end

-- where the vertices of a part end up under a pose (as BossAnim joins them)
local function posed(kind, pose, part, list)
	local data = BossRig.models[kind]
	local joints = {}
	for _, joint in data.joints do
		joints[joint.name] = joint
	end
	local total = roblox.CFrame.identity
	local name = part
	while name do
		local joint, p = joints[name], pose[name]
		if p then
			local at = roblox.CFrame.new(joint.pos[1], joint.pos[2], joint.pos[3])
			local offset = roblox.CFrame.new((p.px or 0) * data.height, (p.py or 0) * data.height, (p.pz or 0) * data.height)
				* roblox.CFrame.Angles(math.rad(p.rx or 0), math.rad(p.ry or 0), math.rad(p.rz or 0))
			total = at * offset * at:Inverse() * total
		end
		name = joint.parent
	end
	local out = table.create(#list)
	for i, v in list do
		out[i] = total * v
	end
	return out
end

local function lowest(kind, pose, parts, only)
	local low = math.huge
	for part, list in parts do
		if string.match(part, only) then
			for _, v in posed(kind, pose, part, list) do
				low = math.min(low, v.Y)
			end
		end
	end
	return low
end

local STRIKES = {
	crystal_golem = { "ground_slam", "shard_volley" },
	lava_titan = { "lava_wave", "meteor_rain" },
	frost_guardian = { "glacier_cleave", "winter_ring", "white_breath" },
	blight_hydra = { "acid_pools", "hydra_bites", "venom_sweep" },
}

-- What stands on the ground; the hydra's front legs are its arms.
local FEET = { blight_hydra = { "LeftLeg", "RightLeg", "LeftForearm", "RightForearm" } }

-- How far the lowest point of the feet may be from the floor while walking: the long pointed shoes of
-- the Frost Guardian dip and rise more, and no single toeLift makes up for it.
local WALK = {
	crystal_golem = { -0.15, 0.85 },
	lava_titan = { -0.15, 0.85 },
	frost_guardian = { -0.5, 1.5 },
	blight_hydra = { -0.6, 1.15 },
}

local function parts(name)
	return serde.decode("json", fs.readFile(`assets/models/{name}/{name}.json`))
end

return function(t)
	t.describe("BossRig data", function()
		t.it("has every joint of each JSON, parents first", function()
			for name, data in BossRig.models do
				local json = parts(name)
				t.expect(data.height).toBe(json.height)
				local seen, count = {}, 0
				for _, joint in data.joints do
					local source = json.joints[joint.name]
					t.expect(source ~= nil).toBe(true)
					t.expect(joint.parent).toBe(if type(source.parent) == "string" then source.parent else nil)
					t.expect(joint.parent == nil or seen[joint.parent] == true).toBe(true)
					for i = 1, 3 do
						t.expect(joint.pos[i]).toBeCloseTo(source.roblox[i], 0.001)
					end
					seen[joint.name] = true
				end
				for _ in json.joints do
					count += 1
				end
				t.expect(#data.joints).toBe(count)
			end
		end)
	end)

	t.describe("BossRig on the models", function()
		t.it("keeps the feet on the floor and in place through every strike", function()
			for kind, attacks in STRIKES do
				local model = vertices(kind)
				for _, leg in FEET[kind] or { "LeftLeg", "RightLeg" } do
					local rest = model[leg]
					local sole = {}
					for _, v in rest do
						if v.Y < BossRig.models[kind].height * 0.05 then
							table.insert(sole, v)
						end
					end
					t.expect(#sole > 0).toBe(true)
					for _, attack in attacks do
						-- the row of bites and the sweep go on for 1.2 s
						for u = -BossRig.STRIKE, if kind == "blight_hydra" then 1.5 else BossRig.HOLD, 0.0265 do
							local pose = BossRig.plant((BossRig.attack(attack, u, LEAD)), kind)
							t.expect(lowest(kind, pose, { [leg] = rest }, leg) >= -0.5).toBe(true)
							for i, v in posed(kind, pose, leg, sole) do
								local slid = v - sole[i]
								t.expect(math.sqrt(slid.X ^ 2 + slid.Z ^ 2) <= 1.5).toBe(true)
							end
						end
					end
				end
			end
		end)

		t.it("brings both fists to the ground when the slam lands, and never through it", function()
			local model = vertices("crystal_golem")
			local pose = BossRig.plant((BossRig.attack("ground_slam", 0, LEAD)), "crystal_golem")
			for _, side in { "^Left", "^Right" } do
				local arm = {}
				for part, list in model do
					if string.match(part, side) and string.match(part, "[Aa]rm") then
						arm[part] = list
					end
				end
				local low = lowest("crystal_golem", pose, arm, "")
				t.expect(low >= 0 and low <= 1.5).toBe(true)
				for u = -LEAD, BossRig.RECOVER, 0.05 do
					local struck, weight = BossRig.attack("ground_slam", u, LEAD)
					local blended = BossRig.plant(BossRig.blend({}, struck, weight), "crystal_golem")
					t.expect(lowest("crystal_golem", blended, arm, "") >= -0.25).toBe(true)
				end
			end
		end)
	end)

	t.describe("BossRig walking", function()
		t.it("never puts a foot or a fist into the floor, and keeps one foot down", function()
			for kind, limits in WALK do
				local model = vertices(kind)
				for i = 0, 31 do
					local phase = i / 32 * 2 * math.pi
					local moves = BossRig.moves(kind)
					local pose = BossRig.plant(BossRig.blend(moves.breathe(i * 0.2, BossRig.models[kind].breath), moves.walk(phase, 1, kind), 1), kind)
					local foot, hand = lowest(kind, pose, model, "Leg"), lowest(kind, pose, model, "Forearm")
					if FEET[kind] then
						foot = math.min(foot, hand) -- one of the four is down
					end
					t.expect(foot >= limits[1]).toBe(true)
					t.expect(foot <= limits[2]).toBe(true)
					t.expect(hand >= if FEET[kind] then limits[1] else -0.5).toBe(true)
				end
			end
		end)
	end)

	t.describe("The Blight Hydra", function()
		local kind = "blight_hydra"
		local model = vertices(kind)

		t.it("lands its bites where and when they are marked", function()
			local source = fs.readFile("src/server/BossAttacks.luau")
			local list = string.match(source, "\nlocal BITES = (%b{})")
			local places = {}
			for x, z in string.gmatch(list, "{ (%-?%d+), (%-?%d+) }") do
				table.insert(places, { tonumber(x), tonumber(z) })
			end
			t.expect(#places).toBe(5)
			t.expect(tonumber(string.match(source, "BITE_GAP = %d+, ([%d.]+)"))).toBe(BossRig.HYDRA_GAP)
			t.expect(tonumber(string.match(source, "reach = %d+, seconds = ([%d.]+)"))).toBe(BossRig.HYDRA_SWEEP_TIME)
			for i, head in { "Head4", "Head3", "Head", "Head2", "Head1" } do
				local pose = BossRig.plant((BossRig.attack("hydra_bites", (i - 1) * BossRig.HYDRA_GAP + 0.03, LEAD)), kind)
				local low = nil
				for _, v in posed(kind, pose, head, model[head]) do
					if not low or v.Y < low.Y then
						low = v
					end
				end
				-- the lowest point of the head is by the ground, inside its circle (the front is -Z)
				t.expect(low.Y >= -2 and low.Y <= 4).toBe(true)
				t.expect(math.sqrt((low.X - places[i][1]) ^ 2 + (-low.Z - places[i][2]) ^ 2) <= 10).toBe(true)
			end
		end)

		t.it("stays above the ground when it roars, staggers, sweeps and spits", function()
			local moves = BossRig.moves(kind)
			local poses = {}
			for age = 0.1, 1.9, 0.2 do
				table.insert(poses, { moves.roar(age) })
				table.insert(poses, { moves.stagger(age) })
				table.insert(poses, { BossRig.attack("venom_sweep", age - 0.8, 2) })
				table.insert(poses, { BossRig.attack("acid_pools", age - 0.8, LEAD) })
			end
			for _, one in poses do
				if one[1] then
					local pose = BossRig.plant(BossRig.blend(moves.breathe(1), one[1], one[2]), kind)
					t.expect(lowest(kind, pose, model, "") >= -1).toBe(true)
				end
			end
		end)

		t.it("keeps the moves of the others as they were", function()
			for _, other in { "crystal_golem", "lava_titan", "frost_guardian" } do
				t.expect(BossRig.moves(other).walk).toBe(BossRig.walk)
				t.expect(BossRig.moves(other).stagger).toBe(BossRig.stagger)
			end
		end)
	end)

	t.describe("The Star Warden", function()
		local kind = "star_warden"
		local model = vertices(kind)
		local moves = BossRig.moves(kind)
		local LEADS = { star_clock = LEAD, eclipse = BossRig.ECLIPSE_LEAD, halo_saw = LEAD }
		local own = {}
		for part, list in model do
			if not string.match(part, "^Sword") and not string.match(part, "^Halo") then
				own[part] = list -- blades and halo do cut into the ground
			end
		end

		t.it("floats just over the ground, whatever it does", function()
			local poses = {}
			for i = 0, 15 do
				table.insert(poses, moves.breathe(i * 1.3, 5))
				table.insert(poses, moves.walk(i / 16 * 2 * math.pi, 1, kind))
			end
			for age = 0.1, 1.9, 0.3 do
				for _, move in { "roar", "stagger" } do
					local pose, weight = moves[move](age)
					if pose then
						table.insert(poses, BossRig.blend(moves.breathe(1, 5), pose, weight))
					end
				end
			end
			for attack, lead in LEADS do
				for u = -lead + 0.05, 3.5, 0.3 do
					local pose, weight = BossRig.attack(attack, u, lead)
					if pose then
						table.insert(poses, BossRig.blend(moves.breathe(1, 5), pose, weight))
					end
				end
			end
			for _, pose in poses do
				local low = lowest(kind, BossRig.plant(pose, kind), own, "")
				t.expect(if low >= -0.5 and low <= 10 then "floats" else low).toBe("floats")
			end
		end)

		t.it("has its swords in the ground when they strike", function()
			for _, strike in { { "star_clock", 0 }, { "star_clock", BossRig.CLOCK_GAP }, { "eclipse", 0 }, { "eclipse", -1 } } do
				local pose = BossRig.plant((BossRig.attack(strike[1], strike[2], LEADS[strike[1]])), kind)
				for i = 1, 6 do
					local low = lowest(kind, pose, { ["Sword" .. i] = model["Sword" .. i] }, "")
					t.expect(low <= -3 and low >= -8).toBe(true)
				end
			end
		end)

		t.it("moves without a jump from the first to the last moment of each attack", function()
			for attack, lead in LEADS do
				local before = nil
				for u = -lead, 4, 1 / 60 do
					local pose, weight = BossRig.attack(attack, u, lead)
					pose = BossRig.plant(BossRig.blend(moves.breathe(u + 9, 5), pose or {}, weight or 0), kind)
					for joint, now in pose do
						local was = before and before[joint]
						if was then
							local step = math.sqrt(((now.px or 0) - (was.px or 0)) ^ 2 + ((now.py or 0) - (was.py or 0)) ^ 2 + ((now.pz or 0) - (was.pz or 0)) ^ 2) * 90
							t.expect(if step <= 9 then "smooth" else `{attack} {joint} {u} {step}`).toBe("smooth")
						end
					end
					before = pose
				end
			end
		end)
	end)

	t.describe("BossRig poses", function()
		t.it("raises both arms in the wind-up of a slam and brings them down on landing", function()
			local up = BossRig.attack("ground_slam", -0.3, LEAD)
			local down = BossRig.attack("ground_slam", 0, LEAD)
			t.expect(up.RightArm.rx > 140 and up.LeftArm.rx > 140).toBe(true)
			t.expect(down.RightArm.rx < 90).toBe(true)
			t.expect(down.Torso.rx < -20).toBe(true)
		end)

		t.it("strikes exactly at landing, without a jump", function()
			for _, kind in { "ground_slam", "shard_volley", "lava_wave", "meteor_rain" } do
				local before = BossRig.attack(kind, -0.0001, LEAD)
				local after = BossRig.attack(kind, 0, LEAD)
				t.expect(before.Torso.rx).toBeCloseTo(after.Torso.rx, 0.5)
				-- the blow is fast, the wind-up slow
				local start = BossRig.attack(kind, -BossRig.STRIKE, LEAD)
				t.expect(math.abs((start.RightArm.rx or 0) - (after.RightArm.rx or 0)) > 20
					or math.abs((start.Torso.ry or 0) - (after.Torso.ry or 0)) > 40).toBe(true)
			end
		end)

		t.it("starts and ends at rest", function()
			local _, first = BossRig.attack("meteor_rain", -LEAD, LEAD)
			local _, last = BossRig.attack("meteor_rain", BossRig.RECOVER, LEAD)
			t.expect(first).toBe(0)
			t.expect(last).toBe(0)
			t.expect(BossRig.attack("meteor_rain", -LEAD - 0.1, LEAD)).toBeNil()
			t.expect(BossRig.attack("meteor_rain", BossRig.RECOVER + 0.1, LEAD)).toBeNil()
			t.expect(BossRig.attack("unknown", 0, LEAD)).toBeNil()
			t.expect(BossRig.roar(BossRig.ROAR + 0.1)).toBeNil()
			t.expect(BossRig.stagger(-0.1)).toBeNil()
		end)

		t.it("opens the jaw downwards to roar", function()
			local roar = BossRig.roar(1)
			t.expect(roar.Jaw.rx < -30).toBe(true)
			t.expect(roar.Head.rx > 20).toBe(true)
		end)

		t.it("steps with opposite legs, and not at all when standing", function()
			local walking = BossRig.walk(math.pi / 2, 1, "crystal_golem")
			t.expect(walking.RightLeg.rx).toBeCloseTo(-walking.LeftLeg.rx)
			t.expect(walking.RightLeg.rx > 15).toBe(true)
			t.expect(BossRig.walk(math.pi / 2, 0, "crystal_golem").RightLeg.rx).toBe(0)
		end)

		t.it("blends and adds over the joints of both poses", function()
			local a, b = { Head = { rx = 10 } }, { Jaw = { rx = -20 } }
			local mixed = BossRig.blend(a, b, 0.5)
			t.expect(mixed.Head.rx).toBe(5)
			t.expect(mixed.Jaw.rx).toBe(-10)
			t.expect(BossRig.add(a, b, 0.5).Head.rx).toBe(10)
		end)

		t.it("keeps the merchant's idle small", function()
			for seconds = 0, 30, 0.25 do
				for _, joint in BossRig.merchant(seconds) do
					for field, value in joint do
						t.expect(math.abs(value) <= (if string.sub(field, 1, 1) == "p" then 0.01 else 21)).toBe(true)
					end
				end
			end
		end)
	end)
end
