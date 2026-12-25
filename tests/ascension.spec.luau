-- The ascension: what it needs, takes, keeps and gives, the service at the gate, the gate as it is built
-- and the badge over the name.
local fs = require("@lune/fs")
local roblox = require("@lune/roblox")

local Ascension = require("../src/shared/Ascension")
local Bonus = require("../src/shared/Bonus")
local Catalog = require("../src/shared/Catalog")
local Client = require("./helpers/client")
local Days = require("../src/shared/Days")
local Fakes = require("./helpers/fakes")
local Layout = require("../src/shared/Layout")
local PlotIncome = require("../src/shared/PlotIncome")
local Profile = require("../src/shared/Profile")
local Quests = require("../src/shared/Quests")
local Rules = require("../src/shared/Rules")
local Space = require("./helpers/space")
local World = require("./helpers/world")

local V = roblox.Vector3
local NOW = 1_700_000_000
local LAST = Ascension.planet()
local BOSS = Catalog.planets[LAST].boss
local GATE = Layout.station.ascension.pos

-- Somebody who has everything, and may ascend.
local function rich(done)
	local p = Profile.new()
	p.ascension = done or 0
	p.coins, p.earned = 1e33, 5e33
	p.pile = { coins = 7e20, at = NOW - 60 }
	p.minerals, p.energy = { quartz = 5, basalt = 7 }, { crystal = 40 }
	p.pickaxe, p.upgrades = "plasma", { backpack = 4, blast = 6 }
	for _, id in Catalog.planetOrder do
		p.unlocked[id], p.discovered[id], p.places[id] = true, true, true
	end
	p.defeated, p.defeatedSince = { crystal_golem = 9, [BOSS] = 4 }, { crystal_golem = 3, [BOSS] = 1 }
	p.auraPoints = 77
	p.materials, p.fragments = { golem_core = 3 }, { fire = 2 }
	p.trails.stardust = true
	for _ = 1, 8 do
		Rules.addWing(p, "fire", 0)
	end
	p.plot = { ["1"] = "w1", ["2"] = "w2" }
	p.gunSlots = { ["2"] = "w3" }
	p.purchases = { open = { small = 5 }, bought = { large = { 6, 7 } } } -- paid for, on its way
	p.receipts, p.codes = { r1 = true }, { WINGS = true }
	p.chests = { ["crystal:cave"] = NOW - 5 }
	p.daily = { day = Days.day(NOW), step = 4 }
	p.quests.day, p.quests.week = Days.day(NOW), Days.week(NOW)
	p.book["fire:normal"], p.bookSteps["5"] = true, true
	return p
end

local function copy(v)
	if type(v) ~= "table" then
		return v
	end
	local out = {}
	for k, x in v do
		out[k] = copy(x)
	end
	return out
end

-- With one more planet built, the first of `ids` that is not there yet.
local function withPlanet(id, body)
	local boss = "test_guardian"
	Catalog.planets[id] = { name = "Test Planet", order = 99, unlockCost = 5e15, boss = boss }
	Catalog.bosses[boss] = { name = "Test Guardian", planet = id }
	table.insert(Catalog.planetOrder, id)
	Layout.planets[id] = {}
	local ok, err = pcall(body, boss)
	Catalog.planets[id], Catalog.bosses[boss], Layout.planets[id] = nil, nil, nil
	table.remove(Catalog.planetOrder)
	if not ok then
		error(err, 0)
	end
end

