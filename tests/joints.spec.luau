-- Joints: layers of poses over the animation, on both kinds of joints.
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local roblox = require("@lune/roblox")
local Rig = require("./helpers/rig")

local CF = roblox.CFrame

local function setup(kind)
	local s = { warnings = {} }
	local world = Rig.instance("Workspace", "Workspace")
	local frame = Rig.signal()
	local env = {
		game = { GetService = function()
			return { PreSimulation = frame }
		end },
		workspace = world,
		Enum = roblox.Enum,
		CFrame = CF,
		warn = function(text)
			table.insert(s.warnings, text)
		end,
	}
	s.Joints = luau.load(luau.compile(fs.readFile("src/client/Joints.luau")), { debugName = "Joints", environment = setmetatable(env, { __index = getfenv() }) })()
	s.world, s.frame = world, frame
	s.character = Rig.character(kind or "Motor6D", world)
	function s.joint(name, character)
		for _, d in (character or s.character):GetDescendants() do
			if d.Name == name and d.Transform then
				return d
			end
		end
		return nil
	end
	-- a frame: the Animator writes (nil: it is throttled), then the simulation is about to begin
	function s.run(animation)
		for name, transform in animation or {} do
			s.joint(name).Transform = transform
		end
		frame.Fire(1 / 60)
	end
	return s
end

local function angle(cf)
	local x = cf:ToEulerAnglesXYZ()
	return math.deg(x)
end
local function turn(x)
	return CF.Angles(math.rad(x), 0, 0)
end

