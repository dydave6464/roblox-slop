-- The moving things of the regions: their rules, and Movers with stand-ins for the engine.
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local roblox = require("@lune/roblox")

local MoverRules = require("../src/shared/MoverRules")

local V, CF = roblox.Vector3, roblox.CFrame
local GRAVITY = 196.2

local function signal()
	local s = { handlers = {} }
	function s.Connect(_self, f)
		table.insert(s.handlers, f)
	end
	function s.fire(...)
		for _, f in s.handlers do
			f(...)
		end
	end
	return s
end

local function part(props)
	props.attributes = props.attributes or {}
	props.Parent = props.Parent or {}
	function props.GetAttribute(_, name)
		return props.attributes[name]
	end
	function props.IsDescendantOf()
		return true
	end
	function props.IsA(_, class)
		return class == "BasePart"
	end
	return props
end

local function setup(tagged)
	local s = { clock = 10, server = 0, flying = false, sounds = {}, warnings = {}, states = {} }
	local step, removed, waiting = signal(), {}, {}
	local root = part({ Position = V.new(0, 3, 0), Size = V.new(2, 2, 1), AssemblyLinearVelocity = V.zero, Anchored = false })
	local humanoid = { HipHeight = 2, Health = 100, FloorMaterial = roblox.Enum.Material.Air, ChangeState = function(_, state)
		table.insert(s.states, state)
	end }
	s.root, s.humanoid = root, humanoid
	local character = {
		FindFirstChild = function()
			return root
		end,
		FindFirstChildOfClass = function()
			return humanoid
		end,
	}
	local services = {
		CollectionService = {
			GetInstanceAddedSignal = function()
				return signal()
			end,
			GetInstanceRemovedSignal = function(_, tag)
				removed[tag] = removed[tag] or signal()
				return removed[tag]
			end,
			GetTagged = function(_, tag)
				return tagged[tag] or {}
			end,
		},
		Players = { LocalPlayer = { Character = character } },
		ReplicatedStorage = { WaitForChild = function()
			return { WaitForChild = function()
				return MoverRules
			end }
		end },
		RunService = { PreSimulation = step },
	}
	local env = {
		game = { GetService = function(_, name)
			return services[name]
		end },
		script = { Parent = {
			FlightController = { isFlying = function()
				return s.flying
			end },
			Sounds = { playAt = function(key, _, props)
				table.insert(s.sounds, { key, props })
			end },
		} },
		require = function(m)
			return m
		end,
		workspace = { Gravity = GRAVITY, CurrentCamera = { CFrame = CF.new(0, 10, 0) }, GetServerTimeNow = function()
			return s.server
		end },
		os = { clock = function()
			return s.clock
		end },
		task = { defer = function(f)
			coroutine.wrap(f)()
		end, wait = function() -- until s.later
			table.insert(waiting, coroutine.running())
			coroutine.yield()
		end },
		warn = function(text)
			table.insert(s.warnings, text)
		end,
		Enum = roblox.Enum, Vector3 = V, CFrame = CF,
	}
	local Movers = luau.load(luau.compile(fs.readFile("src/client/Movers.luau")), {
		debugName = "Movers",
		environment = setmetatable(env, { __index = getfenv() }),
	})()
	Movers.start()
	s.removed = removed
	function s.later()
		local now = waiting
		waiting = {}
		for _, thread in now do
			assert(coroutine.resume(thread))
		end
		return #now
	end
	-- one frame; `at`: server time
	function s.frame(at, dt)
		s.server = at or s.server + (dt or 1 / 60)
		s.clock += dt or 1 / 60
		step.fire(dt or 1 / 60)
	end
	return s
end

local function geyserPool(attributes)
	local jet = { Rate = 0 }
	return part({ Position = V.new(0, 0, 0), Transparency = 0, attributes = attributes, Parent = { FindFirstChild = function()
		return { FindFirstChild = function()
			return jet
		end }
	end } }), jet
end

