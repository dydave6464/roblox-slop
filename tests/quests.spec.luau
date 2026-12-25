-- Daily and weekly quests: drawing, progress, claims and the reset.
local Catalog = require("../src/shared/Catalog")
local Days = require("../src/shared/Days")
local Profile = require("../src/shared/Profile")
local Quests = require("../src/shared/Quests")
local Rewards = require("../src/shared/Rewards")
local Rules = require("../src/shared/Rules")

local DAY = 86400
local MONDAY = 20000 * DAY
while Days.week(MONDAY) == Days.week(MONDAY - 1) do
	MONDAY += DAY
end

local function half()
	return 0.5
end

local function fresh(p, now, userId)
	return Quests.refresh(p, userId or 7, now or MONDAY, half)
end

local function veteran()
	local p = Profile.new()
	p.unlocked.volcanic = true
	p.pickaxe = "plasma"
	p.defeated.crystal_golem = 9
	p.plot["1"] = "w1"
	return p
end

local function ids(p, name, now)
	local out = {}
	for i, quest in Quests.view(p, now or MONDAY)[name].quests do
		out[i] = quest.id
	end
	return out
end

local function finish(p, name)
	for _, id in ids(p, name) do
		p.quests.progress[id] = 1e30
	end
end

local function fillStorage(p)
	while #p.wings < Rules.wingLimit(p) do
		Rules.addWing(p, "shard", 0)
	end
end

