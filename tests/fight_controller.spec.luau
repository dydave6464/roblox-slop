-- FightController with real GunPose and Joints on fake bodies: guns come, change and go with the
-- attributes, for the own player and for others, and nothing stays behind however a fight ends.
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local roblox = require("@lune/roblox")
local Catalog = require("../src/shared/Catalog")
local GunModels = require("../src/shared/GunModels")
local GunRules = require("../src/shared/GunRules")
local Rig = require("./helpers/rig")

local V, CF = roblox.Vector3, roblox.CFrame
local DT = 1 / 60
local AHEAD = V.new(0, 0, -1)

local function setup()
	local s = { now = 0, warnings = {}, sounds = {}, folds = {}, built = {}, sent = {}, blocks = {}, flying = false, fires = {}, heard = {}, bound = {} }
	local world = Rig.instance("Workspace", "Workspace")
	local rendered, simulated = Rig.signal(), Rig.signal()
	local queue = {}
	s.still = { ReducedMotionEnabled = false }
	s.camera = { CFrame = CF.new(0, 10, 20), Focus = CF.new(0, 10, 7) }
	world.CurrentCamera = s.camera

	local me = Rig.instance("Player", "Me")
	me.UserId = 1
	s.players = { me }
	local Players = { LocalPlayer = me, PlayerAdded = Rig.signal(), PlayerRemoving = Rig.signal() }
	function Players.GetPlayers()
		return s.players
	end
	function Players.GetPlayerByUserId(_, id)
		for _, p in s.players do
			if p.UserId == id then
				return p
			end
		end
		return nil
	end
	local shared = { Catalog = Catalog, GunModels = GunModels, GunRules = GunRules, Rules = { gunSlots = function(profile, held)
		s.held = held
		return profile.slots
	end } }
	function shared.WaitForChild(_, name)
		return shared[name]
	end
	local services = {
		GuiService = s.still,
		Players = Players,
		ReplicatedStorage = { WaitForChild = function()
			return shared
		end },
		RunService = { RenderStepped = rendered, PreSimulation = simulated, BindToRenderStep = function(_, name, priority, f)
			s.bound[name] = { priority = priority, run = f }
		end, UnbindFromRenderStep = function(_, name)
			s.bound[name] = nil
		end },
	}
	local siblings = Rig.instance("Folder", "Client")
	local modules = {}
	local task = {}
	function task.spawn(f, ...)
		f(...)
	end
	function task.defer(f, ...)
		table.insert(queue, table.pack(f, ...))
	end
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
		os = { clock = function()
			return s.now
		end },
		typeof = function(value)
			return roblox.TypeOf and roblox.TypeOf(value) or typeof(value)
		end,
		task = task,
		warn = function(text)
			table.insert(s.warnings, text)
		end,
		require = function(module)
			return modules[module] or module
		end,
		script = { Parent = siblings },
	}
	local function load(name)
		return luau.load(luau.compile(fs.readFile("src/client/" .. name .. ".luau")), { debugName = name, environment = setmetatable(env, { __index = getfenv() }) })()
	end

	siblings.WingVisuals = { fold = function(character, on, seconds)
		s.folds[character] = { on = on, seconds = seconds }
		return { CF.new(1, 2, 3) }
	end }
	siblings.WingLooks = { colors = function(wingType, mutation)
		return "c1", "c2", wingType .. "/" .. tostring(mutation)
	end }
	-- the stand-in guns: what was asked of each
	s.guns = {}
	local GunVisuals = {}
	function GunVisuals.build(wingType, mutation, stars)
		if s.broken then
			error("no such gun")
		end
		local model = Rig.instance("Model", "Something")
		local grip = Rig.instance("Part", "Grip", model)
		grip.CFrame, model.PrimaryPart = CF.new(), grip
		function model.PivotTo(_, cframe)
			grip.CFrame = cframe
		end
		Rig.instance("Attachment", "LeftGrip", grip).CFrame = CF.new(0, 0.4, -1.8)
		s.guns[model] = { wingType = wingType, mutation = mutation, stars = stars }
		s.last = model
		return model
	end
	function GunVisuals.form(model, sources, seconds)
		s.guns[model].formed = { sources = sources, seconds = seconds }
	end
	function GunVisuals.unform(model, targets, seconds)
		s.guns[model].unformed = { targets = targets, seconds = seconds }
	end
	function GunVisuals.change(old, new, seconds)
		s.guns[new].changed = { from = old, seconds = seconds }
	end
	function GunVisuals.recoil(model, strength)
		s.guns[model].recoil = strength
	end
	siblings.GunVisuals = GunVisuals
	siblings.FlightController = {
		isFlying = function()
			return s.flying
		end,
		isFloating = function()
			return false
		end,
		block = function(reason, on)
			s.blocks[reason] = on
		end,
	}
	siblings.Sounds = {
		play = function(name)
			table.insert(s.sounds, name)
		end,
		playAt = function(name)
			table.insert(s.sounds, "far " .. name)
		end,
	}
	siblings.State = { get = function()
		return s.profile
	end, onChange = function(fn)
		s.profileChanged = fn
	end }
	siblings.BlastController = { aim = function()
		return s.target
	end, onFire = function(fn)
		s.fire = fn
	end }
	siblings.Remotes = {
		event = function(name)
			return { FireServer = function(_, ...)
				table.insert(s.sent, { name, ... })
			end }
		end,
		fast = function(name)
			s.fastName = name
			return { OnClientEvent = { Connect = function(_, fn)
				s.blastFx = fn
			end } }
		end,
	}
	siblings.Joints = load("Joints")
	siblings.GunPose = load("GunPose")
	s.Fight = load("FightController")
	s.world, s.rendered, s.simulated, s.me, s.siblings, s.modules = world, rendered, simulated, me, siblings, modules
	s.Players = Players

	function s.settle()
		while #queue > 0 do
			local call = table.remove(queue, 1)
			call[1](table.unpack(call, 2, call.n))
		end
	end
	function s.run(seconds, each)
		for _ = 1, math.max(1, math.floor(seconds / DT + 0.5)) do
			s.now += DT
			-- a frame as Roblox has it: what is bound before the camera, the camera, the RenderStepped event, the bodies
			for _, step in table.clone(s.bound) do
				assert(step.priority < roblox.Enum.RenderPriority.Camera.Value, "only what comes before the camera")
				step.run(DT)
			end
			if s.onCamera then
				s.onCamera()
			end
			rendered.Fire(DT)
			simulated.Fire(DT)
			for _, p in s.players do
				if p.Character then
					Rig.solve(p.Character)
				end
			end
			if each then
				each()
			end
		end
	end
	function s.join(id)
		local p = Rig.instance("Player", "P" .. id)
		p.UserId = id
		p.CharacterAdded, p.CharacterRemoving = Rig.signal(), Rig.signal()
		table.insert(s.players, p)
		Players.PlayerAdded.Fire(p)
		return p
	end
	function s.spawn(p, character)
		character = character or Rig.character("AnimationConstraint", world)
		p.Character = character
		p:GetPropertyChangedSignal("Character").Fire()
		p.CharacterAdded.Fire(character)
		s.settle()
		return character
	end
	function s.enter(character, wingType, slot)
		character:SetAttribute("Fighting", "crystal")
		character:SetAttribute("GunWing", wingType or "starter")
		character:SetAttribute("GunMutation", "shiny")
		character:SetAttribute("GunStars", 2)
		character:SetAttribute("GunSlot", slot or 1)
		s.settle()
	end
	function s.leave(character)
		for _, name in { "Fighting", "GunWing", "GunMutation", "GunStars", "GunSlot" } do
			character:SetAttribute(name, nil)
		end
		s.settle()
	end
	-- the guns of a character that still exist
	function s.held(character)
		local list = {}
		for _, child in character:GetChildren() do
			if child.ClassName == "Model" then
				table.insert(list, child)
			end
		end
		return list
	end
	function s.count(class)
		local n = 0
		for _, d in world:GetDescendants() do
			n += if d.ClassName == class then 1 else 0
		end
		return n
	end
	me.CharacterAdded, me.CharacterRemoving = Rig.signal(), Rig.signal()
	s.Fight.start()
	s.humanoid = function(character)
		return character:FindFirstChildOfClass("Humanoid")
	end
	return s
