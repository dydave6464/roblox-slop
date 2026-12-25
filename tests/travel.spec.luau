-- The one way to move a player far (src/server/Travel.luau): load the area, hold the character, look
-- again, move. With the real Flight behind it.
local roblox = require("@lune/roblox")

local FlightRules = require("../src/shared/FlightRules")
local Layout = require("../src/shared/Layout")
local Space = require("./helpers/space")

local V, CF = roblox.Vector3, roblox.CFrame
local PAD_X = Layout.planets.crystal.pad.pos.x
local FAR = V.new(PAD_X, 520, 0)

return function(t)
	-- Starts a trip in its own thread; answers the box its result lands in.
	local function go(s, player, options, target)
		local box = {}
		s.w.spawn(function()
			box.moved, box.reason = s.Travel.go(player, target or CF.new(FAR), options)
			box.done = true
		end)
		return box
	end

	t.describe("Travel.go", function()
		t.it("asks for the area, holds the character while it loads, then moves it", function()
			local s = Space.new().start()
			local p = s.join()
			s.loading = 3
			local from = s.at(p)
			local box = go(s, p)
			t.expect(s.asked[1].at).toBe(FAR)
			t.expect(s.asked[1].limit).toBe(8)
			s.w.advance(2.9)
			t.expect(s.root(p).Anchored).toBe(true)
			t.expect(s.Travel.isMoving(p)).toBe(true)
			t.expect(s.at(p)).toBe(from)
			s.w.advance(0.2)
			t.expect(box.moved).toBe(true)
			t.expect(s.at(p)).toBe(FAR)
			t.expect(s.root(p).Anchored).toBe(false)
			t.expect(s.Travel.isMoving(p)).toBe(false)
			t.expect(s.Flight.position(p)).toBe(FAR)
		end)

		t.it("moves anyway when loading fails or takes longer than 8 seconds", function()
			for loading, seconds in { fails = 0, never = 8.1 } do
				local s = Space.new().start()
				local p = s.join()
				s.loading = loading
				local box = go(s, p)
				if seconds > 0 then
					s.w.advance(7.8)
					t.expect(box.done).toBeNil()
				end
				s.w.advance(seconds - 7.8)
				t.expect(box.moved).toBe(true)
				t.expect(s.at(p)).toBe(FAR)
				t.expect(s.root(p).Anchored).toBe(false)
			end
		end)

		t.it("holds nobody longer than the numbers by which the client's sign goes", function()
			local s = Space.new().start()
			local p = s.join()
			s.loading = "never"
			s.ground = function(_, limit)
				s.w.wait(limit)
				return true
			end
			local box = go(s, p)
			local longest = FlightRules.HOLD_GROUND + FlightRules.HOLD_LOAD
			s.w.advance(longest - 0.5)
			t.expect(box.done).toBeNil()
			s.w.advance(1)
			t.expect(box.moved).toBe(true)
		end)

		t.it("sends nobody to a planet whose ground is not there, and does not count the wait for it as loading", function()
			local s = Space.new().start()
			local p = s.join()
			local from = s.at(p)
			s.ground = function(_, limit)
				t.expect(limit).toBe(8)
				s.w.wait(8)
				return false
			end
			local box = go(s, p)
			s.w.advance(7.8)
			t.expect(box.done).toBeNil()
			s.w.advance(0.4)
			t.expect({ box.moved, box.reason }).toEqual({ false, "no_ground" })
			t.expect(s.at(p)).toBe(from)
			t.expect(s.root(p).Anchored).toBe(false)
			t.expect(#s.asked).toBe(0)
			s.ground = function()
				s.w.wait(6)
				return true
			end
			s.loading = 5
			box = go(s, p)
			s.w.advance(11.5)
			t.expect(box.moved).toBe(true)
			t.expect(s.at(p)).toBe(FAR)
		end)

		t.it("lets go of a player when the ground cannot be asked for", function()
			local s = Space.new().start()
			local p = s.join()
			local from = s.at(p)
			s.ground = function()
				s.w.wait(1)
				error("no ground here")
			end
			local box = go(s, p)
			s.w.advance(1.5)
			t.expect({ box.moved, box.reason }).toEqual({ false, "no_ground" })
			t.expect(s.at(p)).toBe(from)
			t.expect(s.root(p).Anchored).toBe(false)
			t.expect(s.Travel.isMoving(p)).toBe(false)
			t.expect(#s.w.warnings).toBe(1)
			s.ground = nil
			go(s, p)
			t.expect(s.at(p)).toBe(FAR)
		end)

		t.it("refuses a second trip during the first", function()
			local s = Space.new().start()
			local p = s.join()
			s.loading = 2
			go(s, p)
			t.expect(go(s, p, nil, CF.new(0, 600, 0)).reason).toBe("busy")
			s.w.advance(3)
			t.expect(s.at(p)).toBe(FAR)
		end)

		t.it("gives up on a player who is defeated, reborn or gone while the area loads", function()
			local function interrupted(what)
				local s = Space.new().start()
				local p = s.join()
				s.loading = 5
				local root = s.root(p)
				local box = go(s, p)
				s.w.advance(1)
				what(s, p)
				s.w.advance(0.1)
				t.expect(box.moved).toBe(false)
				t.expect(box.reason).toBe("defeated")
				t.expect(root.Anchored).toBe(false)
				t.expect(root.Position ~= FAR).toBe(true)
				t.expect(s.Travel.isMoving(p)).toBe(false)
				s.w.advance(10)
				t.expect(root.Position ~= FAR).toBe(true)
			end
			interrupted(function(s, p)
				s.defeat(p)
			end)
			interrupted(function(s, p)
				s.spawn(p, V.new(0, 504, 0))
			end)
			interrupted(function(s, p)
				s.w.leave(p)
			end)
		end)

		t.it("does not start for a defeated player", function()
			local s = Space.new().start()
			local p = s.join()
			s.defeat(p)
			t.expect(go(s, p).reason).toBe("defeated")
			t.expect(#s.asked).toBe(0)
		end)

		t.it("asks the caller again after loading, and lets go when an answer throws", function()
			local s = Space.new().start()
			local p = s.join()
			local from = s.at(p)
			t.expect(go(s, p, {
				check = function()
					return false, "closed"
				end,
			}).reason).toBe("closed")
			t.expect(go(s, p, {
				check = function()
					error("broken")
				end,
			}).reason).toBe("error")
			t.expect(s.at(p)).toBe(from)
			t.expect(s.root(p).Anchored).toBe(false)
			t.expect(go(s, p).moved).toBe(true)
		end)

		t.it("gives 12 players at once a spot of their own", function()
			for _, floating in { false, true } do
				local s = Space.new().start()
				s.loading = 1
				local players = {}
				for i = 1, 12 do
					players[i] = s.join()
				end
				for _, p in players do
					go(s, p, { floating = floating })
				end
				s.w.advance(1.5)
				for i = 1, 12 do
					t.expect((s.at(players[i]) - FAR).Magnitude <= (if floating then 55 else 12)).toBe(true)
					for j = 1, i - 1 do
						t.expect((s.at(players[i]) - s.at(players[j])).Magnitude >= 3.9).toBe(true)
					end
				end
				-- the first spot is free again a little later
				s.w.advance(6)
				local late = s.join()
				go(s, late, { floating = floating })
				s.w.advance(1.5)
				t.expect(s.at(late)).toBe(FAR)
			end
		end)

		t.it("passes through another spot first", function()
			local s = Space.new().start()
			local p = s.join(V.new(PAD_X, 505, 0))
			local pad = Layout.station.pad.pos
			go(s, p, { via = CF.new(pad.x, pad.y + 4, pad.z) }, CF.new(165, 505, 0))
			s.w.advance(3)
			t.expect(s.at(p)).toBe(V.new(165, 505, 0))
			s.moveTo(p, V.new(165, -5, 0))
			s.w.advance(0.3)
			t.expect(s.at(p).X).toBe(0) -- the station's pad, not Crystal's
		end)
	end)

	t.describe("What the client hears of a trip", function()
		local function heard(s, p)
			return s.told(p, "TravelState")
		end

		t.it("is where it goes, then its end with the way to look", function()
			local s = Space.new().start()
			local p = s.join()
			s.loading = 2
			go(s, p, { label = "Somewhere", turn = true }, CF.lookAt(FAR, FAR + V.new(0, 0, 1)))
			s.w.advance(1)
			t.expect(heard(s, p)).toEqual({ { label = "Somewhere" } })
			s.w.advance(1.5)
			local last = heard(s, p)[2]
			t.expect(#heard(s, p)).toBe(2)
			t.expect(last.label).toBeNil()
			t.expect((last.look - V.new(0, 0, 1)).Magnitude < 1e-3).toBe(true)
		end)

		t.it("says how far up to look only if the trip does", function()
			local s = Space.new().start()
			local p = s.join()
			go(s, p, { turn = true, tilt = 5 }, CF.lookAt(FAR, FAR + V.new(0, 0, 1)))
			s.w.advance(1)
			t.expect(heard(s, p)[2].tilt).toBe(5)
			go(s, p, { tilt = 5 }, CF.lookAt(FAR, FAR + V.new(0, 0, 1)))
			s.w.advance(1)
			t.expect(next(heard(s, p)[4])).toBeNil()
		end)

		t.it("is an end without a look however else the hold ends", function()
			for _, how in { "defeat", "reborn", "refused", "broken", "plain" } do
				local s = Space.new().start()
				local p = s.join()
				s.loading = 2
				go(s, p, {
					label = "Somewhere",
					turn = how ~= "plain",
					check = function()
						if how == "broken" then
							error("broken")
						end
						return how ~= "refused", "no"
					end,
				})
				s.w.advance(1)
				if how == "defeat" then
					s.defeat(p)
				elseif how == "reborn" then
					s.spawn(p, V.new(0, 504, 0))
				end
				s.w.advance(2)
				t.expect(#heard(s, p)).toBe(2)
				t.expect(next(heard(s, p)[2])).toBeNil()
			end
		end)

		t.it("says Returning and turns the camera after a defeat and after a fall, not after a pull-back", function()
			local s = Space.new().start()
			local p = s.join(V.new(PAD_X, 505, 0))
			s.w.advance(1.5)
			s.moveTo(p, V.new(PAD_X, -5, 0))
			s.w.advance(0.3)
			t.expect(#heard(s, p)).toBe(2)
			t.expect(heard(s, p)[1]).toEqual({ label = "Returning..." })
			t.expect((heard(s, p)[2].look - V.new(1, 0, 0)).Magnitude < 1e-3).toBe(true) -- toward the planet
			s.w.advance(3)
			s.defeat(p)
			s.spawn(p, V.new(0, 504, 0))
			s.w.advance(0.5)
			t.expect(heard(s, p)[3]).toEqual({ label = "Returning..." })
			t.expect((heard(s, p)[4].look - V.new(1, 0, 0)).Magnitude < 1e-3).toBe(true)
			-- a pull-back by the speed check is no trip
			s.w.advance(3)
			s.moveTo(p, V.new(PAD_X, 5000, 0))
			s.w.advance(1.5)
			t.expect(#heard(s, p)).toBe(4)
		end)
	end)

	t.describe("Respawn", function()
		local crystal, volcanic = Layout.places.crystal.center, Layout.places.volcanic.center
		local CRYSTAL_PAD = V.new(crystal.x - 200, 507, 0)
		local STATION = V.new(0, 504, 0)
		-- Defeated at `position`, then a new body at the station `seconds` ago.
		local function defeatAt(s, p, position, seconds)
			s.Flight.teleport(p, CF.new(position))
			s.w.advance(1.5)
			s.defeat(p)
			s.w.advance(5)
			s.spawn(p, STATION)
			s.w.advance(seconds or 0.5)
		end

		t.it("starts at the pad of the planet the player was defeated on or near", function()
			for _, dx in { 0, -480, 490 } do
				local s = Space.new().start()
				local p = s.join()
				defeatAt(s, p, V.new(crystal.x + dx, 560, 0))
				t.expect(s.at(p)).toBe(CRYSTAL_PAD)
				-- and a fall there comes back there
				s.w.advance(3)
				s.moveTo(p, V.new(crystal.x, -5, 0))
				s.w.advance(0.3)
				t.expect(s.at(p)).toBe(CRYSTAL_PAD)
			end
		end)

		t.it("starts at the station after a defeat anywhere else", function()
			local moon = Layout.places.hollow_moon.center
			for _, at in {
				V.new(50, 505, 0),
				V.new(1800, 600, 0),
				V.new(moon.x, moon.y, moon.z),
				V.new(volcanic.x + 480, 500, volcanic.z), -- not paid for
				V.new(Layout.places.frozen.center.x, 500, Layout.places.frozen.center.z), -- not there yet
			} do
				local s = Space.new().start()
				local p = s.join()
				defeatAt(s, p, at)
				t.expect(s.at(p)).toBe(STATION)
			end
		end)

		t.it("uses Volcanic's pad once it is paid for", function()
			local s = Space.new().start()
			local p = s.join(nil, Space.profile({ "volcanic" }, true))
			defeatAt(s, p, V.new(volcanic.x, 520, volcanic.z))
			t.expect((s.at(p) - V.new(volcanic.x - 200, 507, volcanic.z)).Magnitude < 1e-2).toBe(true)
		end)

		t.it("prefers a lit beacon, for this life only", function()
			local s = Space.new().start()
			local p = s.join()
			local beacon = V.new(1800, 600, 0)
			s.Flight.teleport(p, CF.new(crystal.x, 560, 0))
			s.w.advance(1.5)
			s.Flight.setReturnPoint(p, beacon)
			s.Flight.respawnAt(p, "crystal")
			s.defeat(p)
			s.w.advance(0.1)
			s.spawn(p, STATION)
			s.w.advance(0.5)
			t.expect(s.at(p)).toBe(beacon)
			s.Flight.setReturnPoint(p, nil)
			s.w.advance(3)
			s.defeat(p)
			s.spawn(p, STATION)
			s.w.advance(0.5)
			t.expect(s.at(p)).toBe(STATION)
		end)

		t.it("holds the new body at the station until the place is loaded, and keeps the beacon", function()
			for _, beacon in { false, true } do
				local s = Space.new().start()
				local p = s.join()
				local goal = CRYSTAL_PAD
				if beacon then
					goal = V.new(1800, 600, 0)
					s.Flight.setReturnPoint(p, goal)
				end
				s.loading = "never"
				defeatAt(s, p, if beacon then goal else V.new(crystal.x, 560, 0), 0.5)
				t.expect(s.root(p).Anchored).toBe(true)
				s.w.advance(7.4)
				t.expect(s.at(p)).toBe(STATION)
				s.w.advance(0.5)
				t.expect(s.at(p)).toBe(goal)
				t.expect(s.root(p).Anchored).toBe(false)
				t.expect(s.Flight.returnPoint(p)).toBe(if beacon then goal else nil)
			end
		end)

		t.it("tries again in the next life when defeated while the pad loads", function()
			local s = Space.new().start()
			local p = s.join()
			s.loading = 4
			defeatAt(s, p, V.new(crystal.x, 560, 0), 1)
			s.defeat(p)
			s.w.advance(5)
			s.spawn(p, STATION)
			s.w.advance(4.5)
			t.expect(s.at(p)).toBe(CRYSTAL_PAD)
			-- once there, it is forgotten
			s.Flight.teleport(p, CF.new(50, 505, 0))
			s.w.advance(1.5)
			s.defeat(p)
			s.spawn(p, STATION)
			s.w.advance(5)
			t.expect(s.at(p)).toBe(STATION)
		end)

		t.it("goes where a boss fight says, and tells it on arrival", function()
			local s = Space.new().start()
			local p = s.join()
			s.loading = 2
			local arrivals = 0
			s.Flight.respawnAt(p, "crystal", function()
				arrivals += 1
			end)
			defeatAt(s, p, V.new(1800, 600, 0), 1)
			t.expect(arrivals).toBe(0)
			s.w.advance(1.5)
			t.expect(arrivals).toBe(1)
			t.expect(s.at(p)).toBe(CRYSTAL_PAD)
		end)

		-- A new body at the station that is in the world only `seconds` later.
		local function lateBody(s, p, seconds)
			local world = p.Character.Parent
			local heard = p.spawned
			p.spawned = {}
			s.spawn(p, STATION)
			local character = p.Character
			character.Parent = nil
			p.spawned = heard
			for _, f in heard do
				f(character)
			end
			s.w.advance(seconds)
			character.Parent = world
		end

		t.it("waits for a body that is slow to come into the world, and brings it back in that life", function()
			local s = Space.new().start()
			local p = s.join()
			s.Flight.teleport(p, CF.new(crystal.x, 560, 0))
			s.w.advance(1.5)
			s.defeat(p)
			s.w.advance(1)
			lateBody(s, p, 20)
			s.w.advance(1)
			t.expect(s.at(p)).toBe(CRYSTAL_PAD)
			s.Flight.teleport(p, CF.new(50, 505, 0))
			s.w.advance(1.5)
			s.defeat(p)
			s.spawn(p, STATION)
			s.w.advance(5)
			t.expect(s.at(p)).toBe(STATION)
		end)

		t.it("keeps no way back for a later life when a body never gets a root", function()
			local s = Space.new().start()
			local p = s.join()
			s.Flight.respawnAt(p, "crystal")
			s.defeat(p)
			local heard = p.spawned
			p.spawned = {}
			s.spawn(p, STATION)
			p.spawned = heard
			local broken = p.Character
			function broken.WaitForChild() end
			for _, f in heard do
				f(broken)
			end
			s.w.advance(6)
			s.spawn(p, STATION)
			s.w.advance(1)
			t.expect(s.at(p)).toBe(STATION)
		end)

		t.it("puts 12 players defeated together side by side on the pad", function()
			local s = Space.new().start()
			local players = {}
			for i = 1, 12 do
				players[i] = s.join(V.new(crystal.x + i * 10, 560, 0))
			end
			s.w.advance(1.5)
			for _, p in players do
				s.defeat(p)
			end
			s.w.advance(1.5)
			for _, p in players do
				s.spawn(p, STATION)
			end
			s.w.advance(1)
			for i = 1, 12 do
				local away = s.at(players[i]) - CRYSTAL_PAD
				t.expect(away.Magnitude < Layout.planets.crystal.pad.radius).toBe(true)
				for j = 1, i - 1 do
					t.expect((s.at(players[i]) - s.at(players[j])).Magnitude >= 3.9).toBe(true)
				end
			end
		end)
	end)

	t.describe("Return from the void", function()
		t.it("holds a falling player while the pad loads, and goes on checking the others", function()
			local s = Space.new().start()
			local p, other = s.join(V.new(200, 505, 0)), s.join()
			s.loading = 3
			s.moveTo(p, V.new(200, -5, 0))
			s.w.advance(0.3)
			s.moveTo(p, V.new(200, -900, 0)) -- held: a client cannot fall on
			t.expect(s.at(p).Y).toBe(-5)
			s.moveTo(other, V.new(5000, 505, 0))
			s.w.advance(1.5)
			t.expect(s.at(other).X).toBe(0)
			s.w.advance(2)
			t.expect(s.at(p)).toBe(V.new(0, 507, 0))
			t.expect(#s.asked).toBe(1)
		end)
	end)
end
