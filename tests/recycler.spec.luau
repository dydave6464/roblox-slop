-- The rules of the Star Recycler and of the Fortune Wings.
local Book = require("../src/shared/Book")
local Bonus = require("../src/shared/Bonus")
local Catalog = require("../src/shared/Catalog")
local Economy = require("../src/shared/Economy")
local Explore = require("../src/shared/Explore")
local Families = require("../src/shared/Families")
local GunRules = require("../src/shared/GunRules")
local Layout = require("../src/shared/Layout")
local Profile = require("../src/shared/Profile")
local Recycler = require("../src/shared/Recycler")
local Rewards = require("../src/shared/Rewards")
local Rules = require("../src/shared/Rules")
local Spins = require("../src/shared/Spins")
local Storage = require("../src/shared/Storage")

local DAY = 20000
local NOW = DAY * 86400 + 500

local function give(p, wingType, mutation, stars, mark)
	local wing: any = { id = "w" .. p.nextItemId, wingType = wingType, mutation = mutation or "normal", stars = stars or 0 }
	if mark then
		wing[mark] = true
	end
	p.nextItemId += 1
	table.insert(p.wings, wing)
	return wing
end

-- Wears Diamond Wings; the strongest of other guns fill the weapon slots, so shards and the like are free.
local function player()
	local p = Profile.new()
	p.equippedWing = give(p, "diamond").id
	give(p, "void")
	give(p, "solar")
	return p
end

local function unlock(p, upTo)
	for _, id in Catalog.planetOrder do
		p.unlocked[id] = true
		if id == upTo then
			break
		end
	end
	p.reached = Catalog.planets[upTo].order
end

local function rollOf(id)
	local sum = 0
	for _, prize in Recycler.prizes do
		if prize.id == id then
			return (sum + 0.5) / 100
		end
		sum += prize.chance
	end
	error("no prize " .. id)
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

