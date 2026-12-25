-- The Merchant's service: selling what is not locked, and the locks a client asks for.
local roblox = require("@lune/roblox")
local Fakes = require("./helpers/fakes")
local Profile = require("../src/shared/Profile")
local Rules = require("../src/shared/Rules")

local function setup()
	local w = Fakes.new()
	local s = { w = w, handlers = {}, changed = 0, profile = Profile.new(), at = roblox.Vector3.zero }
	local shop = {
		GetPivot = function()
			return { Position = roblox.Vector3.zero }
		end,
		IsDescendantOf = function()
			return true
		end,
	}
	local Merchant = w.load("src/server/Merchant.luau", {
		CollectionService = { GetTagged = function()
			return { shop }
		end },
		ReplicatedStorage = { Shared = { Rules = Rules } },
	}, {
		workspace = {},
		script = { Parent = {
			Data = {
				get = function()
					return s.profile
				end,
				changed = function()
					s.changed += 1
				end,
			},
			Limiter = w.Limiter,
			Remotes = { handle = function(name, f)
				s.handlers[name] = f
			end },
			Flight = { position = function()
				return s.at
			end },
		} },
	})
	Merchant.start()
	local player = {}
	function s.ask(name, ...)
		w.advance(1)
		return s.handlers[name](player, ...)
	end
	s.player = player
	return s
end

return function(t)
	t.describe("The Merchant's service", function()
		t.it("sells what is not locked and keeps the rest", function()
			local s = setup()
			s.profile.minerals = { quartz = 10, glowing_crystal = 4 }
			t.expect(s.ask("SellAll")).toBe(1000)
			t.expect(s.profile.minerals).toEqual({ glowing_crystal = 4 })
			t.expect(s.ask("SellAll")).toBe(0)
			t.expect(s.profile.minerals).toEqual({ glowing_crystal = 4 })
			s.profile.minerals.glowing_crystal = 21
			t.expect(s.ask("SellAll")).toBe(30e3)
			s.profile.minerals.glowing_crystal = 4
			t.expect(s.ask("LockMineral", "glowing_crystal", false)).toBe(true)
			t.expect(s.ask("SellAll")).toBe(120e3)
		end)
		t.it("locks from anywhere, and tells the client of it", function()
			local s = setup()
			s.at = roblox.Vector3.new(900, 0, 0)
			t.expect(s.ask("LockMineral", "quartz", true)).toBe(true)
			t.expect(s.profile.locks).toEqual({ quartz = true })
			t.expect(s.changed).toBe(1)
		end)
		t.it("goes back to keeping what an evolution needs", function()
			local s = setup()
			s.profile.minerals = { glowing_crystal = 26 }
			s.ask("LockMineral", "glowing_crystal", false)
			t.expect(s.ask("LockMineral", "glowing_crystal", "auto")).toBe(true)
			t.expect(s.ask("SellAll")).toBe(180e3)
			t.expect(s.profile.minerals).toEqual({ glowing_crystal = 20 })
		end)
		t.it("refuses anything else and changes nothing", function()
			local s = setup()
			for _, case in { { "bogus", true }, { {}, true }, { "quartz", "yes" }, { "quartz", "auto" }, { 0 / 0, false } } do
				local ok, reason = s.ask("LockMineral", case[1], case[2])
				t.expect(ok).toBeNil()
				t.expect(reason).toBe("bad_request")
			end
			t.expect(s.profile.locks).toEqual({})
			t.expect(s.changed).toBe(0)
			s.profile = nil
			t.expect(select(2, s.ask("LockMineral", "quartz", true))).toBe("no_profile")
		end)
		t.it("lets a client ask only so often", function()
			local s = setup()
			s.ask("LockMineral", "quartz", true)
			local ok, reason = s.handlers.LockMineral(s.player, "quartz", false)
			t.expect(ok).toBeNil()
			t.expect(reason).toBe("cooldown")
			t.expect(s.profile.locks.quartz).toBe(true)
		end)
	end)
end
