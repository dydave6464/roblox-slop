-- FirstFlightServer, DailyServer and QuestServer with the real Data, Progress and rules.
local roblox = require("@lune/roblox")

local Daily = require("../src/shared/Daily")
local Fakes = require("./helpers/fakes")
local FirstFlight = require("../src/shared/FirstFlight")
local Format = require("../src/shared/Format")
local Profile = require("../src/shared/Profile")
local Quests = require("../src/shared/Quests")
local Rewards = require("../src/shared/Rewards")
local Rules = require("../src/shared/Rules")

local DAY = 86400

local function setup(saved)
	local w = Fakes.new()
	if saved then
		w.seed(1, saved)
	end
	local handlers, notes = {}, {}
	local Remotes = {
		handle = function(name, callback)
			handlers[name] = callback
		end,
		event = function(_name)
			return {
				FireClient = function(_self, _player, text)
					table.insert(notes, text)
				end,
			}
		end,
	}
	w.at = roblox.Vector3.new(0, 503, 0)
	local shared = { Daily = Daily, FirstFlight = FirstFlight, Quests = Quests, Rewards = Rewards }
	for _, name in { "FirstFlightServer", "DailyServer", "QuestServer" } do
		w.load(`src/server/{name}.luau`, {
			Remotes = Remotes,
			ReplicatedStorage = { Shared = shared },
			Siblings = {
				Flight = {
					position = function()
						return w.at
					end,
				},
			},
		}, {
			Random = {
				new = function()
					return {
						NextNumber = function()
							return 0.5
						end,
					}
				end,
			},
		}).start()
	end
	w.Data.start()
	w.p = w.join(1)
	w.settle()
	w.profile, w.notes = w.Data.get(w.p), notes
	function w.call(name, ...)
		w.advance(1)
		return handlers[name](w.p, ...)
	end
	w.handlers = handlers
	function w.clean()
		return table.concat(w.errors, "; ") .. table.concat(w.warnings, "; ")
	end
	return w
end

local function finish(w, name)
	local list = {}
	for i, quest in Quests.view(w.profile, w.time())[name].quests do
		list[i] = quest.id
		w.profile.quests.progress[quest.id] = 1e30
	end
	return list
end

local function fillStorage(p)
	while #p.wings < Rules.wingLimit(p) do
		Rules.addWing(p, "shard", 0)
	end
end

