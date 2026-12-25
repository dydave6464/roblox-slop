-- MiningPose: the time curve of a swing, the arms on the haft, and what ends a swing.
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local roblox = require("@lune/roblox")
local Rig = require("./helpers/rig")

local V, CF = roblox.Vector3, roblox.CFrame
local FRAME = 1 / 60

local function load(path, env)
	return luau.load(luau.compile(fs.readFile(path)), { debugName = path, environment = setmetatable(env, { __index = getfenv() }) })()
end

local function setup(kind, scale)
	local s = { now = 100, warnings = {}, reduced = false }
	local world = Rig.instance("Workspace", "Workspace")
	s.floor, s.rays = 0, 0 -- how far under the feet, false: none
	function world.Raycast(_, _, direction)
		s.rays += 1
		return if s.floor and -direction.Y >= 3 * (scale or 1) + s.floor then {} else nil
	end
	local frame = Rig.signal()
	local gui = setmetatable({}, { __index = function()
		return s.reduced
	end })
	s.players = { LocalPlayer = {} }
	local services = {
		RunService = { PreSimulation = frame },
		GuiService = gui,
		Players = s.players,
		UserInputService = { MouseBehavior = roblox.Enum.MouseBehavior.Default },
	}
	local function env(siblings)
		return {
			game = { GetService = function(_, name)
				return services[name]
			end },
			script = { Parent = siblings },
			require = function(m)
				return m
			end,
			workspace = world,
			os = { clock = function()
				return s.now
			end },
			warn = function(text)
				table.insert(s.warnings, text)
			end,
			Enum = roblox.Enum,
			CFrame = CF,
			Vector3 = V,
			RaycastParams = { new = function()
				return {}
			end },
		}
	end
	s.Joints = load("src/client/Joints.luau", env({}))
	s.Pose = load("src/client/MiningPose.luau", env({ Joints = s.Joints }))
	s.world, s.frame = world, frame
	function s.person()
		local c = Rig.character(kind or "Motor6D", world, scale)
		local pickaxe = Rig.instance("Model", "Pickaxe", c)
		local handle = Rig.instance("Part", "Handle", pickaxe)
		handle.Transparency = 0
		local light = Rig.instance("ParticleEmitter", "Glow", handle)
		light.Enabled = true
		local grip = Rig.instance("Weld", "PickaxeGrip")
		grip.C0 = CF.new(0, -0.15 * (scale or 1), 0) * CF.Angles(math.rad(-85), 0, 0)
		grip.C1 = CF.new()
		grip.Parent = handle
		local humanoid = c:FindFirstChildOfClass("Humanoid")
		humanoid.FloorMaterial = roblox.Enum.Material.Plastic
		humanoid.PlatformStand, humanoid.Sit = false, false
		humanoid.HipHeight = 3 * (scale or 1) - 0.5 -- the root is 1 stud high here
		c:FindFirstChild("HumanoidRootPart").Anchored = false
		Rig.solve(c)
		return c, grip
	end
	s.character, s.grip = s.person()
	function s.run(seconds, each)
		for _ = 1, math.round(seconds / FRAME) do
			s.now += FRAME
			frame.Fire(FRAME)
			Rig.solve(s.character)
			if each then
				each()
			end
		end
	end
	function s.joint(name)
		return s.character:FindFirstChild(name, true)
	end
	function s.haft()
		return s.character:FindFirstChild("RightHand").CFrame * s.grip.C0
	end
	return s
end

local function largest(a, b)
	local most = 0
	for _, name in { "x", "y", "z" } do
		most = math.max(most, math.abs(a[name] - b[name]))
	end
	return most
end

