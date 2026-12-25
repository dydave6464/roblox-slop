-- What a player sees of the Rift Leviathan: its name and its reward in the windows, the shards and the beam, hits where
-- the server counts them, help with the aim, and the music.
local roblox = require("@lune/roblox")

local BossRig = require("../src/shared/BossRig")
local Client = require("./helpers/map_client")
local Effects = require("./helpers/client")
local Guns = require("./helpers/guns")
local Helper = require("./helpers/leviathan")
local Layout = require("../src/shared/Layout")
local LeviathanRig = require("../src/shared/LeviathanRig")
local LeviathanRules = require("../src/shared/LeviathanRules")
local SoundRules = require("../src/shared/SoundRules")

local V = roblox.Vector3
local PLACE = "star_arena"
local SCREENS = { { 1280, 662, false }, { 1024, 710, true }, { 800, 302, true }, { 640, 302, true } }

local function start(options)
	options = options or { width = 1280, height = 662 }
	local function silent() end
	options.stubs = { Sounds = { play = silent, playAt = silent, setBoss = silent }, FightController = { isFighting = function()
		return false
	end } }
	local w = Client.new(options)
	w.answer = function()
		return {}
	end
	w.load("Ui").setUiSize(options.uiSize or 1)
	return w
end

-- LeviathanFx alone; w.fire(remote, news), w.run(seconds), w.shown(name)
local function effects(still)
	local w = { heartbeat = Guns.signal(), remotes = {}, workspace = Effects.instance("Workspace") }
	local function event(name)
		w.remotes[name] = w.remotes[name] or Guns.signal()
		return { OnClientEvent = w.remotes[name] }
	end
	local shared = { LeviathanRig = LeviathanRig, LeviathanRules = LeviathanRules }
	function w.workspace.GetServerTimeNow()
		return 1000 + w.clock.now
	end
	w.fx, w.clock = Effects.load("src/client/LeviathanFx.luau", {
		workspace = w.workspace,
		services = {
			GuiService = { ReducedMotionEnabled = still == true },
			RunService = { Heartbeat = w.heartbeat },
			ReplicatedStorage = { WaitForChild = function()
				return { WaitForChild = function(_, name)
					return shared[name]
				end }
			end },
		},
		siblings = { Remotes = { event = event } },
	})
	w.fx.start()
	function w.fire(name, ...)
		w.remotes[name].fire(...)
	end
	function w.run(seconds)
		for _ = 1, math.round(seconds * 60) do
			w.clock.now += 1 / 60
			w.heartbeat.fire(1 / 60)
		end
	end
	function w.shown(name)
		local list = {}
		for _, part in w.workspace:GetChildren() do
			if part.Name == name and part.Transparency < 1 then
				table.insert(list, part)
			end
		end
		return list
	end
	return w
end

