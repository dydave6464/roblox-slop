-- The crews of a server: asking and answering, the bonus, the job of the day, trips, leaving in the middle.
local roblox = require("@lune/roblox")

local Catalog = require("../src/shared/Catalog")
local CrewRules = require("../src/shared/CrewRules")
local Days = require("../src/shared/Days")
local Explore = require("../src/shared/Explore")
local Fakes = require("./helpers/fakes")
local FlightRules = require("../src/shared/FlightRules")
local Layout = require("../src/shared/Layout")
local Rewards = require("../src/shared/Rewards")
local Rules = require("../src/shared/Rules")
local Spins = require("../src/shared/Spins")

local V, CF = roblox.Vector3, roblox.CFrame
local DAY = 86400
local crystal = Layout.places.crystal.center
local ON_CRYSTAL = V.new(crystal.x, 510, crystal.z)
local OPEN = V.new(1800, 600, 0)

local function serve(options)
	local w = Fakes.new(options)
	w.at, w.fights, w.trades, w.cells, w.travels, w.trips = {}, {}, {}, {}, {}, {}
	w.handlers, w.events, w.state, w.invites, w.spots, w.notes = {}, {}, {}, {}, {}, {}
	w.dayShift = 0
	local real = w.time
	local function has(set)
		return function(player)
			return set[player] == true
		end
	end
	w.siblings = {
		Fights = { planetOf = function(player)
			return w.fights[player]
		end },
		Flight = {
			position = function(player)
				return w.at[player]
			end,
			padFrame = function(place)
				return if w.noPads then nil else CF.new(place == "station" and 0 or 7000, 500, 0)
			end,
		},
		Places = { isCarrying = has(w.cells) },
		Trade = { isTrading = has(w.trades) },
		Travel = {
			isMoving = has(w.travels),
			go = function(player, frame, how)
				w.travels[player] = true
				w.wait(2)
				w.travels[player] = nil
				local ok, why = how.check()
				if ok then
					table.insert(w.trips, { player = player, frame = frame, label = how.label })
				end
				return ok, why
			end,
		},
	}
	local function remote(name)
		return { FireClient = function(_, player, ...)
			assert(player.Parent, name .. " to somebody who left")
			local value = ...
			if name == "CrewState" then
				w.state[player] = value
			elseif name == "CrewInvites" then
				w.invites[player] = value
			elseif name == "CrewSpots" then
				w.spots[player] = value
			elseif name == "Notify" then
				w.notes[player] = w.notes[player] or {}
				table.insert(w.notes[player], value)
			end
		end }
	end
	w.Data.start()
	w.Crews = w.load("src/server/Crews.luau", {
		Siblings = w.siblings,
		ReplicatedStorage = { Shared = {
			Catalog = Catalog, CrewRules = CrewRules, Days = Days, Explore = Explore, FlightRules = FlightRules,
			Layout = Layout, Rewards = Rewards, Rules = Rules, Spins = Spins,
		} },
		Remotes = {
			event = remote,
			fast = remote,
			on = function(name, f)
				w.events[name] = f
			end,
			handle = function(name, f)
				w.handlers[name] = f
			end,
		},
	}, { Vector3 = V, CFrame = CF, os = { clock = function()
		return w.now
	end, time = function()
		return real() + w.dayShift
	end } })
	-- the methods must be there before PlayerAdded
	local newPlayer = w.newPlayer
	function w.enter(id, at)
		local p = newPlayer(id)
		p.Parent.GetPlayerByUserId = function(_, userId)
			for _, one in w.players do
				if one.UserId == userId and one.Parent then
					return one
				end
			end
			return nil
		end
		p.DisplayName = "Player" .. id
		p.attributes = {}
		p.SetAttribute = function(self, name, value)
			self.attributes[name] = value
		end
		local humanoid = { Health = 50, MaxHealth = 200 }
		p.Character = { FindFirstChildOfClass = function()
			return humanoid
		end }
		w.at[p] = at or OPEN
		p.Parent.PlayerAdded.Fire(p)
		return p
	end
	-- one call of a client, never too soon after the last one
	function w.ask(name, player, ...)
		w.advance(0.25)
		local out
		local args = table.pack(...)
		w.spawn(function()
			out = table.pack(w.handlers[name](player, table.unpack(args, 1, args.n)))
		end)
		if not out then
			w.advance(3)
		end
		if not out then
			error("no answer: " .. table.concat(w.errors, "\n"))
		end
		return table.unpack(out, 1, out.n)
	end
	function w.join(a, b)
		assert(w.ask("CrewInvite", a, b.UserId))
		assert(w.ask("CrewAnswer", b, w.invites[b].got[1].id, true))
	end
	function w.crew(...)
		local all = { ... }
		for i = 2, #all do
			w.join(all[1], all[i])
		end
	end
	function w.jobIs(id)
		local day = Days.day(real())
		while CrewRules.job(day + w.dayShift / DAY).id ~= id do
			w.dayShift += DAY
		end
	end
	function w.mine(player, count)
		for _ = 1, count do
			w.Progress.record(player, "mine", 10, { mineralId = "quartz", planetId = "crystal" })
		end
	end
	function w.names(player)
		local out = {}
		for _, member in if w.state[player] then w.state[player].members else {} do
			table.insert(out, member.userId)
		end
		return out
	end
	w.Crews.start()
	return w
