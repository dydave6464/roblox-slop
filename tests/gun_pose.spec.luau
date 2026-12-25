-- GunPose: the arms, the chest and the head of a fighter, on fake bodies laid out as the engine does it.
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local roblox = require("@lune/roblox")
local GunModels = require("../src/shared/GunModels")
local GunRules = require("../src/shared/GunRules")
local Guns = require("./helpers/gun_shapes")
local Rig = require("./helpers/rig")

local V, CF = roblox.Vector3, roblox.CFrame
local DT = 1 / 60
local LEFT = V.new(0, 0.42, -1.8) -- the rifle's

local function load(name, env)
	return luau.load(luau.compile(fs.readFile("src/client/" .. name .. ".luau")), { debugName = name, environment = setmetatable(env, { __index = getfenv() }) })()
end

local function setup(kind, scale, shape)
	local s = { still = { ReducedMotionEnabled = false }, warnings = {} }
	local world = Rig.instance("Workspace", "Workspace")
	local frame = Rig.signal()
	local shared = { WaitForChild = function()
		return GunModels
	end }
	local storage = { WaitForChild = function()
		return shared
	end }
	local services = { RunService = { PreSimulation = frame }, GuiService = s.still, ReplicatedStorage = storage }
	local siblings = Rig.instance("Folder", "Client")
	local modules = {}
	local env = {
		game = { GetService = function(_, name)
			return services[name]
		end },
		workspace = world,
		Enum = roblox.Enum,
		CFrame = CF,
		Vector3 = V,
		Instance = { new = function(class)
			return Rig.instance(class)
		end },
		warn = function(text)
			table.insert(s.warnings, text)
		end,
		require = function(module)
			return modules[module] or module
		end,
		script = { Parent = siblings },
	}
	siblings.Joints = load("Joints", env)
	s.Pose = load("GunPose", env)
	s.frame, s.world, s.siblings, s.modules = frame, world, siblings, modules
	s.character = Rig.character(kind or "Motor6D", world, scale, shape)
	Rig.solve(s.character)

	function s.part(name)
		return s.character:FindFirstChild(name)
	end
	function s.joint(name)
		for _, d in s.character:GetDescendants() do
			if d.Name == name and d.Transform then
				return d
			end
		end
		return nil
	end
	function s.gun(gunId, left)
		local model = Rig.instance("Model", "Gun")
		local grip = Rig.instance("Part", "Grip", model)
		grip.CFrame, model.PrimaryPart = CF.new(), grip
		function model.PivotTo(_, cframe)
			grip.CFrame = cframe
		end
		Rig.instance("Attachment", "LeftGrip", grip).CFrame = CF.new(left or LEFT)
		model:SetAttribute("GunId", gunId)
		model.Parent = s.character
		s.model = model
		return model
	end
	-- size: of the gun, which grows with the rarity of its wing
	function s.hold(gunId, size)
		gunId = gunId or "rifle"
		return s.Pose.start(s.character, s.gun(gunId, V.new(table.unpack(Guns[gunId].leftGrip)) * (size or 1)))
	end
	-- studs from the palm of the left hand to the nearest piece of the gun, and where it is on it
	function s.leftGap(gunId, size)
		local hand = s.part("LeftHand")
		local palm = s.muzzle():PointToObjectSpace(hand.CFrame * hand:FindFirstChild("LeftGripAttachment").CFrame.Position) / (size or 1)
		local nearest = math.huge
		for _, piece in Guns[gunId].pieces do
			local off = palm - V.new(table.unpack(piece.centre))
			local out = V.new(
				math.max(math.abs(off.X) - piece.size[1] / 2, 0),
				math.max(math.abs(off.Y) - piece.size[2] / 2, 0),
				math.max(math.abs(off.Z) - piece.size[3] / 2, 0)
			)
			nearest = math.min(nearest, out.Magnitude * (size or 1))
		end
		return nearest, palm
	end
	-- frames in which the run or idle animation swings every joint
	s.time = 0
	function s.run(seconds, each, dt)
		dt = dt or DT
		for _ = 1, math.floor(seconds / dt + 0.5) do
			s.time += dt
			for _, d in s.character:GetDescendants() do
				if d.Transform then
					d.Transform = CF.Angles(math.sin(s.time * 9) * 0.6, 0, 0)
				end
			end
			s.joint("Root").Transform = CF.new(0, math.sin(s.time * 18) * 0.05, 0)
			frame.Fire(dt)
			Rig.solve(s.character)
			if each then
				each()
			end
		end
	end
	function s.muzzle() -- where the gun is and points: it is welded to the hand
		local mount = s.model.PrimaryPart:FindFirstChild("GunMount")
		return mount.Part0.CFrame * mount.C0
	end
	return s
