-- Speed limit, boost, open space and cruise rules shared by Flight and FlightController.
local FlightRules = require("../src/shared/FlightRules")
local Layout = require("../src/shared/Layout")

local NAN = 0 / 0

return function(t)
	t.describe("allowedDistance", function()
		t.it("is the time at the fastest of wing, last wing and walking, plus the margin", function()
			t.expect(FlightRules.allowedDistance(60, 0, 16, {}, 0, 1)).toBe(90)
			t.expect(FlightRules.allowedDistance(60, 110, 16, {}, 0, 2)).toBe(330)
			t.expect(FlightRules.allowedDistance(10, 0, 16, {}, 0, 1)).toBe(24)
		end)

		t.it("doubles only for the part of the window with the boost, and one interval after it", function()
			local boosts = { { factor = 2, startTime = 10, untilTime = 14 } }
			t.expect(FlightRules.allowedDistance(60, 0, 16, boosts, 11, 12)).toBe(180)
			t.expect(FlightRules.allowedDistance(60, 0, 16, boosts, 8, 11)).toBe(90 * 4)
			t.expect(FlightRules.allowedDistance(60, 0, 16, boosts, 14.5, 15.5)).toBe(90 * 1.5)
			t.expect(FlightRules.allowedDistance(60, 0, 16, boosts, 15, 16)).toBe(90)
			t.expect(FlightRules.allowedDistance(60, 0, 16, boosts, 8, 9)).toBe(90)
		end)

		t.it("counts two boosts in one window, each for its own time and never twice", function()
			local apart = {
				{ factor = 2, startTime = 0, untilTime = 1 },
				{ factor = 1.5, startTime = 3, untilTime = 4 },
			}
			t.expect(FlightRules.allowedDistance(60, 0, 16, apart, 0, 6)).toBe(90 * (6 + 2 + 1))
			local overlapping = {
				{ factor = 1.5, startTime = 0, untilTime = 3 },
				{ factor = 2, startTime = 2, untilTime = 4 },
			}
			t.expect(FlightRules.allowedDistance(60, 0, 16, overlapping, 0, 6)).toBe(90 * (6 + 1 + 3))
		end)
	end)

	t.describe("addBoost", function()
		t.it("caps the factor at 2 and the time at 6 seconds", function()
			local boosts = {}
			t.expect(FlightRules.addBoost(boosts, 5, 60, 100, 99)).toEqual({ factor = 2, startTime = 100, untilTime = 106 })
			t.expect(#boosts).toBe(1)
		end)

		t.it("does not add up, and never shortens or weakens a running boost", function()
			local boosts = {}
			FlightRules.addBoost(boosts, 2, 6, 100, 99)
			t.expect(FlightRules.addBoost(boosts, 1.5, 2, 102, 101)).toEqual({ factor = 2, startTime = 102, untilTime = 106 })
			t.expect(FlightRules.addBoost(boosts, 1.5, 2, 200, 107)).toEqual({ factor = 1.5, startTime = 200, untilTime = 202 })
			t.expect(#boosts).toBe(1) -- those over before the window are forgotten
		end)

		t.it("refuses what is no boost", function()
			local boosts = {}
			for _, bad in { { NAN, 4 }, { 2, NAN }, { 1, 4 }, { 0.5, 4 }, { 2, 0 }, { 2, -1 }, { "2", 4 }, { 2 } } do
				t.expect(FlightRules.addBoost(boosts, bad[1], bad[2], 0, 0)).toBeNil()
			end
			t.expect(#boosts).toBe(0)
		end)
	end)

	t.describe("stepBoost", function()
		t.it("rises and falls without a jump and is over before the allowance", function()
			local level, highest, elapsed, dt = 1, 1, 0, 1 / 60
			while elapsed < 5 do
				elapsed += dt
				local nextLevel = FlightRules.stepBoost(level, 2, 4, elapsed, dt)
				t.expect(math.abs(nextLevel - level) < 0.06).toBe(true)
				level = nextLevel
				highest = math.max(highest, level)
				if elapsed >= 4 - 0.25 then
					t.expect(level).toBe(1)
				end
			end
			t.expect(highest).toBe(2)
		end)

		t.it("goes straight on when a second ring follows", function()
			t.expect(FlightRules.stepBoost(2, 2, 4, 0, 1 / 60)).toBe(2)
		end)

		-- The client flies its own curve; the server sees late positions, and none during a freeze
		-- (afterwards they catch up at once). `freeze` starts at every moment around the boost's end.
		t.it("never breaks the server's limit with delay and short freezes", function()
			local dt = 1 / 60
			for _, wing in { 60, 110 } do
				for _, roundTrip in { 0, 0.25, 0.5 } do
					local late = math.floor(roundTrip / 2 / dt + 0.5)
					for _, seconds in { 1, 4, 6 } do
						local boosts = {}
						FlightRules.addBoost(boosts, 2, seconds, 0, 0)
						local positions, x, velocity, level = {}, 0, wing, 1
						for i = -300, 720 do -- from 5 s before the boost to 12 s after
							local elapsed = (i - late) * dt
							if elapsed >= 0 then
								level = FlightRules.stepBoost(level, 2, seconds, elapsed, dt)
							end
							velocity += (wing * level - velocity) * (1 - math.exp(-dt / 0.13))
							x += velocity * dt
							positions[i] = x
						end
						local over = seconds * 60
						for _, freeze in { 0, 18, 30 } do
							for freezeStart = over - 90, over + 120, 3 do
								local function seen(i)
									if i > freezeStart and i < freezeStart + freeze then
										i = freezeStart
									end
									return positions[i - late]
								end
								for _, window in { 61, 66, 75 } do -- checks come every 1 to 1.25 s
									for to = over - 60, over + 200, 2 do
										local from = to - window
										local moved = seen(to) - seen(from)
										local allowed =
											FlightRules.allowedDistance(wing, wing, 16, boosts, from * dt, to * dt)
										if not (moved <= allowed) then
											error(
												`wing {wing}, round trip {roundTrip}, freeze {freeze} at {freezeStart}, {seconds} s: {moved} over {allowed} at {to}`
											)
										end
									end
								end
							end
						end
					end
				end
			end
		end)
	end)

	t.describe("open space", function()
		local crystal = Layout.places.crystal

		t.it("starts 400 studs outside a place", function()
			t.expect(FlightRules.inOpenSpace(0, 0)).toBe(false)
			t.expect(FlightRules.inOpenSpace(crystal.center.x, crystal.center.z)).toBe(false)
			t.expect(FlightRules.inOpenSpace(crystal.center.x - crystal.radius - 399, 0)).toBe(false)
			t.expect(FlightRules.inOpenSpace(crystal.center.x - crystal.radius - 401, 0)).toBe(true)
		end)

		t.it("lets a player float over a planet only while it is Volcanic and locked", function()
			local volcanic = Layout.places.volcanic.center
			t.expect(FlightRules.mayFloat(volcanic.x, volcanic.z, { crystal = true })).toBe(true)
			t.expect(FlightRules.mayFloat(volcanic.x, volcanic.z, { volcanic = true })).toBe(false)
			t.expect(FlightRules.mayFloat(crystal.center.x, crystal.center.z, {})).toBe(false)
			t.expect(FlightRules.mayFloat(0, 0, {})).toBe(false)
			t.expect(FlightRules.mayFloat(1800, 0, {})).toBe(true)
			t.expect(FlightRules.mayFloat(1800, 0, nil)).toBe(true)
		end)

		t.it("returns from below 0 near a place, and from below -2000 anywhere", function()
			t.expect(FlightRules.inVoid(0, -1, 0)).toBe(true)
			t.expect(FlightRules.inVoid(0, 1, 0)).toBe(false)
			t.expect(FlightRules.inVoid(1800, -1, 0)).toBe(false)
			t.expect(FlightRules.inVoid(1800, -1999, 0)).toBe(false)
			t.expect(FlightRules.inVoid(1800, -2001, 0)).toBe(true)
			t.expect(FlightRules.inVoid(NAN, -2001, NAN)).toBe(true)
		end)

		t.it("lets a player float under the wall round a locked planet", function()
			local c = Layout.places.volcanic.center
			local under = c.y - FlightRules.wall("volcanic")
			t.expect(under < 0).toBe(true)
			t.expect(FlightRules.inVoid(c.x, under - 5, c.z, nil, {})).toBe(false)
			t.expect(FlightRules.inVoid(c.x, under - 60, c.z, nil, {})).toBe(true)
			t.expect(FlightRules.inVoid(c.x, -1, c.z, nil, { volcanic = true })).toBe(true)
		end)

		t.it("returns earlier where the engine would destroy the character first", function()
			t.expect(FlightRules.inVoid(1800, -350, 0, -500)).toBe(false)
			t.expect(FlightRules.inVoid(1800, -401, 0, -500)).toBe(true)
			t.expect(FlightRules.inVoid(1800, -1999, 0, -5000)).toBe(false)
		end)

		t.it("moves a point near a place out to where one floats", function()
			t.expect({ FlightRules.floatPoint(1800, 600, 30) }).toEqual({ 1800, 600, 30 })
			for _, id in Layout.placeOrder do
				local p = Layout.places[id]
				for degrees = 0, 330, 30 do
					local a, r = math.rad(degrees), p.radius + 300
					local px, pz = p.center.x + r * math.cos(a), p.center.z + r * math.sin(a)
					local x, y, z = FlightRules.floatPoint(px, 600, pz)
					t.expect(FlightRules.inOpenSpace(x, z)).toBe(true)
					t.expect(y).toBe(600)
					t.expect(math.sqrt((x - px) ^ 2 + (z - pz) ^ 2) < 130).toBe(true)
				end
			end
			-- the exact middle has no direction outward
			local x, _, z = FlightRules.floatPoint(0, 600, 0)
			t.expect(FlightRules.inOpenSpace(x, z)).toBe(true)
		end)
	end)

	t.describe("cruise", function()
		local crystal, edge = Layout.places.crystal.center, Layout.places.crystal.radius

		-- Steps along x from `from` to `to` in 1 stud steps; the x where cruise ended, or nil.
		local function travel(from, to)
			local leaving = FlightRules.startCruise(from, 500, 0)
			local arrived
			for x = from, to, if to > from then 1 else -1 do
				arrived, leaving = FlightRules.cruiseArrived(leaving, x, 500, 0, 1 / 60)
				if arrived then
					return x
				end
			end
			return nil
		end

		t.it("may start near a place to leave it, and ends on coming near one", function()
			t.expect(travel(100, 2000)).toBeNil()
			t.expect(travel(100, crystal.x)).toBeCloseTo(crystal.x - 900, 1) -- over its land
			t.expect(travel(2000, 0)).toBeCloseTo(620, 1)
		end)

		t.it("ends when it flies back toward the place it was leaving, or no longer away", function()
			local toxic = Layout.places.toxic -- locked, seen from the east
			local function toward(from, unlocked)
				local own = FlightRules.startCruise(toxic.center.x + from, 500, toxic.center.z, unlocked)
				for d = from, 0, -1 do
					local arrived
					arrived, own = FlightRules.cruiseArrived(own, toxic.center.x + d, 500, toxic.center.z, 1 / 60, unlocked)
					if arrived then
						return d
					end
				end
				return nil
			end
			t.expect(toward(toxic.radius + 250, {})).toBeCloseTo(toxic.radius + 244, 1)
			local leaving = FlightRules.startCruise(300, 500, 0)
			local arrived, seconds = false, 0
			while not arrived and seconds < 5 do
				seconds += 0.1
				arrived, leaving = FlightRules.cruiseArrived(leaving, 300, 500, 0, 0.1)
			end
			t.expect(seconds > 0.8 and seconds < 1.3).toBe(true)
		end)

		t.it("crosses the place it starts at without ending", function()
			t.expect(travel(-110, 2000)).toBeNil() -- the far side of the deck
			t.expect(travel(-215, 2000)).toBeNil() -- the plots behind it
			t.expect(travel(crystal.x + 200, 0)).toBeCloseTo(620, 1) -- Crystal's arena to the station
			-- switched on over a wide land it goes on until the heartland is near, and from there on out and round
			t.expect(travel(crystal.x - edge - 50, crystal.x)).toBeCloseTo(crystal.x - 900, 1)
			t.expect(travel(crystal.x - 850, crystal.x)).toBeCloseTo(crystal.x - 500, 1)
			t.expect(travel(crystal.x - 300, crystal.x + 1400)).toBeNil()
			local round = FlightRules.startCruise(crystal.x + 700, 500, 0)
			for a = 0, 360 do
				local arrived
				arrived, round = FlightRules.cruiseArrived(round, crystal.x + 700 * math.cos(math.rad(a)), 500, 700 * math.sin(math.rad(a)), 0.1)
				t.expect(arrived).toBe(false)
			end
		end)

		-- Flies from `offset` toward the centre of Volcanic; the barrier puts the player back at 710.
		local function pushBarrier(offset)
			local c = Layout.places.volcanic.center
			local length = math.sqrt(offset.x ^ 2 + offset.y ^ 2 + offset.z ^ 2)
			local x, y, z = offset.x / length, offset.y / length, offset.z / length
			local distance = length * FlightRules.barrier("volcanic") / 700
			local leaving = FlightRules.startCruise(c.x + x * distance, c.y + y * distance, c.z + z * distance, {})
			for i = 1, 600 do
				distance -= 1
				if distance < FlightRules.barrier("volcanic") then
					distance = FlightRules.barrierPush("volcanic")
				end
				local arrived
				arrived, leaving = FlightRules.cruiseArrived(
					leaving, c.x + x * distance, c.y + y * distance, c.z + z * distance, 1 / 60, {})
				if arrived then
					return i / 60
				end
			end
			return nil
		end

		t.it("goes twice as fast before a wide land, so that the way to its pad takes no longer", function()
			for id, place in Layout.places do
				local P = Layout.planets[id]
				if P then
					local flat = math.sqrt((P.pad.pos.x) ^ 2 + (P.pad.pos.z) ^ 2) - (place.radius - 500)
					t.expect(math.abs(FlightRules.tripSeconds(id, 60) - flat / 60) < 0.5).toBe(true)
				end
			end
			t.expect(FlightRules.pull(crystal.x - edge - 1000, 0, nil)).toBe(2)
			t.expect(FlightRules.pull(crystal.x - edge + 10, 0, nil)).toBe(1) -- over the land one looks round
			t.expect(FlightRules.pull(crystal.x - edge - 3000, 0, nil)).toBe(1)
			t.expect(FlightRules.pull(300, 0, nil)).toBe(1)
		end)

		t.it("ends at the barrier of a locked planet, from the side, above and below", function()
			for _, offset in {
				{ x = 705, y = 0, z = 0 },
				{ x = 0, y = 0, z = -705 },
				{ x = 0, y = 705, z = 0 },
				{ x = 0, y = -705, z = 0 },
				{ x = 490, y = 510, z = 0 }, -- above the planet's edge
			} do
				local seconds = pushBarrier(offset)
				t.expect(seconds ~= nil and seconds < 2).toBe(true)
			end
		end)

		t.it("keeps the server's barrier 200 studs off the edge, and the client's wall outside it", function()
			t.expect(FlightRules.barrier("volcanic")).toBe(Layout.places.volcanic.radius + 200)
			t.expect(FlightRules.barrierPush("volcanic")).toBe(Layout.places.volcanic.radius + 210)
			-- at the wall no speed inward is left, and in any one frame, however long, it is not passed
			t.expect(FlightRules.wallSpeed("volcanic", FlightRules.wall("volcanic"), 1 / 60)).toBeCloseTo(0, 1e-9)
			for _, dt in { 1 / 240, 1 / 60, 0.5, 3 } do
				for away = FlightRules.wall("volcanic"), 1200, 7 do
					t.expect(away - FlightRules.wallSpeed("volcanic", away, dt) * dt >= FlightRules.wall("volcanic") - 1e-6).toBe(true)
				end
			end
			-- a planet with a price is discovered before the wall is reached
			local volcanic = Layout.places.volcanic
			t.expect(FlightRules.wall("volcanic") < volcanic.radius + 230).toBe(true)
		end)

		t.it("tells a teleport from flying, also in a slow frame", function()
			t.expect(FlightRules.jumped(220 / 60, 220, 1 / 60)).toBe(false)
			t.expect(FlightRules.jumped(110, 220, 0.5)).toBe(false)
			t.expect(FlightRules.jumped(200, 60, 1 / 60)).toBe(true)
		end)
	end)

	t.describe("Heading for a tunnel", function()
		local crystal = Layout.planets.crystal
		-- the north-east mouth of the Old Mine at (-586, 569), its way in south-west, its roof 13 studs up
		local function enters(x: number, up: number, z: number, dx: number, dz: number): boolean
			local length = math.sqrt(dx * dx + dz * dz)
			return FlightRules.entersTunnel(crystal.center.x + x, crystal.groundY + up, crystal.center.z + z, dx / length, dz / length)
		end

		t.it("knows who flies to its mouth, also from the side, and who is in it", function()
			t.expect(enters(-556, 7, 541, -1, 1)).toBe(true)
			t.expect(enters(-556, 7, 541, -1, 0.3)).toBe(true)
			t.expect(enters(-604, 7, 586, -1, 1)).toBe(true)
			t.expect(enters(-604, 7, 586, 1, -1)).toBe(true) -- on the way out as well
		end)

		t.it("does not take for one who is over it, far off, turned away, or behind the hill", function()
			t.expect(enters(-556, 20, 541, -1, 1)).toBe(false)
			t.expect(enters(-604, 40, 586, -1, 1)).toBe(false)
			t.expect(enters(-500, 7, 487, -1, 1)).toBe(false)
			t.expect(enters(-556, 7, 541, 1, -1)).toBe(false)
			t.expect(enters(-640, 7, 680, 0, -1)).toBe(false)
			t.expect(FlightRules.entersTunnel(0, 503, 0, 1, 0)).toBe(false)
			t.expect(FlightRules.entersTunnel(Layout.planets.volcanic.center.x, Layout.planets.volcanic.groundY + 7, Layout.planets.volcanic.center.z, 1, 0)).toBe(false)
		end)
	end)
end