return function(t)
	t.describe("The Rift Leviathan's reward", function()
		local FULL = { bossId = "rift_leviathan", share = 0.254, away = false, coins = 5e6, auraPoints = 60, spins = 1, wing = { wingType = "crystal_wings", mutation = "corrupted" } }
		local function body(w)
			return w.find("Window_BossRewards", "Root", "Window", "Body")
		end
		local function title(w)
			for _, item in w.find("Window_BossRewards"):GetDescendants() do
				if item.Name == "TitleText" then
					return item.Text
				end
			end
			return nil
		end
		for _, screen in SCREENS do
			for _, scale in { 0.9, 1, 1.15 } do
				t.it(`{screen[1]}x{screen[2] + 58} at {scale * 100} %: four things side by side, nothing under another`, function()
					local w = start({ width = screen[1], height = screen[2], touch = screen[3], uiSize = scale })
					w.load("BossFx").start()
					w.fire("BossRewards", FULL)
					w.advance(2.5)
					t.expect(title(w)).toBe("Rift Leviathan defeated!")
					local outer, boxes = w.box(body(w)), {}
					local function add(gui)
						local at = w.box(gui)
						t.expect(at.x >= outer.x - 0.01 and at.y >= outer.y and at.x + at.w <= outer.x + outer.w + 0.01 and at.y + at.h <= outer.y + outer.h).toBe(true)
						for _, other in boxes do
							if at.x < other.x + other.w and other.x < at.x + at.w and at.y < other.y + other.h - 0.01 and other.y < at.y + at.h - 0.01 then
								error(`{gui.Name} is over {other.name}`, 0)
							end
						end
						at.name = gui.Name
						table.insert(boxes, at)
					end
					local names = {}
					for i = 1, 4 do
						local cell = body(w):FindFirstChild("Won" .. i)
						t.expect(cell.Visible).toBe(true)
						table.insert(names, cell:FindFirstChild("Name").Text)
						for _, name in { "Tile", "Amount", "Name" } do
							add(cell:FindFirstChild(name))
						end
					end
					t.expect(names).toEqual({ "Coins", "Aura points", "Lucky spin", "Crystal Wings" })
					add(body(w):FindFirstChild("Share"))
					add(body(w):FindFirstChild("Collect"))
					t.expect(table.concat(w.errors, "; ") .. table.concat(w.warnings, "; ")).toBe("")
				end)
			end
		end

		t.it("says that the wing waits, or that it was sold", function()
			for _, screen in SCREENS do
				for _, case in { { "waits", true, "Waiting", "Waiting: your wing storage is full" }, { "sold", 8e3, "Sold", "sold for 8K Coins" } } do
					local w = start({ width = screen[1], height = screen[2], touch = screen[3] })
					w.load("BossFx").start()
					local r = table.clone(FULL)
					r[case[1]] = case[2]
					w.fire("BossRewards", r)
					w.advance(2.5)
					t.expect(body(w):FindFirstChild("Won4"):FindFirstChild("Amount").Text).toBe(case[3])
					t.expect(string.find(body(w):FindFirstChild("Share").Text, case[4], 1, true) ~= nil).toBe(true)
				end
			end
		end)

		t.it("says so when it got away", function()
			local w = start()
			w.load("BossFx").start()
			w.fire("BossRewards", { bossId = "rift_leviathan", share = 0.5, away = true, coins = 2.5e6 })
			w.advance(2)
			t.expect(title(w)).toBe("Rift Leviathan is gone")
			t.expect(body(w):FindFirstChild("Share").Text).toBe("It got away: half the Coins. Your damage: 50%")
			t.expect(body(w):FindFirstChild("Won2")).toBeNil()
		end)
	end)

	t.describe("The Rift Leviathan's attacks on the screen", function()
		-- as the server sends it, `now` being the time of its warning
		local function sent(w, kind, seed)
			local a = Helper.attack(kind, Helper.crowd(seed, 6), seed)
			for _, zone in a.zones do
				for _, field in { "from", "to", "center" } do
					local v = zone[field]
					zone[field] = v and V.new(LeviathanRig.toWorld(v.X, 0, v.Z))
				end
			end
			return { planetId = PLACE, bossId = "rift_leviathan", kind = kind, zones = a.zones, landsAt = 1000 + w.clock.now + a.warning, warning = a.warning }
		end

		t.it("drops a shard into the middle of every circle as it lands, and clears them away", function()
			local w = effects()
			local attack = sent(w, "rift_shards", 3)
			w.fire("BossAttack", attack)
			local landed = {}
			for frame = 1, 60 * 4 do
				w.run(1 / 60)
				for _, part in w.shown("RiftShard") do
					for i, zone in attack.zones do
						local at = part.CFrame.Position - zone.center
						if math.abs(at.X) < 0.01 and math.abs(at.Z) < 0.01 and at.Y < 12 and not landed[i] then
							landed[i] = frame / 60 - attack.warning - (zone.after or 0)
						end
					end
				end
			end
			t.expect(#landed).toBe(#attack.zones)
			for _, late in landed do
				t.expect(math.abs(late) < 0.05).toBe(true)
			end
			t.expect(#w.workspace:GetChildren()).toBe(0)
			t.expect(w.heartbeat.count).toBe(0) -- nothing runs on
		end)

		t.it("lets nothing fly with reduced motion", function()
			local w = effects(true)
			w.fire("BossAttack", sent(w, "rift_shards", 3))
			for _ = 1, 240 do
				w.run(1 / 60)
				for _, part in w.shown("RiftShard") do
					t.expect(part.CFrame.Position.Y < Layout.starArena.floorY + 12).toBe(true)
				end
			end
			t.expect(#w.workspace:GetChildren()).toBe(0)
		end)

		t.it("shows the beam only while the light sweeps, from the mouth to the floor", function()
			local w = effects()
			local attack = sent(w, "rift_breath", 2)
			w.fire("BossAttack", attack)
			w.run(attack.warning - 0.1)
			t.expect(#w.shown("RiftBreath")).toBe(0)
			w.run(0.2)
			local beam = w.shown("RiftBreath")[1]
			local tip = (beam.CFrame * roblox.CFrame.new(0, 0, -beam.Size.Z / 2)).Position
			t.expect(math.abs(tip.Y - attack.zones[1].from.Y) < 0.1 and beam.Size.Z > 30).toBe(true)
			w.run(attack.zones[1].seconds)
			t.expect(#w.workspace:GetChildren()).toBe(0)
		end)

		t.it("ends with the fight", function()
			local w = effects()
			local attack = sent(w, "rift_breath", 2)
			w.fire("BossAttack", attack)
			w.run(attack.warning + 0.3)
			t.expect(#w.shown("RiftBreath")).toBe(1)
			w.fire("BossState", { planetId = "crystal", state = "idle" })
			t.expect(#w.shown("RiftBreath")).toBe(1)
			w.fire("BossState", { planetId = PLACE, state = "idle" })
			t.expect(#w.workspace:GetChildren()).toBe(0)
			t.expect(w.heartbeat.count).toBe(0)
		end)

		t.it("ignores the attacks of others and nonsense", function()
			local w = effects()
			w.fire("BossAttack", { planetId = "crystal", kind = "rift_shards", zones = { {} }, landsAt = 1, warning = 1 })
			w.fire("BossAttack", "?")
			w.fire("BossAttack", { planetId = PLACE })
			w.fire("BossState", nil)
			t.expect(#w.workspace:GetChildren()).toBe(0)
		end)

		t.it("knows the balls a shot can hit as the server has them, also in the middle of an attack", function()
			local w = effects()
			local attack = sent(w, "tail_slam", 4)
			w.fire("BossAttack", attack)
			for _ = 1, 8 do
				w.run(0.4)
				local now = 1000 + w.clock.now
				local server = LeviathanRig.balls({ kind = attack.kind, zones = attack.zones, landsAt = attack.landsAt, warning = attack.warning }, now)
				local balls = w.fx.balls()
				t.expect(#balls).toBe(#server)
				for i, ball in balls do
					t.expect((ball.pos - V.new(server[i].x, server[i].y, server[i].z)).Magnitude < 0.01 and ball.hitRadius == server[i].radius).toBe(true)
				end
			end
		end)
	end)

	t.describe("Shots at the Rift Leviathan", function()
		local BALLS = { { pos = V.new(0, 10, 60), hitRadius = 12 }, { pos = V.new(60, 10, 0), hitRadius = 12 } }
		local function world()
			local w = Guns.world()
			w.leviathan = BALLS
			return w
		end

		t.it("burst at one of its balls, and not in the middle of the arena, where its model has its pivot", function()
			for _, case in { { to = V.new(0, 0, 1), hit = 1 }, { to = V.new(0, 0, -1), hit = 0 }, { to = V.new(0.15, 0, 1), hit = 1 }, { to = V.new(0.5, 0, 1), hit = 0 } } do
				local w = world()
				local character = w.fighter(1, V.new(0, 10, 0), nil, { Fighting = PLACE, GunWing = "starter", GunMutation = "normal", GunSlot = 1 })
				w.addGuardian(V.new(0, 10, 0), 110, 0.1)
				w.guardian.model.Name = "Guardian_" .. PLACE
				w.guardian.solid = false
				w.fx.shot("rifle", "starter", "normal", V.new(0, 10, 0), case.to, character, true)
				w.run(1.2)
				t.expect(w.hits()).toBe(case.hit)
			end
		end)
	end)

	t.describe("The Rift Leviathan's fight", function()
		t.it("has the music of a guardian around the arena", function()
			local center = Layout.starArena.center
			local at = { x = center.x + 90, y = Layout.starArena.floorY + 3, z = center.z }
			t.expect(SoundRules.areaFor({ position = at, bosses = { [PLACE] = true } })).toBe("boss")
			t.expect(SoundRules.areaFor({ position = at, bosses = { [PLACE] = false } }) ~= "boss").toBe(true)
			t.expect(SoundRules.areaFor({ position = { x = 0, y = 504, z = 0 }, bosses = { [PLACE] = true, unknown = true } })).toBe("station")
		end)

		t.it("arrives in one movement: first the chest, the tail last, all in place at the end", function()
			local before = nil
			for age = 1 / 60, LeviathanRig.ARRIVAL, 1 / 60 do
				local pose, weight = LeviathanRig.moves.roar(age)
				if not pose then
					break
				end
				local now = BossRig.plant(BossRig.blend(LeviathanRig.moves.breathe(age, 6), pose, weight), "rift_leviathan")
				local head = LeviathanRig.place(now, "Head", { 0, 88, 106 })
				if before then
					t.expect(math.abs(head[2] - before) < 4).toBe(true)
				else
					t.expect(head[2] < 0).toBe(true) -- under the floor
				end
				before = head[2]
			end
			t.expect(before > 75).toBe(true)
			t.expect((LeviathanRig.moves.roar(LeviathanRig.ARRIVAL))).toBeNil()
		end)
	end)
end
