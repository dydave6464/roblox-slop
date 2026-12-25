-- The Store service against the real Data module, a fake DataStore and a fake
-- MarketplaceService. Product and pass ids here are made up for the test.
local Ascension = require("../src/shared/Ascension")
local Catalog = require("../src/shared/Catalog")
local Fakes = require("./helpers/fakes")
local Profile = require("../src/shared/Profile")
local Purchases = require("../src/shared/Purchases")
local Rules = require("../src/shared/Rules")

local GRANTED = "PurchaseGranted"
local NOT_YET = "NotProcessedYet"

local function monetization()
	return {
		packs = {
			small = { id = 101, name = "Small Coin Pack" },
			medium = { id = 0, name = "Medium Coin Pack" },
			large = { id = 103, name = "Large Coin Pack" },
		},
		passes = {
			coins2x = { id = 0, name = "2x Coins" },
			nebula = { id = 202, name = "Nebula Wings" },
		},
	}
end

-- options.loadSeconds: how long each DataStore call takes (the player is then
-- still loading when setup returns); options.owns(passId, world, purchased): the
-- ownership answer (default: what was purchased); options.saved: the stored profile.
local function setup(options)
	options = options or {}
	local w = Fakes.new()
	w.Data.start()
	local events, handlers = {}, {}
	local prompts, ownershipCalls = {}, {}
	local purchased, notes = {}, {}
	local quotes = {}
	local finished, finishedPack
	local marketplace = {
		PromptProductPurchase = function(_self, _player, id)
			if options.promptFails then
				error("cannot prompt")
			end
			table.insert(prompts, id)
		end,
		PromptProductPurchaseFinished = {
			Connect = function(_self, f)
				finishedPack = f
			end,
		},
		PromptGamePassPurchase = function(_self, _player, id)
			table.insert(prompts, id)
		end,
		UserOwnsGamePassAsync = function(_self, _userId, id)
			table.insert(ownershipCalls, id)
			if options.owns then
				return options.owns(id, w, purchased[id] == true)
			end
			return purchased[id] == true
		end,
		PromptGamePassPurchaseFinished = {
			Connect = function(_self, f)
				finished = f
			end,
		},
	}
	local remotes = {
		event = function(name)
			return {
				FireClient = function(_event, _player, text, coins, reason)
					if name == "StoreQuote" then
						table.insert(quotes, { pack = text, coins = coins, reason = reason })
					else
						table.insert(notes, text)
					end
				end,
			}
		end,
		on = function(name, f)
			events[name] = f
		end,
		handle = function(name, f)
			handlers[name] = f
		end,
	}
	local players = {
		GetPlayerByUserId = function(_self, userId)
			for _, p in w.players do
				if p.UserId == userId and p.Parent ~= nil then
					return p
				end
			end
			return nil
		end,
	}
	local Store = w.load("src/server/Store.luau", {
		Remotes = remotes,
		MarketplaceService = marketplace,
		Players = players,
		ReplicatedStorage = { Shared = { Rules = Rules, Purchases = Purchases, Monetization = monetization() } },
	}, {
		Enum = { ProductPurchaseDecision = { PurchaseGranted = GRANTED, NotProcessedYet = NOT_YET } },
	})
	Store.start()
	if options.loadSeconds then
		w.store.latency = function()
			return options.loadSeconds
		end
	end
	if options.saved then
		w.seed(7, options.saved)
	end
	local player = w.join(7)
	w.settle()

	local s = { w = w, Store = Store, player = player, events = events, prompts = prompts }
	s.ownershipCalls = ownershipCalls
	s.marketplace = marketplace
	-- The platform's signal after a real prompt: a completed one is owned.
	function s.finishPass(passId, bought)
		if bought then
			purchased[passId] = true
		end
		finished(player, passId, bought)
	end
	-- The same signal fired by an exploiting client: nothing was bought.
	function s.forge(passId)
		finished(player, passId, true)
	end
	s.notes, s.quotes, s.handlers = notes, quotes, handlers
	-- The end of a pack's prompt, as the platform tells it.
	function s.closePack(bought, productId)
		finishedPack(7, productId or 101, bought)
	end
	-- Presses Buy with the number that the store shows; answers it.
	function s.press(packId)
		w.advance(3) -- past a double click
		local shown = handlers.StoreInfo(s.player).packs[packId or "small"].coins
		events.StoreBuy(s.player, "pack", packId or "small", shown)
		return shown
	end
	function s.profile()
		return w.Data.get(s.player)
	end
	function s.today(packId)
		return Rules.coinPackAmount(s.profile(), packId or "small")
	end
	-- Makes a pack worth much, and with an ascension little again.
	function s.grow()
		local profile = s.profile()
		profile.pickaxe, profile.unlocked[Ascension.planet()] = "plasma", true
		profile.upgrades.backpack = 4
		w.Data.changed(s.player)
	end
	function s.ascend()
		local profile = s.profile()
		profile.coins, profile.unlocked[Ascension.planet()] = 1e40, true
		profile.defeatedSince = { [Catalog.planets[Ascension.planet()].boss] = 1 }
		assert(Ascension.ascend(profile, profile.ascension + 1, w.time()))
		w.Data.changed(s.player)
	end
	-- Coins gained by a receipt.
	function s.paid(purchaseId, productId)
		s.profile().coins = 0 -- a small amount is lost beside those of the last planet
		assert(s.receipt(purchaseId, productId or 101) == GRANTED, "not granted")
		return s.profile().coins
	end
	-- Delivers a receipt without advancing the clock; read `.decision` later.
	function s.deliver(purchaseId, productId, playerId)
		local out = {}
		w.spawn(function()
			out.decision = marketplace.ProcessReceipt({
				PurchaseId = purchaseId,
				ProductId = productId,
				PlayerId = playerId or 7,
			})
		end)
		return out
	end
	-- Runs ProcessReceipt and returns its decision once the save has finished.
	function s.receipt(purchaseId, productId, playerId)
		local out = s.deliver(purchaseId, productId, playerId)
		w.advance(30)
		return out.decision
	end
	return s
