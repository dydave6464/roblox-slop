-- The Star Recycler on the server (src/server/Recycler.luau) with the real Data and rules, and the machine as it is built.
local roblox = require("@lune/roblox")

local Fakes = require("./helpers/fakes")
local Layout = require("../src/shared/Layout")
local Profile = require("../src/shared/Profile")
local Recycler = require("../src/shared/Recycler")
local World = require("./helpers/world")

local V = roblox.Vector3
local SPOT = Layout.station.recycler.pos

local function add(p, wingType, mutation, mark)
	local wing: any = { id = "w" .. p.nextItemId, wingType = wingType, mutation = mutation or "normal", stars = 0 }
	if mark then
		wing[mark] = true
	end
	p.nextItemId += 1
	table.insert(p.wings, wing)
	return wing.id
end

-- rolls: what the draws of the server give, one after the other; then 0
local function serve(change, rolls)
	local w = Fakes.new()
	w.handlers, w.at, w.offered, w.restricted = {}, V.new(SPOT.x + 5, SPOT.y + 3, SPOT.z), nil, false
	w.rolls = rolls or {}
	w.machine = {
		IsDescendantOf = function()
			return true
		end,
		GetPivot = function()
			return { Position = V.new(SPOT.x, SPOT.y + 3, SPOT.z) }
		end,
	}
	w.Service = w.load("src/server/Recycler.luau", {
		CollectionService = { GetTagged = function(_, tag)
			return if tag == "Recycler" then { w.machine } else {}
		end },
		ReplicatedStorage = { Shared = { Recycler = Recycler } },
		Remotes = { handle = function(name, f)
			w.handlers[name] = f
		end },
		Siblings = {
			Flight = { position = function()
				return w.at
			end },
			Trade = { isOffered = function(_, kind, id)
				return kind == "wing" and id == w.offered
			end },
			Policy = { randomRestricted = function()
				return w.restricted
			end },
		},
	}, {
		workspace = {},
		Random = { new = function()
			return { NextNumber = function()
				return table.remove(w.rolls, 1) or 0
			end }
		end },
	})
	w.Data.start()
	w.Service.start()
	local p = Profile.new()
	p.equippedWing = add(p, "diamond")
	add(p, "void")
	add(p, "solar")
	w.shard = { add(p, "shard"), add(p, "shard"), add(p, "shard") }
	if change then
		change(p)
	end
	w.seed(1, Profile.toSave(p))
	local player = w.join(1)
	w.advance(1)
	w.player, w.profile = player, w.Data.get(player)
	function w.ask(name, ...)
		w.advance(0.3) -- past the limiter
		local out
		w.spawn(function(...)
			out = table.pack(w.handlers[name](player, ...))
		end, ...)
		w.advance(0.2)
		return out and out[1], out and out[2], out ~= nil
	end
	return w
end

local function spins(count)
	return function(p)
		p.spins = count
	end
end