return function(t)
	t.describe("Quests drawn", function()
		t.it("are three a day and three a week, all doable, the same on every call", function()
			local seen = {}
			for userId = 1, 60 do
				for _, make in { Profile.new, veteran } do
					local p, q = make(), make()
					t.expect((fresh(p, nil, userId))).toBe(true)
					fresh(q, nil, userId)
					t.expect(p.quests).toEqual(q.quests)
					t.expect((fresh(p, MONDAY + 100, userId))).toBe(false)
					for _, name in { "daily", "weekly" } do
						local list = ids(p, name)
						t.expect(#list).toBe(3)
						for _, id in list do
							seen[id] = (seen[id] or 0) + 1
							if make == Profile.new then
								local quest = string.sub(id, 3)
								t.expect(string.find(quest, "damage")).toBeNil()
								t.expect(table.find({ "defeat", "dodge", "lab", "collect" }, quest)).toBeNil()
								t.expect(string.find(quest, "mine_") == nil or quest == "mine_rusty").toBe(true)
							end
						end
					end
				end
			end
			for _, id in { "d_mine_rusty", "d_mine_plasma", "d_sell", "d_chest", "d_ring", "d_visit", "d_defeat", "d_damage_volcanic", "d_dodge", "d_lab", "d_meditate", "d_collect", "w_mine_plasma", "w_sell", "w_chest", "w_ring", "w_defeat", "w_damage_volcanic", "w_dodge", "w_lab", "w_meditate" } do
				t.expect((seen[id] or 0) > 0).toBe(true)
			end
		end)
		t.it("differ from day to day, and stay when the stage changes", function()
			local p = Profile.new()
			local different = {}
			for day = 0, 13 do
				fresh(p, MONDAY + day * DAY)
				different[table.concat(ids(p, "daily"), " ")] = true
			end
			local n = 0
			for _ in different do
				n += 1
			end
			t.expect(n >= 4).toBe(true)
			local before = ids(p, "daily")
			p.pickaxe, p.unlocked.volcanic = "star_forge", true
			fresh(p, MONDAY + 13 * DAY + 50)
			t.expect(ids(p, "daily")).toEqual(before)
		end)
		t.it("work for test players with a negative id, and in a save", function()
			local p = Profile.new()
			fresh(p, nil, -1)
			t.expect(#ids(p, "daily")).toBe(3)
			local saved = Profile.reconcile(Profile.toSave(p), MONDAY)
			t.expect((fresh(saved, nil, -1))).toBe(false)
		end)
		t.it("fill up when a save has quests this version does not know", function()
			local p = Profile.new()
			fresh(p)
			local first = ids(p, "daily")[1]
			p.quests.progress[first] = nil
			p.quests.progress.d_dance = 4
			t.expect((fresh(p))).toBe(true)
			t.expect(#ids(p, "daily")).toBe(3)
		end)
	end)

	t.describe("Quests counted", function()
		local function with(id)
			local p = veteran()
			p.quests.day, p.quests.week = Days.day(MONDAY), Days.week(MONDAY)
			p.quests.progress = { [id] = 0 }
			return p
		end
		t.it("hear the right reports and stop at the goal", function()
			local GOOD = {
				{ "d_mine_plasma", "mine", 5, 40 },
				{ "d_chest", "chest", 1, 2, { kind = "drift" } },
				{ "d_ring", "ring", 1, 6 },
				{ "d_visit", "visit", 1, 3 },
				{ "d_defeat", "defeat", 1, 1 },
				{ "d_damage_volcanic", "damage", Catalog.bosses.lava_titan.health / 4, 4 },
				{ "d_dodge", "dodge", 1, 5 },
				{ "d_lab", "combine", 1, 1 },
				{ "d_lab", "evolve", 1, 1 },
				{ "d_meditate", "meditate", 1, 10 },
				{ "d_collect", "collect", 12345, 1 },
			}
			for _, case in GOOD do
				local p = with(case[1])
				t.expect((Quests.record(p, "nothing", 5))).toBe(false)
				for i = 1, case[4] do
					local changed, finished = Quests.record(p, case[2], case[3], case[5])
					t.expect(changed).toBe(true)
					t.expect(#finished).toBe(if i == case[4] then 1 else 0)
				end
				t.expect((Quests.record(p, case[2], case[3], case[5]))).toBe(false)
			end
			local p = with("d_chest")
			t.expect((Quests.record(p, "chest", 1, { kind = "planet", first = true }))).toBe(false)
			t.expect((Quests.record(p, "chest", 1))).toBe(false)
		end)
		t.it("measures sales in minutes, shown as Coins of the stage", function()
			local p = with("d_sell")
			Quests.record(p, "sell", 2 * Rewards.perMinute(p))
			local function sell()
				for _, quest in Quests.view(p, MONDAY).daily.quests do
					return quest
				end
				return nil
			end
			t.expect(sell().progress / sell().goal).toBeCloseTo(0.4, 1e-6)
			p.equippedWing = Rules.addWing(p, "geode", 0).id -- better wings: the same share, more Coins
			t.expect(sell().progress / sell().goal).toBeCloseTo(0.4, 1e-6)
			Quests.record(p, "sell", 3.01 * Rewards.perMinute(p))
			t.expect(sell().done).toBe(true)
		end)
	end)

	t.describe("Quests claimed", function()
		t.it("pay by hand, once, and the fragment after all three", function()
			local p = Profile.new()
			fresh(p)
			local list = ids(p, "daily")
			t.expect(select(2, Quests.claim(p, list[1], half))).toBe("not_done")
			finish(p, "daily")
			for i, id in list do
				t.expect(select(2, Quests.claim(p, "d_all", half))).toBe("not_done")
				local given = Quests.claim(p, id, half)
				t.expect(given.coins).toBe(math.floor(8 * Rewards.perMinute(p)))
				t.expect(p.auraPoints).toBe(30 * i)
				t.expect(select(2, Quests.claim(p, id, half))).toBe("claimed")
			end
			t.expect(Quests.view(p, MONDAY).daily.all.done).toBe(true)
			t.expect(Quests.claim(p, "d_all", half).fragments).toBe(1)
			t.expect(select(2, Quests.claim(p, "d_all", half))).toBe("claimed")
			t.expect(p.fragments).toEqual({ crystal = 1 })
			-- also after leaving
			p = Profile.reconcile(Profile.toSave(p), MONDAY)
			fresh(p)
			for _, id in { list[1], list[2], list[3], "d_all" } do
				t.expect(select(2, Quests.claim(p, id, half))).toBe("claimed")
			end
		end)
		t.it("refuse what is not a quest of the player", function()
			local p = Profile.new()
			fresh(p)
			local before = Profile.toSave(p)
			for _, bad in { "", "d_defeat", "d_mine_star_forge", "x", 5, 0 / 0, true, {}, "o_wing" } do
				t.expect((Quests.claim(p, bad, half))).toBeNil()
			end
			t.expect((Quests.claim(p, nil, half))).toBeNil()
			t.expect(Profile.toSave(p)).toEqual(before)
		end)
		t.it("keep the weekly wing while the storage is full", function()
			local p = Profile.new()
			fresh(p)
			finish(p, "weekly")
			for _, id in ids(p, "weekly") do
				t.expect(Quests.claim(p, id, half).coins).toBe(math.floor(45 * Rewards.perMinute(p)))
			end
			fillStorage(p)
			t.expect(select(2, Quests.claim(p, "w_all", half))).toBe("inventory_full")
			t.expect(p.quests.claimed.w_all).toBeNil()
			table.remove(p.wings)
			t.expect(Quests.claim(p, "w_all", half).wing.mutation ~= "normal").toBe(true)
		end)
	end)

	t.describe("Quests claimed later", function()
		local function finished()
			local p = veteran()
			p.unlocked.volcanic = nil
			p.quests.day, p.quests.week = Days.day(MONDAY), Days.week(MONDAY)
			p.quests.progress = { d_ring = 5, d_sell = 0, d_meditate = 0 }
			Quests.record(p, "ring", 1)
			return p, math.floor(8 * Rewards.perMinute(p))
		end
		t.it("pay the Coins of the stage at which they were finished", function()
			local p, coins = finished()
			p.unlocked.volcanic = true
			t.expect(Rewards.perMinute(p) * 8 > 100 * coins).toBe(true)
			t.expect(Quests.view(p, MONDAY).daily.quests[2].reward).toBe(Rewards.text({ coins = coins, auraPoints = 30 }))
			p = Profile.reconcile(Profile.toSave(p), MONDAY)
			t.expect(Quests.claim(p, "d_ring", half).coins).toBe(coins)
			t.expect(p.auraPoints).toBe(30)
		end)
		t.it("also when the reset pays them, and then forget it", function()
			local p, coins = finished()
			p.unlocked.volcanic = true
			fresh(p, MONDAY + DAY)
			t.expect(p.coins).toBe(coins)
			t.expect(p.quests.pay).toEqual({})
		end)
	end)

	t.describe("The wing of the week", function()
		local SHARD, EMBER = Catalog.bosses.crystal_golem.drops, Catalog.bosses.lava_titan.drops
		local function isOf(drops, wing)
			return wing.wingType == drops[1].wing or wing.wingType == drops[2].wing
		end
		-- All three of the week done, the last one by playing.
		local function earned(p)
			fresh(p)
			p.quests.progress = {}
			for _, name in { "ring", "meditate", "dodge" } do
				p.quests.progress["w_" .. name] = 1e6
			end
			p.quests.progress.w_meditate = 0
			t.expect(#ids(p, "weekly")).toBe(3)
			Quests.record(p, "meditate", 5)
			t.expect(p.quests.wingFrom).toBeNil() -- not all yet
			Quests.record(p, "meditate", 1e6)
			for _, quest in Quests.view(p, MONDAY).weekly.quests do
				t.expect({ quest.id, quest.done }).toEqual({ quest.id, true })
			end
			return p
		end
		local function lose(p)
			p.unlocked, p.pickaxe = { crystal = true }, "rusty"
			Quests.redraw(p, MONDAY)
		end
		local function claimAll(p)
			for _, id in ids(p, "weekly") do
				Quests.claim(p, id, half)
			end
			return Quests.claim(p, "w_all", half)
		end
		t.it("is of the planet at which the last of the three was finished", function()
			for _, before in { false, true } do -- the three claimed before or after the loss
				local p = earned(veteran())
				if before then
					for _, id in ids(p, "weekly") do
						Quests.claim(p, id, half)
					end
				end
				lose(p)
				p = Profile.reconcile(Profile.toSave(p), MONDAY)
				t.expect(string.find(Quests.view(p, MONDAY).weekly.all.reward, Catalog.wings[EMBER[1].wing].name, 1, true) ~= nil).toBe(true)
				t.expect(isOf(EMBER, claimAll(p).wing)).toBe(true)
			end
			-- nor a better one for keeping it until a new planet
			local p = earned(Profile.new())
			p.unlocked.volcanic = true
			t.expect(isOf(SHARD, claimAll(p).wing)).toBe(true)
		end)
		t.it("stays that when it waits for room, beside others, and is forgotten at the reset", function()
			local p = earned(veteran())
			lose(p)
			fillStorage(p)
			fresh(p, MONDAY + 7 * DAY)
			t.expect(p.quests.wingFrom).toBeNil()
			-- the next week's, earned on the first planet, and one of a save from before the planet was kept
			p.quests.progress["o_wing"] = 1
			p.quests.progress["o_wing:crystal"] = 1
			p = Profile.reconcile(Profile.toSave(p), MONDAY + 7 * DAY)
			local view = Quests.view(p, MONDAY + 7 * DAY)
			t.expect({ view.owed.id, view.owed.count }).toEqual({ "o_wing", 3 })
			t.expect(view.owed.reward).toBe(Rewards.guardianText(p, "volcanic")) -- the best one first
			t.expect(select(2, Quests.claim(p, "o_wing", half))).toBe("inventory_full")
			t.expect(Quests.view(p, MONDAY + 7 * DAY).owed.count).toBe(3)
			for i, drops in { EMBER, SHARD, SHARD } do
				table.remove(p.wings)
				t.expect({ i, isOf(drops, Quests.claim(p, "o_wing", half).wing) }).toEqual({ i, true })
			end
			t.expect(select(2, Quests.claim(p, "o_wing", half))).toBe("not_done")
			t.expect(select(2, Quests.claim(p, "o_wing:volcanic", half))).toBe("unknown")
		end)
		t.it("is of the highest planet for a save that does not say", function()
			local p = earned(veteran())
			p.quests.wingFrom = nil
			t.expect(isOf(EMBER, claimAll(p).wing)).toBe(true)
			for _, bad in { 5, true, {}, "", string.rep("x", 500) } do
				p = earned(veteran())
				p.quests.wingFrom = bad
				p = Profile.reconcile(Profile.toSave(p), MONDAY)
				t.expect(p.quests.wingFrom).toBeNil()
				t.expect(isOf(EMBER, claimAll(p).wing)).toBe(true)
			end
		end)
	end)

	t.describe("Quests at the reset", function()
		t.it("begin again, and pay what was finished but not claimed", function()
			local p = Profile.new()
			fresh(p)
			local daily = ids(p, "daily")
			p.quests.progress[daily[1]], p.quests.progress[daily[2]] = 1e30, 1e30
			Quests.claim(p, daily[1], half)
			local weekly = ids(p, "weekly")
			local changed, paid = fresh(p, MONDAY + DAY)
			t.expect(changed).toBe(true)
			t.expect(#paid).toBe(1)
			t.expect(p.auraPoints).toBe(60)
			t.expect(p.quests.claimed).toEqual({})
			for _, id in ids(p, "daily") do
				t.expect(p.quests.progress[id]).toBe(0)
			end
			t.expect(ids(p, "weekly")).toEqual(weekly)
		end)
		t.it("pay the gift of all three as well, and keep a wing without room", function()
			local p = Profile.new()
			fresh(p)
			finish(p, "daily")
			finish(p, "weekly")
			fillStorage(p)
			local _, paid = fresh(p, MONDAY + 7 * DAY)
			t.expect(#paid).toBe(7) -- 3 + fragment, 3; the wing waits
			t.expect(p.fragments).toEqual({ crystal = 1 })
			p = Profile.reconcile(Profile.toSave(p), MONDAY + 7 * DAY)
			t.expect(Quests.view(p, MONDAY + 7 * DAY).owed.count).toBe(1)
			fresh(p, MONDAY + 30 * DAY)
			t.expect(select(2, Quests.claim(p, "o_wing", half))).toBe("inventory_full")
			table.remove(p.wings)
			t.expect(Quests.claim(p, "o_wing", half).wing ~= nil).toBe(true)
			t.expect(select(2, Quests.claim(p, "o_wing", half))).toBe("not_done")
			t.expect(Quests.view(p, MONDAY + 30 * DAY).owed).toBeNil()
		end)
		t.it("change nothing when the clock runs back", function()
			local p = Profile.new()
			fresh(p)
			finish(p, "daily")
			for _, id in ids(p, "daily") do
				Quests.claim(p, id, half)
			end
			local before = Profile.toSave(p)
			t.expect((fresh(p, MONDAY - 1))).toBe(false)
			t.expect((fresh(p, 0))).toBe(false)
			t.expect(Profile.toSave(p)).toEqual(before)
		end)
	end)

	t.describe("Quests.redraw", function()
		local function ascended()
			local p = veteran()
			p.quests.day, p.quests.week = Days.day(MONDAY), Days.week(MONDAY)
			p.quests.progress = {
				d_mine_plasma = 30, d_damage_volcanic = 5, d_ring = 3,
				w_mine_plasma = 1e30, w_lab = 1, w_damage_volcanic = 1e30,
			}
			p.quests.claimed = { w_damage_volcanic = true }
			p.unlocked, p.pickaxe = { crystal = true }, "rusty"
			return p
		end
		t.it("replaces what the player can no longer do and keeps the rest and what is finished", function()
			local p = ascended()
			t.expect(Quests.redraw(p, MONDAY)).toBe(true)
			local progress = p.quests.progress
			t.expect(progress.d_ring).toBe(3)
			t.expect(progress.w_mine_plasma).toBe(1e30)
			t.expect(progress.w_damage_volcanic).toBe(1e30)
			t.expect(p.quests.claimed).toEqual({ w_damage_volcanic = true })
			for _, id in { "d_mine_plasma", "d_damage_volcanic", "w_lab" } do
				t.expect(progress[id]).toBeNil()
			end
			for _, name in { "daily", "weekly" } do
				t.expect(#ids(p, name)).toBe(3)
			end
			t.expect(Quests.claim(p, "w_mine_plasma", half) ~= nil).toBe(true)
			t.expect(Quests.redraw(p, MONDAY)).toBe(false)
			t.expect((fresh(p))).toBe(false)
		end)
		t.it("lowers the Coins of finished ones to the present stage, never raises them", function()
			local p = ascended()
			p.quests.pay = { w_mine_plasma = 1e15, w_damage_volcanic = 3 }
			t.expect(Quests.redraw(p, MONDAY)).toBe(true)
			t.expect(p.quests.pay).toEqual({ w_mine_plasma = math.floor(45 * Rewards.perMinute(p)), w_damage_volcanic = 3 })
		end)
		t.it("changes nothing for a player who has only grown", function()
			local p = Profile.new()
			fresh(p)
			local before = Profile.toSave(p)
			before = Profile.reconcile(before, MONDAY).quests
			p.pickaxe, p.unlocked.volcanic = "steel", true
			t.expect(Quests.redraw(p, MONDAY)).toBe(false)
			t.expect(p.quests).toEqual(before)
		end)
		t.it("lowers the Coins of a period that is over as well, before the reset pays them", function()
			for _, late in { 5, DAY + 5, 8 * DAY } do -- the day is over; still; the week too
				local p = ascended()
				p.quests.day, p.quests.week = Days.day(MONDAY - 1), Days.week(MONDAY - 1)
				p.quests.progress.d_mine_plasma = 1e30
				p.quests.pay = { d_mine_plasma = 2e28, w_mine_plasma = 9e28 }
				local most = 100 * Rewards.perMinute(p)
				t.expect(Quests.redraw(p, MONDAY + late)).toBe(true)
				t.expect(p.quests.progress.d_mine_plasma).toBe(1e30) -- still finished
				local _, paid = fresh(p, MONDAY + late)
				t.expect(#paid >= 2).toBe(true)
				t.expect(p.coins > 0 and p.coins < most).toBe(true)
				t.expect(p.quests.pay).toEqual({})
			end
		end)
		t.it("leaves a period that is over to the reset", function()
			local p = ascended()
			t.expect(Quests.redraw(p, MONDAY + 8 * DAY)).toBe(false)
			t.expect(p.quests.progress.d_mine_plasma).toBe(30)
		end)
	end)

	t.describe("Quests shown", function()
		t.it("have easy texts and the end of the period", function()
			local p = veteran()
			fresh(p)
			local view = Quests.view(p, MONDAY + 5)
			t.expect(view.daily.endsAt).toBe(MONDAY + DAY)
			t.expect(view.weekly.endsAt).toBe(MONDAY + 7 * DAY)
			t.expect(view.daily.all.reward).toBe("1 Volcanic blueprint fragment")
			t.expect(view.weekly.all.reward).toBe("Mutated Ember Wings or Inferno Wings")
			t.expect(Quests.text(p, "d_mine_rusty")).toBe("Mine 40 minerals")
			t.expect(Quests.text(p, "d_defeat")).toBe("Defeat a guardian")
			t.expect(Quests.text(p, "w_defeat")).toBe("Defeat 6 guardians")
			t.expect(Quests.text(p, "d_damage_crystal")).toBe("Deal 3K damage to guardians")
		end)
	end)
end
