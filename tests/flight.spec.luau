-- The trusted position (Flight.position) and the speed check behind it, with Lune's Roblox
-- datatypes and a fake character.
local roblox = require("@lune/roblox")

local Fakes = require("./helpers/fakes")
local FlightRules = require("../src/shared/FlightRules")
local FlockRules = require("../src/shared/FlockRules")
local GunRules = require("../src/shared/GunRules")
local Layout = require("../src/shared/Layout")
local Profile = require("../src/shared/Profile")
local Rules = require("../src/shared/Rules")

local V, CF = roblox.Vector3, roblox.CFrame
local NAN = 0 / 0

local function finite(v)
	return v.X - v.X == 0 and v.Y - v.Y == 0 and v.Z - v.Z == 0
end

-- A character standing at (0, 510, 0) that the speed check has already trusted.
local function setup(options)
	options = options or {}
	local w = Fakes.new()
	local fired = {}
	local workspace = {
		FindFirstChildWhichIsA = function()
			return nil
		end,
	}
	local teleports = {}
	local hrp = {
		Anchored = false,
		Position = V.new(0, 510, 0),
		CFrame = CF.new(0, 510, 0),
		IsA = function()
			return true
		end,
	}
	local humanoid = { Health = 100, WalkSpeed = 16 }
	local character = { Parent = workspace }
	function character.FindFirstChild(_self, name)
		return if name == "HumanoidRootPart" then hrp else nil
	end
	function character.WaitForChild(_self, _name)
		return hrp
	end
	function character.FindFirstChildOfClass()
		return humanoid
	end
	function character.PivotTo(_self, cframe)
		table.insert(teleports, cframe)
		hrp.Position, hrp.CFrame = cframe.Position, cframe
	end
	local attributes = {}
	function character.SetAttribute(_self, name, value)
		attributes[name] = value
	end
	local changed -- what Flight does with a changed profile
	w.Data.onChanged = function(f)
		changed = f
	end

	local player = w.newPlayer(1)
	local spawned = {}
	player.CharacterAdded = {
		Connect = function(_self, f)
			table.insert(spawned, f)
		end,
	}
	player.Character = character

	local siblings = {}
	local services = {
		Siblings = siblings,
		CollectionService = {
			GetTagged = function()
				return options.pads or {}
			end,
		},
		ReplicatedStorage = { Shared = { Rules = Rules, FlightRules = FlightRules, FlockRules = FlockRules, Layout = Layout } },
		Remotes = {
			event = function(name)
				return {
					FireClient = function(_self, _player, ...)
						table.insert(fired, { name, ... })
					end,
				}
			end,
		},
	}
	local globals = { Vector3 = V, CFrame = CF, workspace = workspace }
	local holds = {} -- where somebody was to arrive
	siblings.Ground = { await = function(position)
		table.insert(holds, position)
		return not (options.noGround and options.noGround(position))
	end }
	siblings.Travel = w.load("src/server/Travel.luau", services, globals)
	siblings.Flight = w.load("src/server/Flight.luau", services, globals)
	local Flight = siblings.Flight
	Flight.start()

	local s = { w = w, Flight = Flight, player = player, hrp = hrp, humanoid = humanoid, teleports = teleports, fired = fired, attributes = attributes, changed = changed, holds = holds }
	function s.moveTo(position)
		hrp.Position, hrp.CFrame = position, CF.new(position)
	end
	-- A new life: the engine puts the character on the station's spawn.
	function s.respawn()
		humanoid.Health = 100
		s.moveTo(V.new(0, 504, 0))
		for _, f in spawned do
			f(character)
		end
	end
	-- Flies in a straight line at `speed` studs/s.
	function s.fly(velocity, seconds)
		for _ = 1, math.floor(seconds * 10 + 0.5) do
			s.moveTo(hrp.Position + velocity * 0.1)
			w.advance(0.1)
		end
	end
	w.advance(3) -- past the spawn grace
	return s
end

local function pad(planetId, position)
	return {
		CFrame = CF.new(position),
		Size = V.new(28, 1, 28),
		IsA = function(_self, class)
			return class == "BasePart"
		end,
		GetAttribute = function(_self, name)
			return if name == "PlanetId" then planetId else nil
		end,
	}
