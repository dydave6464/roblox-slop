-- The small finds in play: the real Finds and FindBuilder with Lune's Instances and stand-ins for
-- Flight and, unless asked otherwise, Mining.
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local roblox = require("@lune/roblox")

local Engine = require("./helpers/engine")
local Fakes = require("./helpers/fakes")
local Catalog = require("../src/shared/Catalog")
local Explore = require("../src/shared/Explore")
local FindRules = require("../src/shared/FindRules")
local MineRules = require("../src/shared/MineRules")
local PickaxeLooks = require("../src/shared/PickaxeLooks")
local Format = require("../src/shared/Format")
local Profile = require("../src/shared/Profile")
local Rules = require("../src/shared/Rules")
local Space = require("../src/shared/Space")

local V = roblox.Vector3
local shared = { Catalog = Catalog, Explore = Explore, FindRules = FindRules, Format = Format, MineRules = MineRules, PickaxeLooks = PickaxeLooks, Profile = Profile, Rules = Rules, Space = Space, WorldLight = require("../src/shared/WorldLight") }

local rbx = {}
for _, name in { "Instance", "Vector3", "CFrame", "Color3", "Enum", "ColorSequence", "NumberSequence" } do
	rbx[name] = roblox[name]
end

local collection = {
	AddTag = function(_self, instance, tag)
		instance:AddTag(tag)
	end,
	HasTag = function(_self, instance, tag)
		return instance:HasTag(tag)
	end,
}

-- The first find of a kind near the station, and one of its cell's neighbours is far enough away.
local function findOf(kind)
	for cx = 2, 13 do
		for cz = 2, 13 do
			for _, find in Space.finds(cx, cz) do
				if find.kind == kind then
					return find
				end
			end
		end
	end
	error("no " .. kind)
end

local function vector(p)
	return V.new(p.x, p.y, p.z)
end

local AWAY = V.new(-20000, 500, -20000)

local destroying = Engine.destroying

local function loadMining(w, globals)
	local function never()
		return { Connect = function() end }
	end
	local tags = table.clone(collection)
	function tags.GetTagged()
		return {}
	end
	tags.GetInstanceAddedSignal = never
	local env = table.clone(globals)
	function env.typeof()
		return "Instance"
	end
	env.Random = {
		new = function()
			return {
				NextNumber = function()
					return 0.999
				end,
			}
		end,
	}
	-- its own Players: the pickaxe in the hand is not looked at here
	local Mining = w.load("src/server/Mining.luau", {
		CollectionService = tags,
		ReplicatedStorage = { Shared = shared },
		Players = {
			GetPlayers = function()
				return {}
			end,
			PlayerAdded = never(),
			PlayerRemoving = never(),
		},
	}, env)
	Mining.start()
	return Mining
end

