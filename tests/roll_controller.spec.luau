-- The client's side of the dodge roll with fake characters: the own movement, the store counted ahead
-- and corrected, what blocks a roll, and the bodies of everybody.
local roblox = require("@lune/roblox")

local Client = require("./helpers/client")
local Rig = require("./helpers/rig")
local FlightRules = require("../src/shared/FlightRules")
local GunRules = require("../src/shared/GunRules")
local TrailRules = require("../src/shared/TrailRules")

local V, CF, Enum = roblox.Vector3, roblox.CFrame, roblox.Enum
local DT = 1 / 60
local AHEAD, RIGHT = V.new(0, 0, -1), V.new(1, 0, 0)
local SERVER_TIME = 7000

local function setup(options)
	options = options or {}
	local s = { sent = {}, sounds = {}, ground = function()
		return 0
	end, reduced = false, open = false }
	local heartbeat, preSimulation, inputBegan = Rig.signal(), Rig.signal(), Rig.signal()
	local world
	local workspace = Rig.instance("Workspace")
	workspace.CurrentCamera = { CFrame = CF.lookAt(V.zero, V.new(1, -0.5, 0)) }
	function workspace.GetServerTimeNow()
		return world.now + SERVER_TIME
	end
	function workspace.Raycast(_, origin, down, params)
		assert(params.RespectCanCollide)
		local floor = s.ground(origin)
		return if floor and origin.Y + down.Y <= floor then {} else nil
	end
	local shared = { FlightRules = FlightRules, GunRules = GunRules, TrailRules = TrailRules }
	function shared.WaitForChild(_, name)
		return shared[name]
	end

	local function newPlayer(kind)
		local p = Rig.instance("Player")
		p.CharacterAdded = Rig.signal()
		function p.spawn()
			local c = Rig.character(kind or "Motor6D", workspace)
			local root, humanoid = c:FindFirstChild("HumanoidRootPart"), c:FindFirstChildOfClass("Humanoid")
			root.Size, root.Position, root.AssemblyMass, root.Anchored = V.new(2, 2, 1), V.new(0, 3, 0), 10, false
			humanoid.HipHeight, humanoid.PlatformStand, humanoid.FloorMaterial = 2, false, Enum.Material.Grass
			local states = {}
			function humanoid.GetStateEnabled(_, state)
				return states[state] ~= false
			end
			function humanoid.SetStateEnabled(_, state, on)
				states[state] = on
			end
			p.Character = c
			p.CharacterAdded.Fire(c)
			return c, root, humanoid
		end
		return p
	end
	local player, other = newPlayer(options.kind), newPlayer("AnimationConstraint")
	s.character, s.root, s.humanoid = player.spawn()
	s.otherCharacter, s.otherRoot = other.spawn()

	local services = {
		GuiService = setmetatable({}, { __index = function()
			return s.reduced
		end }),
		Players = {
			LocalPlayer = player,
			PlayerAdded = Rig.signal(),
			PlayerRemoving = Rig.signal(),
			GetPlayers = function()
				return { player, other }
			end,
		},
		ReplicatedStorage = { WaitForChild = function()
			return shared
		end },
		RunService = { Heartbeat = heartbeat, PreSimulation = preSimulation },
		UserInputService = { InputBegan = inputBegan, TouchEnabled = options.touch or false },
	}
	local globals = { Instance = { new = Rig.instance }, RaycastParams = { new = function()
		return {}
	end } }
	local function load(path, siblings)
		return Client.load(path, { services = services, workspace = workspace, globals = globals, siblings = siblings })
	end
	local Joints, jointsWorld = load("src/client/Joints.luau")
	local module
	module, world = load("src/client/RollController.luau", {
		Joints = Joints,
		RollPose = (load("src/client/RollPose.luau")),
		Remotes = { event = function(name)
			assert(name == "Roll")
			return { FireServer = function(_, direction)
				table.insert(s.sent, direction)
			end }
		end },
		Sounds = { play = function(name)
			table.insert(s.sounds, { name })
		end, playAt = function(name, at)
			table.insert(s.sounds, { name, at })
		end },
		Ui = { anyOpen = function()
			return s.open
		end },
		WingLooks = { colors = function(wing, mutation)
			assert(wing == "fire" and mutation == "gold")
			return nil, nil, roblox.Color3.new(1, 0.5, 0)
		end },
	})
	s.module, s.world, s.jointsWorld, s.player, s.other, s.workspace = module, world, jointsWorld, player, other, workspace
	s.changes = 0
	module.onChange(function()
		s.changes += 1
	end)
	module.start()

	-- Frames as the engine runs them; the root part moves as its LinearVelocity says.
	function s.run(seconds, each)
		for _ = 1, math.floor(seconds / DT + 0.5) do
			for _, joint in s.character:GetDescendants() do
				if joint.ClassName == "Motor6D" and s.animation then
					joint.Transform = s.animation
				end
			end
			preSimulation.Fire(DT)
			local lv = s.root:FindFirstChild("RollVelocity")
			if lv then
				s.root.AssemblyLinearVelocity = V.new(lv.PlaneVelocity.X, s.root.AssemblyLinearVelocity.Y, lv.PlaneVelocity.Y)
				if not s.wall then
					s.root.Position += V.new(lv.PlaneVelocity.X, 0, lv.PlaneVelocity.Y) * DT
				end
			end
			world.advance(DT)
			heartbeat.Fire(DT)
			if each then
				each()
			end
		end
	end
	function s.press(processed)
		inputBegan.Fire({ KeyCode = Enum.KeyCode.Q }, processed == true)
	end
	function s.fight(character)
		character = character or s.character
		character:SetAttribute("GunWing", "fire")
		character:SetAttribute("GunMutation", "gold")
		character:SetAttribute("RollCharges", 2)
		character:SetAttribute("Fighting", "crystal")
	end
	-- As the server answers a roll.
	function s.accept(character, charges, direction)
		character:SetAttribute("RollCharges", charges)
		character:SetAttribute("RollDirection", direction or AHEAD)
		character:SetAttribute("RollAt", world.now + SERVER_TIME)
	end
	s.charges = function()
		return (module.charges())
	end
	s.preSimulation = preSimulation
	return s
