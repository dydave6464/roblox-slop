-- The Rift Leviathan's rules, whole fights on the server (the real Leviathan, Boss, Fights, Rolls and Flight with a
-- stand-in for Arena), and the body that stands in for its model.
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local roblox = require("@lune/roblox")

local BossRig = require("../src/shared/BossRig")
local Catalog = require("../src/shared/Catalog")
local GunRules = require("../src/shared/GunRules")
local Layout = require("../src/shared/Layout")
local LeviathanRig = require("../src/shared/LeviathanRig")
local LeviathanRules = require("../src/shared/LeviathanRules")
local Profile = require("../src/shared/Profile")
local Rewards = require("../src/shared/Rewards")
local Space = require("./helpers/space")
local Storage = require("../src/shared/Storage")

local V, CF = roblox.Vector3, roblox.CFrame
local FRAME = 1 / 30
local PLACE = "star_arena"
local ARENA = Layout.starArena
local FLOOR = V.new(ARENA.center.x, ARENA.floorY, ARENA.center.z)

local function signal()
	return { Connect = function() end }
end

-- An imported model, as far as Boss and Leviathan touch it.
local function imported()
	local root = { Position = V.zero, Anchored = true }
	function root.IsA(_self, class)
		return class == "BasePart"
	end
	local model = { Parent = nil, attributes = {}, root = root }
	function model.IsA(_self, class)
		return class == "Model"
	end
	function model.FindFirstChild()
		return root
	end
	function model.GetDescendants()
		return {}
	end
	function model.SetAttribute(_self, name, value)
		model.attributes[name] = value
	end
	function model.PivotTo(_self, cf)
		model.at = cf
	end
	function model.Destroy()
		model.destroyed = true
	end
	function model.Clone()
		return imported()
	end
	return model
end

-- options.roll: every roll of the dice; options.health: TestBossHealthScale
local function setup(options)
	options = options or {}
	local s = Space.new()
	local w = s.w
	local beats = {}
	local shared = s.services.ReplicatedStorage.Shared
	shared.LeviathanRig, shared.LeviathanRules, shared.Spins = LeviathanRig, LeviathanRules, require("../src/shared/Spins")
	s.services.RunService = {
		IsStudio = function()
			return options.health ~= nil
		end,
		Heartbeat = { Connect = function(_self, f)
			table.insert(beats, f)
		end },
	}
	s.services.ServerStorage = { FindFirstChild = function()
		return { FindFirstChild = imported }
	end }
	s.tagged.SummonDevice, s.tagged.Arena = {}, {}
	function s.services.CollectionService.GetInstanceAddedSignal()
		return signal()
	end
	local workspace = {
		FindFirstChildWhichIsA = function() end,
		GetServerTimeNow = function()
			s.crept = (s.crept or 0) + (s.creep or 0) -- the real one runs on within a step
			return w.now + s.crept
		end,
		GetAttribute = function(_self, name)
			return if name == "TestBossHealthScale" then options.health else nil
		end,
		Raycast = function(_self, origin, reach)
			return if reach.Unit.Y < -0.999 and reach.Magnitude < 20 and origin.Y + reach.Y <= FLOOR.Y then {} else nil
		end,
	}
	local dice = require("./helpers/leviathan").dice(options.seed or 1)
	local globals = {
		workspace = workspace,
		Enum = roblox.Enum,
		RaycastParams = { new = function()
			return {}
		end },
		Random = { new = function()
			return if options.roll
				then { NextNumber = function()
					return options.roll
				end, NextInteger = function(_self, low)
					return low
				end }
				else dice
		end },
	}
	-- Arena: the names its worker has fixed
	s.paid, s.listener, s.finished = {}, nil, 0
	s.siblings.Arena = {
		players = function()
			local list = {}
			for _, player in w.players do
				if player.Parent and player.Character and (s.at(player) - FLOOR).Magnitude < 150 then
					table.insert(list, player)
				end
			end
			return list
		end,
		on = function(kind, listener)
			assert(kind == "leviathan")
			s.listener = listener
		end,
		paid = function(player, id)
			local key = player.UserId .. " " .. id
			if s.paid[key] then
				return false
			end
			s.paid[key] = true
			return true
		end,
		finish = function(event)
			s.finished += 1
			s.listener.stop(event)
		end,
	}
	for _, name in { "Meditation", "Fights" } do
		s.siblings[name] = s.load(name, globals)
	end
	s.siblings.Boss = s.load("Boss", globals, { "planets" })
	s.siblings.Rolls = s.load("Rolls", globals)
	s.siblings.LeviathanAttacks = s.load("LeviathanAttacks", globals)
	s.Leviathan = s.load("Leviathan", globals)
	s.Fights, s.Rolls = s.siblings.Fights, s.siblings.Rolls
	s.start()
	for _, module in { s.siblings.Meditation, s.siblings.Boss, s.Fights, s.Rolls, s.Leviathan } do
		module.start()
	end
	s.p = s.siblings.Boss.inside.planets[PLACE]
	function s.run(seconds, each)
		for _ = 1, math.floor(seconds / FRAME + 0.5) do
			w.advance(FRAME)
			if each then
				each()
			end
			for _, beat in beats do
				beat(FRAME)
			end
		end
	end
	-- a place on the floor as LeviathanRig counts
	function s.spot(x, z)
		return V.new(LeviathanRig.toWorld(x, 3, z))
	end
	function s.fighter(x, z, profile)
		local player = s.join(nil, profile or Profile.new())
		local humanoid = player.Character:FindFirstChildOfClass("Humanoid")
		function humanoid.TakeDamage(_self, amount)
			s.hurt = s.hurt or {}
			table.insert(s.hurt, { player = player, amount = amount, at = w.now })
			if not s.immortal then
				humanoid.Health -= amount
				if humanoid.Health <= 0 then
					s.defeat(player)
				end
			end
		end
		s.Flight.teleport(player, CF.new(s.spot(x, z)))
		return player
	end
	s.event = { kind = "leviathan", id = "leviathan_900", startsAt = 900, opensAt = 720, endsAt = 1260 }
	function s.begin()
		s.listener.start(s.event)
		s.run(0.5)
	end
	-- everybody of `list` shoots the neck as fast as their gun does
	function s.shoot(list, seconds)
		s.run(seconds, function()
			for _, player in list do
				if player.Parent and s.p.state == "active" then
					s.handlers.Blast(player, V.new(LeviathanRig.toWorld(0, 45, 123)))
				end
			end
		end)
	end
	function s.last()
		local all = s.toAll
		for i = #all, 1, -1 do
			if all[i].name == "BossState" and all[i].args[1].planetId == PLACE then
				return all[i].args[1]
			end
		end
		return nil
	end
	return s