---------------------------------------------------------------- service
-- The real Data and Ascension beside stand-ins for the services that say what the player is doing.
local function serve(profile)
	local w = Fakes.new()
	w.handlers, w.at, w.doing, w.returnTo = {}, V.new(GATE.x + 5, GATE.y + 3, GATE.z), nil, nil
	w.gate = {
		IsDescendantOf = function()
			return true
		end,
		GetPivot = function()
			return { Position = V.new(GATE.x, GATE.y + 3, GATE.z) }
		end,
	}
	local function doing(what)
		return function()
			return if w.doing == what then (if what == "fighting" then "crystal" else true) else nil
		end
	end
	local shared = { Ascension = Ascension }
	shared.WaitForChild = function(_, name)
		return shared[name]
	end
	w.Service = w.load("src/server/Ascension.luau", {
		CollectionService = { GetTagged = function(_, tag)
			return if tag == "AscensionGate" then { w.gate } else {}
		end },
		ReplicatedStorage = { WaitForChild = function()
			return shared
		end },
		Remotes = { handle = function(name, f)
			w.handlers[name] = f
		end },
		Siblings = {
			Flight = {
				position = function()
					return w.at
				end,
				setReturnPoint = function(_, position)
					w.returnTo = position
				end,
			},
			Travel = { isMoving = doing("travelling") },
			Trade = { isTrading = doing("trading") },
			Fights = { planetOf = doing("fighting") },
			Rolls = { isRolling = doing("rolling") },
			Store = { isBuying = doing("buying") },
		},
	}, { workspace = {} })
	w.Data.start()
	w.Service.start()
	w.seed(1, if profile then Profile.toSave(profile) else nil)
	local player = w.newPlayer(1)
	local attributes = {}
	function player.SetAttribute(_, name, value)
		attributes[name] = value
	end
	function player.GetAttribute(_, name)
		return attributes[name]
	end
	player.Parent.PlayerAdded.Fire(player)
	w.advance(1)
	function w.ask(count)
		w.advance(0.3) -- past the limiter
		return w.handlers.Ascend(player, count)
	end
	return w, player
end