return function(t)
	t.describe("Stardust", function()
		t.it("goes by rarity, stars and mutation", function()
			local p = player()
			for wingType, dust in { shard = 2, crystal_wings = 4, geode = 15, diamond = 60 } do
				t.expect(Recycler.dust(p, { wingType = wingType, mutation = "normal", stars = 0 })).toBe(dust)
				t.expect(Recycler.dust(p, { wingType = wingType, mutation = "normal", stars = 2 })).toBe(dust * 9)
				t.expect(Recycler.dust(p, { wingType = wingType, mutation = "shiny", stars = 0 })).toBe(dust * 2)
				t.expect(Recycler.dust(p, { wingType = wingType, mutation = "corrupted", stars = 1 })).toBe(dust * 6)
			end
		end)
		t.it("is half for a planet more than one below the highest", function()
			local p = player()
			unlock(p, "volcanic")
			t.expect(Recycler.dust(p, { wingType = "shard", mutation = "normal" })).toBe(2)
			unlock(p, "frozen")
			t.expect(Recycler.dust(p, { wingType = "shard", mutation = "normal" })).toBe(1)
			t.expect(Recycler.dust(p, { wingType = "geode", mutation = "normal" })).toBe(7)
			t.expect(Recycler.dust(p, { wingType = "geode", mutation = "shiny" })).toBe(15)
			t.expect(Recycler.dust(p, { wingType = "ember", mutation = "normal" })).toBe(2)
		end)
		t.it("comes for won wings only", function()
			local p = player()
			local expected = {}
			local function add(problem, ...)
				expected[give(p, ...).id] = problem
			end
			for _ = 1, 2 do
				add("made", "mechanical")
				add("made", "advanced_mechanical")
				add("made", "galaxy")
				add("made", "ancient_shard")
				add("made", "starter")
				add("exclusive", "nebula")
				add("exclusive", "pathfinder")
				add("exclusive", "fortune")
				add("bought", "crystal_wings", "shiny", 0, "bought")
				add("traded", "inferno", "normal", 0, "traded")
				add("none", "prismatic") -- evolved from a won one
				add("none", "shard")
			end
			add("last", "ember")
			local known = Recycler.wings(p)
			for id, problem in expected do
				t.expect(known[id].problem or "none").toBe(problem)
			end
		end)
		t.it("takes no wing that is in use", function()
			local p = player()
			local shown, slot, free = give(p, "shard"), give(p, "shard"), give(p, "shard")
			p.plot["1"], p.gunSlots["2"] = shown.id, slot.id
			local known = Recycler.wings(p)
			t.expect(known[p.equippedWing].problem).toBe("equipped")
			t.expect(known[shown.id].problem).toBe("displayed")
			t.expect(known[slot.id].problem).toBe("slot")
			t.expect(known[free.id].problem).toBeNil()
		end)
		t.it("puts all in or none, and leaves one of each kind", function()
			local p = player()
			local a, b, c = give(p, "shard"), give(p, "shard"), give(p, "shard", "shiny")
			local before = copy(p)
			local function refused(ids, reason)
				t.expect({ Recycler.put(p, ids) }).toEqual({ nil, reason })
				t.expect(p).toEqual(before)
			end
			refused({ a.id, b.id, c.id }, "last")
			refused({ a.id, a.id }, "bad_request")
			refused({ a.id, "w999" }, "not_owned")
			refused({ a.id, p.equippedWing }, "equipped")
			for _, bad in { "w1", 5, {}, { 5 }, { a = a.id }, { a.id, x = b.id }, { [2] = a.id } } do
				refused(bad, "bad_request")
			end
			refused(nil, "bad_request")
			t.expect(Recycler.put(p, { a.id, c.id })).toEqual({ count = 2, dust = 6 })
			t.expect(p.recycler.dust).toBe(6)
			t.expect(#p.wings).toBe(#before.wings - 2)
			t.expect(Rules.findWing(p, b.id)).toBe(b)
		end)
		t.it("chooses spare ones that nobody misses", function()
			local p = player()
			for _ = 1, 3 do
				give(p, "shard")
				give(p, "geode")
				give(p, "inferno") -- as good as the worn one
			end
			local mutated, starred = give(p, "shard", "shiny"), give(p, "shard", "normal", 1)
			local ids = Recycler.spare(p)
			t.expect(#ids).toBe(3)
			for _, id in ids do
				t.expect(id ~= mutated.id and id ~= starred.id and Rules.findWing(p, id).wingType == "shard").toBe(true)
			end
			t.expect(Recycler.put(p, ids)).toEqual({ count = 3, dust = 6 })
			t.expect(Recycler.spare(Profile.new())).toEqual({})
		end)
	end)

	t.describe("What was bought", function()
		t.it("keeps its mark from the Nomad on, through the laboratory and the save", function()
			local p = player()
			p.coins = 1e30
			local offer
			for seed = 1, 500 do
				local one = Explore.nomadStock(seed)
				offer = if one.wingType == "crystal_wings" then one else offer
			end
			local _, _, wing = Explore.nomadBuy(p, offer, "visit", 0.5)
			t.expect(wing.bought).toBe(true)
			local a, b = give(p, "crystal_wings"), give(p, "crystal_wings")
			local kept = Rules.combine(p, { a.id, wing.id, b.id }, a.id)
			t.expect(kept.bought).toBe(true)
			p.materials.golem_core, p.minerals.glowing_crystal = 5, 20
			t.expect(Rules.evolve(p, kept.id).wingType).toBe("prismatic")
			local loaded = Rules.findWing(Profile.reconcile(copy(p), NOW), kept.id)
			t.expect(loaded.bought).toBe(true)
			give(p, "prismatic")
			t.expect(Recycler.wings(p)[kept.id].problem).toBe("bought")
		end)
		t.it("keeps its mark also when a friend gives it back", function()
			local p, friend = player(), player()
			give(p, "crystal_wings")
			local id = give(p, "crystal_wings", "shiny", 0, "bought").id
			t.expect(Rules.swapTrade(p, friend, { { kind = "wing", id = id } }, {}, 1, 2)).toBe(true)
			local there = friend.wings[#friend.wings]
			t.expect(Recycler.wings(friend)[there.id].problem).toBe("bought")
			t.expect(Rules.swapTrade(friend, p, { { kind = "wing", id = there.id } }, {}, 2, 1)).toBe(true)
			local back = p.wings[#p.wings]
			t.expect(back.traded).toBeNil() -- his own again
			t.expect(Recycler.wings(p)[back.id].problem).toBe("bought")
		end)
		t.it("is not needed for a won wing of a friend: the mark of the trade keeps it out", function()
			local p, friend = player(), player()
			local id = give(friend, "shard").id
			give(p, "shard")
			t.expect(Rules.swapTrade(friend, p, { { kind = "wing", id = id } }, {}, 2, 1)).toBe(true)
			t.expect(Recycler.wings(p)[p.wings[#p.wings].id].problem).toBe("traded")
		end)
		t.it("is not on won ones", function()
			local p = player()
			local a, b, c = give(p, "shard"), give(p, "shard"), give(p, "shard")
			t.expect(Rules.combine(p, { a.id, b.id, c.id }, a.id).bought).toBeNil()
			t.expect(Profile.reconcile({ wings = { { id = "w1", wingType = "shard", mutation = "normal", stars = 0, bought = "x" } } }, NOW).wings[1].bought).toBeNil()
		end)
	end)

	t.describe("The wheel", function()
		t.it("has chances that make 100, in whole numbers", function()
			local sum = 0
			for _, prize in Recycler.prizes do
				t.expect(prize.chance % 1).toBe(0)
				sum += prize.chance
			end
			t.expect(sum).toBe(100)
			t.expect(Recycler.prizes[#Recycler.prizes].id).toBe("fortune")
		end)
		t.it("draws the chances that it shows, in a million draws", function()
			local state, count, draws = 12345, {}, 1e6
			for _ = 1, draws do
				state = (state * 48271) % 2147483647
				local id = Recycler.draw(state / 2147483647).id
				count[id] = (count[id] or 0) + 1
			end
			for _, prize in Recycler.prizes do
				local share = prize.chance / 100
				local spread = 5 * math.sqrt(share * (1 - share) / draws) -- five standard deviations
				t.expect((count[prize.id] or 0) / draws).toBeCloseTo(share, spread)
			end
		end)
		t.it("draws every prize at its edges", function()
			local sum = 0
			for _, prize in Recycler.prizes do
				t.expect(Recycler.draw(sum / 100).id).toBe(prize.id)
				sum += prize.chance
				t.expect(Recycler.draw(sum / 100 - 1e-9).id).toBe(prize.id)
			end
		end)
		t.it("gives what it says", function()
			for _, planetId in { "crystal", "celestial" } do
				for _, prize in Recycler.prizes do
					local p = player()
					unlock(p, planetId)
					p.live = { friends = 0.3 }
					p.recycler.dust = 10
					local M = Economy.activePerMinute(Bonus.lasting(p))
					local before, words = copy(p), Recycler.text(p, prize)
					local result = Recycler.spin(p, NOW, rollOf(prize.id), 0.1, 0.1)
					t.expect(result.prize).toBe(prize.id)
					t.expect(p.recycler.dust).toBe(0)
					local given = result.given
					if prize.id == "wing" then
						t.expect(words).toBe((string.gsub(Rewards.guardianText(before), " Wings or ", " or ")))
						t.expect(given.wing.mutation ~= "normal").toBe(true)
						t.expect(string.find(words, (string.gsub(Catalog.wings[given.wing.wingType].name, " Wings$", "")), 1, true) ~= nil).toBe(true)
					else
						t.expect(Rewards.text(given)).toBe(words)
					end
					t.expect(p.coins - before.coins).toBe(if prize.id == "coins" then math.floor(3 * M) elseif prize.id == "more_coins" then math.floor(10 * M) else 0)
					t.expect(p.auraPoints).toBe(if prize.id == "aura" then 20 else 0)
					t.expect(p.energy[planetId] or 0).toBe(if prize.id == "energy" then 3 else 0)
					t.expect(p.fragments[planetId] or 0).toBe(if prize.id == "fragment" then 1 else 0)
					t.expect(#p.wings - #before.wings).toBe(if prize.id == "wing" or prize.id == "fortune" then 1 else 0)
				end
			end
		end)
	end)

	t.describe("Spins", function()
		t.it("are ten a day out of Stardust, and those of events on top, used first", function()
			local p = player()
			p.recycler.dust = 1000
			Spins.give(p, 3, "leviathan")
			t.expect({ Recycler.spins(p, NOW) }).toEqual({ 3, 10 })
			for n = 1, 13 do
				t.expect(Recycler.spin(p, NOW, 0, 0, 0) ~= nil).toBe(true)
				t.expect(p.spins).toBe(math.max(3 - n, 0))
			end
			t.expect(p.recycler.dust).toBe(900)
			t.expect({ Recycler.spin(p, NOW, 0, 0, 0) }).toEqual({ nil, "day_over" })
			t.expect({ Recycler.swap(p, NOW) }).toEqual({ nil, "day_over" })
			t.expect(Recycler.leftToday(p, NOW - 86400)).toBe(0) -- a clock that runs back
			Spins.give(p, 1, "star_heart")
			t.expect(Recycler.spin(p, NOW, 0, 0, 0) ~= nil).toBe(true)
			t.expect({ Recycler.spins(p, NOW + 86400) }).toEqual({ 0, 10 })
			t.expect(Recycler.spin(p, NOW + 86400, 0, 0, 0) ~= nil).toBe(true)
			t.expect(p.recycler.used).toBe(1)
		end)
		t.it("need ten Stardust, and change nothing without them", function()
			local p = player()
			p.recycler.dust = 9
			local before = copy(p)
			t.expect({ Recycler.spin(p, NOW, 0, 0, 0) }).toEqual({ nil, "no_spins" })
			t.expect({ Recycler.swap(p, NOW) }).toEqual({ nil, "no_spins" })
			t.expect(p).toEqual(before)
		end)
		t.it("are swapped for a fixed reward where the wheel is not allowed", function()
			local p = player()
			p.recycler.dust, p.recycler.dry = 25, 7
			local M = Economy.activePerMinute(p)
			local result = Recycler.swap(p, NOW)
			t.expect(result.given.coins).toBe(math.floor(4 * M))
			t.expect(p.auraPoints).toBe(20)
			t.expect(p.recycler).toEqual({ dust = 15, day = DAY, used = 1, dry = 7 })
		end)
	end)

	t.describe("A full wing storage", function()
		-- waiting: the kinds of the wings that wait already
		local function full(count, waiting)
			local p = player()
			while #p.wings < Rules.wingLimit(p) do
				give(p, "shard")
			end
			p.plot["1"], p.gunSlots["2"] = p.wings[10].id, p.wings[11].id
			for _, wingType in waiting do
				table.insert(p.waiting, { wingType = wingType, mutation = "normal", stars = 0 })
			end
			Spins.give(p, count, "leviathan")
			return p
		end
		local function ten(wingType, first)
			local out = table.create(10, wingType)
			out[4] = first or wingType
			return out
		end
		t.it("stops no spin: twenty of them go, also with ten wings that wait", function()
			local p = full(20, ten("shard"))
			local wings = copy(p.wings)
			for n = 1, 20 do
				t.expect(Recycler.spin(p, NOW, (n - 1) / 20, 0.1, 0.1) ~= nil).toBe(true)
			end
			t.expect({ p.spins, #p.waiting }).toEqual({ 0, 10 })
			for i, wing in wings do -- nothing of his own is gone
				t.expect(p.wings[i]).toEqual(wing)
			end
		end)
		t.it("lets a guardian's wing wait with its sure mutation, and it comes in when there is room", function()
			for roll = 0, 0.99, 0.33 do
				local p = full(1, {})
				local sure = Rewards.guardianWing(p, 0.1, roll)
				local wings = copy(p.wings)
				local given = Recycler.spin(p, NOW, rollOf("wing"), 0.1, roll).given
				t.expect({ given.waits, given.gone, given.sold }).toEqual({ true })
				t.expect({ given.wing.wingType, given.wing.mutation }).toEqual({ sure.wingType, sure.mutation })
				t.expect(sure.mutation ~= "normal").toBe(true)
				t.expect(p.wings).toEqual(wings)
				p = Profile.reconcile(copy(p), NOW)
				t.expect(p.waiting).toEqual({ { wingType = sure.wingType, mutation = sure.mutation, stars = 0 } })
				t.expect(Recycler.put(p, { p.wings[20].id }) ~= nil).toBe(true)
				t.expect(#Storage.deliver(p)).toBe(1)
				t.expect({ #p.waiting, p.wings[#p.wings].mutation }).toEqual({ 0, sure.mutation })
				t.expect(Recycler.wings(p)[p.wings[#p.wings].id].problem).toBeNil() -- won, so it may go in
			end
		end)
		t.it("puts a guardian's wing in when there is room, and nothing waits", function()
			local p = player()
			Spins.give(p, 1, "leviathan")
			local given = Recycler.spin(p, NOW, rollOf("wing"), 0.1, 0.1).given
			t.expect({ given.waits, given.gone, given.sold }).toEqual({})
			t.expect(p.wings[#p.wings]).toBe(given.wing)
		end)
		t.it("sells the cheapest that waits when ten do, and says which and for how much", function()
			local p = full(1, ten("diamond", "shard"))
			local wings, coins = copy(p.wings), p.coins
			local given = Recycler.spin(p, NOW, rollOf("wing"), 0.1, 0.1).given
			t.expect({ given.waits, given.sold }).toEqual({ true })
			t.expect(given.gone.wing).toEqual({ wingType = "shard", mutation = "normal", stars = 0 })
			t.expect(given.gone.coins > 0).toBe(true)
			t.expect(p.coins - coins).toBe(given.gone.coins)
			t.expect({ #p.waiting, p.waiting[10] == given.wing }).toEqual({ 10, true })
			t.expect(p.wings).toEqual(wings)
			t.expect({ p.equippedWing, p.plot["1"], p.gunSlots["2"] }).toEqual({ wings[2].id, wings[10].id, wings[11].id })
		end)
		t.it("sells the won wing itself when it is the cheapest", function()
			local p = full(1, ten("diamond"))
			local wings, waiting, coins = copy(p.wings), copy(p.waiting), p.coins
			local given = Recycler.spin(p, NOW, rollOf("wing"), 0.1, 0.1).given
			t.expect({ given.waits == true, given.gone }).toEqual({ false })
			t.expect(given.wing.wingType).toBe("shard")
			t.expect(given.sold > 0).toBe(true)
			t.expect(p.coins - coins).toBe(given.sold)
			t.expect({ p.wings, p.waiting }).toEqual({ wings, waiting })
		end)
		t.it("takes the Fortune Wings in all the same, once and grown", function()
			local p = full(2, ten("shard"))
			unlock(p, "toxic")
			local given = Recycler.spin(p, NOW, 0.999, 0, 0).given
			t.expect({ given.waits, given.gone, given.sold }).toEqual({})
			t.expect({ #p.wings, #p.waiting }).toEqual({ Rules.wingLimit(p) + 1, 10 })
			t.expect(Rules.findWing(p, given.wing.id)).toBe(given.wing)
			t.expect({ given.wing.mutation, given.wing.stars }).toEqual({ "normal", 0 })
			t.expect(Rules.wingStats(given.wing).coinMult).toBe(Catalog.wings.blight.coinMult)
			t.expect(Recycler.spin(p, NOW, 0.999, 0, 0).given.fragments).toBe(3)
			local loaded = Profile.reconcile(copy(p), NOW)
			t.expect(#loaded.wings).toBe(#p.wings)
		end)
	end)

	t.describe("Fortune Wings", function()
		t.it("come with the 80th spin at the latest, and then the count ends", function()
			local p = player()
			for n = 1, 79 do
				t.expect(Recycler.sureIn(p)).toBe(81 - n)
				Spins.give(p, 1, "leviathan")
				t.expect(Recycler.spin(p, NOW, 0, 0, 0).prize).toBe("coins")
			end
			t.expect(Recycler.sureIn(p)).toBe(1)
			Spins.give(p, 1, "leviathan")
			t.expect(Recycler.spin(p, NOW, 0, 0, 0).prize).toBe("fortune")
			t.expect(Recycler.hasFortune(p)).toBe(true)
			t.expect(Recycler.sureIn(p)).toBeNil()
			Spins.give(p, 1, "leviathan")
			t.expect(Recycler.spin(p, NOW, 0, 0, 0).prize).toBe("coins")
			t.expect(p.recycler.dry).toBe(0)
		end)
		t.it("come once; then three fragments take their place", function()
			local p = player()
			Spins.give(p, 2, "leviathan")
			t.expect(Recycler.spin(p, NOW, 0.999, 0, 0).given.wing.wingType).toBe("fortune")
			local wings = #p.wings
			t.expect(Recycler.text(p, Recycler.prizes[7])).toBe("3 Crystal blueprint fragments")
			t.expect(Recycler.spin(p, NOW, 0.999, 0, 0).given.fragments).toBe(3)
			t.expect(#p.wings).toBe(wings)
		end)
		t.it("are as strong as the legendary wing of the highest planet, and grow with it", function()
			local p = player()
			Spins.give(p, 1, "leviathan")
			local wing = Recycler.spin(p, NOW, 0.999, 0, 0).given.wing
			local ids = { "geode", "magma", "glacier", "blight", "eclipse" }
			for i, planetId in Catalog.planetOrder do
				if i > 1 then
					p.coins = Catalog.planets[planetId].unlockCost
					t.expect(Rules.unlockPlanet(p, planetId)).toBe(true)
				end
				local like = Rules.wingStats({ wingType = ids[i], mutation = "normal", stars = 0 })
				t.expect(Rules.wingStats(wing)).toEqual(like)
				t.expect(Rules.wingCoins(p, wing)).toBe(like.coinMult)
			end
			p.unlocked = { crystal = true } -- an ascension
			p = Profile.reconcile(Profile.toSave(p), NOW)
			t.expect(Rules.wingStats(Rules.findWing(p, wing.id)).coinMult).toBe(Catalog.wings.eclipse.coinMult)
		end)
		t.it("won far into the game are strong at once", function()
			local p = player()
			unlock(p, "toxic")
			Spins.give(p, 1, "leviathan")
			t.expect(Rules.wingStats(Recycler.spin(p, NOW, 0.999, 0, 0).given.wing).coinMult).toBe(Catalog.wings.blight.coinMult)
		end)
		t.it("have the numbers of the first planet's legendary wing in the Catalog", function()
			local wing, like = Catalog.wings.fortune, Catalog.wings.geode
			t.expect({ wing.speed, wing.power, wing.coinMult }).toEqual({ like.speed, like.power, like.coinMult })
			for _, grade in { 0, -4, 0 / 0, "x" } do
				t.expect(Rules.wingStats({ wingType = "fortune", mutation = "normal", grade = grade }).coinMult).toBe(25)
			end
			t.expect(Rules.wingStats({ wingType = "fortune", mutation = "normal", grade = 99 }).coinMult).toBe(Catalog.wings.eclipse.coinMult)
		end)
		t.it("cannot be traded, shoot like the stars, and have a page of their own in the book", function()
			local p = player()
			local wing = give(p, "fortune")
			t.expect({ Rules.tradable(p, "wing", wing.id) }).toEqual({ nil, "exclusive" })
			t.expect(GunRules.gunOf("fortune")).toBe("carbine")
			t.expect(Families.of("fortune")).toBeNil()
			local pages = Book.pages(p)
			t.expect(pages[#pages].id).toBe("special")
			t.expect(#pages[#pages].wings).toBe(1)
			t.expect(Book.mutations("fortune")).toEqual({ "normal" })
		end)
		t.it("never have a mutation", function()
			t.expect(Rules.newMutation("fortune", 0.999)).toBe("normal")
		end)
		t.it("come back when an older server has dropped them", function()
			local p = player()
			Spins.give(p, 1, "leviathan")
			Recycler.spin(p, NOW, 0.999, 0, 0)
			for i = #p.wings, 1, -1 do
				if p.wings[i].wingType == "fortune" then
					table.remove(p.wings, i)
				end
			end
			local count = #p.wings
			p = Profile.reconcile(copy(p), NOW)
			t.expect(#p.wings).toBe(count + 1)
			t.expect(p.wings[#p.wings].wingType).toBe("fortune")
			t.expect(#Profile.reconcile(copy(p), NOW).wings).toBe(count + 1)
		end)
	end)

	t.describe("The save", function()
		t.it("starts empty for an old player and is mended when it is broken", function()
			t.expect(Profile.reconcile({ coins = 5 }, NOW).recycler).toEqual({ dust = 0, day = 0, used = 0, dry = 0 })
			t.expect(Profile.reconcile({ recycler = 5 }, NOW).recycler).toEqual({ dust = 0, day = 0, used = 0, dry = 0 })
			local own = Profile.reconcile({ recycler = { dust = 12.5, day = DAY + 90, used = -3, dry = 0 / 0, fortune = "yes" } }, NOW).recycler
			t.expect(own).toEqual({ dust = 12, day = DAY, used = 0, dry = 0 })
		end)
	end)

	t.describe("In the station", function()
		t.it("stands near the laboratory, clear of everything else", function()
			local S = Layout.station
			local own = S.recycler
			local function away(pos)
				return math.sqrt((pos.x - own.pos.x) ^ 2 + (pos.z - own.pos.z) ^ 2)
			end
			t.expect(away(S.shops.lab.pos) < 35).toBe(true)
			for _, shop in S.shops do
				t.expect(away(shop.pos) >= own.radius + 10.5 + 5).toBe(true)
			end
			local a = math.rad(165) -- the trading ring (World)
			t.expect(away({ x = math.cos(a) * 62, z = math.sin(a) * 62 }) >= own.radius + 16).toBe(true)
			t.expect(away(S.ascension.pos) >= own.radius + S.ascension.radius + 5).toBe(true)
			t.expect(away(S.auraZone.center) >= own.radius + S.auraZone.radius + 5).toBe(true)
			for _, gate in S.gates do
				-- not on the way from the pad to a gate, nor in front of it
				local g = math.rad(gate.angle)
				local along, across = own.pos.x * math.cos(g) + own.pos.z * math.sin(g), math.abs(own.pos.x * math.sin(g) - own.pos.z * math.cos(g))
				t.expect(along < 0 or across >= own.radius + 8).toBe(true)
			end
			t.expect(math.sqrt(own.pos.x ^ 2 + own.pos.z ^ 2) + own.radius < 104 - 3).toBe(true) -- the lamps
		end)
	end)
end
