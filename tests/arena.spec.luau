-- The arena's service (src/server/Arena.luau) with the real Flight and Travel: the timetable, the way there
-- and back from everywhere, defeats and falls, and that each event pays once.
local roblox = require("@lune/roblox")

local FlightRules = require("../src/shared/FlightRules")
local Gather = require("../src/shared/Gather")
local GatherPaid = require("../src/shared/GatherPaid")
local Layout = require("../src/shared/Layout")
local LeviathanRules = require("../src/shared/LeviathanRules")
local Profile = require("../src/shared/Profile")
local Space = require("./helpers/space")

local V, CF = roblox.Vector3, roblox.CFrame
local spec = Layout.starArena
local MIDDLE = V.new(spec.center.x, spec.floorY, spec.center.z)
local PAD = V.new(spec.pad.x, spec.pad.y, spec.pad.z)
local HOME = V.new(0, 504, 0)
local OPEN = V.new(-3000, 700, 5000) -- in open space

-- options: kind = the event whose way in opens in 5 seconds; ground = height of solid ground everywhere, or
-- fn(position) -> height; full = fn(position) -> something stands there; studio
local function arena(options)
	options = options or {}
	local s = Space.new()
	local w = s.w
	w.studio = options.studio or false
	table.insert(s.pads, {
		CFrame = CF.new(PAD.X, PAD.Y - 0.4, PAD.Z),
		Size = V.new(28, 1, 28),
		GetAttribute = function(_, name)
			return if name == "PlanetId" then "star_arena" else nil
		end,
		IsA = function(_, class)
			return class == "BasePart"
		end,
		IsDescendantOf = function()
			return true
		end,
	})
	s.fighting, s.carrying, s.fights, s.calmed, s.calls = {}, {}, {}, {}, {}
	s.siblings.Fights = { planetOf = function(p)
		return s.fighting[p]
	end }
	s.siblings.Boss = { fights = function()
		return s.fights
	end }
	s.siblings.Places = { isCarrying = function(p)
		return s.carrying[p] == true
	end }
	s.siblings.Meditation = { stop = function(p)
		s.calmed[p] = true
	end }
	s.services.ReplicatedStorage.Shared.Gather = Gather
	s.services.ReplicatedStorage.Shared.GatherPaid = GatherPaid
	s.saves = 0
	w.Data.saveNow = function()
		s.saves += 1
		return true
	end
	local attributes, watching = {}, nil
	s.workspace = {
		Raycast = function(_, from, way)
			local ground = if type(options.ground) == "function" then options.ground(from) else options.ground
			if ground and ground <= from.Y and ground >= from.Y + way.Y then
				return { Position = V.new(from.X, ground, from.Z) }
			end
			return nil
		end,
		GetPartBoundsInBox = function(_, box)
			return if options.full and options.full(box.Position) then { {} } else {}
		end,
		GetAttribute = function(_, name)
			return attributes[name]
		end,
		SetAttribute = function(_, name, value)
			attributes[name] = value
			if watching and value ~= nil then
				watching()
			end
		end,
		GetAttributeChangedSignal = function()
			return { Connect = function(_, f)
				watching = f
			end }
		end,
	}
	local function params()
		return {}
	end
	s.Arena = s.load("Arena", {
		workspace = s.workspace,
		RaycastParams = { new = params },
		OverlapParams = { new = params },
		Enum = { RaycastFilterType = { Exclude = "Exclude" } },
		print = function() end,
	})
	for _, kind in options.kinds or Gather.order do
		s.Arena.on(kind, {
			start = function(event)
				table.insert(s.calls, "start " .. event.id)
				if options.startFails then
					error("start broke")
				end
			end,
			stop = function(event)
				table.insert(s.calls, "stop " .. event.id)
			end,
		})
	end
	if options.kind then
		s.event = Gather.next(w.time(), options.kind)
		w.advance(s.event.opensAt - w.time() - (options.before or 5))
	end
	s.start()
	s.Arena.start()

	local join = s.join
	function s.join(position, profile)
		local attributes = {}
		local on = w.newPlayer
		w.newPlayer = function(id)
			local p = on(id)
			p.GetAttribute = function(_, name)
				return attributes[name]
			end
			p.SetAttribute = function(_, name, value)
				attributes[name] = value
			end
			return p
		end
		local player = join(position, profile)
		w.newPlayer = on
		return player
	end
	-- Runs one of the two trips to its end.
	function s.ask(what, player, seconds)
		local box = {}
		w.spawn(function()
			box.moved, box.why = s.Arena[what](player)
			box.done = true
		end)
		w.advance(seconds or 0.5)
		return box.moved, box.why, box
	end
	return s
