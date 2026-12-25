-- The safe trade saves together with what growth added to the profile: every field survives the way to the store and
-- to the client, a settled or dropped trade touches nothing but the items, and a session ends once for all who listen.
local roblox = require("@lune/roblox")

local Ascension = require("../src/shared/Ascension")
local Boards = require("../src/shared/Boards")
local Book = require("../src/shared/Book")
local Catalog = require("../src/shared/Catalog")
local CodeRules = require("../src/shared/CodeRules")
local Daily = require("../src/shared/Daily")
local Days = require("../src/shared/Days")
local Fakes = require("./helpers/fakes")
local Families = require("../src/shared/Families")
local Format = require("../src/shared/Format")
local Layout = require("../src/shared/Layout")
local PlotIncome = require("../src/shared/PlotIncome")
local Profile = require("../src/shared/Profile")
local Quests = require("../src/shared/Quests")
local Rules = require("../src/shared/Rules")
local SpaceWeather = require("../src/shared/SpaceWeather")

local NOW = 1_700_000_000 -- where the clock of the fakes begins
local LAST = Ascension.planet()
local CODES = { GIFT = { reward = { auraPoints = 50 } } }
local ONLY_SERVERS = { tradePending = true, tradesDone = true, aside = true }

local function half()
	return 0.5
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

-- Somebody far in the game who may ascend, with a finished quest, no daily reward yet, a wing and an aura to trade.
local function rich()
	local p = Profile.new()
	p.coins, p.earned = 1e33, 5e33
	for _, id in Catalog.planetOrder do
		p.unlocked[id], p.discovered[id], p.places[id] = true, true, true
		p.regions[id .. "_region"] = true
	end
	p.reached = 4
	p.defeated, p.defeatedSince = { crystal_golem = 9 }, { [Catalog.planets[LAST].boss] = 1 }
	p.materials, p.fragments, p.minerals, p.energy = { golem_core = 3 }, { crystal = 2 }, { quartz = 5 }, { crystal = 4 }
	p.auraPoints, p.pickaxe, p.upgrades = 77, "plasma", { backpack = 4, blast = 5 }
	p.tracked, p.trail, p.uiSize, p.soundMode = "volcanic", "stardust", 1.1, "musicOff"
	p.trails.stardust, p.debugged, p.portalNews, p.gunsTold = true, true, true, true
	p.mapRewards["8"], p.placeRewards.whisper_aura, p.timers.cave = true, true, NOW - 5
	p.nomadVisits, p.chests, p.drift = { "visit" }, { ["crystal:cave"] = NOW - 5 }, { day = Days.day(NOW), count = 3 }
	p.leftAt, p.leftRate = 0, 0
	p.receipts.r1, p.codes.OLD = NOW - 50, true
	p.passes.coins2x = true
	p.pile = { coins = 7e20, at = NOW - 60 }
	p.firstFlight, p.daily = { fly = true }, { day = Days.day(NOW) - 1, step = 4 }
	p.bookSteps["5"], p.book["fire:normal"], p.book["starter:normal"] = true, true, true
	Quests.refresh(p, 1, NOW, half)
	p.item = Rules.addWing(p, "shard", 0).id -- by a trade: not in the book
	p.plot["1"] = Rules.addWing(p, "fire", 0).id
	p.gunSlots["2"] = p.plot["1"]
	p.equippedWing = Rules.addWing(p, "fire", 0).id
	p.aura = Rules.addAura(p, "ember_aura").id
	p.equippedAura = Rules.addAura(p, "whisper_aura").id
	return p
end

-- The id of the first quest of today, and as done as can be.
local function finished(profile): string
	local id = Quests.view(profile, NOW).daily.quests[1].id
	profile.quests.progress[id] = 1e30
	return id
end

-- Everything of growth that pays once. Returns the quest that was claimed.
local function takeAll(t, profile): string
	local quest = finished(profile)
	t.expect(Ascension.ascend(profile, 1, NOW) ~= nil).toBe(true)
	t.expect(Daily.claim(profile, NOW, half) ~= nil).toBe(true)
	t.expect(CodeRules.redeem(profile, CODES, "gift", NOW) ~= nil).toBe(true)
	t.expect(Quests.claim(profile, quest, half) ~= nil).toBe(true)
	return quest
end