end

local crystal = Layout.places.crystal
local OPEN = V.new(0, 600, 1800) -- open space, where no land pulls

return function(t)
	t.describe("Flight attributes", function()
		t.it("shows an earned trail to everybody, also without a wing", function()
			local s = setup()
			local profile = Profile.new()
			s.changed(s.player, profile)
			t.expect(s.attributes.Trail).toBeNil()
			t.expect(s.attributes.WingType).toBe("starter")
			profile.trail = "stardust"
			s.changed(s.player, profile)
			t.expect(s.attributes.Trail).toBe("stardust")
			profile.wings, s.attributes.Trail = {}, nil
			s.changed(s.player, profile)
			t.expect(s.attributes.Trail).toBe("stardust")
		end)
	end)

	t.describe("Flying together", function()
		t.it("lets a player fly the granted speed, and slow down after it ends", function()
			local s = setup()
			s.fly(V.new(60, 0, 0), 2)
			s.Flight.setFlock(s.player, 0.3)
			s.fly(V.new(78 * 1.4, 0, 0), 5) -- the margin is 1.5
			s.Flight.setFlock(s.player, 0)
			s.fly(V.new(78 * 1.4, 0, 0), 1.5)
			s.fly(V.new(60, 0, 0), 5)
			t.expect(#s.teleports).toBe(0)
		end)
		t.it("stops one who goes on as if the others were still there, or was never granted anything", function()
			local s = setup()
			s.Flight.setFlock(s.player, 0.3)
			s.fly(V.new(78 * 1.4, 0, 0), 5)
			s.Flight.setFlock(s.player, 0)
			s.fly(V.new(78 * 1.4, 0, 0), 6)
			t.expect(#s.teleports > 0).toBe(true)
			local alone = setup()
			alone.fly(V.new(78 * 1.4, 0, 0), 3)
			t.expect(#alone.teleports > 0).toBe(true)
		end)
	end)

	t.describe("Flight.position", function()
		t.it("follows an honest 60 studs/s flight", function()
			local s = setup()
			for i = 1, 20 do
				s.moveTo(V.new(i * 12, 510, 0))
				s.w.advance(0.2)
				t.expect(s.Flight.position(s.player).X).toBeCloseTo(i * 12, 1e-3)
			end
			t.expect(#s.teleports).toBe(0)
		end)

		t.it("answers the trusted point for a teleported character", function()
			local s = setup()
			s.moveTo(V.new(1500, 510, 0))
			t.expect(s.Flight.position(s.player).X).toBe(0)
			-- and the character is its own again once the client moves back
			s.moveTo(V.new(10, 510, 0))
			t.expect(s.Flight.position(s.player).X).toBe(10)
		end)

		t.it("answers the trusted point for a position that is not a number", function()
			local s = setup()
			for _, bad in { V.new(NAN, 510, 0), V.new(0, NAN, 0), V.new(0, 510, math.huge) } do
				s.moveTo(bad)
				local pos = s.Flight.position(s.player)
				t.expect(finite(pos)).toBe(true)
				t.expect(pos.X).toBe(0)
			end
		end)

		t.it("is nil with no live character or no trusted point", function()
			local s = setup()
			s.humanoid.Health = 0
			t.expect(s.Flight.position(s.player)).toBeNil()
			s.w.advance(1.2) -- the check drops the baseline of a dead character
			s.humanoid.Health = 100
			t.expect(s.Flight.position(s.player)).toBeNil()
			t.expect(s.Flight.position(s.w.newPlayer(2))).toBeNil()
		end)
	end)

	t.describe("Flight speed check and NaN", function()
		t.it("snaps a NaN position back and keeps checking afterwards", function()
			local s = setup()
			s.moveTo(V.new(NAN, 510, 0))
			s.w.advance(1.2)
			t.expect(#s.teleports).toBe(1)
			t.expect(s.hrp.Position.X).toBe(0)
			s.w.advance(3)
			s.moveTo(V.new(1500, 510, 0))
			s.w.advance(1.2)
			t.expect(s.hrp.Position.X).toBe(0)
		end)

		t.it("snaps back without a rotation that is not a number", function()
			local s = setup()
			s.hrp.Position = V.new(1500, 510, 0)
			s.hrp.CFrame = CF.new(1500, 510, 0) * CF.Angles(0, NAN, 0)
			s.w.advance(1.2)
			t.expect(#s.teleports).toBe(1)
			local look = s.teleports[1].LookVector
			t.expect(finite(look)).toBe(true)
			t.expect(s.hrp.Position.X).toBe(0)
		end)
	end)

	t.describe("Flight speed check and the dodge roll", function()
		-- Runs at 26 studs/s with the slowest wings and rolls as often as `every` seconds; the position the
		-- server sees comes in lumps of `lump` seconds, as over a poor connection.
		local function run(every, lump)
			local s = setup()
			s.humanoid.WalkSpeed = GunRules.RUN
			local x, dt, seen, trusted = 0, 0.05, 0, true
			for i = 0, 20 / dt do
				local at = i * dt
				local began = at % every
				x += if began < GunRules.ROLL.seconds
					then GunRules.rollWay(began + dt) - GunRules.rollWay(began)
					else GunRules.RUN * dt
				if at - seen >= lump then
					seen = at
					s.moveTo(V.new(x, 510, 0))
				end
				trusted = trusted and s.Flight.position(s.player).X == s.hrp.Position.X
				s.w.advance(dt)
			end
			return #s.teleports, trusted
		end

		t.it("leaves somebody alone who rolls and runs", function()
			for _, lump in { 0, 0.1, 0.3 } do
				for _, every in { 0.6, 1, 4 } do -- 0.6: far more than the store gives
					local teleports, trusted = run(every, lump)
					t.expect(teleports).toBe(0)
					t.expect(trusted).toBe(true)
				end
			end
		end)
	end)

	t.describe("Flight.allowBoost", function()
		t.it("lets the player fly twice as fast only while it runs", function()
			local s = setup()
			t.expect(s.Flight.allowBoost(s.player, 2, 4)).toBe(true)
			t.expect(s.fired[#s.fired]).toEqual({ "Boost", 2, 4 })
			s.fly(V.new(120, 0, 0), 4)
			t.expect(#s.teleports).toBe(0)
			s.fly(V.new(120, 0, 0), 4)
			t.expect(#s.teleports > 0).toBe(true)
		end)

		t.it("does not pay a boost back for the time before it", function()
			local s = setup()
			s.Flight.teleport(s.player, CF.new(OPEN))
			local before = #s.teleports
			s.fly(V.new(170, 0, 0), 1.9) -- inside the grace after the teleport
			s.Flight.allowBoost(s.player, 2, 4)
			s.fly(V.new(170, 0, 0), 1.2)
			t.expect(#s.teleports > before).toBe(true)
		end)

		t.it("allows two boosts one after the other", function()
			local s = setup()
			s.Flight.allowBoost(s.player, 2, 1)
			s.fly(V.new(120, 0, 0), 1)
			s.fly(V.new(60, 0, 0), 0.3)
			s.Flight.allowBoost(s.player, 2, 1)
			s.fly(V.new(120, 0, 0), 1)
			s.fly(V.new(60, 0, 0), 3)
			t.expect(#s.teleports).toBe(0)
		end)

		t.it("allows cruise its double speed before a wide land, there only, and no more than that", function()
			local crystal = Layout.places.crystal
			for _, case in { { 1000, 118, true }, { 1000, 200, false }, { 3000, 118, false } } do
				local s = setup()
				s.Flight.teleport(s.player, CF.new(V.new(crystal.center.x - crystal.radius - case[1], 600, 0)))
				s.w.advance(3)
				local before = #s.teleports
				s.fly(V.new(case[2], 0, 0), 3)
				t.expect(#s.teleports == before).toBe(case[3])
			end
		end)

		t.it("pulls back a player who only claims a boost", function()
			local s = setup()
			s.fly(V.new(120, 0, 0), 3)
			t.expect(#s.teleports > 0).toBe(true)
		end)

		t.it("still pulls back somebody faster than the boost, and refuses nonsense", function()
			local s = setup()
			t.expect(s.Flight.allowBoost(s.player, NAN, 4)).toBe(false)
			t.expect(s.Flight.allowBoost(s.w.newPlayer(2), 2, 4)).toBe(false) -- no character
			t.expect(#s.fired).toBe(0)
			s.Flight.allowBoost(s.player, 100, 4)
			s.fly(V.new(250, 0, 0), 2.5)
			t.expect(#s.teleports > 0).toBe(true)
		end)
	end)

	t.describe("Void return and return point", function()
		t.it("leaves a player below 0 alone in open space, but not below -2000", function()
			local s = setup()
			s.Flight.teleport(s.player, CF.new(OPEN))
			s.moveTo(V.new(0, -300, 1800))
			s.w.advance(5)
			t.expect(s.hrp.Position.Y).toBe(-300)
			s.moveTo(V.new(0, -2100, 1800))
			s.w.advance(0.3)
			t.expect(s.hrp.Position.X).toBe(0)
			t.expect(s.hrp.Position.Y).toBe(510)
		end)

		t.it("leaves a player alone who floats at the wall round the locked Volcanic", function()
			local c = Layout.places.volcanic.center
			for _, beside in { 5, 50, 250 } do
				for _, side in { 1, -1 } do -- above and below
					local s = setup()
					s.w.Data.get = function()
						return { unlocked = {}, wings = {} }
					end
					local at = V.new(c.x + beside, c.y + side * math.sqrt(FlightRules.wall("volcanic") ^ 2 - beside ^ 2), c.z)
					s.Flight.teleport(s.player, CF.new(at))
					local before = #s.teleports
					for i = 1, 300 do
						s.moveTo(at + V.new(0, 0.5 * math.sin(i / 10 * math.pi / 2), 0))
						s.w.advance(0.1)
					end
					t.expect(#s.teleports).toBe(before)
				end
			end
		end)

		t.it("leaves a player alone who falls off a hidden place, floats below it and flies back", function()
			for _, id in { "hollow_moon", "wingfall_graveyard", "whisper_nebula", "long_silence" } do
				local s = setup()
				local place = Layout.places[id]
				local at = V.new(place.center.x + place.radius, place.center.y, place.center.z)
				s.Flight.teleport(s.player, CF.new(at))
				local before = #s.teleports
				s.w.advance(3)
				for _, down in { 8, 25, 27, 27, 27, 27 } do
					s.moveTo(at - V.new(0, down, 0))
					s.w.advance(1)
				end
				s.fly(V.new(0, 50, 0), 2)
				t.expect(#s.teleports).toBe(before)
				t.expect(s.Flight.position(s.player).Y > at.Y).toBe(true)
			end
		end)

		t.it("still returns a player who falls off a place", function()
			local s = setup()
			s.moveTo(V.new(200, -5, 0))
			s.w.advance(0.3)
			t.expect(s.hrp.Position.Y).toBe(510)
		end)

		t.it("brings a fallen or defeated player back to the return point", function()
			local s = setup()
			s.Flight.teleport(s.player, CF.new(OPEN))
			t.expect(s.Flight.setReturnPoint(s.player, OPEN)).toBe(true)
			s.moveTo(V.new(0, -2100, 1800))
			s.w.advance(0.3)
			t.expect(s.hrp.Position).toBe(OPEN)
			for _ = 1, 2 do -- it lasts for more than one life
				s.humanoid.Health = 0
				s.w.advance(2)
				s.respawn()
				s.w.advance(0.5)
				t.expect(s.hrp.Position).toBe(OPEN)
				s.w.advance(5)
				t.expect(s.hrp.Position).toBe(OPEN)
				t.expect(s.Flight.returnPoint(s.player)).toBe(OPEN)
			end
		end)

		t.it("forgets the return point at the next landing pad", function()
			local s = setup({ pads = { pad("station", V.new(0, 500.5, 0)), pad("crystal", V.new(crystal.center.x - 200, 500.5, 0)) } })
			s.Flight.setReturnPoint(s.player, OPEN)
			s.Flight.teleport(s.player, CF.new(crystal.center.x - 200, 505, 0))
			t.expect(s.Flight.returnPoint(s.player)).toBeNil()
			s.moveTo(V.new(crystal.center.x - 200, -5, 0))
			s.w.advance(0.3)
			t.expect(s.hrp.Position.X).toBe(crystal.center.x - 200)
			t.expect(s.hrp.Position.Y).toBe(507)
		end)

		-- pads of the station, Crystal and Volcanic; Crystal is unlocked, Volcanic only if asked
		local volcanic = Layout.places.volcanic.center
		local function setupPlanets(volcanicUnlocked)
			local s = setup({
				pads = {
					pad("station", V.new(0, 500.5, 0)),
					pad("crystal", V.new(crystal.center.x - 200, 500.5, 0)),
					pad("volcanic", V.new(volcanic.x - 200, 500.5, volcanic.z)),
				},
			})
			s.w.Data.get = function()
				return { unlocked = { crystal = true, volcanic = volcanicUnlocked }, wings = {} }
			end
			return s
		end
		-- Arrives at `near` with a beacon lit in open space, then falls there.
		local function arriveAndFall(s, near, low)
			s.Flight.teleport(s.player, CF.new(near))
			s.Flight.setReturnPoint(s.player, OPEN)
			s.w.advance(4)
			t.expect(s.hrp.Position).toBe(near)
			s.moveTo(V.new(near.X, low or -5, near.Z))
			s.w.advance(0.3)
			return s.hrp.Position
		end

		t.it("takes the pad of an unlocked planet once the player gets there", function()
			t.expect(arriveAndFall(setupPlanets(), V.new(crystal.center.x - crystal.radius + 10, 600, 0))).toBe(V.new(crystal.center.x - 200, 507, 0))
			local near = V.new(volcanic.x + 480, 600, volcanic.z)
			t.expect(arriveAndFall(setupPlanets(true), near)).toBe(V.new(volcanic.x - 200, 507, volcanic.z))
		end)

		t.it("brings a fallen player to the pad of the planet they fell from, touched or not", function()
			local function fall(s, x, z)
				s.Flight.teleport(s.player, CF.new(x, 600, z))
				s.w.advance(4)
				s.moveTo(V.new(x, -5, z))
				s.w.advance(0.3)
				return s.hrp.Position
			end
			local own, there = V.new(crystal.center.x - 200, 507, 0), V.new(volcanic.x - 200, 507, volcanic.z)
			for _, out in { crystal.radius - 10, crystal.radius + 30, crystal.radius + 390 } do
				t.expect(fall(setupPlanets(), crystal.center.x, crystal.center.z + out)).toBe(own)
			end
			-- the pad touched last was another one
			local s = setupPlanets(true)
			s.Flight.teleport(s.player, CF.new(crystal.center.x - 200, 505, 0))
			t.expect(fall(s, volcanic.x + 1400, volcanic.z)).toBe(there)
			t.expect(fall(s, 200, 0)).toBe(V.new(0, 507, 0)) -- off the station
			-- open space, far below: the last pad, here none
			s = setupPlanets()
			s.Flight.teleport(s.player, CF.new(OPEN))
			s.w.advance(4)
			s.moveTo(V.new(OPEN.X, -2100, OPEN.Z))
			s.w.advance(0.3)
			t.expect(s.hrp.Position).toBe(V.new(0, 507, 0))
		end)

		t.it("does not take a fall for a trip: who puts themselves under a planet comes back to where they were", function()
			local s = setupPlanets(true)
			s.moveTo(V.new(volcanic.x, -5, volcanic.z))
			s.w.advance(0.3)
			t.expect(s.hrp.Position).toBe(V.new(0, 507, 0))
		end)

		t.it("goes to the station at once when the planet's pad has no ground yet", function()
			local s = setup({
				pads = { pad("station", V.new(0, 500.5, 0)), pad("crystal", V.new(crystal.center.x - 200, 500.5, 0)) },
				noGround = function(position)
					return position.X > 1000
				end,
			})
			s.w.Data.get = function()
				return { unlocked = { crystal = true }, wings = {} }
			end
			s.Flight.teleport(s.player, CF.new(crystal.center.x + 1480, 600, 0))
			s.w.advance(4)
			s.moveTo(V.new(crystal.center.x + 1480, -5, 0))
			s.w.advance(3)
			t.expect(s.hrp.Position).toBe(V.new(0, 507, 0))
			t.expect(#s.holds).toBe(2) -- the planet's pad, then the station's
			t.expect(s.hrp.Anchored).toBe(false)
		end)

		t.it("keeps to a pad of the wilds of that planet", function()
			local wild = V.new(crystal.center.x + 900, 500.5, crystal.center.z)
			local s = setup({ pads = { pad("station", V.new(0, 500.5, 0)), pad("crystal", V.new(crystal.center.x - 200, 500.5, 0)), pad(nil, wild) } })
			s.w.Data.get = function()
				return { unlocked = { crystal = true }, wings = {} }
			end
			s.Flight.teleport(s.player, CF.new(wild.X, 505, wild.Z))
			s.Flight.teleport(s.player, CF.new(crystal.center.x + 1480, 600, 0))
			s.w.advance(4)
			s.moveTo(V.new(crystal.center.x + 1480, -5, 0))
			s.w.advance(0.3)
			t.expect(s.hrp.Position).toBe(V.new(wild.X, 507, wild.Z))
		end)

		t.it("keeps the return point near a planet that is still locked", function()
			local s = setupPlanets(false)
			t.expect(arriveAndFall(s, V.new(volcanic.x + FlightRules.wall("volcanic") + 13, 600, volcanic.z), -5 - FlightRules.wall("volcanic"))).toBe(OPEN)
			t.expect(s.Flight.returnPoint(s.player)).toBe(OPEN)
		end)

		t.it("takes the station's pad near the station, also after a visit to a planet", function()
			local s = setupPlanets()
			s.Flight.teleport(s.player, CF.new(crystal.center.x - 200, 505, 0))
			t.expect(arriveAndFall(s, V.new(460, 600, 0))).toBe(V.new(0, 507, 0))
			t.expect(s.Flight.returnPoint(s.player)).toBeNil()
		end)

		t.it("forgets the return point on reaching the station or a planet, not a hidden place", function()
			local moon = Layout.places.hollow_moon.center
			for _, case in {
				{ V.new(460, 600, 0), true },
				{ V.new(crystal.center.x - crystal.radius + 10, 600, 0), true },
				{ V.new(500, 600, 0), false },
				{ V.new(moon.x, moon.y, moon.z), false },
			} do
				local s = setupPlanets()
				s.Flight.teleport(s.player, CF.new(case[1]))
				s.Flight.setReturnPoint(s.player, OPEN)
				s.w.advance(4)
				t.expect(s.Flight.returnPoint(s.player) == nil).toBe(case[2])
			end
			-- then a fall goes to the pad, not to the beacon
			local s = setup()
			s.Flight.setReturnPoint(s.player, OPEN)
			s.w.advance(1.5)
			s.moveTo(V.new(200, -5, 0))
			s.w.advance(0.3)
			t.expect(s.hrp.Position.Y).toBe(510)
		end)

		t.it("does not lose the return point to the station's spawn pad", function()
			local s = setup({ pads = { pad("station", V.new(0, 500.5, 0)) } })
			s.Flight.setReturnPoint(s.player, OPEN)
			s.respawn()
			s.w.advance(4)
			t.expect(s.hrp.Position).toBe(OPEN)
		end)

		t.it("can be cleared, and refuses a point one would fall from", function()
			local s = setup()
			t.expect(s.Flight.setReturnPoint(s.player, V.new(NAN, 600, 0))).toBe(false)
			t.expect(s.Flight.setReturnPoint(s.player, V.new(1800, -3000, 0))).toBe(false)
			t.expect(s.Flight.setReturnPoint(s.w.newPlayer(2), OPEN)).toBe(false)
			t.expect(s.Flight.returnPoint(s.player)).toBeNil()
			s.Flight.setReturnPoint(s.player, V.new(600, 600, 0)) -- 380 studs off the station's edge
			local point = s.Flight.returnPoint(s.player)
			t.expect(FlightRules.inOpenSpace(point.X, point.Z)).toBe(true)
			t.expect(s.Flight.setReturnPoint(s.player, nil)).toBe(true)
			t.expect(s.Flight.returnPoint(s.player)).toBeNil()
		end)
	end)
end
