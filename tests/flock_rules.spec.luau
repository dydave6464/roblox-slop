-- Flying together: who counts, how much faster, and that the speed check knows what was granted.
local Catalog = require("../src/shared/Catalog")
local FlightRules = require("../src/shared/FlightRules")
local FlockRules = require("../src/shared/FlockRules")

local NAN = 0 / 0

local function v(x, y, z)
	return { x = x, y = y or 0, z = z or 0 }
end

-- A velocity of `speed`, turned by `degrees` from the x axis.
local function way(degrees, speed)
	return v(math.cos(math.rad(degrees)) * speed, 0, math.sin(math.rad(degrees)) * speed)
end

return function(t)
	t.describe("FlockRules.together", function()
		t.it("needs 60 studs, both flying, and at most 45 degrees between their ways", function()
			local together = FlockRules.together
			t.expect(together(v(0), way(0, 60), v(60), way(0, 110))).toBe(true)
			t.expect(together(v(0), way(0, 60), v(60.1), way(0, 60))).toBe(false)
			t.expect(together(v(0), way(0, 60), v(30, 30, 30), way(44, 60))).toBe(true)
			t.expect(together(v(0), way(0, 60), v(30), way(46, 60))).toBe(false)
			t.expect(together(v(0), way(0, 60), v(30), way(180, 60))).toBe(false)
			t.expect(together(v(0), way(0, 60), v(30), v(0))).toBe(false) -- somebody floating there is no partner
			t.expect(together(v(0), way(0, 20), v(30), way(0, 20))).toBe(false)
		end)
		t.it("is false for what is not a number", function()
			t.expect(FlockRules.together(v(NAN), way(0, 60), v(0), way(0, 60))).toBe(false)
			t.expect(FlockRules.together(v(0), v(NAN), v(0), way(0, 60))).toBe(false)
		end)
	end)

	t.describe("FlockRules.speed", function()
		t.it("gives 10 % for each other one, at most 30 %", function()
			t.expect(FlockRules.bonus(0)).toBe(0)
			t.expect(FlockRules.bonus(1)).toBeCloseTo(0.1)
			t.expect(FlockRules.bonus(3)).toBeCloseTo(0.3)
			t.expect(FlockRules.bonus(11)).toBeCloseTo(0.3)
		end)
		t.it("adds to a ring, never goes beyond the top speed, and never makes a boost less", function()
			t.expect(FlockRules.speed(60, 1, 0.3)).toBeCloseTo(78)
			t.expect(FlockRules.speed(60, 2, 0.3)).toBeCloseTo(138)
			t.expect(FlockRules.speed(110, 2, 0.3)).toBe(220)
			t.expect(FlockRules.speed(120, 2, 0.3)).toBe(240) -- as without the others
			for _, speed in { 16, 60, 110 } do
				for _, boost in { 1, 1.5, 2 } do
					t.expect(FlockRules.speed(speed, boost, 0)).toBe(speed * boost)
				end
			end
		end)
		t.it("has a top that is the fastest wings in the strongest ring", function()
			local best = 0
			for _, wing in Catalog.wings do
				best = math.max(best, wing.speed)
			end
			t.expect(FlockRules.TOP >= best * 2).toBe(true)
			t.expect(FlockRules.TOP <= 220).toBe(true)
		end)
		t.it("comes and goes in a second", function()
			local level = 0
			for _ = 1, 30 do
				level = FlockRules.step(level, 0.3, 1 / 60)
			end
			t.expect(level).toBeCloseTo(0.15, 1e-6)
			t.expect(FlockRules.step(level, 0.3, 5)).toBe(0.3)
			t.expect(FlockRules.step(0.3, 0, 0.5)).toBeCloseTo(0.15)
		end)
	end)

	t.describe("What was granted", function()
		local function allowed(spans, from, now)
			return FlightRules.allowedDistance(60, 0, 16, {}, from, now, spans)
		end
		t.it("counts from the moment of the grant until the client has slowed down, and no longer", function()
			local spans = {}
			FlockRules.grant(spans, 0.2, 10, 9)
			t.expect(allowed(spans, 9, 10)).toBeCloseTo(90)
			t.expect(allowed(spans, 9.5, 10.5)).toBeCloseTo(90 * 1.1)
			t.expect(allowed(spans, 20, 21)).toBeCloseTo(90 * 1.2)
			FlockRules.grant(spans, 0, 30, 29)
			t.expect(allowed(spans, 31, 32)).toBeCloseTo(90 * 1.2)
			t.expect(allowed(spans, 33, 34)).toBeCloseTo(90)
			FlockRules.grant(spans, 0, 34, 33)
			t.expect(#spans).toBe(0)
		end)
		t.it("does not add up when partners come and go all the time, and the list stays short", function()
			local spans = {}
			for i = 1, 400 do
				local now = i * 0.2
				FlockRules.grant(spans, (i % 4) * 0.1, now, now - 1)
				t.expect(allowed(spans, now - 1, now) <= 90 * 1.3 + 1e-6).toBe(true)
			end
			t.expect(#spans < 25).toBe(true)
		end)
		t.it("never grants more than the most", function()
			local spans = {}
			FlockRules.grant(spans, 5, 0, 0)
			t.expect(allowed(spans, 1, 2)).toBeCloseTo(90 * 1.3)
		end)

		-- An honest client: it hears of each change `delay` later and flies as fast as it may; the server sees where
		-- it was `delay` ago, and looks every second. Even without the check's margin nobody flies too far.
		t.it("covers an honest client on a slow line, with and without a ring", function()
			for _, delay in { 0, 0.1, 0.25 } do
				for _, wings in { 60, 110 } do
					for _, ring in { 1, 2 } do
						local spans, boosts, news = {}, {}, {}
						local dt = 1 / 60
						local x, level, goal = 0, 0, 0
						local trail = {} -- where it was, frame by frame
						local lastX, lastNow, worst = 0, 0, 0
						if ring > 1 then
							boosts = { { factor = ring, startTime = 0, untilTime = math.huge } }
						end
						for frame = 1, 60 * 40 do
							local now = frame * dt
							if frame % 90 == 0 then
								local new = ({ 0.3, 0, 0.1, 0.2, 0 })[(frame // 90) % 5 + 1]
								FlockRules.grant(spans, new, now, lastNow)
								table.insert(news, { at = now + delay, level = new })
							end
							while news[1] and news[1].at <= now do
								goal = table.remove(news, 1).level
							end
							level = FlockRules.step(level, goal, dt)
							x += FlockRules.speed(wings, ring, level) * dt
							trail[frame] = x
							if frame % 60 == 0 then
								local seen = trail[math.max(1, frame - math.floor(delay * 60))]
								local allow = FlightRules.allowedDistance(wings, 0, 16, boosts, lastNow, now, spans)
								worst = math.max(worst, (seen - lastX) / (allow / FlightRules.SPEED_MARGIN))
								lastX, lastNow = seen, now
							end
						end
						t.expect(worst <= 1.001).toBe(true)
						t.expect(worst > 0.9).toBe(true)
					end
				end
			end
		end)
	end)
end
