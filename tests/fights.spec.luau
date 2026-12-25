-- Whole guardian fights on the server: the real Fights, Boss, Rolls, Flight and Travel with simulated
-- players (helpers/space), from the crystals in the device to the reward.
local roblox = require("@lune/roblox")

local Space = require("./helpers/space")
local GunRules = require("../src/shared/GunRules")
local Layout = require("../src/shared/Layout")
local Rules = require("../src/shared/Rules")

local V, CF = roblox.Vector3, roblox.CFrame
local NAN = 0 / 0
local FRAME = 1 / 60

local function groundOf(planetId)
	local arena = Layout.planets[planetId].arena
	return V.new(arena.center.x, arena.center.y + arena.height, arena.center.z)
end
local CRYSTAL = groundOf("crystal")

local function signal()
	return { Connect = function() end }
end

-- Something World has built, with a tag.
local function thing(position, attributes)
	local one = { Position = position, Parent = "world", isInstance = true, Destroying = signal() }
	function one.IsA(_self, class)
		return class == "BasePart"
	end
	function one.GetAttribute(_self, name)
		return attributes[name]
	end
	function one.FindFirstChild() end
	return one
end

-- A guardian's model as StoreAssets keeps it.
local function guardian()
	local root = thing(V.zero, {})
	local model = { Parent = nil }
	function model.IsA(_self, class)
		return class == "Model"
	end
	function model.FindFirstChild()
		return root
	end
	function model.GetDescendants()
		return {}
	end
	function model.SetAttribute() end
	function model.PivotTo() end
	function model.Destroy() end
	function model.Clone()
		return guardian()
	end
	return model
end

local function setup(options)
	options = options or {}
	local s = Space.new()
	local w = s.w
	local beat
	s.services.RunService = {
		IsStudio = function()
			return true
		end,
		Heartbeat = {
			Connect = function(_self, f)
				beat = f
			end,
		},
	}
	s.services.ServerStorage = {
		FindFirstChild = function()
			return { FindFirstChild = guardian }
		end,
	}
	local devices = {}
	s.tagged.SummonDevice, s.tagged.Arena = {}, {}
	for _, id in { "crystal", "volcanic", "celestial" } do
		local ground = groundOf(id)
		devices[id] = thing(ground + V.new(0, 0, 90), { PlanetId = id })
		table.insert(s.tagged.SummonDevice, devices[id])
		table.insert(s.tagged.Arena, thing(ground, { PlanetId = id, Radius = Layout.planets[id].arena.radius, TopY = ground.Y }))
	end
	function s.services.CollectionService.HasTag(_self, inst, tag)
		return table.find(s.tagged[tag], inst) ~= nil
	end
	function s.services.CollectionService.GetInstanceAddedSignal()
		return signal()
	end
	s.rays, s.wall = 0, nil
	local workspace = {
		FindFirstChildWhichIsA = function() end,
		GetServerTimeNow = function()
			return w.now
		end,
		GetAttribute = function(_self, name)
			return if name == "TestBossHealthScale" then options.health else nil
		end,
		Raycast = function(_self, origin, reach)
			if reach.Unit.Y < -0.999 and reach.Magnitude < 20 then -- Rolls looks for the ground under somebody
				return if origin.Y + reach.Y <= CRYSTAL.Y then {} else nil
			end
			s.rays += 1
			if s.wall and s.wall < reach.Magnitude then
				return { Position = origin + reach.Unit * s.wall }
			end
			return nil
		end,
	}
	s.workspace = workspace
	local globals = {
		workspace = workspace,
		Enum = roblox.Enum,
		RaycastParams = {
			new = function()
				return {}
			end,
		},
		Random = {
			new = function()
				return {
					NextNumber = function(_self, low)
						return low or options.roll or 0.999
					end,
					NextInteger = function(_self, low)
						return low
					end,
				}
			end,
		},
		typeof = function(v)
			return if type(v) == "table" and v.isInstance then "Instance" else typeof(v)
		end,
	}
	s.siblings.Meditation = s.load("Meditation", globals, { "states" })
	s.siblings.Fights = s.load("Fights", globals)
	s.siblings.Boss = s.load("Boss", globals, { "planets", "projectiles", "nextShot", "hits", "dealDamage" })
	s.siblings.Rolls = s.load("Rolls", globals)
	s.Fights, s.Boss, s.Rolls = s.siblings.Fights, s.siblings.Boss, s.siblings.Rolls
	s.start()
	s.siblings.Meditation.start() -- first: the handlers here keep one listener a remote, and Blast is Boss's
	s.Boss.start()
	s.Fights.start()
	s.Rolls.start()
	s.boss = s.Boss.inside.planets

	function s.run(seconds, each)
		for _ = 1, math.floor(seconds / FRAME + 0.5) do
			w.advance(FRAME)
			if each then
				each()
			end
			beat(FRAME)
		end
	end
	function s.humanoid(player)
		return player.Character:FindFirstChildOfClass("Humanoid")
	end
	-- Puts the player at an offset from the middle of an arena's ground.
	function s.put(player, x, y, z, planetId)
		s.Flight.teleport(player, CF.new(groundOf(planetId or "crystal") + V.new(x, y, z)))
	end
	function s.fighter(x, z, wings, profile)
		profile = profile or Space.profile({ "crystal" }, true)
		if wings then
			profile.wings = {}
			for i, wingType in wings do
				profile.wings[i] = { id = "w" .. i, wingType = wingType, mutation = "normal", stars = 0 }
			end
			profile.equippedWing, profile.nextItemId = "w1", #wings + 1
		end
		local player = s.join(nil, profile)
		local humanoid = s.humanoid(player)
		function humanoid.TakeDamage(_self, amount)
			humanoid.Health -= amount
			if humanoid.Health <= 0 then
				s.defeat(player)
			end
		end
		s.put(player, x, 3, z)
		return player
	end
	function s.wake(planetId, active)
		s.Boss.awaken(planetId or "crystal")
		s.run(if active then 5.3 else 0.3)
	end
	function s.aim(player, planetId)
		s.handlers.Blast(player, s.boss[planetId or "crystal"].pos)
	end
	function s.shown(player)
		return player.Character.attributes
	end
	function s.hitSum(player)
		local damage, count = 0, 0
		for _, hit in s.told(player, "BlastHit") do
			damage += hit.damage
			count += hit.count
		end
		return damage, count
	end
	return s
end

-- Keeps the guardian from hurting anybody, for tests about something else.
local function calm(s, planetId)
	s.boss[planetId or "crystal"].nextAttack = math.huge
end