return function(t)
	t.describe("FirstFlightServer", function()
		t.it("sees the start, pays each step at once and says so", function()
			local w = setup()
			w.advance(3)
			t.expect(w.profile.firstFlight).toEqual({ fly = 0 })
			w.at = roblox.Vector3.new(400, 520, 0)
			w.advance(1.1)
			t.expect(w.profile.firstFlight.fly).toBe(true)
			local coins = w.profile.coins
			t.expect(coins > 0).toBe(true)
			t.expect(#w.notes).toBe(1)
			t.expect(string.find(w.notes[1], "First Flight 1/8: Fly off. +", 1, true)).toBe(1)
			w.advance(5)
			t.expect(w.profile.coins).toBe(coins)
			w.Progress.record(w.p, "pickaxe", 1, { pickaxe = "iron" })
			t.expect(w.notes[2]).toBe("First Flight 2/8: Shiny Mechanical Wings, and they are on!")
			t.expect(#w.notes).toBe(2)
			t.expect(Rules.findWing(w.profile, w.profile.equippedWing).wingType).toBe("mechanical")
			t.expect(w.reported("wing")[1].detail).toEqual({ wingType = "mechanical", mutation = "shiny", how = "firstflight" })
			t.expect(w.clean()).toBe("")
		end)
		t.it("gives waiting wings as soon as there is room", function()
			local w = setup()
			fillStorage(w.profile)
			w.Progress.record(w.p, "pickaxe", 1)
			w.advance(3)
			t.expect(#w.reported("wing")).toBe(0)
			table.remove(w.profile.wings)
			w.advance(3)
			t.expect(#w.reported("wing")).toBe(1)
			t.expect(w.profile.firstFlight.pickaxe).toBe(true)
		end)
		t.it("pays an old player nothing for the past", function()
			local old = Profile.new()
			old.firstFlight, old.pickaxe, old.coins = nil, "plasma", 50
			local w = setup(old)
			w.at = roblox.Vector3.new(400, 520, 0)
			w.advance(3)
			t.expect(FirstFlight.doneCount(w.profile)).toBe(5)
			t.expect(w.profile.coins).toBe(50)
			t.expect(w.notes).toEqual({})
		end)
		t.it("goes on without a position or a profile", function()
			local w = setup()
			w.at = nil
			w.newPlayer(2)
			w.advance(3)
			w.Progress.record(w.newPlayer(3), "sell", 5)
			t.expect(w.clean()).toBe("")
		end)
	end)

	t.describe("DailyServer", function()
		t.it("pays once a day, also after leaving and coming back", function()
			local w = setup()
			local given = w.call("DailyClaim")
			t.expect(given.coins > 0).toBe(true)
			t.expect(w.profile.coins).toBe(given.coins)
			t.expect(select(2, w.call("DailyClaim"))).toBe("claimed")
			t.expect(select(2, w.handlers.DailyClaim(w.p))).toBe("cooldown")
			w.leave(w.p)
			w.advance(5)
			w.p = w.join(1)
			w.settle()
			t.expect(select(2, w.call("DailyClaim"))).toBe("claimed")
			w.advance(DAY)
			t.expect(w.call("DailyClaim").auraPoints).toBe(60)
			t.expect(select(2, w.handlers.DailyClaim(w.newPlayer(2)))).toBe("no_profile")
		end)
		t.it("reports the wing of day 7", function()
			local w = setup()
			w.profile.daily = { day = 5, step = 6 }
			t.expect(w.call("DailyClaim").wing ~= nil).toBe(true)
			t.expect(w.reported("wing")[1].detail.how).toBe("daily")
		end)
	end)

	t.describe("QuestServer", function()
		t.it("has quests for a player who joins, counts, tells and pays once", function()
			local w = setup()
			t.expect(#Quests.view(w.profile, w.time()).daily.quests).toBe(3)
			w.profile.quests.progress = { d_ring = 5, d_sell = 0, d_meditate = 0, w_ring = 0, w_sell = 0, w_meditate = 0 }
			t.expect(select(2, w.call("QuestClaim", "d_ring"))).toBe("not_done")
			w.Progress.record(w.p, "ring", 1)
			t.expect(w.notes).toEqual({ "Quest done: Fly through 6 Slipstream Rings" })
			t.expect(w.profile.quests.progress.w_ring).toBe(1)
			t.expect(w.call("QuestClaim", "d_ring").auraPoints).toBe(30)
			t.expect(select(2, w.call("QuestClaim", "d_ring"))).toBe("claimed")
			for _, bad in { 5, true, {}, "", string.rep("x", 9000) } do
				t.expect((w.call("QuestClaim", bad))).toBeNil()
			end
			t.expect(w.profile.auraPoints).toBe(30)
			t.expect(select(2, w.handlers.QuestClaim(w.newPlayer(2), "d_ring"))).toBe("no_profile")
			t.expect(w.clean()).toBe("")
		end)
		t.it("counts every hit, but sends a fight's progress at most every 2 seconds", function()
			local w = setup()
			w.profile.firstFlight.fight = true
			w.profile.quests.progress = { d_damage_crystal = 0, d_sell = 0, d_meditate = 0, w_ring = 0, w_sell = 0, w_meditate = 0 }
			local changes = 0
			w.Data.onChanged(function()
				changes += 1
			end)
			w.advance(1)
			local sent = #w.sent
			for _ = 1, 100 do -- 10 seconds
				w.Progress.record(w.p, "damage", 10, { bossId = "crystal_golem", planetId = "crystal" })
				w.advance(0.1)
			end
			t.expect(w.profile.quests.progress.d_damage_crystal).toBe(1000)
			t.expect(changes >= 4 and changes <= 6).toBe(true)
			t.expect(#w.sent - sent <= 6).toBe(true)
			w.advance(3) -- the last hits are sent too
			local last = changes
			w.advance(20)
			t.expect(changes).toBe(last)
			-- a finished quest is sent at once
			w.Progress.record(w.p, "damage", 1, {})
			t.expect(changes).toBe(last)
			w.Progress.record(w.p, "damage", 1e6, {})
			t.expect(changes).toBe(last + 1)
			t.expect(w.notes[#w.notes]).toBe("Quest done: Deal 3K damage to guardians")
			-- other kinds do not wait
			w.Progress.record(w.p, "ring", 1)
			t.expect(changes).toBe(last + 2)
			w.Progress.record(w.p, "damage", 1, {})
			w.leave(w.p)
			w.advance(5)
			t.expect(w.clean()).toBe("")
		end)
		t.it("tells all that is paid at a reset in one line, and a wing in another", function()
			local w = setup()
			finish(w, "daily")
			finish(w, "weekly")
			local coins = math.floor(8 * Rewards.perMinute(w.profile)) * 3 + math.floor(45 * Rewards.perMinute(w.profile)) * 3
			-- as if both had begun a period earlier
			w.profile.quests.day -= 1
			w.profile.quests.week -= 1
			w.advance(15)
			t.expect(w.profile.coins).toBe(coins)
			t.expect(#w.notes).toBe(2)
			t.expect(w.notes[1]).toBe(`Past quests: +{Format.short(coins)} Coins, 90 Aura points, 1 Crystal blueprint fragment`)
			t.expect(w.notes[2]).toBe("Past quests: +Shiny Shard Wings")
			t.expect(#w.reported("wing")).toBe(1)
		end)
		t.it("begins a new day by itself and pays what was left", function()
			local w = setup()
			finish(w, "daily")
			w.advance(DAY + 15)
			t.expect(w.profile.auraPoints).toBe(90)
			t.expect(w.profile.fragments).toEqual({ crystal = 1 })
			t.expect(w.profile.quests.claimed).toEqual({})
			t.expect(string.find(w.notes[1], "Past quests: +", 1, true)).toBe(1)
		end)
		t.it("reports the weekly wing for the book, not one that waits", function()
			local w = setup()
			for _, id in finish(w, "weekly") do
				w.call("QuestClaim", id)
			end
			fillStorage(w.profile)
			t.expect(select(2, w.call("QuestClaim", "w_all"))).toBe("inventory_full")
			t.expect(#w.reported("wing")).toBe(0)
			table.remove(w.profile.wings)
			t.expect(w.call("QuestClaim", "w_all").wing ~= nil).toBe(true)
			t.expect(w.reported("wing")[1].detail.how).toBe("quest")
		end)
	end)
end