return function(t)
	t.describe("MoverRules", function()
		t.it("throws as high as asked", function()
			for _, height in { 5, 30, 62 } do
				local v = MoverRules.launchSpeed(height, GRAVITY)
				t.expect(v * v / (2 * GRAVITY)).toBeCloseTo(height, 1e-6)
			end
			t.expect(MoverRules.launchSpeed(-4, GRAVITY)).toBe(0)
		end)
		t.it("knows how long a throw lasts", function()
			t.expect(MoverRules.flightTime(50, 0, GRAVITY)).toBeCloseTo(2 * math.sqrt(100 / GRAVITY), 1e-9)
			t.expect(MoverRules.flightTime(50, 50, GRAVITY)).toBeCloseTo(math.sqrt(100 / GRAVITY), 1e-9)
			t.expect(MoverRules.flightTime(50, 90, GRAVITY) > 0).toBe(true)
		end)
		t.it("warns before every throw of a geyser", function()
			local last = nil
			for now = 0, 60, 0.05 do
				local phase, share = MoverRules.geyser(now, 6, 1.4)
				t.expect(share >= -1e-9 and share <= 1 + 1e-9).toBe(true)
				if phase == "on" and last ~= "on" and last ~= nil then
					t.expect(last).toBe("warning")
				end
				last = phase
			end
		end)
		t.it("moves a lift without a jump, up and down again", function()
			local last, top, bottom = MoverRules.lift(0, 56, 7, 4), 0, 56
			for now = 0, 66, 0.02 do
				local height, speed = MoverRules.lift(now, 56, 7, 4)
				t.expect(math.abs(height - last) < 0.4).toBe(true)
				t.expect(math.abs(speed) <= 1.6 * 56 / 7).toBe(true)
				last, top, bottom = height, math.max(top, height), math.min(bottom, height)
			end
			t.expect(top).toBeCloseTo(56, 1e-3)
			t.expect(bottom).toBeCloseTo(0, 1e-3)
		end)
		t.it("holds the ends of a bridge still", function()
			for now = 0, 20, 0.3 do
				for _, along in { 0, 1 } do
					local side, down, roll = MoverRules.sway(now, along, 1)
					t.expect(math.abs(side) + math.abs(down) + math.abs(roll) < 1e-9).toBe(true)
				end
			end
		end)
	end)

	t.describe("Movers", function()
		local attributes = { Height = 60, Every = 6, Lasts = 1.4, Radius = 6 }
		t.it("throws who stands in a geyser, only while it spouts, once", function()
			local pool, jet = geyserPool(attributes)
			local s = setup({ Geyser = { pool } })
			s.frame(3)
			t.expect(s.root.AssemblyLinearVelocity.Y).toBe(0)
			t.expect(jet.Rate).toBe(0)
			s.frame(5)
			t.expect(jet.Rate > 0).toBe(true)
			t.expect(s.root.AssemblyLinearVelocity.Y).toBe(0)
			s.frame(6)
			t.expect(s.root.AssemblyLinearVelocity.Y).toBeCloseTo(MoverRules.launchSpeed(60, GRAVITY), 1e-3)
			s.root.AssemblyLinearVelocity = V.zero
			s.frame(6.1)
			t.expect(s.root.AssemblyLinearVelocity.Y).toBe(0)
			t.expect(#s.warnings).toBe(0)
		end)
		t.it("leaves alone who flies, stands beside it, is dead or held", function()
			for _, change in {
				function(s)
					s.flying = true
				end,
				function(s)
					s.root.Position = V.new(9, 3, 0)
				end,
				function(s)
					s.humanoid.Health = 0
				end,
				function(s)
					s.root.Anchored = true
				end,
			} do
				local s = setup({ Geyser = { (geyserPool(attributes)) } })
				change(s)
				s.frame(6)
				t.expect(s.root.AssemblyLinearVelocity.Y).toBe(0)
			end
		end)
		t.it("carries them onto the ledge, and lets go when they start to fly", function()
			local own = table.clone(attributes)
			own.Target = V.new(50, 30, 0)
			local s = setup({ Geyser = { (geyserPool(own)) } })
			s.frame(6)
			local x, y, v = 0, 0, s.root.AssemblyLinearVelocity
			for _ = 1, 600 do -- the engine's part: gravity
				x, y = x + v.X / 240, y + v.Y / 240
				v -= V.new(0, GRAVITY / 240, 0)
				if v.Y < 0 and y <= 30 then
					break
				end
			end
			t.expect(math.abs(x - 50) < 2).toBe(true)
			s.root.AssemblyLinearVelocity = V.new(0, 20, 0) -- air held them up
			s.root.Position = V.new(20, 40, 0)
			s.frame(6.3)
			t.expect(s.root.AssemblyLinearVelocity.X > 20).toBe(true)
			s.flying = true
			s.root.AssemblyLinearVelocity = V.zero
			s.frame(6.4)
			t.expect(s.root.AssemblyLinearVelocity.X).toBe(0)
		end)
		t.it("bounces who comes down on a cap, not who walks under it", function()
			local cap = part({ CFrame = CF.new(0, 0, 0), Position = V.zero, Size = V.new(10, 1, 10), attributes = { Height = 40 } })
			local s = setup({ Bouncer = { cap } })
			s.root.Position = V.new(0, -4, 0)
			s.frame()
			t.expect(s.root.AssemblyLinearVelocity.Y).toBe(0)
			s.root.Position = V.new(0, 3.6, 0)
			s.root.AssemblyLinearVelocity = V.new(4, -30, 0)
			s.frame()
			t.expect(s.root.AssemblyLinearVelocity.Y).toBeCloseTo(MoverRules.launchSpeed(40, GRAVITY), 1e-3)
			t.expect(s.root.AssemblyLinearVelocity.X).toBe(4)
		end)
		t.it("lets a sinking lift through whoever stands under it", function()
			local floor = part({ CanCollide = true, Size = V.new(0.8, 13, 13) })
			local at = nil
			local cage = part({ PrimaryPart = floor, attributes = { Rise = 50, Travel = 7, Rest = 4 }, GetPivot = function()
				return CF.new(0, 0, 0)
			end, PivotTo = function(_, cf)
				at = cf
			end })
			local s = setup({ Lift = { cage } })
			s.frame(7.5) -- half way up
			t.expect(at.Position.Y).toBeCloseTo(25, 0.01)
			t.expect(floor.AssemblyLinearVelocity.Y > 0).toBe(true)
			t.expect(floor.CanCollide).toBe(true)
			local down = 11 + 4 + 6.6 -- nearly at the bottom, sinking
			local height = MoverRules.lift(down, 50, 7, 4)
			s.root.Position = V.new(0, height - 3, 0)
			s.frame(down)
			t.expect(floor.CanCollide).toBe(false)
			s.frame(22 + 1)
			t.expect(floor.CanCollide).toBe(true)
		end)
		t.it("gives the floor of a slide its speed, and again when it has lost it", function()
			local cf = CF.lookAt(V.zero, V.new(3, -4, 0))
			local slab = part({ CFrame = cf, Position = V.zero, AssemblyLinearVelocity = V.zero, attributes = { Speed = 30 } })
			local s = setup({ Slide = { slab } })
			for _ = 1, 2 do
				s.frame()
				t.expect((slab.AssemblyLinearVelocity - V.new(18, -24, 0)).Magnitude < 1e-3).toBe(true)
				slab.AssemblyLinearVelocity = V.zero
			end
			t.expect(#s.warnings).toBe(0)
		end)
		t.it("waits for the main part of a floating thing before it asks where that hangs", function()
			local at, here = nil, true
			local function shard()
				local model
				model = part({ attributes = { Rise = 2, Seconds = 8 }, IsDescendantOf = nil, GetPivot = function()
					return if model.PrimaryPart then CF.new(0, 40, 0) else CF.new(0, 7, 0)
				end, PivotTo = function(_, cf)
					at = cf.Position
				end })
				function model.IsDescendantOf()
					return here
				end
				return model
			end
			local model = shard()
			local s = setup({ Floater = { model } })
			s.frame(2)
			t.expect(at).toBeNil()
			s.later()
			s.frame(2)
			t.expect(at).toBeNil()
			model.PrimaryPart = part({})
			s.later()
			s.clock += 1 -- it looks round again
			s.frame(2) -- a quarter of the way: at the top
			t.expect(at.Y).toBeCloseTo(42, 1e-3)
			-- one that goes away meanwhile is let go
			at = nil
			s = setup({ Floater = { shard() } })
			here = false
			t.expect(s.later()).toBe(1)
			t.expect(s.later()).toBe(0)
			s.frame(2)
			t.expect(at).toBeNil()
			t.expect(#s.warnings).toBe(0)
		end)
		t.it("does nothing for what is far or gone, and one broken thing spoils nothing", function()
			local far = part({ CFrame = CF.new(900, 0, 0), Position = V.new(900, 0, 0), Size = V.new(10, 1, 10), attributes = { Height = 40 } })
			local broken = part({ attributes = {} })
			local good = part({ CFrame = CF.new(0, 0, 0), Position = V.zero, Size = V.new(10, 1, 10), attributes = { Height = 40 } })
			local s = setup({ Lift = { broken }, Bouncer = { far, good } })
			t.expect(#s.warnings).toBe(1)
			s.removed.Bouncer.fire(good)
			s.root.Position = V.new(0, 3.6, 0)
			s.frame()
			t.expect(s.root.AssemblyLinearVelocity.Y).toBe(0)
			s.root.Position = V.new(900, 3.6, 0)
			s.frame()
			t.expect(s.root.AssemblyLinearVelocity.Y).toBe(0)
		end)
	end)
end
