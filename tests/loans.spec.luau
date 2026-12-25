-- A wing or an aura that a friend has lent for a moment must not multiply what is paid at once by minutes of mining.
-- What takes its time (mining, meditation, the plot) pays by what is really worn, only the time away does not.
local fs = require("@lune/fs")

local Bonus = require("../src/shared/Bonus")
local Catalog = require("../src/shared/Catalog")
local CodeRules = require("../src/shared/CodeRules")
local CoreRules = require("../src/shared/CoreRules")
local CrewRules = require("../src/shared/CrewRules")
local Daily = require("../src/shared/Daily")
local Economy = require("../src/shared/Economy")
local Explore = require("../src/shared/Explore")
local FirstFlight = require("../src/shared/FirstFlight")
local Layout = require("../src/shared/Layout")
local LeviathanRules = require("../src/shared/LeviathanRules")
local Monetization = require("../src/shared/Monetization")
local Profile = require("../src/shared/Profile")
local Quests = require("../src/shared/Quests")
local Recycler = require("../src/shared/Recycler")
local RegionRules = require("../src/shared/RegionRules")
local Rewards = require("../src/shared/Rewards")
local Rules = require("../src/shared/Rules")
local StarHeartRules = require("../src/shared/StarHeartRules")
local Storage = require("../src/shared/Storage")

local NOW = 400 * 86400

-- A player with own Ember Wings and an Ember Aura, who may wear a friend's best ones instead.
local function player(lentWing: boolean, lentAura: boolean)
	local p = Profile.new()
	p.unlocked.volcanic, p.reached, p.pickaxe = true, 2, "iron"
	p.wings = {
		{ id = "w1", wingType = "ember", mutation = "normal", stars = 0 },
		{ id = "w2", wingType = "seraph", mutation = "normal", stars = 0, traded = true },
		{ id = "w3", wingType = "shard", mutation = "normal", stars = 0 },
	}
	p.auras = { { id = "a4", auraType = "ember_aura" }, { id = "a5", auraType = "galaxy_aura", traded = true } }
	p.nextItemId = 6
	p.equippedWing = if lentWing then "w2" else "w1"
	p.equippedAura = if lentAura then "a5" else "a4"
	return p
end

