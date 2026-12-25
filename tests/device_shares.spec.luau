-- Energy Crystals in a Summoning Device come back to whoever leaves before the guardian is summoned: the real Boss and
-- DeviceShares with the real Data and its store.
local roblox = require("@lune/roblox")

local BossRig = require("../src/shared/BossRig")
local Catalog = require("../src/shared/Catalog")
local Fakes = require("./helpers/fakes")
local Format = require("../src/shared/Format")
local GunRules = require("../src/shared/GunRules")
local Layout = require("../src/shared/Layout")
local Rules = require("../src/shared/Rules")

local V, CF = roblox.Vector3, roblox.CFrame
local NEED = Catalog.constants.energyToSummon
local PLANETS = { "crystal", "toxic" }

local function signal()
	return { Connect = function() end }
end

local function thing(planetId, tag)
	return {
		tag = tag, Position = V.zero, Size = V.new(8, 80, 80), CFrame = CF.new(), isInstance = true, Destroying = signal(),
		IsA = function(_self, class)
			return class == "BasePart"
		end,
		GetAttribute = function(_self, name)
			return if name == "PlanetId" then planetId else nil
		end,
		FindFirstChild = function() end,
	}
end

return function(t)
	local function setup()
		local w = Fakes.new()
		local newPlayer = w.newPlayer
		function w.newPlayer(userId)
			local p = newPlayer(userId)
			p.CharacterAdded = signal()
			p.Character = { WaitForChild = function() end, FindFirstChild = function()
				return thing()
			end }
			return p
		end
		local s = { w = w, handlers = {}, states = {}, position = V.zero } -- position: where Flight says that everybody is
		local tagged = { SummonDevice = {}, Arena = {} }
		s.arenas = tagged.Arena
		for _, id in PLANETS do
			table.insert(tagged.SummonDevice, thing(id, "SummonDevice"))
			table.insert(tagged.Arena, thing(id, "Arena"))
		end
		s.sign = { Text = "", Parent = {}, IsA = function(_self, class)
			return class == "TextLabel"
		end }
		tagged.SummonDevice[1].FindFirstChild = function(_self, name)
			return if name == "Progress" then s.sign else nil
		end
		local function event(name)
			return {
				FireClient = function() end,
				FireAllClients = function(_self, state)
					if name == "BossState" then
						table.insert(s.states, state)
					end
				end,
			}
		end
		local services = {
			Siblings = {
				BossAttacks = {}, GuardianModels = {}, Fights = { planetOf = function() end },
				Flight = { position = function()
					return s.position
				end },
			},
			CollectionService = {
				GetTagged = function(_self, tag)
					return tagged[tag] or {}
				end,
				HasTag = function(_self, one, tag)
					return one.tag == tag
				end,
				GetInstanceAddedSignal = signal,
			},
			ReplicatedStorage = { Shared = { BossRig = BossRig, Catalog = Catalog, Format = Format, GunRules = GunRules, Layout = Layout, Rules = Rules } },
			RunService = { Heartbeat = { Connect = function(_self, f)
				s.beat = f
			end }, IsStudio = function()
				return false
			end },
			Remotes = { event = event, fast = event, on = function() end, handle = function(name, f)
				s.handlers[name] = f
			end },
		}
		local globals = {
			Vector3 = V, CFrame = CF, Random = { new = function() end },
			workspace = { GetServerTimeNow = w.time },
			typeof = function(v)
				return if type(v) == "table" and v.isInstance then "Instance" else typeof(v)
			end,
		}
		services.Siblings.DeviceShares = w.load("src/server/DeviceShares.luau", services, globals)
		s.Boss = w.load("src/server/Boss.luau", services, globals, { "planets" })
		s.planets = s.Boss.inside.planets
		w.Data.start()
		s.Boss.start()
		-- joins with so many crystals of each planet
		function s.join(userId, energy)
			local profile = w.Profile.new()
			profile.energy = energy
			w.seed(userId, w.Profile.toSave(profile))
			local p = w.join(userId)
			w.settle()
			return p
		end
		function s.put(p, planetId)
			w.advance(0.25) -- past the limiter
			return s.handlers.Deposit(p, tagged.SummonDevice[table.find(PLANETS, planetId or "crystal")])
		end
		function s.saved(userId, planetId)
			return w.record(userId).profile.energy[planetId or "crystal"] or 0
		end
		function s.clean()
			t.expect(table.concat(w.errors, "; ") .. table.concat(w.warnings, "; ")).toBe("")
		end
		return s
	end

	t.describe("The guardians' service", function()
		t.it("answers each player five times a second at most", function()
			local s = setup()
			local p, other = s.join(1, { crystal = 1 }), s.join(2, {})
			for name, first in { Deposit = "bad_request", GetBossStates = false } do
				local result, reason = s.handlers[name](p)
				t.expect({ result ~= nil, reason or false }).toEqual({ not first, first } :: any)
				t.expect({ s.handlers[name](p) }).toEqual({ nil, "cooldown" } :: any)
				t.expect(select(2, s.handlers[name](other)) == "cooldown").toBe(false)
			end
			s.w.advance(0.25)
			t.expect(#s.handlers.GetBossStates(p)).toBe(#PLANETS)
		end)
		t.it("tells once of a guardian whose step keeps failing, and goes on with the others", function()
			local s = setup()
			local steps = 0
			local function guest(name, step)
				s.Boss.addGuest({ planetId = name, bossId = "rift_leviathan", state = "idle", pos = V.zero, health = 1, maxHealth = 1, hurtPlayers = {}, guest = { step = step } })
			end
			guest("broken", function()
				error("no floor")
			end)
			guest("sound", function()
				steps += 1
			end)
			for _ = 1, 50 do
				s.beat(1 / 60)
			end
			t.expect(steps).toBe(50)
			t.expect(#s.w.warnings).toBe(1)
			t.expect(string.find(s.w.warnings[1], "broken.*no floor") ~= nil).toBe(true)
		end)
		t.it("forgets who was told of a full storage when they leave", function()
			local s = setup()
			local p, other = s.join(1, {}), s.join(2, {})
			for _, one in s.planets do
				one.warned[p], one.warned[other] = true, true
			end
			s.w.leave(p)
			s.w.settle()
			for _, one in s.planets do
				t.expect({ one.warned[p] == nil, one.warned[other] }).toEqual({ true, true })
			end
		end)
	end)

	t.describe("Crystals in a Summoning Device", function()
		t.it("come back before the last save, and the others see the new number", function()
			local s = setup()
			local p, other = s.join(1, { crystal = 5 }), s.join(2, { crystal = 2 })
			s.put(p)
			s.put(other)
			t.expect({ s.planets.crystal.progress, s.w.Data.get(p).energy.crystal }).toEqual({ 7, 0 })
			local told = #s.states
			s.w.leave(p)
			s.w.settle()
			t.expect(s.saved(1)).toBe(5)
			t.expect(s.w.record(1).lockedBy).toBeNil()
			t.expect(s.planets.crystal.progress).toBe(2)
			t.expect(#s.states).toBe(told + 1)
			t.expect({ s.states[#s.states].planetId, s.states[#s.states].state, s.states[#s.states].progress }).toEqual({ "crystal", "idle", 2 })
			s.clean()
		end)

		t.it("come back to everybody when the server closes, from several devices, each their own", function()
			local s = setup()
			local p, other = s.join(1, { crystal = 4, toxic = 6 }), s.join(2, { crystal = 3, toxic = 1 })
			for _, id in PLANETS do
				s.put(p, id)
				s.put(other, id)
			end
			s.w.close()
			s.w.advance(3)
			t.expect({ s.saved(1), s.saved(1, "toxic"), s.saved(2), s.saved(2, "toxic") }).toEqual({ 4, 6, 3, 1 })
			t.expect({ s.planets.crystal.progress, s.planets.toxic.progress }).toEqual({ 0, 0 })
			s.w.leave(p) -- PlayerRemoving comes after it, and gives nothing again
			s.w.advance(3)
			t.expect(s.saved(1)).toBe(4)
			s.clean()
		end)

		-- a guest of Boss (the Rift Leviathan) has no device, but is among the guardians
		t.it("come back while a guest is there, whatever it does, also when another server has the profile", function()
			for _, state in { "idle", "active" } do
				local s = setup()
				s.Boss.addGuest({ planetId = "star_arena", bossId = "rift_leviathan", state = state, pos = V.zero, health = 1, maxHealth = 1, hurtPlayers = {}, guest = { step = function() end } })
				local p, other = s.join(1, { crystal = 4, toxic = 6 }), s.join(2, { crystal = 3 })
				for _, id in PLANETS do
					s.put(p, id)
				end
				s.put(other)
				s.w.leave(p)
				s.w.settle()
				t.expect({ s.saved(1), s.saved(1, "toxic") }).toEqual({ 4, 6 })
				t.expect({ s.planets.crystal.progress, s.planets.toxic.progress }).toEqual({ 3, 0 })
				s.w.record(2).lockedBy = "job-B"
				s.w.spawn(s.w.Data.saveNow, other) -- refused, and the player is kicked
				s.w.advance(3)
				t.expect(s.planets.crystal.progress).toBe(3) -- they stay in the device
				for _, one in s.planets do
					t.expect(next(one.shares)).toBeNil()
				end
				t.expect(string.find(table.concat(s.w.errors, "; ") .. table.concat(s.w.warnings, "; "), "attempt to")).toBeNil()
			end
		end)

		t.it("are taken only from somebody near it", function()
			local s = setup()
			local p = s.join(1, { crystal = 4 })
			for _, position in { V.new(21, 0, 0), V.new(0, 0, -500), V.new(0 / 0, 0, 0), false } do
				s.position = position or nil
				t.expect({ s.put(p) }).toEqual({ nil, "too_far" } :: any)
			end
			t.expect({ s.w.Data.get(p).energy.crystal, s.planets.crystal.progress }).toEqual({ 4, 0 })
			s.position = V.new(19, 0, 0)
			t.expect(s.put(p)).toEqual({ deposited = 4, progress = 4 })
			s.clean()
		end)

		t.it("are taken only while the guardian sleeps", function()
			for _, state in { "warning", "active", "cooldown" } do
				local s = setup()
				local p = s.join(1, { crystal = 4 })
				s.planets.crystal.state = state
				t.expect({ s.put(p) }).toEqual({ nil, "busy" } :: any)
				t.expect({ s.w.Data.get(p).energy.crystal, s.planets.crystal.progress }).toEqual({ 4, 0 })
				s.clean()
			end
		end)

		t.it("add up over several times, and a surplus is never taken", function()
			local s = setup()
			local p, other = s.join(1, { crystal = 3 }), s.join(2, { crystal = NEED + 5 })
			s.put(p)
			s.w.Data.get(p).energy.crystal = 2
			s.put(p)
			t.expect(s.planets.crystal.progress).toBe(5)
			t.expect(s.put(other)).toEqual({ deposited = NEED - 5, progress = NEED })
			t.expect(s.w.Data.get(other).energy.crystal).toBe(10)
			s.w.leave(other)
			s.w.settle()
			t.expect(s.saved(2)).toBe(10)

			s = setup()
			p = s.join(1, { crystal = 3 })
			s.put(p)
			s.w.Data.get(p).energy.crystal = 2
			s.put(p)
			s.w.leave(p)
			s.w.settle()
			t.expect(s.saved(1)).toBe(5)
			s.clean()
		end)

		for _, how in { "leaves", "server closes" } do
			for _, state in { "warning", "active", "cooldown", "idle" } do
				t.it(`never come back once the guardian is summoned: {how}, {state}`, function()
					local s = setup()
					local p, other = s.join(1, { crystal = 4 }), s.join(2, { crystal = 6 })
					s.put(p)
					s.put(other)
					local device = s.planets.crystal
					t.expect(device.state).toBe("warning")
					device.state = state
					if state ~= "warning" then -- the guardian has stood there
						device.shares = {}
					end
					if state == "cooldown" or state == "idle" then -- the fight is lost or won, and over
						device.progress = 0
					end
					if how == "leaves" then
						s.w.leave(p)
						s.w.leave(other)
					else
						s.w.close()
					end
					s.w.advance(3)
					t.expect({ s.saved(1), s.saved(2) }).toEqual({ 0, 0 })
					s.clean()
				end)
			end
		end

		t.it("are gone too when the guardian awakens before the device is full", function()
			local s = setup()
			local p = s.join(1, { crystal = 4 })
			s.put(p)
			s.Boss.awaken("crystal")
			s.w.leave(p)
			s.w.settle()
			t.expect({ s.saved(1), s.planets.crystal.state }).toEqual({ 0, "warning" })
			s.clean()
		end)

		t.it("are either back or spent when somebody leaves in the very moment of the last crystal", function()
			for _, first in { "leave", "summon" } do
				local s = setup()
				local p, other = s.join(1, { crystal = 4 }), s.join(2, { crystal = 6 })
				s.put(p)
				if first == "leave" then
					s.w.leave(p)
					s.put(other)
				else
					s.put(other)
					s.w.leave(p)
				end
				s.w.settle()
				local device = s.planets.crystal
				t.expect({ first, device.state, device.progress, s.saved(1) }).toEqual(if first == "leave" then { first, "idle", 6, 4 } else { first, "warning", 10, 0 })
				s.clean()
			end
		end)

		t.it("are either back or spent also when the leaving falls into the putting in itself", function()
			local s = setup()
			local p, other = s.join(1, { crystal = 4 }), s.join(2, { crystal = 6 })
			s.put(p)
			local once = false
			s.w.Data.onChanged(function() -- the only foreign code between the crystals and the summoning
				if not once then
					once = true
					s.w.leave(other)
				end
			end)
			s.put(other)
			s.w.settle()
			local device = s.planets.crystal
			t.expect({ device.state, device.progress, s.saved(2) }).toEqual({ "idle", 4, 6 })
			s.clean()
		end)

		t.it("are not counted as mined when they come back or are put in again", function()
			local s = setup()
			local p = s.join(1, { crystal = 5 })
			for _ = 1, 3 do
				s.put(p)
				s.w.leave(p)
				s.w.settle()
				p = s.w.join(1)
				s.w.settle()
				t.expect(s.w.Data.get(p).energy.crystal).toBe(5)
			end
			t.expect(#s.w.progress).toBe(0)
			s.clean()
		end)

		t.it("come back also to one who joins this server again before they have left it", function()
			local s = setup()
			local p = s.join(1, { crystal = 5 })
			s.put(p)
			local again = s.w.join(1)
			s.w.advance(1)
			t.expect(s.w.Data.get(again).energy.crystal).toBe(5)
			t.expect(s.planets.crystal.progress).toBe(0)
		end)

		t.it("stay in the device when the profile belongs to another server by now", function()
			local s = setup()
			local p = s.join(1, { crystal = 5 })
			s.put(p)
			s.w.record(1).lockedBy = "job-B"
			s.w.spawn(s.w.Data.saveNow, p) -- refused: the session is over, and the player is kicked
			s.w.advance(3)
			t.expect(#p.kicks).toBe(1)
			t.expect(p.Parent).toBeNil()
			t.expect(s.planets.crystal.progress).toBe(5)
			t.expect(next(s.planets.crystal.shares)).toBeNil()
			t.expect(s.w.record(1).lockedBy).toBe("job-B")
			t.expect(s.saved(1)).toBe(5) -- as the other server has it
		end)

		t.it("are not touched by somebody whose profile never came", function()
			local s = setup()
			local p = s.join(1, { crystal = 5 })
			s.put(p)
			s.w.store.failKeys.p_2 = true
			local other = s.w.join(2)
			t.expect(select(2, s.put(other))).toBe("bad_request")
			s.w.advance(30)
			t.expect(#other.kicks).toBe(1)
			t.expect(s.planets.crystal.progress).toBe(5)
		end)

		t.it("go with an ascension, out of the device too, and do not come back", function()
			local s = setup()
			local p, other = s.join(1, { crystal = 5, toxic = 2 }), s.join(2, { crystal = 1 })
			s.put(p)
			s.put(p, "toxic")
			s.put(other)
			local told = #s.states
			s.w.Data.get(p).energy = {}
			s.w.Progress.record(p, "ascend", 1, { ascension = 1 })
			t.expect({ s.planets.crystal.progress, s.planets.toxic.progress }).toEqual({ 1, 0 })
			t.expect(#s.states).toBe(told + 2)
			t.expect(s.w.Data.get(p).energy).toEqual({})
			s.w.Data.get(p).energy.crystal = 2 -- of the next round
			s.put(p)
			s.w.leave(p)
			s.w.leave(other)
			s.w.settle()
			t.expect({ s.saved(1), s.saved(1, "toxic"), s.saved(2) }).toEqual({ 2, 0, 1 })
			t.expect(s.planets.crystal.progress).toBe(0)
			s.clean()
		end)

		t.it("are spent although somebody ascends during the warning", function()
			local s = setup()
			local p, other = s.join(1, { crystal = 4 }), s.join(2, { crystal = 6 })
			s.put(p)
			s.put(other)
			s.w.Progress.record(p, "ascend", 1, { ascension = 1 })
			t.expect({ s.planets.crystal.state, s.planets.crystal.progress }).toEqual({ "warning", NEED })
			s.clean()
		end)

		t.it("come back when the guardian cannot come, which is tried once", function()
			for _, missing in { "arena", "model" } do -- there are no models in this spec
				local s = setup()
				local p, other, gone = s.join(1, { crystal = 4 }), s.join(2, { crystal = 5 }), s.join(3, { crystal = 1 })
				s.put(p)
				s.put(gone)
				s.put(other)
				s.w.leave(gone)
				local device = s.planets.crystal
				t.expect(device.state).toBe("warning")
				if missing == "arena" then
					table.clear(s.arenas)
				end
				s.w.advance(6)
				for _ = 1, 50 do
					s.beat(0.1)
				end
				t.expect({ device.state, device.progress, next(device.shares) }).toEqual({ "idle", 0, nil })
				t.expect({ s.w.Data.get(p).energy.crystal, s.w.Data.get(other).energy.crystal }).toEqual({ 4, 5 })
				t.expect(#s.w.warnings).toBe(1)
				t.expect(#s.w.progress).toBe(0)
				t.expect(s.put(p)).toEqual({ deposited = 4, progress = 4 })
			end
		end)

		t.it("are nobody's any more when the device is emptied", function()
			local s = setup()
			local p = s.join(1, {})
			local device = s.planets.crystal
			device.state, device.cooldownEnd, device.shares[p] = "cooldown", 0, 4
			s.beat(0.1)
			t.expect({ device.state, next(device.shares) }).toEqual({ "idle", nil })
		end)

		t.it("never come out of a device that is not idle", function()
			for _, state in { "warning", "active", "cooldown" } do
				local s = setup()
				local p = s.join(1, { crystal = 4 })
				s.put(p)
				s.planets.crystal.state = state
				s.w.leave(p)
				s.w.settle()
				t.expect({ s.saved(1), s.planets.crystal.progress }).toEqual({ 0, 4 })
				s.clean()
			end
		end)

		t.it("stand on the device's sign as they are", function()
			local s = setup()
			local p, other = s.join(1, { crystal = 4 }), s.join(2, { crystal = 3 })
			s.put(p)
			s.put(other)
			t.expect(s.sign.Text).toBe("7/10 Energy Crystals")
			s.w.leave(p)
			s.w.settle()
			t.expect(s.sign.Text).toBe("3/10 Energy Crystals")
			s.w.Progress.record(other, "ascend", 1, { ascension = 1 })
			t.expect(s.sign.Text).toBe("0/10 Energy Crystals")
		end)
	end)
end
