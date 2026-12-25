-- The numbers behind the screen of a fight: crosshair, rolls, slots, health, the line of the first one.
local Catalog = require("../src/shared/Catalog")
local GunRules = require("../src/shared/GunRules")
local GunView = require("../src/shared/GunView")
local Profile = require("../src/shared/Profile")

return function(t)
	t.describe("GunView slots", function()
		t.it("follow one another with the wheel, around the ends", function()
			t.expect(GunView.step(1, 3, false)).toBe(2)
			t.expect(GunView.step(3, 3, false)).toBe(1)
			t.expect(GunView.step(1, 3, true)).toBe(3)
			t.expect(GunView.step(1, 1, true)).toBe(1)
			t.expect(GunView.step(1, 0, true)).toBe(1)
		end)
		t.it("are covered less and less while the weapon changes", function()
			t.expect(GunView.cover(0, 0.45)).toBe(1)
			t.expect(GunView.cover(0.225, 0.45)).toBeCloseTo(0.5)
			t.expect(GunView.cover(5, 0.45)).toBe(0)
			t.expect(GunView.cover(0, 0)).toBe(0)
		end)
	end)

	t.describe("GunView.rolls", function()
		t.it("fills them one after the other and says how long the next one takes", function()
			local fills, wait = GunView.rolls(2, 1)
			t.expect(fills).toEqual({ 1, 1 })
			t.expect(wait).toBeNil()
			fills, wait = GunView.rolls(1, 0.25)
			t.expect(fills).toEqual({ 1, 0.25 })
			t.expect(wait).toBe(3)
			fills, wait = GunView.rolls(0, 0.5)
			t.expect(fills).toEqual({ 0.5, 0 })
			t.expect(wait).toBe(2)
		end)
	end)

	t.describe("GunView.health", function()
		t.it("fills the bar, rounds up, and is low under 30 percent", function()
			local function all(...)
				return table.pack(GunView.health(...))
			end
			t.expect(all(72, 100)).toEqual({ 0.72, "72/100", false, n = 3 })
			t.expect(all(30, 100)).toEqual({ 0.3, "30/100", false, n = 3 })
			t.expect(all(0.2, 100)).toEqual({ 0.002, "1/100", true, n = 3 })
			t.expect(all(120, 100)).toEqual({ 1, "100/100", false, n = 3 })
			t.expect(all(0, 100)).toEqual({ 0, "0/100", true, n = 3 })
			t.expect(all(0 / 0, 0 / 0)).toEqual({ 0, "0/0", true, n = 3 })
		end)
	end)

	t.describe("The crosshair", function()
		t.it("opens with every shot, more for a heavy one, and closes again", function()
			for gunId in GunRules.guns do
				local rest = GunView.open(gunId, 10, false)
				t.expect(GunView.open(gunId, 0, false) > rest).toBe(true)
				t.expect(GunView.open(gunId, 0, true)).toBe(rest) -- ReducedMotion
			end
			local function kick(gunId)
				return GunView.open(gunId, 0, false) - GunView.open(gunId, 10, false)
			end
			t.expect(kick("launcher") > kick("gatling")).toBe(true)
			t.expect(GunView.open("scatter", 10, false) > GunView.open("rifle", 10, false)).toBe(true)
			t.expect(GunView.open("rifle", -math.huge, false) >= 0).toBe(true)
		end)
		t.it("marks a hit for a moment", function()
			t.expect(GunView.hitMark(0)).toBe(1)
			t.expect(GunView.hitMark(1)).toBe(0)
			t.expect(GunView.hitMark(math.huge)).toBe(0)
		end)
	end)

	t.describe("The line of the first fight", function()
		t.it("has the words of the device, and is there until it was told", function()
			local p = Profile.new()
			t.expect(string.find(GunView.firstLine(p, false), "Q to roll", 1, true) ~= nil).toBe(true)
			t.expect(string.find(GunView.firstLine(p, true), "tap Roll", 1, true) ~= nil).toBe(true)
			t.expect(GunView.firstLine(p, false, "volcanic")).toBe("Your wings are a gun now. Hold to fire, Q to roll. Jump over the lava")
			for planetId, planet in Catalog.planets do
				local hint = Catalog.bosses[planet.boss].hint
				t.expect(#hint > 0 and #hint <= 24).toBe(true) -- the line has room for no more
				for _, touch in { false, true } do
					t.expect(string.sub(GunView.firstLine(p, touch, planetId), -#hint)).toBe(hint)
				end
				t.expect(string.find(hint, "lava", 1, true) ~= nil).toBe(planetId == "volcanic")
			end
			p.gunsTold = true
			t.expect(GunView.firstLine(p, false, "volcanic")).toBeNil()
			t.expect(GunView.firstLine(p, false)).toBeNil()
			t.expect(GunView.firstLine(nil, false)).toBeNil()
		end)
	end)
end