return function(t)
	t.describe("Joints", function()
		t.it("blends a layer over the animation by its weight, on both kinds of joints", function()
			for _, kind in { "Motor6D", "AnimationConstraint" } do
				local s = setup(kind)
				local layer = s.Joints.layer(s.character, "gun", 20)
				layer:set("RightShoulder", turn(80), 1)
				layer:set("Waist", turn(40), 0.5)
				for _, swing in { 30, -30, 10 } do
					s.run({ RightShoulder = turn(swing), Waist = turn(0), LeftHip = turn(swing) })
					t.expect(angle(s.joint("RightShoulder").Transform)).toBeCloseTo(80, 1e-3)
					t.expect(angle(s.joint("Waist").Transform)).toBeCloseTo(20, 1e-3)
					t.expect(angle(s.joint("LeftHip").Transform)).toBeCloseTo(swing, 1e-3)
				end
			end
		end)

		t.it("does not add up while the Animator is throttled, and gives back what it wanted", function()
			local s = setup()
			local layer = s.Joints.layer(s.character, "gun", 20)
			layer:set("Waist", turn(40), 0.5)
			s.run({ Waist = turn(10) })
			for _ = 1, 20 do
				s.run()
			end
			t.expect(angle(s.joint("Waist").Transform)).toBeCloseTo(25, 1e-3)
			layer:clear("Waist")
			s.run()
			t.expect(angle(s.joint("Waist").Transform)).toBeCloseTo(10, 1e-3)
		end)

		t.it("lets the higher priority win, whatever the order they came in", function()
			for _, order in { { "mining", "gun", "roll" }, { "roll", "gun", "mining" } } do
				local s = setup()
				local priority, layers = { mining = 10, gun = 20, roll = 30 }, {}
				for _, name in order do
					layers[name] = s.Joints.layer(s.character, name, priority[name])
				end
				layers.mining:set("RightShoulder", turn(10), 1)
				layers.gun:set("RightShoulder", turn(20), 1)
				layers.roll:set("RightShoulder", turn(60), 0.5)
				s.run({ RightShoulder = turn(5) })
				t.expect(angle(s.joint("RightShoulder").Transform)).toBeCloseTo(40, 1e-3)
				layers.roll:remove()
				s.run({ RightShoulder = turn(5) })
				t.expect(angle(s.joint("RightShoulder").Transform)).toBeCloseTo(20, 1e-3)
				layers.gun:clear()
				s.run({ RightShoulder = turn(5) })
				t.expect(angle(s.joint("RightShoulder").Transform)).toBeCloseTo(10, 1e-3)
			end
		end)

		t.it("gives the same layer for the same name", function()
			local s = setup()
			local a = s.Joints.layer(s.character, "gun", 20)
			t.expect(s.Joints.layer(s.character, "gun", 20) == a).toBe(true)
			t.expect(s.Joints.layer(s.character, "roll", 30) == a).toBe(false)
		end)

		t.it("has no layer for an R6 or an unfinished character", function()
			local s = setup()
			s.character:FindFirstChildOfClass("Humanoid").RigType = roblox.Enum.HumanoidRigType.R6
			t.expect(s.Joints.layer(s.character, "gun", 20)).toBeNil()
			s = setup()
			s.joint("RightElbow"):Destroy()
			t.expect(s.Joints.layer(s.character, "gun", 20)).toBeNil()
			t.expect(s.frame.live).toBe(0)
		end)

		t.it("takes no NaN weight and keeps weights between 0 and 1", function()
			local s = setup()
			local layer = s.Joints.layer(s.character, "gun", 20)
			layer:set("Waist", turn(40), 3)
			layer:set("Waist", turn(70), 0 / 0)
			s.run({ Waist = turn(0) })
			t.expect(angle(s.joint("Waist").Transform)).toBeCloseTo(40, 1e-3)
			layer:set("NoSuchJoint", turn(1), 1)
			s.run()
			t.expect(#s.warnings).toBe(0)
		end)

		t.it("puts everything back and stops with the last layer", function()
			local s = setup()
			t.expect(s.frame.live).toBe(0)
			local layer = s.Joints.layer(s.character, "gun", 20)
			t.expect(s.frame.live).toBe(1)
			layer:set("Waist", turn(40), 1)
			s.run({ Waist = turn(10) })
			layer:remove()
			layer:remove()
			layer:set("Waist", turn(40), 1)
			t.expect(angle(s.joint("Waist").Transform)).toBeCloseTo(10, 1e-3)
			t.expect(s.frame.live).toBe(0)
			t.expect(s.character.AncestryChanged.live + s.character.DescendantAdded.live + s.character.Destroying.live).toBe(0)
		end)

		t.it("lets go of a character that streams out or is destroyed, and starts anew when it is back", function()
			for _, how in { "stream", "destroy" } do
				local s = setup()
				local layer = s.Joints.layer(s.character, "gun", 20)
				layer:set("Waist", turn(40), 1)
				s.run({ Waist = turn(10) })
				local waist = s.joint("Waist")
				if how == "stream" then
					s.character.Parent = nil
				else
					s.character:Destroy()
				end
				t.expect(layer.gone).toBe(true)
				t.expect(angle(waist.Transform)).toBeCloseTo(10, 1e-3)
				t.expect(s.frame.live).toBe(0)
				t.expect(s.Joints.layer(s.character, "gun", 20)).toBeNil()
				if how == "stream" then
					s.character.Parent = s.world
					local again = s.Joints.layer(s.character, "gun", 20)
					t.expect(again ~= nil and again ~= layer).toBe(true)
				end
			end
		end)

		t.it("lets go of the dead", function()
			local s = setup()
			local humanoid = s.character:FindFirstChildOfClass("Humanoid")
			local layer = s.Joints.layer(s.character, "gun", 20)
			layer:set("Waist", turn(40), 1)
			s.run({ Waist = turn(10) })
			humanoid.Health = 0
			humanoid.Died.Fire()
			t.expect(layer.gone).toBe(true)
			t.expect(angle(s.joint("Waist").Transform)).toBeCloseTo(10, 1e-3)
			t.expect(s.Joints.layer(s.character, "gun", 20)).toBeNil()
		end)

		t.it("goes on with new joints, and ends when one is missing", function()
			local s = setup()
			local layer = s.Joints.layer(s.character, "gun", 20)
			layer:set("Waist", turn(40), 1)
			s.run({ Waist = turn(10) })
			local old = s.joint("Waist")
			local torso = old.Parent
			old.Parent = nil
			Rig.joint("AnimationConstraint", "Waist", s.character:FindFirstChild("LowerTorso"), torso, old.C0, old.C1)
			s.run()
			t.expect(angle(old.Transform)).toBeCloseTo(10, 1e-3)
			t.expect(angle(s.joint("Waist").Transform)).toBeCloseTo(40, 1e-3)
			t.expect(layer.gone).toBe(false)
			s.joint("LeftHip"):Destroy()
			s.run()
			t.expect(layer.gone).toBe(true)
			t.expect(angle(s.joint("Waist").Transform)).toBeCloseTo(0, 1e-3)
		end)

		t.it("runs a pose between the animation and the writing, and survives its errors", function()
			for _, kind in { "Motor6D", "AnimationConstraint" } do
				local s = setup(kind)
				local layer = s.Joints.layer(s.character, "gun", 20)
				local stopBad = s.Joints.beforeStep(function()
					error("broken")
				end)
				local stop = s.Joints.beforeStep(function()
					local c0, c1, now = s.Joints.frames(s.character, "Waist")
					t.expect(c0.Position.Y).toBeCloseTo(0.2, 1e-5)
					t.expect(c1.Position.Y).toBeCloseTo(-0.8, 1e-5)
					layer:set("Waist", now * turn(5), 1)
				end)
				for _, lean in { 10, 20 } do
					s.run({ Waist = turn(lean) })
					s.run() -- throttled: not 5 degrees more
					t.expect(angle(s.joint("Waist").Transform)).toBeCloseTo(lean + 5, 1e-3)
				end
				t.expect(#s.warnings).toBe(1)
				t.expect(s.Joints.frames(s.character, "NoSuchJoint")).toBeNil()
				stop()
				stopBad()
				layer:remove()
				t.expect(s.frame.live).toBe(0)
			end
		end)
	end)
end