end

local function angle(a, b)
	return math.deg(math.acos(math.clamp(a.Unit:Dot(b.Unit), -1, 1)))
end
local function pointing(gun)
	local mount = gun.PrimaryPart:FindFirstChild("GunMount")
	return (mount.Part0.CFrame * mount.C0).LookVector
end

return function(t)
	t.describe("Guns of the fighters", function()
		t.it("fold the wings into the gun, change it and fold it back", function()
			local s = setup()
			local c = s.spawn(s.me)
			s.enter(c, "starter")
			local gun = s.held(c)[1]
			t.expect(gun.Name).toBe("Gun")
			t.expect(s.guns[gun].wingType).toBe("starter")
			t.expect(s.guns[gun].mutation).toBe("shiny")
			t.expect(s.guns[gun].stars).toBe(2)
			t.expect(#s.guns[gun].formed.sources).toBe(1)
			t.expect(s.guns[gun].formed.seconds).toBe(GunRules.FORM)
			t.expect(s.folds[c].on).toBe(true)
			s.run(1)

			c:SetAttribute("GunSlot", 2)
			c:SetAttribute("GunWing", "void")
			s.settle()
			t.expect(gun.Name).toBe("OldGun")
			local new = c:FindFirstChild("Gun")
			t.expect(new:GetAttribute("GunId")).toBe("launcher")
			t.expect(s.guns[new].changed.from == gun).toBe(true)
			t.expect(s.guns[new].changed.seconds).toBe(GunRules.SWITCH)
			gun:Destroy() -- GunVisuals, halfway
			s.run(1)

			s.leave(c)
			t.expect(s.folds[c].on).toBe(false)
			t.expect(s.guns[new].unformed.seconds).toBe(GunRules.UNFORM)
			t.expect(c:FindFirstChild("Gun")).toBeNil()
			new:Destroy() -- GunVisuals, at the end
			s.run(1)
			t.expect(#s.held(c)).toBe(0)
			t.expect(s.rendered.live + s.simulated.live).toBe(0) -- nothing runs without a fight
			t.expect(table.concat(s.sounds, " ")).toBe("gun_form gun_switch gun_unform")
			t.expect(#s.warnings).toBe(0)
		end)

		t.it("are built once although the attributes come one by one", function()
			local s = setup()
			local c = s.spawn(s.me)
			s.enter(c)
			s.enter(c)
			local n = 0
			for _ in s.guns do
				n += 1
			end
			t.expect(n).toBe(1)
		end)

		t.it("change also between two equal wings", function()
			local s = setup()
			local c = s.spawn(s.me)
			s.enter(c, "starter", 1)
			local first = c:FindFirstChild("Gun")
			c:SetAttribute("GunSlot", 2)
			s.settle()
			local second = c:FindFirstChild("Gun")
			t.expect(second ~= first).toBe(true)
			t.expect(s.guns[second].changed.from == first).toBe(true)
			t.expect(s.sounds[#s.sounds]).toBe("gun_switch")
		end)

		t.it("show at once on somebody who comes into sight in the middle of a fight", function()
			local s = setup()
			s.spawn(s.me)
			local other = s.join(2)
			local c = Rig.character("Motor6D", s.world)
			c:SetAttribute("Fighting", "crystal")
			c:SetAttribute("GunWing", "fire")
			s.spawn(other, c)
			local gun = c:FindFirstChild("Gun")
			t.expect(gun:GetAttribute("GunId")).toBe("scatter")
			t.expect(s.guns[gun].formed).toBeNil()
			t.expect(s.folds[c].seconds).toBe(0)
			-- far away and back, some parts later than others
			c.Parent = nil
			s.settle()
			t.expect(#s.held(c)).toBe(0)
			t.expect(s.simulated.live).toBe(0)
			local hand = c:FindFirstChild("RightHand")
			hand.Parent = nil
			c.Parent = s.world
			s.settle()
			t.expect(#s.held(c)).toBe(0)
			hand.Parent = c
			s.settle()
			t.expect(#s.held(c)).toBe(1)
			t.expect(c:FindFirstChild("Gun").PrimaryPart:FindFirstChild("GunMount").Part0 == hand).toBe(true)
			t.expect(#s.sounds).toBe(0)
		end)

		t.it("follow a new hand in the middle of the fight", function()
			local s = setup()
			local c = s.spawn(s.me)
			s.enter(c)
			s.run(0.5)
			local fresh = Rig.character("Motor6D", nil)
			local hand = fresh:FindFirstChild("RightHand")
			c:FindFirstChild("RightHand"):Destroy()
			hand.Parent = c
			s.settle()
			s.run(0.5)
			t.expect(#s.held(c)).toBe(1)
			t.expect(c:FindFirstChild("Gun").PrimaryPart:FindFirstChild("GunMount").Part0 == hand).toBe(true)
			t.expect(#s.warnings).toBe(0)
		end)

		t.it("go at once with a death, a new character and a player who leaves", function()
			for _, how in { "death", "respawn", "leaves", "destroyed" } do
				local s = setup()
				s.spawn(s.me)
				local other = s.join(2)
				local c = s.spawn(other)
				s.enter(c)
				s.run(0.3)
				if how == "death" then
					s.humanoid(c).Health = 0
					s.humanoid(c).Died.Fire()
				elseif how == "respawn" then
					s.spawn(other)
				elseif how == "leaves" then
					table.remove(s.players, 2)
					s.Players.PlayerRemoving.Fire(other)
				else
					c:Destroy()
				end
				s.settle()
				t.expect(#s.held(c)).toBe(0)
				s.run(0.1)
				t.expect(s.rendered.live + s.simulated.live).toBe(0)
				if how == "respawn" or how == "leaves" then
					t.expect(c:GetAttributeChangedSignal("Fighting").live).toBe(0)
				end
			end
		end)

		t.it("leave no second gun when a fight begins again while the last one folds back", function()
			local s = setup()
			local c = s.spawn(s.me)
			s.enter(c)
			s.run(0.2)
			s.leave(c)
			s.run(0.1)
			s.enter(c)
			t.expect(#s.held(c)).toBe(1)
			s.run(1)
			t.expect(angle(pointing(c:FindFirstChild("Gun")), s.camera.CFrame.LookVector) < 5).toBe(true)
		end)

		t.it("do not stop the fight when one cannot be built, or for a wing nobody knows", function()
			local s = setup()
			local c = s.spawn(s.me)
			s.enter(c, "no_such_wing")
			t.expect(#s.held(c)).toBe(0)
			s.broken = true
			c:SetAttribute("GunWing", "starter")
			s.settle()
			t.expect(#s.warnings).toBe(1)
			t.expect(s.Fight.isFighting()).toBe(true)
			s.run(0.1)
			s.leave(c)
			s.run(1)
			t.expect(s.rendered.live).toBe(0)
		end)
	end)

	t.describe("Aim and recoil", function()
		t.it("points the own gun at what the pointer is on, else where the camera looks", function()
			local s = setup()
			local c = s.spawn(s.me)
			s.enter(c)
			s.target = V.new(10, 30, -60)
			s.run(1)
			t.expect(angle(pointing(c:FindFirstChild("Gun")), s.target - V.new(0, 0.6, 0)) < 1).toBe(true)
			s.target = nil
			s.run(0.6)
			t.expect(angle(pointing(c:FindFirstChild("Gun")), AHEAD) < 1).toBe(true)
			s.target = V.new(0, 1, 1) -- on the own body
			s.run(0.3)
			t.expect(angle(pointing(c:FindFirstChild("Gun")), AHEAD) < 1).toBe(true)
		end)

		t.it("points another's gun where they shot last, and after 1.5 s where they face", function()
			local s = setup()
			s.spawn(s.me)
			local other = s.join(2)
			local c = s.spawn(other)
			s.enter(c, "crystal_wings")
			s.run(1)
			local shot = V.new(-0.3, 0.6, -1).Unit
			s.blastFx({ shooter = 2, origin = V.zero, direction = shot * 3, gun = "lance" })
			local gun = c:FindFirstChild("Gun")
			t.expect(s.guns[gun].recoil > 0.9).toBe(true)
			s.run(1.4)
			t.expect(angle(pointing(gun), shot) < 1).toBe(true)
			s.run(0.55) -- before it is lowered
			t.expect(angle(pointing(gun), AHEAD) < 8).toBe(true)
		end)

		t.it("takes nothing broken from the wire, and not the own shot twice", function()
			local s = setup()
			local c = s.spawn(s.me)
			s.enter(c)
			local gun = c:FindFirstChild("Gun")
			for _, fx in { 1, {}, { shooter = 1, direction = AHEAD, gun = "rifle" }, { shooter = 2, direction = AHEAD }, { shooter = 9, direction = "x" }, { shooter = 9, direction = V.new(0 / 0, 0, 0) }, { shooter = "a", direction = AHEAD } } do
				s.blastFx(fx)
			end
			t.expect(s.guns[gun].recoil).toBeNil()
			s.fire("rifle", V.zero)
			local light = s.guns[gun].recoil
			s.fire("launcher", V.zero)
			t.expect(light > 0 and s.guns[gun].recoil > 2 * light).toBe(true)
			t.expect(s.fastName).toBe("BlastFx")
		end)
	end)

	t.describe("The own body in a fight", function()
		t.it("cannot fly and turns to the aim, and has everything back afterwards", function()
			local s = setup()
			local c = s.spawn(s.me)
			t.expect(s.blocks.fight).toBe(false)
			s.humanoid(c).CameraOffset = V.new(0, 0.5, 0)
			s.enter(c)
			t.expect(s.blocks.fight).toBe(true)
			s.target = V.new(50, 40, 0)
			s.run(1)
			t.expect(s.humanoid(c).AutoRotate).toBe(false)
			local align = c:FindFirstChild("HumanoidRootPart"):FindFirstChild("FightOrientation") or c:FindFirstChild("HumanoidRootPart"):FindFirstChildOfClass("AlignOrientation")
			t.expect(align.Enabled).toBe(true)
			t.expect(angle(align.CFrame.LookVector, V.new(1, 0, 0)) < 0.1).toBe(true)
			t.expect((s.humanoid(c).CameraOffset - V.new(1.6, 1.1, 0)).Magnitude < 0.05).toBe(true)
			s.leave(c)
			t.expect(s.blocks.fight).toBe(false)
			t.expect(s.humanoid(c).AutoRotate).toBe(true)
			t.expect(s.count("AlignOrientation")).toBe(0)
			t.expect((s.humanoid(c).CameraOffset - V.new(1.6, 1.1, 0)).Magnitude < 0.05).toBe(true) -- eased
			s.run(2)
			t.expect(s.humanoid(c).CameraOffset.Y).toBeCloseTo(0.5, 1e-6)
			t.expect(s.humanoid(c).CameraOffset.X).toBe(0)
			t.expect(s.rendered.live).toBe(0)
		end)

		t.it("keeps the camera beside its own view, however the body is turned, and still with ReducedMotion", function()
			local s = setup()
			local c = s.spawn(s.me)
			local root = c:FindFirstChild("HumanoidRootPart")
			root.CFrame = CF.Angles(0, math.rad(-90), 0)
			s.enter(c)
			s.run(1.5)
			local seen = root.CFrame:VectorToWorldSpace(s.humanoid(c).CameraOffset)
			t.expect((seen - V.new(1.6, 0.6, 0)).Magnitude < 0.02).toBe(true)
			s.still.ReducedMotionEnabled = true
			s.run(DT)
			t.expect(s.humanoid(c).CameraOffset.Magnitude).toBe(0)
			s.run(1)
			t.expect(s.humanoid(c).CameraOffset.Magnitude).toBe(0)
		end)

		t.it("does not move the camera while the body turns fast to another aim", function()
			local s = setup()
			local c = s.spawn(s.me)
			local root = c:FindFirstChild("HumanoidRootPart")
			s.enter(c)
			s.run(1.5)
			local most, turn, goal = 0, 0, 0
			s.onCamera = function() -- where the camera script puts it: the offset in the root as it stands now
				local seen = root.CFrame:VectorToWorldSpace(s.humanoid(c).CameraOffset)
				most = math.max(most, (seen - V.new(1.6, 0.6, 0)).Magnitude)
			end
			for _, aim in { 31, -20, 60 } do -- the pointer goes from something near to something far behind it
				goal = aim
				s.run(0.5, function()
					turn += (goal - turn) * (1 - math.exp(-40 * DT)) -- as fast as its AlignOrientation turns it
					root.CFrame = CF.Angles(0, math.rad(turn), 0)
				end)
			end
			t.expect(most < 0.02).toBe(true)
			s.leave(c)
			s.run(2)
			t.expect(next(s.bound)).toBeNil()
		end)

		t.it("leaves the camera in the player's own eyes, and beside them again further out", function()
			local s = setup()
			local c = s.spawn(s.me)
			local out = s.camera.CFrame
			s.camera.CFrame = s.camera.Focus * CF.new(0, 0, 0.5)
			s.humanoid(c).CameraOffset = V.new(0, 0.5, 0)
			s.enter(c)
			s.run(1.5, function()
				t.expect((s.humanoid(c).CameraOffset - V.new(0, 0.5, 0)).Magnitude).toBe(0)
			end)
			s.camera.CFrame = out
			s.run(1.5)
			t.expect((s.humanoid(c).CameraOffset - V.new(1.6, 1.1, 0)).Magnitude < 0.02).toBe(true)
			s.camera.CFrame = s.camera.Focus * CF.new(0, 0, 0.5)
			s.run(1.5)
			t.expect((s.humanoid(c).CameraOffset - V.new(0, 0.5, 0)).Magnitude).toBe(0)
		end)

		t.it("is left to the glide until it stands", function()
			local s = setup()
			local c = s.spawn(s.me)
			s.flying, s.humanoid(c).AutoRotate = true, false -- as FlightController has it
			s.enter(c)
			s.run(0.5)
			t.expect(c:FindFirstChild("HumanoidRootPart"):FindFirstChildOfClass("AlignOrientation").Enabled).toBe(false)
			s.flying, s.humanoid(c).AutoRotate = false, true
			s.run(0.1)
			t.expect(s.humanoid(c).AutoRotate).toBe(false)
			t.expect(c:FindFirstChild("HumanoidRootPart"):FindFirstChildOfClass("AlignOrientation").Enabled).toBe(true)
			s.leave(c)
			t.expect(s.humanoid(c).AutoRotate).toBe(true)
			-- a fight that ends on the way down: the flight goes on and keeps AutoRotate
			s.flying, s.humanoid(c).AutoRotate = true, false
			s.enter(c)
			s.run(0.1)
			s.leave(c)
			t.expect(s.humanoid(c).AutoRotate).toBe(false)
		end)

		t.it("is let go by a death and is free in the next life", function()
			local s = setup()
			local c = s.spawn(s.me)
			local changes = 0
			s.Fight.onChange(function()
				changes += 1
			end)
			s.enter(c)
			s.run(0.5)
			t.expect(changes).toBe(1)
			s.humanoid(c).Health = 0
			s.humanoid(c).Died.Fire()
			t.expect(s.Fight.isFighting()).toBe(false)
			t.expect(changes).toBe(2)
			t.expect(#s.held(c)).toBe(0)
			t.expect(s.blocks.fight).toBe(false)
			t.expect(s.count("AlignOrientation")).toBe(0)
			local new = s.spawn(s.me)
			s.run(0.5)
			t.expect(s.humanoid(new).AutoRotate).toBe(true)
			t.expect(s.humanoid(new).CameraOffset.Magnitude).toBe(0)
			t.expect(s.rendered.live + s.simulated.live).toBe(0)
		end)

		t.it("starts over with a new Humanoid or root in the same character", function()
			local s = setup()
			local c = s.spawn(s.me)
			s.enter(c)
			s.run(0.2)
			local old = s.humanoid(c)
			local new = Rig.instance("Humanoid", "Humanoid")
			new.Health, new.RigType, new.AutoRotate, new.CameraOffset = 100, old.RigType, true, V.zero
			old.Parent = nil
			new.Parent = c
			s.settle()
			s.run(0.5)
			t.expect(old.AutoRotate).toBe(true)
			t.expect(old.CameraOffset.Magnitude).toBe(0)
			t.expect(new.AutoRotate).toBe(false)
			t.expect(s.count("AlignOrientation")).toBe(1)
			s.leave(c)
			t.expect(new.AutoRotate).toBe(true)
		end)
	end)

	t.describe("Slots", function()
		local function wing(id, wingType)
			return { id = id, wingType = wingType, mutation = "normal" }
		end
		t.it("list the weapons with gun and colour", function()
			local s = setup()
			t.expect(#s.Fight.slots()).toBe(0) -- no profile yet
			s.profile = { slots = { wing("a", "starter"), wing("b", "void") } }
			local slots = s.Fight.slots()
			t.expect(#slots).toBe(2)
			t.expect(slots[2].wing.id).toBe("b")
			t.expect(slots[2].gunId).toBe("launcher")
			t.expect(slots[2].color).toBe("void/normal")
		end)

		t.it("ask the server for another one only in a fight and only for one that is there", function()
			local s = setup()
			s.profile = { slots = { wing("a", "starter"), wing("b", "void") } }
			local c = s.spawn(s.me)
			s.Fight.select(2)
			t.expect(#s.sent).toBe(0)
			s.enter(c)
			t.expect(s.Fight.slot()).toBe(1)
			for _, n in { 1, 3, 0, "2", 1.5 } do
				s.Fight.select(n)
			end
			t.expect(#s.sent).toBe(0)
			s.Fight.select(2)
			t.expect(s.sent[1][1]).toBe("SelectGun")
			t.expect(s.sent[1][2]).toBe(2)
			-- no own shot while the server changes the weapon
			local pauses = {}
			s.siblings.BlastController.pause = function(seconds)
				table.insert(pauses, seconds)
			end
			s.Fight.select(2) -- asked for already
			t.expect(#pauses).toBe(0)
			t.expect(#s.sent).toBe(1)
			s.Fight.select(1) -- changed their mind before the server has answered
			t.expect(pauses[1]).toBe(GunRules.SWITCH)
			t.expect(#s.sent).toBe(2)
			t.expect(s.sent[2][2]).toBe(1)
		end)

		local function armed()
			local s = setup()
			s.profile = { slots = { wing("a", "starter"), wing("b", "void"), wing("c", "fire") } }
			local c = s.spawn(s.me)
			s.enter(c)
			-- the server's answer
			return s, c, function(slot)
				c:SetAttribute("GunSlot", slot)
				s.settle()
			end
		end

		t.it("count from the slot asked for until the server has answered", function()
			local s, _, answer = armed()
			t.expect(s.Fight.wanted()).toBe(1)
			s.Fight.select(2)
			t.expect(s.Fight.wanted()).toBe(2)
			t.expect(s.Fight.slot()).toBe(1)
			s.Fight.select(s.Fight.wanted() + 1) -- the wheel, twice in a hurry
			t.expect(s.sent[2][2]).toBe(3)
			answer(2) -- to the first one
			t.expect(s.Fight.wanted()).toBe(3)
			answer(3)
			t.expect(s.Fight.wanted()).toBe(3)
			s.Fight.select(1)
			t.expect(#s.sent).toBe(3)
		end)

		t.it("end on the last one asked for: 2, then 1, before any answer", function()
			local s, _, answer = armed()
			s.Fight.select(2)
			s.Fight.select(1)
			t.expect(s.sent[2][2]).toBe(1)
			answer(2)
			t.expect(s.Fight.wanted()).toBe(1)
			s.Fight.select(1)
			t.expect(#s.sent).toBe(2)
			answer(1)
			s.Fight.select(2)
			t.expect(#s.sent).toBe(3)
		end)

		t.it("can be asked for again a second after a request the server refused", function()
			local s = armed()
			s.Fight.select(2)
			s.now += 0.9
			s.Fight.select(2)
			t.expect(#s.sent).toBe(1)
			s.now += 0.2
			t.expect(s.Fight.wanted()).toBe(1)
			s.Fight.select(2)
			t.expect(#s.sent).toBe(2)
		end)

		t.it("forget what was asked for when the fight ends", function()
			local s, c = armed()
			s.Fight.select(2)
			s.leave(c)
			t.expect(s.Fight.wanted()).toBe(1)
			s.enter(c)
			s.Fight.select(2)
			t.expect(#s.sent).toBe(2)
		end)

		t.it("are those round the wing the server says is held", function()
			local s = setup()
			s.profile = { slots = { wing("a", "starter"), wing("b", "void") } }
			s.Fight.slots()
			t.expect(s.held).toBeNil()
			local c = s.spawn(s.me)
			local n = 0
			s.enter(c)
			s.Fight.onChange(function()
				n += 1
			end)
			c:SetAttribute("GunSlot", 2)
			c:SetAttribute("GunWingId", "b")
			s.settle()
			s.Fight.slots()
			t.expect(s.held).toEqual({ slot = 2, id = "b" })
			t.expect(n).toBe(1)
			c:SetAttribute("GunWingId", "c") -- another wing in the same slot
			s.settle()
			t.expect(n).toBe(2)
			s.leave(c)
			s.Fight.slots()
			t.expect(s.held).toBeNil()
		end)

		t.it("tell when the fight, the slot or the profile changes", function()
			local s = setup()
			local n = 0
			s.Fight.changed.onChange(function()
				n += 1
			end)
			local c = s.spawn(s.me)
			local before = n
			s.enter(c)
			t.expect(n).toBe(before + 1)
			c:SetAttribute("GunSlot", 2)
			c:SetAttribute("GunWing", "void")
			s.settle()
			t.expect(n).toBe(before + 2)
			t.expect(s.Fight.slot()).toBe(2)
			s.profileChanged({})
			t.expect(n).toBe(before + 3)
			s.leave(c)
			t.expect(n).toBe(before + 4)
			t.expect(s.Fight.slot()).toBe(1)
		end)
	end)
end