end

return function(t)
	t.describe("Store receipts", function()
		t.it("pays once, saves before granting, and grants a repeat", function()
			local s = setup()
			local amount = Rules.coinPackAmount(s.w.Data.get(s.player), "small")
			t.expect(s.receipt("a", 101)).toBe(GRANTED)
			t.expect(s.w.record(7).profile.coins).toBe(amount)
			t.expect(s.receipt("a", 101)).toBe(GRANTED)
			t.expect(s.w.Data.get(s.player).coins).toBe(amount)
		end)

		t.it("never acknowledges a grant that has not been saved", function()
			local s = setup()
			local amount = Rules.coinPackAmount(s.w.Data.get(s.player), "small")
			s.w.store.failAll = true
			t.expect(s.receipt("b", 101)).toBe(NOT_YET)
			-- the retry is a duplicate in memory, but still nothing is stored
			t.expect(s.receipt("b", 101)).toBe(NOT_YET)
			t.expect(s.w.record(7).profile).toBeNil()
			s.w.store.failAll = false
			t.expect(s.receipt("b", 101)).toBe(GRANTED)
			t.expect(s.w.record(7).profile.coins).toBe(amount)
			t.expect(s.w.record(7).profile.receipts.b ~= nil).toBe(true)
		end)

		t.it("refuses unknown products, id 0 and absent players", function()
			local s = setup()
			t.expect(s.receipt("c", 999)).toBe(NOT_YET)
			t.expect(s.receipt("d", 0)).toBe(NOT_YET)
			t.expect(s.receipt("e", 101, 8)).toBe(NOT_YET)
			t.expect(s.w.Data.get(s.player).coins).toBe(0)
		end)

		t.it("returns NotProcessedYet instead of throwing", function()
			local s = setup()
			local decision
			s.w.spawn(function()
				decision = s.marketplace.ProcessReceipt(nil)
			end)
			t.expect(decision).toBe(NOT_YET)
		end)
	end)

	t.describe("Store packs pay at least what was shown", function()
		t.it("although the player has ascended before the receipt", function()
			local s = setup()
			s.grow()
			local shown = s.press()
			t.expect(s.prompts).toEqual({ 101 })
			t.expect(s.quotes).toEqual({ { pack = "small", coins = shown } })
			s.closePack(true)
			s.w.advance(70)
			s.ascend()
			t.expect(s.today() < shown / 100).toBe(true)
			t.expect(s.paid("a")).toBe(shown)
			t.expect(s.profile().purchases).toEqual({ open = {}, bought = {} })
			-- the same receipt again, and a purchase of now
			t.expect(s.paid("a")).toBe(0)
			local now = s.press()
			t.expect(now).toBe(s.today())
			s.closePack(true)
			t.expect(s.paid("b")).toBe(now)
		end)
		t.it("and today's amount when that is more", function()
			local s = setup()
			local shown = s.press()
			s.closePack(true)
			s.grow()
			t.expect(s.today() > shown).toBe(true)
			t.expect(s.paid("a")).toBe(s.today())
		end)
		t.it("in a later visit on another server, days after, also without word of the prompt's end", function()
			for _, told in { true, false } do
				local s = setup()
				s.grow()
				local shown = s.press()
				if told then
					s.closePack(true)
					s.w.advance(61)
					s.ascend()
				end
				s.w.leave(s.player)
				s.w.advance(5)
				local saved = s.w.record(7).profile
				local later = setup({ saved = saved })
				if not told then
					later.ascend()
				end
				later.w.advance(5 * 86400)
				t.expect(later.today() < shown).toBe(true)
				t.expect(later.paid("a")).toBe(shown)
				t.expect(later.paid("a")).toBe(0)
				t.expect(later.w.record(7).profile.purchases).toEqual({ open = {}, bought = {} })
			end
		end)
		t.it("again on the next server when this one could not save it", function()
			local s = setup()
			s.grow()
			local shown = s.press()
			s.closePack(true)
			s.w.advance(400) -- the autosave
			local saved = s.w.record(7).profile
			s.w.store.failAll = true
			t.expect(s.receipt("a", 101)).toBe(NOT_YET)
			local later = setup({ saved = saved })
			t.expect(later.paid("a")).toBe(shown)
		end)
		t.it("for the same pack twice, once each, in the order they were bought", function()
			local s = setup()
			local first = s.press()
			s.closePack(true)
			s.grow()
			local second = s.press()
			s.closePack(true)
			s.w.advance(61)
			s.ascend()
			t.expect(first < second).toBe(true)
			t.expect(s.paid("a")).toBe(math.max(first, s.today()))
			t.expect(s.paid("b")).toBe(second)
			t.expect(s.paid("c")).toBe(s.today())
		end)
		t.it("when the receipt comes before the prompt is closed, and only once then", function()
			local s = setup()
			s.grow()
			local shown = s.press()
			t.expect(s.paid("a")).toBe(math.max(shown, s.today()))
			t.expect(s.Store.isBuying(s.player)).toBe(false)
			s.closePack(true)
			t.expect(s.profile().purchases).toEqual({ open = {}, bought = {} })
			t.expect(s.Store.isBuying(s.player)).toBe(false)
		end)
		t.it("each pack by itself", function()
			local s = setup()
			s.grow()
			local small, large = s.press(), s.press("large")
			s.closePack(false)
			s.closePack(true, 103)
			s.w.advance(61)
			s.ascend()
			t.expect(s.paid("a", 101)).toBe(s.today())
			t.expect(s.paid("b", 103)).toBe(large)
			t.expect(large > small).toBe(true)
		end)
	end)

	t.describe("Store packs that are not bought", function()
		t.it("keep no amount for later", function()
			local s = setup()
			s.grow()
			s.press()
			s.closePack(false)
			t.expect(s.profile().purchases).toEqual({ open = {}, bought = {} })
			s.ascend()
			t.expect(s.paid("a")).toBe(s.today())
		end)
		t.it("are replaced by the next prompt, also after another visit", function()
			local s = setup()
			s.grow()
			s.press()
			s.w.leave(s.player)
			s.w.advance(5)
			local later = setup({ saved = s.w.record(7).profile })
			later.ascend()
			local shown = later.press()
			t.expect(shown).toBe(later.today())
			later.closePack(true)
			t.expect(later.paid("a")).toBe(shown)
		end)
		t.it("cannot be told of without a prompt", function()
			local s = setup()
			s.grow()
			s.closePack(true)
			s.closePack(true, 999)
			t.expect(s.profile().purchases).toEqual({ open = {}, bought = {} })
			t.expect(s.Store.isBuying(s.player)).toBe(false)
			s.press()
			for _ = 1, 5 do
				s.closePack(true) -- one prompt, one purchase
			end
			t.expect(#s.profile().purchases.bought.small).toBe(1)
		end)
		t.it("bank at most three amounts, and stop no purchase that is worth as much today", function()
			local s = setup()
			s.grow()
			local high
			for i = 1, 5 do -- the amount stays the same: no list is in the way
				high = s.press()
				s.closePack(true)
				t.expect(#s.prompts).toBe(i)
				t.expect(#s.profile().purchases.bought.small).toBe(math.min(i, 3))
			end
			t.expect(next(s.profile().purchases.open)).toBeNil()
			t.expect(s.Store.isBuying(s.player)).toBe(true)
			-- worth less than one that waits: the receipts must come first
			s.w.advance(61)
			s.ascend()
			s.press()
			t.expect(#s.prompts).toBe(5)
			t.expect(s.quotes[#s.quotes]).toEqual({ pack = "small", coins = s.today(), reason = "waiting" })
			t.expect(s.Store.isBuying(s.player)).toBe(false)
			t.expect(s.paid("a")).toBe(high)
			local shown = s.press()
			t.expect(#s.prompts).toBe(6)
			s.closePack(true)
			t.expect({ s.paid("b"), s.paid("c"), s.paid("d") }).toEqual({ high, high, shown })
			t.expect(s.profile().purchases).toEqual({ open = {}, bought = {} })
		end)
		t.it("measure a full list by its highest amount, in whatever order they wait", function()
			local p = Profile.new()
			p.purchases.bought.small = { 5, 9, 7 }
			t.expect({ Purchases.isFull(p, "small", 8), Purchases.isFull(p, "small", 9), Purchases.isFull(p, "large", 1) }).toEqual({ true, false, false })
			p.purchases.bought.small = { 5, 9 }
			t.expect(Purchases.isFull(p, "small", 1)).toBe(false)
		end)
		t.it("hold up an ascension until the receipt also when the list was full", function()
			local s = setup()
			for _ = 1, 4 do
				s.press()
				s.closePack(true)
			end
			for i, id in { "a", "b", "c", "d" } do
				s.deliver(id, 101)
				s.w.settle()
				t.expect(s.Store.isBuying(s.player)).toBe(i < 4)
			end
		end)
		t.it("leave nothing behind when the platform cannot prompt", function()
			local s = setup({ promptFails = true })
			s.press()
			t.expect(s.profile().purchases).toEqual({ open = {}, bought = {} })
			t.expect(s.Store.isBuying(s.player)).toBe(false)
			t.expect(#s.w.warnings).toBe(1)
		end)
	end)

	t.describe("The amount the store shows", function()
		t.it("opens no prompt when it is more than the pack is worth by now", function()
			local s = setup()
			s.grow()
			local old = s.handlers.StoreInfo(s.player).packs.small.coins
			s.ascend()
			s.events.StoreBuy(s.player, "pack", "small", old)
			t.expect(#s.prompts).toBe(0)
			t.expect(s.quotes).toEqual({ { pack = "small", coins = s.today(), reason = "changed" } })
			t.expect(s.Store.isBuying(s.player)).toBe(false)
			s.w.advance(0.25) -- as fast as a hand can press: the gap of a prompt is not for this
			s.events.StoreBuy(s.player, "pack", "small", s.quotes[1].coins)
			t.expect(#s.prompts).toBe(1)
		end)
		t.it("is only ever the server's own", function()
			for _, forged in { 0, -1, 1, 0 / 0, "1e99", {}, true } do
				local s = setup()
				s.events.StoreBuy(s.player, "pack", "small", forged)
				t.expect(s.quotes).toEqual({ { pack = "small", coins = s.today() } })
			end
			local s = setup()
			for _, forged in { 1e99, math.huge } do
				s.events.StoreBuy(s.player, "pack", "small", forged)
			end
			t.expect(#s.prompts).toBe(0)
			t.expect(next(s.profile().purchases.open)).toBeNil()
		end)
		t.it("only grows while the prompt is open, and that is what is paid", function()
			local s = setup()
			local first = s.press()
			s.grow()
			s.w.advance(0.25)
			local shown = s.handlers.StoreInfo(s.player).packs.small.coins
			t.expect(shown > first).toBe(true)
			s.w.advance(0.25)
			s.profile().pickaxe, s.profile().unlocked = "rusty", { crystal = true }
			s.profile().upgrades.backpack = 0
			t.expect(s.handlers.StoreInfo(s.player).packs.small.coins).toBe(shown)
			s.w.advance(0.25)
			s.closePack(true)
			t.expect(s.handlers.StoreInfo(s.player).packs.small.coins).toBe(s.today()) -- of the next purchase
			t.expect(s.paid("a")).toBe(shown)
		end)
		t.it("prompts once for a double click", function()
			local s = setup()
			s.press()
			s.events.StoreBuy(s.player, "pack", "small", 0)
			t.expect(#s.prompts).toBe(1)
			t.expect(#s.quotes).toBe(1)
		end)
		t.it("is worked out a few times a second at most, however often a client asks", function()
			local s = setup()
			s.w.advance(3)
			local worked, amount = 0, Rules.coinPackAmount
			Rules.coinPackAmount = function(...)
				worked += 1
				return amount(...)
			end
			local ok, message = pcall(function()
				local first = s.handlers.StoreInfo(s.player)
				local once = worked
				t.expect(first.packs.small.coins).toBe(amount(s.profile(), "small"))
				for _ = 1, 100 do
					t.expect({ s.handlers.StoreInfo(s.player) }).toEqual({ nil, "cooldown" })
				end
				t.expect(worked).toBe(once)
				worked = 0
				for _ = 1, 100 do
					s.events.StoreBuy(s.player, "pack", "small", 0) -- never the amount: opens no prompt
				end
				t.expect(worked > 0 and worked <= 3).toBe(true)
				t.expect(#s.quotes).toBe(1)
				s.w.advance(0.25)
				t.expect(s.handlers.StoreInfo(s.player).packs.small.coins).toBe(first.packs.small.coins)
			end)
			Rules.coinPackAmount = amount
			if not ok then
				error(message, 0)
			end
		end)
	end)

	t.describe("Store.isBuying", function()
		t.it("holds while the prompt is open and until the receipt, with an end", function()
			local s = setup()
			local function buying()
				return s.Store.isBuying(s.player)
			end
			t.expect(buying()).toBe(false)
			s.press()
			s.w.advance(120)
			t.expect(buying()).toBe(true)
			s.closePack(false)
			t.expect(buying()).toBe(false)
			s.press()
			s.closePack(true)
			s.w.advance(50)
			t.expect(buying()).toBe(true)
			s.receipt("a", 101)
			t.expect(buying()).toBe(false)
			s.press()
			s.closePack(true)
			s.w.advance(61)
			t.expect(buying()).toBe(false)
			s.press() -- and its end is never told
			s.w.advance(299)
			t.expect(buying()).toBe(true)
			s.w.advance(2)
			t.expect(buying()).toBe(false)
		end)
		t.it("waits for each of two receipts", function()
			local s = setup()
			for _ = 1, 2 do
				s.press()
				s.closePack(true)
			end
			local out = s.deliver("a", 101)
			s.w.settle()
			t.expect(out.decision).toBe(GRANTED)
			t.expect(s.Store.isBuying(s.player)).toBe(true)
			s.deliver("b", 101)
			s.w.settle()
			t.expect(s.Store.isBuying(s.player)).toBe(false)
		end)
	end)

	t.describe("Purchases in the profile", function()
		t.it("survive saving, and broken ones are dropped", function()
			local p = Profile.new()
			p.purchases = { open = { small = 5e30 }, bought = { large = { 1, 2.5e20 } } }
			local saved = Profile.toSave(p)
			t.expect(Profile.reconcile(Profile.toSave(p)).purchases).toEqual(saved.purchases)
			for _, bad in { 5, "x", { open = 5, bought = "x" }, { open = { small = 0 / 0, [3] = 5, large = -1, medium = math.huge }, bought = { small = 5, large = { "x", 0 / 0, -3 }, [2] = { 5 } } } } do
				t.expect(Profile.reconcile({ purchases = bad }).purchases).toEqual({ open = {}, bought = {} })
			end
			t.expect(Profile.reconcile({ coins = 5 }).purchases).toEqual({ open = {}, bought = {} })
		end)
	end)

	t.describe("Store receipts that arrive early", function()
		t.it("waits for a slow load, then grants and saves", function()
			local s = setup({ loadSeconds = 5 })
			local out = s.deliver("f", 101)
			s.w.advance(30)
			t.expect(out.decision).toBe(GRANTED)
			t.expect(s.w.record(7).profile.receipts.f ~= nil).toBe(true)
		end)

		t.it("gives up when the player leaves during the wait", function()
			local s = setup({ loadSeconds = 20 })
			local out = s.deliver("g", 101)
			s.w.advance(2)
			t.expect(out.decision).toBeNil()
			s.w.leave(s.player)
			s.w.advance(1)
			t.expect(out.decision).toBe(NOT_YET)
		end)

		t.it("gives up after about 30 seconds", function()
			local s = setup({ loadSeconds = 1000 })
			local out = s.deliver("h", 101)
			s.w.advance(29)
			t.expect(out.decision).toBeNil()
			s.w.advance(2)
			t.expect(out.decision).toBe(NOT_YET)
		end)

		t.it("refuses a missing or empty purchase id", function()
			local s = setup()
			t.expect(s.receipt(nil, 101)).toBe(NOT_YET)
			t.expect(s.receipt("", 101)).toBe(NOT_YET)
			t.expect(s.receipt(12, 101)).toBe(NOT_YET)
			t.expect(s.w.Data.get(s.player).coins).toBe(0)
		end)

		t.it("has ProcessReceipt set before anything in start can throw", function()
			local s = setup()
			local marketplace = { PromptGamePassPurchaseFinished = {} }
			local Store = s.w.load("src/server/Store.luau", {
				Remotes = {
					handle = function()
						error("boom")
					end,
				},
				MarketplaceService = marketplace,
				ReplicatedStorage = { Shared = { Rules = Rules, Purchases = Purchases, Monetization = monetization() } },
			}, {})
			t.expect(pcall(Store.start)).toBe(false)
			t.expect(type(marketplace.ProcessReceipt)).toBe("function")
		end)
	end)

	t.describe("Store pass ownership", function()
		local function saved(passes)
			local profile = Profile.new()
			profile.passes = passes
			return profile
		end

		t.it("applies both answers on join", function()
			local yes = setup({
				owns = function()
					return true
				end,
			})
			t.expect(yes.w.Data.get(yes.player).passes.nebula).toBe(true)
			t.expect(yes.w.record(7).profile.passes.nebulaGranted).toBe(true)
			local no = setup({ saved = saved({ nebula = true, nebulaGranted = true }) })
			t.expect(no.w.Data.get(no.player).passes.nebula == true).toBe(false)
		end)

		t.it("keeps a stored pass while the check fails and retries it", function()
			local failing = true
			local s = setup({
				saved = saved({ nebula = true, nebulaGranted = true }),
				owns = function()
					if failing then
						error("503")
					end
					return false
				end,
			})
			s.w.advance(20)
			t.expect(s.w.Data.get(s.player).passes.nebula).toBe(true)
			t.expect(#s.ownershipCalls > 1).toBe(true)
			failing = false
			s.w.advance(120)
			t.expect(s.w.Data.get(s.player).passes.nebula == true).toBe(false)
			local calls = #s.ownershipCalls
			s.w.advance(600)
			t.expect(#s.ownershipCalls).toBe(calls)
		end)

		t.it("stops retrying when the player leaves", function()
			local s = setup({
				owns = function()
					error("503")
				end,
			})
			s.w.leave(s.player)
			s.w.advance(120)
			local calls = #s.ownershipCalls
			s.w.advance(600)
			t.expect(#s.ownershipCalls).toBe(calls)
		end)

		t.it("does not let a slow false answer undo a purchase", function()
			local s = setup({
				owns = function(_id, w, purchased)
					w.wait(5)
					return purchased
				end,
			})
			s.finishPass(202, true)
			s.w.advance(10)
			t.expect(s.w.Data.get(s.player).passes.nebula).toBe(true)
		end)

		t.it("does not let an answer that was asked before a purchase and comes after it take the pass away", function()
			local first = true
			local s = setup({
				owns = function(_id, w, purchased)
					if first then -- the check on join; the one after the purchase is answered at once
						first = false
						w.wait(5)
					end
					return purchased
				end,
			})
			s.finishPass(202, true)
			t.expect(s.w.Data.get(s.player).passes.nebula).toBe(true)
			s.w.advance(10)
			t.expect(s.w.Data.get(s.player).passes.nebula).toBe(true)
			t.expect(s.w.record(7).profile.passes.nebula).toBe(true)
		end)

		t.it("keeps a purchase made while the profile was loading", function()
			local s = setup({ loadSeconds = 5 })
			s.finishPass(202, true)
			s.w.advance(30)
			t.expect(s.w.Data.get(s.player).passes.nebula).toBe(true)
			t.expect(s.w.record(7).profile.passes.nebulaGranted).toBe(true)
		end)

		t.it("saves a pass purchase at once", function()
			local s = setup()
			s.finishPass(202, true)
			s.w.settle()
			t.expect(s.w.record(7).profile.passes.nebula).toBe(true)
			t.expect(s.w.record(7).profile.passes.nebulaGranted).toBe(true)
		end)

		t.it("saves a Nebula wing granted on join at once", function()
			local s = setup({ saved = saved({ nebula = true }) })
			t.expect(s.w.record(7).profile.passes.nebulaGranted).toBe(true)
			t.expect(#s.w.progress).toBe(1)
			t.expect(s.w.progress[1].detail).toEqual({ wingType = "nebula", mutation = "normal", how = "robux" })
		end)

		t.it("does not prompt for an owned pass", function()
			local s = setup()
			s.finishPass(202, true)
			s.events.StoreBuy(s.player, "pass", "nebula")
			t.expect(#s.prompts).toBe(0)
		end)
	end)

	t.describe("Store pass verification", function()
		local REJOIN = "Rejoin to receive your pass"

		local function count(list, value)
			local n = 0
			for _, v in list do
				if v == value then
					n += 1
				end
			end
			return n
		end

		t.it("grants nothing for a forged signal, this visit or the next", function()
			local s = setup()
			s.forge(202)
			s.forge(202)
			s.forge(202)
			s.w.advance(300)
			local profile = s.w.Data.get(s.player)
			t.expect(profile.passes.nebula).toBeNil()
			t.expect(profile.passes.nebulaGranted).toBeNil()
			t.expect(#profile.wings).toBe(1)
			-- one run of checks for three signals: the join check and seven more
			t.expect(#s.ownershipCalls).toBe(8)
			t.expect(count(s.notes, REJOIN)).toBe(1)
			s.w.leave(s.player)
			s.w.advance(5)
			local again = s.w.join(7)
			s.w.settle()
			t.expect(#s.w.Data.get(again).wings).toBe(1)
			t.expect(#s.w.errors).toBe(0)
		end)

		t.it("retries while the platform still answers from its cache", function()
			local stale = true
			local s = setup({
				owns = function(_id, _w, purchased)
					return purchased and not stale
				end,
			})
			s.finishPass(202, true)
			s.w.advance(16)
			t.expect(s.w.Data.get(s.player).passes.nebula).toBeNil()
			stale = false
			s.w.advance(30)
			t.expect(s.w.Data.get(s.player).passes.nebula).toBe(true)
			t.expect(s.w.record(7).profile.passes.nebulaGranted).toBe(true)
			local calls = #s.ownershipCalls
			s.w.advance(600)
			t.expect(#s.ownershipCalls).toBe(calls)
			t.expect(count(s.notes, REJOIN)).toBe(0)
		end)

		t.it("asks on for as long as the player is here for a pass that was prompted here, and says so", function()
			local ON_ITS_WAY, ARRIVED = "Your pass is on its way. This can take a few minutes.", "Your pass has arrived. Thank you!"
			local stale = true
			local s = setup({
				owns = function(_id, _w, purchased)
					return purchased and not stale
				end,
			})
			s.events.StoreBuy(s.player, "pass", "nebula")
			s.finishPass(202, true)
			s.w.advance(6)
			t.expect(#s.notes).toBe(0)
			s.w.advance(1200)
			t.expect({ count(s.notes, ON_ITS_WAY), count(s.notes, REJOIN) }).toEqual({ 1, 0 })
			t.expect(s.w.Data.get(s.player).passes.nebula).toBeNil()
			local calls = #s.ownershipCalls
			s.finishPass(202, true) -- no second run beside it
			s.w.advance(600)
			t.expect(#s.ownershipCalls - calls).toBe(10)
			stale = false
			s.w.advance(61)
			t.expect(s.w.Data.get(s.player).passes.nebula).toBe(true)
			t.expect(count(s.notes, ARRIVED)).toBe(1)
			calls = #s.ownershipCalls
			s.w.advance(600)
			t.expect(#s.ownershipCalls).toBe(calls)
		end)

		t.it("asks on also when a signal came before the prompt and the purchase", function()
			local stale = true
			local s = setup({
				owns = function(_id, _w, purchased)
					return purchased and not stale
				end,
			})
			s.forge(202)
			s.w.advance(20)
			s.events.StoreBuy(s.player, "pass", "nebula")
			s.finishPass(202, true)
			s.w.advance(600)
			t.expect(count(s.notes, REJOIN)).toBe(0)
			stale = false
			s.w.advance(61)
			t.expect(s.w.Data.get(s.player).passes.nebula).toBe(true)
		end)

		t.it("stops asking when the player leaves, and grants nothing for a forged signal after a prompt", function()
			local s = setup()
			s.events.StoreBuy(s.player, "pass", "nebula")
			s.forge(202)
			s.w.advance(1200)
			t.expect(s.w.Data.get(s.player).passes.nebula).toBeNil()
			s.w.leave(s.player)
			local calls = #s.ownershipCalls
			s.w.advance(600)
			t.expect(#s.ownershipCalls).toBe(calls)
			t.expect(#s.w.errors).toBe(0)
		end)

		t.it("retries through failed calls", function()
			local down = true
			local s = setup({
				owns = function(_id, _w, purchased)
					if down and purchased then
						error("503")
					end
					return purchased
				end,
			})
			s.finishPass(202, true)
			s.w.advance(3)
			down = false
			s.w.advance(30)
			t.expect(s.w.Data.get(s.player).passes.nebula).toBe(true)
		end)

		t.it("does not hold up the signal handler and stops when the player leaves", function()
			local s = setup({
				owns = function(_id, w)
					w.wait(1)
					return false
				end,
			})
			s.w.advance(2)
			local calls = #s.ownershipCalls
			s.forge(202) -- returns while the call is still waiting
			s.w.advance(4)
			t.expect(#s.ownershipCalls > calls).toBe(true)
			s.w.leave(s.player)
			calls = #s.ownershipCalls
			s.w.advance(600)
			t.expect(#s.ownershipCalls).toBe(calls)
			t.expect(count(s.notes, REJOIN)).toBe(0)
			t.expect(#s.w.errors).toBe(0)
		end)

		t.it("never removes a recorded pass", function()
			local profile = Profile.new()
			profile.passes = { nebula = true, nebulaGranted = true }
			local joined = false
			local s = setup({
				saved = profile,
				owns = function()
					if not joined then
						error("503")
					end
					return false
				end,
			})
			s.forge(202)
			s.w.advance(1)
			t.expect(s.w.Data.get(s.player).passes.nebula).toBe(true)
		end)
	end)

	t.describe("Store passes", function()
		t.it("prompts only real ids and ignores forged requests", function()
			local s = setup()
			local buy = s.events.StoreBuy
			buy(s.player, "pack", "medium")
			buy(s.player, "pass", "coins2x")
			buy(s.player, "pass", "nope")
			buy(s.player, 5, nil)
			buy(s.player, "pass", { id = 1 })
			t.expect(#s.prompts).toBe(0)
			buy(s.player, "pass", "nebula")
			t.expect(s.prompts[1]).toBe(202)
			-- asking to buy never sets the pass
			t.expect(s.w.Data.get(s.player).passes.nebula).toBeNil()
		end)

		t.it("checks ownership on join only for real ids", function()
			local s = setup()
			t.expect(s.ownershipCalls).toEqual({ 202 })
		end)

		t.it("grants the Nebula wing once across repeated purchases", function()
			local s = setup()
			local profile = s.w.Data.get(s.player)
			s.finishPass(202, false)
			t.expect(#profile.wings).toBe(1)
			s.finishPass(202, true)
			s.finishPass(202, true)
			local nebula = 0
			for _, wing in profile.wings do
				if wing.wingType == "nebula" then
					nebula += 1
				end
			end
			t.expect(nebula).toBe(1)
			t.expect(profile.passes.nebulaGranted).toBe(true)
		end)
	end)
end
