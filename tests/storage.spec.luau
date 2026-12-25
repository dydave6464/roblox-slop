-- Room for wings and auras: waiting wings, selling, auras for Aura points; the rules (shared Storage) and the service
-- (server Storage) with the real Data and Trade.
local Ascension = require("../src/shared/Ascension")
local Bonus = require("../src/shared/Bonus")
local Catalog = require("../src/shared/Catalog")
local Economy = require("../src/shared/Economy")
local Explore = require("../src/shared/Explore")
local Fakes = require("./helpers/fakes")
local GatherPaid = require("../src/shared/GatherPaid")
local LeviathanRules = require("../src/shared/LeviathanRules")
local Profile = require("../src/shared/Profile")
local Rewards = require("../src/shared/Rewards")
local Rules = require("../src/shared/Rules")
local Storage = require("../src/shared/Storage")

local function give(p, wingType, more)
	local wing = { id = "w" .. p.nextItemId, wingType = wingType, mutation = "normal", stars = 0 }
	for key, value in more or {} do
		wing[key] = value
	end
	p.nextItemId += 1
	table.insert(p.wings, wing)
	return wing
end

local function full(wingType, count)
	local p = Profile.new()
	while #p.wings < (count or Rules.wingLimit(p)) do
		give(p, wingType or "shard")
	end
	return p
end

-- far enough that a minute of mining is worth more than a quarter of any shop price
local function rich()
	local p = Profile.new()
	for id in Catalog.planets do
		p.unlocked[id] = true
	end
	p.reached, p.pickaxe = 5, "nova_hammer"
	p.equippedWing = give(p, "seraph").id
	return p
end

local function types(wings)
	local out = {}
	for _, wing in wings do
		table.insert(out, wing.wingType)
	end
	return table.concat(out, " ")
end

