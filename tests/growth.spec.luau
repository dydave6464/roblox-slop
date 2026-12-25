-- The foundation of the growth features: new profile fields, days, bonuses and the one way to gain Coins.
local fs = require("@lune/fs")

local Bonus = require("../src/shared/Bonus")
local Catalog = require("../src/shared/Catalog")
local Days = require("../src/shared/Days")
local Explore = require("../src/shared/Explore")
local Profile = require("../src/shared/Profile")
local Rules = require("../src/shared/Rules")

local NOW = 1_700_000_000
local DAY = 86400
local NAN = 0 / 0

local function wing(id, wingType, mutation)
	return { id = id, wingType = wingType, mutation = mutation or "normal", stars = 0 }
end

-- A save from before these fields.
local function oldSave()
	return {
		version = 1,
		coins = 5e6,
		places = { crystal = true },
		wings = { wing("w1", "starter"), wing("w2", "fire", "shiny"), wing("w3", "fire", "shiny"), wing("w4", "geode") },
		equippedWing = "w2",
		mapRewards = { ["4"] = true, ["8"] = true },
		trail = "stardust",
	}
end

return function(t)
	t.describe("Days", function()
		t.it("begin at 00:00 UTC, weeks on Monday", function()
			local monday = 1_735_516_800 -- 30 December 2024, 00:00 UTC
			t.expect(Days.day(monday - 1)).toBe(Days.day(monday) - 1)
			t.expect(Days.day(monday + DAY - 1)).toBe(Days.day(monday))
			t.expect(Days.week(monday - 1)).toBe(Days.week(monday) - 1)
			t.expect(Days.week(monday + 7 * DAY - 1)).toBe(Days.week(monday))
			t.expect(Days.week(monday + 7 * DAY)).toBe(Days.week(monday) + 1)
		end)
		t.it("end when the next one begins", function()
			for _, now in { NOW, NOW + 3 * DAY, 0, DAY - 1 } do
				t.expect(Days.day(Days.dayEnds(now))).toBe(Days.day(now) + 1)
				t.expect(Days.day(Days.dayEnds(now) - 1)).toBe(Days.day(now))
				t.expect(Days.week(Days.weekEnds(now))).toBe(Days.week(now) + 1)
				t.expect(Days.week(Days.weekEnds(now) - 1)).toBe(Days.week(now))
			end
		end)
	end)

	t.describe("Growth fields of a profile", function()
		t.it("are there for a new player", function()
			local p = Profile.reconcile(nil, NOW)
			t.expect(p.pile).toEqual({ coins = 0, at = 0 })
			t.expect(p.daily).toEqual({ day = 0, step = 0 })
			t.expect(p.quests).toEqual({ day = 0, week = 0, progress = {}, claimed = {}, pay = {} })
			t.expect(p.book).toEqual({ ["starter:normal"] = true })
			t.expect({ p.earned, p.ascension }).toEqual({ 0, 0 })
			for _, field in { "firstFlight", "bookSteps", "defeated", "defeatedSince", "codes", "trails", "live" } do
				t.expect(p[field]).toEqual({})
			end
		end)

		t.it("are filled in for an old save, which loses nothing", function()
			local p = Profile.reconcile(oldSave(), NOW)
			t.expect(p.coins).toBe(5e6)
			t.expect(p.earned).toBe(5e6)
			t.expect(#p.wings).toBe(4)
			t.expect(p.book).toEqual({ ["starter:normal"] = true, ["fire:shiny"] = true, ["geode:normal"] = true })
			t.expect(p.trails).toEqual({ stardust = true })
			t.expect(p.trail).toBe("stardust")
		end)

		t.it("fill the book from the wings only once", function()
			local p = Profile.reconcile(oldSave(), NOW)
			table.insert(p.wings, wing("w9", "diamond")) -- traded
			p = Profile.reconcile(Profile.toSave(p), NOW)
			t.expect(#p.wings).toBe(5)
			t.expect(p.book["diamond:normal"]).toBeNil()
		end)

		t.it("come back as they were saved", function()
			local p = Profile.reconcile(oldSave(), NOW)
			p.pile = { coins = 12.5, at = NOW - 60 }
			p.firstFlight = { fly = true, mine = 3 }
			p.daily = { day = Days.day(NOW), step = 7 }
			p.quests = { day = Days.day(NOW), week = Days.week(NOW), progress = { d1 = 2.5, w1 = 1e15 }, claimed = { d1 = true }, pay = { d1 = 5e20 } }
			p.bookSteps = { ["5"] = true }
			p.earned = 1e30
			p.defeated, p.defeatedSince = { crystal_golem = 12 }, { crystal_golem = 2 }
			p.ascension = 3
			p.reached = 4
			p.drift = { day = Days.day(NOW), count = 3 }
			p.codes = { WINGS = true }
			p.trails.ascend_1 = true
			local saved = Profile.toSave(p)
			local again = Profile.reconcile(table.clone(saved), NOW)
			again.live = nil
			t.expect(again).toEqual(saved)
		end)

		t.it("never take live bonuses into the store or out of it", function()
			local p = Profile.new()
			p.live.friends = 0.3
			t.expect(Profile.toSave(p).live).toBeNil()
			t.expect(p.live.friends).toBe(0.3) -- the player keeps them
			t.expect(Profile.reconcile({ live = { friends = 0.3 } }, NOW).live).toEqual({})
		end)

		t.it("repair broken values without touching the items", function()
			for _, bad in { 5, "x", true, NAN, math.huge, -1 } do
				local save = oldSave()
				for _, field in { "pile", "firstFlight", "daily", "quests", "drift", "book", "bookSteps", "defeated", "defeatedSince", "codes", "trails" } do
					save[field] = bad
				end
				save.earned = if bad == 5 then "x" else bad
				save.ascension = if bad == 5 then "x" else bad
				save.reached = if bad == 5 then "x" else bad
				local p = Profile.reconcile(save, NOW)
				local clean = Profile.reconcile(oldSave(), NOW)
				t.expect(p).toEqual(clean)
			end
			local p = Profile.reconcile({
				coins = 7,
				pile = { coins = NAN, at = "x" },
				firstFlight = { fly = "yes", mine = -1, [3] = true },
				daily = { day = NAN, step = 99 },
				quests = { day = "x", week = -4, progress = { d1 = NAN, d2 = 4 }, claimed = { d1 = 1, d2 = true }, pay = { d1 = NAN, d2 = -1, d3 = 7.5 } },
				defeated = { crystal_golem = 2.5, lava_titan = -1 },
				ascension = 2.9,
			}, NOW)
			t.expect(p.pile).toEqual({ coins = 0, at = 0 })
			t.expect(p.firstFlight).toEqual({})
			t.expect(p.daily).toEqual({ day = 0, step = 7 })
			t.expect(p.quests).toEqual({ day = 0, week = 0, progress = { d2 = 4 }, claimed = { d2 = true }, pay = { d3 = 7 } })
			t.expect(p.defeated).toEqual({ crystal_golem = 2 })
			t.expect(p.ascension).toBe(2)
			t.expect(p.earned).toBe(7)
		end)

		t.it("do not pay twice or lock anybody out when a clock runs ahead", function()
			local today = Days.day(NOW)
			local function load(day, at)
				return Profile.reconcile({ daily = { day = day, step = 1 }, pile = { coins = 5, at = at } }, NOW)
			end
			t.expect(load(today + 1, NOW).daily.day).toBe(today + 1) -- claimed a moment ago, on a server past midnight
			t.expect(load(today + 50, NOW).daily.day).toBe(today)
			t.expect(load(today, NOW + 5000).pile).toEqual({ coins = 5, at = NOW })
			t.expect(load(today, NOW - 5000).pile.at).toBe(NOW - 5000)
		end)

		t.it("keep what a newer version wrote, also many codes and book entries", function()
			local codes, book = {}, {}
			for i = 1, 200 do
				codes["CODE" .. i] = true
				book["seraph" .. i .. ":normal"] = true
			end
			local p = Profile.reconcile({ codes = codes, book = book, trails = { rainbow = true }, defeated = { star_warden = 4 } }, NOW)
			t.expect(p.codes).toEqual(codes)
			t.expect(p.book).toEqual(book)
			t.expect(p.trails).toEqual({ rainbow = true })
			t.expect(p.defeated).toEqual({ star_warden = 4 })
			t.expect(Bonus.bookCount(p)).toBe(0)
		end)

		t.it("own the trail of the star map", function()
			local p = Profile.new()
			local count = Explore.mapCount
			Explore.mapCount = function()
				return 8, 12
			end
			local reward = Explore.claimMapReward(p, 8)
			Explore.mapCount = count
			t.expect(reward).toEqual({ trail = "stardust" })
			t.expect(p.trails).toEqual({ stardust = true })
		end)
	end)

	t.describe("Bonus", function()
		t.it("counts the book: 1 % an entry, 5 % more for all mutations of a wing", function()
			local p = Profile.new()
			t.expect(Bonus.saved(p)).toBe(0)
			p.book["fire:normal"] = true
			p.book["unknown:normal"] = true
			p.book["fire:unknown"] = true
			t.expect(Bonus.saved(p)).toBeCloseTo(0.01)
			for _, mutation in Catalog.mutationOrder do
				p.book[Bonus.bookKey("fire", mutation)] = true
			end
			t.expect({ Bonus.bookCount(p) }).toEqual({ 5, 1 })
			t.expect(Bonus.saved(p)).toBeCloseTo(0.10)
		end)
		t.it("adds half for each ascension", function()
			local p = Profile.new()
			p.ascension = 3
			p.book["fire:normal"] = true
			t.expect(Bonus.saved(p)).toBeCloseTo(1.51)
		end)
		t.it("limits the live ones and drops broken ones", function()
			local p = Profile.new()
			p.live = { friends = 0.2, weather = 0.25 }
			t.expect(Bonus.live(p)).toBeCloseTo(0.45)
			p.live = { friends = 9, group = 9, weather = 9, other = 9 }
			t.expect(Bonus.live(p)).toBeCloseTo(0.65)
			p.live = { friends = NAN, group = -1, weather = "x" }
			t.expect(Bonus.live(p)).toBe(0)
			p.live = nil
			t.expect(Bonus.live(p)).toBe(0)
		end)
	end)

	t.describe("Coins", function()
		local function rich()
			local p = Profile.new()
			p.wings[1] = wing("w1", "crystal_wings") -- x8
			p.auras = { { id = "a1", auraType = "storm_aura" } } -- x2
			p.equippedAura = "a1"
			p.passes.coins2x = true
			p.ascension = 1
			p.live = { friends = 0.1, group = 0.1 }
			return p
		end

		t.it("multiply as wing x aura x pass x saved x live", function()
			t.expect(Rules.coinMultiplier(rich())).toBeCloseTo(8 * 2 * 2 * 1.5 * 1.2)
		end)

		t.it("do not take friends into packs and offline pay", function()
			local p = rich()
			local alone = Bonus.lasting(p)
			t.expect(Rules.coinPackAmount(p, "small")).toBe(Rules.coinPackAmount(alone, "small"))
			Rules.markLeft(p, NOW)
			t.expect(p.leftRate).toBeCloseTo(Rules.meditationRate(alone))
			t.expect(p.live.friends).toBe(0.1)
		end)

		t.it("come through earn, which also counts them", function()
			local p = Profile.new()
			t.expect(Rules.earn(p, 50)).toBe(50)
			p.coins -= 20
			t.expect(Rules.earn(p, 5)).toBe(5)
			t.expect({ p.coins, p.earned }).toEqual({ 35, 55 })
			for _, bad in { 0, -5, NAN, math.huge, "5", false } do
				t.expect(Rules.earn(p, bad)).toBe(0)
			end
			t.expect({ p.coins, p.earned }).toEqual({ 35, 55 })
		end)

		t.it("are counted as earned from every source", function()
			local function check(name, act)
				local p = Profile.new()
				act(p)
				if not (p.coins > 0 and p.earned == p.coins) then
					error(`{name}: {p.coins} Coins, {p.earned} earned`, 0)
				end
			end
			check("sale", function(p)
				p.minerals.quartz = 5
				Rules.sellAll(p)
			end)
			check("guardian", function(p)
				Rules.grantBossRewards(p, "crystal_golem", { share = 1, players = 1, eligible = true }, 0.99, 0)
			end)
			check("chest", function(p)
				Rules.openChest(p, "x", "crystal", NOW)
			end)
			check("meditation", Rules.meditateCoins)
			check("offline", function(p)
				Rules.markLeft(p, NOW)
				Rules.offlinePay(p, NOW + 6000)
			end)
			check("vault", function(p)
				Explore.openVault(p, NOW)
			end)
		end)

		t.it("of a pack bought with Robux are not earned, also after they were saved", function()
			local p = Profile.new()
			Rules.earn(p, 10)
			local paid = Rules.applyReceipt(p, "r1", "small", NOW)
			t.expect({ p.coins, p.earned }).toEqual({ 10 + paid, 10 })
			p = Profile.reconcile(Profile.toSave(p), NOW)
			t.expect({ p.coins, p.earned }).toEqual({ 10 + paid, 10 })
		end)

		t.it("are added nowhere else than by Rules.earn and Rules.refund", function()
			for _, folder in { "src/shared", "src/server", "src/client" } do
				for _, name in fs.readDir(folder) do
					local _, count = string.gsub(fs.readFile(folder .. "/" .. name), "coins%s*%+=", "")
					t.expect(`{name} {count}`).toBe(`{name} {if name == "Rules.luau" then 2 else 0}`)
				end
			end
		end)
	end)

	t.describe("Defeated guardians", function()
		t.it("count for those who did their share", function()
			local p = Profile.new()
			Rules.grantBossRewards(p, "crystal_golem", { share = 1, players = 1, eligible = true }, 0.99, 0)
			Rules.grantBossRewards(p, "crystal_golem", { share = 0.01, players = 2, eligible = false }, 0.99, 0)
			t.expect(p.defeated).toEqual({ crystal_golem = 1 })
			t.expect(p.defeatedSince).toEqual({ crystal_golem = 1 })
		end)
	end)
end