return function(t)
	t.describe("Star Recycler, service", function()
		t.it("takes wings and gives Stardust, all or none", function()
			local w = serve()
			local done = w.ask("RecyclerPut", { w.shard[1], w.shard[2] })
			t.expect(done).toEqual({ count = 2, dust = 4 })
			t.expect(w.profile.recycler.dust).toBe(4)
			t.expect({ w.ask("RecyclerPut", { w.shard[3] }) }).toEqual({ nil, "last", true })
			t.expect({ w.ask("RecyclerPut", { w.shard[1] }) }).toEqual({ nil, "not_owned", true })
			t.expect(w.profile.recycler.dust).toBe(4)
		end)
		t.it("refuses bad requests, from far away, for an offered wing and too fast", function()
			local w = serve(spins(2))
			for _, bad in { 5, "x", {}, { 1 }, { a = "w4" }, { w.shard[1], w.shard[1] }, { [1] = w.shard[1], [3] = w.shard[2] } } :: { any } do
				t.expect({ w.ask("RecyclerPut", bad) }).toEqual({ nil, "bad_request", true })
			end
			t.expect({ w.ask("RecyclerPut", nil) }).toEqual({ nil, "bad_request", true })
			for _, bad in { 5, "x", true, {} } :: { any } do
				t.expect({ w.ask("RecyclerSpin", bad) }).toEqual({ nil, "bad_request", true })
			end
			w.offered = w.shard[2]
			t.expect({ w.ask("RecyclerPut", { w.shard[1], w.shard[2] }) }).toEqual({ nil, "offered", true })
			t.expect(#w.profile.wings).toBe(7)
			w.offered = nil
			w.at = V.new(SPOT.x + 26, SPOT.y + 3, SPOT.z)
			t.expect({ w.ask("RecyclerPut", { w.shard[1] }) }).toEqual({ nil, "too_far", true })
			t.expect({ w.ask("RecyclerSpin", "wheel") }).toEqual({ nil, "too_far", true })
			w.at = nil
			t.expect({ w.ask("RecyclerSpin", "wheel") }).toEqual({ nil, "too_far", true })
			w.at = V.new(SPOT.x, SPOT.y, SPOT.z)
			t.expect(w.ask("RecyclerPut", { w.shard[1] }).count).toBe(1)
			t.expect({ w.handlers.RecyclerPut(w.player, { w.shard[2] }) }).toEqual({ nil, "cooldown" })
			t.expect(w.profile.spins).toBe(2)
		end)
		t.it("draws, saves, and only then answers", function()
			local w = serve(spins(2), { 0.35 })
			w.store.latency = function()
				return 1
			end
			local before = w.profile.auraPoints
			local answer, _, answered = w.ask("RecyclerSpin", "wheel")
			t.expect(answered).toBe(false)
			t.expect(w.profile.auraPoints).toBe(before + 20)
			-- a second one waits for the first
			t.expect({ w.ask("RecyclerSpin", "wheel") }).toEqual({ nil, "busy", true })
			t.expect(w.profile.spins).toBe(1)
			w.advance(1.2)
			t.expect(w.record(1).profile.spins).toBe(1)
			t.expect(w.record(1).profile.auraPoints).toBe(before + 20)
			t.expect(answer).toBeNil()
			w.store.latency = function()
				return 0
			end
			w.rolls = { 0.35 }
			answer = w.ask("RecyclerSpin", "wheel")
			t.expect(answer.prize).toBe("aura")
			t.expect(answer.given.auraPoints).toBe(20)
			t.expect({ w.ask("RecyclerSpin", "wheel") }).toEqual({ nil, "no_spins", true })
		end)
		t.it("loses nothing when the player leaves before the answer", function()
			local w = serve(spins(1), { 0.35 })
			local before = w.profile.auraPoints
			w.store.latency = function()
				return 1
			end
			w.ask("RecyclerSpin", "wheel")
			w.leave(w.player)
			w.advance(10)
			t.expect(w.record(1).profile.spins or 0).toBe(0)
			t.expect(w.record(1).profile.auraPoints).toBe(before + 20)
			t.expect(#w.errors).toBe(0)
		end)
		t.it("answers after two seconds also when the store does not", function()
			local w = serve(spins(1), { 0.35 })
			w.store.latency = function()
				return 60
			end
			local answer
			w.spawn(function()
				answer = w.handlers.RecyclerSpin(w.player, "wheel")
			end)
			w.advance(1.8)
			t.expect(answer).toBeNil()
			w.advance(0.4)
			t.expect(answer.prize).toBe("aura")
		end)
		t.it("reports a won wing", function()
			local w = serve(spins(1), { 0.999 })
			local answer = w.ask("RecyclerSpin", "wheel")
			t.expect(answer.given.wing.wingType).toBe("fortune")
			local reports = w.reported("wing")
			t.expect(#reports).toBe(1)
			t.expect(reports[1].detail).toEqual({ wingType = "fortune", mutation = "normal", how = "recycler" })
		end)
		t.it("saves a won wing that waits while the storage is full, and reports it once", function()
			local w = serve(function(p)
				p.spins = 1
				while #p.wings < 60 do
					add(p, "shard")
				end
			end, { 0.96, 0.1, 0.5 })
			local answer = w.ask("RecyclerSpin", "wheel")
			t.expect({ answer.prize, answer.given.waits }).toEqual({ "wing", true })
			local saved = w.record(1).profile
			t.expect({ #saved.wings, #saved.waiting, saved.spins or 0 }).toEqual({ 60, 1, 0 })
			t.expect(saved.waiting[1].mutation).toBe(answer.given.wing.mutation)
			t.expect(#w.reported("wing")).toBe(1)
			t.expect(#w.errors).toBe(0)
		end)
		t.it("gives the exchange and never a draw to who may have none", function()
			local w = serve(spins(3), { 0.999, 0.999, 0.999 })
			w.restricted = true
			t.expect({ w.ask("RecyclerSpin", "wheel") }).toEqual({ nil, "changed", true }) -- the answer of Roblox came after the window was drawn
			t.expect(w.profile.spins).toBe(3)
			local answer = w.ask("RecyclerSpin", "exchange")
			t.expect(answer.prize).toBeNil()
			t.expect(answer.given.auraPoints).toBe(20)
			t.expect(answer.given.coins > 0).toBe(true)
			t.expect(w.profile.spins).toBe(2)
			t.expect(#w.rolls).toBe(3)
			w.restricted = false
			t.expect({ w.ask("RecyclerSpin", "exchange") }).toEqual({ nil, "changed", true })
		end)
		t.it("gives ten spins a day out of Stardust, those of events on top", function()
			local w = serve(function(p)
				p.recycler.dust, p.spins = 200, 2
			end)
			local got = 0
			for _ = 1, 14 do
				got += if w.ask("RecyclerSpin", "wheel") then 1 else 0
			end
			t.expect(got).toBe(12)
			t.expect({ w.ask("RecyclerSpin", "wheel") }).toEqual({ nil, "day_over", true })
			t.expect(w.profile.recycler.dust).toBe(100)
		end)
	end)

	t.describe("Star Recycler, the machine", function()
		t.it("stands in the station once, on its place, with a prompt within reach", function()
			local w = World.build()
			t.expect(#(w.tags.Recycler or {})).toBe(1)
			t.expect(#w.warnings).toBe(0)
			local machine = w.tags.Recycler[1]
			local prompts, spec = 0, Layout.station.recycler
			for _, inst in machine:GetDescendants() do
				if inst:IsA("ProximityPrompt") then
					prompts += 1
					t.expect(inst.MaxActivationDistance < 25).toBe(true) -- within what the server allows
				elseif inst:IsA("BasePart") then
					local at, size = inst.CFrame.Position, inst.Size
					t.expect(math.sqrt((at.X - spec.pos.x) ^ 2 + (at.Z - spec.pos.z) ^ 2) <= spec.radius).toBe(true)
					t.expect(at.Y > Layout.station.deckTopY and size.Magnitude < 20).toBe(true)
				end
			end
			t.expect(prompts).toBe(1)
			local heart = machine.PrimaryPart.CFrame
			t.expect(heart.LookVector:Dot((V.new(0, heart.Position.Y, 0) - heart.Position).Unit) > 0.999).toBe(true)
		end)
	end)
end
