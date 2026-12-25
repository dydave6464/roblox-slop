-- Choosing among the owned trails (src/server/Trails.luau).
local Fakes = require("./helpers/fakes")
local Profile = require("../src/shared/Profile")

return function(t)
	t.describe("WearTrail", function()
		t.it("wears an owned trail or none, and keeps it", function()
			local w = Fakes.new()
			w.Data.start()
			local handlers = {}
			w.load("src/server/Trails.luau", { Remotes = { handle = function(name, f)
				handlers[name] = f
			end } }, {}).start()
			local player = w.join(1)
			w.settle()
			local profile = w.Data.get(player)
			local function wear(...)
				w.advance(1)
				return handlers.WearTrail(player, ...)
			end
			t.expect(select(2, wear("skyglow"))).toBe("not_owned")
			profile.trails = { skyglow = true, stardust = true }
			t.expect(wear("skyglow")).toBe(true)
			t.expect(profile.trail).toBe("skyglow")
			t.expect(select(2, handlers.WearTrail(player, "stardust"))).toBe("cooldown")
			for _, bad in { true, 5, {}, 0 / 0 } do
				t.expect(select(2, wear(bad))).toBe("bad_request")
			end
			t.expect(select(2, wear(nil))).toBe("bad_request")
			t.expect(select(2, wear("prism"))).toBe("not_owned")
			t.expect(profile.trail).toBe("skyglow")
			t.expect(wear(false)).toBe(true)
			t.expect(profile.trail).toBeNil()
			t.expect(Profile.reconcile(Profile.toSave(profile)).trail).toBeNil()
			w.leave(player)
			t.expect(select(2, wear("skyglow"))).toBe("no_profile")
		end)
	end)
end
