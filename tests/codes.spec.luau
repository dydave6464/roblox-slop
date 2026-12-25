-- Codes: reading, times, once per player (src/shared/CodeRules.luau) and the server side with its list.
local fs = require("@lune/fs")
local luau = require("@lune/luau")

local CodeRules = require("../src/shared/CodeRules")
local Fakes = require("./helpers/fakes")
local Profile = require("../src/shared/Profile")
local Rewards = require("../src/shared/Rewards")
local Rules = require("../src/shared/Rules")

local CodeList = luau.load(luau.compile(fs.readFile("src/server/CodeList.luau")), { debugName = "CodeList" })()

local LIST = {
	GIFT = { reward = { auraPoints = 10 } },
	SOON = { reward = { auraPoints = 10 }, from = 100, to = 200 },
	WING = { reward = { wing = { wingType = "fire", mutation = "shiny" } } },
}

local function serve(list)
	local w = Fakes.new()
	w.Data.start()
	local handlers = {}
	local Players = {
		PlayerRemoving = { Connect = function(_, f)
			w.removing = f
		end },
		GetPlayerByUserId = function(_, id)
			for _, p in w.players do
				if p.UserId == id and p.Parent then
					return p
				end
			end
			return nil
		end,
	}
	w.load("src/server/Codes.luau", {
		Siblings = { CodeList = list or CodeList },
		Players = Players,
		Remotes = { handle = function(name, f)
			handlers[name] = f
		end },
		ReplicatedStorage = { Shared = { CodeRules = CodeRules } },
	}, {}).start()
	local player = w.join(1)
	w.settle()
	return w, player, handlers.RedeemCode
end

return function(t)
	t.describe("CodeRules", function()
		t.it("reads a code whatever its case and spaces", function()
			t.expect(CodeRules.read(" wi ngs\n")).toBe("WINGS")
			for _, bad in { "", "   ", 5, true, {}, string.rep("x", 41), string.rep("x", 1e6) } do
				t.expect(CodeRules.read(bad)).toBeNil()
			end
			t.expect(CodeRules.read(nil)).toBeNil()
		end)
		t.it("gives a code once, also after saving and loading", function()
			local p = Profile.new()
			t.expect(CodeRules.redeem(p, LIST, "gift", 1).auraPoints).toBe(10)
			t.expect(select(2, CodeRules.redeem(p, LIST, "GIFT", 1))).toBe("used")
			local again = Profile.reconcile(Profile.toSave(p))
			t.expect(select(2, CodeRules.redeem(again, LIST, "GIFT", 1))).toBe("used")
			t.expect(again.auraPoints).toBe(10)
		end)
		t.it("counts from its start until its end, and does not betray one that has not begun", function()
			local p = Profile.new()
			t.expect(select(2, CodeRules.redeem(p, LIST, "soon", 99))).toBe("unknown")
			t.expect(select(2, CodeRules.redeem(p, LIST, "soon", 200))).toBe("over")
			t.expect(next(p.codes)).toBeNil()
			t.expect(CodeRules.redeem(p, LIST, "soon", 100) ~= nil).toBe(true)
			t.expect(select(2, CodeRules.redeem(p, LIST, "nope", 100))).toBe("unknown")
		end)
		t.it("keeps the code when the wing storage is full", function()
			local p = Profile.new()
			while Rules.addWing(p, "fire", 0) do
			end
			t.expect(select(2, CodeRules.redeem(p, LIST, "wing", 1))).toBe("inventory_full")
			t.expect(p.codes.WING).toBeNil()
			table.remove(p.wings)
			t.expect(CodeRules.redeem(p, LIST, "wing", 1).wing.mutation).toBe("shiny")
		end)
	end)

	t.describe("Codes service", function()
		t.it("has a list of proper codes, WINGS among them", function()
			t.expect(CodeList.WINGS ~= nil).toBe(true)
			for code, entry in CodeList do
				t.expect(CodeRules.read(code)).toBe(code)
				t.expect(entry.from == nil or entry.to == nil or entry.from < entry.to).toBe(true)
				t.expect(Rewards.give(Profile.new(), entry.reward) ~= nil).toBe(true)
			end
		end)
		t.it("stays on the server", function()
			for _, dir in { "src/shared", "src/client" } do
				for _, file in fs.readDir(dir) do
					t.expect(string.find(fs.readFile(dir .. "/" .. file), "[%.\"]CodeList")).toBeNil()
				end
			end
		end)
		t.it("allows five tries a minute, also after joining again", function()
			local w, player, redeem = serve()
			for _ = 1, 5 do
				t.expect(select(2, redeem(player, "guess"))).toBe("unknown")
			end
			t.expect(select(2, redeem(player, "WINGS"))).toBe("too_many")
			w.removing(player)
			w.leave(player)
			w.advance(10)
			local again = w.join(1)
			w.settle()
			t.expect(select(2, redeem(again, "WINGS"))).toBe("too_many")
			w.advance(51)
			t.expect(redeem(again, "WINGS").auraPoints).toBe(50)
			t.expect(w.Data.get(again).coins > 0).toBe(true)
			t.expect(select(2, redeem(again, "WINGS"))).toBe("used")
			t.expect(#w.errors).toBe(0)
		end)
		t.it("reports a wing for the book", function()
			local w, player, redeem = serve(LIST)
			redeem(player, "wing")
			t.expect(w.reported("wing")[1].detail).toEqual({ wingType = "fire", mutation = "shiny", how = "code" })
		end)
	end)
end