return function(t)
	Catalog.constants.aurasTradeable = true -- as they may be again
	t.describe("A won wing", function()
		t.it("goes into the storage while there is room", function()
			local p = full("shard", 59)
			local wing, waits, gone = Storage.win(p, "ember", 0)
			t.expect(p.wings[60] == wing and wing.id ~= nil).toBe(true)
			t.expect({ waits, gone, #p.waiting }).toEqual({ false, nil, 0 })
		end)
		t.it("waits without room, with its mutation, and comes with an id of its own, the oldest first", function()
			local p = full()
			local wing, waits = Storage.win(p, "ember", 0.999)
			t.expect({ wing.wingType, wing.mutation, waits }).toEqual({ "ember", "corrupted", true })
			Storage.win(p, "geode", 0)
			t.expect(types(p.waiting)).toBe("ember geode")
			t.expect(#Storage.deliver(p)).toBe(0)
			table.remove(p.wings)
			t.expect(types(Storage.deliver(p))).toBe("ember")
			t.expect(p.wings[60].mutation).toBe("corrupted")
			t.expect({ #p.wings, #p.waiting }).toEqual({ 60, 1 })
			p.passes.storage = true
			Storage.deliver(p)
			t.expect({ #p.wings, #p.waiting }).toEqual({ 61, 0 })
			local seen = {}
			for _, one in p.wings do
				t.expect(seen[one.id]).toBeNil()
				seen[one.id] = true
			end
		end)
		t.it("sells the cheapest when more than ten would wait", function()
			local p = full()
			for i = 1, 10 do
				Storage.win(p, if i == 4 then "shard" else "ember", 0)
			end
			local coins = p.coins
			local wing, waits, gone = Storage.win(p, "geode", 0)
			t.expect({ wing.wingType, waits, gone.wing.wingType }).toEqual({ "geode", true, "shard" })
			t.expect(#p.waiting).toBe(10)
			t.expect(string.find(types(p.waiting), "shard")).toBeNil()
			t.expect(gone.coins > 0 and p.coins - coins == gone.coins).toBe(true)
			t.expect(p.earned or 0).toBe(0)
			-- the new one itself, when it is the cheapest
			local same, stays, own = Storage.win(p, "shard", 0)
			t.expect({ own.wing == same, stays, #p.waiting }).toEqual({ true, false, 10 })
		end)
		t.it("stays through saving, loading and an ascension; broken entries go", function()
			local p = full()
			Storage.win(p, "ember", 0.9)
			t.expect(Ascension.fields.waiting).toBe("kept")
			t.expect(Profile.reconcile(Profile.toSave(p)).waiting).toEqual({ { wingType = "ember", mutation = "shiny", stars = 0 } })
			p.waiting = { 5, { wingType = 5 }, { wingType = "ember", mutation = 5, stars = 99, id = "w2" } }
			t.expect(Profile.reconcile(p).waiting).toEqual({ { wingType = "ember", mutation = "normal", stars = 3 } })
			p.waiting = "x"
			t.expect(Profile.reconcile(p).waiting).toEqual({})
			p.waiting = nil -- a save from before
			t.expect(Profile.reconcile(p).waiting).toEqual({})
		end)
		t.it("is never lost by the other sources: they refuse and can be asked again", function()
			local p = full()
			p.coins, p.fragments.crystal = 1e30, 5
			t.expect({ Rewards.give(p, { wing = { wingType = "ember", mutation = "shiny" }, minutes = 5 }) }).toEqual({ nil, "inventory_full" } :: any)
			t.expect({ Rules.craft(p, "crystal", 0) }).toEqual({ nil, "inventory_full" } :: any)
			t.expect({ Rules.buyWing(p, "fire", 0) }).toEqual({ nil, "inventory_full" } :: any)
			t.expect({ Explore.nomadBuy(p, { id = "inferno" }, "visit", 0) }).toEqual({ false, "inventory_full" } :: any)
			t.expect(p.coins).toBe(1e30)
			t.expect({ p.fragments.crystal, #p.nomadVisits }).toEqual({ 5, 0 })
			p.passes.nebula = true
			t.expect(Rules.grantNebula(p) ~= nil).toBe(true)
			t.expect(#p.wings).toBe(61)
		end)
	end)

	t.describe("What a wing is sold for", function()
		t.it("is a quarter of the shop price of all wings in it, whatever became of them", function()
			local p = rich()
			local function value(wingType, more)
				return Storage.value(p, give(p, wingType, more))
			end
			t.expect(value("mechanical")).toBe(6250)
			t.expect(value("mechanical", { mutation = "corrupted" })).toBe(6250)
			t.expect(value("mechanical", { stars = 2 })).toBe(9 * 6250)
			t.expect(value("advanced_mechanical", { stars = 1 })).toBe(3 * 6250)
			t.expect(value("solar")).toBe(5e6)
			t.expect(value("galaxy")).toBe(1.25e15)
		end)
		t.it("is a minute of the player's own mining for all others, up to the wing's planet and without live bonuses", function()
			local p = rich()
			p.live = { friends = 0.3 }
			for wingType, planet in { ember = "volcanic", hellfire = "volcanic", ancient_star = "celestial", shard = "crystal", starter = "crystal" } do
				t.expect(Storage.value(p, give(p, wingType, { mutation = "corrupted", stars = 3 }))).toBe(math.floor(Economy.activePerMinute(Bonus.lasting(p), planet)))
			end
			local new = Profile.new()
			t.expect(Storage.value(new, give(new, "seraph"))).toBe(math.floor(Economy.activePerMinute(new)))
		end)
		t.it("is never more than that minute, so that wings kept through an ascension buy no planets", function()
			local p = Profile.new()
			p.reached, p.ascension = 5, 1
			for wingType in Catalog.wings do
				for stars = 0, 3 do
					t.expect(Storage.value(p, give(p, wingType, { stars = stars })) <= Economy.activePerMinute(p)).toBe(true)
				end
			end
		end)
		t.it("does not rise with a wing or an aura that a friend has lent", function()
			for _, case in { { true, false }, { false, true }, { true, true } } do
				for _, own in { false, true } do -- with an own aura beside the lent one, or without
					local p = Profile.new()
					p.unlocked.volcanic, p.reached, p.pickaxe = true, 2, "iron"
					local ember = give(p, "ember")
					p.equippedWing = ember.id
					if own then
						p.equippedAura = Rules.addAura(p, "ember_aura").id
					end
					local before = Storage.value(p, ember)
					if case[1] then
						p.equippedWing = give(p, "seraph", { traded = true }).id
					end
					if case[2] then
						local galaxy = Rules.addAura(p, "galaxy_aura")
						galaxy.traded = true
						p.equippedAura = galaxy.id
					end
					t.expect(Economy.activePerMinute(p) > 2 * before).toBe(true)
					t.expect(Storage.value(p, ember)).toBe(before)
				end
			end
			-- nothing of its own: as if none was worn; and a weak lent one does not make it more
			local p = Profile.new()
			p.wings = {}
			local lent = give(p, "seraph", { traded = true })
			p.equippedWing = lent.id
			local shard = { wingType = "shard", mutation = "normal", stars = 0 }
			local bare = table.clone(p)
			bare.equippedWing = nil
			t.expect(Storage.value(p, shard)).toBe(math.floor(Economy.activePerMinute(bare, "crystal")))
			lent.wingType = "starter"
			give(p, "fire")
			t.expect(Storage.value(p, shard)).toBe(math.floor(Economy.activePerMinute(p, "crystal")))
		end)
		t.it("is less than what was paid for every shop wing, at every stage, also after combining and evolving", function()
			for _, rolls in { 0, 0.9, 0.999 } do
				for wingType, def in Catalog.wings do
					if def.source == "shop" then
						local p = rich()
						p.coins = 1e20
						local before = p.coins
						local ids = {}
						for i = 1, 3 do
							ids[i] = Rules.buyWing(p, wingType, rolls).id
						end
						local wing = Rules.combine(p, ids, ids[1])
						for id, n in Catalog.evolutions[wingType].materials do
							p.materials[id] = n
						end
						for id, n in Catalog.evolutions[wingType].minerals do
							p.minerals[id] = n
						end
						Rules.evolve(p, wing.id)
						local earned = p.earned
						t.expect(Storage.sell(p, wing.id).coins <= 0.75 * def.price).toBe(true)
						t.expect(p.coins < before).toBe(true)
						t.expect(p.earned).toBe(earned) -- it is their own money
					end
				end
			end
		end)
		t.it("is nothing after a trade, also joined with others, given back, or finished at the next loading", function()
			local a, b = rich(), rich()
			local one, aura = give(a, "void"), Rules.addAura(a, "venom_aura")
			local offer = { { kind = "wing", id = one.id }, { kind = "aura", id = aura.id } }
			local _, sideB = Rules.tradeSides(a, b, offer, {})
			local late = Profile.reconcile(Profile.toSave(b))
			Rules.finishTrade(late, sideB)
			late = Profile.reconcile(Profile.toSave(late))
			t.expect(Rules.swapTrade(a, b, offer, {})).toBe(true)
			for _, p in { b, late } do
				local wing = p.wings[#p.wings]
				t.expect({ wing.wingType, Storage.value(p, wing), Storage.asks(p, wing) }).toEqual({ "void", 0, true })
				local coins, points = p.coins, p.auraPoints
				t.expect(Storage.turnAura(p, p.auras[1].id)).toEqual({ auraType = "venom_aura", points = 0 })
				local joined = Rules.combine(p, { give(p, "void").id, wing.id, give(p, "void").id }, "w" .. p.nextItemId - 1)
				t.expect(Storage.sell(p, joined.id).coins).toBe(0)
				t.expect({ p.coins, p.auraPoints }).toEqual({ coins, points })
			end
		end)
	end)

	t.describe("Selling", function()
		t.it("refuses the worn one, one on a cube, the last one, paid and map wings", function()
			local p = Profile.new()
			t.expect({ Storage.sell(p, "w1") }).toEqual({ nil, "equipped" } :: any)
			p.equippedWing = "gone"
			t.expect({ Storage.sell(p, "w1") }).toEqual({ nil, "last" } :: any)
			p.equippedWing = "w1"
			local shown = give(p, "shard")
			Rules.placeWing(p, 1, shown.id)
			t.expect({ Storage.sell(p, shown.id) }).toEqual({ nil, "displayed" } :: any)
			for _, wingType in { "nebula", "pathfinder" } do
				t.expect({ Storage.sell(p, give(p, wingType).id) }).toEqual({ nil, "exclusive" } :: any)
			end
			for _, bad in { "nope", 5, {}, 0 / 0 } :: { any } do
				t.expect({ Storage.sell(p, bad) }).toEqual({ nil, "not_owned" } :: any)
			end
			t.expect({ Storage.sell(p, nil) }).toEqual({ nil, "not_owned" } :: any)
			t.expect({ #p.wings, p.coins }).toEqual({ 4, 0 })
		end)
		t.it("pays, empties a weapon slot and leaves the book as it is", function()
			local p = Profile.new()
			local wing = give(p, "shard")
			p.gunSlots["2"], p.book["shard:normal"] = wing.id, true
			local worth = Storage.value(p, wing)
			t.expect(Storage.sell(p, wing.id)).toEqual({ wingType = "shard", mutation = "normal", coins = worth })
			t.expect({ p.coins, p.earned, #p.wings }).toEqual({ worth, 0, 1 }) -- sold things count for no board
			t.expect(p.gunSlots).toEqual({})
			t.expect(p.book).toEqual({ ["shard:normal"] = true })
			t.expect(Storage.sell(p, wing.id)).toBeNil()
		end)
		t.it("asks first for all but a plain wing that the player has twice and does not use", function()
			local p = Profile.new()
			p.reached = 5
			p.equippedWing = give(p, "phoenix").id
			local function asks(wingType, more)
				return Storage.asks(p, give(p, wingType, more))
			end
			t.expect(asks("shard")).toBe(true) -- the only one
			t.expect(asks("shard")).toBe(false)
			t.expect(asks("shard", { mutation = "shiny" })).toBe(true)
			t.expect(asks("shard", { stars = 1 })).toBe(true)
			t.expect(asks("shard", { traded = true })).toBe(true)
			for _, wingType in { "fire", "frost", "spore", "comet", "advanced_mechanical" } do
				give(p, wingType)
				local first = asks(wingType)
				local def = Catalog.wings[wingType]
				local pays = Rules.wingCoins(p, { wingType = wingType, mutation = "normal", stars = 0 }) >= Rules.wingCoins(p, p.wings[2])
				t.expect(first).toBe(def.rarity ~= "common" or def.evolvedFrom ~= nil or pays)
			end
			t.expect({ asks("comet"), asks("advanced_mechanical") }).toEqual({ true, true })
			local chosen = give(p, "shard")
			t.expect(Storage.asks(p, chosen)).toBe(false)
			p.gunSlots["3"] = chosen.id
			t.expect(Storage.asks(p, chosen)).toBe(true)
		end)
		t.it("of the spare ones never takes one out of a weapon slot", function()
			local p = Profile.new()
			local last
			for _ = 1, 9 do
				last = give(p, "shard")
			end
			p.gunSlots["2"] = last.id
			local slots = {}
			for _, wing in Rules.gunSlots(p) do
				table.insert(slots, wing)
			end
			t.expect(Storage.sellSpare(p, "shard").count).toBe(6)
			for _, wing in slots do
				t.expect(table.find(p.wings, wing) ~= nil).toBe(true)
			end
			t.expect(p.gunSlots["2"]).toBe(last.id)
		end)
		t.it("of the spare ones leaves three that can be joined, and all with stars, mutations, on cubes or in a trade", function()
			local p = Profile.new()
			for _ = 1, 6 do
				give(p, "shard")
			end
			give(p, "shard", { mutation = "shiny" })
			give(p, "shard", { stars = 1 })
			local cube, offered = give(p, "shard"), give(p, "shard")
			give(p, "ember")
			Rules.placeWing(p, 1, cube.id)
			local function held(wing)
				return wing.id == offered.id
			end
			local spare, coins = Storage.spare(p, "shard", held)
			t.expect(#spare).toBe(4)
			t.expect(Storage.sellSpare(p, "shard", held)).toEqual({ wingType = "shard", count = 4, coins = coins })
			t.expect(p.coins).toBe(coins)
			t.expect({ #p.wings, Rules.findWing(p, offered.id) == offered, Rules.findWing(p, cube.id) == cube }).toEqual({ 8, true, true })
			t.expect({ Storage.sellSpare(p, "shard", held) }).toEqual({ nil, "none" } :: any)
			t.expect(p.earned or 0).toBe(0)
			for _, bad in { "nope", 5, {} } :: { any } do
				t.expect({ Storage.sellSpare(p, bad) }).toEqual({ nil, "none" } :: any)
			end
		end)
	end)

	t.describe("Auras for Aura points", function()
		t.it("give a fifth of the price, one that is not sold what the dearest of the tier below gives", function()
			local function points(auraType)
				return Storage.auraPoints({ auraType = auraType })
			end
			t.expect({ points("ember_aura"), points("frost_aura"), points("storm_aura"), points("venom_aura") }).toEqual({ 10, 30, 120, 300 })
			t.expect({ points("solar_aura"), points("void_aura"), points("galaxy_aura"), points("whisper_aura") }).toEqual({ 300, 300, 300, 0 })
			for id, def in Catalog.auras do
				t.expect(def.price == nil or points(id) < def.price / 2).toBe(true)
			end
		end)
		t.it("not for the worn one or the gift of a place", function()
			local p = Profile.new()
			local aura = Rules.addAura(p, "frost_aura")
			p.equippedAura = aura.id
			t.expect({ Storage.turnAura(p, aura.id) }).toEqual({ nil, "equipped" } :: any)
			Explore.claimWhisperAura(p)
			t.expect({ Storage.turnAura(p, p.auras[2].id) }).toEqual({ nil, "exclusive" } :: any)
			t.expect({ Storage.turnAura(p, 5) }).toEqual({ nil, "not_owned" } :: any)
			p.equippedAura = nil
			t.expect(Storage.turnAura(p, aura.id)).toEqual({ auraType = "frost_aura", points = 30 })
			t.expect({ p.auraPoints, #p.auras }).toEqual({ 30, 1 })
		end)
		t.it("come by themselves without room: the new one, or a weaker one that is there twice", function()
			local p = Profile.new()
			for i = 1, 30 do
				Rules.addAura(p, if i <= 28 then "storm_aura" elseif i == 29 then "ember_aura" else "frost_aura")
			end
			local aura, turned = Storage.findAura(p, "ember_aura")
			t.expect({ aura, turned }).toEqual({ nil, { auraType = "ember_aura", points = 10 } } :: any)
			p.equippedAura = p.auras[1].id
			aura, turned = Storage.findAura(p, "galaxy_aura")
			t.expect({ aura.auraType, turned.auraType, turned.points, #p.auras }).toEqual({ "galaxy_aura", "storm_aura", 120, 30 })
			t.expect(Rules.findAura(p, p.equippedAura) ~= nil).toBe(true)
			Explore.claimWhisperAura(p) -- also when there is one too many
			aura, turned = Storage.findAura(p, "void_aura")
			t.expect({ aura.auraType, turned.points, #p.auras }).toEqual({ "void_aura", 240, 30 })
			t.expect(p.auraPoints).toBe(370)
		end)
	end)

	t.describe("The service", function()
		local function setup()
			local w = Fakes.new()
			w.Data.start()
			local place = setmetatable({}, { __sub = function()
				return { Magnitude = 0 }
			end })
			local handlers, act, shown, told = {}, nil, {}, {}
			local Remotes = {
				event = function(name)
					return { FireClient = function(_, player, what)
						if name == "TradeState" then
							shown[player] = what
						elseif name == "Notify" then
							table.insert(told, what)
						end
					end }
				end,
				on = function(_, f)
					act = f
				end,
				handle = function(name, f)
					handlers[name] = f
				end,
			}
			local shared = { Catalog = Catalog, Rules = Rules, Storage = Storage, Rewards = Rewards }
			local siblings: any = { Fights = { planetOf = function() end }, Policy = { tradingAllowed = function()
				return true
			end } }
			local services = { Remotes = Remotes, Siblings = siblings, ReplicatedStorage = { Shared = shared } }
			siblings.Trade = w.load("src/server/Trade.luau", services, { workspace = { GetServerTimeNow = function()
				return w.now
			end } })
			siblings.Storage = w.load("src/server/Storage.luau", services, {})
			w.spawn(siblings.Trade.start)
			siblings.Storage.start()
			local Players, players = w.newPlayer(999).Parent, {}
			function Players.GetPlayerByUserId(_, id)
				return players[id]
			end
			local s = { w = w, told = told, shown = shown, Trade = siblings.Trade }
			function s.join(id, profile)
				w.seed(id, Profile.toSave(profile))
				local player = w.join(id)
				player.DisplayName = "D" .. id
				player.Character = { FindFirstChild = function()
					return { Position = place }
				end }
				players[id] = player
				w.advance(1)
				return player, w.Data.get(player)
			end
			function s.ask(player, name, ...)
				w.advance(0.3)
				return handlers[name](player, ...)
			end
			function s.trade(player, ...)
				w.spawn(act, player, ...)
				w.advance(0.2)
			end
			return s
		end
		t.it("sells, says no to nonsense, and brings a waiting wing in at once", function()
			local s = setup()
			local start = full()
			Storage.win(start, "geode", 0.999)
			local player, p = s.join(1, start)
			t.expect({ #p.wings, #p.waiting }).toEqual({ 60, 1 })
			t.expect({ s.ask(player, "SellWing", nil) }).toEqual({ nil, "not_owned" } :: any)
			t.expect({ s.ask(player, "SellWing", "w1") }).toEqual({ nil, "equipped" } :: any)
			t.expect({ s.ask(player, "SellSpare", {}) }).toEqual({ nil, "none" } :: any)
			t.expect({ s.ask(player, "TurnAura", 7) }).toEqual({ nil, "not_owned" } :: any)
			local sold = s.ask(player, "SellWing", "w2")
			t.expect(sold.coins > 0 and p.coins == sold.coins).toBe(true)
			t.expect({ #p.wings, #p.waiting, p.wings[60].wingType }).toEqual({ 60, 0, "geode" })
			t.expect(s.told).toEqual({ "There is room again: your Corrupted Geode Wings came in." })
			s.w.advance(1)
			t.expect(#s.w.sent[#s.w.sent].profile.waiting).toBe(0)
			t.expect({ s.ask(player, "SellSpare", "shard").count }).toEqual({ 55 })
			t.expect(table.concat(s.w.errors, "; ")).toBe("")
		end)
		t.it("brings waiting wings in at joining, and saves that", function()
			local s = setup()
			local start = full("shard", 58)
			start.waiting = { { wingType = "ember", mutation = "shiny", stars = 0 }, { wingType = "geode", mutation = "normal", stars = 0 }, { wingType = "magma", mutation = "normal", stars = 0 } }
			local player, p = s.join(1, start)
			t.expect({ #p.wings, types(p.waiting) }).toEqual({ 60, "magma" })
			t.expect(s.told).toEqual({ "There is room again: 2 waiting wings came in." })
			s.w.leave(player)
			s.w.advance(5)
			local saved = s.w.record(1).profile
			t.expect({ #saved.wings, types(saved.waiting) }).toEqual({ 60, "magma" })
		end)
		t.it("keeps the Rift Leviathan's wing for whoever leaves and comes back, and brings it in once", function()
			local s = setup()
			local player, p = s.join(1, full())
			local id = "leviathan_1700000000"
			local function win()
				if not GatherPaid.take(p, id) then
					return nil
				end
				local given = LeviathanRules.pay(p, LeviathanRules.reward(p, true, 0, 0, 0.999))
				s.w.Data.changed(player)
				return given
			end
			t.expect(win().waits).toBe(true)
			s.w.advance(1)
			t.expect({ #p.wings, #p.waiting }).toEqual({ 60, 1 })
			local mutation = p.waiting[1].mutation
			local function again()
				s.w.leave(player)
				s.w.advance(5)
				player = s.w.join(1)
				s.w.advance(1)
				p = s.w.Data.get(player)
			end
			again()
			t.expect({ #p.wings, #p.waiting, p.waiting[1].wingType, p.waiting[1].mutation }).toEqual({ 60, 1, "shard", mutation })
			t.expect(win()).toBeNil() -- the event has paid
			t.expect(s.ask(player, "SellWing", "w2").coins > 0).toBe(true)
			t.expect({ #p.wings, #p.waiting, p.wings[60].mutation }).toEqual({ 60, 0, mutation })
			again()
			t.expect(s.ask(player, "SellWing", "w3").coins > 0).toBe(true)
			t.expect({ #p.wings, #p.waiting }).toEqual({ 59, 0 })
			local mutated = 0
			for _, wing in p.wings do
				mutated += if wing.mutation == mutation then 1 else 0
			end
			t.expect(mutated).toBe(1)
			t.expect(#s.told).toBe(1)
			t.expect(table.concat(s.w.errors, "; ")).toBe("")
		end)
		t.it("turns no aura that lies in a trade when a found one needs room", function()
			local s = setup()
			local start = Profile.new()
			start.auras = {}
			for i = 1, 30 do
				Rules.addAura(start, if i <= 2 then "ember_aura" else "storm_aura")
			end
			local a, pa = s.join(1, start)
			local b = s.join(2, Profile.new())
			s.trade(a, "request", 2)
			s.trade(b, "answer", true)
			local offered = {}
			for i = 1, 2 do
				offered[i] = pa.auras[i].id
				s.trade(a, "offer", "aura", offered[i], true)
			end
			local held = s.Trade.heldAura(a)
			local aura, turned = Storage.findAura(pa, "galaxy_aura", held)
			t.expect({ aura.auraType, turned.auraType, #pa.auras }).toEqual({ "galaxy_aura", "storm_aura", 30 })
			t.expect({ Rules.findAura(pa, offered[1]) ~= nil, Rules.findAura(pa, offered[2]) ~= nil }).toEqual({ true, true })
			-- when nothing else can go, the found one does
			for _, one in pa.auras do
				if not held(one) then
					one.auraType = "galaxy_aura"
				end
			end
			aura, turned = Storage.findAura(pa, "void_aura", held)
			t.expect({ aura, turned.auraType, #pa.auras }).toEqual({ nil, "void_aura", 30 } :: any)
			t.expect(s.shown[a].phase ~= "done" and s.shown[a].phase ~= nil).toBe(true)
			t.expect(table.concat(s.w.errors, "; ")).toBe("")
		end)
		t.it("sells nothing that lies in a trade, and the trade goes through beside a sale", function()
			local s = setup()
			local start = full()
			start.waiting = { { wingType = "geode", mutation = "normal", stars = 0 } }
			local aura = Rules.addAura(start, "ember_aura").id
			local a, pa = s.join(1, start)
			local b, pb = s.join(2, Profile.new())
			s.trade(a, "request", 2)
			s.trade(b, "answer", true)
			s.trade(a, "offer", "wing", "w2", true)
			s.trade(a, "offer", "aura", aura, true)
			t.expect({ s.ask(a, "SellWing", "w2") }).toEqual({ nil, "offered" } :: any)
			t.expect({ s.ask(a, "TurnAura", aura) }).toEqual({ nil, "offered" } :: any)
			t.expect(s.ask(a, "SellSpare", "shard").count).toBe(56) -- the offered one is one of the three that stay
			t.expect(Rules.findWing(pa, "w2") ~= nil).toBe(true)
			s.trade(a, "ready", true, s.shown[a].revision)
			s.trade(b, "ready", true, s.shown[b].revision)
			s.w.advance(6)
			s.trade(a, "confirm", s.shown[a].revision)
			s.trade(b, "confirm", s.shown[b].revision)
			s.w.advance(3)
			t.expect(s.shown[a].phase).toBe("done")
			t.expect({ #pa.auras, #pb.auras, types(pb.wings) }).toEqual({ 0, 1, "starter shard" })
			t.expect(s.ask(b, "SellWing", pb.wings[2].id).coins).toBe(0)
			t.expect(table.concat(s.w.errors, "; ")).toBe("")
		end)
	end)

	t.describe("Any order of winning, selling, joining and trading", function()
		t.it("loses no wing, passes no limit and gives no more than was mined for or paid", function()
			local seed = 7
			local function roll(n)
				seed = (seed * 48271) % 2147483647
				return seed % n + 1
			end
			local KINDS = { "shard", "ember", "geode", "mechanical", "fire" }
			for _ = 1, 40 do
				local p, other = full("shard", 50 + roll(10)), Profile.new()
				p.coins = 1e9
				local count = #p.wings
				for _ = 1, 60 do
					local what, wingType = roll(5), KINDS[roll(#KINDS)]
					local coins = p.coins
					if what == 1 then
						local _, _, gone = Storage.win(p, wingType, roll(1000) / 1001)
						count += if gone then 0 else 1
						t.expect(gone == nil or gone.coins > 0).toBe(true)
					elseif what == 2 then
						count -= if Storage.sell(p, p.wings[roll(#p.wings)].id) then 1 else 0
						t.expect(p.coins - coins <= Economy.activePerMinute(p)).toBe(true)
					elseif what == 3 then
						local sold = Storage.sellSpare(p, wingType)
						count -= if sold then sold.count else 0
						t.expect(p.coins - coins <= (if sold then sold.count else 0) * Economy.activePerMinute(p)).toBe(true)
					elseif what == 4 then
						count += if Rules.buyWing(p, wingType, 0) then 1 else 0
					elseif #other.wings < 50 then
						local wing = p.wings[roll(#p.wings)]
						count -= if Rules.swapTrade(p, other, { { kind = "wing", id = wing.id } }, {}) then 1 else 0
					end
					Storage.deliver(p)
					if roll(4) == 1 then
						p = Profile.reconcile(Profile.toSave(p))
					end
					t.expect(#p.wings + #p.waiting).toBe(count)
					t.expect(#p.wings <= 60 and #p.waiting <= 10 and (#p.waiting == 0 or #p.wings == 60)).toBe(true)
					t.expect(Rules.findWing(p, p.equippedWing) ~= nil).toBe(true)
				end
			end
		end)
	end)

	Catalog.constants.aurasTradeable = false
end
