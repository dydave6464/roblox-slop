-- When the guns of the player's slots are loaded ahead.
local Client = require("./helpers/map_client")
local Layout = require("../src/shared/Layout")

local function open()
	local s = { asked = {}, slots = { "rifle", "lance" } }
	s.w = Client.new({ stubs = {
		FightController = {
			slots = function()
				local list = {}
				for _, gunId in s.slots do
					table.insert(list, { gunId = gunId })
				end
				return list
			end,
			onChange = function(fn)
				s.changed = fn
			end,
		},
		GunVisuals = { preload = function(guns)
			table.insert(s.asked, table.concat(guns, " "))
		end },
	} })
	s.w.root.ClassName = "BasePart"
	s.w.load("GunPreload")
	function s.start()
		s.w.spawn(s.w.load("GunPreload").start)
		s.w.advance(0.1)
	end
	return s
end

local arena = Layout.planets.crystal.arena.center

return function(t)
	t.describe("The guns of the slots", function()
		t.it("load once on coming near an arena, and again when the slots change", function()
			local s = open()
			s.w.stand(arena.x + 450, arena.y, arena.z)
			s.start()
			s.w.advance(3)
			t.expect(#s.asked).toBe(0)
			s.w.stand(arena.x + 390, arena.y, arena.z)
			s.w.advance(3)
			t.expect(s.asked).toEqual({ "rifle lance" })
			s.slots = { "rifle", "launcher" }
			s.changed()
			s.changed()
			s.w.advance(3)
			t.expect(s.asked).toEqual({ "rifle lance", "rifle launcher" })
			t.expect(table.concat(s.w.errors, "; ")).toBe("")
		end)
		t.it("load with the warning of a guardian, wherever one is", function()
			local s = open()
			s.w.stand(arena.x + 5000, arena.y, arena.z)
			s.start()
			s.w.fire("BossState", { planetId = "crystal", state = "idle" })
			t.expect(#s.asked).toBe(0)
			s.w.fire("BossState", { planetId = "crystal", state = "warning" })
			s.w.fire("BossState", { planetId = "crystal", state = "active" })
			t.expect(s.asked).toEqual({ "rifle lance" })
			-- after it, a change of the slots waits for the next one
			s.w.fire("BossState", { planetId = "crystal", state = "cooldown" })
			s.slots = { "gatling" }
			s.changed()
			s.w.advance(3)
			t.expect(#s.asked).toBe(1)
		end)
		t.it("are not asked for before there is a profile", function()
			local s = open()
			s.slots = {}
			s.w.stand(arena.x, arena.y, arena.z)
			s.start()
			s.w.advance(2)
			t.expect(#s.asked).toBe(0)
			s.slots = { "rifle" }
			s.w.advance(1.1)
			t.expect(s.asked).toEqual({ "rifle" })
		end)
	end)
end
