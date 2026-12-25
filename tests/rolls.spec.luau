-- The server's side of the dodge roll: who may roll, the store, the safe moment and the one check of it
-- where a guardian hurts somebody.
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local roblox = require("@lune/roblox")

local Fakes = require("./helpers/fakes")
local Rig = require("./helpers/rig")
local GunRules = require("../src/shared/GunRules")

local V, CF = roblox.Vector3, roblox.CFrame
local NAN, INF = 0 / 0, math.huge
local AHEAD = V.new(0, 0, -1)
local SERVER_TIME = 5000 -- what the server's shared clock is ahead of os.clock

local function setup()
	local w = Fakes.new()
	local s = { w = w, floor = 0, fights = {} }
	local handlers = {}
	local workspace = {
		GetServerTimeNow = function()
			return w.now + SERVER_TIME
		end,
		Raycast = function(_, origin, down, params)
			assert(params.RespectCanCollide and #params.FilterDescendantsInstances == 1, "looks for real ground only")
			return if s.floor and origin.Y + down.Y <= s.floor then {} else nil
		end,
	}
	local players = { PlayerAdded = Rig.signal(), PlayerRemoving = Rig.signal(), GetPlayers = function()
		return {}
	end }
	local siblings = { Fights = { planetOf = function(player)
		return s.fights[player]
	end } }
	s.Rolls = w.load("src/server/Rolls.luau", {
		Siblings = siblings,
		Players = players,
		ReplicatedStorage = { Shared = { GunRules = GunRules } },
		Remotes = { on = function(name, f)
			handlers[name] = f
		end },
	}, {
		Vector3 = V,
		Enum = roblox.Enum,
		workspace = workspace,
		RaycastParams = { new = function()
			return {}
		end },
	})
	s.Rolls.start()
	local world = Rig.instance("Workspace")

	-- A new life for the player, standing on the floor.
	function s.spawn(player)
		local character = Rig.character("Motor6D", world)
		local root = character:FindFirstChild("HumanoidRootPart")
		root.Size, root.Position = V.new(2, 2, 1), V.new(0, 3, 0)
		character:FindFirstChildOfClass("Humanoid").HipHeight = 2
		player.Character = character
		player.CharacterAdded.Fire(character)
		return character
	end
	-- As Fights does it.
	function s.fight(player, planetId)
		s.fights[player] = planetId
		player.Character:SetAttribute("Fighting", planetId)
	end
	function s.join(id)
		local player = w.newPlayer(id)
		player.CharacterAdded = Rig.signal()
		players.PlayerAdded.Fire(player)
		s.spawn(player)
		return player
	end
	function s.roll(player, direction)
		handlers.Roll(player, direction or AHEAD)
	end
	s.send, s.leave = handlers.Roll, players.PlayerRemoving.Fire
	function s.show(player, name)
		return player.Character:GetAttribute(name)
	end
	s.player = s.join(1)
	w.advance(10)
	return s
end

-- One who is in a fight.
local function fighting()
	local s = setup()
	s.fight(s.player, "crystal")
	return s
end

return function(t)
	t.describe("Rolls store", function()
		t.it("is full at the start of a fight and gone after it", function()
			local s = setup()
			t.expect(s.show(s.player, "RollCharges")).toBeNil()
			s.fight(s.player, "crystal")
			t.expect(s.show(s.player, "RollCharges")).toBe(2)
			s.roll(s.player)
			t.expect(s.show(s.player, "RollCharges")).toBe(1)
			s.fight(s.player, nil)
			for _, name in { "RollCharges", "RollAt", "RollDirection" } do
				t.expect(s.show(s.player, name)).toBeNil()
			end
			s.w.advance(0.2)
			t.expect(s.Rolls.isSafe(s.player)).toBe(false)
			s.fight(s.player, "volcanic") -- another guardian
			t.expect(s.show(s.player, "RollCharges")).toBe(2)
			s.w.advance(20) -- what was waiting for the first fight's rolls changes nothing
			t.expect(s.show(s.player, "RollCharges")).toBe(2)
		end)

		t.it("shows each roll as it comes back", function()
			local s = fighting()
			s.roll(s.player)
			s.w.advance(1)
			s.roll(s.player)
			t.expect(s.show(s.player, "RollCharges")).toBe(0)
			s.w.advance(2.9)
			t.expect(s.show(s.player, "RollCharges")).toBe(0)
			s.w.advance(0.2)
			t.expect(s.show(s.player, "RollCharges")).toBe(1)
			s.w.advance(3.8)
			t.expect(s.show(s.player, "RollCharges")).toBe(1)
			s.w.advance(0.2)
			t.expect(s.show(s.player, "RollCharges")).toBe(2)
			t.expect(#s.w.errors).toBe(0)
		end)

		t.it("gives a roll 4 s, however often a client asks", function()
			local s = fighting()
			local rolls, at = 0, nil
			for _ = 1, 60 * 30 do
				s.roll(s.player)
				if s.show(s.player, "RollAt") ~= at then
					rolls, at = rolls + 1, s.show(s.player, "RollAt")
				end
				s.w.advance(1 / 60)
			end
			t.expect(rolls).toBe(2 + 7)
		end)
	end)

	t.describe("Rolls across the border of the zone", function()
		t.it("keep the store, the last roll and the times they come back", function()
			local s = fighting()
			s.roll(s.player)
			s.w.advance(0.1)
			s.fight(s.player, nil)
			s.fight(s.player, "crystal")
			t.expect(s.show(s.player, "RollCharges")).toBe(1)
			t.expect(s.show(s.player, "RollAt")).toBeNil()
			t.expect(s.Rolls.isRolling(s.player)).toBe(true) -- still no shooting
			s.roll(s.player)
			t.expect(s.show(s.player, "RollAt")).toBeNil() -- and no roll before the last one is over
			s.w.advance(0.6)
			s.roll(s.player)
			t.expect(s.show(s.player, "RollCharges")).toBe(0)
			s.fight(s.player, nil)
			s.w.advance(3.4) -- 4.1 s after the first
			t.expect(s.show(s.player, "RollCharges")).toBeNil()
			s.fight(s.player, "crystal")
			t.expect(s.show(s.player, "RollCharges")).toBe(1)
			s.w.advance(4)
			t.expect(s.show(s.player, "RollCharges")).toBe(2)
			t.expect(#s.w.errors).toBe(0)
		end)

		t.it("are not more for walking to and fro", function()
			local s = fighting()
			local rolls, safe = 0, 0
			for i = 1, 60 * 20 do
				if i % 45 == 0 then
					s.fight(s.player, nil)
					s.fight(s.player, "crystal")
				end
				local before = s.show(s.player, "RollAt")
				s.roll(s.player)
				rolls += if s.show(s.player, "RollAt") ~= before then 1 else 0
				s.w.advance(1 / 60)
				safe += if s.Rolls.isSafe(s.player) then 1 / 60 else 0
			end
			t.expect(rolls).toBe(2 + 5) -- the last one early by the tolerance
			t.expect(safe < rolls * 0.37).toBe(true)
		end)

		t.it("are full again at the guardian's next awakening, and forgotten with the player", function()
			local s = fighting()
			s.roll(s.player)
			s.fight(s.player, nil)
			s.w.advance(180)
			s.fight(s.player, "crystal")
			t.expect(s.show(s.player, "RollCharges")).toBe(2)
			s.roll(s.player)
			s.leave(s.player)
			s.player.Character:SetAttribute("Fighting", nil)
			s.fight(s.player, "crystal") -- as if new
			t.expect(s.show(s.player, "RollCharges")).toBe(2)
		end)
	end)

	t.describe("Rolls over an uneven connection", function()
		-- A client that rolls the moment its own store allows it; request i needs delays[i] seconds.
		local function play(seconds, delays)
			local s = fighting()
			local fullAt, last, sent, came, safe = 0, nil, 0, 0, 0
			local mail = {}
			while s.w.now < 10 + seconds do
				local ok
				ok, fullAt, last = GunRules.mayRoll(fullAt, last, s.w.now, 0)
				if ok then
					table.insert(mail, s.w.now + delays[sent % #delays + 1])
					sent += 1
				end
				if mail[1] and s.w.now >= mail[1] then
					table.remove(mail, 1)
					local before = s.show(s.player, "RollAt")
					s.roll(s.player)
					came += if s.show(s.player, "RollAt") ~= before then 1 else 0
				end
				s.w.advance(1 / 120)
				safe += if s.Rolls.isSafe(s.player) then 1 / 120 else 0
			end
			return sent - #mail, came, safe
		end

		t.it("are never refused to a client that keeps to its store", function()
			for _, delays in { { 0.2, 0.05 }, { 0.2, 0.05, 0.05, 0.05, 0.05 }, { 0.25, 0, 0.1 }, { 0, 0.25 } } do
				local sent, came, safe = play(30, delays)
				t.expect(sent >= 8).toBe(true)
				t.expect(came).toBe(sent)
				t.expect(safe).toBeCloseTo(came * 0.35, came * 0.02 + 0.35) -- each with its safe time
			end
		end)

		t.it("protect the late second roll too", function()
			local s = fighting()
			s.w.advance(0.2) -- pressed 0.2 s ago
			s.roll(s.player)
			s.w.advance(0.45) -- the next press was 0.6 s after the first and needed 0.05 s
			s.roll(s.player)
			t.expect(s.show(s.player, "RollCharges")).toBe(0)
			s.w.advance(0.15 + 0.06)
			t.expect(s.Rolls.isSafe(s.player)).toBe(true)
		end)
	end)

	t.describe("Rolls safe moment", function()
		t.it("is 0.05 to 0.40 s after the request arrived", function()
			local s = fighting()
			t.expect(s.Rolls.isSafe(s.player)).toBe(false)
			s.roll(s.player)
			t.expect(s.show(s.player, "RollAt")).toBeCloseTo(s.w.now + SERVER_TIME, 1e-6)
			t.expect(s.show(s.player, "RollDirection")).toBe(AHEAD)
			t.expect(s.Rolls.isSafe(s.player)).toBe(false)
			s.w.advance(0.06)
			t.expect(s.Rolls.isSafe(s.player)).toBe(true)
			s.w.advance(0.33)
			t.expect(s.Rolls.isSafe(s.player)).toBe(true)
			s.w.advance(0.02)
			t.expect(s.Rolls.isSafe(s.player)).toBe(false)
			t.expect(s.Rolls.isRolling(s.player)).toBe(true) -- no shooting yet
			s.w.advance(0.15) -- 0.56
			t.expect(s.Rolls.isRolling(s.player)).toBe(true)
			t.expect(s.Rolls.isRolling(s.player, 0.05)).toBe(false)
			s.w.advance(0.05)
			t.expect(s.Rolls.isRolling(s.player)).toBe(false)
		end)

		t.it("does not get longer by asking again and again", function()
			local s = fighting()
			local longest, run, total = 0, 0, 0
			for _ = 1, 240 * 3 do
				s.roll(s.player)
				s.w.advance(1 / 240)
				run = if s.Rolls.isSafe(s.player) then run + 1 / 240 else 0
				total += if run > 0 then 1 / 240 else 0
				longest = math.max(longest, run)
			end
			t.expect(longest < 0.36).toBe(true)
			t.expect(total < 0.71).toBe(true) -- the two rolls of the store
		end)

		t.it("ends with the character", function()
			local s = fighting()
			s.roll(s.player)
			s.w.advance(0.1)
			t.expect(s.Rolls.isSafe(s.player)).toBe(true)
			s.fights[s.player] = nil
			s.spawn(s.player)
			t.expect(s.Rolls.isSafe(s.player)).toBe(false)
			s.roll(s.player)
			t.expect(s.show(s.player, "RollAt")).toBeNil()
			s.fight(s.player, "crystal")
			t.expect(s.show(s.player, "RollCharges")).toBe(1) -- a new body, the same store
		end)

		t.it("keeps players apart", function()
			local s = fighting()
			local other = s.join(2)
			s.fight(other, "crystal")
			s.roll(s.player)
			s.w.advance(0.1)
			t.expect(s.Rolls.isSafe(other)).toBe(false)
			t.expect(s.show(other, "RollCharges")).toBe(2)
			s.leave(s.player)
			t.expect(s.Rolls.isSafe(s.player)).toBe(false)
			s.w.advance(10)
			t.expect(#s.w.errors).toBe(0)
		end)
	end)

	t.describe("Rolls refuses", function()
		local function refused(s, direction)
			s.roll(s.player, direction)
			t.expect(s.show(s.player, "RollAt")).toBeNil()
			s.w.advance(0.1)
			t.expect(s.Rolls.isSafe(s.player)).toBe(false)
		end

		t.it("outside a fight", function()
			refused(setup())
			local s = fighting()
			s.fights[s.player] = nil -- the server's word counts, not the attribute
			refused(s)
		end)

		t.it("a direction that is none, not flat or not a number", function()
			local s = fighting()
			for _, bad in { "north", 5, {}, V.zero, V.new(0, 1, 0), V.new(0.8, 0.6, 0), V.new(NAN, 0, 0), V.new(0, NAN, 1), V.new(INF, 0, 0), V.new(1e30, 0, 0) } do
				refused(s, bad)
			end
			s.send(s.player)
			t.expect(s.show(s.player, "RollCharges")).toBe(2)
		end)

		t.it("the dead, the meditating and those up in the air", function()
			local s = fighting()
			local humanoid = s.player.Character:FindFirstChildOfClass("Humanoid")
			humanoid.Health = 0
			refused(s)
			humanoid.Health = 100
			s.player.Character:SetAttribute("Meditating", true)
			refused(s)
			s.player.Character:SetAttribute("Meditating", nil)
			s.floor = -10 -- the top of a jump
			refused(s)
			s.floor = nil
			refused(s)
			t.expect(s.show(s.player, "RollCharges")).toBe(2) -- none of it cost a roll
			s.floor = -4 -- landing: the client is down already
			s.roll(s.player)
			t.expect(s.show(s.player, "RollCharges")).toBe(1)
		end)
	end)

	t.describe("Rolls.dodge", function()
		t.it("saves in the safe moment only and reports once a roll", function()
			local s = fighting()
			t.expect(s.Rolls.dodge(s.player)).toBe(false)
			for roll = 1, 2 do
				s.roll(s.player)
				s.w.advance(0.1)
				t.expect(s.Rolls.dodge(s.player)).toBe(true)
				t.expect(s.Rolls.dodge(s.player)).toBe(true) -- a second attack in the same roll
				t.expect(s.w.reported("dodge")).toEqual(if roll == 1
					then { { player = s.player, kind = "dodge", amount = 1 } }
					else { { player = s.player, kind = "dodge", amount = 1 }, { player = s.player, kind = "dodge", amount = 1 } })
				s.w.advance(10)
				t.expect(s.Rolls.dodge(s.player)).toBe(false)
			end
		end)
	end)

	t.describe("Boss.hurt", function()
		t.it("does nothing to somebody in the safe moment", function()
			local chunk = assert(string.match(fs.readFile("src/server/Boss.luau"), "\n(local function hurt.-\nend)\n"))
			local safe, health = false, 100
			local hurt = luau.load(luau.compile(chunk .. "\nreturn hurt"), {
				environment = {
					script = { Parent = { Rolls = { dodge = function()
						return safe
					end } } },
					require = function(m)
						return m
					end,
				},
			})()
			local p = { hurtPlayers = {} }
			local entry = { player = { UserId = 7 }, humanoid = { Health = 100, TakeDamage = function(_, amount)
				health -= amount
			end } }
			safe = true
			hurt(p, entry, 30)
			t.expect(health).toBe(100)
			t.expect(p.hurtPlayers[7]).toBeNil()
			safe = false
			hurt(p, entry, 30)
			t.expect(health).toBe(70)
			t.expect(p.hurtPlayers[7]).toBe(true)
		end)
	end)
end
