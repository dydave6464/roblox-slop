-- The client side of the small finds, with finds built by the real FindBuilder.
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local roblox = require("@lune/roblox")

local FindRules = require("../src/shared/FindRules")
local Space = require("../src/shared/Space")
local WorldLight = require("../src/shared/WorldLight")

local V = roblox.Vector3
local rbx = {}
for _, name in { "Instance", "Vector3", "CFrame", "Color3", "Enum", "ColorSequence", "NumberSequence" } do
	rbx[name] = roblox[name]
end

local function load(path, services, globals)
	local env = table.clone(rbx)
	env.require = function(m)
		return m
	end
	env.game = {
		GetService = function(_self, name)
			return services[name]
		end,
	}
	for name, value in globals do
		env[name] = value
	end
	return luau.load(luau.compile(fs.readFile(path)), { environment = env, debugName = path })()
end

local Builder = load("src/server/FindBuilder.luau", { ReplicatedStorage = { Shared = { FindRules = FindRules, Space = Space, WorldLight = WorldLight } } }, {})

local function signal()
	local s = { handlers = {} }
	function s.Connect(_self, f)
		table.insert(s.handlers, f)
	end
	function s.Fire(...)
		for _, f in s.handlers do
			f(...)
		end
	end
	return s
end

local function setup()
	local s = { sounds = {}, moved = {}, time = 100, gui = { ReducedMotionEnabled = false } }
	local came, went, lit, step = signal(), signal(), signal(), signal()
	local events = { FindOpened = signal(), FindsOpened = signal(), Boost = signal() }
	local loops = {}
	local player = { attributes = {} }
	function player.GetAttribute(_self, name)
		return player.attributes[name]
	end
	function player.GetAttributeChangedSignal()
		return lit
	end
	local workspace = { CurrentCamera = { CFrame = rbx.CFrame.new(0, 0, 0) } }
	function workspace.GetServerTimeNow()
		return s.time
	end
	function workspace.BulkMoveTo(_self, parts, cframes)
		for i, p in parts do
			p.CFrame = cframes[i]
			table.insert(s.moved, p)
		end
	end
	local FindFx = load("src/client/FindFx.luau", {
		ReplicatedStorage = { WaitForChild = function()
			return { WaitForChild = function()
				return WorldLight
			end }
		end },
		CollectionService = {
			GetInstanceAddedSignal = function()
				return came
			end,
			GetInstanceRemovedSignal = function()
				return went
			end,
			GetTagged = function()
				return {}
			end,
		},
		GuiService = s.gui,
		Players = { LocalPlayer = player },
		RunService = { RenderStepped = step },
	}, {
		workspace = workspace,
		os = { clock = function()
			return s.time
		end },
		task = {
			spawn = function(f)
				local co = coroutine.create(f)
				table.insert(loops, co)
				assert(coroutine.resume(co))
			end,
			wait = function()
				coroutine.yield()
			end,
		},
		typeof = roblox.typeof or typeof,
		script = {
			Parent = {
				Remotes = {
					event = function(name)
						return { OnClientEvent = events[name] }
					end,
				},
				Sounds = {
					play = function(name)
						table.insert(s.sounds, name)
					end,
				},
			},
		},
	})
	FindFx.start()

	-- Lune's instances are not in a real workspace
	local function wrap(model)
		return setmetatable({
			IsDescendantOf = function()
				return true
			end,
		}, {
			__index = function(_self, name)
				local value = model[name]
				if type(value) == "function" then
					return function(_, ...)
						return value(model, ...)
					end
				end
				return value
			end,
		})
	end
	function s.stream(kind)
		local built = Builder.build({ id = "f", kind = kind, pos = { x = 100, y = 0, z = 0 }, facing = { x = 0, z = -1 } })
		s.model = built.model
		s.wrapped = wrap(built.model)
		came.Fire(s.wrapped)
		s.tick()
		return built
	end
	function s.again()
		went.Fire(s.wrapped)
		came.Fire(s.wrapped)
		s.tick()
	end
	s.out = function()
		went.Fire(s.wrapped)
	end
	function s.tick()
		for _, co in loops do
			if coroutine.status(co) == "suspended" then
				assert(coroutine.resume(co))
			end
		end
		step.Fire()
	end
	function s.open(id, first)
		events.FindOpened.Fire(id, first)
	end
	function s.remembered(ids)
		events.FindsOpened.Fire(ids)
	end
	function s.light(id)
		player.attributes.LitBeacon = id
		lit.Fire()
	end
	return s
end