-- What pays at once: name -> the Coins that this player gets. A new kind of reward belongs in here; the last test finds
-- one that is forgotten.
local PAYS: { [string]: (any) -> number } = {
	["a planet's chest"] = function(p)
		return Rules.openChest(p, "crystal_cave", "crystal", NOW).coins
	end,
	["a planet's chest, again"] = function(p)
		p.chests.crystal_cave = NOW - 10 * 86400
		return Rules.openChest(p, "crystal_cave", "crystal", NOW).coins
	end,
	["a region's chest"] = function(p)
		return Rules.openChest(p, Layout.planets.crystal.regions[1].key, "crystal", NOW).coins
	end,
	["a found region"] = function(p)
		return RegionRules.discover(p, Layout.planets.crystal.regions[1]).coins
	end,
	["a Drift Chest with the daily bonus"] = function(p)
		return (Explore.openDriftChest(p, NOW))
	end,
	["any other Drift Chest"] = function(p)
		p.drift.day, p.drift.count = NOW // 86400, 99
		return (Explore.openDriftChest(p, NOW))
	end,
	["the vault"] = function(p)
		return Explore.openVault(p, NOW).coins
	end,
	["the star map"] = function(p)
		for _, entry in Explore.mapEntries(p) do
			Explore.discover(p, entry.id)
		end
		return Explore.claimMapReward(p, 4).coins
	end,
	["a guardian"] = function(p)
		return Rules.grantBossRewards(p, "lava_titan", { share = 1, players = 1, eligible = false }).coins
	end,
	["the Rift Leviathan"] = function(p)
		return LeviathanRules.pay(p, LeviathanRules.reward(p, true, 0.9, 0, 0)).coins
	end,
	["the Rift Leviathan with a wing"] = function(p)
		return LeviathanRules.pay(p, LeviathanRules.reward(p, true, 0, 0, 0)).coins
	end,
	["the Rift Leviathan when it leaves"] = function(p)
		return LeviathanRules.pay(p, LeviathanRules.reward(p, false, 0, 0, 0)).coins
	end,
	["the time away"] = function(p)
		Rules.markLeft(p, NOW)
		local before = p.coins
		local pay = Rules.offlinePay(p, NOW + 8 * 3600)
		assert(p.coins - before == pay.coins, "Welcome back shows another amount than it pays")
		return pay.coins
	end,
	["a piece of the Star Heart"] = function(p)
		return StarHeartRules.payPiece(p)
	end,
	["the Star Heart"] = function(p)
		return StarHeartRules.pay(p, false).coins
	end,
	["the Star Heart, with a full backpack"] = function(p)
		p.minerals = { quartz = Rules.backpackCapacity(p) }
		return StarHeartRules.pay(p, false).coins
	end,
	["a code"] = function(p)
		return CodeRules.redeem(p, { TEST = { reward = { minutes = 10 } } }, "test", NOW).coins
	end,
	["the crew job"] = function(p)
		return Rewards.give(p, CrewRules.REWARD).coins
	end,
	["a wing that is sold"] = function(p)
		return Storage.sell(p, "w3").coins
	end,
	["spare wings"] = function(p)
		for i = 1, 5 do
			table.insert(p.wings, { id = "s" .. i, wingType = "shard", mutation = "normal", stars = 0 })
		end
		return Storage.sellSpare(p, "shard").coins
	end,
	["the Star Recycler's wheel"] = function(p)
		p.spins = 1
		return Recycler.spin(p, NOW, 0, 0, 0).given.coins
	end,
	["the Star Recycler's exchange"] = function(p)
		p.spins = 1
		return Recycler.swap(p, NOW).given.coins
	end,
	["a won wing too many"] = function(p)
		while #p.wings < Rules.wingLimit(p) do
			table.insert(p.wings, { id = "s" .. #p.wings, wingType = "shard", mutation = "normal", stars = 0 })
		end
		for _ = 1, Storage.WAITING do
			Storage.win(p, "shard", 0)
		end
		local _, _, gone = Storage.win(p, "shard", 0)
		return gone.coins
	end,
}
for step = 1, 6 do
	if step == 1 or step == 4 or step == 6 then
		PAYS["the daily reward, day " .. step] = function(p)
			p.daily.step = step - 1
			return Daily.claim(p, NOW, math.random).coins
		end
	end
end
for _, id in { "d_sell", "w_sell" } do
	PAYS["the quest " .. id] = function(p)
		p.quests.progress[id] = 1e9
		return Quests.claim(p, id, math.random).coins
	end
end
for _, step in FirstFlight.view(Profile.new()) do
	if step.given.coins then
		PAYS["First Flight: " .. step.name] = function(p)
			p.firstFlight[step.id] = step.goal
			return FirstFlight.pay(p)[1].given.coins
		end
	end
end
for packId in Monetization.packs do
	PAYS["the " .. packId .. " Coin pack"] = function(p)
		local shown = Rules.coinPackAmount(p, packId)
		local paid = Rules.applyReceipt(p, "receipt", packId, NOW)
		assert(paid == shown, "the store shows another amount than it pays")
		return paid
	end
end

return function(t)
	Catalog.constants.aurasTradeable = true -- as they may be again
	t.describe("With a lent wing or a lent aura", function()
		for name, pay in PAYS do
			t.it(name .. " pays as with the player's own", function()
				local own = player(false, false)
				local coins, before = pay(own), Economy.activePerMinute(player(false, false))
				t.expect(coins > 0).toBe(true)
				for _, lent in { { true, false }, { false, true }, { true, true } } do
					local p = player(lent[1], lent[2])
					t.expect(Economy.activePerMinute(p) > 2 * before).toBe(true) -- mining does pay more
					t.expect(pay(p)).toBe(coins)
				end
			end)
		end
		t.it("mining, gifts to the Core, meditation and the measure of the quest about sales go by what is worn", function()
			local own, lent = player(false, false), player(true, true)
			for _, p in { own, lent } do
				p.minerals = { [Catalog.planets.crystal.minerals.common] = 10 }
			end
			local gifts = {}
			for i, p in { player(false, false), player(true, true) } do
				p.minerals = { quartz = 10 }
				gifts[i] = CoreRules.give(CoreRules.new(), p, 1, "A", 1, NOW)
				p.minerals = { quartz = 10 }
				t.expect(gifts[i].coins).toBeCloseTo(Rules.sellAll(p) / 2, 1)
			end
			t.expect(gifts[2].coins > 2 * gifts[1].coins).toBe(true)
			t.expect(gifts[2].part).toBeCloseTo(gifts[1].part, 1e-6) -- but it fills the Core no more than without
			t.expect(Rules.sellAll(lent) > 2 * Rules.sellAll(own)).toBe(true)
			t.expect(Rules.meditationRate(lent) > 2 * Rules.meditationRate(own)).toBe(true)
			local goal = {}
			for i, p in { player(false, false), player(true, true) } do
				Quests.refresh(p, NOW, 1, math.random)
				p.quests.progress = { d_sell = 0 }
				local minute = Economy.activePerMinute(p)
				Quests.record(p, "sell", minute)
				goal[i] = p.quests.progress.d_sell
			end
			t.expect(goal[1]).toBeCloseTo(1, 0.001)
			t.expect(goal[2]).toBeCloseTo(1, 0.001)
		end)
	end)

	t.describe("A wing and an aura that were lent", function()
		-- 1 lends his best ones to 2; the worn ones of 2 are then these
		local function lend()
			local a, b = player(true, true), player(false, false)
			b.wings, b.auras = { b.wings[1] }, { b.auras[1] }
			a.wings[2].traded, a.auras[2].traded = nil, nil
			a.equippedWing, a.equippedAura = "w1", "a4"
			local before = Economy.rewardPerMinute(b)
			assert(Rules.swapTrade(a, b, { { kind = "wing", id = "w2" }, { kind = "aura", id = "a5" } }, {}, 1, 2))
			b.equippedWing, b.equippedAura = b.wings[2].id, b.auras[2].id
			return a, b, before
		end
		local function giveBack(a, b)
			local offer = { { kind = "wing", id = b.wings[2].id }, { kind = "aura", id = b.auras[2].id } }
			b.equippedWing, b.equippedAura = b.wings[1].id, b.auras[1].id
			assert(Rules.swapTrade(b, a, offer, {}, 2, 1))
			a.equippedWing, a.equippedAura = a.wings[#a.wings].id, a.auras[#a.auras].id
		end
		t.it("raise the rewards of their owner again after they came back", function()
			local a, b, before = lend()
			t.expect(Economy.rewardPerMinute(b)).toBe(before)
			giveBack(a, b)
			t.expect(Economy.rewardPerMinute(a)).toBe(Economy.activePerMinute(a))
			t.expect(Economy.rewardPerMinute(a) > 2 * before).toBe(true)
		end)
		t.it("nor do friends raise the pay for the time away: leave with a loan, give it back, return", function()
			local own = player(false, false)
			own.wings, own.auras = { own.wings[1] }, { own.auras[1] }
			Rules.markLeft(own, NOW)
			local a, b = lend()
			b.live = { friends = 0.3, weather = 0.25 }
			Rules.markLeft(b, NOW)
			t.expect(b.leftRate).toBe(own.leftRate)
			giveBack(a, b)
			t.expect(Rules.offlinePay(b, NOW + 7200)).toEqual(Rules.offlinePay(own, NOW + 7200))
			t.expect(b.coins).toBe(own.coins)
		end)
	end)

	t.describe("Economy.rewardPerMinute", function()
		t.it("is never more than M, with any wing and aura, and M itself without lent things", function()
			for wingType in Catalog.wings do
				for auraType in Catalog.auras do
					for _, own in { true, false } do -- something own beside the lent things, or nothing
						local p = player(true, true)
						p.wings[2].wingType, p.auras[2].auraType = wingType, auraType
						if not own then
							p.wings, p.auras = { p.wings[2] }, { p.auras[2] }
						end
						t.expect(Economy.rewardPerMinute(p) <= Economy.activePerMinute(p)).toBe(true)
						p.wings[#p.wings > 1 and 2 or 1].traded, p.auras[#p.auras > 1 and 2 or 1].traded = nil, nil
						t.expect(Economy.rewardPerMinute(p)).toBe(Economy.activePerMinute(p))
					end
				end
			end
		end)
		t.it("keeps the live bonuses for those who count them, and changes no profile", function()
			local p = player(true, true)
			p.live = { friends = 0.3 }
			t.expect(Economy.rewardPerMinute(p)).toBeCloseTo(1.3 * Economy.rewardPerMinute(Bonus.lasting(p)), 1)
			t.expect({ p.equippedWing, p.equippedAura }).toEqual({ "w2", "a5" })
			t.expect(Rewards.perMinute(p)).toBe(Economy.rewardPerMinute(Bonus.lasting(p)))
		end)
	end)

	t.describe("Every place that pays Coins or asks for M", function()
		-- file -> how often it does. Whoever adds one decides: paid at once -> Economy.rewardPerMinute (or Rewards.give) and
		-- a line in PAYS above; paid for time -> Economy.activePerMinute.
		-- A key is a Lua pattern.
		local KNOWN = {
			["%.coins%s*%+="] = { ["shared/Rules.luau"] = 2 }, -- Rules.earn and Rules.refund, for all others
			["[pP]rofile%.coins%s*=[^=]"] = { ["server/Debug.luau"] = 1 },
			["%f[%w]p%.coins%s*=[^=]"] = { ["shared/Profile.luau"] = 1 }, -- cleans a loaded one
			["Rules%.earn%("] = {
				["shared/CoreRules.luau"] = 1, -- minerals given to the Core, half of what a sale brings
				["shared/Explore.luau"] = 4, -- map, Drift Chests (2), vault
				["shared/PlotIncome.luau"] = 1, -- the pile: time
				["shared/RegionRules.luau"] = 1, -- a found region
				["shared/Rewards.luau"] = 1, -- Rewards.give: daily, quests, First Flight, codes, book, crew job
				["shared/StarHeartRules.luau"] = 2, -- a piece, the whole
				["shared/Rules.luau"] = 6, -- the function; minerals, meditation, offline pay: time; guardian, chest
			},
			["Rules%.refund%("] = { ["shared/Rules.luau"] = 2, ["shared/Storage.luau"] = 3 }, -- the function, a pack; sold wings
			["activePerMinute%("] = {
				["shared/CoreRules.luau"] = 1, -- measures a gift, which is worth more by the same that is worn
				["shared/Economy.luau"] = 2, -- the function, rewardPerMinute
				["shared/NextGoal.luau"] = 2, -- compares two purchases, pays nothing
				["shared/Quests.luau"] = 1, -- measures a sale, which is paid by what is worn
				["shared/Rules.luau"] = 1, -- meditationRate: time
			},
			["meditationRate%("] = {
				["client/MeditationController.luau"] = 1, -- shows it
				["shared/Rules.luau"] = 4, -- the function, meditation; without loans: leaving, packs
			},
		}
		t.it("is known here", function()
			for text, known in KNOWN do
				local found = {}
				for _, folder in { "shared", "server", "client" } do
					for _, file in fs.readDir("src/" .. folder) do
						local n = 0
						for line in string.gmatch(fs.readFile("src/" .. folder .. "/" .. file), "[^\n]+") do
							local code = string.gsub(line, "%-%-.*$", "")
							for _ in string.gmatch(code, text) do
								n += 1
							end
						end
						found[folder .. "/" .. file] = if n > 0 then n else nil
					end
				end
				for file, n in found do
					if known[file] ~= n then
						error(`{file} has {n} times "{text}", known are {known[file] or 0}: see the comment above KNOWN`, 0)
					end
				end
				for file in known do
					t.expect(found[file] ~= nil).toBe(true)
				end
			end
		end)
	end)

	Catalog.constants.aurasTradeable = false
end