return function(t)
	t.describe("MiningPose.sample", function()
		local Pose = setup().Pose
		t.it("winds up, strikes at STRIKE, rebounds and ends in the carry", function()
			t.expect(Pose.sample(0, nil).weight).toBe(0)
			t.expect(Pose.sample(0.1, nil).pitch).toBeCloseTo(Pose.POSES.windup.pitch, 1e-6)
			t.expect(Pose.sample(Pose.STRIKE, nil)).toEqual(Pose.POSES.strike)
			t.expect(Pose.sample(0.29, nil).pitch > Pose.POSES.strike.pitch).toBe(true)
			t.expect(Pose.sample(Pose.SECONDS, nil)).toEqual(Pose.POSES.low)
			t.expect(Pose.sample(1e9, nil)).toEqual(Pose.POSES.low)
		end)
		t.it("strikes faster than it winds up", function()
			local most, at = 0, 0
			for i = 1, 60 do
				local d = largest(Pose.sample(i / 100, nil), Pose.sample((i - 1) / 100, nil))
				if d > most then
					most, at = d, i / 100
				end
			end
			t.expect(at > 0.1 and at <= Pose.STRIKE + 1e-9).toBe(true)
		end)
		t.it("grows from one swing into the next without a jump while the button is held", function()
			local from, period = nil, 0.434
			for _ = 1, 5 do
				local last = Pose.sample(period - 0.001, from)
				from = Pose.sample(period, from)
				t.expect(largest(last, from) < 0.02).toBe(true)
				t.expect(largest(Pose.sample(0.001, from), from) < 0.02).toBe(true)
				t.expect(from.weight).toBe(1)
				t.expect(from.pitch > 60).toBe(true) -- on its way up already
				t.expect(Pose.sample(Pose.STRIKE, from)).toEqual(Pose.POSES.strike)
			end
		end)
		t.it("keeps the weights between 0 and 1", function()
			for i = 0, 100 do
				local p = Pose.sample(i / 100, nil)
				t.expect(p.weight >= 0 and p.weight <= 1 and p.left >= 0 and p.left <= 1).toBe(true)
			end
		end)
	end)

	t.describe("MiningPose.aim", function()
		local Pose = setup().Pose
		t.it("limits the blow and never gives NaN", function()
			local yaw, pitch, whole = Pose.aim(V.new(0, 0, -5))
			t.expect(yaw).toBeCloseTo(0, 1e-6)
			t.expect(pitch).toBeCloseTo(0, 1e-6)
			yaw, pitch, whole = Pose.aim(V.new(-5, -50, 0))
			t.expect(yaw).toBe(40)
			t.expect(whole).toBeCloseTo(90, 1e-4)
			t.expect(pitch).toBe(-55)
			for _, o in { V.zero, V.new(0, 9, 0), V.new(0 / 0, 0, 0), V.new(1e30, 1e30, 1e30) } do
				yaw, pitch = Pose.aim(o)
				t.expect(math.abs(yaw) <= 40 and pitch <= 40 and pitch >= -55).toBe(true)
			end
		end)
	end)

	t.describe("The mining swing on a body", function()
		t.it("keeps both fists on the haft from the wind-up to the ready pose, on both kinds of joints", function()
			for _, kind in { "Motor6D", "AnimationConstraint" } do
				for _, scale in { 0.7, 1, 1.4 } do
					for _, spot in { V.new(0, 0, -5), V.new(0, -3, -4), V.new(2, 4, -5) } do
						local s = setup(kind, scale)
						s.Pose.swing(s.character, spot * scale)
						s.run(0.45, function()
							local t0 = s.now - 100
							if t0 < 0.1 then
								return
							end
							local haft = s.haft()
							local left = s.character:FindFirstChild("LeftHand").CFrame * V.new(0, -0.15 * scale, 0)
							local off = haft:PointToObjectSpace(left)
							local side = math.sqrt(off.X * off.X + off.Z * off.Z)
							if side > 0.3 * scale or off.Y > -0.4 * scale then
								error(`{kind} {scale} {spot} at {t0}: left fist {off}`, 0)
							end
						end)
						t.expect(#s.warnings).toBe(0)
					end
				end
			end
		end)
		t.it("lets the head of the pickaxe land toward the mineral, low and high", function()
			local ends = {}
			for _, y in { -3, 0, 4 } do
				local s = setup()
				s.Pose.swing(s.character, V.new(0, y, -5))
				s.run(0.2)
				local top = s.haft() * V.new(0, 1.9, 0)
				t.expect(top.Z < -2).toBe(true)
				table.insert(ends, top.Y)
			end
			t.expect(ends[1] < ends[2] - 0.7 and ends[2] < ends[3] - 0.7).toBe(true)
		end)
		t.it("never leads the haft through the head", function()
			local s = setup()
			s.Pose.swing(s.character, V.new(0, 0, -5))
			s.run(0.84, function()
				local head, haft = s.character:FindFirstChild("Head").CFrame, s.haft()
				for i = -4, 9 do
					local at = head:PointToObjectSpace(haft * V.new(0, i * 0.2, 0))
					if math.abs(at.X) < 0.6 and math.abs(at.Y) < 0.6 and math.abs(at.Z) < 0.6 then
						error(`in the head at {s.now - 100}: {at}`, 0)
					end
				end
			end)
		end)
		t.it("gives the joints and the grip back at the end, and costs nothing then", function()
			local s = setup()
			local carry = s.grip.C0
			s.Pose.swing(s.character, V.new(0, 0, -5))
			s.run(0.2)
			t.expect(s.grip.C0 == carry).toBe(false)
			s.run(0.7)
			t.expect(s.grip.C0 == carry).toBe(true)
			t.expect(s.joint("RightShoulder").Transform == CF.new()).toBe(true)
			t.expect(s.frame.live).toBe(0)
		end)
		t.it("tells of each swing and of its end", function()
			local s = setup()
			local told = {}
			s.Pose.onSwing(function(character, isSwinging)
				t.expect(character == s.character).toBe(true)
				table.insert(told, isSwinging)
			end)
			s.Pose.swing(s.character, V.new(0, 0, -5))
			s.run(0.2)
			t.expect(told).toEqual({ true })
			s.run(0.9)
			t.expect(told).toEqual({ true, false })
			s.Pose.swing(s.character, V.new(0, 0, -5))
			s.Pose.carry(s.character)
			t.expect(told).toEqual({ true, false, true, false })
		end)
		t.it("moves only the arms in flight and under ReducedMotion", function()
			for _, how in { "flight", "reduced" } do
				local s = setup()
				if how == "flight" then
					s.character:FindFirstChildOfClass("Humanoid").PlatformStand = true
				else
					s.reduced = true
				end
				s.players.LocalPlayer.Character = s.character
				s.Pose.swing(s.character, V.new(5, 0, 0))
				s.run(0.17)
				t.expect(s.joint("Waist").Transform == CF.new()).toBe(true)
				t.expect(s.joint("Neck").Transform == CF.new()).toBe(true)
				t.expect(s.joint("RightShoulder").Transform == CF.new()).toBe(false)
				t.expect(s.character:FindFirstChild("HumanoidRootPart").CFrame == CF.new()).toBe(true)
			end
		end)
		t.it("moves only the arms of another player with no floor under the feet, asked once a swing", function()
			for _, case in { { 0, false }, { 0.5, false }, { 6, true }, { false, true } } do
				local s = setup()
				s.floor = case[1]
				t.expect(s.Pose.swing(s.character, V.new(0, 0, -5))).toBe(true)
				s.run(0.17)
				t.expect(s.joint("Waist").Transform == CF.new()).toBe(case[2])
				t.expect(s.joint("RightShoulder").Transform == CF.new()).toBe(false)
				t.expect(s.rays).toBe(1)
			end
			-- the own Humanoid says it itself
			local s = setup()
			s.floor, s.players.LocalPlayer.Character = false, s.character
			s.Pose.swing(s.character, V.new(0, 0, -5))
			s.run(0.17)
			t.expect(s.joint("Waist").Transform == CF.new()).toBe(false)
			t.expect(s.rays).toBe(0)
		end)
		t.it("turns the own character to the mineral while it stands, and nobody else", function()
			for _, case in { { true, 0, true }, { true, 1, false }, { false, 0, false } } do
				local s = setup()
				s.players.LocalPlayer.Character = if case[1] then s.character else nil
				s.character:FindFirstChildOfClass("Humanoid").MoveDirection = V.new(case[2], 0, 0)
				s.Pose.swing(s.character, V.new(-6, 0, 0))
				s.run(0.2)
				local look = s.character:FindFirstChild("HumanoidRootPart").CFrame.LookVector
				t.expect(look.X < -0.95).toBe(case[3])
				t.expect(look.Y).toBeCloseTo(0, 1e-5)
			end
		end)
		t.it("has no pose while meditating, in a fight or dead", function()
			for _, how in { "Meditating", "Fighting", "dead" } do
				local s = setup()
				if how == "dead" then
					s.character:FindFirstChildOfClass("Humanoid").Health = 0
				else
					s.character:SetAttribute(how, true)
				end
				t.expect(s.Pose.swing(s.character, V.new(0, 0, -5))).toBe(false)
				s.run(0.1)
				t.expect(s.joint("RightShoulder").Transform == CF.new()).toBe(true)
				t.expect(s.frame.live).toBe(0)
			end
		end)
		t.it("only turns the pickaxe on an R6 body", function()
			local s = setup()
			local carry = s.grip.C0
			s.character:FindFirstChildOfClass("Humanoid").RigType = roblox.Enum.HumanoidRigType.R6
			s.Pose.swing(s.character, V.new(0, 0, -5))
			s.run(0.15)
			t.expect(s.grip.C0 == carry).toBe(false)
			s.run(0.8)
			t.expect(s.grip.C0 == carry).toBe(true)
			t.expect(#s.warnings).toBe(0)
		end)
		t.it("survives a new pickaxe and a lost body in the middle", function()
			local s = setup()
			s.Pose.swing(s.character, V.new(0, 0, -5))
			s.run(0.1)
			s.character:FindFirstChild("Pickaxe"):Destroy()
			s.run(0.1)
			t.expect(s.frame.live).toBe(0)
			t.expect(s.joint("RightShoulder").Transform == CF.new()).toBe(true)
			s = setup()
			s.Pose.swing(s.character, V.new(0, 0, -5))
			s.run(0.1)
			s.character.Parent = nil
			s.now += 0.1
			s.frame.Fire(FRAME)
			t.expect(s.frame.live).toBe(0)
			t.expect(#s.warnings).toBe(0)
		end)
	end)

	t.describe("The pickaxe in a fight", function()
		t.it("is out of sight, with what comes in meanwhile, and comes back as it was", function()
			local s = setup()
			local pickaxe = s.character:FindFirstChild("Pickaxe")
			local handle = pickaxe:FindFirstChild("Handle")
			handle.Transparency = 0.25
			local halo = Rig.instance("BillboardGui", "Halo", handle)
			halo.Enabled = true
			s.Pose.watch(s.character)
			s.Pose.swing(s.character, V.new(0, 0, -5))
			s.run(0.1)
			s.character:SetAttribute("Fighting", "crystal")
			t.expect(handle.Transparency).toBe(1)
			t.expect(handle:FindFirstChild("Glow").Enabled).toBe(false)
			t.expect(halo.Enabled).toBe(false)
			local late = Rig.instance("Part", "Late")
			late.Transparency = 0
			late.Parent = pickaxe
			t.expect(late.Transparency).toBe(1)
			s.run(0.1)
			t.expect(s.joint("RightShoulder").Transform == CF.new()).toBe(true)
			s.character:SetAttribute("Fighting", nil)
			t.expect(handle.Transparency).toBe(0.25)
			t.expect(late.Transparency).toBe(0)
			t.expect(handle:FindFirstChild("Glow").Enabled).toBe(true)
		end)
		t.it("is let go with its character, in the middle of a swing too", function()
			local s = setup()
			s.Pose.watch(s.character)
			s.Pose.swing(s.character, V.new(0, 0, -5))
			s.run(0.1)
			s.Pose.forget(s.character)
			t.expect(s.character:GetAttributeChangedSignal("Fighting").live + s.character.DescendantAdded.live).toBe(0)
			s.run(0.1)
			t.expect(s.frame.live).toBe(0)
			t.expect(s.joint("RightShoulder").Transform == CF.new()).toBe(true)
			s.Pose.forget(s.character) -- once more changes nothing
			t.expect(#s.warnings).toBe(0)
		end)
	end)
end
