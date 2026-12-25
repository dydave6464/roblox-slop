-- BossAnim run against stand-ins: it poses a rigged guardian, leaves the hand-built one and
-- missing parts alone, and drops its per-frame work when nothing is in sight.
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local roblox = require("@lune/roblox")

local BossRig = require("../src/shared/BossRig")
local Catalog = require("../src/shared/Catalog")
local LeviathanRules = require("../src/shared/LeviathanRules")

local CF, V3 = roblox.CFrame, roblox.Vector3

local function world(missing)
	local w = { now = 100, clock = 10, connected = 0, events = {}, models = {}, stalls = {} }
	local camera = { CFrame = CF.new(0, 0, 0), FieldOfView = 70, ViewportSize = { X = 1600, Y = 900 } }
	w.camera = camera
	local function event(name)
		w.events[name] = w.events[name] or {
			OnClientEvent = {
				Connect = function(_, fn)
					w.events[name].fire = fn
				end,
			},
		}
		return w.events[name]
	end

	function w.model(name, rigName, anchored)
		local model = { Name = name, Parent = true, descendants = {} }
		function model:IsA(class)
			return class == "Model"
		end
		function model:GetDescendants()
			return self.descendants
		end
		function model:GetAttribute(attribute)
			return self[attribute]
		end
		function model:GetPivot()
			return CF.new(0, 20, -50)
		end
		function model:FindFirstChild()
			return nil
		end
		model.parts, model.motors = {}, {}
		if rigName then
			local root = { Name = "Root", Parent = model, CFrame = CF.new(0, 20, -50), Position = V3.new(0, 20, -50) }
			model.PrimaryPart = root
			for _, info in BossRig.models[rigName].joints do
				if info.name ~= missing then
					local part = { Name = info.name, Parent = model, CFrame = CF.new(info.pos[1], info.pos[2], info.pos[3]) }
					model.parts[info.name] = part
					local part0 = if info.parent then model.parts[info.parent] else root
					local motor = {
						Parent = part0,
						Part0 = part0,
						Part1 = part,
						C0 = CF.identity,
						C1 = CF.identity,
						IsA = function(_, class)
							return class == "Motor6D"
						end,
					}
					model.motors[info.name] = motor
					table.insert(model.descendants, motor)
				end
			end
		end
		return model
	end

	local loop
	local services = {
		CollectionService = {
			GetTagged = function(_, tag)
				return w.stalls[tag] or {}
			end,
		},
		GuiService = { ReducedMotionEnabled = false },
		Players = { LocalPlayer = { Parent = true } },
		ReplicatedStorage = {
			WaitForChild = function()
				return {
					WaitForChild = function(_, name)
						return name
					end,
				}
			end,
		},
		RunService = {
			PreSimulation = {
				Connect = function(_, fn)
					w.step = fn
					w.connected += 1
					return {
						Disconnect = function()
							w.step = nil
							w.connected -= 1
						end,
					}
				end,
			},
		},
		UserInputService = { TouchEnabled = false },
	}
	w.services = services
	local env = {
		game = {
			GetService = function(_, name)
				return services[name]
			end,
		},
		script = { Parent = { Remotes = "Remotes" } },
		require = function(what)
			if what == "BossRig" then
				return BossRig
			elseif what == "Catalog" then
				return Catalog
			elseif what == "LeviathanRules" then
				return LeviathanRules
			end
			return {
				event = event,
				fn = function()
					return {
						InvokeServer = function()
							return {}
						end,
					}
				end,
			}
		end,
		workspace = {
			CurrentCamera = camera,
			FindFirstChild = function(_, name)
				return w.models[name]
			end,
			GetServerTimeNow = function()
				return w.now
			end,
		},
		task = {
			spawn = function(fn)
				local thread = coroutine.create(fn)
				assert(coroutine.resume(thread))
				if coroutine.status(thread) == "suspended" then
					loop = thread
				end
			end,
			wait = function()
				coroutine.yield()
			end,
		},
		os = {
			clock = function()
				return w.clock
			end,
		},
		CFrame = CF,
		Vector3 = V3,
	}
	local anim = luau.load(luau.compile(fs.readFile("src/client/BossAnim.luau")), {
		debugName = "BossAnim",
		environment = setmetatable(env, { __index = getfenv() }),
	})()
	anim.start()
	function w.scan()
		assert(coroutine.resume(loop))
	end
	function w.frames(n)
		for _ = 1, n do
			w.clock += 1 / 60
			w.now += 1 / 60
			if w.step then
				w.step(1 / 60)
			end
		end
	end
	return w
end

local function armPitch(model)
	local _, _, _, _, _, _, _, cos, _, _, sin = model.motors.RightArm.C0:GetComponents()
	return math.deg(math.atan2(sin, cos)) % 360
end

local function planetOf(boss)
	for id, p in Catalog.planets do
		if p.boss == boss then
			return id
		end
	end
	error("no planet for " .. boss)
end

