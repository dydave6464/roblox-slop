-- The star map's remotes (src/server/MapServer.luau) with the real Data.luau and rules.
local roblox = require("@lune/roblox")

local Fakes = require("./helpers/fakes")
local Explore = require("../src/shared/Explore")
local Layout = require("../src/shared/Layout")
local MapView = require("../src/shared/MapView")

local function setup()
	local w = Fakes.new()
	w.Data.start()
	local handlers, sent = {}, {}
	local Remotes = {
		handle = function(name, callback)
			handlers[name] = callback
		end,
		event = function(name)
			return {
				FireClient = function(_self, player, ...)
					table.insert(sent, { name = name, player = player, args = table.pack(...) })
				end,
			}
		end,
	}
	local MapServer = w.load("src/server/MapServer.luau", {
		Remotes = Remotes,
		ReplicatedStorage = { Shared = { Explore = Explore, Layout = Layout, MapView = MapView } },
	}, {})
	MapServer.start()
	local player = w.join(1)
	w.settle()
	w.MapServer, w.sent, w.p, w.profile = MapServer, sent, player, w.Data.get(player)
	function w.call(name, ...)
		w.advance(1)
		return handlers[name](player, ...)
	end
	w.handlers = handlers
	return w
end

local BAD = { 5, 0 / 0, math.huge, true, {}, "", "bogus", "station", "stopped_station", "nomad", string.rep("x", 5000) }

return function(t)
	t.describe("MapServer", function()
		t.it("tracks a planet, saves it and stops again", function()
			local w = setup()
			t.expect(w.call("TrackPlace", "volcanic")).toBe(true)
			t.expect(w.profile.tracked).toBe("volcanic")
			t.expect(w.call("TrackPlace", nil)).toBe(true)
			t.expect(w.profile.tracked).toBeNil()
		end)
		t.it("refuses what is not on the player's map", function()
			local w = setup()
			w.profile.tracked = "crystal"
			for _, bad in BAD do
				local ok, reason = w.call("TrackPlace", bad)
				t.expect(ok).toBeNil()
				t.expect(reason).toBe("unknown")
			end
			t.expect((w.call("TrackPlace", "hollow_moon"))).toBeNil()
			t.expect(w.profile.tracked).toBe("crystal")
		end)
		t.it("reveals a place for the session and tells the client", function()
			local w = setup()
			t.expect(w.MapServer.reveal(w.p, "hollow_moon")).toBe(true)
			local last = w.sent[#w.sent]
			t.expect(last.name).toBe("MapReveal")
			t.expect(last.args[1]).toEqual({ "hollow_moon" })
			t.expect(w.call("TrackPlace", "hollow_moon")).toBe(true)
			t.expect(w.profile.places).toEqual({})
			for _, bad in BAD do
				t.expect(w.MapServer.reveal(w.p, bad)).toBe(false)
			end
			Explore.discover(w.profile, "long_silence")
			t.expect(w.MapServer.reveal(w.p, "long_silence")).toBe(false)
		end)
		t.it("reveals a place once and never a planet", function()
			local w = setup()
			t.expect(w.MapServer.reveal(w.p, "volcanic")).toBe(false)
			t.expect(w.MapServer.reveal(w.p, "hollow_moon")).toBe(true)
			local sent = #w.sent
			t.expect(w.MapServer.reveal(w.p, "hollow_moon")).toBe(false)
			t.expect(#w.sent).toBe(sent)
		end)
		t.it("reveals the nearest hidden place that is still news", function()
			local w = setup()
			local near = Layout.places.volcanic.center
			local seen = {}
			for _ = 1, 4 do
				local id = w.MapServer.revealNearest(w.p, near)
				t.expect(Layout.places[id].kind).toBe("hidden")
				t.expect(seen[id]).toBeNil()
				seen[id] = true
			end
			t.expect(w.MapServer.revealNearest(w.p, near)).toBeNil()
			t.expect(w.sent[#w.sent].args[1]).toEqual({ "hollow_moon", "long_silence", "whisper_nebula", "wingfall_graveyard" })

			w = setup()
			Explore.discover(w.profile, "hollow_moon")
			local at = Layout.places.hollow_moon.center
			local id = w.MapServer.revealNearest(w.p, roblox.Vector3.new(at.x, at.y, at.z))
			t.expect(id ~= nil and id ~= "hollow_moon").toBe(true)
			t.expect(w.MapServer.revealNearest(w.p, nil)).toBeNil()
			t.expect(w.MapServer.revealNearest(w.p, { x = 0 / 0, y = 0, z = 0 })).toBeNil()
			t.expect(w.MapServer.revealNearest(w.newPlayer(2), at)).toBeNil()
		end)
		t.it("forgets reveals when the player leaves", function()
			local w = setup()
			w.MapServer.reveal(w.p, "hollow_moon")
			w.leave(w.p)
			w.p.Parent = nil
			t.expect(w.MapServer.reveal(w.p, "hollow_moon")).toBe(false)
		end)
		t.it("unlocks a planet for its price, once, and only after it was reached", function()
			local w = setup()
			local price = require("../src/shared/Catalog").planets.volcanic.unlockCost
			w.profile.coins = price + 1e9
			local ok, reason = w.call("UnlockFromMap", "volcanic")
			t.expect(ok).toBeNil()
			t.expect(reason).toBe("not_discovered")
			t.expect(w.profile.coins).toBe(price + 1e9)
			w.profile.places.volcanic = true
			t.expect(w.call("UnlockFromMap", "volcanic")).toBe(true)
			t.expect(w.profile.coins).toBe(1e9)
			t.expect(w.profile.unlocked.volcanic).toBe(true)
			ok, reason = w.call("UnlockFromMap", "volcanic")
			t.expect(reason).toBe("already")
			t.expect(w.profile.coins).toBe(1e9)
			for _, bad in BAD do
				t.expect((w.call("UnlockFromMap", bad))).toBeNil()
			end
		end)
		t.it("gives a reward once", function()
			local w = setup()
			for i = 1, 4 do
				w.profile.places[Layout.placeOrder[i]] = true
			end
			for _, bad in BAD do
				t.expect((w.call("ClaimMapReward", bad))).toBeNil()
			end
			t.expect(select(2, w.call("ClaimMapReward", 8))).toBe("not_yet")
			local reward = w.call("ClaimMapReward", 4)
			t.expect(reward.coins > 0).toBe(true)
			t.expect(w.profile.coins).toBe(reward.coins)
			t.expect(select(2, w.call("ClaimMapReward", 4))).toBe("claimed")
			t.expect(w.profile.coins).toBe(reward.coins)
		end)
		t.it("holds back a flood of requests, each remote for itself", function()
			local w = setup()
			w.advance(1)
			t.expect(w.handlers.TrackPlace(w.p, "volcanic")).toBe(true)
			t.expect(select(2, w.handlers.TrackPlace(w.p, "crystal"))).toBe("cooldown")
			t.expect(select(2, w.handlers.ClaimMapReward(w.p, 4))).toBe("not_yet")
			w.advance(0.3)
			t.expect(w.handlers.TrackPlace(w.p, "crystal")).toBe(true)
		end)
		t.it("answers before the profile is there", function()
			local w = setup()
			local other = w.newPlayer(2)
			for _, name in { "TrackPlace", "UnlockFromMap", "ClaimMapReward" } do
				t.expect(select(2, w.handlers[name](other, "volcanic"))).toBe("no_profile")
			end
			t.expect(w.MapServer.reveal(other, "hollow_moon")).toBe(false)
		end)
	end)
end