local function setup(options)
	options = options or {}
	local w = Fakes.new()
	local s = { w = w, at = {}, sent = {}, boosts = {}, returns = {}, kept = {}, profiles = {}, health = {}, revealed = {}, changed = 0 }
	local builderEnv = {
		require = function(m)
			return m
		end,
		game = {
			GetService = function()
				return { Shared = shared }
			end,
		},
	}
	for name, value in rbx do
		builderEnv[name] = value
	end
	s.Builder = luau.load(luau.compile(fs.readFile("src/server/FindBuilder.luau")), { environment = builderEnv, debugName = "FindBuilder" })()

	local siblings = {
		FindBuilder = s.Builder,
		Data = {
			get = function(player)
				return s.profiles[player]
			end,
			changed = function()
				s.changed += 1
			end,
			onLoaded = function() end,
			onChanged = function() end,
		},
		Remotes = {
			on = function(_name, f)
				s.mineHit = f
			end,
			event = function(name)
				return {
					FireClient = function(_self, player, ...)
						table.insert(s.sent, { name, player, ... })
					end,
				}
			end,
		},
		Flight = {
			position = function(player)
				if s.broken == player then
					error("no position today")
				end
				return s.at[player]
			end,
			setReturnPoint = function(player, point)
				s.returns[player] = point
				return options.noReturn ~= true
			end,
			returnPoint = function(player)
				if s.broken == player then
					error("no return point today")
				end
				return s.returns[player]
			end,
			allowBoost = function(player, factor, seconds)
				table.insert(s.boosts, { player, factor, seconds })
				return true
			end,
		},
		Arena = {
			keptBeacon = function(player)
				return s.kept[player]
			end,
		},
		Mining = {
			nodeHealth = function(node)
				local h = s.health[node:FindFirstAncestorOfClass("Model"):GetAttribute("FindId")]
				if h then
					return h[1], h[2]
				end
				return 1, nil
			end,
		},
		FindFirstChild = function(self, name)
			return rawget(self, name)
		end,
	}
	if options.map then
		siblings.MapServer = { revealNearest = options.map(s) }
	end
	s.workspace = roblox.Instance.new("Folder")
	local globals = {
		workspace = s.workspace,
		script = { Parent = siblings },
	}
	for name, value in rbx do
		globals[name] = value
	end
	if options.realMining then
		siblings.Mining = loadMining(w, globals)
	end
	s.Finds = w.load("src/server/Finds.luau", {
		CollectionService = collection,
		ReplicatedStorage = { Shared = shared },
		ProximityPromptService = {
			PromptTriggered = {
				Connect = function(_self, f)
					s.trigger = f
				end,
			},
		},
	}, globals)

	function s.player(userId, position)
		local p = w.join(userId)
		p.attributes = {}
		p.Character = { FindFirstChildOfClass = function() end, SetAttribute = function() end, GetAttribute = function() end }
		function p.SetAttribute(self, name, value)
			self.attributes[name] = value
		end
		s.profiles[p] = Profile.new()
		s.at[p] = position
		return p
	end
	function s.model(find)
		for _, model in s.workspace.Finds:GetChildren() do
			if model:GetAttribute("FindId") == find.id then
				return model
			end
		end
		return nil
	end
	function s.use(find, player)
		s.trigger(s.model(find):FindFirstChildWhichIsA("ProximityPrompt", true), player)
	end
	function s.texts()
		local out = {}
		for _, m in s.sent do
			if m[1] == "Notify" then
				table.insert(out, m[3])
			end
		end
		return out
	end
	s.Finds.start()
	return s
end