return function(t)
	t.describe("BossAnim", function()
		t.it("does nothing per frame with no guardian, and stops when it despawns", function()
			local w = world()
			t.expect(w.connected).toBe(0)
			local model = w.model("Guardian_crystal", "crystal_golem")
			w.models.Guardian_crystal = model
			w.scan()
			t.expect(w.connected).toBe(1)
			w.frames(30)
			model.Parent = nil
			w.models.Guardian_crystal = nil
			w.scan()
			t.expect(w.connected).toBe(0)
		end)

		t.it("leaves the hand-built guardian alone", function()
			local w = world()
			w.models.Guardian_crystal = w.model("Guardian_crystal", nil)
			w.scan()
			t.expect(w.connected).toBe(0)
		end)

		t.it("raises the arms before a slam lands and rests with reduced motion", function()
			local w = world()
			local model = w.model("Guardian_crystal", "crystal_golem")
			w.models.Guardian_crystal = model
			local planet
			for id, p in Catalog.planets do
				if p.boss == "crystal_golem" then
					planet = id
				end
			end
			w.models = { ["Guardian_" .. planet] = model }
			w.scan()
			w.events.BossState.fire({ planetId = planet, state = "active", health = 100, maxHealth = 100 })
			w.events.BossAttack.fire({ planetId = planet, kind = "ground_slam", landsAt = w.now + 1.5 })
			w.frames(70)
			local raised = armPitch(model)
			t.expect(raised > 120 and raised < 200).toBe(true)
			w.events.BossState.fire({ planetId = planet, state = "active", health = 40, maxHealth = 100 })
			w.frames(200)
			t.expect(armPitch(model) < 30 or armPitch(model) > 330).toBe(true)
			w.services.GuiService.ReducedMotionEnabled = true
			w.scan()
			t.expect(w.connected).toBe(0)
			t.expect(armPitch(model)).toBeCloseTo(0, 0.01)
		end)

		t.it("puts a guardian back to rest when it leaves the world", function()
			local w = world()
			local planet = planetOf("crystal_golem")
			local model = w.model("Guardian", "crystal_golem")
			w.models["Guardian_" .. planet] = model
			w.scan()
			w.events.BossAttack.fire({ planetId = planet, kind = "ground_slam", landsAt = w.now + 1.5 })
			w.frames(70)
			model.Parent = nil
			w.frames(1)
			t.expect(armPitch(model)).toBeCloseTo(0, 0.01)
		end)

		t.it("puts a guardian back to rest when its parts are gone before it", function()
			local w = world()
			local planet = planetOf("crystal_golem")
			local model = w.model("Guardian", "crystal_golem")
			w.models["Guardian_" .. planet] = model
			w.scan()
			w.events.BossAttack.fire({ planetId = planet, kind = "ground_slam", landsAt = w.now + 1.5 })
			w.frames(70)
			t.expect(armPitch(model) > 120).toBe(true)
			-- streamed out part by part: left bent, that would count as its rest when it returns
			for _, part in model.parts do
				part.Parent = nil
			end
			model.Parent = nil
			w.frames(1)
			t.expect(armPitch(model)).toBeCloseTo(0, 0.01)
		end)

		t.it("poses the new joints of a guardian whose parts streamed out and in", function()
			local w = world()
			local planet = planetOf("crystal_golem")
			local model = w.model("Guardian", "crystal_golem")
			w.models["Guardian_" .. planet] = model
			w.scan()
			for _, part in model.parts do
				part.Parent = nil
			end
			local again = w.model("Guardian", "crystal_golem")
			model.descendants, model.motors = again.descendants, again.motors
			w.scan()
			w.events.BossAttack.fire({ planetId = planet, kind = "ground_slam", landsAt = w.now + 1.5 })
			w.frames(70)
			t.expect(armPitch(model) > 120).toBe(true)
		end)

		t.it("poses the Rift Leviathan, of no planet, by where its attack goes", function()
			local function turned(turn)
				local w = world()
				local model = w.model("Guardian_star_arena", "rift_leviathan")
				w.models.Guardian_star_arena = model
				w.scan()
				t.expect(w.connected).toBe(1)
				w.events.BossState.fire({ planetId = "star_arena", state = "active", health = 1, maxHealth = 1 })
				w.frames(300) -- it has arrived
				w.events.BossAttack.fire({ planetId = "star_arena", kind = "rift_breath", warning = 2.5, landsAt = w.now + 2.5, zones = { { shape = "fan", turn = turn, angle = 34, seconds = 1.5 } } })
				w.frames(190)
				local pose = {}
				for name, motor in model.motors do
					pose[name] = { motor.C0:GetComponents() }
				end
				w.events.BossState.fire({ planetId = "star_arena", state = "idle" })
				w.models.Guardian_star_arena, model.Parent = nil, nil
				w.scan()
				t.expect(w.connected).toBe(0)
				return pose
			end
			local left, right = turned(-20), turned(20)
			local most = 0
			for name, at in left do
				for i, value in at do
					most = math.max(most, math.abs(value - right[name][i]))
				end
			end
			t.expect(most > 0.1).toBe(true)
		end)

		t.it("holds a defeated guardian's pose for the burst and then lets go of it", function()
			local w = world()
			local planet = planetOf("crystal_golem")
			local model = w.model("Guardian", "crystal_golem")
			w.models["Guardian_" .. planet] = model
			w.scan()
			w.events.BossState.fire({ planetId = planet, state = "active", health = 1, maxHealth = 100 })
			w.events.BossAttack.fire({ planetId = planet, kind = "ground_slam", landsAt = w.now + 1.5 })
			w.frames(70)
			local pose = armPitch(model)
			-- the state may arrive before the burst does
			w.events.BossState.fire({ planetId = planet, state = "cooldown", health = 0, maxHealth = 0 })
			w.frames(3)
			t.expect(armPitch(model)).toBe(pose)
			model.Burst = w.now
			w.scan()
			t.expect(w.connected).toBe(0)
			t.expect(armPitch(model)).toBe(pose)
		end)

		t.it("keeps the pose also when the burst is marked before the state arrives", function()
			local w = world()
			local planet = planetOf("crystal_golem")
			local model = w.model("Guardian", "crystal_golem")
			w.models["Guardian_" .. planet] = model
			w.scan()
			w.events.BossState.fire({ planetId = planet, state = "active", health = 1, maxHealth = 100 })
			w.events.BossAttack.fire({ planetId = planet, kind = "ground_slam", landsAt = w.now + 1.5 })
			w.frames(70)
			local pose = armPitch(model)
			model.Burst = w.now
			w.scan()
			t.expect(w.connected).toBe(0)
			t.expect(armPitch(model)).toBe(pose)
		end)

		t.it("does not pose a burst guardian that streams back in", function()
			local w = world()
			local planet = planetOf("crystal_golem")
			local model = w.model("Guardian", "crystal_golem")
			w.models["Guardian_" .. planet] = model
			w.scan()
			w.events.BossState.fire({ planetId = planet, state = "active", health = 1, maxHealth = 100 })
			w.frames(10)
			model.Burst = w.now
			w.events.BossState.fire({ planetId = planet, state = "cooldown", health = 0, maxHealth = 0 })
			model.Parent = nil
			w.models["Guardian_" .. planet] = nil
			w.frames(1)
			w.scan()
			t.expect(w.connected).toBe(0)
			local again = w.model("Guardian", "crystal_golem")
			again.Burst = model.Burst
			w.models["Guardian_" .. planet] = again
			w.scan()
			w.frames(10)
			t.expect(w.connected).toBe(0)
			t.expect(armPitch(again)).toBe(0)
		end)

		t.it("does not pose a guardian that is off screen", function()
			local w = world()
			local planet = planetOf("crystal_golem")
			local model = w.model("Guardian", "crystal_golem")
			w.models["Guardian_" .. planet] = model
			w.camera.CFrame = CF.Angles(0, math.pi, 0) -- looking the other way
			w.scan()
			w.events.BossAttack.fire({ planetId = planet, kind = "ground_slam", landsAt = w.now + 1.5 })
			w.frames(70)
			t.expect(armPitch(model)).toBeCloseTo(0, 0.01)
			w.camera.CFrame = CF.identity
			w.frames(1)
			t.expect(armPitch(model) > 120).toBe(true)
		end)

		t.it("idles at half rate on touch, and attacks at full rate", function()
			local w = world()
			local planet = planetOf("crystal_golem")
			local model = w.model("Guardian", "crystal_golem")
			w.services.UserInputService.TouchEnabled = true
			w.models["Guardian_" .. planet] = model
			w.scan()
			local function changes()
				local n, last = 0, model.motors.RightForearm.C0
				for _ = 1, 20 do
					w.frames(1)
					if model.motors.RightForearm.C0 ~= last then
						n, last = n + 1, model.motors.RightForearm.C0
					end
				end
				return n
			end
			t.expect(changes()).toBe(10)
			w.events.BossAttack.fire({ planetId = planet, kind = "ground_slam", landsAt = w.now + 1.5 })
			t.expect(changes()).toBe(20)
		end)

		t.it("gives the alien its idle at a stall and aboard the Nomad's ship", function()
			for tag, moves in { Merchant = true, Alien = true, NomadShip = false } do
				local w = world()
				local alien = w.model("alien_merchant", "alien_merchant")
				w.stalls[tag] = {
					{
						FindFirstChild = function(_, name)
							return if name == "alien_merchant" then alien else nil
						end,
					},
				}
				w.scan()
				local rest = alien.parts.Head.CFrame
				w.frames(40)
				t.expect(w.connected).toBe(if moves then 1 else 0)
				t.expect(alien.parts.Head.CFrame ~= rest).toBe(moves)
			end
		end)

		t.it("works with a part missing", function()
			local w = world("LeftArm_Crystals")
			local planet
			for id, p in Catalog.planets do
				if p.boss == "lava_titan" then
					planet = id
				end
			end
			local model = w.model("Guardian", "lava_titan")
			w.models["Guardian_" .. planet] = model
			w.scan()
			w.events.BossAttack.fire({ planetId = planet, kind = "lava_wave", landsAt = w.now + 1.5 })
			w.frames(120)
			t.expect(w.connected).toBe(1)
		end)
	end)
end