end

local function fighting(options)
	local s = setup(options)
	s.fight()
	s.run(1) -- the gun has formed
	return s
end

local function rootTransform(character)
	return character:FindFirstChild("Root", true).Transform
end

return function(t)
	t.describe("Own roll", function()
		t.it("goes 22 studs where one moves, in half a second", function()
			local s = fighting()
			s.humanoid.MoveDirection = RIGHT
			local from = s.root.Position
			s.press()
			t.expect(#s.sent).toBe(1)
			t.expect(s.sent[1]).toBe(RIGHT)
			t.expect(s.humanoid:GetStateEnabled(Enum.HumanoidStateType.Jumping)).toBe(false)
			s.run(0.25)
			t.expect(s.root.Position.X - from.X > 12).toBe(true)
			s.run(0.3)
			t.expect(s.root.Position.X - from.X).toBeCloseTo(22, 0.6)
			t.expect(s.root:FindFirstChild("RollVelocity")).toBeNil()
			t.expect(s.root:FindFirstChild("RollAttachment")).toBeNil()
			t.expect(s.humanoid:GetStateEnabled(Enum.HumanoidStateType.Jumping)).toBe(true)
			t.expect(s.humanoid.AutoRotate).toBe(true)
			t.expect(s.root.AssemblyLinearVelocity.X).toBeCloseTo(26, 2) -- runs on
			t.expect(#s.world.warnings).toBe(0)
		end)

		t.it("goes where the camera looks for one who stands, flat, and ends standing", function()
			local s = fighting()
			s.press()
			t.expect((s.sent[1] - RIGHT).Magnitude < 1e-3).toBe(true)
			s.root.AssemblyLinearVelocity = V.new(0, -5, 0)
			s.run(0.6)
			t.expect(s.root.AssemblyLinearVelocity.X).toBe(0)
			t.expect(s.root.AssemblyLinearVelocity.Y).toBe(-5) -- gravity's part is left alone
		end)

		t.it("stops at an edge above nothing, but goes down a step", function()
			for _, case in { { nil, 10 }, { -13, 22 }, { -15, 10 } } do
				local s = fighting()
				s.humanoid.MoveDirection = RIGHT
				s.ground = function(origin)
					return if origin.X < 10 then 0 else case[1]
				end
				s.press()
				s.run(0.6)
				if case[2] == 22 then
					t.expect(s.root.Position.X).toBeCloseTo(22, 0.6)
				else
					t.expect(s.root.Position.X < 10 and s.root.Position.X > 6).toBe(true)
				end
			end
		end)

		t.it("ends at once with a death, a flight, a teleport or a new character", function()
			for _, stop in {
				function(s) s.humanoid.Health = 0 end,
				function(s) s.humanoid.PlatformStand = true end,
				function(s) s.root.Position = V.new(0, 3, 500) end,
				function(s) s.root.Anchored = true end,
				function(s) s.player.spawn() end,
				function(s) s.character.Parent = nil end,
			} do
				local s = fighting()
				s.press()
				s.run(0.1)
				t.expect(s.root:FindFirstChild("RollVelocity") ~= nil).toBe(true)
				stop(s)
				s.run(DT)
				t.expect(s.root:FindFirstChild("RollVelocity")).toBeNil()
				t.expect(s.humanoid:GetStateEnabled(Enum.HumanoidStateType.Jumping)).toBe(true)
				t.expect(#s.world.warnings).toBe(0)
			end
		end)

		t.it("does not start where it makes no sense", function()
			for name, block in {
				panel = function(s) s.open = true end,
				dead = function(s) s.humanoid.Health = 0 end,
				meditating = function(s) s.character:SetAttribute("Meditating", true) end,
				flying = function(s) s.humanoid.PlatformStand = true end,
				air = function(s) s.humanoid.FloorMaterial = Enum.Material.Air end,
				over = function(s) s.character:SetAttribute("Fighting", nil) end,
				held = function(s) s.root.Anchored = true end,
			} do
				local s = fighting()
				block(s)
				s.press()
				t.expect(#s.sent).toBe(0)
				t.expect(s.module.isRolling(s.character)).toBe(false)
			end
			local s = fighting()
			s.press(true) -- typing
			t.expect(#s.sent).toBe(0)
			s = setup()
			s.press()
			s.fight()
			s.run(0.8)
			s.press() -- the gun still forms
			t.expect(#s.sent).toBe(0)
			s.run(0.2)
			s.press()
			t.expect(#s.sent).toBe(1)
		end)
	end)

	t.describe("Own store", function()
		t.it("is counted ahead and comes back one by one", function()
			local s = fighting()
			t.expect(s.charges()).toBe(2)
			local changes = s.changes
			s.press()
			t.expect(s.charges()).toBe(1)
			t.expect(s.changes).toBe(changes + 1)
			s.press() -- still rolling
			t.expect(#s.sent).toBe(1)
			s.accept(s.character, 1)
			s.run(1)
			s.press()
			s.accept(s.character, 0)
			t.expect(s.charges()).toBe(0)
			s.run(1)
			s.press()
			t.expect(#s.sent).toBe(2)
			local charges, progress = s.module.charges()
			t.expect(charges).toBe(0)
			t.expect(progress).toBeCloseTo(0.5, 0.02)
			changes = s.changes
			s.run(2.1)
			t.expect(s.charges()).toBe(1)
			t.expect(s.changes).toBe(changes + 1)
			s.run(4)
			t.expect(s.charges()).toBe(2)
			t.expect(s.changes).toBe(changes + 2)
		end)

		t.it("gets a refused roll back after a second", function()
			local s = fighting()
			s.press()
			s.run(0.9)
			t.expect(s.charges()).toBe(1)
			s.run(0.3)
			t.expect(s.charges()).toBe(2)
		end)

		t.it("is not put wrong by late answers", function()
			local s = fighting()
			s.press()
			s.run(0.65)
			s.press()
			t.expect(#s.sent).toBe(2)
			s.accept(s.character, 1) -- the answer to the first one only
			t.expect(s.charges()).toBe(0)
			s.run(0.2)
			s.accept(s.character, 0)
			t.expect(s.charges()).toBe(0)
			local _, progress = s.module.charges()
			t.expect(progress).toBeCloseTo(0.85 / 4, 0.02)
		end)

		local function leave(s)
			s.character:SetAttribute("Fighting", nil)
			for _, name in { "RollCharges", "RollAt", "RollDirection" } do
				s.character:SetAttribute(name, nil)
			end
		end

		t.it("is as one left it when one comes back into the same fight", function()
			local s = fighting()
			s.press()
			s.accept(s.character, 1)
			s.run(0.7)
			s.press()
			s.accept(s.character, 0)
			leave(s)
			s.run(0.5)
			s.character:SetAttribute("Fighting", "crystal") -- the server's number comes after it
			t.expect(s.charges()).toBe(0)
			s.character:SetAttribute("RollCharges", 0)
			local charges, progress = s.module.charges()
			t.expect(charges).toBe(0)
			t.expect(progress).toBeCloseTo(1.2 / 4, 0.02)
			s.run(2.9)
			t.expect(s.charges()).toBe(1)
			-- the server knows better
			leave(s)
			s.character:SetAttribute("Fighting", "crystal")
			s.character:SetAttribute("RollCharges", 2)
			t.expect(s.charges()).toBe(2)
		end)

		t.it("is full in the fight of another planet and at the next awakening", function()
			local s = fighting()
			s.press()
			s.accept(s.character, 1)
			leave(s)
			s.character:SetAttribute("Fighting", "volcanic")
			t.expect(s.charges()).toBe(2)
			s.run(1)
			s.press()
			s.accept(s.character, 1)
			leave(s)
			s.run(10)
			s.character:SetAttribute("Fighting", "volcanic")
			t.expect(s.charges()).toBe(2)
		end)
	end)

	t.describe("Bodies", function()
		t.it("turn once around and are given back to the animation", function()
			local s = fighting()
			s.animation = CF.Angles(0.2, 0, 0)
			s.humanoid.MoveDirection = RIGHT
			s.press()
			t.expect(s.module.isRolling(s.character)).toBe(true)
			local upsideDown = false
			s.run(0.55, function()
				upsideDown = upsideDown or rootTransform(s.character).UpVector.Y < -0.9
			end)
			t.expect(upsideDown).toBe(true)
			t.expect(s.module.isRolling(s.character)).toBe(true)
			s.run(0.1)
			t.expect(s.module.isRolling(s.character)).toBe(false)
			s.animation = nil
			t.expect((rootTransform(s.character).Position).Magnitude < 1e-3).toBe(true)
			t.expect(rootTransform(s.character).UpVector.Y).toBeCloseTo(math.cos(0.2), 1e-3)
			t.expect(s.preSimulation.live).toBe(0) -- nothing runs while nobody rolls
			t.expect(#s.jointsWorld.warnings).toBe(0)
		end)

		t.it("of others roll from RollAt, once, and not for old news", function()
			local s = setup()
			s.fight(s.otherCharacter)
			s.otherCharacter:SetAttribute("RollAt", SERVER_TIME - 5)
			t.expect(s.module.isRolling(s.otherCharacter)).toBe(false)
			s.accept(s.otherCharacter, 1, RIGHT)
			t.expect(s.module.isRolling(s.otherCharacter)).toBe(true)
			t.expect(s.module.isRolling(s.character)).toBe(false)
			t.expect(#s.sent).toBe(0)
			local upsideDown = false
			s.run(0.65, function()
				upsideDown = upsideDown or rootTransform(s.otherCharacter).UpVector.Y < -0.9
			end)
			t.expect(upsideDown).toBe(true)
			t.expect(s.module.isRolling(s.otherCharacter)).toBe(false)
			t.expect(s.otherRoot:FindFirstChild("RollVelocity")).toBeNil() -- their own client moves them
			s.otherCharacter:SetAttribute("RollAt", nil)
			t.expect(s.module.isRolling(s.otherCharacter)).toBe(false)
			t.expect(s.module.isRolling(nil)).toBe(false)
		end)

		t.it("do not start again when the server confirms the own roll", function()
			local s = fighting()
			s.press()
			s.run(0.2)
			s.accept(s.character, 1)
			t.expect(#s.sounds).toBe(1)
			s.run(0.42)
			t.expect(s.module.isRolling(s.character)).toBe(false)
		end)

		t.it("stop when a character leaves in the middle", function()
			local s = setup()
			s.fight(s.otherCharacter)
			s.accept(s.otherCharacter, 1)
			s.run(0.2)
			s.otherCharacter.Parent = nil
			s.run(DT)
			t.expect(s.module.isRolling(s.otherCharacter)).toBe(false)
			t.expect(s.preSimulation.live).toBe(0)
			t.expect(rootTransform(s.otherCharacter)).toBe(CF.new())
			s.run(1)
			t.expect(#s.world.warnings).toBe(0)
		end)

		t.it("of R6 slide without a pose", function()
			local s = fighting()
			s.humanoid.RigType = Enum.HumanoidRigType.R6
			s.press()
			t.expect(s.module.isRolling(s.character)).toBe(true)
			s.run(0.65)
			t.expect(rootTransform(s.character)).toBe(CF.new())
			t.expect(s.module.isRolling(s.character)).toBe(false)
			t.expect(#s.world.warnings).toBe(0)
		end)
	end)

	t.describe("Roll effects", function()
		local function effects(s)
			local trails, dust = 0, 0
			for _, d in s.root:GetDescendants() do
				trails += if d.ClassName == "Trail" then 1 else 0
				dust += if d.ClassName == "ParticleEmitter" then d.emitted else 0
			end
			return trails, dust
		end

		t.it("are a trail in the wing's colour and dust, both gone afterwards", function()
			local s = fighting()
			local before = #s.root:GetDescendants()
			s.press()
			t.expect({ effects(s) }).toEqual({ 1, 14 })
			t.expect(s.sounds[1][1]).toBe("roll")
			s.run(1)
			t.expect(#s.root:GetDescendants()).toBe(before)
			local touch = fighting({ touch = true })
			touch.press()
			t.expect({ effects(touch) }).toEqual({ 1, 7 })
		end)

		t.it("sound at the place of the others, and apart from that for the own player", function()
			local s = fighting()
			s.press()
			t.expect(s.sounds).toEqual({ { "roll" } })
			s.fight(s.otherCharacter)
			s.accept(s.otherCharacter, 1)
			t.expect(#s.sounds).toBe(2)
			t.expect(s.sounds[2]).toEqual({ "roll", s.otherRoot.Position })
		end)

		t.it("are left out with ReducedMotion, where the body slides crouched", function()
			local s = fighting()
			s.reduced = true
			s.press()
			t.expect({ effects(s) }).toEqual({ 0, 0 })
			local lowest = 0
			s.run(0.6, function()
				local root = rootTransform(s.character)
				t.expect(root.UpVector.Y > 0.99).toBe(true)
				lowest = math.min(lowest, root.Position.Y)
			end)
			t.expect(lowest < -0.3).toBe(true)
			t.expect(s.root.Position.X).toBeCloseTo(22, 0.6)
		end)
	end)
end
