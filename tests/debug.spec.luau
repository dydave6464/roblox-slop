-- Debug marks every profile it changes, so that the leaderboards leave it out.
local Ascension = require("../src/shared/Ascension")
local Catalog = require("../src/shared/Catalog")
local Fakes = require("./helpers/fakes")
local Profile = require("../src/shared/Profile")
local Rules = require("../src/shared/Rules")
local WingLimit = require("../src/shared/WingLimit")

local function serve()
	local w = Fakes.new({ studio = true })
	w.Data.start()
	local shared: any = { Catalog = Catalog, Profile = Profile, Rules = Rules, WingLimit = WingLimit }
	shared.WaitForChild = function(_, name)
		return shared[name]
	end
	local fn = {}
	local player = w.newPlayer(7)
	local Players = player.Parent
	Players.FindFirstChild = function(_, name)
		return if name == "P7" then player else nil
	end
	w.load("src/server/Debug.luau", {
		Siblings = {
			Boss = { awaken = function()
				return true
			end },
			Policy = { studioForceRestricted = function()
				return true
			end },
			Store = { processReceipt = function()
				w.markedAtSave = w.Data.get(player).debugged
				return { Name = "PurchaseGranted" }
			end },
		},
		ServerStorage = {},
		ReplicatedStorage = { WaitForChild = function()
			return shared
		end },
	}, { Instance = { new = function()
		return fn
	end } }).start()
	Players.PlayerAdded.Fire(player)
	w.settle()
	return w, player, function(op, ...)
		return fn.OnInvoke("P7", op, ...)
	end
end

return function(t)
	t.describe("Debug", function()
		t.it("marks the profile with every command that changes it, and the mark is saved", function()
			for _, call in {
				{ "coins", 5e9 }, { "wing", "phoenix", "corrupted", 3 }, { "unlock", "volcanic" }, { "pass", "coins2x", true },
				{ "left", 100 }, { "load", { coins = 5 } }, { "fight", "crystal" }, { "receipt", "id", "small" },
			} do
				local w, player, debug = serve()
				debug(table.unpack(call))
				t.expect(if w.Data.get(player).debugged then call[1] else "no mark").toBe(call[1])
				w.leave(player)
				w.advance(5)
				t.expect(Profile.reconcile(w.record(7).profile).debugged).toBe(true)
			end
			local w, _, debug = serve()
			debug("receipt", "id", "small")
			t.expect(w.markedAtSave).toBe(true) -- the store saves by itself
		end)
		t.it("does not mark for looking or for a command it refuses", function()
			local w, player, debug = serve()
			debug("get")
			debug("policy", true)
			debug("nonsense")
			debug("wing", "bogus")
			debug("load", "no table")
			t.expect(w.Data.get(player).debugged).toBeNil()
			debug("coins", 5)
			debug("nonsense")
			t.expect(w.Data.get(player).debugged).toBe(true)
		end)
		t.it("loses the mark only by a reset", function()
			local w, player, debug = serve()
			local before = debug("get")
			debug("coins", 5e9)
			debug("load", before)
			t.expect(w.Data.get(player).debugged).toBe(true)
			debug("reset")
			t.expect(w.Data.get(player).debugged).toBeNil()
			t.expect(w.Data.get(player).coins).toBe(0)
		end)
		t.it("unlocks a planet like a player does: its wings count in full after an ascension too", function()
			local w, player, debug = serve()
			local last = Ascension.planet()
			local boss = Catalog.bosses[Catalog.planets[last].boss]
			local wing = debug("wing", boss.drops[#boss.drops].wing, "corrupted", 3)
			local profile = w.Data.get(player)
			local full = Rules.wingStats(wing).coinMult
			t.expect(Rules.wingCoins(profile, wing) < full).toBe(true)
			debug("unlock", last)
			t.expect(Rules.wingCoins(profile, wing)).toBe(full)
			debug("coins", Ascension.price(0))
			profile.defeatedSince[Catalog.planets[last].boss] = 1
			t.expect((Ascension.ascend(profile, 1, 1e9))).toEqual({ ascension = 1, cube = Rules.plotCubes(profile), trail = "comet" })
			t.expect(profile.unlocked).toEqual({ crystal = true })
			t.expect(Rules.wingCoins(profile, wing)).toBe(full)
		end)
		t.it("keeps only a true mark on load", function()
			t.expect(Profile.reconcile({ debugged = "yes" }).debugged).toBeNil()
			t.expect(Profile.new().debugged).toBeNil()
		end)
	end)
end