end

local function angle(a, b)
	return math.deg(math.acos(math.clamp(a.Unit:Dot(b.Unit), -1, 1)))
end
local function direction(yaw, pitch)
	local y, p = math.rad(yaw), math.rad(pitch)
	return V.new(-math.sin(y) * math.cos(p), math.sin(p), -math.cos(y) * math.cos(p))
end

return function(t)
	t.describe("Limits of the aim", function()
		local Pose = setup().Pose
		t.it("lets the gun up 60 degrees and down 40", function()
			for pitch, most in { [0] = 0, [59] = 59, [61] = 60, [89] = 60, [-39] = -39, [-41] = -40, [-90] = -40 } do
				local _, got = Pose.limit(direction(0, pitch) * 7, 0)
				t.expect(got).toBeCloseTo(most, 1e-2)
			end
		end)
		t.it("turns no further than the body can", function()
			t.expect((Pose.limit(direction(50, 10), 0))).toBeCloseTo(50, 1e-2)
			t.expect((Pose.limit(direction(120, 10), 0))).toBeCloseTo(70, 1e-2)
			t.expect((Pose.limit(direction(-120, 10), 0))).toBeCloseTo(-35, 1e-2)
		end)
		t.it("stays on its side while the aim crosses behind the back", function()
			for _, yaw in { 160, 179, -179, -160 } do
				t.expect((Pose.limit(direction(yaw, 0), 30))).toBeCloseTo(70, 1e-2)
				t.expect((Pose.limit(direction(yaw, 0), -30))).toBeCloseTo(-35, 1e-2)
			end
		end)
		t.it("keeps its side straight up, and takes no direction that is none", function()
			local yaw, pitch = Pose.limit(V.new(0.001, 1, 0), 20)
			t.expect(yaw).toBe(20)
			t.expect(pitch).toBeCloseTo(60, 1e-2)
			for _, bad in { V.zero, V.new(0 / 0, 0, 1), V.new(math.huge, 0, 0) } do
				t.expect((Pose.limit(bad, 0))).toBeNil()
			end
		end)
		t.it("smooths the same at every frame rate and never overshoots", function()
			local function after(frames)
				local value = 0
				for _ = 1, frames do
					value = Pose.smooth(value, 10, 0.2 / frames, 0.06)
				end
				return value
			end
			t.expect(after(4)).toBeCloseTo(after(48), 1e-6)
			t.expect(Pose.smooth(0, 10, 100, 0.06) <= 10).toBe(true)
		end)
	end)

	t.describe("Reaching with an arm", function()
		local Pose = setup().Pose
		local shoulder = CF.new(1, 0.5, 0) * CF.Angles(0.3, -0.7, 0.2)
		local rest, upper, lower = CF.new(0.1, -0.7, 0), V.new(0.1, -0.7, 0), V.new(0, -0.8, 0)
		local function hand(target, pole, shrug)
			local turn, bend = Pose.reach(shoulder, rest, upper, lower, target, pole or V.new(0, -1, 0), shrug or 0)
			local elbow = shoulder * turn * rest
			return (elbow * bend) * lower, elbow.Position, turn
		end
		t.it("puts the hand on every point it can reach, with the elbow on the side of its pole", function()
			for x = -0.8, 0.8, 0.4 do
				for y = -0.8, 0.8, 0.4 do
					local target = shoulder.Position + V.new(x, y, -0.6)
					local at, elbow = hand(target, V.new(0.2, -1, 0.3))
					t.expect((at - target).Magnitude < 1e-3).toBe(true)
					local middle = shoulder.Position:Lerp(target, 0.5)
					t.expect((elbow - middle):Dot(V.new(0.2, -1, 0.3)) > -0.35).toBe(true)
				end
			end
		end)
		t.it("stretches toward what is too far, brings the shoulder along and never locks the elbow", function()
			local far = shoulder.Position + V.new(0, 0, -5)
			local at, elbow, turn = hand(far, nil, 0.3)
			t.expect(turn.Position.Magnitude).toBeCloseTo(0.3, 1e-4)
			t.expect(angle(at - shoulder.Position, V.new(0, 0, -1)) < 0.1).toBe(true)
			t.expect(angle(at - elbow, elbow - shoulder.Position - V.new(0, 0, -0.3)) > 10).toBe(true)
			t.expect(select(3, hand(shoulder.Position + V.new(0, 0, -1), nil, 0.3)).Position.Magnitude).toBeCloseTo(0, 1e-5)
		end)
		t.it("has an answer for a target in the shoulder, along the pole and too near", function()
			for _, target in { V.zero, V.new(0, -1, 0), V.new(0, 0.01, 0), V.new(0, 1, 0) } do
				local at = hand(shoulder.Position + target)
				t.expect(at == at).toBe(true)
			end
		end)
	end)

	t.describe("Sliding a hand along the gun", function()
		local slide = setup().Pose.slide
		local back = V.new(0, 0, 1)
		t.it("goes no further than it must, back or forward", function()
			t.expect(slide(V.zero, V.new(1, 0, -1), back, 2, -5, 5)).toBe(0)
			t.expect(slide(V.zero, V.new(3, 0, -9), back, 5, -5, 9)).toBeCloseTo(5, 1e-4) -- to (3, 0, -4)
			t.expect(slide(V.zero, V.new(3, 0, 9), back, 5, -9, 5)).toBeCloseTo(-5, 1e-4)
		end)
		t.it("goes to the nearest place when none is within reach, and keeps to its limits", function()
			t.expect(slide(V.zero, V.new(3, 0, -2), back, 1, -5, 5)).toBeCloseTo(2, 1e-4)
			t.expect(slide(V.zero, V.new(3, 0, -9), back, 5, -5, 1)).toBe(1)
			t.expect(slide(V.zero, V.new(3, 0, 9), back, 5, -1, 5)).toBe(-1)
			t.expect(slide(V.zero, V.new(3, 0, -9), back, 5, 2, -3)).toBe(0) -- no room at all
		end)
	end)

	t.describe("Holding a gun", function()
		-- what the right hand holds it by is its weld: that the gun points right means that hand is right too
		local AIMS = { { 0, 0 }, { 0, 60 }, { 0, -40 }, { 40, 10 }, { 70, 0 }, { -35, 0 } }
		local BODIES = {
			{ name = "normal", kind = "Motor6D" },
			{ name = "upgraded joints", kind = "AnimationConstraint" },
			{ name = "small", kind = "AnimationConstraint", scale = 0.8 },
			{ name = "large", kind = "Motor6D", scale = 1.3 },
			{ name = "wide", kind = "Motor6D", shape = { width = 1.3, arms = 1 } },
			{ name = "wide with short arms", kind = "Motor6D", shape = { width = 1.3, arms = 0.8 } },
			{ name = "very short arms", kind = "AnimationConstraint", shape = { width = 1.2, arms = 0.7 } },
			{ name = "small, wide, short arms", kind = "Motor6D", scale = 0.8, shape = { width = 1.3, arms = 0.8 } },
		}
		for _, body in BODIES do
			t.it("points every gun along the aim with both hands on it: " .. body.name, function()
				for gunId in GunRules.guns do
					for _, size in { 0.92, 1, 1.12 } do
						local s = setup(body.kind, body.scale, body.shape)
						s.part("HumanoidRootPart").CFrame = CF.new(300, 500, -20) * CF.Angles(0, 2, 0)
						t.expect(s.hold(gunId, size)).toBe(true)
						for _, aim in AIMS do
							local wanted = s.part("HumanoidRootPart").CFrame:VectorToWorldSpace(direction(aim[1], aim[2]))
							s.Pose.kick(s.character, 0) -- not idle
							s.Pose.aim(s.character, wanted)
							s.run(0.8, nil, 0.1) -- few frames: there are many cases
							t.expect(angle(s.muzzle().LookVector, wanted) < 0.5).toBe(true)
							-- on the gun: within half the thickness of a hand
							local gap, palm = s.leftGap(gunId, size)
							if gap > 0.16 then
								error(string.format("%s of size %.2f, aim %d %d: the left hand is %.2f studs off the gun", gunId, size, aim[1], aim[2], gap))
							end
							t.expect(palm.Z < -0.1).toBe(true) -- in front of the right hand
							-- wrists nearly straight
							t.expect(angle(s.part("RightHand").CFrame.UpVector, s.part("RightLowerArm").CFrame.UpVector) < 35).toBe(true)
							t.expect(angle(s.part("LeftHand").CFrame.UpVector, s.part("LeftLowerArm").CFrame.UpVector) < 1).toBe(true)
							-- the head looks along the aim
							t.expect(angle(s.part("Head").CFrame.LookVector, wanted) < 15).toBe(true)
						end
						t.expect(#s.warnings).toBe(0)
					end
				end
			end)
		end

		t.it("has the left hand at its own place on the gun where the arm is long enough", function()
			for gunId in GunRules.guns do
				local s = setup()
				s.hold(gunId)
				s.Pose.aim(s.character, V.new(0, 0, -1))
				s.run(0.8)
				local _, palm = s.leftGap(gunId)
				local place = V.new(table.unpack(Guns[gunId].leftGrip)) + s.Pose.HOLDS[gunId].left
				t.expect((palm - place).Magnitude < 0.02).toBe(true)
			end
		end)

		t.it("ends a stock in the shoulder: not out at the back, and not in front of a long arm", function()
			for _, scale in { 0.95, 1, 1.15, 1.3 } do
				for gunId, stock in { rifle = 1.6, scatter = 1.5, lance = 1.75, carbine = 1.75 } do
					for _, size in { 0.92, 1, 1.12 } do
						local s = setup("AnimationConstraint", scale)
						s.hold(gunId, size)
						s.Pose.aim(s.character, V.new(0, 0, -1))
						s.run(0.8)
						local joint = s.part("RightUpperArm").CFrame * s.joint("RightShoulder").Attachment1.CFrame.Position
						local back = s.muzzle().Position.Z + stock * size - joint.Z
						if back < -0.05 or back > 0.5 then
							error(string.format("%s of size %.2f, body %.2f: the stock ends %.2f studs behind the shoulder", gunId, size, scale, back))
						end
					end
				end
			end
		end)

		t.it("moves a stock out where the head is near the shoulder, and beside the head when aiming up", function()
			local function out(gunId, headSize, pitch)
				local s = setup("AnimationConstraint")
				s.part("Head").Size = V.new(headSize, 1, 1)
				s.hold(gunId)
				s.Pose.aim(s.character, direction(0, pitch))
				s.run(0.8)
				local joint = s.part("RightUpperArm").CFrame * s.joint("RightShoulder").Attachment1.CFrame.Position
				return s.muzzle().Position.X - joint.X
			end
			t.expect(out("rifle", 1.8, 0) > out("rifle", 1, 0) + 0.1).toBe(true)
			t.expect(out("rifle", 1, 60) > out("rifle", 1, 0) + 0.15).toBe(true)
			t.expect(math.abs(out("launcher", 1.8, 0) - out("launcher", 1, 0)) < 0.02).toBe(true)
		end)

		t.it("keeps the arms still while the run animation swings them, and leaves the legs to it", function()
			local s = setup()
			s.hold("rifle")
			s.Pose.aim(s.character, V.new(0, 0, -1))
			s.run(1)
			local before = s.joint("RightShoulder").Transform
			local legs = {}
			s.run(0.5, function()
				t.expect((s.joint("RightShoulder").Transform.Position - before.Position).Magnitude < 1e-3).toBe(true)
				t.expect(angle(s.joint("RightShoulder").Transform.LookVector, before.LookVector) < 0.5).toBe(true)
				table.insert(legs, s.joint("LeftHip").Transform.LookVector.Y)
			end)
			t.expect(math.max(table.unpack(legs)) - math.min(table.unpack(legs)) > 0.5).toBe(true)
		end)

		t.it("raises the hands softly, and does not twitch when the aim jumps", function()
			local s = setup()
			local last = s.part("RightHand").CFrame
			local function quiet(most)
				return function()
					local now = s.part("RightHand").CFrame
					t.expect((now.Position - last.Position).Magnitude < most).toBe(true)
					last = now
				end
			end
			s.hold("rifle")
			s.Pose.aim(s.character, V.new(0, 0, -1))
			s.run(1, quiet(0.35))
			for _, aim in { { 60, 0 }, { -30, 40 }, { 175, 0 }, { -175, 0 }, { 170, -40 }, { 0, 0 } } do
				s.Pose.kick(s.character, 0)
				s.Pose.aim(s.character, direction(aim[1], aim[2]))
				s.run(0.3, quiet(0.6))
			end
		end)

		t.it("goes from one gun to the next without a jump", function()
			local s = setup()
			s.hold("rifle")
			s.Pose.aim(s.character, V.new(0, 0, -1))
			s.run(1)
			local last = s.part("RightHand").CFrame
			for _, gunId in { "launcher", "gatling", "rifle" } do
				s.model:Destroy()
				s.hold(gunId)
				s.run(0.1, function()
					local now = s.part("RightHand").CFrame
					t.expect((now.Position - last.Position).Magnitude < 0.45).toBe(true)
					last = now
				end)
				s.run(0.6)
				last = s.part("RightHand").CFrame
				t.expect(angle(s.muzzle().LookVector, V.new(0, 0, -1)) < 0.5).toBe(true)
			end
		end)

		t.it("lowers the gun a little after 2 s without a shot, and has it up again at once", function()
			local s = setup()
			s.hold("rifle")
			s.Pose.aim(s.character, V.new(0, 0, -1))
			s.run(1.9)
			t.expect(angle(s.muzzle().LookVector, V.new(0, 0, -1)) < 0.5).toBe(true)
			s.run(2)
			local off = angle(s.muzzle().LookVector, V.new(0, 0, -1))
			t.expect(off > 10 and off < 30).toBe(true)
			t.expect(s.muzzle().LookVector.Y < -0.1).toBe(true)
			s.Pose.kick(s.character, 0)
			s.run(0.15)
			t.expect(angle(s.muzzle().LookVector, V.new(0, 0, -1)) < 2).toBe(true)
		end)

		t.it("kicks back and up with a shot and settles; not with ReducedMotion", function()
			local s = setup()
			s.hold("lance")
			s.Pose.aim(s.character, V.new(0, 0, -1))
			s.run(1)
			local at = s.muzzle()
			s.Pose.kick(s.character, 1)
			s.Pose.kick(s.character, 1) -- told twice: once
			s.run(DT)
			local kicked = s.muzzle()
			t.expect(kicked.Position.Z > at.Position.Z + 0.1 and kicked.Position.Z < at.Position.Z + 0.3).toBe(true)
			t.expect(kicked.LookVector.Y > 0.02).toBe(true)
			s.run(0.6)
			t.expect((s.muzzle().Position - at.Position).Magnitude < 0.06).toBe(true)
			s.still.ReducedMotionEnabled = true
			local before = s.muzzle().Position.Z
			s.Pose.kick(s.character, 1)
			s.run(DT)
			t.expect(math.abs(s.muzzle().Position.Z - before) < 0.02).toBe(true)
		end)

		t.it("holds on under a roll, so that the gun does not dip when the roll ends", function()
			local s = setup()
			s.hold("rifle")
			s.Pose.aim(s.character, V.new(0, 0, -1))
			s.run(1)
			local roll = s.siblings.Joints.layer(s.character, "roll", 30)
			for _, name in { "Root", "Waist", "RightShoulder", "LeftShoulder", "LeftHip" } do
				roll:set(name, CF.Angles(2, 0, 0), 1)
			end
			s.run(0.5)
			t.expect(s.joint("RightShoulder").Transform.LookVector.Y).toBeCloseTo(math.sin(2), 1e-3)
			roll:remove()
			s.run(DT)
			t.expect(angle(s.muzzle().LookVector, V.new(0, 0, -1)) < 0.5).toBe(true)
		end)

		t.it("gives the joints back to the animation, softly or at once", function()
			for _, atOnce in { false, true } do
				local s = setup("AnimationConstraint")
				s.hold("rifle")
				s.Pose.aim(s.character, V.new(0, 0, -1))
				s.run(1)
				s.Pose.stop(s.character, atOnce)
				t.expect(s.frame.live).toBe(if atOnce then 0 else 1)
				s.run(0.5)
				t.expect(s.frame.live).toBe(0)
				t.expect(s.joint("RightElbow").Transform.LookVector.Y).toBeCloseTo(math.sin(math.sin(s.time * 9) * 0.6), 1e-3)
				s.Pose.stop(s.character)
			end
		end)

		t.it("takes the gun up again while the hands are still letting go", function()
			local s = setup()
			s.hold("rifle")
			s.Pose.aim(s.character, V.new(0, 0, -1))
			s.run(1)
			s.Pose.stop(s.character)
			s.run(0.1)
			s.model:Destroy()
			s.hold("rifle")
			s.run(1)
			t.expect(angle(s.muzzle().LookVector, V.new(0, 0, -1)) < 0.5).toBe(true)
		end)

		t.it("rests far from the camera and comes back from there without a twitch", function()
			local s = setup()
			s.world.CurrentCamera = { CFrame = CF.new(0, 0, 20) }
			s.hold("rifle")
			s.Pose.aim(s.character, V.new(0, 0, -1))
			s.run(1)
			local function free() -- the run animation has the arm
				return math.abs(s.joint("RightElbow").Transform.LookVector.Y - math.sin(math.sin(s.time * 9) * 0.6)) < 1e-3
			end
			t.expect(free()).toBe(false)
			s.world.CurrentCamera.CFrame = CF.new(0, 0, 145) -- not yet
			s.run(DT)
			t.expect(free()).toBe(false)
			s.world.CurrentCamera.CFrame = CF.new(0, 0, 160)
			s.run(0.1, function()
				t.expect(free()).toBe(true)
			end)
			s.world.CurrentCamera.CFrame = CF.new(0, 0, 145) -- and not at once back
			s.run(DT)
			t.expect(free()).toBe(true)
			-- a new aim and a shot meanwhile are not caught up with when it is near again
			s.Pose.aim(s.character, direction(40, 10))
			s.Pose.kick(s.character, 1)
			s.run(3)
			s.world.CurrentCamera.CFrame = CF.new(0, 0, 100)
			local before = nil
			s.run(1, function()
				local at = s.muzzle().Position
				t.expect(before == nil or (at - before).Magnitude < 0.6).toBe(true)
				before = at
			end)
			t.expect(free()).toBe(false)
			-- far away it still changes the gun and lets go
			s.world.CurrentCamera.CFrame = CF.new(0, 0, 300)
			s.run(DT)
			s.model:Destroy()
			s.hold("lance")
			s.run(1)
			s.world.CurrentCamera.CFrame = CF.new(0, 0, 20)
			s.Pose.kick(s.character, 0) -- up from the rest
			s.run(1.5)
			t.expect(angle(s.muzzle().LookVector, direction(40, 10)) < 1).toBe(true)
			s.world.CurrentCamera.CFrame = CF.new(0, 0, 300)
			s.run(DT)
			s.Pose.stop(s.character)
			s.run(0.5)
			t.expect(s.frame.live).toBe(0)
		end)

		t.it("ends with the character, and finds joints that stream in late", function()
			local s = setup()
			local elbow = s.joint("RightElbow")
			local arm = elbow.Parent
			elbow.Parent = nil
			t.expect(s.hold("rifle")).toBe(true)
			s.Pose.aim(s.character, V.new(0, 0, -1))
			s.run(1)
			elbow.Parent = arm
			s.run(1.2)
			t.expect(angle(s.muzzle().LookVector, V.new(0, 0, -1)) < 0.5).toBe(true)
			s.character.Parent = nil
			s.run(DT)
			t.expect(s.frame.live).toBe(0)
		end)

		t.it("puts the gun forward into the hand of an R6 body, without a pose", function()
			local s = setup()
			local r6 = Rig.instance("Model", "Old", s.world)
			Rig.instance("Humanoid", "Humanoid", r6).RigType = roblox.Enum.HumanoidRigType.R6
			local arm = Rig.instance("Part", "Right Arm", r6)
			arm.CFrame, arm.Size = CF.new(1.5, 0, 0), V.new(1, 2, 1)
			t.expect(s.Pose.start(r6, s.gun("rifle"))).toBe(true)
			t.expect(s.model.PrimaryPart.CFrame.LookVector.Z).toBeCloseTo(-1, 1e-5)
			s.frame.Fire(DT)
			s.Pose.stop(r6)
			t.expect(s.frame.live).toBe(0)
		end)

		t.it("does nothing without a hand, a gun or a fighter", function()
			local s = setup()
			t.expect(s.Pose.start()).toBe(false) -- Main starts every module
			s.part("RightHand"):Destroy()
			t.expect(s.hold("rifle")).toBe(false)
			s.Pose.aim(s.character, V.new(0, 0, -1))
			s.Pose.kick(s.character, 1)
			s.Pose.stop(s.character)
			t.expect(s.frame.live).toBe(0)
		end)

		t.it("has a hold for each gun", function()
			local s = setup()
			for gunId in GunRules.guns do
				t.expect(s.Pose.HOLDS[gunId] ~= nil).toBe(true)
			end
		end)
	end)
end