-- None of it is undone, and none is there to take again.
local function tookAll(t, profile, quest: string)
	t.expect(profile.ascension).toBe(1)
	t.expect(profile.trails.comet).toBe(true)
	t.expect(profile.pickaxe).toBe("rusty")
	local before = copy(profile)
	for what, try in {
		ascension = function()
			return Ascension.ascend(profile, 1, NOW)
		end,
		daily = function()
			return Daily.claim(profile, NOW, half)
		end,
		code = function()
			return CodeRules.redeem(profile, CODES, "GIFT", NOW)
		end,
		quest = function()
			return Quests.claim(profile, quest, half)
		end,
	} do
		t.expect(if try() == nil then what else what .. " again").toBe(what)
	end
	t.expect(profile).toEqual(before)
end

-- All but the items, which a trade may move.
local function besidesItems(profile)
	local out = copy(Profile.toSave(profile))
	for _, field in { "wings", "auras", "nextItemId", "tradePending", "tradesDone" } do
		out[field] = nil
	end
	return out
end

local function without(errors)
	return table.concat(errors, "; ")
end

return function(t)
	Catalog.constants.aurasTradeable = true -- as they may be again
	t.describe("Saving, loading and sending", function()
		t.it("keep every field there is, and keep trades and live bonuses where they belong", function()
			local p = rich()
			p.item, p.aura = nil, nil
			takeAll(t, p)
			p.tradesDone = { ["one-trade"] = NOW - 100 }
			p.waiting = { { wingType = "ember", mutation = "shiny", stars = 0 } }
			p.purchases = { open = { small = 5 }, bought = { large = { NOW - 7 } } }
			p.minerals, p.energy, p.pickaxe, p.upgrades = { quartz = 5 }, { crystal = 4 }, "plasma", { backpack = 4, blast = 5 }
			p.unlocked.volcanic, p.defeatedSince = true, { crystal_golem = 2 }
			p.crewNote = 12.5
			p.goalOff = true
			p.crew = { paid = Days.day(NOW), off = true }
			p.spins, p.recycler = 3, { dust = 7, day = 5, used = 2, dry = 9 }
			p.gathered = { "star_heart_1700000000" }
			p.locks = { quartz = true, lava_mineral = false }
			p.aside = { ascension = 1, minerals = { of_a_newer_version = 3 } }
			local fresh = Profile.new()
			for field in Ascension.fields do -- the list of all fields, kept by ascension.spec
				local same = pcall(function()
					t.expect(p[field]).toEqual(fresh[field])
				end)
				if same and field ~= "version" and field ~= "tradePending" and field ~= "live" and field ~= "leftAt" and field ~= "leftRate" then
					error("the profile of this test has nothing in " .. field)
				end
			end
			local w = Fakes.new()
			w.Data.start()
			w.seed(1, copy(Profile.toSave(p)))
			local player = w.join(1)
			w.advance(1)
			local loaded = w.Data.get(player)
			loaded.live.friends, loaded.live.weather = 0.1, 0.25
			loaded.tradePending = { id = "two", with = 2, server = "job-A", gave = {}, got = {} }
			w.Data.changed(player)
			w.advance(1)
			w.spawn(w.Data.saveNow, player)
			w.advance(1)
			local sent, saved = w.sent[#w.sent].profile, w.record(1).profile
			for field in Ascension.fields do
				if field ~= "live" and field ~= "tradePending" then
					t.expect({ field, loaded[field] }).toEqual({ field, p[field] })
				end
				if field ~= "live" then
					t.expect({ field, saved[field] }).toEqual({ field, loaded[field] })
				end
				t.expect({ field, sent[field] }).toEqual({ field, if ONLY_SERVERS[field] then nil else loaded[field] })
			end
			t.expect(saved.live).toBeNil()
			t.expect(sent.live).toEqual({ friends = 0.1, weather = 0.25 })
			t.expect(without(w.errors)).toBe("")
		end)
	end)

	t.describe("A trade whose server dies", function()
		-- Two rich players whose trade (a shard for an ember aura) is saved as pending. `before` and `during` take what
		-- pays once before the first save, or in the moment between it and the swap; `lands`: the save of a after the
		-- swap reaches the store. Returns the world of another server on the same store.
		local function crash(when: string, lands: boolean)
			local w = Fakes.new()
			w.Data.start()
			local players, quests = {}, {}
			for id = 1, 2 do
				w.seed(id, copy(rich()))
				players[id] = w.join(id)
			end
			w.advance(1)
			local a, b = w.Data.get(players[1]), w.Data.get(players[2])
			local function take()
				for id = 1, 2 do
					quests[id] = takeAll(t, w.Data.get(players[id]))
				end
			end
			local function save(id)
				w.spawn(w.Data.saveNow, players[id])
				w.advance(1)
			end
			if when == "before" then
				take()
			end
			local item = Rules.findWing(a, a.item)
			item.traded, item.owner = true, 2 -- b had lent it to a
			local offerA, offerB = { { kind = "wing", id = a.item } }, { { kind = "aura", id = b.aura } }
			local sideA, sideB = Rules.tradeSides(a, b, offerA, offerB)
			local id = w.Data.tradePending(a, 1, sideA, b, 2, sideB)
			save(1)
			save(2)
			if when == "during" then
				take()
				save(1)
				save(2)
			end
			local was = { besidesItems(a), besidesItems(b) }
			t.expect(Rules.swapTrade(a, b, offerA, offerB, 1, 2)).toBe(true)
			w.Data.tradeDone(a, id)
			w.Data.tradeDone(b, id)
			if lands then
				save(1)
			end
			t.expect(without(w.errors)).toBe("")
			local new = Fakes.new({ jobId = "job-B", records = w.store.records })
			new.now = w.now + 601
			new.Data.start()
			return new, was, quests
		end
		local function count(list, key, value)
			local n = 0
			for _, item in list do
				n += if item[key] == value then 1 else 0
			end
			return n
		end
		for _, when in { "before", "during", "during, and auras can't be traded on the next server" } do
			for _, lands in { true, false } do
				t.it(`{if lands then "is settled" else "is taken back"}, and what was taken {when} the saves is neither undone nor paid again`, function()
					local w, was, quests = crash(if when == "before" then when else "during", lands)
					Catalog.constants.aurasTradeable = when == "before" or when == "during"
					for round = 1, 2 do -- the second time from what the first session saved
						for _, id in { 2, 1 } do
							local player = w.join(id)
							w.advance(5)
							local profile = w.Data.get(player)
							t.expect(besidesItems(profile)).toEqual(was[id])
							local gave = if lands then 1 else 0
							t.expect(count(profile.wings, "wingType", "shard")).toBe(if id == 1 then 1 - gave else 1 + gave)
							t.expect(count(profile.auras, "auraType", "ember_aura")).toBe(if id == 1 then 1 + gave else 1 - gave)
							-- the shard is home again and b's own, or still the lent one; the aura is b's, wherever it is
							t.expect({ count(profile.wings, "traded", true), count(profile.wings, "owner", 2) }).toEqual(if id == 1 and not lands then { 1, 1 } else { 0, 0 })
							t.expect({ count(profile.auras, "traded", true), count(profile.auras, "owner", 2) }).toEqual(if id == 1 and lands then { 1, 1 } else { 0, 0 })
							-- a wing by a trade is not in the collection, also after it was settled at the next loading
							t.expect(Book.has(profile, "shard", "normal")).toBe(false)
							t.expect(profile.tradePending).toBeNil()
							tookAll(t, profile, quests[id])
							w.leave(player)
							w.advance(5)
							for _, field in { "ascension", "daily", "codes", "quests", "coins", "auraPoints", "drift", "reached", "book" } do
								t.expect({ round, field, w.record(id).profile[field] }).toEqual({ round, field, was[id][field] })
							end
						end
					end
					Catalog.constants.aurasTradeable = true
					t.expect(without(w.errors)).toBe("")
				end)
			end
		end
	end)

	t.describe("Ascending", function()
		t.it("is refused from the first offer until the trade is over, also while it is saved", function()
			local w = Fakes.new()
			w.Data.start()
			local place = setmetatable({}, { __sub = function()
				return { Magnitude = 0 }
			end })
			local handler, handlers, shown = nil, {}, {}
			local Remotes = {
				event = function(name)
					return { FireClient = function(_, player, state)
						if name == "TradeState" then
							shown[player] = state
						end
					end }
				end,
				on = function(_, f)
					handler = f
				end,
				handle = function(name, f)
					handlers[name] = f
				end,
			}
			local nothing = function()
				return nil
			end
			local siblings = {
				Fights = { planetOf = nothing }, Policy = { tradingAllowed = function()
					return true
				end },
				Travel = { isMoving = nothing }, Rolls = { isRolling = nothing }, Store = { isBuying = nothing },
				Flight = { position = function()
					return place
				end, setReturnPoint = nothing },
			}
			local Players = w.newPlayer(999).Parent
			local players = {}
			function Players.GetPlayerByUserId(_, id)
				return players[id]
			end
			siblings.Trade = w.load("src/server/Trade.luau", {
				Remotes = Remotes, Siblings = siblings, ReplicatedStorage = { Shared = { Catalog = Catalog, Rules = Rules } },
			}, { workspace = { GetServerTimeNow = function()
				return w.now
			end } })
			local shared = { Ascension = Ascension, WaitForChild = function(_, name)
				return if name == "Ascension" then Ascension else nil
			end }
			w.load("src/server/Ascension.luau", {
				CollectionService = { GetTagged = function()
					return { { IsDescendantOf = function()
						return true
					end, GetPivot = function()
						return { Position = place }
					end } }
				end },
				ReplicatedStorage = { WaitForChild = function()
					return shared
				end },
				Remotes = Remotes, Siblings = siblings,
			}, { workspace = {} }).start()
			w.spawn(siblings.Trade.start)
			for id = 1, 2 do
				w.seed(id, copy(rich()))
				local player = w.newPlayer(id)
				player.DisplayName = "D" .. id
				player.GetAttribute, player.SetAttribute = nothing, nothing
				player.Character = { FindFirstChild = function()
					return { Position = place }
				end }
				players[id] = player
				Players.PlayerAdded.Fire(player)
			end
			w.advance(1)
			local a, b = players[1], players[2]
			local function fire(player, ...)
				w.spawn(handler, player, ...)
				w.advance(0.11)
			end
			local function ascend(count)
				w.advance(0.3) -- past the limiter
				return handlers.Ascend(a, count)
			end
			local function refused(phase)
				t.expect(shown[a].phase).toBe(phase)
				t.expect({ ascend(1) }).toEqual({ nil, "trading" })
			end
			fire(a, "request", 2)
			fire(b, "answer", true)
			refused("open")
			fire(a, "offer", "wing", w.Data.get(a).item, true)
			refused("open")
			fire(a, "ready", true, shown[a].revision)
			fire(b, "ready", true, shown[b].revision)
			refused("countdown")
			w.advance(Catalog.constants.tradeCountdown)
			refused("confirm")
			w.store.latency = function()
				return 2
			end
			fire(a, "confirm", shown[a].revision)
			fire(b, "confirm", shown[b].revision)
			refused("saving")
			t.expect(w.Data.get(a).tradePending ~= nil).toBe(true)
			w.advance(10)
			t.expect(shown[a].phase).toBe("done")
			t.expect(w.Data.get(a).ascension).toBe(0)
			t.expect(ascend(1).ascension).toBe(1)
			t.expect(Book.has(w.Data.get(b), "shard", "normal")).toBe(false)
			t.expect(without(w.errors)).toBe("")
		end)
	end)

	t.describe("The end of a session", function()
		-- Data with the real plot income, weather and boards.
		local function server()
			local w = Fakes.new()
			w.of, w.ordered, w.written = {}, {}, {}
			local Players = w.newPlayer(0).Parent
			table.clear(w.players)
			function Players.GetPlayerByUserId(_, id)
				for _, p in Players:GetPlayers() do
					if p.UserId == id then
						return p
					end
				end
				return nil
			end
			local storage = {
				Families = Families, Format = Format, Layout = Layout, Rules = Rules, SpaceWeather = SpaceWeather, PlotIncome = PlotIncome,
				Boards = Boards, Catalog = Catalog,
			}
			storage.WaitForChild = function(_, name)
				return storage[name]
			end
			local ReplicatedStorage = { Shared = storage, WaitForChild = function()
				return storage
			end }
			local Remotes = { event = function()
				return { FireClient = function() end }
			end, on = function() end, handle = function() end }
			local space = { SetAttribute = function() end, GetAttribute = function() end }
			w.Income = w.load("src/server/PlotIncome.luau", {
				ReplicatedStorage = ReplicatedStorage, Remotes = Remotes,
				Siblings = { Plots = { of = function(player)
					local plot = w.of[player]
					return plot, plot and {}
				end } },
			}, { workspace = space })
			local services = {
				Players = Players, ReplicatedStorage = ReplicatedStorage, RunService = { IsStudio = function()
					return false
				end },
				UserService = { GetUserInfosByUserIdsAsync = function()
					return {}
				end },
				DataStoreService = {
					GetOrderedDataStore = function(_, name)
						return {
							UpdateAsync = function(_, key, transform)
								local new = transform(w.ordered[name .. key])
								if new ~= nil then
									w.ordered[name .. key] = new
									table.insert(w.written, name .. " " .. key)
								end
							end,
							GetSortedAsync = function()
								return { GetCurrentPage = function()
									return {}
								end }
							end,
						}
					end,
					GetRequestBudgetForRequestType = function()
						return 100
					end,
				},
			}
			w.load("src/server/Boards.luau", { Remotes = Remotes }, { Enum = roblox.Enum, game = {
				GetService = function(_, name)
					return services[name]
				end,
				BindToClose = function() end,
			} }).start()
			w.left = {}
			w.Data.onLeaving(function(player)
				table.insert(w.left, player)
			end)
			w.Data.start()
			w.spawn(w.Income.start)
			return w
		end
		local function plot()
			local attributes = {}
			return {
				attributes = attributes,
				GetAttribute = function(_, name)
					return attributes[name]
				end,
				SetAttribute = function(_, name, value)
					attributes[name] = value
				end,
				GetDescendants = function()
					return {}
				end,
			}
		end
		-- Somebody with a wing on the plot and the weather of the wing they wear.
		local function begin(w)
			local p = Profile.new()
			p.plot["1"] = Rules.addWing(p, "fire", 0).id
			p.equippedWing = Rules.addWing(p, "fire", 0).id
			p.earned, p.pile = 5000, { coins = 0, at = w.time() }
			w.seed(1, Profile.toSave(p))
			local player = w.join(1)
			w.of[player] = plot()
			w.advance(1)
			w.Income.forceWeather("fire")
			return player
		end
		t.it("settles the pile, the weather and the boards once, though the player goes twice", function()
			for _, again in { false, true } do
				local w = server()
				local old = begin(w)
				w.advance(60)
				local profile = w.Data.get(old)
				t.expect(profile.live.weather).toBe(SpaceWeather.WORN_BONUS)
				local income = profile.pile.coins / 60 -- a second, in this weather
				t.expect(income > 0).toBe(true)
				profile.earned = 9000 -- what no board knows yet
				table.clear(w.written)
				function old.Kick() end -- PlayerRemoving comes much later
				w.store.latency = function()
					return 1
				end
				local new = if again then w.join(1) else nil
				if not new then
					w.leave(old)
				else
					w.of[new] = plot()
				end
				w.advance(5)
				t.expect(#w.left).toBe(1)
				t.expect(w.written).toEqual({ "BoardCoins1 1" })
				t.expect(w.ordered.BoardCoins11).toBe(Boards.encodeCoins(9000))
				if new then
					w.advance(30)
					local now = w.Data.get(new)
					t.expect(now ~= profile and now ~= nil).toBe(true)
					t.expect(now.live.weather).toBe(SpaceWeather.WORN_BONUS)
					-- 95 seconds in all, none of them paid twice; a few at the changes without weather
					t.expect(now.pile.coins <= income * 97 and now.pile.coins >= income * 80).toBe(true)
					local pile, shown = now.pile.coins, w.of[new].attributes.Income
					t.expect(shown > 0).toBe(true)
					w.leave(old)
					w.advance(3)
					t.expect(#w.left).toBe(1)
					t.expect(w.Data.get(new)).toBe(now)
					t.expect(w.of[new].attributes.Income).toBe(shown)
					t.expect(now.pile.coins >= pile and now.pile.coins <= pile + income * 5).toBe(true)
					w.leave(new)
					w.advance(5)
					t.expect(#w.left).toBe(2)
				end
				local record = w.record(1)
				t.expect(record.lockedBy).toBeNil()
				t.expect(record.profile.live).toBeNil()
				t.expect(record.profile.earned).toBe(9000)
				t.expect(record.profile.pile.coins >= income * 60).toBe(true)
				t.expect(without(w.errors)).toBe("")
			end
		end)
	end)
	Catalog.constants.aurasTradeable = false
end