end

return function(t)
	t.describe("The Rift Leviathan's health", function()
		-- everybody hits for 100 a second from `from` to `to`; with `every` for `shot` once in so many seconds
		local function seconds(players)
			local there = {}
			for id, one in players do
				if one.from == 0 then
					table.insert(there, id)
				end
			end
			local fight = LeviathanRules.begin(there, 0)
			for tick = 1, 6000 do
				local now = tick / 10
				for id, one in players do
					if now >= one.from and now <= (one.to or math.huge) then
						local due = not one.every or tick % (one.every * 10) == (one.from * 10 + 1) % (one.every * 10)
						if due then
							LeviathanRules.hit(fight, id, one.shot or 10, now)
						end
					end
				end
				if fight.left <= 0 then
					return now, fight
				end
			end
			return math.huge, fight
		end
		local function crowd(count, from, to)
			local list = {}
			for i = 1, count do
				list[i] = { from = from or 0, to = to }
			end
			return list
		end

		t.it("lasts three minutes of steady hits for one player as for twelve", function()
			for _, count in { 1, 2, 6, 12 } do
				t.expect((seconds(crowd(count)))).toBeCloseTo(180, 1)
			end
		end)

		t.it("grows by a part for each one who comes later, and gets no longer or shorter for the others", function()
			local list = crowd(1)
			list[2], list[3] = { from = 60 }, { from = 120 }
			local took, fight = seconds(list)
			t.expect(took).toBeCloseTo(180, 1)
			local dealt = fight.dealt[1] + fight.dealt[2] + fight.dealt[3]
			t.expect(dealt > LeviathanRules.HEALTH * 1.9 and dealt < LeviathanRules.HEALTH * 2.1).toBe(true)
			local one = LeviathanRules.begin({ 1 }, 0)
			LeviathanRules.hit(one, 1, 9000, 0)
			local before = LeviathanRules.health(one, 0)
			LeviathanRules.hit(one, 2, 0.001, 0)
			local after, most = LeviathanRules.health(one, 0)
			t.expect(before).toBe(9000)
			t.expect(after).toBeCloseTo(18000, 0.01)
			t.expect(most).toBe(36000)
		end)

		t.it("does not leave those who stay with what was there for the others, nor wait for idle ones", function()
			local list = crowd(12, 0, 60)
			list[1] = { from = 0 }
			local took = seconds(list) -- eleven of twelve go after a minute
			t.expect(took > 175 and took < 240).toBe(true)
			local idle = {}
			for id = 1, 12 do
				idle[id] = id
			end
			local fight = LeviathanRules.begin(idle, 0)
			t.expect(select(2, LeviathanRules.health(fight, 0))).toBe(12 * 18e3)
			t.expect(select(2, LeviathanRules.health(fight, 31))).toBe(18e3)
			LeviathanRules.gone(fight, 1)
			t.expect(LeviathanRules.fighters(fight, 0)).toBe(11)
		end)

		-- the most one pull of a trigger does
		local SHOT = 0
		for _, gun in GunRules.guns do
			SHOT = math.max(SHOT, LeviathanRules.POWER * gun.damage * gun.pellets * gun.burst)
		end

		t.it("is defeated in time also among those who only shoot now and then", function()
			for steady = 1, 11 do
				for _, every in { 2, 5, 15, 29 } do
					local list = crowd(steady)
					for i = steady + 1, 12 do
						list[i] = { from = 0, every = every, shot = SHOT }
					end
					local took = seconds(list)
					t.expect(if took < 340 then "in time" else `{steady} steady, a shot every {every} s: {took}`).toBe("in time")
				end
			end
		end)

		t.it("is defeated in time by twelve who hit with every second shot", function()
			local list = crowd(12)
			for _, one in list do
				one.shot = 5
			end
			local took = seconds(list)
			t.expect(took > 240 and took < 300).toBe(true)
		end)

		t.it("is defeated in time by one player alone who hits with a third of the shots", function()
			local function alone(part)
				return (seconds({ { from = 0, shot = 10 * part } }))
			end
			t.expect(alone(1)).toBeCloseTo(180, 1)
			t.expect(alone(1 / 2)).toBeCloseTo(275, 3)
			t.expect(alone(1 / 3)).toBeCloseTo(285, 3)
			t.expect(alone(1 / 4) > 360).toBe(true) -- that is too little
			for _, count in { 2, 6, 12 } do -- a group needs no longer
				for _, part in { 1 / 2, 1 / 3, 1 / 4 } do
					local list = crowd(count)
					for _, one in list do
						one.shot = 10 * part
					end
					t.expect((seconds(list)) <= alone(part) + 0.2).toBe(true)
				end
			end
		end)

		t.it("is defeated in time by the last one of twelve, with a third of the shots", function()
			for _, others in { 1, 1 / 3 } do -- eleven good ones, or eleven like the last one
				local list = crowd(12, 0, 60)
				for _, one in list do
					one.shot = 10 * others
				end
				list[1] = { from = 0, shot = 10 / 3 }
				local took = seconds(list)
				t.expect(if took < 320 then "in time" else `{took}`).toBe("in time")
			end
		end)

		t.it("is defeated in time also when others come one after the other for one shot", function()
			for steady = 1, 6 do
				local list = crowd(steady)
				for i = steady + 1, 12 do
					list[i] = { from = (i - steady - 1) * 30, every = 1000, shot = SHOT }
				end
				local took = seconds(list)
				t.expect(if took < 360 then "in time" else `{steady} steady: {took}`).toBe("in time")
			end
		end)

		t.it("never rises before the eyes of one player alone, however they shoot, rest and begin again", function()
			for _, there in { { 1 }, {} } do -- in the arena when it begins, or a minute later
				local fight, lowest = LeviathanRules.begin(there, 0), math.huge
				for tick = 1, 3600 do
					local now = tick / 10
					local shoots = now > 60 and (now < 80 or (now > 140 and now < 150) or now > 200)
					if shoots and tick % (if now < 80 then 10 else 3) == 0 then
						LeviathanRules.hit(fight, 1, 35, now)
					end
					local health, most = LeviathanRules.health(fight, now)
					t.expect(most).toBe(LeviathanRules.HEALTH)
					t.expect(health <= lowest).toBe(true)
					lowest = health
				end
				t.expect(fight.left < 1).toBe(true)
			end
		end)

		t.it("takes nobody for new a second time", function()
			local fight = LeviathanRules.begin({ 1 }, 0)
			LeviathanRules.hit(fight, 1, 3000, 1)
			LeviathanRules.hit(fight, 2, 1, 1)
			t.expect(LeviathanRules.fighters(fight, 1)).toBe(2)
			for _, now in { 40, 80, 120 } do
				LeviathanRules.hit(fight, 1, 3000, now)
				LeviathanRules.gone(fight, 2)
				LeviathanRules.hit(fight, 2, 100, now)
				t.expect(LeviathanRules.fighters(fight, now)).toBeCloseTo(1.05, 1e-6)
				t.expect(LeviathanRules.fighters(fight, now + 31)).toBe(LeviathanRules.LEAST)
			end
		end)

		t.it("falls only by hits, never because somebody counts less or leaves", function()
			local fight = LeviathanRules.begin({ 1, 2, 3, 4 }, 0)
			for tick = 1, 100 do
				for id = 1, 4 do
					LeviathanRules.hit(fight, id, 100, tick)
				end
			end
			local left = fight.left
			t.expect(left > 0).toBe(true)
			for id = 2, 4 do
				LeviathanRules.gone(fight, id)
			end
			for _, now in { 100, 115, 200, 300 } do
				local health, most = LeviathanRules.health(fight, now)
				t.expect(health).toBeCloseTo(left * most, 1e-6)
				t.expect(health > 0 and most >= LeviathanRules.HEALTH * LeviathanRules.LEAST).toBe(true)
			end
			t.expect(fight.left).toBe(left)
		end)

		t.it("counts no nonsense and no more than there is", function()
			local fight = LeviathanRules.begin({ 1 }, 0)
			for _, amount in { 0, -5, 0 / 0, math.huge } do
				t.expect(LeviathanRules.hit(fight, 1, amount, 0)).toBe(0)
			end
			t.expect(LeviathanRules.hit(fight, 1, 1e9, 0)).toBe(18e3)
			t.expect(fight.left).toBe(0)
			t.expect(LeviathanRules.hit(fight, 1, 10, 0)).toBe(0)
		end)

		t.it("gives every gun the same damage a second", function()
			for _, gun in GunRules.guns do
				t.expect(LeviathanRules.POWER * gun.damage * gun.pellets * gun.burst / gun.interval).toBeCloseTo(100, 1)
			end
		end)
	end)

	t.describe("The Rift Leviathan's pay", function()
		t.it("is for those with 3 % of an equal share", function()
			local fight = LeviathanRules.begin({}, 0)
			fight.dealt = { 1000, 1000, 30, 8 }
			local shares = LeviathanRules.shares(fight)
			local enough = 0.03 * 2038 / 4
			t.expect({ shares[1].enough, shares[3].enough, shares[4].enough }).toEqual({ true, 30 >= enough, 8 >= enough })
			t.expect({ shares[3].enough, shares[4].enough }).toEqual({ true, false })
			t.expect(LeviathanRules.shares(LeviathanRules.begin({}, 0))).toEqual({})
		end)

		t.it("is ten minutes of the own M, 30 Aura points, and a wing or the material of the highest planet", function()
			local profile = Profile.new()
			local minute = Rewards.perMinute(profile)
			local given = LeviathanRules.pay(profile, LeviathanRules.reward(profile, true, 0.25, 0, 0))
			t.expect(given.coins).toBe(math.floor(10 * minute))
			t.expect(given.auraPoints).toBe(30)
			t.expect(given.materials).toEqual({ golem_core = 1 })
			t.expect(given.wing).toBeNil()
			given = LeviathanRules.pay(profile, LeviathanRules.reward(profile, true, 0.24, 0, 0))
			t.expect(given.wing.wingType).toBe("shard")
			t.expect(given.wing.mutation ~= "normal").toBe(true)
			t.expect(given.materials).toBeNil()
			profile.unlocked.volcanic = true
			t.expect(LeviathanRules.reward(profile, true, 0.9, 0, 0).materials).toEqual({ titan_ember = 1 })
		end)

		-- a full storage, and `count` wings of `wingType` that wait already
		local function full(count, wingType)
			local profile = Profile.new()
			while not Storage.isFull(profile) do
				table.insert(profile.wings, { id = "x" .. #profile.wings, wingType = "shard", mutation = "normal", stars = 0 })
			end
			for i = 1, count or 0 do
				profile.waiting[i] = { wingType = wingType, mutation = "normal", stars = 0 }
			end
			return profile
		end

		t.it("lets the wing wait when the storage is full, with nothing in its place, until there is room", function()
			local profile = full()
			local count, coins = #profile.wings, profile.coins
			local reward = LeviathanRules.reward(profile, true, 0, 0, 0.999)
			local given = LeviathanRules.pay(profile, reward)
			t.expect({ given.waits, given.materials, given.gone }).toEqual({ true })
			t.expect(given.auraPoints).toBe(30)
			t.expect(profile.coins - coins).toBe(math.floor(10 * Rewards.perMinute(profile)))
			t.expect(next(profile.materials)).toBeNil()
			t.expect(reward.wing.mutation ~= "normal").toBe(true)
			t.expect(profile.waiting).toEqual({ { wingType = "shard", mutation = reward.wing.mutation, stars = 0 } })
			t.expect({ #profile.wings, #Storage.deliver(profile) }).toEqual({ count, 0 })
			table.remove(profile.wings)
			t.expect(#Storage.deliver(profile)).toBe(1)
			local came = profile.wings[count]
			t.expect({ came.wingType, came.mutation, came.id ~= nil, #profile.waiting }).toEqual({ "shard", reward.wing.mutation, true, 0 })
			table.remove(profile.wings, 1)
			t.expect(#Storage.deliver(profile)).toBe(0) -- never twice
		end)

		t.it("sells the cheapest when ten wait already, which can be the new one", function()
			local profile = full(Storage.WAITING, "ember")
			local given = LeviathanRules.pay(profile, LeviathanRules.reward(profile, true, 0, 0, 0))
			local sold = given.gone.wing == given.wing
			t.expect({ #profile.waiting, given.waits }).toEqual({ Storage.WAITING, not sold })
			profile = full(Storage.WAITING, "seraph")
			local coins = profile.coins
			given = LeviathanRules.pay(profile, LeviathanRules.reward(profile, true, 0, 0, 0))
			t.expect({ given.gone.wing == given.wing, given.waits, #profile.waiting }).toEqual({ true, false, Storage.WAITING })
			t.expect(given.gone.coins > 0 and profile.coins == coins + given.coins + given.gone.coins).toBe(true)
			-- its mutation counts: among plain ones of its kind it stays
			profile = full(Storage.WAITING, "shard")
			given = LeviathanRules.pay(profile, LeviathanRules.reward(profile, true, 0, 0, 0.999))
			t.expect({ given.gone.wing == given.wing, given.gone.wing.mutation, given.waits, #profile.waiting }).toEqual({ false, "normal", true, Storage.WAITING })
			t.expect(profile.waiting[Storage.WAITING]).toBe(given.wing)
		end)

		t.it("is half the Coins and nothing else when it leaves", function()
			local profile = Profile.new()
			local given = LeviathanRules.pay(profile, LeviathanRules.reward(profile, false, 0, 0, 0))
			t.expect(given.coins).toBe(math.floor(5 * Rewards.perMinute(profile)))
			t.expect({ given.auraPoints, given.wing, given.materials }).toEqual({})
		end)
	end)

	t.describe("A fight with the Rift Leviathan", function()
		t.it("goes from the start to the reward, for a new player as for a rich one", function()
			local s = setup({ roll = 0.9 })
			s.immortal = true
			local new = s.fighter(0, 20)
			local rich = Profile.new()
			for _, id in Catalog.planetOrder do
				rich.unlocked[id] = true
			end
			rich.wings = { { id = "w1", wingType = "eclipse", mutation = "corrupted", stars = 3 } }
			rich.equippedWing, rich.nextItemId = "w1", 2
			local other = s.fighter(10, 20, rich)
			local bystander = s.join(nil, Profile.new()) -- at the station
			t.expect(s.last()).toBeNil()
			s.begin()
			t.expect({ s.last().state, s.last().bossId, s.last().maxHealth }).toEqual({ "active", "rift_leviathan", 36e3 })
			t.expect({ s.Fights.planetOf(new), s.Fights.planetOf(other), s.Fights.planetOf(bystander) }).toEqual({ PLACE, PLACE })
			t.expect(new.Character.attributes.Fighting).toBe(PLACE)
			-- the feet of its model, 20 studs under the floor; it looks to the station
			local model = s.p.model
			t.expect((model.at.Position - (FLOOR + V.new(0, 35, 0))).Magnitude < 1e-3).toBe(true)
			t.expect((model.at.LookVector + V.new(ARENA.far.x, 0, ARENA.far.z)).Magnitude < 1e-3).toBe(true)

			s.shoot({ new, other, bystander }, 30)
			local dealt = {}
			for _, player in { new, other, bystander } do
				local sum = 0
				for _, hit in s.told(player, "BlastHit") do
					sum += hit.damage
				end
				table.insert(dealt, sum)
			end
			t.expect(dealt[1] > 2500 and dealt[1] < 3100).toBe(true)
			t.expect(math.abs(dealt[1] - dealt[2]) < 300).toBe(true)
			t.expect(dealt[3]).toBe(0)
			t.expect(#s.w.reported("damage")).toBe(0) -- it is not worth what the wing is

			local before = s.profiles[new].coins
			local took = 30
			while s.p.state == "active" and took < 360 do
				s.shoot({ new, other }, 5)
				took += 5
			end
			t.expect(took > 170 and took < 230).toBe(true)
			t.expect(s.finished).toBe(1)
			t.expect(s.last().state).toBe("idle")
			for _, player in { new, other } do
				t.expect(#s.told(player, "BossRewards")).toBe(1)
				local r = s.told(player, "BossRewards")[1]
				t.expect({ r.bossId, r.away, r.auraPoints, r.spins }).toEqual({ "rift_leviathan", false, 30, 1 })
				t.expect(s.profiles[player].spins).toBe(1)
			end
			t.expect(s.told(new, "BossRewards")[1].material).toBe("golem_core")
			t.expect(s.told(other, "BossRewards")[1].material).toBe("wardens_light")
			t.expect(s.profiles[new].coins - before).toBe(s.told(new, "BossRewards")[1].coins)
			t.expect(#s.told(bystander, "BossRewards")).toBe(0)
			t.expect(#s.w.reported("defeat")).toBe(2)
			s.run(0.5)
			t.expect(s.Fights.planetOf(new)).toBeNil()
			-- nothing more from the same event
			s.begin()
			s.immortal = true
			s.shoot({ new, other }, 10)
			s.listener.stop(s.event)
			t.expect(#s.told(new, "BossRewards")).toBe(1)
		end)

		t.it("tells of a full storage once, and of the wing that waits or of the one that was sold; never twice", function()
			local FULL = "Your wing storage is full: a wing you win now has to wait."
			for _, case in { { 0 }, { Storage.WAITING, "seraph" }, { Storage.WAITING, "shard" } } do
				local s = setup({ roll = 0, health = 0.05 })
				s.immortal = true
				local profile = Profile.new()
				while not Storage.isFull(profile) do
					table.insert(profile.wings, { id = "x" .. #profile.wings, wingType = "shard", mutation = "normal", stars = 0 })
				end
				for i = 1, case[1] do
					profile.waiting[i] = { wingType = case[2], mutation = "normal", stars = 0 }
				end
				local p, roomy = s.fighter(0, 20, profile), s.fighter(10, 20)
				local function told(player, text)
					local n = 0
					for _, one in s.told(player, "Notify") do
						n += if string.find(one, text, 1, true) then 1 else 0
					end
					return n
				end
				s.begin()
				t.expect({ told(p, FULL), told(roomy, FULL) }).toEqual({ 1, 0 })
				-- away and back in the same fight
				s.Flight.teleport(p, CF.new(0, 504, 0))
				s.run(2)
				s.Flight.teleport(p, CF.new(s.spot(0, 20)))
				s.run(2)
				t.expect({ s.Fights.planetOf(p), told(p, FULL) }).toEqual({ PLACE, 1 })
				local tries = 0
				while s.p.state == "active" and tries < 60 do
					s.shoot({ p, roomy }, 2)
					tries += 1
				end
				local r = s.told(p, "BossRewards")[1]
				t.expect({ r.wing.wingType, r.wing.mutation ~= "normal", r.material }).toEqual({ "shard", true })
				local sold = case[2] == "seraph"
				t.expect({ r.waits, r.sold ~= nil }).toEqual({ not sold, sold })
				t.expect(told(p, "Too many wings wait: ")).toBe(if case[2] == "shard" then 1 else 0)
				t.expect(#profile.waiting).toBe(if case[1] == 0 then 1 else Storage.WAITING)
				t.expect(next(profile.materials)).toBeNil()
				local other = s.told(roomy, "BossRewards")[1]
				t.expect({ other.wing.wingType, other.waits or false, other.sold }).toEqual({ "shard", false })
				-- the same event once more pays nothing; the next fight tells of the full storage again
				local waiting, coins = #profile.waiting, profile.coins
				s.begin()
				t.expect(told(p, FULL)).toBe(2)
				s.shoot({ p, roomy }, 5)
				s.listener.stop(s.event)
				t.expect({ #s.told(p, "BossRewards"), #profile.waiting, profile.coins }).toEqual({ 1, waiting, coins })
			end
		end)

		t.it("goes through its attacks one at a time, and roars from half its health on", function()
			for _, seed in { 1, 2 } do
				local s = setup({ seed = seed })
				s.immortal = true
				local list = {}
				for i = 1, if seed == 1 then 1 else 6 do
					list[i] = s.fighter(i * 8 - 30, 10)
				end
				s.begin()
				while s.p.state == "active" do
					s.shoot(list, 5)
				end
				local kinds, free = {}, 0
				for _, sent in s.toAll do
					if sent.name == "BossAttack" then
						local a = sent.args[1]
						t.expect(a.planetId).toBe(PLACE)
						t.expect(sent.at >= free + 0.6).toBe(true) -- the floor was free for a while
						local last = 0
						for _, zone in a.zones do
							last = math.max(last, (zone.after or 0) + (zone.seconds or 0) + (if zone.maxRadius then (zone.maxRadius + zone.thickness) / zone.speed else 0))
						end
						free = a.landsAt + last
						t.expect(a.landsAt - sent.at).toBeCloseTo(a.warning, 1e-6)
						table.insert(kinds, a.kind)
					end
				end
				t.expect({ kinds[1], kinds[2], kinds[3], kinds[4] }).toEqual({ "rift_breath", "rift_shards", "tail_slam", "rift_breath" })
				local roar = table.find(kinds, "rift_roar")
				t.expect(roar ~= nil and roar > #kinds * 0.35 and roar < #kinds * 0.65).toBe(true)
				t.expect(kinds[roar + 4]).toBe("rift_roar")
				t.expect(#s.hurt > 0).toBe(true)
			end
		end)

		t.it("hurts nobody in the first seconds after they come in or come back", function()
			local s = setup()
			local p = s.fighter(0, 20)
			s.begin()
			s.run(12, function()
				p.Character:FindFirstChildOfClass("Humanoid").Health = 100
			end)
			-- defeated, and put back by the arena
			s.defeat(p)
			s.run(1)
			t.expect(s.Fights.planetOf(p)).toBeNil()
			s.spawn(p, s.spot(0, -60))
			s.Flight.teleport(p, CF.new(s.spot(0, -60)))
			local humanoid = p.Character:FindFirstChildOfClass("Humanoid")
			local first = nil
			function humanoid.TakeDamage()
				first = first or s.w.now
			end
			local back = nil
			s.run(40, function()
				if not back and s.Fights.planetOf(p) then
					back = s.w.now
				end
			end)
			t.expect(back ~= nil and first ~= nil).toBe(true)
			t.expect(first - back >= 2.9).toBe(true)
		end)

		t.it("leaves with half the Coins for those who fought, and only a word for the others", function()
			local s = setup()
			s.immortal = true
			local p, idle = s.fighter(0, 20), s.fighter(30, 0)
			s.begin()
			s.shoot({ p }, 10)
			local model = s.p.model
			s.listener.stop(s.event)
			t.expect(model.destroyed).toBe(true)
			t.expect(s.finished).toBe(0)
			local r = s.told(p, "BossRewards")[1]
			t.expect({ r.away, r.spins, r.auraPoints, r.material, r.wing }).toEqual({ true })
			t.expect(r.coins).toBe(math.floor(5 * Rewards.perMinute(Profile.new())))
			t.expect(#s.told(idle, "BossRewards")).toBe(0)
			t.expect(s.told(idle, "Notify")[#s.told(idle, "Notify")]).toBe("The Rift Leviathan is gone...")
			s.listener.stop(s.event) -- a second time does nothing
			t.expect(#s.told(p, "BossRewards")).toBe(1)
		end)

		t.it("goes on when a player leaves the game, and pays somebody who went back to the station", function()
			local s = setup({ health = 0.2 })
			s.immortal = true
			local p, gone, far = s.fighter(0, 20), s.fighter(10, 20), s.fighter(20, 20)
			s.begin()
			s.shoot({ p, gone, far }, 10)
			gone.Parent = nil
			s.Flight.teleport(far, CF.new(0, 504, 0))
			local tries = 0
			while s.p.state == "active" and tries < 60 do
				s.shoot({ p }, 5)
				tries += 1
			end
			t.expect(s.last().state).toBe("idle")
			t.expect(#s.told(p, "BossRewards")).toBe(1)
			t.expect(#s.told(far, "BossRewards")).toBe(1)
			t.expect(#s.told(gone, "BossRewards")).toBe(0)
			t.expect(s.profiles[p].debugged).toBe(true) -- a scaled one stays off the leaderboards
		end)

		t.it("works out where it can be hit once in a step, however many bolts fly and however the clock runs on", function()
			local s = setup()
			s.immortal = true
			local list = {}
			for i = 1, 6 do
				list[i] = s.fighter(i * 8 - 30, 10)
			end
			s.begin()
			local real, count, steps = LeviathanRig.balls, 0, 0
			LeviathanRig.balls = function(...)
				count += 1
				return real(...)
			end
			s.creep = 1e-5
			local ok, why = pcall(s.shoot, list, 3)
			LeviathanRig.balls = real
			steps = 3 / FRAME
			t.expect(ok or why).toBe(true)
			t.expect(count > steps / 2 and count <= steps).toBe(true)
		end)

		t.it("comes also to an empty arena, and waits there", function()
			local s = setup()
			s.begin()
			s.run(20)
			t.expect(s.p.state).toBe("active")
			for _, sent in s.toAll do
				t.expect(sent.name ~= "BossAttack").toBe(true)
			end
			t.expect({ s.siblings.Boss.awaken(PLACE) }).toEqual({ [2] = "no guardian to awaken" })
		end)

		t.it("can be hit from everywhere on the floor, with the shortest gun", function()
			local shortest = math.huge
			for _, gun in GunRules.guns do
				shortest = math.min(shortest, gun.range)
			end
			for x = -96, 96, 12 do
				for z = -96, 96, 12 do
					if x * x + z * z <= 96 * 96 then
						local at = V.new(LeviathanRig.toWorld(x, 3, z))
						local best = math.huge
						for _, ball in LeviathanRig.balls(nil, 0) do
							best = math.min(best, (V.new(ball.x, ball.y, ball.z) - at).Magnitude - ball.radius)
						end
						t.expect(best > 0 and best < shortest).toBe(true)
					end
				end
			end
		end)
	end)

	t.describe("The body that stands in for the Rift Leviathan", function()
		local model = luau.load(luau.compile(fs.readFile("src/server/LeviathanModel.luau")), {
			debugName = "LeviathanModel",
			environment = setmetatable({
				game = { GetService = function()
					return { Shared = { LeviathanRig = LeviathanRig } }
				end },
				require = function(module)
					return module
				end,
				Instance = roblox.Instance, Color3 = roblox.Color3, Enum = roblox.Enum, Vector3 = V, CFrame = CF,
			} :: any, { __index = getfenv() }),
		})().build()

		t.it("has every joint of the rig, in its place, and nothing solid or anchored but the root", function()
			for _, joint in LeviathanRig.model.joints do
				local piece = model:FindFirstChild(joint.name)
				local motor = nil
				for _, d in model:GetDescendants() do
					if d:IsA("Motor6D") and d.Name == joint.name then
						motor = d
					end
				end
				t.expect(piece ~= nil and motor ~= nil).toBe(true)
				t.expect(motor.Part1.Name).toBe(joint.name)
				t.expect(motor.Part0.Name).toBe(joint.parent or "Root")
				local at = (motor.Part0.CFrame * motor.C0).Position
				t.expect((at - V.new(table.unpack(joint.pos))).Magnitude < 0.01).toBe(true)
				t.expect(((motor.Part1.CFrame * motor.C1).Position - at).Magnitude < 0.01).toBe(true)
			end
			local parts = 0
			for _, d in model:GetDescendants() do
				if d:IsA("BasePart") then
					parts += 1
					t.expect(d.CanCollide).toBe(false)
					t.expect(d.Anchored).toBe(d.Name == "Root")
				end
			end
			t.expect(parts < 260).toBe(true)
		end)

		t.it("is about 90 studs over the floor and keeps off it, but for the claws", function()
			local top = 0
			for _, d in model:GetDescendants() do
				if d:IsA("BasePart") and d.Name ~= "Root" then
					local cf, half = d.CFrame, d.Size / 2
					local function reach(axis)
						return math.abs(cf.RightVector[axis]) * half.X + math.abs(cf.UpVector[axis]) * half.Y + math.abs(cf.LookVector[axis]) * half.Z
					end
					top = math.max(top, cf.Position.Y + reach("Y"))
					local flat = math.sqrt(cf.Position.X ^ 2 + cf.Position.Z ^ 2)
					if flat < 88 and not string.find(d.Name, "Forearm") then
						t.expect(if cf.Position.Y - reach("Y") >= LeviathanRig.FLOOR + 12 then "off" else `{d.Name} {cf.Position}`).toBe("off")
					end
				end
			end
			t.expect(top - LeviathanRig.FLOOR > 85 and top - LeviathanRig.FLOOR < 100).toBe(true)
		end)

		t.it("is where the shots hit", function()
			for i, ball in LeviathanRig.balls(nil, 0) do
				local near = math.huge
				for _, d in model:GetDescendants() do
					if d:IsA("BasePart") and d.Name ~= "Root" then
						local at = d.CFrame.Position
						local x, y, z = LeviathanRig.toWorld(at.X, at.Y - LeviathanRig.FLOOR, at.Z)
						near = math.min(near, (V.new(x, y, z) - V.new(ball.x, ball.y, ball.z)).Magnitude)
					end
				end
				t.expect(if near <= ball.radius then "there" else `ball {i}: {near}`).toBe("there")
			end
		end)

		t.it("sways no further from where the shots hit than half of each ball", function()
			local rest = LeviathanRig.ballsOf({})
			for at = 0, 400, 0.5 do
				local pose = BossRig.plant(LeviathanRig.moves.breathe(at, LeviathanRig.model.breath), "rift_leviathan")
				for i, ball in LeviathanRig.ballsOf(pose) do
					local x, y, z = ball.x - rest[i].x, ball.y - rest[i].y, ball.z - rest[i].z
					if math.sqrt(x * x + y * y + z * z) > ball.radius / 2 then
						error(`ball {i} is {math.sqrt(x * x + y * y + z * z)} studs away`, 0)
					end
				end
			end
		end)

		t.it("uses the rig and the moves of its own", function()
			t.expect(BossRig.models.rift_leviathan).toBe(LeviathanRig.model)
			t.expect(BossRig.moves("rift_leviathan")).toBe(LeviathanRig.moves)
			-- what lies on the edge stays there while the chest breathes
			local pose = BossRig.plant({ Torso = { rx = 3, py = 0.01 } }, "rift_leviathan")
			local at = LeviathanRig.place(pose, "Tail1", { 0, 14, -112 })
			t.expect(at[2]).toBeCloseTo(14, 0.01)
			t.expect(at[3]).toBeCloseTo(-112, 0.01)
		end)
	end)
end
