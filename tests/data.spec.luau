local Fakes = require("./helpers/fakes")

local created = {}

local function started(options)
	local w = Fakes.new(options)
	w.Data.start()
	table.insert(created, w)
	return w
end

local function profileWith(w, coins)
	local p = w.Profile.new()
	p.coins = coins
	return p
end

local KICK_LOCKED = "Your data is still saving from another server. Please rejoin in a moment."
local KICK_FAILED = "Could not load your data. Please rejoin."
local KICK_OTHER = "Your data was opened on another server. Please rejoin."

return function(t)
	-- Every case must finish without an error escaping from any fake thread.
	local function it(name, fn)
		t.it(name, function()
			created = {}
			fn()
			for _, w in created do
				if #w.errors > 0 then
					error("thread error: " .. w.errors[1], 0)
				end
			end
		end)
	end

	t.describe("Data basics", function()
		it("loads a new player with the default profile and sends it", function()
			local w = started()
			local p = w.join(1)
			w.settle()
			t.expect(w.Data.get(p).coins).toBe(0)
			t.expect(#w.sent).toBe(1)
			t.expect(w.record(1).lockedBy).toBe("job-A")
		end)

		it("loads saved data and saves changes with saveNow", function()
			local w = started()
			w.seed(2, profileWith(w, 40))
			local p = w.join(2)
			w.settle()
			t.expect(w.Data.get(p).coins).toBe(40)
			w.Data.get(p).coins = 55
			w.Data.changed(p)
			local result
			w.spawn(function()
				result = w.Data.saveNow(p)
			end)
			w.settle()
			t.expect(result).toBe(true)
			t.expect(w.record(2).profile.coins).toBe(55)
		end)

		it("releases the lock and saves on leave, and get returns nil", function()
			local w = started()
			local p = w.join(3)
			w.settle()
			w.Data.get(p).coins = 9
			w.leave(p)
			w.settle()
			t.expect(w.record(3).profile.coins).toBe(9)
			t.expect(w.record(3).lockedBy).toBeNil()
			t.expect(w.Data.get(p)).toBeNil()
		end)

		it("onLoaded fires for players already loaded", function()
			local w = started()
			local p = w.join(4)
			w.settle()
			local seen
			w.Data.onLoaded(function(player)
				seen = player
			end)
			w.settle()
			t.expect(seen).toBe(p)
		end)

		it("uses a generated owner id when JobId is empty (M5)", function()
			local w = started({ jobId = "" })
			w.join(5)
			w.settle()
			t.expect(w.record(5).lockedBy).toBe("guid-1")
		end)
	end)

	t.describe("Load failures", function()
		it("kicks after 3 failed attempts and never writes", function()
			local w = started()
			w.store.failAll = true
			local p = w.join(10)
			w.advance(30)
			t.expect(p.kicks[1]).toBe(KICK_FAILED)
			t.expect(w.store.calls).toBe(3 + 3) -- three loads, then three tries to clear a lock that one may have taken
			t.expect(#w.store.writes).toBe(0)
			t.expect(w.Data.get(p)).toBeNil()
		end)

		it("leaves no lock behind when every load took it and only the answers were lost", function()
			local w = started()
			w.seed(14, profileWith(w, 7))
			w.store.loseAnswers = 3
			local p = w.join(14)
			w.advance(30)
			t.expect(p.kicks).toEqual({ KICK_FAILED })
			t.expect(w.record(14).lockedBy).toBeNil()
			t.expect(w.record(14).profile.coins).toBe(7)
			local other = Fakes.new({ jobId = "job-B", records = w.store.records }) -- at once, on another server
			table.insert(created, other)
			other.Data.start()
			local again = other.join(14)
			other.settle()
			t.expect(other.Data.get(again).coins).toBe(7)
		end)

		it("leaves no lock behind when the player leaves after a lost answer", function()
			local w = started()
			w.seed(15, profileWith(w, 7))
			w.store.loseAnswers = 1
			local p = w.join(15)
			w.settle()
			t.expect(w.record(15).lockedBy ~= nil).toBe(true)
			w.leave(p)
			w.advance(10)
			t.expect(w.record(15).lockedBy).toBeNil()
			t.expect(w.record(15).profile.coins).toBe(7)
		end)

		it("never clears the lock of another server after failed loads", function()
			local w = started()
			w.seed(16, profileWith(w, 7), { by = "job-B", at = w.time() })
			w.store.failCount = 3
			local p = w.join(16)
			w.advance(30)
			t.expect(p.kicks).toEqual({ KICK_FAILED })
			t.expect(w.record(16).lockedBy).toBe("job-B")
			t.expect(#w.store.writes).toBe(0)
		end)

		it("never clears the lock of the player's next load on this server", function()
			local w = started()
			w.seed(17, profileWith(w, 7))
			local calls = 0
			w.store.latency = function()
				calls += 1
				return if calls == 4 then 5 else 0 -- the release is slow
			end
			w.store.loseAnswers = 3
			local p = w.join(17)
			w.advance(5)
			t.expect(calls).toBe(4)
			w.leave(p)
			local again = w.join(17)
			w.advance(20)
			t.expect(w.Data.get(again).coins).toBe(7)
			t.expect(w.record(17).lockedBy ~= nil).toBe(true)
			w.Data.get(again).coins = 8
			w.leave(again)
			w.advance(5)
			t.expect(w.record(17).profile.coins).toBe(8)
		end)

		it("waits on a fresh foreign lock, then kicks without writing", function()
			local w = started()
			w.seed(11, profileWith(w, 7), { by = "job-B", at = w.time() })
			local p = w.join(11)
			w.advance(60)
			t.expect(p.kicks[1]).toBe(KICK_LOCKED)
			t.expect(#w.store.writes).toBe(0)
			t.expect(w.record(11).profile.coins).toBe(7)
		end)

		it("takes over a stale foreign lock", function()
			local w = started()
			w.seed(12, profileWith(w, 7), { by = "job-B", at = w.time() - 700 })
			local p = w.join(12)
			w.settle()
			t.expect(w.Data.get(p).coins).toBe(7)
		end)

		it("kicks and releases the lock when loading throws (M4)", function()
			local w = started()
			w.seed(13, profileWith(w, 7))
			local original = w.Profile.reconcile
			w.Profile.reconcile = function()
				error("boom")
			end
			local p = w.join(13)
			w.advance(5)
			w.Profile.reconcile = original
			t.expect(p.kicks[1]).toBe(KICK_FAILED)
			t.expect(w.record(13).lockedBy).toBeNil()
			t.expect(w.record(13).profile.coins).toBe(7)
		end)
	end)

	t.describe("Rejoin on the same server (I1)", function()
		it("waits for the slow final save so progress is not rolled back", function()
			local w = started()
			w.seed(20, profileWith(w, 100))
			local p1 = w.join(20)
			w.settle()
			w.Data.get(p1).coins = 500
			local calls = 0
			w.store.latency = function()
				calls += 1
				return if calls == 1 then 3 else 0 -- only the final save is slow
			end
			w.leave(p1)
			local p2 = w.join(20)
			w.advance(1)
			t.expect(w.Data.get(p2)).toBeNil() -- must not have loaded the old 100 yet
			w.advance(20)
			local profile = w.Data.get(p2)
			t.expect(profile ~= nil).toBe(true)
			t.expect(profile.coins).toBe(500)
			profile.coins = 501
			w.leave(p2)
			w.advance(20)
			t.expect(w.record(20).profile.coins).toBe(501)
		end)

		it("kicks the rejoining player if the old save never finishes", function()
			local w = started()
			local p1 = w.join(21)
			w.settle()
			w.store.latency = function()
				return 1000
			end
			w.leave(p1)
			local p2 = w.join(21)
			w.advance(40)
			t.expect(p2.kicks[1]).toBe(KICK_LOCKED)
		end)

		it("a mid-load release does not clear a newer session's lock", function()
			local w = started()
			w.store.latency = function()
				return 2
			end
			local p1 = w.join(22)
			w.advance(1)
			w.leave(p1) -- leaves while its load is in flight
			local p2 = w.join(22)
			w.advance(30)
			w.store.latency = function()
				return 0
			end
			t.expect(w.Data.get(p2) ~= nil).toBe(true)
			t.expect(w.record(22).lockedBy).toBe("job-A")
		end)

		it("ends an open session of the same player first, and never saves it again", function()
			local w = started()
			local ended = {}
			w.Data.onLeaving(function(player)
				table.insert(ended, player)
			end)
			local p1 = w.join(23)
			w.settle()
			local old = w.Data.get(p1)
			old.coins = 40 -- not saved yet
			w.store.latency = function()
				return 3
			end
			local kicked = 0
			function p1.Kick() -- and PlayerRemoving comes much later
				kicked += 1
			end
			local p2 = w.join(23)
			w.advance(2)
			t.expect(kicked).toBe(1)
			t.expect(w.Data.get(p1)).toBeNil()
			t.expect(w.Data.get(p2)).toBeNil() -- the old save is still on its way
			w.advance(10)
			t.expect(w.Data.get(p2).coins).toBe(40)
			w.Data.get(p2).coins = 50
			w.spawn(w.Data.saveNow, p2)
			w.advance(5)
			local writes = #w.store.writes
			old.coins = 1
			w.leave(p1)
			w.advance(10)
			t.expect(#w.store.writes).toBe(writes)
			t.expect(#ended).toBe(1)
			t.expect(ended[1]).toBe(p1)
			t.expect(w.record(23).profile.coins).toBe(50)
			t.expect(w.record(23).lockedBy).toBe("job-A")
			w.leave(p2)
			w.advance(10)
			t.expect(w.record(23).profile.coins).toBe(50)
			t.expect(w.record(23).lockedBy).toBeNil()
		end)

		it("a quick rejoin loads what the first session saved last, once", function()
			local w = started()
			local p1 = w.join(24)
			w.settle()
			w.Data.get(p1).coins = 40
			w.store.latency = function()
				return 1
			end
			local writes = #w.store.writes
			w.leave(p1)
			local p2 = w.join(24)
			w.advance(10)
			t.expect(w.Data.get(p2).coins).toBe(40)
			t.expect(#w.store.writes - writes).toBe(2) -- the last save and the load
			t.expect(#p2.kicks).toBe(0)
		end)

		it("ends a session of the same player that was still loading when he joined again", function()
			local w = started()
			w.store.latency = function()
				return 2
			end
			local p1 = w.join(25)
			w.advance(1)
			local p2 = w.join(25)
			w.advance(20)
			t.expect(w.Data.get(p1)).toBeNil()
			t.expect(w.Data.get(p2) ~= nil).toBe(true)
			t.expect(w.record(25).lockedBy).toBe("job-A")
			w.leave(p1)
			w.advance(10)
			t.expect(w.record(25).lockedBy).toBe("job-A")
		end)

		it("of two that wait for the same old session the later one plays", function()
			local w = started()
			local p1 = w.join(26)
			w.settle()
			w.store.latency = function()
				return 3
			end
			w.leave(p1)
			local p2 = w.join(26)
			w.advance(0.1)
			local p3 = w.join(26)
			w.advance(30)
			t.expect(w.Data.get(p2)).toBeNil()
			t.expect(p2.kicks[1]).toBe(KICK_LOCKED)
			t.expect(w.Data.get(p3) ~= nil).toBe(true)
			t.expect(#p3.kicks).toBe(0)
		end)
	end)

	t.describe("Refused saves (I2)", function()
		it("returns false, kicks, and never saves that session again", function()
			local w = started()
			local p = w.join(30)
			w.settle()
			p.Kick = function(self, message) -- record only; the player stays until we remove them
				table.insert(self.kicks, message)
			end
			w.Data.get(p).coins = 1010
			-- Another server takes the lock and holds newer data.
			w.store.records["p_30"].profile = profileWith(w, 999)
			w.store.records["p_30"].lockedBy = "job-B"
			w.store.records["p_30"].lockedAt = w.time()
			local writesBefore = #w.store.writes
			local result
			w.spawn(function()
				result = w.Data.saveNow(p)
			end)
			w.advance(3)
			t.expect(result).toBe(false)
			t.expect(p.kicks[1]).toBe(KICK_OTHER)
			-- The other server finishes and releases, so the store itself no
			-- longer refuses; only Data's own revocation can stop the write.
			w.store.records["p_30"].lockedBy = nil
			w.advance(400) -- autosave ticks
			w.leave(p) -- final save must not run for the revoked session
			w.advance(60)
			t.expect(#w.store.writes).toBe(writesBefore)
			t.expect(w.record(30).profile.coins).toBe(999)
			t.expect(w.record(30).lockedBy).toBeNil()
		end)

		it("refuses to overwrite newer data after its own lock went stale (S1)", function()
			local w = started()
			local p = w.join(31)
			w.settle()
			w.Data.get(p).coins = 500
			w.Data.changed(p)
			w.store.failAll = true -- this server cannot reach the store
			w.advance(650)
			-- Meanwhile another server took the stale lock, saved 999 and released.
			w.store.records["p_31"] = { profile = profileWith(w, 999), lockedBy = nil, lockedAt = w.time() }
			w.store.failAll = false
			local writesBefore = #w.store.writes
			w.advance(130) -- next autosave tick
			t.expect(#w.store.writes).toBe(writesBefore)
			t.expect(w.record(31).profile.coins).toBe(999)
			t.expect(p.kicks[1]).toBe(KICK_OTHER)
			local result
			w.spawn(function()
				result = w.Data.saveNow(p)
			end)
			w.advance(3)
			t.expect(result).toBe(false)
		end)

		it("goes on after a failed save, and the next autosave makes it good", function()
			local w = started()
			local p = w.join(34)
			w.settle()
			w.Data.get(p).coins = 12
			w.store.failCount = 3 -- every try of one save
			local result
			w.spawn(function()
				result = w.Data.saveNow(p)
			end)
			w.advance(10)
			t.expect(result).toBe(false)
			t.expect(w.store.failCount).toBe(0)
			t.expect(#w.store.writes).toBe(1) -- the load
			w.advance(60) -- nothing has changed since
			t.expect(p.kicks).toEqual({})
			t.expect(w.record(34).profile.coins).toBe(12)
		end)

		it("saves a brand-new player's first changes (lock taken by the load)", function()
			local w = started()
			local p = w.join(32)
			w.settle()
			w.Data.get(p).coins = 12
			local result
			w.spawn(function()
				result = w.Data.saveNow(p)
			end)
			w.settle()
			t.expect(result).toBe(true)
			t.expect(w.record(32).profile.coins).toBe(12)
		end)

		it("keeps saving in the Studio in-memory fallback", function()
			local w = started({ studio = true })
			w.store.failAll = true
			local p = w.join(33)
			w.settle()
			t.expect(w.Data.get(p) ~= nil).toBe(true)
			w.Data.get(p).coins = 5
			local result
			w.spawn(function()
				result = w.Data.saveNow(p)
			end)
			w.settle()
			t.expect(result).toBe(true)
			t.expect(#w.warnings >= 1).toBe(true)
		end)
	end)

	t.describe("Idle sessions keep their lock (I3)", function()
		it("refreshes lockedAt for clean profiles, for 12 players within a small part of the budget", function()
			local w = started()
			local players = {}
			for i = 1, 12 do
				players[i] = w.join(400 + i)
			end
			w.settle()
			local calls = w.store.calls
			local oldest = 0
			for _ = 1, 200 do
				w.advance(12)
				for i = 1, 12 do
					oldest = math.max(oldest, w.time() - w.record(400 + i).lockedAt)
				end
			end
			t.expect(oldest <= 61).toBe(true)
			t.expect((w.store.calls - calls) / 40 <= 12).toBe(true) -- a minute, of 180
			t.expect(w.Data.get(players[1]) ~= nil).toBe(true)
		end)

		it("gathers no saves behind a slow one", function()
			local w = started()
			w.join(41)
			w.settle()
			w.store.latency = function()
				return 200
			end
			local calls = w.store.calls
			w.advance(650)
			t.expect(w.store.calls - calls <= 4).toBe(true)
		end)

		-- A second server on the same store; both clocks go on together.
		local function two(a)
			local b = Fakes.new({ jobId = "job-B", records = a.store.records })
			table.insert(created, b)
			b.Data.start()
			return b, function(seconds)
				for _ = 1, seconds do
					a.advance(1)
					b.advance(1)
				end
			end
		end

		it("lets a player in elsewhere four minutes after a crash, not sooner", function()
			local a = started()
			a.seed(42, profileWith(a, 7))
			a.join(42)
			a.settle()
			local b = two(a) -- and the first server is no more
			b.advance(200)
			local early = b.join(42)
			b.advance(20)
			t.expect(early.kicks).toEqual({ KICK_LOCKED })
			b.advance(20)
			local p = b.join(42)
			b.advance(1)
			t.expect(b.Data.get(p).coins).toBe(7)
		end)

		it("never lets a server write again whose lock was taken while it could not save", function()
			local a = started()
			local p = a.join(43)
			a.settle()
			local b, both = two(a)
			both(70)
			a.Data.get(p).coins = 5
			a.store.failAll = true
			a.leave(p) -- its last save is tried on and on
			both(170)
			local early = b.join(43)
			both(20)
			t.expect(early.kicks).toEqual({ KICK_LOCKED })
			both(60)
			local again = b.join(43)
			both(1)
			t.expect(b.Data.get(again) ~= nil).toBe(true)
			b.Data.get(again).coins = 99
			a.store.failAll = false
			local writes = #a.store.writes
			both(70)
			t.expect(a.record(43).profile.coins).toBe(99)
			t.expect(a.record(43).lockedBy).toBe("job-B")
			b.leave(again)
			both(120)
			t.expect(#a.store.writes).toBe(writes)
			t.expect(a.record(43).profile.coins).toBe(99)
			t.expect(a.record(43).lockedBy).toBeNil()
		end)
	end)

	t.describe("saveNow after the session ends (M1)", function()
		it("does not re-take the lock after leave", function()
			local w = started()
			local p = w.join(50)
			w.settle()
			w.store.latency = function()
				return 5
			end
			local first, second
			w.spawn(function()
				first = w.Data.saveNow(p)
			end)
			w.spawn(function()
				second = w.Data.saveNow(p) -- queued behind the first
			end)
			w.advance(1)
			w.leave(p)
			w.advance(60)
			t.expect(first).toBe(true)
			t.expect(second).toBe(false)
			t.expect(w.record(50).lockedBy).toBeNil()
		end)
	end)

	t.describe("Shutdown (M2, M3)", function()
		it("saves everyone and releases locks within the cap", function()
			local w = started()
			local a = w.join(60)
			local b = w.join(61)
			w.settle()
			w.Data.get(a).coins = 3
			w.Data.get(b).coins = 4
			w.store.latency = function()
				return 2
			end
			w.close()
			w.advance(10)
			t.expect(w.finishedClose).toBe(true)
			t.expect(w.record(60).profile.coins).toBe(3)
			t.expect(w.record(61).lockedBy).toBeNil()
		end)

		it("waits for a load that is still in flight and releases its lock", function()
			local w = started()
			w.store.latency = function()
				return 4
			end
			local p = w.join(62)
			w.advance(1)
			w.close()
			w.advance(2)
			t.expect(w.finishedClose).toBe(false) -- the load is still in flight
			w.advance(10)
			t.expect(w.finishedClose).toBe(true)
			t.expect(w.Data.get(p)).toBeNil()
			t.expect(w.record(62).lockedBy).toBeNil()
		end)

		it("retries the final save with growing waits", function()
			local w = started()
			local p = w.join(63)
			w.settle()
			w.Data.get(p).coins = 8
			w.store.failCount = 5
			w.leave(p)
			w.advance(60)
			t.expect(w.record(63).profile.coins).toBe(8)
			t.expect(w.record(63).lockedBy).toBeNil()
		end)

		it("keeps retrying a final save through an outage longer than a minute", function()
			local w = started()
			local p = w.join(1)
			w.settle()
			w.Data.get(p).coins = 70
			w.Data.changed(p)
			w.store.failAll = true
			w.leave(p)
			local function couldNotSave()
				local n = 0
				for _, warning in w.warnings do
					if string.find(warning, "Could not save", 1, true) then
						n += 1
					end
				end
				return n
			end
			w.advance(200)
			t.expect(couldNotSave()).toBe(1)
			t.expect(w.record(1).lockedBy).toBe("job-A")
			w.store.failAll = false
			w.advance(10)
			t.expect(w.record(1).profile.coins).toBe(70)
			t.expect(w.record(1).lockedBy).toBeNil()
			local calls = w.store.calls
			w.advance(60)
			t.expect(w.store.calls).toBe(calls)
			t.expect(couldNotSave()).toBe(1)
		end)

		it("gives up at the 25 second cap during shutdown", function()
			local w = started()
			w.join(64)
			w.settle()
			w.store.failAll = true
			w.close()
			w.advance(20)
			t.expect(w.finishedClose).toBe(false) -- still retrying
			w.advance(5)
			t.expect(w.finishedClose).toBe(true) -- returned by the 25 s cap
			local calls = w.store.calls
			w.advance(60)
			t.expect(w.store.calls).toBe(calls) -- no store call after the cap
		end)

		it("retries a failed lock release (M7)", function()
			local w = started()
			w.store.latency = function()
				return 2
			end
			local p = w.join(65)
			w.advance(1)
			w.leave(p) -- leaves while its load is in flight
			w.store.failCount = 1 -- the first release call errors
			w.advance(20)
			t.expect(w.record(65).lockedBy).toBeNil()
		end)
	end)

	t.describe("Hooks", function()
		it("onLeaving callbacks that yield do not delay the save beyond 2 seconds (M6)", function()
			local w = started()
			local p = w.join(70)
			w.settle()
			w.Data.onLeaving(function()
				w.wait(1000)
			end)
			w.Data.get(p).coins = 6
			w.leave(p)
			w.advance(3)
			t.expect(w.record(70).profile.coins).toBe(6)
		end)

		it("onChanged runs synchronously and send is coalesced", function()
			local w = started()
			local p = w.join(71)
			w.settle()
			local calls = 0
			w.Data.onChanged(function()
				calls += 1
			end)
			local before = #w.sent
			w.Data.changed(p)
			w.Data.changed(p)
			w.Data.changed(p)
			t.expect(calls).toBe(3)
			w.advance(1)
			t.expect(#w.sent - before).toBe(1)
		end)

		it("does not send what only the servers need to know about trades, and keeps it in the profile", function()
			local w = started()
			local p = w.join(73)
			w.settle()
			local profile = w.Data.get(p)
			profile.coins = 12
			profile.tradesDone = { one = 5 }
			profile.tradePending = { id = "two" }
			w.Data.changed(p)
			w.advance(1)
			local sent = w.sent[#w.sent].profile
			t.expect(sent.tradesDone).toBeNil()
			t.expect(sent.tradePending).toBeNil()
			for key, value in profile do
				if key ~= "tradesDone" and key ~= "tradePending" then
					t.expect(sent[key]).toEqual(value)
				end
			end
			t.expect(profile.tradesDone).toEqual({ one = 5 })
			w.spawn(w.Data.saveNow, p)
			w.settle()
			t.expect(w.record(73).profile.tradesDone).toEqual({ one = 5 })
			t.expect(w.record(73).profile.tradePending).toEqual({ id = "two" })
		end)

		it("sends the whole profile once, and then only what has changed in it", function()
			local w = started()
			local saved = profileWith(w, 5)
			saved.trail = "stardust"
			w.seed(74, saved)
			local p = w.join(74)
			w.settle()
			local profile = w.Data.get(p)
			t.expect(w.sent[1].gone).toBeNil()
			t.expect(w.sent[1].news).toEqual(profile)
			local function change(fn)
				fn()
				w.Data.changed(p)
				w.advance(0.2)
				local last = w.sent[#w.sent]
				t.expect(last.profile).toEqual(profile)
				return last
			end
			local last = change(function() -- in place, as every rule does it
				profile.minerals.crystal_shard = 3
				profile.quests.progress.mine = 2
			end)
			t.expect({ last.news, last.gone }).toEqual({ { minerals = profile.minerals, quests = profile.quests }, {} })
			last = change(function()
				profile.trail = nil
				profile.wings[1].stars = 2
			end)
			t.expect({ last.news, last.gone }).toEqual({ { wings = profile.wings }, { "trail" } })
			last = change(function() end) -- who waits for an answer still hears one
			t.expect({ last.news, last.gone }).toEqual({ {}, {} })
			w.leave(p)
			w.advance(1)
			local again = w.join(74)
			w.advance(1)
			t.expect(w.sent[#w.sent].player).toBe(again)
			t.expect(w.sent[#w.sent].gone).toBeNil()
		end)

		it("a throwing onChanged callback does not stop the next one", function()
			local w = started()
			local p = w.join(72)
			w.settle()
			local ran = 0
			w.Data.onChanged(function()
				error("bad callback")
			end)
			w.Data.onChanged(function()
				ran += 1
			end)
			w.Data.changed(p)
			t.expect(ran).toBe(1)
			t.expect(#w.warnings >= 1).toBe(true)
		end)

		it("changed does nothing for a player without a loaded profile", function()
			local w = started()
			local calls = 0
			w.Data.onChanged(function()
				calls += 1
			end)
			local stranger = w.newPlayer(73) -- never loaded
			local before = #w.sent
			w.Data.changed(stranger)
			w.advance(1)
			t.expect(calls).toBe(0)
			t.expect(#w.sent).toBe(before)
		end)
	end)
end
