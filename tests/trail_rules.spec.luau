local Catalog = require("../src/shared/Catalog")
local TrailRules = require("../src/shared/TrailRules")

-- runs `seconds` at the speed speedAt(time) gives; returns how long the trail showed
local function shown(speedAt, seconds, still)
	local state, dt, total = TrailRules.new(), 1 / 60, 0
	for i = 1, math.floor(seconds * 60) do
		if TrailRules.step(state, speedAt(i * dt), dt, still == true) then
			total += dt
		end
	end
	return total
end

return function(t)
	t.describe("TrailRules", function()
		t.it("shows behind every wing in flight and not on foot", function()
			for _, wing in Catalog.wings do
				t.expect(shown(function()
					return wing.speed
				end, 2) > 1.5).toBe(true)
			end
			t.expect(shown(function()
				return 16
			end, 5)).toBe(0)
		end)
		t.it("does not show for a jump", function()
			t.expect(shown(function(at) -- up at 50 studs/s, back down just as fast, while running
				return math.sqrt(16 ^ 2 + (50 - 196.2 * math.min(at, 0.51)) ^ 2)
			end, 0.51)).toBe(0)
		end)
		t.it("stays on in a slow turn and ends when the player stops", function()
			local state = TrailRules.new()
			TrailRules.step(state, 80, 0.5, false)
			t.expect(TrailRules.step(state, 24, 0.1, false)).toBe(true)
			t.expect(TrailRules.step(state, 5, 0.1, false)).toBe(false)
			t.expect(TrailRules.step(state, 24, 1, false)).toBe(false)
		end)
		t.it("is off under ReducedMotion", function()
			t.expect(shown(function()
				return 90
			end, 3, true)).toBe(0)
		end)
		t.it("tells a portal from fast flight", function()
			t.expect(TrailRules.jumped(4 * Catalog.constants.speedCap / 30, 1 / 30)).toBe(false)
			t.expect(TrailRules.jumped(600, 1 / 60)).toBe(true)
		end)
		t.it("draws less on touch and on low graphics", function()
			for quality = 0, 10 do
				t.expect(TrailRules.isLight(true, quality)).toBe(true)
				t.expect(TrailRules.isLight(false, quality)).toBe(quality >= 1 and quality <= 3)
			end
			local full = TrailRules.amount(false, 0)
			t.expect(TrailRules.amount(false, 8)).toBe(full)
			for _, light in { TrailRules.amount(true, 0), TrailRules.amount(false, 1), TrailRules.amount(true, 10) } do
				t.expect(light.sparks <= full.sparks / 2 and light.lifetime < full.lifetime).toBe(true)
			end
		end)
	end)
end