return function(t)
	t.describe("A whole fight", function()
		t.it("goes from the last crystal to the reward", function()
			local s = setup({ health = 0.05 })
			local p = s.fighter(0, 60, { "void", "mechanical", "crystal_wings" })
			local locked = s.fighter(10, 60)
			s.profiles[locked].unlocked.crystal = nil
			s.profiles[p].energy.crystal = 10
			s.put(p, 0, 3, 80) -- at the device
			s.run(0.3)
			t.expect(s.shown(p).Fighting).toBeNil()
			t.expect(s.handlers.Deposit(p, s.tagged.SummonDevice[1])).toEqual({ deposited = 10, progress = 10 })

			-- the warning: a gun in the hands before the guardian stands there
			s.run(0.3)
			t.expect(s.boss.crystal.state).toBe("warning")
			t.expect(s.Fights.planetOf(p)).toBe("crystal")
			local shown = s.shown(p)
			t.expect({ shown.Fighting, shown.GunWing, shown.GunMutation, shown.GunStars, shown.GunSlot }).toEqual({ "crystal", "void", "normal", 0, 1 })
			local body = s.humanoid(p)
			t.expect({ body.WalkSpeed, body.JumpHeight, body.UseJumpPower }).toEqual({ 26, 14, false })
			t.expect(s.shown(locked).Fighting).toBeNil()
			t.expect(s.humanoid(locked).WalkSpeed).toBe(16)
			s.handlers.Blast(p, CRYSTAL + V.new(0, 20, 0)) -- hits nothing yet
			s.run(5)
			t.expect(s.boss.crystal.state).toBe("active")
			t.expect(s.hitSum(p)).toBe(0)

			-- the guardian aims at the fighter only, and is shot until it falls
			local health = s.boss.crystal.maxHealth
			local shots = 0
			while s.boss.crystal.state == "active" and shots < 200 do
				s.humanoid(p).Health = 100
				s.aim(p)
				s.aim(locked)
				shots += 1
				s.run(1.1)
			end
			t.expect(s.boss.crystal.state).toBe("cooldown")
			t.expect(s.humanoid(locked).Health).toBe(100)
			t.expect((s.hitSum(p))).toBeCloseTo(health, 1e-6)
			t.expect(#s.told(p, "BossRewards")).toBe(1)
			t.expect(s.told(p, "BossRewards")[1].share).toBe(1)
			t.expect(#s.told(locked, "BossRewards")).toBe(0)
			local dealt = 0
			for _, r in s.w.reported("damage") do
				t.expect({ r.player, r.detail }).toEqual({ p, { bossId = "crystal_golem", planetId = "crystal" } })
				dealt += r.amount
			end
			t.expect(dealt).toBeCloseTo(health, 1e-6)
			t.expect(s.w.reported("defeat")).toEqual({
				{ player = p, kind = "defeat", amount = 1, detail = { bossId = "crystal_golem", planetId = "crystal", share = 1 } },
			})
			t.expect(s.profiles[p].defeated).toEqual({ crystal_golem = 1 })

			-- and everything is as it was
			s.run(0.3)
			t.expect(s.Fights.planetOf(p)).toBeNil()
			for _, name in { "Fighting", "GunWing", "GunMutation", "GunStars", "GunSlot" } do
				t.expect(s.shown(p)[name]).toBeNil()
			end
			t.expect({ body.WalkSpeed, body.JumpHeight, body.UseJumpPower }).toEqual({ 16, 7.2, true })
		end)

		t.it("tells everybody how many crystals are in the device, also who joins later", function()
			local s = setup()
			local p = s.fighter(0, 60)
			local function last()
				local told = nil
				for _, one in s.toAll do
					if one.name == "BossState" and one.args[1].planetId == "crystal" then
						told = one.args[1]
					end
				end
				return { told.state, told.progress }
			end
			s.profiles[p].energy.crystal = 4
			s.put(p, 0, 3, 80)
			s.run(0.3)
			t.expect(s.handlers.Deposit(p, s.tagged.SummonDevice[1])).toEqual({ deposited = 4, progress = 4 })
			t.expect(last()).toEqual({ "idle", 4 })
			for _, state in s.handlers.GetBossStates(p) do
				t.expect(state.progress).toBe(if state.planetId == "crystal" then 4 else 0)
			end
			s.profiles[p].energy.crystal = 9
			s.run(0.3)
			t.expect(s.handlers.Deposit(p, s.tagged.SummonDevice[1])).toEqual({ deposited = 6, progress = 10 })
			t.expect(last()).toEqual({ "warning", 10 })
		end)

		t.it("gives nothing to somebody for whom the planet is locked by then", function()
			local s = setup({ health = 0.05 })
			local p, ascended = s.fighter(0, 60, { "void" }), s.fighter(10, 60, { "void" })
			s.wake("crystal", true)
			s.aim(ascended)
			s.run(1.1)
			t.expect((s.hitSum(ascended)) > 0).toBe(true)
			s.profiles[ascended].unlocked.crystal = nil
			local coins = s.profiles[ascended].coins
			for _ = 1, 200 do
				if s.boss.crystal.state ~= "active" then
					break
				end
				s.humanoid(p).Health = 100
				s.aim(p)
				s.run(1.1)
			end
			t.expect(s.boss.crystal.state).toBe("cooldown")
			t.expect(#s.told(p, "BossRewards")).toBe(1)
			t.expect(#s.told(ascended, "BossRewards")).toBe(0)
			t.expect(s.profiles[ascended].coins).toBe(coins)
			t.expect(next(s.profiles[ascended].defeatedSince)).toBeNil()
		end)

		t.it("reports the wing a guardian leaves behind", function()
			local s = setup({ health = 0.01, roll = 0.3 })
			local p = s.fighter(0, 60, { "void" })
			s.wake("crystal", true)
			calm(s)
			while s.boss.crystal.state == "active" do
				s.aim(p)
				s.run(1.1)
			end
			local detail = { wingType = "shard", mutation = "normal", how = "boss" }
			t.expect(s.w.reported("wing")).toEqual({ { player = p, kind = "wing", amount = 1, detail = detail } })
			t.expect(#s.profiles[p].wings).toBe(2)
			t.expect(s.told(p, "BossRewards")[1].coins).toBe(s.profiles[p].coins)
		end)

		t.it("warns once of a full wing storage, at the device or when the guardian comes, and lets the wing wait", function()
			local many = {}
			for i = 1, 60 do
				many[i] = if i == 1 then "void" else "shard"
			end
			local s = setup({ health = 0.01, roll = 0.3 })
			local p, late, free = s.fighter(0, 60, many), s.fighter(10, 60, many), s.fighter(-10, 60, { "void" })
			local WARNING = "Your wing storage is full: a wing you win now has to wait."
			local function warnings(player)
				local n = 0
				for _, text in s.told(player, "Notify") do
					n += if text == WARNING then 1 else 0
				end
				return n
			end
			s.profiles[p].energy.crystal = 20
			s.put(p, 0, 3, 80)
			s.run(0.3)
			s.handlers.Deposit(p, s.tagged.SummonDevice[1])
			t.expect({ warnings(p), warnings(late) }).toEqual({ 1, 0 })
			s.run(5.6)
			t.expect(s.boss.crystal.state).toBe("active")
			t.expect({ warnings(p), warnings(late), warnings(free) }).toEqual({ 1, 1, 0 })
			calm(s)
			while s.boss.crystal.state == "active" do
				s.aim(p)
				s.run(1.1)
			end
			local reward = s.told(p, "BossRewards")[1]
			t.expect({ reward.wing.wingType, reward.waits, reward.sold }).toEqual({ "shard", true, nil })
			t.expect({ #s.profiles[p].wings, #s.profiles[p].waiting }).toEqual({ 60, 1 })
			t.expect(s.w.reported("wing")[1].detail).toEqual({ wingType = "shard", mutation = "normal", how = "boss" }) -- it is won: into the book
		end)

		t.it("says what became of the wing when ten wait already", function()
			local many = { "void" }
			for i = 2, 60 do
				many[i] = "shard"
			end
			for _, waiting in { "geode", "starter" } do
				local s = setup({ health = 0.01, roll = 0.3 })
				local p = s.fighter(0, 60, many)
				local profile = s.profiles[p]
				profile.waiting = {}
				for i = 1, 10 do
					profile.waiting[i] = { wingType = waiting, mutation = "normal", stars = 0 }
				end
				s.wake("crystal", true)
				calm(s)
				while s.boss.crystal.state == "active" do
					s.aim(p)
					s.run(1.1)
				end
				local reward, notes = s.told(p, "BossRewards")[1], table.concat(s.told(p, "Notify"), " ")
				t.expect(#profile.waiting).toBe(10)
				if waiting == "geode" then -- the won shard is worth the least
					t.expect({ reward.waits, reward.sold > 0 }).toEqual({ false, true })
					t.expect(string.find(notes, "Too many wings wait")).toBeNil()
				else
					t.expect({ reward.waits, reward.sold }).toEqual({ true, nil })
					t.expect(string.find(notes, "Too many wings wait: Starter Wings sold for", 1, true) ~= nil).toBe(true)
				end
			end
		end)

		t.it("hurts fighters, and not below what one can jump over", function()
			local s = setup()
			local low, high, locked = s.fighter(30, 0), s.fighter(0, 30), s.fighter(-10, 0)
			s.profiles[locked].unlocked.crystal = nil
			s.wake()
			s.run(5 + 3)
			t.expect(s.boss.crystal.attackIndex).toBe(1) -- the ground slam
			s.run(1)
			t.expect(s.humanoid(low).Health).toBe(100)
			s.put(high, 0, 12, 30)
			s.run(0.4)
			t.expect(s.humanoid(low).Health).toBe(70)
			t.expect(s.humanoid(high).Health).toBe(100)
			t.expect(s.humanoid(locked).Health).toBe(100) -- right in it, and nobody the guardian follows
			t.expect(s.boss.crystal.pos.X > CRYSTAL.X - 1).toBe(true)
		end)
	end)

	t.describe("The health of a guardian", function()
		local GOLEM = 3000
		-- A calm guardian on Crystal with these fighters; hit(player, part) does that part of its health for one.
		local function fight(count)
			local s = setup()
			local players = {}
			for i = 1, count do
				players[i] = s.fighter(-40 + i * 6, 40)
			end
			s.wake("crystal", true)
			calm(s)
			local boss = s.boss.crystal
			return players, boss, function(player, part)
				return s.Boss.inside.dealDamage(boss, player, GOLEM * part)
			end, s
		end
		local function near(boss, health, max)
			t.expect(boss.health).toBeCloseTo(health, 1e-6)
			t.expect(boss.maxHealth).toBeCloseTo(max, 1e-6)
		end

		t.it("does not grow for passers-by with a bolt each", function()
			local players, boss, hit = fight(12)
			hit(players[1], 0.9)
			for i = 2, 12 do
				hit(players[i], 1 / GOLEM)
			end
			near(boss, GOLEM * 0.1 - 11, GOLEM)
		end)

		t.it("does not grow for one shot each either, however strong it is and of whatever gun", function()
			for id, gun in GunRules.guns do
				local players, boss, hit, s = fight(12)
				for _ = 1, gun.burst do
					for i = 2, 12 do
						for _ = 1, gun.pellets do
							hit(players[i], 0.8 / 11 / gun.burst / gun.pellets) -- more than minContribution for each of them
						end
					end
					s.run(gun.burstGap)
				end
				s.run(1)
				t.expect(`{id} {boss.maxHealth}`).toBe(`{id} {GOLEM}`)
				near(boss, GOLEM * 0.2, GOLEM)
			end
		end)

		t.it("does not grow for weak shooters who keep on, so that nobody can make a fight longer or better paid with them", function()
			for _, others in { 1, 3, 11 } do
				local players, boss, hit, s = fight(1 + others)
				local before, own = s.profiles[players[1]].coins, 0
				for second = 1, 60 do
					own += if boss.state == "active" then hit(players[1], 0.02) else 0
					for i = 2, 1 + others do
						if boss.state == "active" then
							t.expect(boss.maxHealth).toBe(GOLEM)
							hit(players[i], 0.0001)
						end
					end
					s.run(1)
				end
				t.expect(boss.state).toBe("cooldown")
				t.expect(own > 0.94 * GOLEM).toBe(true)
				local paid = s.told(players[1], "BossRewards")[1]
				t.expect(paid.share).toBeCloseTo(own / GOLEM, 1e-3)
				t.expect(paid.coins).toBe(s.profiles[players[1]].coins - before)
			end
		end)

		t.it("lets nobody's late first hits lift what is left of it", function()
			local players, boss, hit, s = fight(2)
			hit(players[2], 0.006) -- a weak one: it takes them six seconds to be a fighter
			for _ = 1, 6 do
				hit(players[1], 0.1)
				s.run(1)
			end
			local part = boss.health / boss.maxHealth
			hit(players[2], 0.006)
			near(boss, GOLEM * 1.5 * (part - 0.006), GOLEM * 1.5)
		end)

		t.it("has its full health for friends who begin together, and pays each of them for it", function()
			local function together(count, every, shot)
				local players, boss, hit, s = fight(count)
				local before, dealt, highest = s.profiles[players[1]].coins, 0, 0
				while boss.state == "active" do
					for _, p in players do
						dealt += hit(p, shot)
					end
					highest = math.max(highest, boss.maxHealth)
					s.run(every)
				end
				t.expect(highest).toBe(Rules.bossHealth("crystal_golem", count))
				t.expect(#s.w.warnings + #s.w.errors).toBe(0)
				return dealt / GOLEM, s.profiles[players[1]].coins - before
			end
			local _, alone = together(1, 0.25, 0.005)
			-- a fast gun; the slowest one in strong hands, where the last one's first shot comes after 22 % are gone; and who
			-- shoots seldom on purpose
			for _, gun in { { 0.25, 0.005, 0.95 }, { 1.1, 0.02, 0.85 }, { 3.2, 0.02, 0.85 } } do
				for _, count in { 4, 12 } do
					local health = 1 + 0.5 * (count - 1)
					local dealt, coins = together(count, gun[1], gun[2])
					t.expect(dealt > gun[3] * health and dealt < health + 1e-6).toBe(true)
					t.expect(math.abs(coins / alone - dealt / count) < 0.02).toBe(true)
				end
			end
		end)

		t.it("grows for who really fights, and what has been done stays done", function()
			local players, boss, hit, s = fight(2)
			hit(players[1], 0.3)
			s.run(1)
			hit(players[1], 0.2)
			hit(players[2], 0.04)
			near(boss, GOLEM * 0.46, GOLEM)
			s.run(1)
			hit(players[2], 0.01)
			near(boss, GOLEM * (0.5 * 1.5 - 0.05), GOLEM * 1.5) -- as if it had grown before their first hit
			hit(players[1], 0.15)
			near(boss, GOLEM * (0.5 * 1.5 - 0.2), GOLEM * 1.5)
		end)

		t.it("never rises for one player alone, who shoots, rests and comes back", function()
			local players, boss, hit, s = fight(1)
			local lowest = GOLEM
			for _, rest in { 0.3, 2, 6, 31, 61, 1 } do
				for _ = 1, 4 do
					hit(players[1], 0.02)
					s.run(rest)
					t.expect(boss.maxHealth).toBe(GOLEM)
					t.expect(boss.health <= lowest).toBe(true)
					lowest = boss.health
				end
			end
			t.expect(boss.state).toBe("active")
			near(boss, GOLEM * 0.52, GOLEM)
		end)

		t.it("counts nobody who has left the game or not hit it for half a minute, until they hit it again", function()
			local players, boss, hit, s = fight(3)
			local function shoot(p, part)
				hit(p, part / 2)
				s.run(0.6)
				hit(p, part / 2)
			end
			for _, p in players do
				shoot(p, 0.1)
			end
			t.expect(boss.maxHealth).toBe(GOLEM * 2)
			local part = boss.health / boss.maxHealth
			s.w.leave(players[3])
			s.run(0.1)
			near(boss, GOLEM * 1.5 * part, GOLEM * 1.5)
			s.run(20)
			hit(players[1], 0.001)
			part = boss.health / boss.maxHealth
			s.run(11)
			near(boss, GOLEM * part, GOLEM)
			shoot(players[2], 0.001)
			t.expect(boss.maxHealth).toBe(GOLEM * 1.5)
			t.expect(#s.w.warnings + #s.w.errors).toBe(0)
		end)

		t.it("is paid for as it was shot away: the same damage pays the same, whoever came by or late", function()
			local function pay(others, late)
				local players, boss, hit, s = fight(1 + others)
				hit(players[1], 0.45)
				s.run(1)
				hit(players[1], 0.45)
				for _ = 1, 2 do
					for i = 2, 1 + others do
						hit(players[i], late / 2)
					end
					s.run(1)
				end
				hit(players[1], 0.06) -- 0.96 in all
				local before = s.profiles[players[1]].coins
				while boss.state == "active" do
					hit(players[2], 0.01)
				end
				return s.profiles[players[1]].coins - before
			end
			local alone = pay(1, 1 / GOLEM)
			t.expect(alone > 0).toBe(true)
			t.expect(math.abs(pay(5, 1 / GOLEM) - alone) <= 1).toBe(true)
			t.expect(math.abs(pay(1, 0.05) / alone - 1) < 0.01).toBe(true)
		end)
	end)

	t.describe("A guardian vanishes", function()
		local function active(s)
			return s.boss.crystal.state == "active"
		end
		t.it("30 seconds after the last fighter has gone, also while somebody is busy near it", function()
			local s = setup()
			local p, miner = s.fighter(40, 0), s.fighter(0, 110) -- outside the fight, well within 250 studs
			s.wake("crystal", true)
			calm(s)
			s.run(40)
			t.expect(active(s)).toBe(true)
			t.expect(s.Fights.planetOf(miner)).toBeNil()
			s.put(p, 0, 3, 100, "volcanic")
			s.run(29)
			t.expect(active(s)).toBe(true)
			s.run(1.5)
			t.expect(active(s)).toBe(false)
		end)

		t.it("and says when, as long as nobody is in its fight", function()
			local s = setup()
			local p = s.fighter(40, 0)
			local function leaves()
				local told = nil
				for _, one in s.toAll do
					if one.name == "BossState" and one.args[1].planetId == "crystal" then
						told = one.args[1]
					end
				end
				return told.leavesAt
			end
			s.wake("crystal", true)
			calm(s)
			t.expect(leaves()).toBeNil()
			s.put(p, 0, 3, 100, "volcanic")
			s.run(1)
			local at = leaves()
			t.expect(at > s.w.now + 28 and at < s.w.now + 30).toBe(true)
			s.run(10)
			t.expect(leaves()).toBe(at)
			s.put(p, 40, 3, 0)
			s.run(1)
			t.expect(leaves()).toBeNil()
			s.put(p, 0, 3, 100, "volcanic")
			s.run(1)
			at = leaves()
			s.run(at - s.w.now - 0.5)
			t.expect(active(s)).toBe(true)
			s.run(1)
			t.expect(active(s)).toBe(false)
			t.expect(leaves()).toBeNil()
		end)

		t.it("not while a defeated fighter flies back: they have the full time from their arrival on", function()
			local s = setup()
			local p = s.fighter(40, 0)
			s.wake("crystal", true)
			calm(s)
			s.aim(p)
			s.run(1)
			s.defeat(p)
			s.run(20)
			s.spawn(p, V.new(0, 504, 0))
			s.run(1)
			local told = nil
			for _, one in s.toAll do
				if one.name == "BossState" and one.args[1].planetId == "crystal" then
					told = one.args[1]
				end
			end
			t.expect(told.leavesAt > s.w.now + 28).toBe(true)
			s.run(24)
			t.expect(active(s)).toBe(true)
			s.run(10)
			t.expect(active(s)).toBe(false)
		end)

		t.it("after three minutes without any damage, whoever stands there", function()
			local s = setup()
			local p = s.fighter(40, 0)
			s.wake("crystal", true)
			calm(s)
			s.run(100)
			s.aim(p)
			s.run(170)
			t.expect(active(s)).toBe(true)
			s.run(12)
			t.expect(active(s)).toBe(false)
		end)
	end)

	t.describe("A client that says it is elsewhere", function()
		t.it("is hurt and followed where the server takes it to be", function()
			local s = setup()
			local p = s.fighter(30, 0)
			s.wake()
			s.run(5 + 3 + 0.9)
			t.expect(s.boss.crystal.attackIndex).toBe(1) -- the ground slam, about to land
			local there = s.at(p)
			s.run(0.6, function()
				s.moveTo(p, there + V.new(0, 0, 5000))
			end)
			t.expect(s.humanoid(p).Health).toBe(70)
		end)
		t.it("meditates there too, not in the Aura Zone", function()
			local s = setup()
			local p = s.fighter(40, 0)
			local there, zone = s.at(p), Layout.station.auraZone.center
			s.moveTo(p, V.new(zone.x, there.Y, zone.z))
			t.expect(s.handlers.Meditate(p, true)).toBe(true)
			local state = s.siblings.Meditation.inside.states[p]
			t.expect({ state.inside, state.origin }).toEqual({ false, there } :: any)
		end)
	end)

	t.describe("The fight zone", function()
		t.it("is entered within 80 studs and left beyond 90", function()
			local s = setup()
			local p = s.fighter(81, 0)
			s.wake("crystal", true)
			calm(s)
			t.expect(s.Fights.planetOf(p)).toBeNil()
			s.put(p, 79, 3, 0)
			s.run(0.3)
			t.expect(s.Fights.planetOf(p)).toBe("crystal")
			s.put(p, 89, 3, 0)
			s.run(0.3)
			t.expect(s.Fights.planetOf(p)).toBe("crystal")
			s.put(p, 91, 3, 0)
			s.run(0.3)
			t.expect(s.Fights.planetOf(p)).toBeNil()
			t.expect(s.humanoid(p).WalkSpeed).toBe(16)
			s.put(p, 0, 101, 40)
			s.run(0.3)
			t.expect(s.Fights.planetOf(p)).toBeNil()
		end)

		t.it("does not reach through the island", function()
			local s = setup()
			local p = s.fighter(20, 0)
			s.put(p, 20, -200, 0)
			s.wake()
			s.run(5 + 5) -- past the first slam
			t.expect(s.boss.crystal.state).toBe("active")
			t.expect(s.Fights.planetOf(p)).toBeNil()
			t.expect(s.humanoid(p).Health).toBe(100)
			calm(s)
			s.put(p, 20, 3, 0)
			s.run(0.3)
			t.expect(s.Fights.planetOf(p)).toBe("crystal")
			s.put(p, 20, -41, 0)
			s.run(0.3)
			t.expect(s.Fights.planetOf(p)).toBeNil()
		end)

		t.it("leaves alone who is held for a trip, however high", function()
			local s = setup()
			local p = s.fighter(120, 0)
			s.wake("crystal", true)
			calm(s)
			s.put(p, 0, 60, 40)
			s.run(3)
			t.expect(s.Fights.planetOf(p)).toBe("crystal")
			s.loading = 3
			local target = CRYSTAL + V.new(600, 100, 0)
			s.w.spawn(s.Travel.go, p, CF.new(target))
			s.run(2.5) -- 5.5 s in the fight
			t.expect(s.Travel.isMoving(p)).toBe(true)
			t.expect(s.Fights.planetOf(p)).toBe("crystal")
			t.expect(s.at(p)).toBe(CRYSTAL + V.new(0, 60, 40))
			s.run(1)
			t.expect(s.at(p)).toBe(target)
			t.expect(s.Fights.planetOf(p)).toBeNil()
		end)

		t.it("brings down who is still up in the air after 4 s", function()
			local s = setup()
			local p = s.fighter(120, 0)
			s.wake("crystal", true)
			calm(s)
			s.put(p, 78, 90, 0)
			s.run(3.9)
			t.expect(s.at(p).Y).toBe(CRYSTAL.Y + 90)
			s.run(0.5)
			t.expect(s.at(p)).toBe(CRYSTAL + V.new(62, 5, 0))
			s.put(p, 0, 39, 30) -- a jump or a rock is no flight
			s.run(1)
			t.expect(s.at(p)).toBe(CRYSTAL + V.new(0, 39, 30))
			s.put(p, 0, 60, 0) -- right above the middle
			s.run(0.3)
			t.expect(s.at(p)).toBe(CRYSTAL + V.new(0, 5, 0))
		end)

		t.it("needs a worn wing and ends with the last one", function()
			local s = setup()
			local p = s.fighter(40, 0)
			local profile = s.profiles[p]
			profile.equippedWing = nil
			s.wake("crystal", true)
			calm(s)
			t.expect(s.Fights.planetOf(p)).toBeNil()
			profile.equippedWing = profile.wings[1].id
			s.run(0.3)
			t.expect(s.Fights.planetOf(p)).toBe("crystal")
			profile.wings, profile.equippedWing = {}, nil
			s.w.Data.changed(p)
			t.expect(s.Fights.planetOf(p)).toBeNil()
			t.expect(s.shown(p).GunWing).toBeNil()
		end)

		t.it("ends with a defeat, and the next body starts anew", function()
			local s = setup()
			local p = s.fighter(40, 0)
			s.wake("crystal", true)
			calm(s)
			local old = p.Character
			s.defeat(p)
			s.run(0.3)
			t.expect(s.Fights.planetOf(p)).toBeNil()
			t.expect(old.attributes.Fighting).toBeNil()
			-- a new body in one step, without a defeat seen in between
			s.spawn(p, V.new(0, 504, 0))
			s.run(0.3)
			s.put(p, 40, 3, 0)
			s.run(0.3)
			t.expect(s.shown(p).Fighting).toBe("crystal")
			local second = p.Character
			s.spawn(p, CRYSTAL + V.new(40, 3, 0))
			s.run(0.6) -- Flight takes it to the planet's pad
			s.put(p, 40, 3, 0)
			s.run(0.3)
			t.expect(second.attributes.Fighting).toBeNil()
			t.expect(second:FindFirstChildOfClass("Humanoid").WalkSpeed).toBe(16)
			t.expect(s.shown(p).Fighting).toBe("crystal")
			t.expect(s.humanoid(p).WalkSpeed).toBe(26)
		end)

		t.it("is known of a defeated body also when it has been let go of already, and of that body only", function()
			local s = setup()
			local p = s.fighter(40, 0)
			s.wake("crystal", true)
			calm(s)
			t.expect(s.Fights.defeatedIn(p)).toBe("crystal")
			s.humanoid(p).Health = 0
			s.run(0.3)
			t.expect(s.Fights.planetOf(p)).toBeNil()
			t.expect(s.Fights.defeatedIn(p)).toBe("crystal")
			s.spawn(p, V.new(0, 504, 0))
			t.expect(s.Fights.defeatedIn(p)).toBeNil()
		end)

		t.it("ends when the guardian vanishes and when the player leaves the game", function()
			local s = setup()
			local p, q = s.fighter(40, 0), s.fighter(0, 40)
			s.wake("crystal", true)
			calm(s)
			s.aim(q)
			t.expect(#s.Boss.inside.projectiles).toBe(1)
			s.w.leave(q)
			t.expect(s.Fights.planetOf(q)).toBeNil()
			t.expect(#s.Boss.inside.projectiles).toBe(0)
			t.expect(s.Boss.inside.nextShot[q]).toBeNil()
			s.put(p, 500, 3, 0)
			s.run(0.3)
			s.boss.crystal.lastNear = -math.huge
			s.run(0.1)
			t.expect(s.boss.crystal.state).toBe("cooldown")
			s.put(p, 40, 3, 0)
			s.run(0.3)
			t.expect(s.Fights.planetOf(p)).toBeNil()
		end)

		t.it("keeps two guardians apart", function()
			local s = setup()
			local p, q = s.fighter(40, 0), s.fighter(0, 40)
			s.put(q, 0, 3, 40, "volcanic")
			s.Boss.awaken("volcanic")
			s.wake("crystal", true)
			calm(s, "volcanic")
			calm(s)
			t.expect(s.Fights.planetOf(p)).toBe("crystal")
			t.expect(s.Fights.planetOf(q)).toBe("volcanic")
			s.aim(p)
			s.aim(q, "volcanic")
			s.run(1)
			t.expect(s.told(p, "BlastHit")[1].planetId).toBe("crystal")
			t.expect(s.told(q, "BlastHit")[1].planetId).toBe("volcanic")
			t.expect(s.boss.crystal.damage[q.UserId]).toBeNil()
			t.expect(s.boss.volcanic.damage[p.UserId]).toBeNil()
		end)
	end)

	t.describe("Coming into the fight", function()
		t.it("waits for the end of a trip that began inside the zone or ends there", function()
			local s = setup()
			local p, q = s.fighter(40, 0), s.fighter(200, 0)
			s.loading = 2
			s.wake("crystal", true)
			calm(s)
			s.w.spawn(s.Travel.go, q, CF.new(CRYSTAL + V.new(0, 3, 40)))
			s.run(1)
			t.expect(s.Fights.planetOf(p)).toBe("crystal")
			t.expect(s.Fights.planetOf(q)).toBeNil()
			s.run(1.5)
			t.expect(s.Fights.planetOf(q)).toBe("crystal")
			-- held inside the zone, on the way out of it
			local r = s.fighter(200, 0)
			s.put(r, 30, 3, 30)
			s.w.spawn(s.Travel.go, r, CF.new(CRYSTAL + V.new(600, 100, 0)))
			s.run(1)
			t.expect(s.Travel.isMoving(r)).toBe(true)
			t.expect(s.Fights.planetOf(r)).toBeNil()
			t.expect(s.humanoid(r).WalkSpeed).toBe(16)
			s.run(1.5)
			t.expect(s.Fights.planetOf(r)).toBeNil()
		end)

		t.it("ends meditation, its pose and its pay, and lets nobody begin again", function()
			local s = setup()
			local p = s.fighter(40, 0)
			s.workspace.Raycast = function() -- floor under everybody
				return {}
			end
			t.expect(s.handlers.Meditate(p, true)).toBe(true)
			t.expect(s.shown(p).Meditating).toBe(true)
			s.wake("crystal", true)
			calm(s)
			t.expect(s.Fights.planetOf(p)).toBe("crystal")
			t.expect(s.shown(p).Meditating).toBeNil()
			t.expect({ s.handlers.Meditate(p, true) }).toEqual({ false, "fight" })
			t.expect(s.shown(p).Meditating).toBeNil()
			local coins = s.profiles[p].coins
			s.w.advance(120)
			t.expect(s.profiles[p].coins).toBe(coins)
			-- after the fight it is allowed again, on the ground and not too soon after the last try
			s.put(p, 200, 3, 0)
			s.run(0.3)
			local floor = s.workspace.Raycast
			s.workspace.Raycast = function() end
			t.expect({ s.handlers.Meditate(p, true) }).toEqual({ false, "floor" })
			t.expect({ s.handlers.Meditate(p, true) }).toEqual({ false, "soon" })
			s.w.advance(2)
			s.workspace.Raycast = floor
			t.expect(s.handlers.Meditate(p, true)).toBe(true)
		end)
	end)

	t.describe("Changing the weapon", function()
		local function armed()
			local s = setup()
			local p = s.fighter(40, 0, { "starter", "void", "crystal_wings" })
			s.wake("crystal", true)
			calm(s)
			return s, p
		end
		local function select(s, p, slot)
			s.handlers.SelectGun(p, slot)
		end

		t.it("takes 0.45 s without shooting", function()
			local s, p = armed()
			t.expect(s.Fights.wingOf(p).wingType).toBe("starter")
			select(s, p, 2)
			t.expect({ s.shown(p).GunSlot, s.shown(p).GunWing }).toEqual({ 2, "void" })
			t.expect(s.Fights.wingOf(p)).toBeNil()
			s.w.advance(0.39)
			s.aim(p)
			t.expect(#s.Boss.inside.projectiles).toBe(0)
			s.w.advance(0.07)
			t.expect(s.Fights.wingOf(p).wingType).toBe("void")
			s.aim(p)
			t.expect(#s.Boss.inside.projectiles).toBe(1)
		end)

		t.it("does not begin again for the slot that is already coming", function()
			local s, p = armed()
			select(s, p, 2)
			s.w.advance(0.3)
			select(s, p, 2)
			s.w.advance(0.16)
			t.expect(s.Fights.wingOf(p).wingType).toBe("void")
		end)

		t.it("begins once more for yet another slot", function()
			local s, p = armed()
			select(s, p, 2)
			s.w.advance(0.3)
			select(s, p, 3)
			s.w.advance(0.44)
			t.expect(s.Fights.wingOf(p)).toBeNil()
			s.w.advance(0.02)
			t.expect(s.Fights.wingOf(p).wingType).toBe("crystal_wings")
		end)

		t.it("ends at the last slot asked for, however fast the wheel turned", function()
			local s, p = armed()
			select(s, p, 2)
			select(s, p, 3)
			t.expect(s.shown(p).GunSlot).toBe(2)
			s.run(0.3)
			t.expect(s.shown(p).GunSlot).toBe(3)
		end)

		t.it("looks through the wings only as often as it lets a change through", function()
			local s, p = armed()
			local looked, original = 0, Rules.gunSlots
			Rules.gunSlots = function(profile)
				looked += 1
				return original(profile)
			end
			local fine, err = pcall(function()
				for _ = 1, 500 do
					select(s, p, 2)
					select(s, p, 3)
				end
				t.expect(looked <= 2).toBe(true) -- the first call: does the slot exist, and what is in it
			end)
			Rules.gunSlots = original
			if not fine then
				error(err, 0)
			end
			s.run(0.3)
			t.expect(s.shown(p).GunSlot).toBe(3)
		end)

		t.it("forgets a slot asked for too soon that does not exist", function()
			local s = setup()
			local p = s.fighter(40, 0, { "starter", "void" })
			s.wake("crystal", true)
			calm(s)
			select(s, p, 2)
			select(s, p, 3)
			s.run(1)
			t.expect(s.shown(p).GunSlot).toBe(2)
			t.expect(s.Fights.wingOf(p).wingType).toBe("void")
		end)

		t.it("ends a running burst", function()
			local s = setup()
			local p = s.fighter(40, 0, { "pathfinder", "void" })
			s.wake("crystal", true)
			calm(s)
			local list = s.Boss.inside.projectiles
			s.aim(p)
			s.w.advance(0.1)
			t.expect(#list).toBe(2)
			select(s, p, 2)
			s.w.advance(1)
			t.expect(#list).toBe(2)
		end)

		t.it("ignores nonsense and slots that do not exist", function()
			local s, p = armed()
			for _, slot in { 0, 4, 1.5, NAN, "2", {}, true } do
				select(s, p, slot)
			end
			select(s, p, nil)
			t.expect(s.shown(p).GunSlot).toBe(1)
			t.expect(s.Fights.wingOf(p).wingType).toBe("starter")
			table.remove(s.profiles[p].wings, 3)
			s.w.Data.changed(p)
			select(s, p, 3)
			t.expect(s.shown(p).GunSlot).toBe(1)
			local idle = s.fighter(200, 0)
			select(s, idle, 2)
			t.expect(s.shown(idle).GunSlot).toBeNil()
		end)

		t.it("happens by itself when the wing in the hands is traded away", function()
			local s, p = armed()
			select(s, p, 2)
			s.w.advance(1)
			t.expect(s.Fights.wingOf(p).wingType).toBe("void")
			table.remove(s.profiles[p].wings, 2)
			t.expect(s.Fights.wingOf(p)).toBeNil()
			s.w.Data.changed(p)
			t.expect({ s.shown(p).GunSlot, s.shown(p).GunWing }).toEqual({ 2, "crystal_wings" })
			t.expect(s.Fights.wingOf(p)).toBeNil()
			s.w.advance(0.46)
			t.expect(s.Fights.wingOf(p).wingType).toBe("crystal_wings")
			s.profiles[p].coins += 1 -- any other change costs no pause
			s.w.Data.changed(p)
			t.expect(s.Fights.wingOf(p).wingType).toBe("crystal_wings")
		end)

		t.it("never happens because of a stronger new wing", function()
			local s, p = armed()
			local profile = s.profiles[p]
			select(s, p, 2)
			s.w.advance(1)
			t.expect({ s.shown(p).GunWing, s.shown(p).GunWingId }).toEqual({ "void", "w2" })
			-- of the same gun and of one more type, both stronger than what is held
			table.insert(profile.wings, { id = "w4", wingType = "galaxy", mutation = "celestial", stars = 5 })
			table.insert(profile.wings, { id = "w5", wingType = "phoenix", mutation = "celestial", stars = 5 })
			s.w.Data.changed(p)
			t.expect({ s.shown(p).GunSlot, s.shown(p).GunWing }).toEqual({ 2, "void" })
			t.expect(s.Fights.wingOf(p).id).toBe("w2") -- and no pause
			-- the slots the player sees are those the server gives: with the held wing in its place
			local seen = Rules.gunSlots(profile, { slot = 2, id = "w2" })
			select(s, p, 3)
			t.expect(s.shown(p).GunWingId).toBe(seen[3].id)
		end)

		t.it("keeps the wing held when one before it is sold", function()
			local s, p = armed()
			select(s, p, 3)
			s.w.advance(1)
			local id = s.shown(p).GunWingId
			local wings = s.profiles[p].wings
			for i = #wings, 2, -1 do
				if wings[i].id ~= id then
					table.remove(wings, i)
				end
			end
			s.w.Data.changed(p)
			t.expect({ s.shown(p).GunSlot, s.shown(p).GunWingId }).toEqual({ 2, id })
			t.expect(s.Fights.wingOf(p).id).toBe(id)
		end)

		t.it("follows the player's own choice, also of another worn wing", function()
			local s, p = armed()
			local profile = s.profiles[p]
			table.insert(profile.wings, { id = "w4", wingType = "fire", mutation = "normal", stars = 0 })
			s.w.Data.changed(p)
			profile.equippedWing = "w4"
			s.w.Data.changed(p)
			t.expect({ s.shown(p).GunSlot, s.shown(p).GunWingId }).toEqual({ 1, "w4" })
		end)

		t.it("does not follow from a choice for the slot that is not held", function()
			local s, p = armed()
			local profile = s.profiles[p]
			local function choose(slot, id)
				s.w.advance(0.3) -- limited to 5 a second
				t.expect(s.handlers.SetGunSlot(p, slot, id)).toBe(true)
			end
			local function held()
				return { s.shown(p).GunSlot, s.shown(p).GunWingId }
			end
			select(s, p, 2)
			s.w.advance(1)
			t.expect(held()).toEqual({ 2, "w2" })
			-- stronger ones, which would fill slot 2 if it were free
			table.insert(profile.wings, { id = "w4", wingType = "galaxy", mutation = "celestial", stars = 5 })
			table.insert(profile.wings, { id = "w5", wingType = "phoenix", mutation = "celestial", stars = 5 })
			s.w.Data.changed(p)
			for _, id in { "w3", "w5", "w4" } do -- the later ones in the place of a choice made before
				choose(3, id)
				t.expect(held()).toEqual({ 2, "w2" })
				t.expect(s.Fights.wingOf(p).id).toBe("w2") -- no pause
				t.expect(profile.gunSlots).toEqual({ ["3"] = id })
			end
			choose(3, nil)
			t.expect(held()).toEqual({ 2, "w2" })
			-- the held wing itself for the other slot, and a choice for the held slot
			choose(3, "w2")
			t.expect(s.shown(p).GunSlot).toBe(2)
			t.expect(s.shown(p).GunWingId ~= "w2").toBe(true)
			choose(2, "w3")
			t.expect(held()).toEqual({ 2, "w3" })
		end)

		t.it("shows new stars and a new mutation at once", function()
			local s, p = armed()
			local wing = s.profiles[p].wings[1]
			wing.stars, wing.mutation = 2, "shiny"
			s.w.Data.changed(p)
			t.expect({ s.shown(p).GunStars, s.shown(p).GunMutation }).toEqual({ 2, "shiny" })
			t.expect(s.Fights.wingOf(p)).toBe(wing)
		end)

		t.it("never gives more damage a second than staying, in any order", function()
			-- one wing of every gun would need six slots, so three at a time
			local sets = { { "starter", "void", "crystal_wings" }, { "mechanical", "fire", "pathfinder" }, { "void", "pathfinder", "fire" } }
			local orders = {
				{ 1 }, { 2 }, { 3 }, { 1, 2 }, { 2, 3 }, { 1, 3 }, { 1, 2, 3 }, { 3, 2, 1 }, { 2, 3, 3 }, { 1, 1, 2, 3, 3 },
			}
			for _, wings in sets do
				for _, order in orders do
					local s = setup()
					local p = s.fighter(40, 0, wings)
					s.wake("crystal", true)
					calm(s)
					s.boss.crystal.state = "warning" -- the shots are counted as they leave
					s.boss.crystal.warningEnd = math.huge
					local list = s.Boss.inside.projectiles
					local power = {}
					for _, wing in s.profiles[p].wings do
						power[wing.wingType] = Rules.gunDamage(s.profiles[p], wing)
					end
					table.clear(list)
					local shares, turn, began = 0, 1, s.w.now
					-- holds the trigger every frame and changes the slot right after each shot
					s.run(20, function()
						s.handlers.Blast(p, CRYSTAL)
						if #list > 0 then
							for _, bolt in list do
								shares += bolt.damage / power[s.shown(p).GunWing]
							end
							local whole = #list > 1 or GunRules.gunOf(s.shown(p).GunWing) ~= "carbine"
							table.clear(list)
							-- a burst's later bolts still count for the carbine: change only after it
							if not whole then
								local gun = GunRules.guns.carbine
								shares += gun.damage * (gun.burst - 1)
								for _ = 1, 12 do
									s.w.advance(FRAME)
								end
								table.clear(list)
							end
							turn = turn % #order + 1
							s.handlers.SelectGun(p, order[turn])
						end
					end)
					local seconds = s.w.now - began
					t.expect(shares > 0).toBe(true)
					t.expect(shares <= (seconds + 0.15) / 0.35 * 1.01 + 3.143).toBe(true)
				end
			end
		end)

		t.it("is no way around the time of a slow shot", function()
			local s, p = armed()
			select(s, p, 2)
			s.w.advance(0.5)
			local list = s.Boss.inside.projectiles
			s.aim(p) -- the launcher: 1.1 s
			select(s, p, 3)
			s.w.advance(0.5)
			s.aim(p)
			t.expect(#list).toBe(1)
			-- nor is leaving the fight
			s.put(p, 200, 3, 0)
			s.w.advance(0.21)
			t.expect(s.Fights.planetOf(p)).toBeNil()
			s.put(p, 40, 3, 0)
			s.w.advance(0.21)
			t.expect(s.Fights.wingOf(p) ~= nil).toBe(true)
			s.aim(p) -- 0.92 s after the shot
			t.expect(#list).toBe(1)
			s.w.advance(0.05)
			s.aim(p)
			t.expect(#list).toBe(2)
		end)
	end)

	t.describe("The shots", function()
		local function with(wing, x, health)
			local s = setup({ health = health })
			local p = s.fighter(x or 50, 0, { wing })
			s.wake("crystal", true)
			calm(s)
			return s, p, s.Boss.inside.projectiles
		end

		t.it("do the damage of their gun", function()
			for _, wing in { "starter", "mechanical", "fire", "crystal_wings", "void", "pathfinder" } do
				local s, p = with(wing, 45)
				local gun = GunRules.guns[GunRules.gunOf(wing)]
				s.aim(p)
				s.run(1.5)
				local damage, count = s.hitSum(p)
				t.expect(count).toBe(gun.pellets * gun.burst)
				local wanted = Rules.blastDamage(s.profiles[p]) * gun.damage * count
				t.expect(damage).toBeCloseTo(wanted, 1e-6)
				t.expect(s.boss.crystal.damage[p.UserId]).toBeCloseTo(wanted, 1e-6)
			end
		end)

		-- 6 to 20 studs from the middle, as next to the golem: inside the ball round its middle, whose
		-- radius is half its height
		local function close(x, target, wing)
			local s = setup()
			local p = s.fighter(x, 0, { wing or "starter" })
			s.wake("crystal", true)
			calm(s)
			s.put(p, x, 3, 0)
			s.handlers.Blast(p, CRYSTAL + target)
			s.run(1.2)
			return (select(2, s.hitSum(p)))
		end

		t.it("miss the guardian right beside them when they go another way", function()
			for _, x in { 6, 12, 18 } do
				for name, target in {
					away = V.new(x + 100, 3, 0),
					["away and up"] = V.new(x + 60, 30, 0),
					sideways = V.new(x, 3, 100),
					["the floor behind"] = V.new(x + 6, 0, 0),
				} do
					for _, wing in { "starter", "void" } do
						t.expect({ x, name, wing, close(x, target, wing) }).toEqual({ x, name, wing, 0 })
					end
				end
			end
		end)

		t.it("hit it from close by at the feet, steeply upward and from right under its middle", function()
			for name, case in {
				middle = { 12, V.new(0, 21, 0) },
				feet = { 12, V.new(3, 0, 0) },
				["feet beside"] = { 12, V.new(5, 0, 4) },
				["steep up"] = { 6, V.new(5, 40, 0) },
				["straight up"] = { 6, V.new(6, 40, 0) },
				["up at the chest over them"] = { 6, V.new(8, 25, 0) },
				["under it, straight up"] = { 0, V.new(0, 40, 0) },
				["under it, at the leg"] = { 0, V.new(4, 5, 0) },
			} do
				t.expect({ name, close(case[1], case[2]) }).toEqual({ name, 1 })
			end
		end)

		t.it("keep the rhythm of their gun however often they are asked for", function()
			local s, p, list = with("mechanical")
			local shots = 0
			s.rays = 0
			s.run(3, function()
				s.aim(p)
				shots += #list
				table.clear(list)
			end)
			t.expect(shots >= 30 and shots <= 33).toBe(true)
			t.expect(s.rays).toBe(shots) -- refused ones cost no raycast
		end)

		t.it("of an honest gatling are never lost to uneven delays", function()
			local s, p, list = with("mechanical")
			local seed = 7
			local function random()
				seed = seed * 16807 % 2147483647
				return seed / 2147483647
			end
			local due, arrived, inbox, sent, flown = nil, 0, {}, 0, 0
			s.run(30, function()
				local now = s.w.now
				-- the client: holds the trigger and keeps the rhythm itself
				local may
				may, due = GunRules.mayFire(due, "gatling", now, 0)
				if may then
					sent += 1
					arrived = math.max(arrived, now + 0.05 + random() * 0.1) -- in order, up to 0.1 s apart
					table.insert(inbox, arrived)
				end
				while inbox[1] and inbox[1] <= now do
					table.remove(inbox, 1)
					s.aim(p)
				end
				flown += #list
				table.clear(list)
			end)
			t.expect(sent > 250).toBe(true)
			t.expect(flown).toBe(sent - #inbox)
		end)

		t.it("end at a wall and at the gun's range", function()
			local s, p, list = with("fire")
			s.wall = 10
			s.aim(p)
			t.expect(#list).toBe(5)
			for _, bolt in list do
				t.expect(bolt.range).toBeCloseTo(10, 1e-3)
			end
			s.run(1)
			t.expect(#list).toBe(0)
			t.expect(s.hitSum(p)).toBe(0)
			s.wall = nil
			s.aim(p)
			t.expect(list[1].range).toBe(140)
		end)

		t.it("pass through the unseen part of a mineral, but not through its shape", function()
			local s, p, list = with("fire")
			local from = s.at(p)
			local unseen = { Transparency = 1, GetAttribute = function(_, name)
				return if name == "MineralId" then "quartz" else nil
			end }
			local shape = { Transparency = 0, GetAttribute = function() end }
			-- two shells round the shooter: the unseen part 6 studs away, its shape 10
			s.workspace.Raycast = function(_, origin, reach)
				for _, one in { { 6, unseen }, { 10, shape } } do
					local gone = (origin - from).Magnitude
					if gone < one[1] and gone + reach.Magnitude >= one[1] then
						return { Position = from + reach.Unit * one[1], Instance = one[2] }
					end
				end
				return nil
			end
			s.aim(p)
			t.expect(#list).toBe(5)
			for _, bolt in list do
				t.expect(bolt.range).toBeCloseTo(10, 1e-3)
			end
		end)

		t.it("of a burst start where the shooter is by then, in the direction of the first", function()
			local s, p, list = with("pathfinder")
			local start = s.at(p)
			s.handlers.Blast(p, start + V.new(0, 0, 100))
			s.moveTo(p, start + V.new(2, 0, 0))
			s.w.advance(0.1)
			t.expect(#list).toBe(2)
			t.expect(list[2].pos).toBe(start + V.new(2, 0, 0))
			t.expect(list[2].direction).toBe(V.new(0, 0, 1))
			s.w.advance(0.1)
			t.expect(#list).toBe(3)
			t.expect(#s.told(p, "BlastFx")).toBe(0)
		end)

		t.it("of a burst stop with the fight and with a defeat", function()
			for _, stop in {
				function(s, p)
					s.defeat(p)
				end,
				function(s, p)
					s.profiles[p].wings, s.profiles[p].equippedWing = {}, nil
					s.w.Data.changed(p)
				end,
				function(s, p)
					p.Character = nil
				end,
			} do
				local s, p, list = with("pathfinder")
				s.aim(p)
				stop(s, p)
				s.w.advance(0.5)
				t.expect(#list).toBe(1)
			end
		end)

		t.it("are reported to the shooter at most 10 times a second, added up", function()
			local s, p = with("mechanical", 30)
			local before = #s.told(p, "BlastHit")
			for _ = 1, 40 do
				table.insert(s.Boss.inside.projectiles, {
					player = p, planetId = "crystal", origin = s.boss.crystal.pos, pos = s.boss.crystal.pos, direction = V.new(0, 0, 1),
					speed = 1, range = 100, hitRadius = 0, traveled = 0, damage = 1,
				})
				s.run(FRAME)
			end
			s.run(0.2)
			local told = #s.told(p, "BlastHit") - before
			t.expect(told >= 5 and told <= 8).toBe(true)
			local damage, count = s.hitSum(p)
			t.expect(damage).toBe(40)
			t.expect(count).toBe(40)
			local hit = s.told(p, "BlastHit")[1]
			t.expect(hit.position ~= nil and hit.planetId == "crystal").toBe(true)
		end)

		t.it("that cannot be reported are dropped, and the others' reports go on", function()
			local s = setup()
			local p, q = s.fighter(40, 0), s.fighter(0, 40)
			s.wake("crystal", true)
			calm(s)
			s.Boss.inside.hits[p] = { damage = 5, count = 1, sentAt = -math.huge, planetId = "gone", position = CRYSTAL }
			s.Boss.inside.hits[q] = { damage = 7, count = 1, sentAt = -math.huge, planetId = "crystal", position = CRYSTAL }
			s.run(0.5)
			t.expect({ s.hitSum(p) }).toEqual({ 5, 1 })
			t.expect({ s.hitSum(q) }).toEqual({ 7, 1 })
		end)

		t.it("are told to the others near, once a shot, without the shooter", function()
			local s, p = with("pathfinder")
			local q = s.fighter(0, 50)
			s.run(0.3)
			s.aim(p)
			s.run(0.5)
			t.expect(#s.told(q, "BlastFx")).toBe(1)
			t.expect(s.told(q, "BlastFx")[1].gun).toBe("carbine")
			t.expect(#s.told(p, "BlastFx")).toBe(0)
		end)

		t.it("do not leave the hands of somebody outside, nor go to nonsense targets", function()
			local s, p, list = with("starter")
			local out = s.fighter(95, 0)
			s.run(0.3)
			s.aim(out)
			for _, target in { V.new(NAN, 0, 0), V.new(math.huge, 0, 0), s.at(p), 5, "x" } do
				s.handlers.Blast(p, target)
			end
			s.handlers.Blast(p, nil)
			t.expect(#list).toBe(0)
			t.expect(s.Boss.inside.nextShot[p]).toBeNil() -- and cost no time
		end)
	end)

	t.describe("The dodge roll", function()
		local AHEAD = V.new(0, 0, -1)

		t.it("saves from a slam that lands in its middle, and from nothing before or after", function()
			for _, case in { { 0.2, 100 }, { 0.01, 70 }, { 0.45, 70 } } do -- seconds before it lands, health left
				local s = setup()
				local p, q = s.fighter(30, 0), s.fighter(0, 30)
				s.wake("crystal", true)
				t.expect(s.shown(p).RollCharges).toBe(2)
				while #s.boss.crystal.pending == 0 do
					s.run(FRAME)
				end
				s.run(s.boss.crystal.pending[1].landsAt - s.w.now - case[1])
				s.handlers.Roll(p, AHEAD)
				t.expect(s.shown(p).RollCharges).toBe(1)
				s.run(1)
				t.expect(s.humanoid(p).Health).toBe(case[2])
				t.expect(s.humanoid(q).Health).toBe(70)
			end
		end)

		t.it("lets nobody shoot during it and 0.1 s after", function()
			local s = setup()
			local p = s.fighter(50, 0, { "mechanical" })
			s.wake("crystal", true)
			calm(s)
			local list = s.Boss.inside.projectiles
			s.handlers.Roll(p, AHEAD)
			local due = s.Boss.inside.nextShot[p]
			local began, first = s.w.now, nil
			s.run(1, function()
				s.aim(p)
				if #list > 0 and not first then
					first = s.w.now - began
				end
				if not first then
					t.expect(s.Boss.inside.nextShot[p]).toBe(due) -- a refused shot costs no time
				end
			end)
			t.expect(first >= 0.55 - 1e-6 and first <= 0.6).toBe(true) -- 0.05 s early is forgiven
			t.expect(#s.told(p, "BlastHit") > 0).toBe(true)
		end)

		t.it("ends a burst", function()
			local s = setup()
			local p = s.fighter(50, 0, { "pathfinder" })
			s.wake("crystal", true)
			calm(s)
			s.aim(p)
			s.handlers.Roll(p, AHEAD)
			s.w.advance(0.3)
			t.expect(#s.Boss.inside.projectiles).toBe(1)
		end)

		t.it("needs the fight, and walking out and in does not fill the store", function()
			local s = setup()
			local p = s.fighter(50, 0)
			s.handlers.Roll(p, AHEAD)
			t.expect(s.shown(p).RollAt).toBeNil()
			s.wake("crystal", true)
			calm(s)
			s.handlers.Roll(p, AHEAD)
			s.run(0.7)
			s.handlers.Roll(p, AHEAD)
			t.expect(s.shown(p).RollCharges).toBe(0)
			s.put(p, 95, 3, 0)
			s.run(0.3)
			t.expect({ s.shown(p).RollCharges, s.shown(p).RollAt }).toEqual({})
			s.put(p, 50, 3, 0)
			s.run(0.3)
			t.expect(s.shown(p).RollCharges).toBe(0)
			s.run(7)
			t.expect(s.shown(p).RollCharges).toBe(2)
			t.expect(#s.w.errors).toBe(0)
		end)
	end)

	t.describe("GunsTold", function()
		t.it("saves that the line of the first fight was shown", function()
			local s = setup()
			local p = s.fighter(40, 0, { "starter" })
			t.expect(s.profiles[p].gunsTold).toBeNil()
			s.handlers.GunsTold(p)
			s.handlers.GunsTold(p)
			t.expect(s.profiles[p].gunsTold).toBe(true)
			s.profiles[p] = nil
			s.handlers.GunsTold(p)
			t.expect(#s.w.errors).toBe(0)
		end)
	end)

	t.describe("SetGunSlot", function()
		t.it("saves a choice, changes the weapon held there and answers why not", function()
			local s = setup()
			local p = s.fighter(40, 0, { "starter", "void", "crystal_wings", "fire" })
			s.wake("crystal", true)
			calm(s)
			local function set(...)
				s.w.advance(0.3) -- limited to 5 a second
				return s.handlers.SetGunSlot(p, ...)
			end
			s.handlers.SelectGun(p, 2)
			s.w.advance(0.5)
			t.expect(set(2, "w4")).toBe(true)
			t.expect(s.profiles[p].gunSlots["2"]).toBe("w4")
			t.expect(s.shown(p).GunWing).toBe("fire")
			t.expect(select(2, s.handlers.SetGunSlot(p, 2, "w3"))).toBe("cooldown")
			t.expect(select(2, set(1, "w3"))).toBe("bad_slot")
			t.expect(select(2, set(NAN, "w3"))).toBe("bad_slot")
			t.expect(select(2, set(2, "w9"))).toBe("not_owned")
			t.expect(select(2, set(2, "w1"))).toBe("equipped")
			t.expect(select(2, set(2, {}))).toBe("bad_request")
			t.expect(set(2, nil)).toBe(true)
			t.expect(s.profiles[p].gunSlots["2"]).toBeNil()
			s.profiles[p] = nil
			t.expect(select(2, set(2, "w4"))).toBe("no_profile")
		end)
	end)

	t.describe("What players hear of a guardian", function()
		local WAKES, ELSEWHERE = "The Crystal Golem is waking up!", "The Crystal Golem is waking up on the Crystal Planet"
		local function start()
			local s = setup({ health = 0.05 })
			local fighter, watcher = s.fighter(40, 0), s.fighter(10, 60)
			s.profiles[watcher].unlocked.crystal = nil -- on the planet, not in the fight
			local away = s.fighter(0, 0, nil, Space.profile({ "crystal", "volcanic" }, true))
			s.put(away, 0, 3, 100, "volcanic")
			return s, fighter, watcher, away
		end
		t.it("its end goes to those on its planet and to those who hit it, but not to who is paid, its awakening to all", function()
			local s, fighter, watcher, away = start()
			local gone = s.fighter(0, 60) -- hits it and flies off
			s.wake("crystal", true)
			calm(s)
			t.expect(s.told(fighter, "Notify")).toEqual({ WAKES })
			t.expect(s.told(watcher, "Notify")).toEqual({ WAKES })
			t.expect(s.told(away, "Notify")).toEqual({ ELSEWHERE })
			local boss = s.boss.crystal
			boss.damage[gone.UserId] = 1
			s.put(gone, 0, 3, 100, "volcanic")
			local ascended = s.fighter(10, 60) -- hit it too, but the planet is locked by now
			boss.damage[ascended.UserId] = 1
			s.profiles[ascended].unlocked.crystal = nil
			s.put(ascended, 0, 3, 100, "volcanic")
			for _ = 1, 400 do
				if boss.state ~= "active" then
					break
				end
				s.aim(fighter)
				s.run(0.1)
			end
			t.expect(boss.state).toBe("cooldown")
			local dead = "The Crystal Golem has been defeated!"
			for _, case in { { fighter, true }, { gone, true }, { watcher, false }, { ascended, false } } do
				t.expect(#s.told(case[1], "BossRewards")).toBe(if case[2] then 1 else 0)
				t.expect(table.find(s.told(case[1], "Notify"), dead) == nil).toBe(case[2])
			end
			for _, f in s.fired do
				if f.name == "Notify" and f.args[1] == dead then
					t.expect(f.args[2]).toBe("defeated")
				end
			end
			t.expect(s.told(away, "Notify")).toEqual({ ELSEWHERE })
			for _, f in s.toAll do
				t.expect(f.name ~= "Notify").toBe(true)
			end
			t.expect(#s.w.warnings + #s.w.errors).toBe(0)
		end)
		t.it("nobody elsewhere hears that it vanished", function()
			local s, fighter, watcher, away = start()
			s.wake("crystal", true)
			s.put(fighter, 900, 3, 0)
			s.put(watcher, 900, 3, 0)
			s.run(0.3)
			s.boss.crystal.lastNear = -math.huge
			s.run(0.1)
			t.expect(s.boss.crystal.state).toBe("cooldown")
			t.expect(s.told(away, "Notify")).toEqual({ ELSEWHERE })
			for _, f in s.fired do
				if f.name == "Notify" and f.args[1] == "The guardian vanished..." then
					t.expect(f.args[2]).toBe("vanished")
				end
			end
		end)
		t.it("those elsewhere are told so with the kind that gives way", function()
			local s, fighter, _, away = start()
			s.wake("crystal")
			for _, f in s.fired do
				if f.name == "Notify" then
					t.expect(f.args[2]).toBe(if f.player == away then "far" else "waking")
				end
			end
			t.expect(fighter ~= nil).toBe(true)
		end)
	end)

	t.describe("The Star Warden's fight", function()
		-- everything it has announced: { kind, seconds since the first }
		local function announced(s)
			local list, first = {}, nil
			for _, f in s.toAll do
				if f.name == "BossAttack" then
					first = first or f.at
					table.insert(list, { f.args[1].kind, math.round((f.at - first) * 10) / 10 })
				end
			end
			return list
		end
		local function begin()
			local s = setup()
			local function join(x, z, locked)
				local profile = Space.profile({ "crystal", "celestial" }, true)
				profile.unlocked.celestial = if locked then nil else true
				local player = s.fighter(x, z, nil, profile)
				s.put(player, x, 3, z, "celestial")
				return player
			end
			return s, join
		end

		t.it("goes round its three attacks, one after another, and hurts only who fights and stays", function()
			local s, join = begin()
			local p, locked = join(40, 0), join(40, 6, true)
			s.wake("celestial", true)
			local lost, before = {}, 100
			s.run(3 + 14.1 + 1.6, function()
				local health = s.humanoid(p).Health
				if health < before then
					table.insert(lost, before - health)
				end
				s.humanoid(p).Health, before = 100, 100
			end)
			t.expect(announced(s)).toEqual({ { "star_clock", 0 }, { "eclipse", 4 }, { "halo_saw", 8.5 }, { "star_clock", 14 } })
			-- it has walked up to the player, too near for the halo; the last is the next round's
			t.expect(lost[1]).toBe(35)
			t.expect(lost[2]).toBe(45)
			t.expect(s.humanoid(locked).Health).toBe(100)
			t.expect(#s.w.warnings + #s.w.errors).toBe(0)
		end)

		t.it("leaves nothing behind when somebody dies or leaves under the halo, or when it vanishes", function()
			local s, join = begin()
			local p, q, r = join(40, 0), join(-40, 0), join(0, 50)
			s.wake("celestial", true)
			local boss = s.boss.celestial
			boss.attackIndex, boss.nextAttack = 2, 0
			s.run(1.7)
			t.expect(announced(s)[1][1]).toBe("halo_saw")
			t.expect(#boss.pending).toBe(1)
			s.defeat(p)
			s.w.leave(q)
			s.run(3.5) -- before the next one
			t.expect(#boss.pending).toBe(0)
			t.expect(#s.w.warnings + #s.w.errors).toBe(0)
			-- it goes in the middle of an eclipse
			boss.attackIndex, boss.nextAttack = 1, 0
			s.run(0.1)
			t.expect(#boss.pending).toBe(1)
			s.humanoid(r).Health = 100
			s.put(r, 900, 3, 0)
			s.run(0.3)
			boss.lastNear = -math.huge
			s.run(0.1)
			t.expect(boss.state).toBe("cooldown")
			t.expect(boss.pending).toEqual({})
			s.put(r, 0, 3, 20, "celestial")
			s.run(4)
			t.expect(s.humanoid(r).Health).toBe(100)
			t.expect(s.Fights.planetOf(r)).toBeNil()
		end)
	end)
end