return function(t)
	t.describe("FindFx", function()
		t.it("shows an opened chest empty, also after it streams out and in", function()
			local s = setup()
			local built = s.stream("drift_chest")
			local glow = s.model:FindFirstChild("Glow")
			local color = glow.Color
			t.expect(built.prompt.Enabled).toBe(true)
			s.open("other", true)
			t.expect(built.prompt.Enabled).toBe(true)
			s.open("f", true)
			t.expect(built.prompt.Enabled).toBe(false)
			t.expect(glow.Color == color).toBe(false)
			s.out()
			t.expect(glow.Color == color).toBe(true) -- put back while it is away
			s.again()
			t.expect(built.prompt.Enabled).toBe(false)
			t.expect(glow.Color == color).toBe(false)
			s.open("f", false)
			t.expect(s.sounds).toEqual({ "drift_chest_open", "drift_chest_open" }) -- a reminder makes no sound
		end)
		t.it("sways a chest where it hangs and swings its lid open once", function()
			local s = setup()
			s.stream("drift_chest")
			local body, lid = s.model:FindFirstChild("Body"), s.model:FindFirstChild("Lid")
			local base = s.model:GetAttribute("Base")
			local home = base * body:GetAttribute("Sways")
			local farthest = 0
			for _ = 1, 40 do
				s.time += 0.7
				s.tick()
				farthest = math.max(farthest, (body.CFrame.Position - home.Position).Magnitude)
			end
			t.expect(farthest > 0.3 and farthest < 1.5).toBe(true)
			local shut = body.CFrame:PointToObjectSpace(lid.CFrame.Position)
			local function lift() -- of the lid from its place on the body
				return (body.CFrame:PointToObjectSpace(lid.CFrame.Position) - shut).Magnitude
			end
			t.expect(lift() < 0.01).toBe(true)
			s.open("f", true)
			s.tick()
			t.expect(lift() < 0.01).toBe(true)
			s.time += 0.2
			s.tick()
			local halfway = lift()
			t.expect(halfway > 0.5).toBe(true)
			s.time += 2
			s.tick()
			t.expect(lift() > halfway + 0.5).toBe(true)
			-- and is simply open when it comes back into sight, or when nothing may move
			local open = lift()
			s.again()
			t.expect(math.abs(lift() - open) < 0.01).toBe(true)
			s.gui.ReducedMotionEnabled = true
			s.tick()
			t.expect(math.abs(lift() - open) < 0.01).toBe(true)
			t.expect((body.CFrame.Position - home.Position).Magnitude < 0.01).toBe(true)
		end)
		t.it("swings the lid as one piece", function()
			local s = setup()
			s.stream("drift_chest")
			local body, lid = s.model:FindFirstChild("Body"), {}
			for _, p in s.model:GetChildren() do
				if p:GetAttribute("Lid") then
					table.insert(lid, p)
				end
			end
			t.expect(#lid).toBe(7) -- three pieces of wood, two straps, the lit edge, the lock
			local function gaps()
				local out = {}
				for i, a in lid do
					for j = i + 1, #lid do
						table.insert(out, a.CFrame:ToObjectSpace(lid[j].CFrame))
					end
				end
				return out
			end
			local shut, start = gaps(), body.CFrame:ToObjectSpace(lid[1].CFrame)
			s.open("f", true)
			local turned = 0
			for _ = 1, 20 do
				s.time += 0.05
				s.tick()
				for i, now in gaps() do
					t.expect((now.Position - shut[i].Position).Magnitude < 0.01).toBe(true)
					t.expect(now.LookVector:Dot(shut[i].LookVector) > 0.9999).toBe(true)
				end
				local angle = math.deg(math.acos(math.clamp((body.CFrame:ToObjectSpace(lid[1].CFrame)).UpVector:Dot(start.UpVector), -1, 1)))
				t.expect(angle >= turned - 0.05).toBe(true)
				turned = angle
			end
			t.expect(turned).toBeCloseTo(105, 0.2)
		end)
		t.it("shows the lid open at once under ReducedMotion", function()
			local s = setup()
			s.gui.ReducedMotionEnabled = true
			s.stream("drift_chest")
			local body, lid = s.model:FindFirstChild("Body"), s.model:FindFirstChild("Lid")
			local shut = body.CFrame:ToObjectSpace(lid.CFrame)
			s.open("f", true)
			s.tick()
			local open = body.CFrame:ToObjectSpace(lid.CFrame)
			t.expect(math.deg(math.acos(math.clamp(open.UpVector:Dot(shut.UpVector), -1, 1)))).toBeCloseTo(105, 0.2)
			s.moved = {}
			s.time += 0.3
			s.tick()
			t.expect(#s.moved).toBe(0)
		end)
		t.it("shows chests opened before rejoining empty, without a sound", function()
			local s = setup()
			s.remembered({ "x", "f" })
			t.expect(s.stream("drift_chest").prompt.Enabled).toBe(false)
			s = setup()
			local built = s.stream("drift_chest")
			s.remembered({ "x", "f" })
			t.expect(built.prompt.Enabled).toBe(false)
			t.expect(s.sounds).toEqual({})
			s.remembered("nonsense")
		end)
		t.it("lights the beacon that is the return point, and only then", function()
			local s = setup()
			local built = s.stream("lost_beacon")
			local ray = s.model:FindFirstChild("Ray", true)
			local color = s.model:FindFirstChild("Glow").Color
			t.expect(ray.Enabled).toBe(false)
			s.light("f")
			t.expect(s.sounds).toEqual({ "beacon_light" })
			t.expect(ray.Enabled).toBe(true)
			t.expect(built.prompt.Enabled).toBe(false)
			s.light(nil)
			t.expect(ray.Enabled).toBe(false)
			t.expect(built.prompt.Enabled).toBe(true)
			t.expect(s.model:FindFirstChild("Glow").Color == color).toBe(true)
		end)
		t.it("turns the loose parts without drifting away, and not under ReducedMotion", function()
			local s = setup()
			s.stream("slipstream_ring")
			local rest = {}
			for _, d in s.model:GetDescendants() do
				if d:IsA("BasePart") then
					rest[d] = s.model:GetAttribute("Base") * d:GetAttribute("Moves")
				end
			end
			t.expect(#s.moved > 0).toBe(true)
			local centre = V.new(100, 0, 0)
			for _ = 1, 5 do
				s.time += 7
				s.again()
				for p, cf in rest do
					local r = (p.CFrame.Position - centre).Magnitude
					t.expect(math.abs(r - (cf.Position - centre).Magnitude) < 0.01).toBe(true)
				end
			end
			s.gui.ReducedMotionEnabled = true
			s.tick()
			for p, cf in rest do
				t.expect((p.CFrame.Position - cf.Position).Magnitude < 0.01).toBe(true)
			end
			local moved = #s.moved
			s.time += 5
			s.tick()
			t.expect(#s.moved).toBe(moved)
		end)
	end)
end