return function(t)
	t.describe("Ascension: fields of the profile", function()
		t.it("have a decision each, also those that a new profile does not have", function()
			local missing = {}
			local function look(field)
				if not Ascension.fields[field] and not table.find(missing, field) then
					table.insert(missing, field)
				end
			end
			for field in Profile.new() do
				look(field)
			end
			for _, dir in { "src/shared", "src/server" } do
				for _, name in fs.readDir(dir) do
					if string.sub(name, -5) == ".luau" then
						local source = fs.readFile(`{dir}/{name}`)
						for field in string.gmatch(source, "[^%w_]profile%.([%a_]+) [%+%-]?= ") do
							look(field)
						end
						if name == "Profile.luau" then
							for field in string.gmatch(source, "\n\t+p%.([%a_]+) = ") do
								look(field)
							end
						end
					end
				end
			end
			-- a new field? Say in src/shared/Ascension.luau whether an ascension takes, keeps or changes it
			t.expect(table.concat(missing, ", ")).toBe("")
			for _, what in Ascension.fields do
				t.expect(what == "taken" or what == "kept" or what == "changed").toBe(true)
			end
		end)
		t.it("are taken, kept and changed as it says there", function()
			local p, fresh = rich(), Profile.new()
			p.brandNew = { 1 } -- of a later version: stays
			p.debugged = true
			local before = copy(p)
			t.expect(Ascension.ascend(p, 1, NOW)).toEqual({ ascension = 1, cube = 7, trail = "comet" })
			for field, what in Ascension.fields do
				if what == "taken" then
					t.expect({ field, p[field] }).toEqual({ field, fresh[field] })
				elseif what == "kept" then
					t.expect({ field, p[field] }).toEqual({ field, before[field] })
				end
			end
			t.expect(p.brandNew).toEqual({ 1 })
			t.expect(p.pile).toEqual({ coins = 0, at = NOW })
			t.expect(p.trails).toEqual({ stardust = true, comet = true })
			-- and it still is a sound profile
			t.expect(Profile.reconcile(copy(Profile.toSave(p)), NOW).ascension).toBe(1)
		end)
		t.it("share nothing with another player's", function()
			local a, b = rich(), rich()
			Ascension.ascend(a, 1, NOW)
			Ascension.ascend(b, 1, NOW)
			a.unlocked.volcanic, a.minerals.quartz = true, 5
			t.expect(b.unlocked).toEqual({ crystal = true })
			t.expect(b.minerals.quartz).toBeNil()
		end)
	end)

	t.describe("Ascension: needs", function()
		t.it("name what is missing, in easy words", function()
			local p = Profile.new()
			local needs = Ascension.needs(p)
			t.expect({ needs.ready, needs.count }).toEqual({ false, 1 })
			local ids = {}
			for i, need in needs.list do
				ids[i] = need.id
				t.expect({ need.id, need.done }).toEqual({ need.id, false })
			end
			t.expect(ids).toEqual({ "planet", "guardian", "coins" })
			t.expect(needs.list[1].text).toBe("Unlock the " .. Catalog.planets[LAST].name)
			t.expect(needs.list[3].text).toBe("Pay 5No Coins")
			t.expect(Ascension.needs(rich()).ready).toBe(true)
		end)
		t.it("refuse with the first of them and change nothing", function()
			for reason, spoil in {
				planet = function(p)
					p.unlocked[LAST] = nil
				end,
				guardian = function(p)
					p.defeatedSince = { crystal_golem = 3 } -- the earlier ones do not count
				end,
				coins = function(p)
					p.coins = 9.99e29
				end,
			} do
				local p = rich()
				spoil(p)
				local before = copy(p)
				t.expect({ Ascension.ascend(p, 1, NOW) }).toEqual({ nil, reason })
				t.expect(p).toEqual(before)
			end
		end)
		t.it("refuse any other count", function()
			local p = rich(2)
			for _, count in { 0, 1, 2, 4, 3.5, -1, 0 / 0, math.huge } do
				t.expect(select(2, Ascension.ascend(p, count, NOW))).toBe("count")
			end
			t.expect(Ascension.ascend(p, 3, NOW).ascension).toBe(3)
		end)
		t.it("cost twice as much each time, and the guardian once more", function()
			for done, price in { [0] = 5e30, 10e30, 20e30 } do
				t.expect(Ascension.price(done) / price).toBeCloseTo(1, 1e-9)
			end
			local p = rich()
			Ascension.ascend(p, 1, NOW)
			p.coins, p.unlocked[LAST] = 1e33, true
			t.expect({ Ascension.ascend(p, 2, NOW) }).toEqual({ nil, "guardian" })
			t.expect(Ascension.needs(p).list[2].text).toBe(`Defeat the {Catalog.bosses[BOSS].name} once more`)
			p.defeatedSince[BOSS] = 1
			t.expect(Ascension.ascend(p, 2, NOW).ascension).toBe(2)
		end)
		t.it("move to a new planet, and nobody loses what they have", function()
			local p = rich(2)
			withPlanet("test", function(boss)
				t.expect(Ascension.planet()).toBe("test")
				local before = copy(p)
				t.expect({ Ascension.ascend(p, 3, NOW) }).toEqual({ nil, "planet" })
				t.expect(p).toEqual(before)
				t.expect({ p.ascension, Rules.plotCubes(p) }).toEqual({ 2, 8 })
				p.unlocked.test, p.defeatedSince[boss] = true, 1
				t.expect(Ascension.ascend(p, 3, NOW).ascension).toBe(3)
			end)
			t.expect(Ascension.planet()).toBe(LAST)
		end)
		t.it("do not count a planet that is planned but not built", function()
			table.insert(Catalog.planetOrder, "someday")
			local planet = Ascension.planet()
			table.remove(Catalog.planetOrder)
			t.expect(planet).toBe(LAST)
		end)
	end)

	t.describe("Ascension: gifts", function()
		t.it("are half more Coins each time, cubes at 1 to 3 and trails at 1 and 5", function()
			local p = rich()
			local got = {}
			for count = 1, 6 do
				local given = Ascension.ascend(p, count, NOW)
				got[count] = { given.cube or 0, given.trail or "" }
				t.expect(Bonus.ascension(p)).toBeCloseTo(0.5 * count, 1e-9)
				p.coins, p.unlocked[LAST], p.defeatedSince[BOSS] = 1e35, true, 1
			end
			t.expect(got).toEqual({ { 7, "comet" }, { 8, "" }, { 9, "" }, { 0, "" }, { 0, "halo" }, { 0, "" } })
			t.expect(Rules.plotCubes(p)).toBe(9)
			t.expect(p.trail).toBe("comet") -- the first one is put on, the second not over it
		end)
		t.it("leave a worn trail on, and only have trails that can be drawn", function()
			local p = rich()
			p.trail = "stardust"
			local id = Ascension.ascend(p, 1, NOW).trail
			t.expect(p.trail).toBe("stardust")
			local visuals = fs.readFile("src/client/WingVisuals.luau")
			for _, trail in { id, "halo" } do
				t.expect(string.find(visuals, `\n\t{trail} = {"{"}\n\t\tribbon`) ~= nil).toBe(true)
			end
		end)
		t.it("add no cube to the pass, whose 12 stay with all their wings", function()
			local p = rich()
			p.passes.cubes = true
			p.plot["12"] = "w4"
			local given = Ascension.ascend(p, 1, NOW)
			t.expect(given.cube).toBeNil()
			t.expect({ Rules.plotCubes(p), p.plot["12"] }).toEqual({ 12, "w4" })
			-- a pass that is gone hides the cube, but the wing is still owned and can be taken out
			p.passes.cubes = nil
			t.expect(Rules.plotCubes(p)).toBe(7)
			t.expect(Rules.findWing(p, "w4") ~= nil).toBe(true)
			t.expect(Rules.clearCube(p, 12)).toBe(true)
		end)
		t.it("need no room: full storages stay full", function()
			local p = rich()
			while Rules.addWing(p, "fire", 0) do
			end
			local wings = #p.wings
			t.expect(Ascension.ascend(p, 1, NOW).ascension).toBe(1)
			t.expect(#p.wings).toBe(wings)
		end)
	end)

	t.describe("Ascension: the pile and the quests", function()
		t.it("take the pile with all that the wings have earned until now", function()
			local p = rich()
			p.pile = { coins = 5, at = 0 }
			Ascension.ascend(p, 1, NOW)
			local incomes = PlotIncome.incomes(p)
			PlotIncome.settle(p, NOW + 60)
			t.expect(p.pile.coins / incomes.total).toBeCloseTo(1, 1e-6) -- one minute, at the income of now
			t.expect(p.pile.coins < 1e6).toBe(true)
		end)
		t.it("never set the pile's clock back", function()
			local p = rich()
			p.pile.at = NOW + 500
			Ascension.ascend(p, 1, NOW)
			t.expect(p.pile).toEqual({ coins = 0, at = NOW + 500 })
		end)
		t.it("leave no quest that cannot be done, and small pay for finished ones, also after the reset", function()
			for _, late in { 0, 5, 8 * 86400 } do
				local p = rich()
				local start = Days.day(NOW) * 86400
				p.quests.progress = { d_mine_plasma = 1e30, d_damage_volcanic = 5, d_ring = 3, w_mine_plasma = 1e30, w_lab = 1, w_meditate = 1 }
				p.quests.pay = { d_mine_plasma = 2e28, w_mine_plasma = 2e29 }
				local now = start + 86400 - 10 + late + (if late > 0 then 10 else 0)
				Ascension.ascend(p, 1, now)
				t.expect(p.coins).toBe(0)
				Quests.refresh(p, 7, now, function()
					return 0.5
				end)
				t.expect(p.quests.progress.d_damage_volcanic).toBeNil()
				for _, id in { "d_mine_plasma", "w_mine_plasma" } do
					Quests.claim(p, id, function()
						return 0.5
					end)
				end
				t.expect(p.coins > 0 and p.coins < 1e6).toBe(true)
			end
		end)
	end)

	t.describe("Ascension: lists for the window", function()
		t.it("show the present amounts", function()
			local lists = Ascension.lists(rich())
			local function find(list, id)
				for _, entry in list do
					if entry.id == id then
						return entry.text
					end
				end
				return nil
			end
			t.expect(find(lists.goes, "coins")).toBe("1Dc")
			for _, entry in lists.goes do
				t.expect({ entry.id, string.find(entry.name, "also bought ones", 1, true) ~= nil }).toEqual({ entry.id, entry.id == "coins" })
			end
			for _, entry in lists.stays do -- Coin packs do not stay
				t.expect(string.find(entry.name, "Robux", 1, true)).toBeNil()
				if entry.id == "store" then
					t.expect(entry.name).toBe("Passes and Nebula Wings")
				end
			end
			t.expect(find(lists.stays, "store")).toBe("all")
			t.expect(find(lists.goes, "minerals")).toBe("12")
			t.expect(find(lists.goes, "pickaxe")).toBe(Catalog.pickaxes.plasma.name)
			t.expect(find(lists.goes, "backpack")).toBe("4")
			t.expect(string.find(find(lists.goes, "planets"), Catalog.planets[LAST].name, 1, true) ~= nil).toBe(true)
			t.expect(find(lists.stays, "wings")).toBe("9")
			t.expect(find(lists.comes, "badge")).toBe("1")
			t.expect(find(lists.comes, "bonus")).toBe("+50 % (now +0 %)")
			t.expect(find(lists.comes, "cube")).toBe("7")
			t.expect(find(lists.comes, "trail")).toBe("Comet")
			t.expect(find(Ascension.lists(rich(4)).comes, "trail")).toBe("Halo")
			t.expect(find(Ascension.lists(rich(4)).comes, "cube")).toBeNil()
		end)
		t.it("promise to keep nothing that an ascension changes", function()
			-- the line -> what it speaks of
			local FIELDS = {
				wings = { "wings" }, plot = { "plot" }, auras = { "auras" }, auraPoints = { "auraPoints" }, fragments = { "fragments" },
				materials = { "materials" }, book = { "book" }, trails = { "trails" }, map = { "places", "discovered" }, daily = { "daily" }, store = { "passes" },
			}
			for done = 0, 5 do
				local p = rich(done)
				p.quests.day, p.quests.week = 0, 0
				Quests.refresh(p, 1, NOW, function()
					return 0.5
				end)
				for id in p.quests.progress do -- one finished with the Coins of the last planet
					p.quests.progress[id], p.quests.pay[id] = 1e9, 1e30
					break
				end
				p.passes.coins2x, p.auras = true, { { id = "a1", auraType = "solar_aura" } }
				local before, said = copy(p), Ascension.lists(p)
				t.expect(Ascension.ascend(p, done + 1, NOW) ~= nil).toBe(true)
				local after = {}
				for _, entry in Ascension.lists(p).stays do
					after[entry.id] = entry.text
				end
				for _, entry in said.stays do
					t.expect({ entry.id, FIELDS[entry.id] ~= nil }).toEqual({ entry.id, true })
					for _, field in FIELDS[entry.id] do
						if field == "trails" then -- one may come, none goes
							for id in before.trails do
								t.expect(p.trails[id]).toBe(true)
							end
						else
							t.expect(p[field]).toEqual(before[field])
							t.expect(after[entry.id]).toBe(entry.text)
						end
					end
				end
				local told = false
				for _, entry in said.goes do
					told = told or entry.id == "quests"
				end
				t.expect(told).toBe(true)
				local same = pcall(function()
					t.expect(p.quests).toEqual(before.quests)
				end)
				t.expect(same).toBe(false) -- so the line about them is needed
			end
		end)
		t.it("name the planets right after the Coins", function()
			local goes = Ascension.lists(rich()).goes
			t.expect({ goes[1].id, goes[2].id }).toEqual({ "coins", "planets" })
		end)
		t.it("leave out what a new player has none of, and change nothing", function()
			local p = Profile.new()
			local before = copy(p)
			t.expect(#Ascension.lists(p).goes).toBe(0)
			t.expect(p).toEqual(before)
		end)
	end)

	t.describe("Ascension service", function()
		t.it("ascends at the gate, reports it once and saves at once", function()
			local w, player = serve(rich())
			t.expect(player:GetAttribute("Ascension")).toBeNil()
			local writes = #w.store.writes
			t.expect(w.ask(1)).toEqual({ ascension = 1, cube = 7, trail = "comet" })
			w.settle()
			t.expect(player:GetAttribute("Ascension")).toBe(1)
			t.expect(#w.store.writes).toBe(writes + 1)
			t.expect(w.record(1).profile.ascension).toBe(1)
			t.expect(w.record(1).profile.coins).toBe(0)
			t.expect(#w.reported("ascend")).toBe(1)
			t.expect(w.reported("ascend")[1].detail).toEqual({ ascension = 1 })
			t.expect(w.returnTo).toBe(w.at)
			w.advance(1)
			t.expect(w.sent[#w.sent].profile.ascension).toBe(1)
			t.expect(#w.warnings + #w.errors).toBe(0)
		end)
		t.it("ascends once when asked twice", function()
			local w, player = serve(rich())
			t.expect(w.ask(1) ~= nil).toBe(true)
			t.expect({ w.handlers.Ascend(player, 1) }).toEqual({ nil, "cooldown" })
			local profile = w.Data.get(player)
			profile.coins, profile.unlocked[LAST], profile.defeatedSince[BOSS] = 1e33, true, 1
			t.expect({ w.ask(1) }).toEqual({ nil, "count" })
			t.expect(profile.ascension).toBe(1)
			t.expect(#w.reported("ascend")).toBe(1)
		end)
		t.it("refuses whoever is elsewhere or busy, and nonsense", function()
			local w, player = serve(rich())
			for _, bad in { "1", true, {} } do
				t.expect({ w.ask(bad) }).toEqual({ nil, "bad_request" })
			end
			t.expect({ w.ask(nil) }).toEqual({ nil, "bad_request" })
			t.expect({ w.ask(0 / 0) }).toEqual({ nil, "count" })
			for _, what in { "travelling", "trading", "fighting", "rolling", "buying" } do
				w.doing = what
				t.expect({ w.ask(1) }).toEqual({ nil, what })
			end
			w.doing = nil
			local here = w.at
			w.at = V.new(GATE.x + 26, GATE.y + 3, GATE.z)
			t.expect({ w.ask(1) }).toEqual({ nil, "too_far" })
			w.at = nil -- defeated
			t.expect({ w.ask(1) }).toEqual({ nil, "too_far" })
			w.at = here
			t.expect(w.Data.get(player).ascension).toBe(0)
			t.expect(#w.reported("ascend")).toBe(0)
			w.leave(player)
			t.expect(select(2, w.ask(1))).toBe("no_profile")
		end)
		t.it("loses nothing when the player leaves at that moment", function()
			local w, player = serve(rich())
			w.store.latency = function()
				return 3
			end
			t.expect(w.ask(1) ~= nil).toBe(true)
			w.leave(player) -- while the save is on its way
			w.advance(60)
			local saved = w.record(1)
			t.expect({ saved.profile.ascension, saved.profile.coins, #saved.profile.wings }).toEqual({ 1, 0, 9 })
			t.expect(saved.lockedBy).toBeNil()
		end)
		t.it("is saved later when the store fails, whole or not at all", function()
			local w = serve(rich())
			w.store.failAll = true
			t.expect(w.ask(1) ~= nil).toBe(true)
			w.advance(20)
			local saved = w.record(1).profile
			t.expect({ saved.ascension, saved.coins }).toEqual({ 0, 1e33 }) -- all of the old state
			w.store.failAll = false
			w.advance(400)
			saved = w.record(1).profile
			t.expect({ saved.ascension, saved.coins, saved.pickaxe }).toEqual({ 1, 0, "rusty" })
		end)
		t.it("takes an old save without any of the new fields", function()
			local old = { coins = 1e33, pickaxe = "plasma", unlocked = { crystal = true, volcanic = true }, wings = { { id = "w1", wingType = "fire", mutation = "normal", stars = 0 } }, nextItemId = 2, equippedWing = "w1" }
			local w, player = serve()
			local profile = w.Data.get(player)
			table.clear(profile)
			for field, value in Profile.reconcile(old, NOW) do
				profile[field] = value
			end
			t.expect({ w.ask(1) }).toEqual({ nil, if LAST == "volcanic" then "guardian" else "planet" })
			profile.unlocked[LAST], profile.defeatedSince[BOSS] = true, 1
			t.expect(w.ask(1).ascension).toBe(1)
			t.expect(#profile.wings).toBe(1)
		end)
		t.it("leads a fall afterwards to the station, not to the planet that is locked now", function()
			local s = Space.new()
			s.services.ReplicatedStorage.Shared.Ascension = Ascension
			s.tagged.AscensionGate = { {
				IsDescendantOf = function()
					return true
				end,
				GetPivot = function()
					return { Position = V.new(GATE.x, GATE.y + 3, GATE.z) }
				end,
			} }
			s.siblings.Fights = { planetOf = function() end }
			s.siblings.Rolls = { isRolling = function() end }
			s.siblings.Store = { isBuying = function() end }
			local service = s.load("Ascension")
			s.w.Data.saveNow = function() end
			s.start()
			local profile = rich()
			local pad = Layout.planets.volcanic.pad.pos
			local player = s.join(nil, profile)
			function player.SetAttribute() end
			function player.GetAttribute() end
			s.Flight.teleport(player, roblox.CFrame.new(pad.x, pad.y + 4, pad.z))
			s.w.advance(1)
			s.Flight.teleport(player, roblox.CFrame.new(GATE.x, GATE.y + 4, GATE.z))
			s.w.advance(1)
			t.expect(service.ascend(player, 1) ~= nil).toBe(true)
			s.w.advance(3)
			t.expect(s.Flight.returnPoint(player)).toBeNil()
			s.Flight.teleport(player, roblox.CFrame.new(GATE.x, -600, GATE.z))
			s.w.advance(12)
			local at = s.at(player)
			t.expect(math.sqrt(at.X ^ 2 + at.Z ^ 2) < 20).toBe(true)
		end)
	end)

	t.describe("The ascension gate", function()
		local w = World.build()
		local gate = (w.tags.AscensionGate or {})[1]
		t.it("stands in the station once, with its prompt and an open way in", function()
			t.expect(#(w.tags.AscensionGate or {})).toBe(1)
			t.expect(#w.warnings).toBe(0)
			local prompts = 0
			for _, inst in gate:GetDescendants() do
				if inst:IsA("ProximityPrompt") then
					prompts += 1
					t.expect(inst.MaxActivationDistance < 25).toBe(true) -- within what the server allows
				elseif inst:IsA("BasePart") and inst.CanCollide and inst.Name ~= "Step" then
					-- nothing solid in the way through, seen from the spawn pad
					local rel = gate.PrimaryPart.CFrame:PointToObjectSpace(inst.CFrame.Position)
					t.expect(math.abs(rel.X) > 4 or rel.Y > 5).toBe(true)
				end
			end
			t.expect(prompts).toBe(1)
			local toPad = (V.new(0, gate.PrimaryPart.CFrame.Position.Y, 0) - gate.PrimaryPart.CFrame.Position).Unit
			t.expect(gate.PrimaryPart.CFrame.LookVector:Dot(toPad) > 0.999).toBe(true)
		end)
		t.it("stands clear of everything else, also of the gates of planets to come", function()
			local S, spot = Layout.station, Layout.station.ascension
			local p, r = spot.pos, spot.radius
			local free = {}
			local function near(what, x, z, radius)
				local d = math.sqrt((p.x - x) ^ 2 + (p.z - z) ^ 2) - r - radius
				free[what] = math.min(free[what] or math.huge, d)
			end
			for _, gateSpec in S.gates do
				near("gate", gateSpec.pos.x, gateSpec.pos.z, 13)
			end
			for _, place in Layout.places do
				if place.kind == "planet" then
					local dx, dz = place.center.x - S.center.x, place.center.z - S.center.z
					local far = math.sqrt(dx * dx + dz * dz)
					near("gate to come", dx / far * 94, dz / far * 94, 13)
				end
			end
			for _, shop in S.shops do
				near("shop", shop.pos.x, shop.pos.z, 12.5)
			end
			for _, board in S.boards do
				near("board", board.pos.x, board.pos.z, S.boardSize.width / 2 + 0.2)
			end
			near("zone", S.auraZone.center.x, S.auraZone.center.z, S.auraZone.radius)
			local a = math.rad(55) -- World's Aura Shop and trading area
			near("kiosk", S.auraZone.center.x + math.sin(a) * 32, S.auraZone.center.z + math.cos(a) * 32, 4.5)
			near("trading", 62 * math.cos(math.rad(165)), 62 * math.sin(math.rad(165)), 16)
			free.rim = 104 - math.sqrt(p.x ^ 2 + p.z ^ 2) - r
			for what, d in free do
				t.expect(if d >= 3 then "clear" else `{what}: {d}`).toBe("clear")
			end
		end)
	end)

	t.describe("AscensionBadge", function()
		local function view()
			local players = {}
			local leaving
			local badge, world = Client.load("src/client/AscensionBadge.luau", {
				services = { Players = {
					GetPlayers = function()
						return players
					end,
					PlayerRemoving = { Connect = function(_, f)
						leaving = f
					end },
				} },
				siblings = { UiKit = {
					plate = function(parent)
						local disc = Client.instance("Frame", "Disc")
						disc.Parent = parent
						return { frame = disc, face = disc }
					end,
					text = function(parent, text)
						local label = Client.instance("TextLabel")
						label.Text = text
						label.Parent = parent
						return label
					end,
				} },
			})
			world.spawn(badge.start)
			local function add(count)
				local p = { attributes = { Ascension = count } }
				function p.GetAttribute(_, name)
					return p.attributes[name]
				end
				function p.spawn(whole)
					p.Character = Client.instance("Model")
					if whole ~= false then
						Client.instance("Part", "Head").Parent = p.Character
					end
				end
				function p.shown()
					local head = p.Character and p.Character:FindFirstChild("Head")
					local gui = head and head:FindFirstChild("AscensionBadge")
					return gui and gui:FindFirstChild("Disc"):FindFirstChildOfClass("TextLabel").Text, head and #head:GetChildren()
				end
				p.spawn()
				table.insert(players, p)
				return p
			end
			return add, world, badge, function(p)
				table.remove(players, table.find(players, p))
				leaving(p)
			end
		end
		t.it("shows the number of everybody who has one, and follows it", function()
			local add, world = view()
			local a, b = add(3), add(nil)
			world.advance(1)
			t.expect(a.shown()).toBe("3")
			t.expect(b.shown()).toBeNil()
			a.attributes.Ascension, b.attributes.Ascension = 4, 1
			world.advance(1)
			t.expect({ a.shown() }).toEqual({ "4", 1 })
			t.expect(b.shown()).toBe("1")
			t.expect(#world.warnings).toBe(0)
		end)
		t.it("comes back with a new body and with a head that streams in late", function()
			local add, world, _, leave = view()
			local a = add(2)
			world.advance(1)
			a.spawn(false)
			world.advance(1)
			t.expect(a.shown()).toBeNil()
			Client.instance("Part", "Head").Parent = a.Character
			world.advance(1)
			t.expect(a.shown()).toBe("2")
			leave(a)
			t.expect(a.shown()).toBeNil()
			t.expect(#world.warnings).toBe(0)
		end)
		t.it("shows nothing for a broken number", function()
			local _, _, badge = view()
			for _, bad in { 0, -1, "3", 0 / 0 } do
				t.expect(badge.text(bad)).toBeNil()
			end
		end)
	end)
end
