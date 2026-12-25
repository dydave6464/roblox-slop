-- The trade service (src/server/Trade.luau) with the real Data.luau and Rules against the fakes.
local Fakes = require("./helpers/fakes")
local Catalog = require("../src/shared/Catalog")
local Rules = require("../src/shared/Rules")

local C = Catalog.constants
local UNAVAILABLE = "Trading is unavailable right now. Try again in a moment."

local vector = {}
local function vec(x)
	return setmetatable({ x = x }, vector)
end
vector.__sub = function(a, b)
	return vec(a.x - b.x)
end
vector.__index = function(self, key)
	return if key == "Magnitude" then math.abs(self.x) else nil
end

local function setup()
	local w = Fakes.new()
	w.Data.start()
	local Players = w.newPlayer(999).Parent
	w.players = {}
	function Players.GetPlayerByUserId(_self, id)
		for _, p in w.players do
			if p.Parent == Players and p.UserId == id then
				return p
			end
		end
		return nil
	end

	local fired = {}
	local handler = nil
	local w_failSend = {}
	w.fighting = {} -- [userId] = planet id: in a guardian's fight
	w.restricted = {} -- [userId] = true: policy does not allow this player to trade
	local Remotes = {
		event = function(name)
			return {
				FireClient = function(_self, player, ...)
					if w_failSend.check and w_failSend.check(name, ...) then
						error("cannot send")
					end
					table.insert(fired, { name = name, player = player, args = table.pack(...) })
				end,
			}
		end,
		on = function(_name, callback)
			handler = function(player, ...)
				local ok, err = pcall(callback, player, ...)
				if not ok then
					table.insert(w.warnings, "Trade remote failed: " .. tostring(err))
				end
			end
		end,
	}
	w.rules = table.clone(Rules)
	w.Trade = w.load("src/server/Trade.luau", {
		Remotes = Remotes,
		ReplicatedStorage = { Shared = { Catalog = Catalog, Rules = w.rules } },
	}, {
		script = {
			Parent = {
				Data = w.Data,
				Remotes = Remotes,
				Fights = {
					planetOf = function(player)
						return w.fighting[player.UserId]
					end,
				},
				Policy = {
					tradingAllowed = function(player)
						return not w.restricted[player.UserId]
					end,
				},
			},
		},
		workspace = {
			GetServerTimeNow = function()
				return w.now
			end,
		},
	})
	w.spawn(w.Trade.start)
	w.failSend = w_failSend

	function w.fire(player, ...)
		w.spawn(handler, player, ...)
	end
	function w.player(userId, x)
		local p = w.join(userId)
		p.DisplayName = "D" .. userId
		local root = { Position = vec(x or 0) }
		p.Character = {
			FindFirstChild = function(_self, name)
				return if name == "HumanoidRootPart" then root else nil
			end,
		}
		function p.moveTo(at)
			root.Position = vec(at)
		end
		return p
	end
	-- what the player was sent last, up to now
	function w.shown(player)
		for i = #fired, 1, -1 do
			if fired[i].name == "TradeState" and fired[i].player == player then
				return fired[i].args[1]
			end
		end
		return {}
	end
	function w.snap(player)
		w.advance(0.11)
		return w.shown(player)
	end
	-- Ready and Confirm for the offers that the player sees
	function w.ready(player)
		w.advance(0.11)
		w.fire(player, "ready", true, w.shown(player).revision)
	end
	function w.confirm(player)
		w.fire(player, "confirm", w.shown(player).revision)
	end
	function w.sends()
		local n = 0
		for _, f in fired do
			if f.name == "TradeState" then
				n += 1
			end
		end
		return n
	end
	function w.notes(player)
		local out = {}
		for _, f in fired do
			if f.name == "Notify" and f.player == player then
				table.insert(out, f.args[1])
			end
		end
		return out
	end

	w.a = w.player(1, 0)
	w.b = w.player(2, 5)
	w.settle()
	-- each side: an equipped starter wing, one spare wing and one aura to trade
	for _, p in { w.a, w.b } do
		local profile = w.Data.get(p)
		p.wing = Rules.addWing(profile, "shard", 0).id
		p.aura = Rules.addAura(profile, "ember_aura").id
		w.spawn(w.Data.saveNow, p)
	end
	w.settle()
	return w
end

-- What a player owns, as one comparable string.
local function owned(profile)
	local out = {}
	for _, wing in profile.wings do
		table.insert(out, wing.id .. ":" .. wing.wingType)
	end
	for _, aura in profile.auras do
		table.insert(out, aura.id .. ":" .. aura.auraType)
	end
	return table.concat(out, " ")
end

local function holdings(w)
	return owned(w.Data.get(w.a)) .. " | " .. owned(w.Data.get(w.b))
end

-- Drive a's request to b up to the given phase. a offers a wing, b offers an aura.
local function to(w, phase)
	w.fire(w.a, "request", w.b.UserId)
	if phase == "requested" then
		return
	end
	w.fire(w.b, "answer", true)
	w.fire(w.a, "offer", "wing", w.a.wing, true)
	w.fire(w.b, "offer", "aura", w.b.aura, true)
	if phase == "open" then
		return
	end
	w.ready(w.a)
	w.ready(w.b)
	if phase == "countdown" then
		return
	end
	w.advance(C.tradeCountdown + 0.1)
	if phase == "confirm" then
		return
	end
	w.confirm(w.a)
	w.confirm(w.b)
end

-- Confirm with slow saves, so the trade sits in the pre-swap save.
local function toSaving(w, latency)
	to(w, "confirm")
	w.store.latency = function()
		return latency or 2
	end
	w.confirm(w.a)
	w.confirm(w.b)
	w.advance(0.1)
end