end

return function(t)
	local function near(a, b, most)
		local away = (a - b).Magnitude
		if away > most then
			error(`{a} is {away} studs from {b}`, 2)
		end
	end
	local function openArena(options)
		options = options or {}
		options.kind = options.kind or "star_heart"
		local s = arena(options)
		s.w.advance(10)
		return s
	end

	t.describe("Arena timetable", function()
		t.it("opens the way in, starts and stops, each once, and tells the clients", function()
			local s = arena({ kind = "leviathan" })
			s.w.advance(4)
			t.expect(#s.toAll).toBe(0)
			s.w.advance(2)
			t.expect(#s.toAll).toBe(1)
			t.expect(s.toAll[1].name).toBe("ArenaEvent")
			t.expect(s.toAll[1].args[1].id).toBe(s.event.id)
			t.expect(s.Arena.current()).toBeNil()
			s.w.advance(180)
			t.expect(s.calls).toEqual({ "start " .. s.event.id })
			t.expect(s.Arena.current().id).toBe(s.event.id)
			s.w.advance(360)
			t.expect(s.calls).toEqual({ "start " .. s.event.id, "stop " .. s.event.id })
			t.expect(s.Arena.current()).toBeNil()
			t.expect(#s.toAll).toBe(2)
			t.expect(s.toAll[2].args[1]).toBeNil()
			t.expect(#s.w.errors).toBe(0)
		end)

		t.it("starts late with 60 seconds of the way in left, and leaves the event out with less", function()
			for before, begins in { [-119] = true, [-121] = false, [-200] = false } do
				local s = arena({ kind = "star_heart", before = before })
				s.w.advance(125)
				t.expect(#s.calls > 0).toBe(begins)
				t.expect(s.Arena.current() ~= nil).toBe(begins)
			end
		end)

		t.it("does not hold what nobody has registered for, but holds the next", function()
			local s = arena({ kind = "star_heart", kinds = { "leviathan" } })
			s.w.advance(600)
			t.expect(#s.toAll).toBe(0)
			s.w.advance(1800)
			t.expect(#s.calls >= 1).toBe(true)
		end)

		t.it("ends early once, and does not begin it again", function()
			local s = openArena()
			s.w.advance(200)
			local event = s.Arena.current()
			s.Arena.finish(event)
			s.Arena.finish(event)
			t.expect(s.calls).toEqual({ "start " .. event.id, "stop " .. event.id })
			s.w.advance(400)
			t.expect(#s.calls).toBe(2)
		end)

		t.it("does not open one again that was closed, also after another one outside the timetable", function()
			local s = arena({ kind = "star_heart", studio = true })
			s.w.advance(10)
			t.expect(s.toAll[1].args[1].id).toBe(s.event.id) -- its way in is open
			s.workspace:SetAttribute("TestGather", "leviathan") -- goes in its place
			s.w.advance(17)
			local other = s.Arena.current()
			t.expect(other.kind).toBe("leviathan")
			s.Arena.finish(other)
			s.w.advance(300)
			t.expect(s.calls).toEqual({ "start " .. other.id, "stop " .. other.id })
			t.expect(s.Arena.current()).toBeNil()
		end)

		t.it("opens one more outside the timetable, not while another is on or comes soon", function()
			local s = arena({ kind = "leviathan", before = 1000 })
			local before = s.w.time()
			t.expect(s.Arena.extraAt(before)).toBe(before)
			local extra = s.Arena.extra("star_heart")
			t.expect(extra.opensAt).toBe(before)
			t.expect(s.toAll[1].args[1].id).toBe(extra.id)
			t.expect(s.Arena.extra("star_heart")).toBeNil() -- one is on
			t.expect(s.Arena.extraAt(before)).toBe(extra.endsAt)
			s.w.advance(200)
			t.expect(s.calls).toEqual({ "start " .. extra.id })
			s.Arena.finish(s.Arena.current())
			t.expect(s.calls[2]).toBe("stop " .. extra.id)
			-- 620 seconds before the leviathan starts there is room again; 40 later there is not
			t.expect(s.Arena.extraAt(s.w.time())).toBe(s.w.time())
			s.w.advance(400)
			t.expect(s.Arena.extra("star_heart")).toBeNil()
			t.expect(s.Arena.extraAt(s.w.time())).toBe(s.event.endsAt)
			s.w.advance(s.event.startsAt - s.w.time() + 1) -- the timetable goes on
			t.expect(s.calls[3]).toBe("start " .. s.event.id)
			s.Arena.finish(s.Arena.current()) -- over early: there is room at once, and it does not begin again
			local second = s.Arena.extra("star_heart")
			t.expect(second ~= nil).toBe(true)
			s.w.advance(190)
			s.Arena.finish(s.Arena.current())
			s.w.advance(300)
			t.expect(#s.calls).toBe(6)
			t.expect(arena({ kinds = { "leviathan" } }).Arena.extra("star_heart")).toBeNil() -- nobody has registered for it
			t.expect(#s.w.errors).toBe(0)
		end)

		t.it("says for a later time when there is room, also in the middle of one of the timetable", function()
			local s = arena({ kind = "leviathan", before = 1000 })
			local starts, ends = s.event.startsAt, s.event.endsAt
			for after, wanted in {
				[starts - 601] = starts - 601, [starts - 300] = ends, [starts] = ends, [starts + 60] = ends, [ends - 1] = ends, [ends] = ends, [ends + 60] = ends + 60,
			} do
				t.expect(s.Arena.extraAt(after) - starts).toBe(wanted - starts)
			end
			-- it runs, and is over early: from then on it is not in the way
			s.w.advance(starts - s.w.time() + 10)
			t.expect(s.calls).toEqual({ "start " .. s.event.id })
			t.expect(s.Arena.extraAt(s.w.time() + 60)).toBe(ends)
			s.Arena.finish(s.Arena.current())
			t.expect(s.Arena.extraAt(s.w.time() + 60)).toBe(s.w.time() + 60)
		end)

		t.it("goes on when a handler fails", function()
			local s = openArena({ startFails = true })
			s.w.advance(600)
			t.expect(#s.calls).toBe(2)
			t.expect(#s.w.warnings).toBe(1)
		end)

		t.it("has a test switch in Studio only, whose players stay off the leaderboards", function()
			for _, studio in { true, false } do
				local s = arena({ studio = studio })
				s.join()
				s.workspace:SetAttribute("TestGather", "star_heart")
				s.w.advance(17)
				t.expect(#s.calls).toBe(if studio then 1 else 0)
				s.join()
				t.expect(s.profiles[s.w.players[2]].debugged == true).toBe(studio)
				t.expect(s.workspace:GetAttribute("TestGather")).toBe(if studio then nil else "star_heart")
			end
		end)
	end)

	t.describe("Arena.join", function()
		t.it("loads the arena first, then puts the player on it, looking at the middle", function()
			local s = openArena()
			local p = s.join()
			s.loading = 3
			local _, _, box = s.ask("join", p, 2)
			t.expect(box.done).toBeNil()
			near(s.asked[#s.asked].at, PAD, 6)
			t.expect(s.root(p).Anchored).toBe(true)
			near(s.at(p), HOME, 1)
			s.w.advance(2)
			t.expect(box.moved).toBe(true)
			near(s.at(p), PAD, 6)
			t.expect(s.root(p).CFrame.LookVector:Dot((MIDDLE - PAD).Unit) > 0.99).toBe(true)
			t.expect(p:GetAttribute("InArena")).toBe(true)
			t.expect(#s.Arena.players()).toBe(1)
			t.expect(s.calmed[p]).toBe(true)
		end)

		t.it("has the camera look up at what rises there, and down again on the way back", function()
			for kind, tilt in { leviathan = LeviathanRules.CAMERA_TILT, star_heart = false } do
				local s = openArena({ kind = kind })
				local p = s.join()
				s.ask("join", p, 1)
				local heard = s.told(p, "TravelState")
				t.expect(heard[#heard].look ~= nil).toBe(true)
				t.expect(heard[#heard].tilt or false).toBe(tilt)
				s.ask("leave", p, 1)
				heard = s.told(p, "TravelState")
				t.expect(heard[#heard].tilt).toBe(-15)
			end
		end)

		t.it("takes twelve at once, each on their own spot of the floor", function()
			local s = openArena()
			local all = {}
			for i = 1, 12 do
				all[i] = s.join()
			end
			for _, p in all do
				s.w.spawn(s.Arena.join, p)
			end
			s.w.advance(1)
			t.expect(#s.Arena.players()).toBe(12)
			for i, a in all do
				for j = i + 1, 12 do
					t.expect((s.at(a) - s.at(all[j])).Magnitude > 3).toBe(true)
				end
			end
		end)

		t.it("says why not", function()
			local s = openArena()
			local function refused(setup, text)
				local p = s.join()
				setup(p)
				local moved, why = s.ask("join", p)
				t.expect(moved).toBe(false)
				t.expect(string.find(why, text, 1, true) ~= nil).toBe(true)
				near(s.at(p), HOME, 1)
			end
			refused(function(p)
				s.trading[p] = true
			end, "trade")
			refused(function(p)
				s.carrying[p] = true
			end, "power cell")
			refused(function(p)
				s.fighting[p] = "crystal"
			end, "fight")
			refused(function(p)
				s.profiles[p] = nil
			end, "loading")
			local dead = s.join()
			s.defeat(dead)
			t.expect((s.ask("join", dead))).toBe(false)
		end)

		t.it("is refused with no event, after it, and on the arena itself", function()
			local s = arena({ kind = "star_heart", before = 300 })
			local p = s.join()
			t.expect((s.ask("join", p))).toBe(false)
			s = openArena()
			p = s.join()
			t.expect((s.ask("join", p))).toBe(true)
			local moved, why = s.ask("join", p)
			t.expect(moved).toBe(false)
			t.expect(why).toBe("You are already there.")
			local late = s.join()
			s.w.advance(400) -- 15 seconds before the end
			t.expect(s.Arena.current() ~= nil).toBe(true)
			t.expect((s.ask("join", late))).toBe(false)
		end)

		t.it("waits until a new server has built the arena", function()
			local s = openArena()
			local pad = table.remove(s.pads)
			local p = s.join(V.new(60, 503, 30))
			local moved, why = s.ask("join", p)
			t.expect(moved).toBe(false)
			t.expect(why).toBe("That place is not ready yet. Try again in a moment.")
			table.insert(s.pads, pad)
			t.expect((s.ask("join", p))).toBe(true)
		end)

		t.it("stops when a trade begins or the event ends while the arena loads", function()
			for _, what in { "trade", "end" } do
				local s = openArena()
				local p = s.join()
				s.loading = 3
				local _, _, box = s.ask("join", p, 1)
				if what == "trade" then
					s.trading[p] = true
				else
					s.w.advance(0)
					s.w.now += 600
				end
				s.w.advance(3)
				t.expect(box.moved).toBe(false)
				near(s.at(p), HOME, 1)
				t.expect(s.root(p).Anchored).toBe(false)
				t.expect(p:GetAttribute("InArena")).toBeNil()
			end
		end)
	end)

	t.describe("Arena.leave", function()
		-- Goes there from `from` and back; answers where the player is then.
		local function thereAndBack(s, from, profile, between)
			local p = s.join(from, profile)
			t.expect((s.ask("join", p))).toBe(true)
			if between then
				between(p)
			end
			s.w.advance(1)
			local moved, why = s.ask("leave", p)
			if not moved then
				error(why, 2)
			end
			t.expect(p:GetAttribute("InArena")).toBeNil()
			return s.at(p), p
		end
		local crystal = Layout.planets.crystal.pad.pos
		local onCrystal = V.new(crystal.x + 60, crystal.y + 3, crystal.z)

		t.it("brings back to the same spot of the station, a plot and a planet, on the ground", function()
			for _, from in { V.new(60, 503, 30), V.new(165, 503, 0), onCrystal, onCrystal + V.new(0, 200, 0) } do
				local ground = if from.X > 500 then crystal.y else 500
				local s = openArena({ ground = ground })
				near(thereAndBack(s, from), V.new(from.X, ground + 4, from.Z), 0.1)
			end
		end)

		t.it("brings back into open space, where they float, with the beacon lit again", function()
			local s = openArena()
			local p = s.join(OPEN)
			t.expect(s.Flight.setReturnPoint(p, OPEN)).toBe(true)
			t.expect((s.ask("join", p))).toBe(true)
			t.expect(s.Flight.returnPoint(p)).toBeNil()
			t.expect(s.Arena.keptBeacon(p)).toBe(OPEN)
			t.expect((s.ask("leave", p))).toBe(true)
			near(s.at(p), OPEN, 0.1)
			t.expect(s.Flight.returnPoint(p)).toBe(OPEN)
			t.expect(s.Arena.keptBeacon(p)).toBeNil()
		end)

		t.it("leads a fall afterwards to the place they are at, not to the arena", function()
			local s = openArena({ ground = crystal.y })
			local _, p = thereAndBack(s, onCrystal)
			s.fly(p, V.new(0, -100, 0), 5.2)
			s.w.advance(2)
			near(s.at(p), V.new(crystal.x, crystal.y, crystal.z), 12)
			s = openArena({ ground = 500 })
			_, p = thereAndBack(s, V.new(60, 503, 30))
			s.fly(p, V.new(0, -100, 0), 5.2)
			s.w.advance(2)
			near(s.at(p), V.new(0, 500, 0), 12)
		end)

		t.it("leads to that planet's pad when a guardian is awake there, something is in the way or no ground is there", function()
			local pad = V.new(crystal.x, crystal.y + 4, crystal.z)
			local s = openArena({ ground = crystal.y })
			near(thereAndBack(s, onCrystal, nil, function()
				s.fights = { { planetId = "crystal", center = V.new(onCrystal.X, crystal.y, onCrystal.Z), radius = 40, groundY = crystal.y, state = "active" } }
			end), pad, 0.1)
			near(thereAndBack(openArena({ ground = crystal.y, full = function()
				return true
			end }), onCrystal), pad, 0.1)
			near(thereAndBack(openArena(), onCrystal), pad, 0.1)
		end)

		t.it("looks again when the guardian wakes while the planet loads", function()
			local s = openArena({ ground = crystal.y })
			local p = s.join(onCrystal)
			s.ask("join", p)
			s.loading = 2
			local _, _, box = s.ask("leave", p, 1)
			s.fights = { { planetId = "crystal", center = V.new(onCrystal.X, crystal.y, onCrystal.Z), radius = 40, groundY = crystal.y, state = "warning" } }
			s.w.advance(5)
			t.expect(box.moved).toBe(true)
			near(s.at(p), V.new(crystal.x, crystal.y + 4, crystal.z), 0.1)
		end)

		t.it("leads to the station from a planet that is locked again, and floats outside its barrier", function()
			local volcanic = Layout.planets.volcanic.pad.pos
			local from = V.new(volcanic.x, volcanic.y + 3, volcanic.z)
			local s = openArena({ ground = volcanic.y })
			local profile = Profile.new()
			profile.unlocked.volcanic = true
			near(thereAndBack(s, from, profile, function()
				profile.unlocked.volcanic = nil
			end), HOME, 0.1)
			local c = Layout.places.volcanic.center
			local outside = V.new(c.x, c.y, c.z) + V.new(0, 0, FlightRules.wall("volcanic") + 40)
			near(thereAndBack(openArena(), outside), outside, 0.1)
			local inside = V.new(c.x, c.y, c.z) + V.new(0, 0, FlightRules.barrierPush("volcanic") - 1)
			near(thereAndBack(openArena(), inside), HOME, 0.1)
		end)

		t.it("brings back to the hills of a wide land, and says so while there is no ground", function()
			local c, r = Layout.planets.crystal.center, Layout.places.crystal.radius
			local far = { x = c.x + 0.6 * r, z = c.z + 0.3 * r }
			local height = Layout.groundHeight("crystal", far.x, far.z)
			local s = openArena({ ground = height })
			local from = V.new(far.x, height + 3, far.z)
			near(thereAndBack(s, from), V.new(far.x, height + 4, far.z), 0.1)

			local p = s.join(from)
			t.expect((s.ask("join", p))).toBe(true)
			s.ground = function()
				return false
			end
			local moved, why = s.ask("leave", p)
			t.expect(moved).toBe(false)
			t.expect(why).toBe("That place is not ready yet. Try again in a moment.")
			t.expect(p:GetAttribute("InArena")).toBe(true)
			s.ground = nil
			t.expect((s.ask("leave", p))).toBe(true)
		end)

		t.it("puts a second one beside the first", function()
			local s = openArena({ ground = 500 })
			local a, b = s.join(V.new(60, 503, 30)), s.join(V.new(60, 503, 30))
			s.ask("join", a)
			s.ask("join", b)
			s.ask("leave", a)
			s.ask("leave", b)
			t.expect((s.at(a) - s.at(b)).Magnitude > 3).toBe(true)
		end)

		t.it("leads whoever flew in to the station; nobody else can use it", function()
			local s = openArena()
			local p = s.join(MIDDLE + V.new(20, 3, 0))
			s.w.advance(1)
			t.expect(p:GetAttribute("InArena")).toBe(true)
			t.expect((s.ask("leave", p))).toBe(true)
			near(s.at(p), HOME, 0.1)
			t.expect((s.ask("leave", p))).toBe(false)
			near(s.at(p), HOME, 0.1)
		end)

		t.it("still works after the event, but not in a trade", function()
			local s = openArena({ ground = 500 })
			local p = s.join(V.new(60, 503, 30))
			s.ask("join", p)
			s.w.advance(1000)
			t.expect(p:GetAttribute("InArena")).toBe(true)
			s.trading[p] = true
			t.expect((s.ask("leave", p))).toBe(false)
			s.trading[p] = nil
			t.expect((s.ask("leave", p))).toBe(true)
			near(s.at(p), V.new(60, 504, 30), 0.1)
		end)

		t.it("keeps the beacon that was put aside for who goes another way and joins again at once", function()
			local s = openArena()
			local p, other = s.join(OPEN), OPEN + V.new(400, 0, 0)
			s.Flight.setReturnPoint(p, OPEN)
			s.ask("join", p)
			s.w.advance(1)
			s.Flight.teleport(p, CF.new(other))
			s.w.advance(1)
			t.expect((s.ask("join", p))).toBe(true)
			s.w.advance(5)
			t.expect((s.ask("leave", p))).toBe(true)
			near(s.at(p), other, 0.1)
			t.expect(s.Flight.returnPoint(p)).toBe(OPEN)
			-- a new one goes before it
			s.ask("join", p)
			s.w.advance(1)
			s.Flight.teleport(p, CF.new(other))
			s.w.advance(0.5)
			s.Flight.setReturnPoint(p, other)
			s.ask("join", p)
			s.w.advance(1)
			s.ask("leave", p)
			t.expect(s.Flight.returnPoint(p)).toBe(other)
		end)

		t.it("forgets the way back when they fly away, and keeps their beacon in open space", function()
			local s = openArena()
			local p = s.join(OPEN)
			s.Flight.setReturnPoint(p, OPEN)
			s.ask("join", p)
			s.w.advance(1)
			s.Flight.teleport(p, CF.new(MIDDLE + V.new(0, 100, 900)))
			s.w.advance(4)
			t.expect(p:GetAttribute("InArena")).toBeNil()
			t.expect(s.Flight.returnPoint(p)).toBe(OPEN)
		end)
	end)

	t.describe("In the arena", function()
		t.it("the defeated come back to its pad, also with a beacon, and can still leave", function()
			local s = openArena({ kind = "leviathan" })
			local p = s.join(OPEN)
			s.Flight.setReturnPoint(p, OPEN)
			s.ask("join", p)
			for _ = 1, 2 do
				s.w.advance(1)
				s.defeat(p)
				s.w.advance(5)
				s.spawn(p, HOME)
				s.w.advance(2)
				near(s.at(p), PAD, 8)
			end
			t.expect((s.ask("leave", p))).toBe(true)
			near(s.at(p), OPEN, 0.1)
			t.expect(s.Flight.returnPoint(p)).toBe(OPEN)
		end)

		t.it("the defeated who have left come back where they were defeated, not to the arena", function()
			local s = openArena({ ground = 500 })
			local p = s.join(V.new(60, 503, 30))
			s.ask("join", p)
			s.ask("leave", p)
			s.w.advance(1)
			s.defeat(p)
			s.w.advance(5)
			s.spawn(p, HOME)
			s.w.advance(2)
			near(s.at(p), HOME, 1)
		end)

		t.it("puts back whoever falls in the guardian's fight, and nobody who flies at the crystal", function()
			for kind, back in { leviathan = true, star_heart = false } do
				local s = openArena({ kind = kind })
				local p = s.join()
				s.ask("join", p)
				s.w.advance(180)
				t.expect(s.Arena.current() ~= nil).toBe(true)
				local over = MIDDLE + V.new(0, -20, 112)
				s.Flight.teleport(p, CF.new(over))
				s.w.advance(0.5)
				if back then
					t.expect(s.at(p).Y).toBeCloseTo(spec.floorY + 4, 0.1)
					t.expect((V.new(s.at(p).X, 0, s.at(p).Z) - V.new(MIDDLE.X, 0, MIDDLE.Z)).Magnitude < spec.radius - 8).toBe(true)
				else
					near(s.at(p), over, 0.1)
				end
			end
		end)

		t.it("counts only those who are alive and on or over the floor", function()
			local s = openArena()
			local on, under, far = s.join(MIDDLE + V.new(50, 3, 0)), s.join(MIDDLE + V.new(0, -30, 0)), s.join()
			s.w.advance(0.5)
			t.expect(s.Arena.players()).toEqual({ on })
			s.defeat(on)
			t.expect(#s.Arena.players()).toBe(0)
			t.expect(under ~= far).toBe(true)
		end)
	end)

	t.describe("Arena.paid", function()
		t.it("says yes once for each event and player, and saves", function()
			local s = openArena()
			local a, b = s.join(), s.join()
			t.expect(s.Arena.paid(a, "leviathan_1700000000")).toBe(true)
			t.expect(s.Arena.paid(a, "leviathan_1700000000")).toBe(false)
			t.expect(s.Arena.paid(b, "leviathan_1700000000")).toBe(true)
			t.expect(s.Arena.paid(a, "leviathan_1700003600")).toBe(true)
			s.w.advance(0.1)
			t.expect(s.saves).toBe(3)
			-- the saved list goes along to another server
			t.expect(GatherPaid.take(Profile.reconcile(s.profiles[a]), "leviathan_1700000000")).toBe(false)
		end)

		t.it("says no without a profile", function()
			local s = openArena()
			local p = s.join()
			s.profiles[p] = nil
			t.expect(s.Arena.paid(p, "leviathan_1700000000")).toBe(false)
		end)

		t.it("keeps the newest ids and cleans a broken list", function()
			local profile = Profile.new()
			for i = 1, 40 do
				t.expect(GatherPaid.take(profile, "e_" .. i)).toBe(true)
			end
			t.expect(#profile.gathered).toBe(GatherPaid.KEPT)
			t.expect(GatherPaid.take(profile, "e_40")).toBe(false)
			t.expect(GatherPaid.clean({ "a", 3, "b", "a", "", string.rep("x", 60) })).toEqual({ "b", "a" })
			t.expect(GatherPaid.clean("nonsense")).toEqual({})
			local old = Profile.new()
			old.gathered = nil
			t.expect(Profile.reconcile(old).gathered).toEqual({})
		end)
	end)
end