return function(t)
	t.describe("Finds near players", function()
		t.it("are built around a player and go when the player is gone", function()
			local s = setup()
			local chest = findOf("drift_chest")
			local p = s.player(1, vector(chest.pos))
			s.w.advance(4)
			local wanted = 0
			for _, c in Space.activeCells({ chest.pos }, 2000) do
				wanted += #Space.finds(c[1], c[2])
			end
			local stats = s.Finds.stats()
			t.expect(stats.standing).toBe(wanted)
			t.expect(stats.models).toBe(wanted)
			t.expect(s.model(chest) ~= nil).toBe(true)
			-- a defeated player has no position for a while and still sees them
			s.at[p] = nil
			s.w.advance(5)
			t.expect(s.Finds.stats().models).toBe(wanted)
			s.w.leave(p)
			s.w.advance(4)
			stats = s.Finds.stats()
			t.expect(stats.cells + stats.standing + stats.models + stats.queued).toBe(0)
			t.expect(s.w.errors).toEqual({})
			t.expect(s.w.warnings).toEqual({})
		end)
		t.it("do not add up over a long flight", function()
			local s = setup()
			local p = s.player(1, V.new(0, 500, 1500))
			local most = 0
			for x = 0, 60000, 500 do
				s.at[p] = V.new(x, 500, 1500)
				s.w.advance(1)
				most = math.max(most, s.Finds.stats().models)
			end
			t.expect(most * FindRules.MAX_PARTS <= 1500).toBe(true)
			t.expect(s.Finds.stats().ores).toBe(0)
			t.expect(s.w.warnings).toEqual({})
		end)
		t.it("are all built in the end when 12 players are spread over space", function()
			local s = setup()
			for i = 1, 12 do
				s.player(i, V.new(i * 6000 - 36000, 500, if i % 2 == 0 then 9000 else -9000))
			end
			s.w.advance(10)
			local stats = s.Finds.stats()
			t.expect(stats.queued).toBe(0)
			t.expect(stats.standing).toBe(stats.models)
			t.expect(stats.cells > 200).toBe(true)
			t.expect(stats.models > 100).toBe(true)
		end)
		t.it("are built a few in a frame", function()
			local s = setup()
			local build = s.Builder.build
			function s.Builder.build(find)
				s.w.now += 0.0006 -- what one costs
				return build(find)
			end
			s.player(1, vector(findOf("drift_chest").pos))
			local last, most = 0, 0
			for _ = 1, 200 do
				s.w.advance(1 / 60)
				local models = s.Finds.stats().models
				most = math.max(most, models - last)
				last = models
			end
			t.expect(last > 10).toBe(true)
			t.expect(most <= 4).toBe(true) -- two a frame; a step here may hold two frames
		end)
	end)

	t.describe("Drift Chest", function()
		t.it("pays once for each player", function()
			local s = setup()
			local chest = findOf("drift_chest")
			local a = s.player(1, vector(chest.pos) + V.new(0, 15, 0))
			local b = s.player(2, vector(chest.pos) + V.new(20, 0, 0))
			s.w.advance(4)
			local before = s.profiles[a].coins
			local pay = Explore.openDriftChest(Profile.new(), 1e9)
			t.expect(pay > 0).toBe(true)
			s.use(chest, a)
			t.expect(s.profiles[a].coins).toBe(before + pay)
			s.w.advance(1)
			s.use(chest, a)
			t.expect(s.profiles[a].coins).toBe(before + pay)
			s.use(chest, b)
			t.expect(s.profiles[b].coins).toBe(before + pay)
			t.expect(s.profiles[a].earned).toBe(pay)
			t.expect(s.w.reported("chest")).toEqual({
				{ player = a, kind = "chest", amount = 1, detail = { kind = "drift", id = chest.id } },
				{ player = b, kind = "chest", amount = 1, detail = { kind = "drift", id = chest.id } },
			})
			-- not again after flying away and back, or after rejoining
			s.at[a], s.at[b] = AWAY, AWAY
			s.w.advance(4)
			t.expect(s.model(chest)).toBeNil()
			s.w.leave(a)
			local again = s.player(1, vector(chest.pos))
			s.w.advance(4)
			-- the client is told once, with all of them
			local told = {}
			for _, m in s.sent do
				if m[1] == "FindsOpened" then
					table.insert(told, { m[2], m[3] })
				end
			end
			t.expect(told).toEqual({ { again, { chest.id } } })
			s.use(chest, again)
			t.expect(s.profiles[again].coins).toBe(Profile.new().coins)
		end)
		t.it("says whether it paid the daily bonus", function()
			local s = setup()
			local chest = findOf("drift_chest")
			local p = s.player(1, vector(chest.pos))
			local q = s.player(2, vector(chest.pos))
			s.w.advance(4)
			s.profiles[p].drift = { day = 1e9, count = 2 } -- a day that lasts through this test
			s.profiles[q].drift = { day = 1e9, count = 5 }
			s.use(chest, p)
			s.use(chest, q)
			local texts = s.texts()
			t.expect(string.find(texts[1], "Coins (Daily bonus 3/5)", 1, true) ~= nil).toBe(true)
			t.expect(string.find(texts[2], "Coins (no daily bonus left today)", 1, true) ~= nil).toBe(true)
			t.expect(s.profiles[p].coins > 9 * s.profiles[q].coins).toBe(true)
			t.expect(s.profiles[q].coins > 0).toBe(true)
		end)
		t.it("opens only for somebody the server takes to be there", function()
			local s = setup()
			local chest = findOf("drift_chest")
			local p = s.player(1, vector(chest.pos) + V.new(60, 0, 0))
			s.w.advance(4)
			for _, bad in { vector(chest.pos) + V.new(60, 0, 0), V.new(0 / 0, 0, 0) } do
				s.at[p] = bad
				s.use(chest, p)
			end
			s.at[p] = nil
			s.use(chest, p)
			t.expect(s.sent).toEqual({})
			t.expect(s.changed).toBe(0)
		end)
	end)

	t.describe("Star Ore", function()
		t.it("is a by-visitor node that stays away for its waiting time", function()
			local s = setup()
			local ore = findOf("star_ore")
			local p = s.player(1, vector(ore.pos))
			s.w.advance(4)
			local node = s.model(ore):FindFirstChild("StarOre")
			t.expect(node:HasTag("OreNode")).toBe(true)
			t.expect(node:GetAttribute("ByVisitor")).toBe("uncommon")
			t.expect(node:GetAttribute("Respawn")).toBe(300)
			-- mined now, then the player flies away and comes straight back
			s.health[ore.id] = { 0, s.w.now + 300 }
			local back = s.w.now + 300
			s.at[p] = AWAY
			s.w.advance(4)
			s.health = {}
			s.at[p] = vector(ore.pos)
			s.w.advance(back - s.w.now - 5)
			t.expect(s.model(ore)).toBeNil()
			s.w.advance(10)
			t.expect(s.model(ore) ~= nil).toBe(true)
			t.expect(s.Finds.stats().ores).toBe(0)
		end)
		t.it("is mined through the real Mining, each visitor for their own planet", function()
			local s = setup({ realMining = true })
			local ore = findOf("star_ore")
			local low = s.player(1, vector(ore.pos))
			local high = s.player(2, vector(ore.pos))
			s.profiles[low].pickaxe = "steel" -- 3 hits of 140 for 350 health
			s.profiles[high].pickaxe = "magma_drill" -- 5 hits of 8K for 35K health
			s.profiles[high].unlocked.volcanic = true
			s.w.advance(4)
			local function hit(player)
				s.mineHit(player, s.model(ore):FindFirstChild("StarOre"))
				s.w.advance(0.5)
			end
			hit(low)
			hit(high) -- helps nobody but themselves
			t.expect(s.profiles[low].minerals).toEqual({})
			hit(low)
			hit(low)
			t.expect(s.profiles[low].minerals).toEqual({ amethyst = 3 })
			t.expect(s.model(ore):FindFirstChild("StarOre"):GetAttribute("Depleted")).toBe(true)
			local mined = s.w.now - 0.5
			hit(high)
			t.expect(s.profiles[high].minerals).toEqual({})
			-- away and back: still gone, until the 5 minutes since it was mined are over
			s.at[low], s.at[high] = AWAY, AWAY
			s.w.advance(4)
			t.expect(s.model(ore)).toBeNil()
			for _, f in destroying do
				f()
			end
			s.at[high] = vector(ore.pos)
			s.w.advance(mined + 298 - s.w.now)
			t.expect(s.model(ore)).toBeNil()
			s.w.advance(5)
			t.expect(s.model(ore) ~= nil).toBe(true)
			for _ = 1, 4 do
				hit(high)
			end
			t.expect(s.profiles[high].minerals).toEqual({})
			hit(high)
			t.expect(s.profiles[high].minerals).toEqual({ obsidian = 8 })
			t.expect(s.w.warnings).toEqual({})
			t.expect(s.w.errors).toEqual({})
		end)
	end)

	t.describe("Lost Beacon", function()
		t.it("is the return point until Flight drops it, and shows a place on the star map", function()
			local s = setup({
				map = function(s)
					return function(player, position)
						table.insert(s.revealed, { player, position })
						return "hollow_moon"
					end
				end,
			})
			local beacon = findOf("lost_beacon")
			local p = s.player(1, vector(beacon.pos))
			s.w.advance(4)
			s.use(beacon, p)
			t.expect((s.returns[p] - vector(beacon.pos)).Magnitude < 30).toBe(true)
			t.expect(s.revealed).toEqual({ { p, beacon.pos } })
			t.expect(s.texts()).toEqual({ "Beacon lit: you return here. Your star map shows a new signal." })
			t.expect(p.attributes.LitBeacon).toBe(beacon.id)
			s.w.advance(3)
			t.expect(p.attributes.LitBeacon).toBe(beacon.id)
			s.returns[p], s.kept[p] = nil, s.returns[p] -- in the Star Arena
			s.w.advance(3)
			t.expect(p.attributes.LitBeacon).toBe(beacon.id)
			s.returns[p], s.kept[p] = s.kept[p], nil -- and back
			s.w.advance(3)
			t.expect(p.attributes.LitBeacon).toBe(beacon.id)
			s.returns[p] = nil -- a landing pad
			s.w.advance(2)
			t.expect(p.attributes.LitBeacon).toBeNil()
		end)
		t.it("claims no signal without the star map, with one that fails or with nothing left to show", function()
			for _, map in
				{ false, function()
					return function()
						error("broken")
					end
				end, function()
					return function()
						return nil
					end
				end }
			do
				local s = setup({ map = map })
				local beacon = findOf("lost_beacon")
				local p = s.player(1, vector(beacon.pos))
				s.w.advance(4)
				s.use(beacon, p)
				t.expect(p.attributes.LitBeacon).toBe(beacon.id)
				t.expect(s.texts()).toEqual({ "Beacon lit: you return here if you are defeated." })
			end
		end)
		t.it("stays dark when there is no return point", function()
			local s = setup({ noReturn = true })
			local beacon = findOf("lost_beacon")
			local p = s.player(1, vector(beacon.pos))
			s.w.advance(4)
			s.use(beacon, p)
			t.expect(p.attributes.LitBeacon).toBeNil()
			t.expect(#s.texts()).toBe(1)
		end)
	end)

	t.describe("Slipstream Ring", function()
		local function flyThrough(s, p, ring, side, speed)
			local n = V.new(ring.facing.x, 0, ring.facing.z)
			local across = V.new(-ring.facing.z, 0, ring.facing.x)
			for i = -10, 10 do
				s.at[p] = vector(ring.pos) + n * (i * speed / 20) + across * side
				s.w.advance(0.05)
			end
		end
		t.it("gives a boost once in 10 seconds", function()
			local s = setup()
			local ring = findOf("slipstream_ring")
			local p = s.player(1, vector(ring.pos) - V.new(ring.facing.x, 0, ring.facing.z) * 110)
			s.w.advance(4)
			flyThrough(s, p, ring, 10, 220)
			t.expect(s.boosts).toEqual({ { p, 2, 4 } })
			flyThrough(s, p, ring, 10, -220)
			t.expect(#s.boosts).toBe(1)
			s.w.advance(10)
			flyThrough(s, p, ring, 10, 220)
			t.expect(#s.boosts).toBe(2)
			t.expect(#s.w.reported("ring")).toBe(2)
		end)
		t.it("gives nothing beside it or for a jump across it", function()
			local s = setup()
			local ring = findOf("slipstream_ring")
			local n = V.new(ring.facing.x, 0, ring.facing.z)
			local p = s.player(1, vector(ring.pos) - n * 400)
			s.w.advance(4)
			s.at[p] = vector(ring.pos) + n * 400
			s.w.advance(1)
			flyThrough(s, p, ring, 45, 220)
			t.expect(#s.boosts).toBe(0)
		end)
	end)

	t.describe("Finds guards", function()
		t.it("go on for everybody else when one player's step fails, and tell of it once", function()
			local s = setup()
			local bad = s.player(1, AWAY)
			local ring = findOf("slipstream_ring")
			local n = V.new(ring.facing.x, 0, ring.facing.z)
			s.broken = bad
			local good = s.player(2, vector(ring.pos) - n * 110)
			s.w.advance(4)
			t.expect(s.model(ring) ~= nil).toBe(true) -- the cells around the second are built
			for i = -10, 10 do
				s.at[good] = vector(ring.pos) + n * (i * 11)
				s.w.advance(0.05)
			end
			t.expect(#s.boosts).toBe(1)
			t.expect(s.boosts[1][1]).toBe(good)
			local told = #s.w.warnings
			t.expect(told).toBe(2) -- the rings and the cells
			s.w.advance(60)
			t.expect(#s.w.warnings).toBe(told)
			t.expect(s.w.errors).toEqual({})
		end)
		t.it("put out a beacon although another player's check fails", function()
			local s = setup()
			local beacon = findOf("lost_beacon")
			local a, b = s.player(1, vector(beacon.pos)), s.player(2, vector(beacon.pos))
			s.w.advance(4)
			for _, case in { { a, b }, { b, a } } do -- in whichever order they are looked at
				local bad, good = case[1], case[2]
				s.use(beacon, a)
				s.use(beacon, b)
				t.expect(good.attributes.LitBeacon).toBe(beacon.id)
				s.broken = bad
				s.returns[good] = nil
				s.w.advance(3)
				t.expect(good.attributes.LitBeacon).toBeNil()
				s.broken = nil
			end
		end)
	end)
end