end

return function(t)
	local function fine(w)
		t.expect(w.errors).toEqual({})
		t.expect(w.warnings).toEqual({})
	end
	local function refused(w, name, player, ...)
		local ok, why = w.ask(name, player, ...)
		t.expect(ok).toBeNil()
		return why
	end

	t.describe("Asking for a crew", function()
		t.it("brings two together, then two more, and no fifth", function()
			local w = serve()
			local a, b, c, d, e = w.enter(1), w.enter(2), w.enter(3), w.enter(4), w.enter(5)
			w.advance(1)
			t.expect(w.ask("CrewInvite", a, 2)).toBe(true)
			t.expect(w.invites[a].sent).toEqual({ 2 })
			t.expect(w.invites[b].got[1].name).toBe("Player1")
			t.expect(w.ask("CrewAnswer", b, w.invites[b].got[1].id, true)).toBe(true)
			t.expect(w.names(a)).toEqual({ 1, 2 })
			t.expect(w.names(b)).toEqual({ 1, 2 })
			t.expect(w.invites[a].sent).toEqual({})
			w.join(b, c) -- every member may ask
			w.join(a, d)
			t.expect(w.names(c)).toEqual({ 1, 2, 3, 4 })
			t.expect(refused(w, "CrewInvite", c, 5)).toBe("full")
			t.expect(refused(w, "CrewInvite", e, 1)).toBe("taken")
			t.expect(refused(w, "CrewInvite", a, 2)).toBe("mate")
			fine(w)
		end)

		t.it("ends an invitation after 30 seconds, and lets nobody ask the same one again at once", function()
			local w = serve()
			local a, b = w.enter(1), w.enter(2)
			w.advance(1)
			w.ask("CrewInvite", a, 2)
			local id = w.invites[b].got[1].id
			t.expect(refused(w, "CrewInvite", a, 2)).toBe("asked")
			w.advance(31)
			t.expect(w.invites[b].got).toEqual({})
			t.expect(refused(w, "CrewAnswer", b, id, true)).toBe("over")
			t.expect(refused(w, "CrewInvite", a, 2)).toBe("again")
			t.expect(w.ask("CrewInvite", b, 1)).toBe(true) -- the other way round is free
			w.ask("CrewAnswer", a, w.invites[a].got[1].id, false)
			t.expect(w.state[a]).toBeNil()
			w.advance(60)
			t.expect(w.ask("CrewInvite", a, 2)).toBe(true)
			fine(w)
		end)

		t.it("lets out five a minute", function()
			local w = serve()
			local a = w.enter(1)
			for id = 2, 8 do
				w.enter(id)
			end
			w.advance(1)
			for id = 2, 6 do
				t.expect(w.ask("CrewInvite", a, id)).toBe(true)
			end
			t.expect(refused(w, "CrewInvite", a, 7)).toBe("many")
			w.advance(61)
			t.expect(w.ask("CrewInvite", a, 7)).toBe(true)
		end)

		t.it("takes two who ask each other as a yes, also into a crew that is there", function()
			local w = serve()
			local a, b, c = w.enter(1), w.enter(2), w.enter(3)
			w.advance(1)
			w.ask("CrewInvite", a, 2)
			t.expect(w.ask("CrewInvite", b, 1)).toBe(true)
			t.expect(w.names(a)).toEqual({ 1, 2 })
			w.ask("CrewInvite", b, 3)
			t.expect(w.ask("CrewInvite", c, 2)).toBe(true)
			t.expect(w.names(c)).toEqual({ 1, 2, 3 })
			fine(w)
		end)

		t.it("says the same for blocked players as for those who take none, and keeps the switch", function()
			local w = serve()
			local a, b, c = w.enter(1), w.enter(2), w.enter(3)
			w.advance(1)
			w.ask("CrewInvite", a, 2)
			w.events.CrewBlocked(b, { 1, "x", 0 / 0 })
			t.expect(w.invites[b].got).toEqual({})
			w.advance(61)
			t.expect(refused(w, "CrewInvite", a, 2)).toBe("quiet")
			t.expect(refused(w, "CrewInvite", b, 1)).toBe("quiet")
			w.ask("CrewInvite", a, 3)
			t.expect(w.ask("CrewQuiet", c, true)).toBe(true)
			t.expect(w.invites[c].got).toEqual({})
			t.expect(c.attributes).toEqual({}) -- nobody else learns of it
			w.advance(61)
			t.expect(refused(w, "CrewInvite", a, 3)).toBe("quiet")
			w.leave(c)
			w.advance(15)
			t.expect(w.record(3).profile.crew.off).toBe(true)
			c = w.enter(3)
			w.advance(2)
			t.expect(c.attributes).toEqual({})
			t.expect(refused(w, "CrewInvite", a, 3)).toBe("quiet")
			w.ask("CrewQuiet", c, false)
			t.expect(w.ask("CrewInvite", a, 3)).toBe(true)
			fine(w)
		end)

		t.it("refuses what no honest client sends", function()
			local w = serve()
			local a, b, c = w.enter(1), w.enter(2), w.enter(3)
			w.advance(1)
			for _, bad in { "2", 1, 99, 0 / 0, {}, true } do
				t.expect(refused(w, "CrewInvite", a, bad)).toBe("gone")
				t.expect(refused(w, "CrewGo", a, bad)).toBe("gone")
			end
			t.expect(refused(w, "CrewInvite", a, nil)).toBe("gone")
			w.ask("CrewInvite", a, 2)
			local id = w.invites[b].got[1].id
			t.expect(refused(w, "CrewAnswer", c, id, true)).toBe("over") -- not theirs
			t.expect(refused(w, "CrewAnswer", a, id, true)).toBe("over")
			t.expect(refused(w, "CrewAnswer", b, "1", true)).toBe("over")
			w.fights[c] = "crystal"
			t.expect(refused(w, "CrewInvite", a, 3)).toBe("fight")
			w.events.CrewBlocked(a, 5)
			w.events.CrewBlocked(a, nil)
			t.expect(w.ask("CrewLeave", c)).toBe(true) -- in no crew: nothing happens
			fine(w)
		end)
	end)

	t.describe("Leaving", function()
		t.it("ends a crew of one, and closes what the player had asked", function()
			local w = serve()
			local a, b, c, d = w.enter(1, ON_CRYSTAL), w.enter(2, ON_CRYSTAL), w.enter(3, ON_CRYSTAL), w.enter(4)
			w.advance(1)
			w.crew(a, b, c)
			w.advance(1)
			t.expect(w.Data.get(a).live.crew).toBeCloseTo(0.1)
			w.ask("CrewInvite", b, 4)
			w.leave(b)
			t.expect(w.invites[d].got).toEqual({})
			t.expect(w.names(a)).toEqual({ 1, 3 })
			t.expect(a.attributes.Crew ~= nil).toBe(true)
			t.expect(w.ask("CrewLeave", c)).toBe(true)
			for _, player in { a, c } do
				t.expect(w.state[player]).toBeNil()
				t.expect(player.attributes.Crew).toBeNil()
				t.expect(w.Data.get(player).live.crew).toBeNil()
			end
			t.expect(w.notes[a][#w.notes[a]]).toBe("Player3 left. Your crew has ended.")
			-- the colour of a place that is free again goes to the next one
			w.crew(a, c, d)
			fine(w)
		end)
		t.it("keeps the places of the others", function()
			local w = serve()
			local a, b, c, d = w.enter(1), w.enter(2), w.enter(3), w.enter(4)
			w.advance(1)
			w.crew(a, b, c)
			w.ask("CrewLeave", b)
			t.expect(w.state[a].members[2]).toEqual({ userId = 3, name = "Player3", slot = 3 })
			w.join(c, d)
			t.expect(w.state[a].members[2]).toEqual({ userId = 4, name = "Player4", slot = 2 })
		end)
	end)

	t.describe("Side by side", function()
		t.it("gives 5 % for each crewmate within 150 studs on the same planet, never saved", function()
			local w = serve()
			local a, b, c, d = w.enter(1, ON_CRYSTAL), w.enter(2, ON_CRYSTAL), w.enter(3, ON_CRYSTAL), w.enter(4, ON_CRYSTAL)
			local stranger = w.enter(5, ON_CRYSTAL)
			w.advance(1)
			w.crew(a, b, c, d)
			w.advance(1)
			local function bonus(player)
				return w.Data.get(player).live.crew or 0
			end
			t.expect(bonus(a)).toBeCloseTo(0.15)
			t.expect(bonus(stranger)).toBe(0)
			w.at[b] = ON_CRYSTAL + V.new(160, 0, 0) -- a little further: still beside
			w.at[c] = ON_CRYSTAL + V.new(0, 0, 200)
			w.at[d] = nil -- defeated
			w.advance(1)
			t.expect(bonus(a)).toBeCloseTo(0.05)
			t.expect(bonus(c)).toBe(0)
			for _, player in { a, b, c, d } do
				w.at[player] = OPEN
			end
			w.advance(1)
			t.expect(bonus(a)).toBe(0)
			fine(w)
		end)
		t.it("adds to what breaks beside others, whoever is near at the sale", function()
			local w = serve()
			local a, b, c = w.enter(1, ON_CRYSTAL), w.enter(2, ON_CRYSTAL), w.enter(3, ON_CRYSTAL)
			w.advance(1)
			local value = Catalog.minerals.quartz.value
			local p = w.Data.get(a)
			w.mine(a, 1) -- alone
			t.expect(p.crewNote).toBe(0)
			w.crew(a, b, c)
			w.advance(1)
			w.mine(a, 1)
			t.expect(p.crewNote).toBeCloseTo(value * 10 * 0.1)
			t.expect(w.Data.get(b).crewNote).toBe(0) -- only who mines
			w.at[b], w.at[c] = OPEN, OPEN
			w.advance(1)
			w.mine(a, 5)
			w.Progress.record(a, "chest", 1, { kind = "drift", id = 1 })
			t.expect(p.crewNote).toBeCloseTo(value * 10 * 0.1)
			w.ask("CrewLeave", a)
			t.expect(p.crewNote).toBeCloseTo(value * 10 * 0.1)
			w.leave(a)
			w.advance(15)
			t.expect(w.record(1).profile.crewNote).toBeCloseTo(value * 10 * 0.1) -- saved with the backpack
			fine(w)
		end)
		t.it("tells each where the others are, but not the name of a hidden place they do not know", function()
			local w = serve()
			local a, b = w.enter(1), w.enter(2, ON_CRYSTAL)
			w.advance(1)
			w.crew(a, b)
			w.fights[b] = "crystal"
			w.advance(1)
			t.expect(w.spots[a]).toEqual({ { userId = 2, x = crystal.x, y = 510, z = crystal.z, place = "crystal", fight = true, health = 0.25 } })
			for id, place in Layout.places do
				if place.kind == "hidden" and not place.soon then
					w.at[b] = V.new(place.center.x, place.center.y or 500, place.center.z)
					w.advance(1)
					t.expect(w.spots[a][1].place).toBe("?")
					w.Data.get(a).places[id] = true
					w.advance(1)
					t.expect(w.spots[a][1].place).toBe(id)
				end
			end
			w.at[b] = nil
			w.advance(1)
			t.expect(w.spots[a]).toEqual({})
			fine(w)
		end)
	end)

	t.describe("The crew job", function()
		t.it("is counted for all together and pays everybody with a tenth, once a day", function()
			local w = serve()
			local a, b, c = w.enter(1), w.enter(2), w.enter(3)
			w.advance(1)
			w.jobIs("mine")
			w.crew(a, b, c)
			local before = w.Data.get(a).coins
			w.mine(a, 170)
			w.mine(b, 19)
			w.mine(c, 10)
			w.advance(1)
			t.expect(w.state[a].count).toBe(199)
			t.expect(w.state[a].shares).toEqual({ ["1"] = 170, ["2"] = 19, ["3"] = 10 })
			t.expect(w.Data.get(a).coins).toBe(before)
			w.mine(b, 1)
			w.advance(1)
			local want = math.floor(4 * Rewards.perMinute(w.Data.get(a))) -- four minutes of mining
			t.expect(want > 0).toBe(true)
			for _, player in { a, b } do
				t.expect(w.Data.get(player).coins).toBe(before + want)
				t.expect(w.Data.get(player).spins).toBe(1)
			end
			t.expect(w.Data.get(c).spins).toBe(0) -- too little so far
			w.mine(c, 10)
			t.expect(w.Data.get(c).spins).toBe(1)
			w.mine(a, 300)
			w.advance(5)
			t.expect(w.Data.get(a).spins).toBe(1)
			fine(w)
		end)

		t.it("does not pay again after a change of crew or of server, but the next day", function()
			local w = serve()
			local a, b, c = w.enter(1), w.enter(2), w.enter(3)
			w.advance(1)
			w.jobIs("mine")
			w.crew(a, b)
			w.mine(a, 200)
			t.expect(w.Data.get(a).spins).toBe(1)
			w.ask("CrewLeave", a)
			w.crew(a, c)
			w.mine(a, 200)
			w.advance(2)
			t.expect(w.Data.get(a).spins).toBe(1)
			t.expect(w.Data.get(c).spins).toBe(0)
			w.leave(a)
			w.advance(15)
			-- another server on the same store
			local w2 = serve({ records = w.store.records, jobId = "job-B" })
			w2.dayShift = w.dayShift
			local a2, d = w2.enter(1), w2.enter(4)
			w2.advance(1)
			w2.crew(a2, d)
			w2.mine(a2, 200)
			w2.advance(2)
			t.expect(w2.Data.get(a2).spins).toBe(1)
			w2.dayShift += DAY
			w2.jobIs("mine")
			w2.advance(1.5)
			t.expect(w2.state[a2].count).toBe(0)
			w2.mine(a2, 200)
			t.expect(w2.Data.get(a2).spins).toBe(2)
			fine(w2)
		end)

		t.it("counts a guardian once that several members defeat, and each of them for a share", function()
			local w = serve()
			local a, b = w.enter(1), w.enter(2)
			w.advance(1)
			w.jobIs("defeat")
			w.crew(a, b)
			local function defeat(player, bossId)
				w.Progress.record(player, "defeat", 1, { bossId = bossId, planetId = "crystal", share = 0.5 })
			end
			defeat(a, "crystal_golem")
			defeat(b, "crystal_golem")
			w.advance(1)
			t.expect(w.state[a].count).toBe(1)
			w.advance(60)
			defeat(a, "crystal_golem")
			t.expect(w.Data.get(a).spins).toBe(1)
			t.expect(w.Data.get(b).spins).toBe(1)
		end)

		t.it("counts a Drift Chest once that several members open, and each of them for a share", function()
			local w = serve()
			local a, b, c = w.enter(1), w.enter(2), w.enter(3)
			w.advance(1)
			w.jobIs("chest")
			w.crew(a, b, c)
			local function open(id, ...)
				for _, player in { ... } do
					w.Progress.record(player, "chest", 1, { kind = "drift", id = id })
				end
			end
			open(1, a, b, c)
			w.advance(1)
			t.expect(w.state[a].count).toBe(1)
			t.expect(w.state[a].shares).toEqual({ ["1"] = 1, ["2"] = 1, ["3"] = 1 })
			w.advance(300)
			open(1, b)
			open(2, a)
			w.advance(1)
			t.expect(w.state[a].count).toBe(2)
			t.expect(w.Data.get(a).spins).toBe(0)
			open(3, a)
			for _, player in { a, b, c } do
				t.expect(w.Data.get(player).spins).toBe(1)
			end
			fine(w)
		end)

		t.it("pays a full storage of spins with Coins all the same", function()
			local w = serve()
			local a, b = w.enter(1), w.enter(2)
			w.advance(1)
			w.jobIs("chest")
			w.crew(a, b)
			local p = w.Data.get(a)
			p.spins = Spins.MOST
			local before = p.coins
			for _ = 1, 3 do
				w.Progress.record(a, "chest", 1, { kind = "drift" })
			end
			t.expect(p.spins).toBe(Spins.MOST)
			t.expect(p.coins > before).toBe(true)
			t.expect(string.find(w.notes[a][#w.notes[a]], "spin")).toBeNil()
		end)
	end)

	t.describe("To a crewmate", function()
		local function pair()
			local w = serve()
			local a, b = w.enter(1), w.enter(2, ON_CRYSTAL)
			w.advance(1)
			w.crew(a, b)
			return w, a, b
		end
		t.it("leads to the pad of an unlocked planet and to the station, once a minute", function()
			local w, a, b = pair()
			t.expect(w.ask("CrewGo", a, 2)).toBe(true)
			t.expect(w.trips[1].frame.Position.X).toBe(7000)
			t.expect(w.trips[1].label).toBe("Going to Player2...")
			w.at[b] = V.new(0, 510, 0)
			local ok, why, left = w.ask("CrewGo", a, 2)
			t.expect(ok).toBeNil()
			t.expect(why).toBe("wait")
			t.expect(left > 50 and left <= 60).toBe(true)
			w.advance(60)
			t.expect(w.ask("CrewGo", a, 2)).toBe(true)
			t.expect(w.trips[2].frame.Position.X).toBe(0)
			fine(w)
		end)
		t.it("does not lead to a locked planet, a hidden place, open space, or from the same place", function()
			local w, a, b = pair()
			local volcanic = Layout.places.volcanic.center
			w.at[b] = V.new(volcanic.x, 510, volcanic.z)
			t.expect(refused(w, "CrewGo", a, 2)).toBe("locked")
			w.at[b] = OPEN
			t.expect(refused(w, "CrewGo", a, 2)).toBe("away")
			for _, place in Layout.places do
				if place.kind ~= "planet" then
					w.at[b] = V.new(place.center.x, 510, place.center.z)
					t.expect(refused(w, "CrewGo", a, 2)).toBe("away")
				end
			end
			w.at[b] = nil
			t.expect(refused(w, "CrewGo", a, 2)).toBe("away")
			w.at[a], w.at[b] = ON_CRYSTAL, ON_CRYSTAL
			t.expect(refused(w, "CrewGo", a, 2)).toBe("here")
			w.at[a] = OPEN
			w.noPads = true
			t.expect(refused(w, "CrewGo", a, 2)).toBe("away")
			t.expect(#w.trips).toBe(0)
		end)
		t.it("is no way out of a fight, a trade or a carried cell, also when it begins while loading", function()
			local w, a = pair()
			for _, held in { { w.fights, "crystal", "fight" }, { w.trades, true, "trade" }, { w.cells, true, "cell" } } do
				held[1][a] = held[2]
				t.expect(refused(w, "CrewGo", a, 2)).toBe(held[3])
				held[1][a] = nil
				w.advance(0.25)
				local why
				w.spawn(function()
					_, why = w.handlers.CrewGo(a, 2)
				end)
				held[1][a] = held[2]
				w.advance(3)
				t.expect(why).toBe(held[3])
				held[1][a] = nil
			end
			w.travels[a] = true
			t.expect(refused(w, "CrewGo", a, 2)).toBe("busy")
			t.expect(#w.trips).toBe(0)
			w.travels[a] = nil
			t.expect(w.ask("CrewGo", a, 2)).toBe(true) -- a refused trip costs no minute
			fine(w)
		end)
		t.it("is for crewmates only", function()
			local w, a, b = pair()
			w.enter(3, ON_CRYSTAL)
			w.advance(1)
			t.expect(refused(w, "CrewGo", a, 3)).toBe("gone")
			w.ask("CrewLeave", b)
			t.expect(refused(w, "CrewGo", a, 2)).toBe("gone")
		end)
	end)

	t.it("Crews hold with twelve players who all come, ask and go", function()
		local w = serve()
		local players = {}
		for id = 1, 12 do
			players[id] = w.enter(id, ON_CRYSTAL)
		end
		w.advance(1)
		local rand = math.random
		math.randomseed(5)
		for _ = 1, 400 do
			local p = players[rand(12)]
			local deed = rand(5)
			if p.Parent == nil then
				players[p.UserId] = w.enter(p.UserId, ON_CRYSTAL)
			elseif deed <= 2 then
				w.ask("CrewInvite", p, rand(12))
			elseif deed == 3 and w.invites[p] and w.invites[p].got[1] then
				w.ask("CrewAnswer", p, w.invites[p].got[1].id, rand(4) > 1)
			elseif deed == 4 and rand(4) == 1 then
				w.ask("CrewLeave", p)
			elseif deed == 5 and rand(8) == 1 then
				w.leave(p)
			end
			w.advance(rand() * 3)
			for _, one in players do
				if one.Parent then
					local names = w.names(one)
					t.expect(#names ~= 1 and #names <= 4).toBe(true)
					t.expect(#names == 0 or table.find(names, one.UserId) ~= nil).toBe(true)
					for _, id in names do
						t.expect(w.names(players[id])).toEqual(names)
					end
				end
			end
		end
		fine(w)
	end)
end