return function(t)
	C.aurasTradeable = true -- as they may be again; how it is without: at the end
	-- A stand-in participant with its own profile, registered with the service.
	local function standIn(w)
		local b = { userId = -1001, name = "Bot", data = w.Profile.new(), saves = 0, saveOk = true, last = {}, notes = {} }
		b.wing = Rules.addWing(b.data, "shard", 0).id
		function b.present()
			return true
		end
		function b.profile()
			return b.data
		end
		function b.position()
			return vec(3)
		end
		function b.send(snapshot)
			b.last = snapshot
		end
		function b.notify(text)
			table.insert(b.notes, text)
		end
		function b.changed() end
		function b.save()
			b.saves += 1
			return b.saveOk
		end
		w.Trade.registerStandIn(b.userId, b)
		return b
	end

	-- both players are free to trade again
	local function released(w)
		w.store.latency = function()
			return 0
		end
		w.advance(31)
		local c = w.player(3, 2)
		local d = w.player(4, 3)
		w.settle()
		for _, pair in { { w.a, c }, { w.b, d } } do
			if pair[1].Parent ~= nil then
				pair[1].moveTo(0)
				w.fire(pair[1], "request", pair[2].UserId)
				t.expect(w.snap(pair[2]).partnerUserId).toBe(pair[1].UserId)
				t.expect(w.snap(pair[2]).phase).toBe("requested")
			end
		end
	end

	local function completed(w)
		local wings, auras = w.Data.get(w.a).wings, w.Data.get(w.a).auras
		t.expect(#wings).toBe(1)
		t.expect(#auras).toBe(2)
		t.expect(#w.Data.get(w.b).wings).toBe(3)
		t.expect(#w.Data.get(w.b).auras).toBe(0)
	end

	t.describe("a trade", function()
		t.it("completes, saving before and after the swap", function()
			local w = setup()
			to(w, "confirm")
			local writes = #w.store.writes
			w.confirm(w.a)
			w.confirm(w.b)
			w.advance(1)
			completed(w)
			t.expect(w.snap(w.a).phase).toBe("done")
			t.expect(w.snap(w.b).reason).toBe("Trade complete.")
			t.expect(#w.store.writes - writes >= 4).toBe(true)
			t.expect(#w.record(1).profile.auras).toBe(2)
			t.expect(#w.record(2).profile.wings).toBe(3)
			t.expect(#w.errors).toBe(0)
		end)

		t.it("shows a saving phase while the first save runs", function()
			local w = setup()
			toSaving(w)
			t.expect(w.snap(w.a).phase).toBe("saving")
			t.expect(w.snap(w.b).phase).toBe("saving")
			w.advance(10)
			completed(w)
		end)
	end)

	t.describe("forged calls", function()
		t.it("change nothing", function()
			local w = setup()
			to(w, "open")
			local before = holdings(w)
			local offered = #w.snap(w.a).mine
			local nan = 0 / 0
			local calls = {
				{ "offer", 5, "w2", true }, { "offer", "wing", 3, true }, { "offer", "wing", "w2", "yes" },
				{ "offer", "wing", {}, true }, { "offer" }, { "offer", "coins", "100", true },
				{ "offer", "coins", -5, true }, { "offer", "coins", nan, true }, { "offer", "wing", "w999", true },
				{ "offer", "wing", "w1", true }, { "ready", "yes" }, { "ready", 1 }, { "confirm" },
				{ "ready", true }, { "ready", true, "1" }, { "ready", true, nan }, { "ready", true, math.huge }, { "ready", true, {} }, { "ready", true, true },
				{ "answer", true }, { "request", "abc" }, { "request", nan }, { "request", math.huge },
				{ "request", 1.5 }, { "request", 1 }, { {} }, { 5 }, { "foo" }, {},
			}
			for _, call in calls do
				w.fire(w.a, table.unpack(call))
			end
			t.expect(holdings(w)).toBe(before)
			t.expect(w.snap(w.a).phase).toBe("open")
			t.expect(#w.snap(w.a).mine).toBe(offered)
			t.expect(w.snap(w.a).myReady).toBe(false)
			t.expect(#w.errors).toBe(0)
		end)
	end)

	t.describe("every exit releases both players and moves nothing", function()
		local exits = {
			["a cancels"] = function(w)
				w.fire(w.a, "cancel")
			end,
			["b cancels"] = function(w)
				w.fire(w.b, "cancel")
			end,
			["a leaves"] = function(w)
				w.leave(w.a)
			end,
			["b leaves"] = function(w)
				w.leave(w.b)
			end,
			["they walk apart"] = function(w)
				w.b.moveTo(500)
				w.advance(1.5)
			end,
		}
		for _, phase in { "requested", "open", "countdown", "confirm", "saving" } do
			for name, exit in exits do
				if not (phase == "requested" and name == "they walk apart") then
					t.it(phase .. ": " .. name, function()
						local w = setup()
						if phase == "saving" then
							toSaving(w)
						else
							to(w, phase)
						end
						local profileA, profileB = w.Data.get(w.a), w.Data.get(w.b)
						local before = owned(profileA) .. owned(profileB)
						exit(w)
						w.advance(20)
						local stays = if w.a.Parent ~= nil then w.a else w.b
						t.expect(w.snap(stays).phase).toBe("cancelled")
						t.expect(owned(profileA) .. owned(profileB)).toBe(before)
						t.expect(#w.errors).toBe(0)
						released(w)
					end)
				end
			end
		end
		t.it("a request times out", function()
			local w = setup()
			to(w, "requested")
			w.advance(C.tradeRequestSeconds + 1)
			t.expect(w.snap(w.a).reason).toBe("The trade request timed out.")
			released(w)
		end)
	end)

	t.describe("an item changing under the trade", function()
		local changes = {
			["the wing is evolved"] = function(w)
				Rules.findWing(w.Data.get(w.a), w.a.wing).wingType = "fire"
			end,
			["the wing is equipped"] = function(w)
				w.Data.get(w.a).equippedWing = w.a.wing
			end,
			["the wing is gone"] = function(w)
				table.remove(w.Data.get(w.a).wings, 2)
			end,
			["the aura is equipped"] = function(w)
				w.Data.get(w.b).equippedAura = w.b.aura
			end,
			["the wing is put on a cube"] = function(w)
				w.Data.get(w.a).plot["1"] = w.a.wing
			end,
			["the aura is gone"] = function(w)
				table.remove(w.Data.get(w.b).auras, 1)
			end,
		}
		for name, change in changes do
			local side = if string.find(name, "aura") then "b" else "a"
			t.it(name .. " before Confirm: Ready is cleared", function()
				local w = setup()
				to(w, "confirm")
				change(w)
				w.Data.changed(w[side])
				t.expect(w.snap(w.a).phase).toBe("open")
				t.expect(w.snap(w.a).myReady).toBe(false)
				t.expect(w.snap(w.a).theirReady).toBe(false)
			end)
			t.it(name .. " during the save: cancelled", function()
				local w = setup()
				toSaving(w)
				change(w)
				local before = holdings(w)
				w.Data.changed(w[side])
				w.advance(20)
				t.expect(w.snap(w.a).phase).toBe("cancelled")
				t.expect(holdings(w)).toBe(before)
				released(w)
			end)
			t.it(name .. " during the save, and nobody says so: cancelled", function()
				local w = setup()
				toSaving(w)
				change(w)
				local before = holdings(w)
				w.advance(20)
				t.expect(w.snap(w.a).phase).toBe("cancelled")
				t.expect(holdings(w)).toBe(before)
			end)
		end
		t.it("and put back during the save: cancelled, it is not the offer that both confirmed", function()
			local w = setup()
			toSaving(w)
			local before = holdings(w)
			local profile = w.Data.get(w.a)
			local worn = profile.equippedWing
			profile.equippedWing = w.a.wing
			w.Data.changed(w.a)
			profile.equippedWing = worn
			w.Data.changed(w.a)
			w.advance(20)
			t.expect(w.snap(w.a).phase).toBe("cancelled")
			t.expect(w.snap(w.b).reason).toBe("An offered item changed. Check it and trade again.")
			t.expect(holdings(w)).toBe(before)
			released(w)
		end)
	end)

	t.describe("the revision of the offers", function()
		t.it("goes up with every change of either offer, and only then", function()
			local w = setup()
			to(w, "open")
			local last = w.snap(w.a).revision
			t.expect(type(last)).toBe("number")
			local function rises(change)
				change()
				local now = w.snap(w.a).revision
				t.expect(now > last).toBe(true)
				t.expect(w.shown(w.b).revision).toBe(now)
				last = now
			end
			rises(function()
				w.fire(w.b, "offer", "aura", w.b.aura, false)
			end)
			rises(function()
				w.fire(w.b, "offer", "aura", w.b.aura, true)
			end)
			rises(function()
				w.fire(w.a, "offer", "wing", w.a.wing, false)
				w.fire(w.a, "offer", "wing", w.a.wing, true)
			end)
			rises(function()
				Rules.findWing(w.Data.get(w.a), w.a.wing).stars = 2
				w.Data.changed(w.a)
			end)
			w.ready(w.a)
			w.fire(w.a, "ready", false)
			w.ready(w.a)
			w.ready(w.b)
			w.Data.changed(w.a)
			t.expect(w.snap(w.a).phase).toBe("countdown")
			t.expect(w.snap(w.a).revision).toBe(last)
		end)
		t.it("Ready for an offer that has changed on the way does not count, and shows the new one", function()
			local w = setup()
			to(w, "open")
			w.ready(w.b)
			local seen = w.snap(w.a).revision
			w.fire(w.b, "offer", "aura", w.b.aura, false)
			w.fire(w.a, "ready", true, seen)
			local now = w.shown(w.a) -- at once
			t.expect(now.phase).toBe("open")
			t.expect(#now.theirs).toBe(0)
			t.expect(now.revision > seen).toBe(true)
			t.expect(w.snap(w.a).myReady).toBe(false)
			t.expect(w.snap(w.b).theirReady).toBe(false)
			w.ready(w.b)
			w.ready(w.a)
			t.expect(w.snap(w.a).phase).toBe("countdown")
		end)
		t.it("Confirm for an older offer does not count, not even in the next Confirm phase", function()
			local w = setup()
			to(w, "confirm")
			local before = holdings(w)
			local seen = w.shown(w.a).revision
			w.fire(w.b, "offer", "aura", w.b.aura, false)
			w.fire(w.a, "confirm", seen)
			t.expect(w.snap(w.a).phase).toBe("open")
			w.ready(w.a)
			w.ready(w.b)
			w.advance(C.tradeCountdown + 0.1)
			t.expect(w.shown(w.a).phase).toBe("confirm")
			for _, bad in { seen, tostring(w.shown(w.a).revision), 0 / 0, true, {}, seen + 100 } do
				w.fire(w.a, "confirm", bad)
			end
			w.fire(w.a, "confirm")
			t.expect(w.snap(w.a).myConfirmed).toBe(false)
			w.confirm(w.b)
			w.advance(3)
			t.expect(w.snap(w.b).phase).toBe("confirm")
			t.expect(holdings(w)).toBe(before)
			w.confirm(w.a)
			w.advance(2)
			t.expect(w.snap(w.a).phase).toBe("done")
			t.expect(#w.errors).toBe(0)
		end)
		t.it("a yes to the old offers is gone; both agree anew and the trade is made", function()
			local w = setup()
			to(w, "confirm")
			w.confirm(w.a)
			w.fire(w.b, "offer", "aura", w.b.aura, false)
			w.confirm(w.b) -- alone it does nothing
			w.advance(1)
			t.expect(w.shown(w.b).phase).toBe("open")
			t.expect(w.shown(w.b).theirConfirmed).toBe(false)
			w.ready(w.a)
			w.ready(w.b)
			w.advance(C.tradeCountdown + 0.1)
			t.expect(w.shown(w.a).myConfirmed).toBe(false)
			w.confirm(w.b)
			w.advance(2)
			t.expect(w.shown(w.a).phase).toBe("confirm")
			w.confirm(w.a)
			w.advance(2)
			t.expect(w.shown(w.a).phase).toBe("done")
			t.expect(#w.Data.get(w.a).wings).toBe(1)
			t.expect(#w.Data.get(w.a).auras).toBe(1)
			t.expect(#w.Data.get(w.b).wings).toBe(3)
			t.expect(#w.Data.get(w.b).auras).toBe(1)
		end)
		t.it("is not asked for to take Ready back", function()
			local w = setup()
			to(w, "countdown")
			w.fire(w.a, "ready", false)
			t.expect(w.snap(w.a).phase).toBe("open")
			t.expect(w.shown(w.b).theirReady).toBe(false)
		end)
		t.it("only the one who was late gets an answer, and a flood of them only a few", function()
			local w = setup()
			to(w, "confirm")
			w.advance(5)
			local before = w.sends()
			w.fire(w.a, "confirm", 0)
			t.expect(w.sends() - before).toBe(1)
			for _ = 1, 500 do
				w.fire(w.a, "confirm", 0)
				w.fire(w.a, "ready", true, 0)
			end
			t.expect(w.sends() - before <= 10).toBe(true)
		end)
	end)

	t.describe("a guardian's fight", function()
		local function lastNote(w, player)
			local notes = w.notes(player)
			return notes[#notes]
		end
		t.it("refuses a request at once, and asking later is not blocked", function()
			local w = setup()
			w.fighting[2] = "crystal"
			to(w, "requested")
			t.expect(lastNote(w, w.a)).toBe("D2 is in a fight.")
			t.expect(w.snap(w.b).phase).toBeNil()
			t.expect(#w.notes(w.b)).toBe(0)
			w.fighting[2] = nil
			w.advance(3)
			to(w, "requested")
			t.expect(w.snap(w.b).phase).toBe("requested")
		end)
		t.it("nor can a fighter ask", function()
			local w = setup()
			w.fighting[1] = "crystal"
			to(w, "requested")
			t.expect(lastNote(w, w.a)).toBe("You cannot trade in a fight.")
			t.expect(w.snap(w.b).phase).toBeNil()
		end)
		for id, other in { 2, 1 } do
			t.it(`ends an open request when player {id} comes into one`, function()
				local w = setup()
				to(w, "requested")
				w.fighting[id] = "crystal"
				w.advance(1.1)
				local fighter, free = if id == 1 then w.a else w.b, if id == 1 then w.b else w.a
				t.expect(w.shown(free).phase).toBe("cancelled")
				t.expect(w.shown(free).reason).toBe(`D{id} is in a fight.`)
				t.expect(w.shown(fighter).phase).toBe("cancelled")
				t.expect(w.shown(fighter).reason).toBe("You cannot trade in a fight.")
				-- both may ask and be asked again
				w.fighting[id] = nil
				w.advance(3)
				w.fire(w.a, "request", w.b.UserId)
				t.expect(w.snap(w.b).phase).toBe("requested")
				w.fire(w.b, "answer", true)
				t.expect(w.snap(w.a).phase).toBe("open")
				t.expect(other ~= id).toBe(true)
			end)
		end
		t.it("that has just begun: neither a yes nor taking the request back does harm", function()
			local w = setup()
			to(w, "requested")
			w.fighting[2] = "crystal"
			w.fire(w.b, "answer", true)
			t.expect(w.shown(w.a).phase).toBe("cancelled")
			t.expect(w.shown(w.a).reason).toBe("D2 is in a fight.")
			w.fighting[2] = nil
			w.advance(3.1)
			to(w, "requested")
			w.fighting[2] = "crystal"
			w.fire(w.a, "cancel")
			w.fighting[2] = nil
			w.advance(3.1)
			to(w, "requested")
			t.expect(w.snap(w.b).phase).toBe("requested")
		end)
		t.it("counts for real players only", function()
			local w = setup()
			w.fighting[-1001] = "crystal"
			w.fire(w.a, "request", standIn(w).userId)
			t.expect(w.snap(w.a).phase).toBe("requested")
		end)
	end)

	t.describe("saving", function()
		t.it("cancels and moves nothing when the first save fails", function()
			local w = setup()
			to(w, "confirm")
			local before = holdings(w)
			w.store.failAll = true
			w.confirm(w.a)
			w.confirm(w.b)
			w.advance(10)
			t.expect(w.snap(w.a).phase).toBe("cancelled")
			t.expect(w.snap(w.a).reason).toBe(UNAVAILABLE)
			t.expect(w.snap(w.b).reason).toBe(UNAVAILABLE)
			t.expect(holdings(w)).toBe(before)
			w.store.failAll = false
			released(w)
		end)
		t.it("cancels when only one side's first save fails", function()
			local w = setup()
			to(w, "confirm")
			local before = holdings(w)
			local save = w.Data.saveNow
			w.Data.saveNow = function(player)
				return player ~= w.b and save(player)
			end
			w.confirm(w.a)
			w.confirm(w.b)
			w.advance(1)
			t.expect(w.snap(w.a).reason).toBe(UNAVAILABLE)
			t.expect(holdings(w)).toBe(before)
		end)
		t.it("gives up on a slow first save within 10 seconds", function()
			local w = setup()
			local before = holdings(w)
			toSaving(w, 40)
			w.advance(10)
			t.expect(w.snap(w.a).reason).toBe(UNAVAILABLE)
			t.expect(holdings(w)).toBe(before)
			released(w)
			w.advance(60)
			t.expect(holdings(w)).toBe(before)
		end)
		t.it("retries a failed save after the swap, without mentioning it", function()
			local w = setup()
			to(w, "confirm")
			w.Data.onChanged(function()
				if #w.Data.get(w.a).auras == 2 and not w.broke then
					w.broke = true
					w.store.failAll = true
				end
			end)
			w.confirm(w.a)
			w.confirm(w.b)
			w.advance(5)
			t.expect(w.snap(w.a).phase).toBe("done")
			t.expect(w.snap(w.a).reason).toBe("Trade complete.")
			t.expect(#w.notes(w.a)).toBe(0)
			t.expect(#w.record(1).profile.auras).toBe(1)
			w.store.failAll = false
			w.advance(40) -- well before the 120 s autosave
			t.expect(#w.record(1).profile.auras).toBe(2)
			t.expect(#w.record(2).profile.wings).toBe(3)
		end)
		t.it("stays complete when a player leaves during the save after the swap", function()
			local w = setup()
			to(w, "confirm")
			w.Data.onChanged(function()
				if #w.Data.get(w.a).auras == 2 then
					w.store.latency = function()
						return 3
					end
				end
			end)
			w.confirm(w.a)
			w.confirm(w.b)
			w.advance(1)
			t.expect(w.snap(w.b).phase).toBe("done")
			w.leave(w.a)
			w.advance(30)
			t.expect(#w.record(1).profile.auras).toBe(2)
			t.expect(#w.record(1).profile.wings).toBe(1)
			t.expect(#w.record(2).profile.wings).toBe(3)
			t.expect(#w.record(2).profile.auras).toBe(0)
			t.expect(#w.errors).toBe(0)
		end)
	end)

	-- The server dies: what has reached the store is all there is. Every write is a moment at which that can happen.
	-- Afterwards both players join another server, and the trade must have happened for both or for neither.
	t.describe("a server that dies", function()
		local function copy(v)
			if type(v) ~= "table" then
				return v
			end
			local out = {}
			for k, x in v do
				out[k] = copy(x)
			end
			return out
		end
		local function made(profileA, profileB)
			local a = `{#profileA.wings} wings {#profileA.auras} auras`
			local b = `{#profileB.wings} wings {#profileB.auras} auras`
			local all = `{a}, {b}`
			return if all == "2 wings 1 auras, 2 wings 1 auras"
				then "neither"
				elseif all == "1 wings 2 auras, 3 wings 0 auras" then "both"
				else all
		end
		-- Another server on `records`, once the locks of the dead one are free.
		local servers = 0
		local function another(records, now)
			servers += 1
			local w = Fakes.new({ jobId = "job-" .. servers, records = records })
			w.now = now + 601
			w.Data.start()
			return w
		end
		local JOINS = {
			["a first"] = function(w)
				local a = w.join(1)
				w.advance(5)
				return a, w.join(2)
			end,
			["b first"] = function(w)
				local b = w.join(2)
				w.advance(5)
				return w.join(1), b
			end,
			["at the same time"] = function(w)
				w.store.latency = function(key)
					return if key == "p_1" then 0.3 else 0.2
				end
				return w.join(1), w.join(2)
			end,
			-- the server that a joins dies too, before it has saved him, and then b's
			["on servers that die as well"] = function(w)
				for id = 1, 2 do
					local next = another(w.store.records, w.now)
					next.join(id)
					next.advance(5)
					w.now = next.now + 601
				end
				local b = w.join(2)
				w.advance(5)
				return w.join(1), b
			end,
		}
		-- What the players own after a crash with these records, in every order of joining.
		local function after(records, now)
			local seen = {}
			for how, join in JOINS do
				local w = another(copy(records), now)
				local a, b = join(w)
				w.advance(10)
				local profileA, profileB = w.Data.get(a), w.Data.get(b)
				table.insert(seen, if profileA and profileB then made(profileA, profileB) else "not loaded: " .. how)
				w.leave(a)
				w.leave(b)
				w.advance(10)
				table.insert(seen, made(w.record(1).profile, w.record(2).profile))
				t.expect(#w.errors).toBe(0)
			end
			for _, one in seen do
				if one ~= seen[1] then
					return "not the same for all: " .. table.concat(seen, " / ")
				end
			end
			return seen[1]
		end
		-- Trades, with `broken` called right after the swap, and says what a crash after each write leads to.
		local function outcomes(broken)
			local w = setup()
			to(w, "confirm")
			local records, from = copy(w.store.records), #w.store.writes
			local swapped = false
			w.Data.onChanged(function()
				if not swapped and #w.Data.get(w.a).auras == 2 then
					swapped = true
					if broken then
						broken(w)
					end
				end
			end)
			w.confirm(w.a)
			w.confirm(w.b)
			w.advance(20)
			t.expect(swapped).toBe(true)
			local out = { after(records, w.now) }
			for i = from + 1, #w.store.writes do
				records[w.store.writes[i].key] = copy(w.store.writes[i].value)
				table.insert(out, after(records, w.now))
			end
			return table.concat(out, "; ")
		end

		t.it("before, between or after the saves", function()
			t.expect(outcomes()).toBe("neither; neither; neither; both; both")
		end)
		for id = 1, 2 do
			t.it(`while the save of player {id} fails after the swap`, function()
				t.expect(outcomes(function(w)
					w.store.failKeys["p_" .. id] = true
				end)).toBe("neither; neither; neither; both")
			end)
			t.it(`after player {id} left at once and the save of the other fails`, function()
				t.expect(outcomes(function(w)
					w.store.failKeys["p_" .. 3 - id] = true
					w.spawn(w.leave, if id == 1 then w.a else w.b)
				end)).toBe("neither; neither; neither; both")
			end)
			t.it(`after player {id} left at once, when that last save fails`, function()
				t.expect(outcomes(function(w)
					w.store.failKeys["p_" .. id] = true
					w.spawn(w.leave, if id == 1 then w.a else w.b)
				end)).toBe("neither; neither; neither; both")
			end)
		end
		t.it("while both saves fail after the swap", function()
			t.expect(outcomes(function(w)
				w.store.failAll = true
			end)).toBe("neither; neither; neither")
		end)

		-- After the swap no save for `keys` lands, and 601 seconds later there is another server on the same store.
		local function cutOff(...)
			local w = setup()
			to(w, "confirm")
			local keys = { ... }
			w.Data.onChanged(function()
				if #w.Data.get(w.a).auras == 2 then
					for _, key in keys do
						w.store.failKeys[key] = true
					end
				end
			end)
			w.confirm(w.a)
			w.confirm(w.b)
			w.advance(5)
			t.expect(w.snap(w.a).phase).toBe("done")
			return w, another(w.store.records, w.now)
		end
		for id = 1, 2 do
			t.it(`that was only cut off cannot bring the trade back once player {id} is on another one`, function()
				local w, new = cutOff("p_1", "p_2")
				local first = new.join(id)
				new.advance(5)
				t.expect(#new.Data.get(first).auras).toBe(1)
				w.store.failKeys = {}
				w.advance(60)
				t.expect(w.a.Parent).toBeNil()
				t.expect(w.b.Parent).toBeNil()
				local second = new.join(3 - id)
				new.advance(20)
				t.expect(#new.Data.get(second).auras).toBe(1)
				new.leave(first)
				new.leave(second)
				new.advance(5)
				t.expect(made(w.record(1).profile, w.record(2).profile)).toBe("neither")
			end)
			t.it(`leaves player {id} alone who is still there, when the trade is in his record`, function()
				local w, new = cutOff("p_" .. 3 - id)
				local other = new.join(3 - id)
				new.advance(5)
				new.leave(other)
				new.advance(5)
				t.expect(made(w.record(1).profile, w.record(2).profile)).toBe("both")
				w.advance(200)
				t.expect((if id == 1 then w.a else w.b).Parent ~= nil).toBe(true)
			end)
		end
		t.it("no guess while the other record cannot be read: the player is sent away and his record is free", function()
			for _, leaves in { false, true } do
				local _, new = cutOff("p_2")
				new.store.failKeys.p_1 = true
				local b = new.join(2)
				new.advance(1)
				if leaves then
					new.leave(b)
				end
				new.advance(20)
				t.expect(b.Parent).toBeNil()
				t.expect(new.record(2).lockedBy).toBeNil()
				t.expect(new.record(2).profile.tradePending ~= nil).toBe(true)
				new.store.failKeys = {}
				new.join(1)
				local again = new.join(2)
				new.advance(5)
				t.expect(#new.Data.get(again).wings).toBe(3)
			end
		end)
		t.it("leaves nothing behind in the profiles of a trade that is saved or cancelled", function()
			for _, cancelled in { false, true } do
				local w = setup()
				if cancelled then
					toSaving(w)
					w.fire(w.a, "cancel")
				else
					to(w, "saving")
				end
				w.advance(20)
				t.expect(w.snap(w.a).phase).toBe(if cancelled then "cancelled" else "done")
				w.leave(w.a)
				w.leave(w.b)
				w.advance(10)
				for id = 1, 2 do
					t.expect(w.record(id).profile.tradePending).toBeNil()
					t.expect(w.record(id).profile.tradesDone).toBeNil()
				end
			end
		end)
		local DAY = 86400
		local function held(profile)
			local n = 0
			for _ in profile.tradesDone or {} do
				n += 1
			end
			return n
		end
		t.it("is still made good after the partner has made many more trades", function()
			local _, new = cutOff("p_2")
			local a = new.join(1)
			new.advance(5)
			for i = 1, 60 do
				new.advance(1)
				new.Data.tradeDone(new.Data.get(a), "t" .. i)
			end
			new.leave(a)
			new.advance(5)
			new.leave(new.join(2))
			local b = new.join(2)
			new.advance(5)
			new.leave(b)
			new.advance(5)
			t.expect(made(new.record(1).profile, new.record(2).profile)).toBe("both")
		end)
		t.it("trades are remembered for 180 days, and 2000 at most", function()
			local w = setup()
			local profile = w.Data.get(w.a)
			w.Data.tradeDone(profile, "first")
			w.now += 179 * DAY
			w.Data.tradeDone(profile, "second")
			t.expect(profile.tradesDone.first ~= nil).toBe(true)
			w.now += 2 * DAY
			w.Data.tradeDone(profile, "third")
			t.expect(profile.tradesDone.first).toBeNil()
			t.expect(held(profile)).toBe(2)
			for i = 1, 2010 do
				w.now += 1
				w.Data.tradeDone(profile, "t" .. i)
			end
			t.expect(held(profile)).toBe(2000)
			t.expect(profile.tradesDone.t10).toBeNil()
			t.expect(profile.tradesDone.t11 ~= nil and profile.tradesDone.t2010 ~= nil).toBe(true)
		end)
		t.it("an id without a time counts, and is kept from now on", function()
			local w, new = cutOff("p_2")
			local done = w.record(1).profile.tradesDone
			for id in done do
				done[id] = true
			end
			local a, b = new.join(1), new.join(2)
			new.advance(5)
			t.expect(made(new.Data.get(a), new.Data.get(b))).toBe("both")
			local profile = new.Data.get(a)
			new.Data.tradeDone(profile, "next")
			t.expect(held(profile)).toBe(2)
			new.now += 181 * DAY
			new.Data.tradeDone(profile, "last")
			t.expect(held(profile)).toBe(1)
		end)
		t.it("that closes during the first save: who is elsewhere already does not stop the last save of the other", function()
			local w = setup()
			to(w, "confirm")
			local first = true
			w.store.latency = function(key)
				if key == "p_1" then
					return 0.1
				end
				local wait = if first then 0.5 else 8
				first = false
				return wait
			end
			w.confirm(w.a)
			w.confirm(w.b)
			w.advance(0.05)
			local profileB = w.Data.get(w.b)
			w.close()
			w.advance(0.6) -- both first saves are there and the last one of a, that of b is on its way
			t.expect(w.record(1).lockedBy).toBeNil()
			t.expect(w.record(2).lockedBy).toBe("job-A")
			profileB.coins = 777 -- what only the last save has
			local new = another(w.store.records, w.now - 601)
			local a = new.join(1)
			new.advance(1)
			t.expect(#new.Data.get(a).wings).toBe(2)
			w.advance(20)
			t.expect(w.record(2).lockedBy).toBeNil()
			t.expect(w.record(2).profile.coins).toBe(777)
			new.leave(a)
			new.advance(5)
			t.expect(made(w.record(1).profile, w.record(2).profile)).toBe("neither")
		end)
		for _, clock in { "goes on", "stands still too" } do
			t.it(`stands still during the first save makes no trade afterwards, though both are saved (os.clock {clock})`, function()
				local w = setup()
				to(w, "confirm")
				local before = holdings(w)
				local save, frozen = w.Data.saveNow, false
				w.Data.saveNow = function(player)
					local ok = save(player)
					if not frozen then
						frozen = true
						w.now += 300
						w.clockLost = if clock == "goes on" then 0 else 300
					end
					return ok
				end
				w.confirm(w.a)
				w.confirm(w.b)
				w.advance(320)
				t.expect(frozen).toBe(true)
				t.expect(w.shown(w.a).reason).toBe(UNAVAILABLE)
				t.expect(holdings(w)).toBe(before)
			end)
		end
	end)

	t.describe("the same player twice on one server", function()
		t.it("the old one is sent away and his open request with him; the new one can trade", function()
			local w = setup()
			to(w, "requested") -- a asks b, and joins again
			local again = w.player(1, 0)
			w.advance(1)
			t.expect(w.a.Parent).toBeNil()
			t.expect(#w.a.kicks).toBe(1)
			t.expect(w.snap(w.b).phase).toBe("cancelled")
			w.advance(C.tradeRequestSeconds)
			w.fire(w.b, "request", 1)
			t.expect(w.snap(again).phase).toBe("requested")
			w.fire(again, "answer", true)
			t.expect(w.snap(again).phase).toBe("open")
			t.expect(#w.errors).toBe(0)
		end)
		t.it("a late PlayerRemoving of the old one does not end the new one's trade", function()
			local w = setup()
			local old = w.a
			function old.Kick() end -- he goes later
			local again = w.player(1, 0)
			w.advance(1)
			w.players = { again, w.b } -- GetPlayerByUserId answers the new one
			w.fire(w.b, "request", 1)
			w.fire(again, "answer", true)
			t.expect(w.snap(again).phase).toBe("open")
			w.leave(old)
			t.expect(w.snap(again).phase).toBe("open")
			w.leave(again)
			t.expect(w.snap(w.b).phase).toBe("cancelled")
			t.expect(#w.errors).toBe(0)
		end)
		t.it("keeps what he traded in the new session when the old one goes at last", function()
			local w = setup()
			local c = w.player(3, 6)
			w.settle()
			-- b's first save is still on its way when the server stands still for ten seconds
			to(w, "confirm")
			w.store.latency = function(key)
				return if key == "p_2" then 2 else 0.5
			end
			w.confirm(w.a)
			w.confirm(w.b)
			w.advance(1)
			w.now += 10
			w.clockLost += 10
			w.advance(3)
			t.expect(w.shown(w.a).reason).toBe(UNAVAILABLE)
			-- b is back before the server has heard that he was gone, and gives his wing to c
			local again = w.player(2, 5)
			w.advance(10)
			w.leave(w.a)
			w.fire(again, "request", 3)
			w.fire(c, "answer", true)
			w.fire(again, "offer", "wing", w.b.wing, true)
			w.ready(again)
			w.ready(c)
			w.advance(C.tradeCountdown + 0.1)
			w.confirm(again)
			w.confirm(c)
			w.advance(10)
			t.expect(w.shown(c).reason).toBe("Trade complete.")
			t.expect(#w.record(3).profile.wings).toBe(2)
			w.leave(w.b)
			w.advance(10)
			w.leave(again)
			w.leave(c)
			w.advance(10)
			t.expect(#w.record(3).profile.wings).toBe(2)
			t.expect(#w.record(2).profile.wings).toBe(1)
			t.expect(#w.record(2).profile.auras).toBe(1)
			t.expect(#w.record(1).profile.wings).toBe(2)
			t.expect(#w.errors).toBe(0)
		end)
	end)

	t.describe("a lent thing", function()
		t.it("is marked with its first owner, and is his own again when it comes back", function()
			local w = setup()
			to(w, "confirm")
			w.confirm(w.a)
			w.confirm(w.b)
			w.advance(2)
			local a, b = w.Data.get(w.a), w.Data.get(w.b)
			local lent = b.wings[#b.wings]
			t.expect({ lent.traded, lent.owner } :: any).toEqual({ true, w.a.UserId })
			t.expect({ a.auras[#a.auras].traded, a.auras[#a.auras].owner } :: any).toEqual({ true, w.b.UserId })
			w.advance(C.tradeCountdown + 10)
			w.fire(w.a, "request", w.b.UserId)
			w.fire(w.b, "answer", true)
			w.fire(w.b, "offer", "wing", lent.id, true)
			w.ready(w.a)
			w.ready(w.b)
			w.advance(C.tradeCountdown + 0.1)
			w.confirm(w.a)
			w.confirm(w.b)
			w.advance(2)
			local home = a.wings[#a.wings]
			t.expect({ home.wingType, home.traded, home.owner } :: any).toEqual({ lent.wingType, nil, nil })
			t.expect(w.record(1).profile.wings[#a.wings].traded).toBeNil()
			t.expect(#w.errors).toBe(0)
		end)
	end)

	t.describe("one side of a trade", function()
		t.it("made alone is the same as with the swap: ids, mutation, stars and order", function()
			local w = setup()
			local a, b = w.Data.get(w.a), w.Data.get(w.b)
			local second = Rules.addWing(a, "fire", 0)
			second.mutation, second.stars = "golden", 3
			second.traded, second.owner = true, 2 -- this one comes home
			local offerA = { { kind = "wing", id = second.id }, { kind = "wing", id = w.a.wing }, { kind = "aura", id = w.a.aura } }
			local offerB = { { kind = "aura", id = w.b.aura }, { kind = "wing", id = w.b.wing } }
			local sideA, sideB = Rules.tradeSides(a, b, offerA, offerB)
			local aloneA, aloneB = table.clone(a), table.clone(b)
			Rules.finishTrade(aloneA, sideA, 1, 2)
			Rules.finishTrade(aloneB, sideB, 2, 1)
			t.expect(Rules.swapTrade(a, b, offerA, offerB, 1, 2)).toBe(true)
			t.expect(aloneA).toEqual(a)
			t.expect(aloneB).toEqual(b)
			local marks = {}
			for _, wing in b.wings do
				marks[wing.wingType .. wing.stars] = { wing.traded or false, wing.owner or 0 }
			end
			t.expect(marks.fire3).toEqual({ false, 0 })
			t.expect(#b.wings).toBe(3)
		end)
	end)

	t.describe("a failing swap", function()
		local function run(sabotage)
			local w = setup()
			to(w, "confirm")
			sabotage(w)
			local before = holdings(w)
			w.confirm(w.a)
			w.confirm(w.b)
			w.advance(2)
			t.expect(holdings(w)).toBe(before)
			t.expect(w.snap(w.a).phase).toBe("cancelled")
			t.expect(w.snap(w.b).phase).toBe("cancelled")
			return w
		end
		t.it("throwing leaves both players free", function()
			released(run(function(w)
				w.rules.swapTrade = function()
					error("boom")
				end
			end))
		end)
		t.it("part way through keeps both profiles whole", function()
			local w = run(function(w)
				w.Data.get(w.b).nextItemId = nil
			end)
			w.Data.get(w.b).nextItemId = 10
			released(w)
		end)
	end)

	t.describe("limits", function()
		t.it("forgets a participant who left", function()
			local w = setup()
			local first = w.Trade.participantFor(w.a)
			t.expect(w.Trade.participantFor(w.a) == first).toBe(true)
			w.leave(w.a)
			t.expect(w.Trade.participantFor(w.a) == first).toBe(false)
		end)
		t.it("limits offer and Ready spam", function()
			local w = setup()
			to(w, "open")
			local before = w.sends()
			for _ = 1, 500 do
				w.fire(w.a, "offer", "wing", w.a.wing, false)
				w.fire(w.a, "offer", "wing", w.a.wing, true)
				w.fire(w.a, "ready", true, w.shown(w.a).revision)
				w.fire(w.a, "ready", true, 0)
				w.fire(w.a, "confirm", 0)
				w.fire(w.a, "ready", false)
			end
			t.expect(w.sends() - before < 80).toBe(true)
			w.advance(5)
			w.fire(w.a, "offer", "wing", w.a.wing, false)
			w.fire(w.a, "offer", "wing", w.a.wing, true)
			t.expect(#w.snap(w.a).mine).toBe(1)
		end)
		local ends = {
			declined = function(w)
				w.fire(w.b, "answer", false)
			end,
			expired = function(w)
				w.advance(C.tradeRequestSeconds + 0.5)
			end,
			withdrawn = function(w)
				w.fire(w.a, "cancel")
			end,
		}
		for name, finishRequest in ends do
			t.it("a " .. name .. " request cannot be sent again to the same player for 30 s", function()
				local w = setup()
				to(w, "requested")
				finishRequest(w)
				w.advance(5)
				w.fire(w.a, "request", w.b.UserId)
				t.expect(w.snap(w.b).phase).toBe("cancelled")
				local c = w.player(3, 2)
				w.settle()
				w.advance(4)
				w.fire(w.a, "request", c.UserId)
				t.expect(w.snap(c).phase).toBe("requested")
				w.fire(w.a, "cancel")
				w.advance(31)
				w.fire(w.a, "request", w.b.UserId)
				t.expect(w.snap(w.b).phase).toBe("requested")
			end)
		end
		t.it("accepting from out of range cancels", function()
			local w = setup()
			to(w, "requested")
			w.b.moveTo(C.tradeRange + 2)
			w.fire(w.b, "answer", true)
			t.expect(w.snap(w.a).phase).toBe("cancelled")
		end)
		t.it("counts as trading from the answer to the end, not while only asked", function()
			local w = setup()
			t.expect(w.Trade.isTrading(w.a)).toBe(false)
			to(w, "requested")
			t.expect(w.Trade.isTrading(w.a)).toBe(false)
			t.expect(w.Trade.isTrading(w.b)).toBe(false)
			w.fire(w.b, "answer", true)
			t.expect(w.Trade.isTrading(w.a)).toBe(true)
			t.expect(w.Trade.isTrading(w.b)).toBe(true)
			w.fire(w.a, "cancel")
			t.expect(w.Trade.isTrading(w.a)).toBe(false)
			t.expect(w.Trade.isTrading(w.b)).toBe(false)
		end)
		t.it("goes by where the server takes the players to be, not by what their clients say", function()
			local w = setup()
			local own = w.Flight.position
			w.Flight.position = function(player)
				return if player == w.b then vec(C.tradeRange + 2) else own(player)
			end
			w.fire(w.a, "request", w.b.UserId)
			t.expect(w.snap(w.b).phase).toBeNil()
		end)
		t.it("refuses a request when a position is not a number", function()
			local w = setup()
			w.b.moveTo(0 / 0)
			w.fire(w.a, "request", w.b.UserId)
			t.expect(w.snap(w.b).phase).toBeNil()
		end)
	end)

	local function toStandIn(w, b)
		w.fire(w.a, "request", b.userId)
		w.Trade.handle(b, "answer", true)
		w.fire(w.a, "offer", "wing", w.a.wing, true)
		w.Trade.handle(b, "offer", "wing", b.wing, true)
		w.ready(w.a)
		w.Trade.handle(b, "ready", true, b.last.revision)
		w.advance(C.tradeCountdown + 0.1)
		w.spawn(w.Trade.handle, b, "confirm", b.last.revision)
		w.confirm(w.a)
		w.advance(1)
	end

	local function confirmBoth(w)
		w.confirm(w.a)
		w.confirm(w.b)
	end

	local function lastNote(w, player)
		local notes = w.notes(player)
		return notes[#notes]
	end

	t.describe("trading policy", function()
		local NOT_ALLOWED = "Trading is not available for your account."
		t.it("refuses a request from a restricted player", function()
			local w = setup()
			w.restricted[1] = true
			to(w, "requested")
			t.expect(lastNote(w, w.a)).toBe(NOT_ALLOWED)
			t.expect(w.snap(w.b).phase).toBeNil()
		end)
		t.it("refuses a request to a restricted player", function()
			local w = setup()
			w.restricted[2] = true
			to(w, "requested")
			t.expect(lastNote(w, w.a)).toBe("D2 cannot trade.")
			t.expect(w.snap(w.b).phase).toBeNil()
		end)
		for _, id in { 1, 2 } do
			local function reasons(w)
				t.expect(w.snap(w.a).phase).toBe("cancelled")
				t.expect(w.snap(w.a).reason).toBe(if id == 1 then NOT_ALLOWED else "D2 cannot trade.")
				t.expect(w.snap(w.b).reason).toBe(if id == 2 then NOT_ALLOWED else "D1 cannot trade.")
			end
			t.it("is checked again at the answer, side " .. id, function()
				local w = setup()
				to(w, "requested")
				w.restricted[id] = true
				w.fire(w.b, "answer", true)
				reasons(w)
			end)
			t.it("is checked again before the first save, side " .. id, function()
				local w = setup()
				to(w, "confirm")
				w.restricted[id] = true
				local before, writes = holdings(w), #w.store.writes
				confirmBoth(w)
				w.advance(2)
				reasons(w)
				t.expect(holdings(w)).toBe(before)
				t.expect(#w.store.writes).toBe(writes)
			end)
			t.it("is checked again after the first save, side " .. id, function()
				local w = setup()
				toSaving(w)
				w.restricted[id] = true
				local before = holdings(w)
				w.advance(10)
				reasons(w)
				t.expect(holdings(w)).toBe(before)
			end)
		end
		t.it("counts a stand-in as allowed", function()
			local w = setup()
			local b = standIn(w)
			toStandIn(w, b)
			t.expect(b.last.phase).toBe("done")
		end)
	end)

	t.describe("saving, narrow windows", function()
		t.it("honours a cancel landing after both saves but before the swap", function()
			local w = setup()
			local before = holdings(w)
			toSaving(w, 2.05) -- 0.1 s in; the commit wakes every 0.1 s
			w.advance(1.97)
			w.fire(w.a, "cancel")
			w.advance(5)
			t.expect(w.snap(w.a).reason).toBe("You cancelled the trade.")
			t.expect(holdings(w)).toBe(before)
		end)
		t.it("ignores offer, Ready and Confirm calls while saving", function()
			local w = setup()
			toSaving(w)
			w.fire(w.a, "offer", "wing", w.a.wing, false)
			w.fire(w.b, "offer", "aura", w.b.aura, false)
			w.fire(w.a, "ready", false)
			w.fire(w.b, "ready", false)
			confirmBoth(w)
			t.expect(w.snap(w.a).phase).toBe("saving")
			-- the marks stay as confirmed: nothing was cleared under the save
			t.expect(w.snap(w.a).myReady).toBe(true)
			t.expect(w.snap(w.a).theirReady).toBe(true)
			t.expect(w.snap(w.a).myConfirmed).toBe(true)
			w.advance(10)
			completed(w)
		end)
		t.it("refuses new and incoming requests while saving", function()
			local w = setup()
			local c = w.player(3, 2)
			w.settle()
			toSaving(w)
			w.fire(w.a, "request", 3)
			w.fire(c, "request", 1)
			t.expect(lastNote(w, w.a)).toBe("Finish your current trade first.")
			t.expect(lastNote(w, c)).toBe("D1 is busy.")
			t.expect(w.snap(c).phase).toBeNil()
			w.advance(10)
			completed(w)
		end)
		-- a's saves start failing just after the swap
		local function breakSecondSave(w)
			w.Data.onChanged(function()
				if #w.Data.get(w.a).auras == 2 and not w.broke then
					w.broke = true
					w.store.failKeys["p_1"] = true
				end
			end)
		end
		t.it("retries the one player whose second save failed, and records what moved", function()
			local w = setup()
			to(w, "confirm")
			breakSecondSave(w)
			confirmBoth(w)
			w.advance(10)
			t.expect(#w.record(1).profile.auras).toBe(1)
			t.expect(#w.record(2).profile.wings).toBe(3)
			local logged = {}
			for _, text in w.warnings do
				if string.find(text, "Trade save failed", 1, true) then
					table.insert(logged, text)
				end
			end
			t.expect(#logged).toBe(1)
			for _, part in { "user 1.", "between 1 and 2", "1 gave wing w2 shard and got aura a4 ember_aura", "2 gave aura a3 ember_aura and got wing w4 shard" } do
				t.expect(string.find(logged[1], part, 1, true) ~= nil).toBe(true)
			end
			w.store.failKeys["p_1"] = nil
			w.advance(40)
			t.expect(#w.record(1).profile.auras).toBe(2)
		end)
		t.it("stops retrying once that player has left", function()
			local w = setup()
			local calls = 0
			local save = w.Data.saveNow
			w.Data.saveNow = function(player)
				if player == w.a then
					calls += 1
				end
				return save(player)
			end
			to(w, "confirm")
			breakSecondSave(w)
			confirmBoth(w)
			w.advance(10)
			w.leave(w.a)
			local atLeaving = calls
			w.advance(200)
			t.expect(calls).toBe(atLeaving)
		end)
		t.it("saves a stand-in before and after, and cancels if its save fails", function()
			local w = setup()
			local b = standIn(w)
			toStandIn(w, b)
			t.expect(b.saves).toBe(2)
			local w2 = setup()
			local b2 = standIn(w2)
			b2.saveOk = false
			toStandIn(w2, b2)
			t.expect(b2.last.phase).toBe("cancelled")
			t.expect(#b2.data.wings).toBe(2)
			t.expect(#w2.Data.get(w2.a).wings).toBe(2)
		end)
	end)

	t.describe("snapshot coalescing", function()
		t.it("sends a flood of item changes as few snapshots, ending on the truth", function()
			local w = setup()
			to(w, "open")
			w.advance(1)
			local before = w.sends()
			local profile = w.Data.get(w.a)
			for i = 1, 1000 do
				profile.equippedWing = if i % 2 == 1 then w.a.wing else "w1"
				w.Data.changed(w.a)
			end
			profile.equippedWing = "w1"
			Rules.findWing(profile, w.a.wing).stars = 3
			w.Data.changed(w.a)
			t.expect(w.sends() - before <= 2).toBe(true)
			t.expect(w.snap(w.b).theirs[1].stars).toBe(3)
			t.expect(w.sends() - before <= 4).toBe(true)
		end)
		t.it("sends phase changes at once", function()
			local w = setup()
			local phase
			w.failSend.check = function(name, snapshot)
				if name == "TradeState" then
					phase = snapshot.phase
				end
				return false
			end
			to(w, "requested")
			t.expect(phase).toBe("requested")
			w.fire(w.b, "answer", true)
			t.expect(phase).toBe("open")
			w.fire(w.a, "offer", "wing", w.a.wing, true)
			w.ready(w.a)
			w.ready(w.b)
			t.expect(phase).toBe("countdown")
			w.fire(w.a, "ready", false)
			t.expect(phase).toBe("open")
			w.ready(w.a)
			w.ready(w.b)
			w.advance(C.tradeCountdown + 0.1)
			t.expect(phase).toBe("confirm")
			w.store.latency = function()
				return 1
			end
			confirmBoth(w)
			t.expect(phase).toBe("saving")
			w.fire(w.a, "cancel")
			t.expect(phase).toBe("cancelled")
			w.advance(10)
			t.expect(phase).toBe("cancelled")
		end)
		t.it("still closes the window when the final snapshot cannot be sent", function()
			local w = setup()
			to(w, "confirm")
			w.failSend.check = function(name, snapshot)
				return name == "TradeState" and snapshot.phase == "done" and snapshot.mine ~= nil
			end
			confirmBoth(w)
			w.advance(2)
			for _, p in { w.a, w.b } do
				t.expect(w.snap(p)).toEqual({ phase = "done", reason = "Trade complete." })
			end
		end)
	end)

	t.describe("time between completed trades", function()
		t.it("makes both wait 10 s, saying how long", function()
			local w = setup()
			local c = w.player(3, 2)
			w.settle()
			to(w, "confirm")
			confirmBoth(w)
			w.advance(2)
			w.fire(w.a, "request", 3)
			t.expect(lastNote(w, w.a)).toBe("You can trade again in 8 seconds.")
			w.fire(c, "request", 2)
			t.expect(lastNote(w, c)).toBe("D2 can trade again in 8 seconds.")
			t.expect(w.snap(c).phase).toBeNil()
			w.advance(9)
			w.fire(w.a, "request", 3)
			t.expect(w.snap(c).phase).toBe("requested")
		end)
		t.it("does not start after a cancelled trade", function()
			local w = setup()
			to(w, "open")
			w.fire(w.a, "cancel")
			w.advance(3.5)
			w.fire(w.a, "request", 2)
			t.expect(w.snap(w.b).phase).toBe("requested")
		end)
	end)

	C.aurasTradeable = false
	t.describe("auras that can't be traded", function()
		local STAY = "Auras can't be traded."
		t.it("never get into an offer, and the trade goes on with wings", function()
			local w = setup()
			w.fire(w.a, "request", w.b.UserId)
			w.fire(w.b, "answer", true)
			w.fire(w.b, "offer", "aura", w.b.aura, true)
			t.expect(w.notes(w.b)).toEqual({ STAY })
			t.expect(#w.snap(w.a).theirs).toBe(0)
			w.fire(w.a, "offer", "wing", w.a.wing, true)
			w.ready(w.a)
			w.ready(w.b)
			w.advance(C.tradeCountdown + 0.1)
			w.confirm(w.a)
			w.confirm(w.b)
			w.advance(2)
			t.expect(w.snap(w.a).phase).toBe("done")
			t.expect({ #w.Data.get(w.a).wings, #w.Data.get(w.b).wings }).toEqual({ 1, 3 })
			t.expect({ #w.Data.get(w.a).auras, #w.Data.get(w.b).auras }).toEqual({ 1, 1 })
		end)
		t.it("are not accepted nor exchanged, however they got into an offer", function()
			for _, phase in { "confirm", "saving" } do
				C.aurasTradeable = true
				local w = setup()
				local before = holdings(w)
				if phase == "saving" then
					toSaving(w)
				else
					to(w, phase)
				end
				C.aurasTradeable = false
				w.confirm(w.a)
				w.confirm(w.b)
				w.advance(5)
				if phase == "confirm" then -- both see it again, and agree again
					t.expect(w.snap(w.a).phase).toBe("open")
					w.ready(w.a)
					w.ready(w.b)
					w.advance(C.tradeCountdown + 0.1)
					w.confirm(w.a)
					w.confirm(w.b)
					w.advance(5)
				end
				for _, p in { w.a, w.b } do
					t.expect({ w.snap(p).phase, w.snap(p).reason }).toEqual({ "cancelled", STAY })
				end
				t.expect(holdings(w)).toBe(before)
				t.expect({ w.Data.get(w.a).tradePending, w.Data.get(w.b).tradePending }).toEqual({})
			end
		end)
	end)
end
