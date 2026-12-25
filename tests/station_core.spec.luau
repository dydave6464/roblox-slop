-- The Core of the station as a whole: the service with the real Arena and Flight, and the column as it is built.
local roblox = require("@lune/roblox")

local CoreRules = require("../src/shared/CoreRules")
local Gather = require("../src/shared/Gather")
local GatherPaid = require("../src/shared/GatherPaid")
local Layout = require("../src/shared/Layout")
local Profile = require("../src/shared/Profile")
local Space = require("./helpers/space")
local World = require("./helpers/world")

local V, CF = roblox.Vector3, roblox.CFrame
local SPOT = Layout.station.core
local BESIDE = V.new(SPOT.pos.x + 9, SPOT.pos.y + 3, SPOT.pos.z)
local LOTS = 1e6

-- count players stand at the Core; before: seconds until a leviathan starts
local function setup(count, before)
	local s = Space.new()
	local w = s.w
	w.Data.saveNow = function()
		return true
	end
	local shared = s.services.ReplicatedStorage.Shared
	shared.Gather, shared.GatherPaid, shared.CoreRules = Gather, GatherPaid, CoreRules
	s.siblings.Fights = { planetOf = function() end }
	s.siblings.Boss = { fights = function()
		return {}
	end }
	s.siblings.Places = { isCarrying = function()
		return false
	end }
	s.siblings.Meditation = { stop = function() end }
	local more = {
		workspace = { GetAttribute = function() end },
		RaycastParams = { new = function()
			return {}
		end },
		OverlapParams = { new = function()
			return {}
		end },
		Enum = roblox.Enum,
	}
	s.siblings.Arena = s.load("Arena", more)
	s.Core = s.load("StationCore", more)
	s.events = {}
	for _, kind in Gather.order do
		s.siblings.Arena.on(kind, { start = function(event)
			table.insert(s.events, event)
		end })
	end
	s.event = Gather.next(w.time(), "leviathan")
	w.advance(s.event.startsAt - w.time() - (before or 3000))
	s.start()
	s.siblings.Arena.start()
	w.spawn(s.Core.start)
	local newPlayer = w.newPlayer
	w.newPlayer = function(id)
		local p, attributes = newPlayer(id), {}
		p.DisplayName = "Player " .. id
		p.GetAttribute = function(_, name)
			return attributes[name]
		end
		p.SetAttribute = function(_, name, value)
			attributes[name] = value
		end
		return p
	end
	s.players = {}
	for i = 1, count do
		s.players[i] = s.join(BESIDE)
	end
	function s.give(i, minerals, only)
		local p = s.players[i]
		if minerals then
			s.profiles[p].minerals = minerals
		end
		w.advance(0.3)
		return s.handlers.CoreGive(p, only)
	end
	-- what a client knows
	function s.state(i)
		local list = s.told(s.players[i], "CoreState")
		return list[#list]
	end
	function s.said(text)
		local n = 0
		for _, one in s.toAll do
			n += if one.name == "Notify" and string.find(one.args[1], text, 1, true) then 1 else 0
		end
		return n
	end
	return s
end

return function(t)
	local function clean(s)
		t.expect(table.concat(s.w.errors, "; ")).toBe("")
		t.expect(table.concat(s.w.warnings, "; ")).toBe("")
	end

	t.describe("StationCore", function()
		t.it("takes minerals, pays, tells everybody, and each what is theirs", function()
			local s = setup(2)
			local given = s.give(1, { quartz = 20, glowing_crystal = 1 })
			t.expect(given).toEqual({ count = 20, coins = 1000 })
			local profile = s.profiles[s.players[1]]
			t.expect(profile.coins).toBe(1000)
			t.expect(profile.minerals).toEqual({ glowing_crystal = 1 })
			local a, b = s.state(1), s.state(2)
			t.expect(a.filled > 0).toBe(true)
			t.expect(a.filled).toBe(b.filled)
			t.expect(a.players).toBe(2)
			t.expect(a.mine).toBe(a.filled)
			t.expect(b.mine).toBe(0)
			t.expect(b.best[1].name).toBe("Player 1")
			t.expect(s.handlers.GetCoreState(s.players[2])).toEqual(b)
			local before = #s.fired
			s.w.advance(20)
			t.expect(#s.fired).toBe(before) -- nothing new, nothing sent
			t.expect(#s.w.progress).toBe(0) -- neither mined nor sold, for any quest
			clean(s)
		end)

		t.it("refuses from afar, when defeated, for nonsense and too often, and takes nothing", function()
			local s = setup(1)
			local p = s.players[1]
			local function refused(why, only)
				local minerals = { quartz = 20, glowing_crystal = 3 }
				t.expect({ s.give(1, minerals, only) }).toEqual({ nil, why })
				t.expect(minerals).toEqual({ quartz = 20, glowing_crystal = 3 })
				t.expect(s.profiles[p].coins).toBe(0)
			end
			for _, only in { "glowing_crystal", "gold", 5, {}, true, "" } do
				refused("nothing", only)
			end
			s.Flight.teleport(p, CF.new(0, 504, 0))
			refused("too_far")
			s.Flight.teleport(p, CF.new(BESIDE))
			s.give(1, { quartz = 1 })
			s.profiles[p].minerals = { quartz = 5 }
			t.expect({ s.handlers.CoreGive(p) }).toEqual({ nil, "cooldown" })
			s.profiles[p].coins = 0
			s.defeat(p)
			refused("too_far")
			local profile = s.profiles[p]
			s.profiles[p] = nil
			t.expect({ s.give(1) }).toEqual({ nil, "no_profile" })
			s.profiles[p] = profile
			clean(s)
		end)

		t.it("calls the Star Heart when it is full, and is empty again", function()
			local s = setup(1)
			s.give(1, { quartz = LOTS })
			local taken = LOTS - s.profiles[s.players[1]].minerals.quartz
			t.expect(taken < 1000).toBe(true) -- only what it needs
			t.expect(s.said("Player 1 filled the Core! The Star Heart is coming.")).toBe(1)
			t.expect(s.state(1).filled).toBe(0)
			t.expect(s.state(1).best[1].name).toBe("Player 1")
			t.expect(#s.events).toBe(0) -- the way in is open for 3 minutes first
			s.w.advance(181)
			t.expect(#s.events).toBe(1)
			t.expect(s.events[1].kind).toBe("star_heart")
			t.expect(s.siblings.Arena.current().id).toBe(s.events[1].id)
			clean(s)
		end)

		t.it("serves two at the last moment: the second keeps what is not needed", function()
			local s = setup(3)
			s.give(3, { quartz = 1 })
			s.give(1, { quartz = LOTS })
			t.expect({ s.give(1) }).toEqual({ nil, "half" })
			s.give(2, { quartz = 100 })
			local a, b = s.players[2], s.players[3]
			s.profiles[a].minerals, s.profiles[b].minerals = { quartz = LOTS }, { quartz = LOTS }
			s.w.advance(0.3)
			s.siblings.Arena.extra("star_heart") -- the arena is busy, so that the full Core waits
			local first = s.handlers.CoreGive(a)
			t.expect(first.count > 0 and first.count < 2000).toBe(true)
			t.expect({ s.handlers.CoreGive(b) }).toEqual({ nil, "full" })
			t.expect(s.state(1).filled).toBe(1)
			t.expect(s.profiles[b].minerals).toEqual({ quartz = LOTS })
			t.expect(s.profiles[b].coins).toBe(50) -- for the one at the beginning
			clean(s)
		end)

		t.it("waits while a leviathan is due or fought, says until when, and calls right after it", function()
			local s = setup(1, 500)
			s.give(1, { quartz = LOTS })
			t.expect(s.state(1).filled).toBe(1)
			t.expect(s.state(1).comesAt).toBe(s.event.endsAt)
			t.expect(s.said("The Star Heart comes in 14 min")).toBe(1)
			s.w.advance(510)
			t.expect(s.events[1].kind).toBe("leviathan")
			t.expect(s.state(1).filled).toBe(1)
			-- defeated early
			s.siblings.Arena.finish(s.siblings.Arena.current())
			s.w.advance(2)
			t.expect(s.state(1).filled).toBe(0)
			t.expect(s.said("The Core calls the Star Heart!")).toBe(1)
			s.w.advance(185)
			t.expect(s.events[2].kind).toBe("star_heart")
			clean(s)
		end)

		t.it("calls at most once an hour, and can be filled meanwhile", function()
			local s = setup(1)
			local began = s.w.time()
			s.give(1, { quartz = LOTS })
			s.w.advance(30)
			s.give(1)
			t.expect(s.state(1).filled).toBe(1)
			t.expect(s.state(1).comesAt >= began + 3600).toBe(true)
			t.expect({ s.give(1) }).toEqual({ nil, "full" })
			s.w.advance(3560)
			local hearts = 0
			for _, event in s.events do
				hearts += if string.find(event.id, "star_heart_x", 1, true) then 1 else 0
			end
			t.expect(hearts).toBe(1)
			t.expect(s.state(1).filled).toBe(1)
			s.w.advance(1500)
			t.expect(s.state(1).filled).toBe(0)
			clean(s)
		end)

		t.it("keeps what is in it when players leave, their names too, and lets the last one fill it alone", function()
			local s = setup(2)
			s.give(2, { quartz = 1 })
			s.give(1, { quartz = LOTS })
			local half = s.state(2).filled
			s.w.leave(s.players[1])
			s.w.advance(2)
			t.expect(s.state(2).filled).toBe(half)
			t.expect(s.state(2).players).toBe(1)
			t.expect(s.state(2).best[1].name).toBe("Player 1")
			s.give(2, { quartz = LOTS })
			t.expect(s.said("Player 2 filled the Core!")).toBe(1)
			clean(s)
		end)

		t.it("is filled by one of two when the other is idle", function()
			local s = setup(2)
			t.expect(s.handlers.GetCoreState(s.players[1]).limited).toBe(false)
			s.give(1, { quartz = LOTS })
			t.expect(s.said("Player 1 filled the Core!")).toBe(1)
			clean(s)
		end)

		t.it("lets one go on 5 minutes after the other stopped, and tells them so", function()
			local s = setup(2)
			s.give(2, { quartz = 1 })
			t.expect(s.state(1).limited).toBe(true)
			t.expect(s.state(2).limited).toBe(false)
			s.give(1, { quartz = LOTS })
			t.expect(s.state(2).limited).toBe(true)
			t.expect({ s.give(1) }).toEqual({ nil, "half" })
			s.w.advance(290)
			t.expect(s.state(1).limited).toBe(true)
			s.w.advance(12)
			t.expect(s.state(1).limited).toBe(false) -- without anybody giving
			s.give(1)
			t.expect(s.said("Player 1 filled the Core!")).toBe(1)
			clean(s)
		end)

		t.it("begins the list of helpers anew at midnight, also when nobody gives", function()
			local s = setup(1)
			s.give(1, { quartz = 5 })
			t.expect(#s.state(1).best).toBe(1)
			s.w.advance(86400 - s.w.time() % 86400 + 2)
			t.expect(#s.state(1).best).toBe(0)
			t.expect(s.state(1).filled > 0).toBe(true)
		end)

		t.it("can be filled by Debug, and keeps everybody there off the leaderboards", function()
			local s = setup(2)
			t.expect(s.Core.fill(0.5)).toBe(0.5)
			t.expect(s.state(2).filled).toBe(0.5)
			s.Core.fill()
			t.expect(s.said("Core calls the Star Heart")).toBe(1)
			local late = s.join() -- can profit from it too
			t.expect(s.profiles[late].debugged).toBe(true)
		end)

		t.it("holds with twelve who give at once", function()
			local s = setup(12)
			for round = 1, 8 do
				for i, p in s.players do
					s.profiles[p].minerals = { quartz = 60 }
				end
				s.w.advance(0.3)
				for _, p in s.players do
					s.handlers.CoreGive(p)
				end
				if s.said("filled the Core!") == 1 then
					t.expect(round > 2).toBe(true)
					break
				end
			end
			t.expect(s.said("filled the Core!")).toBe(1)
			t.expect(#s.state(12).best).toBe(3)
			clean(s)
		end)
	end)

	t.describe("The column of the Core", function()
		local w = World.build()
		local core = (w.tags.StationCore or {})[1]
		t.it("stands in the station once, with few parts, its prompt, its light and its board", function()
			t.expect(#(w.tags.StationCore or {})).toBe(1)
			t.expect(#w.warnings).toBe(0)
			t.expect(World.partCount(core) < 90).toBe(true)
			local prompts = 0
			for _, inst in core:GetDescendants() do
				if inst:IsA("ProximityPrompt") then
					prompts += 1
					t.expect(inst.MaxActivationDistance < CoreRules.RANGE - SPOT.radius).toBe(true)
				elseif inst:IsA("BasePart") then
					local rel = inst.CFrame.Position - V.new(SPOT.pos.x, 0, SPOT.pos.z)
					t.expect(V.new(rel.X, 0, rel.Z).Magnitude <= SPOT.radius + 0.5).toBe(true)
				end
			end
			t.expect(prompts).toBe(1)
			local light = (w.tags.CoreLight or {})[1]
			t.expect(light.Size).toEqual(V.new(SPOT.light.height, SPOT.light.width, SPOT.light.width))
			t.expect(light.CFrame.Position.Y).toBeCloseTo(SPOT.pos.y + SPOT.light.from + SPOT.light.height / 2, 1e-3)
			t.expect(light.Transparency).toBe(1)
			local board = (w.tags.CoreBoard or {})[1]
			local toPad = (V.new(0, board.CFrame.Position.Y, 0) - board.CFrame.Position).Unit
			t.expect(board.CFrame.LookVector:Dot(toPad) > 0.98).toBe(true)
		end)

		t.it("has no Glass round its light: Roblox draws nothing see-through behind that material", function()
			for _, inst in core:GetDescendants() do
				if inst:IsA("BasePart") then
					t.expect(inst.Material ~= roblox.Enum.Material.Glass).toBe(true)
				end
			end
		end)

		t.it("stands clear of everything else and of the ways to the gates and places", function()
			local S, p, r = Layout.station, SPOT.pos, SPOT.radius
			local free = {}
			local function near(what, x, z, radius)
				free[what] = math.min(free[what] or math.huge, math.sqrt((p.x - x) ^ 2 + (p.z - z) ^ 2) - r - radius)
			end
			for _, gate in S.gates do
				near("gate", gate.pos.x, gate.pos.z, 13)
			end
			for _, shop in S.shops do
				near("shop", shop.pos.x, shop.pos.z, 12.5)
			end
			for _, board in S.boards do
				near("board", board.pos.x, board.pos.z, S.boardSize.width / 2 + 0.2)
			end
			near("zone", S.auraZone.center.x, S.auraZone.center.z, S.auraZone.radius)
			near("trading", 62 * math.cos(math.rad(165)), 62 * math.sin(math.rad(165)), 16) -- World's trading area
			near("ascension", S.ascension.pos.x, S.ascension.pos.z, S.ascension.radius)
			near("recycler", S.recycler.pos.x, S.recycler.pos.z, S.recycler.radius)
			near("sign", Layout.starArena.sign.x, Layout.starArena.sign.z, 6)
			free.rim = 104 - math.sqrt(p.x ^ 2 + p.z ^ 2) - r
			-- the ways from the spawn pad to every place, 5 studs to each side
			for id, place in Layout.places do
				local x, z = place.center.x, place.center.z
				local length = math.sqrt(x * x + z * z)
				if p.x * x + p.z * z > 0 then
					free["way to " .. id] = math.abs(p.x * z - p.z * x) / length - r - 5
				end
			end
			for what, d in free do
				t.expect(if d >= 3 then "clear" else `{what}: {d}`).toBe("clear")
			end
		end)

		t.it("leaves the way over each plot's walkway free, and shows over the shops", function()
			for _, plot in w.tags.Plot or {} do
				local at = plot.PrimaryPart.CFrame.Position
				local length = math.sqrt(at.X ^ 2 + at.Z ^ 2)
				local along = (SPOT.pos.x * at.X + SPOT.pos.z * at.Z) / length
				local beside = math.abs(SPOT.pos.x * at.Z - SPOT.pos.z * at.X) / length
				-- the walkway begins at the rim; there it must be free
				t.expect(along < 0 or beside > SPOT.radius + 5 or along + SPOT.radius < 100).toBe(true)
			end
			t.expect(SPOT.light.from + SPOT.light.height * 0.5 >= 18).toBe(true)
			t.expect(SPOT.light.from + SPOT.light.height > 30).toBe(true)
		end)
	end)
end
