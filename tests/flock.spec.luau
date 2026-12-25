-- The server's look at who flies together, with a Flight that answers what the test says, and with the real one.
local roblox = require("@lune/roblox")

local Fakes = require("./helpers/fakes")
local FlightRules = require("../src/shared/FlightRules")
local FlockRules = require("../src/shared/FlockRules")
local Layout = require("../src/shared/Layout")

local V = roblox.Vector3
local OPEN = V.new(0, 600, 1800) -- open space, away from the planets: cruise is faster on the way to a wide one

-- w.at[player] and w.way[player] move them; w.told[player]: the last news; w.granted[player]: the level.
local function serve()
	local w = Fakes.new()
	w.at, w.way, w.told, w.granted, w.moves, w.travels, w.news = {}, {}, {}, {}, {}, {}, 0
	local Flock = w.load("src/server/Flock.luau", {
		ReplicatedStorage = { Shared = { FlightRules = FlightRules, FlockRules = FlockRules } },
		Siblings = {
			Flight = {
				position = function(player)
					return w.at[player]
				end,
				moves = function(player)
					return w.moves[player] or 0
				end,
				setFlock = function(player, level)
					w.granted[player] = level
				end,
			},
			Travel = {
				isMoving = function(player)
					return w.travels[player] == true
				end,
			},
		},
		Remotes = {
			event = function()
				return {
					FireClient = function(_, player, level, ids)
						assert(w.granted[player] == level, "the check must know first")
						w.told[player] = { level = level, ids = ids }
						w.news += 1
					end,
				}
			end,
		},
	}, { Vector3 = V })
	Flock.start()
	function w.enter(id, at, way)
		local p = w.newPlayer(id)
		p.Character = {}
		w.at[p], w.way[p] = at, way
		return p
	end
	function w.fly(seconds)
		for _ = 1, math.floor(seconds * 20 + 0.5) do
			for p, way in w.way do
				if w.at[p] then
					w.at[p] += way * 0.05
				end
			end
			w.advance(0.05)
		end
	end
	function w.level(p)
		return if w.told[p] then w.told[p].level else 0
	end
	return w
end

local X = V.new(60, 0, 0)

return function(t)
	t.describe("Flock", function()
		t.it("gives 10 % for each other one beside, at most 30 %, and names them", function()
			local w = serve()
			local p = {}
			for id = 1, 5 do
				p[id] = w.enter(id, OPEN + V.new(0, 0, id * 5), X)
			end
			local far = w.enter(9, OPEN + V.new(0, 0, 300), X)
			w.way[p[3]] = V.zero
			w.fly(0.7)
			t.expect(w.level(p[1])).toBeCloseTo(0.3)
			t.expect(w.told[p[1]].ids).toEqual({ 2, 4, 5 })
			t.expect(w.level(p[3])).toBe(0) -- floats
			t.expect(w.level(far)).toBe(0)
			t.expect(#w.errors + #w.warnings).toBe(0)
		end)

		t.it("ends soon after one turns away, stops or goes away, not at the first look", function()
			local w = serve()
			local a, b = w.enter(1, OPEN, X), w.enter(2, OPEN + V.new(0, 20, 0), X)
			w.fly(2)
			t.expect(w.level(a)).toBeCloseTo(0.1)
			w.way[b] = V.new(0, 0, 60)
			w.fly(0.3)
			w.way[b] = X -- a short look aside
			w.fly(2)
			t.expect(w.news).toBe(2)
			w.way[b] = X * -1
			w.fly(1.5)
			t.expect(w.level(a)).toBe(0)
			t.expect(w.level(b)).toBe(0)
			t.expect(w.news).toBe(4)
		end)

		t.it("ends at once for one who is defeated, is brought away or comes to a planet", function()
			local ends = {
				function(w, b)
					w.at[b] = nil
				end,
				function(w, b)
					w.travels[b] = true
				end,
				function(w, b)
					local planet = Layout.places.crystal
					w.at[b] = V.new(planet.x, 600, planet.z)
				end,
			}
			for _, finish in ends do
				local w = serve()
				local a, b = w.enter(1, OPEN, X), w.enter(2, OPEN + V.new(0, 20, 0), X)
				w.fly(2)
				t.expect(w.level(b)).toBeCloseTo(0.1)
				finish(w, b)
				w.fly(0.25)
				t.expect(w.level(b)).toBe(0)
				w.fly(1)
				t.expect(w.level(a)).toBe(0)
			end
		end)

		t.it("does not take a jump by the server for flight, nor a leaving player for a partner", function()
			local w = serve()
			local a, b = w.enter(1, OPEN, X), w.enter(2, OPEN + V.new(-90, 0, 0), V.zero)
			w.fly(1)
			w.at[b] = w.at[a]
			w.moves[b] = 1
			w.fly(0.8)
			t.expect(w.level(a)).toBe(0)
			w.way[b] = X
			w.at[b] = w.at[a]
			w.moves[b] = 2
			w.fly(1)
			t.expect(w.level(a)).toBeCloseTo(0.1)
			w.leave(b)
			w.fly(0.3)
			t.expect(w.level(a)).toBe(0)
			t.expect(#w.errors + #w.warnings).toBe(0)
		end)

		t.it("goes on for the others when one player's look fails", function()
			local w = serve()
			local a, b = w.enter(1, OPEN, X), w.enter(2, OPEN, X)
			local broken = w.enter(3, OPEN, X)
			w.at[broken] = setmetatable({}, { __add = function(self) return self end })
			w.fly(2)
			t.expect(w.level(a)).toBeCloseTo(0.1)
			t.expect(w.level(b)).toBeCloseTo(0.1)
			t.expect(#w.warnings).toBe(1)
		end)
	end)

	-- The real Flight and the real Flock; the clients fly as FlightController does, and hear `delay` later.
	t.describe("Flying together with the speed check", function()
		local Catalog = require("../src/shared/Catalog")
		local Rules = require("../src/shared/Rules")
		local fastest = "starter"
		for id, wing in Catalog.wings do
			fastest = if wing.speed > Catalog.wings[fastest].speed then id else fastest
		end
		local function server(delay)
			local w = Fakes.new()
			w.pilots, w.pulled = {}, 0
			local space = { FindFirstChildWhichIsA = function() end }
			local remotes = { event = function(name)
				return { FireClient = function(_, player, level)
					if name == "Flock" then
						w.spawn(function()
							w.wait(delay)
							w.pilots[player].goal = level
						end)
					end
				end }
			end }
			local siblings = {}
			local services = {
				Siblings = siblings, Remotes = remotes,
				CollectionService = { GetTagged = function()
					return {}
				end },
				ReplicatedStorage = { Shared = { Rules = Rules, FlightRules = FlightRules, FlockRules = FlockRules, Layout = Layout } },
			}
			local globals = { Vector3 = V, CFrame = roblox.CFrame, workspace = space }
			siblings.Travel = { isMoving = function()
				return false
			end }
			w.Data.start()
			siblings.Flight = w.load("src/server/Flight.luau", services, globals)
			siblings.Flight.start()
			w.load("src/server/Flock.luau", services, globals).start()
			function w.pilot(id, at)
				local p = w.newPlayer(id)
				local root = { Position = at, CFrame = roblox.CFrame.new(at), IsA = function()
					return true
				end }
				local character = { Parent = space, SetAttribute = function() end }
				character.FindFirstChild = function(_, name)
					return if name == "HumanoidRootPart" then root else nil
				end
				character.WaitForChild = function()
					return root
				end
				character.FindFirstChildOfClass = function()
					return { Health = 100, WalkSpeed = 16 }
				end
				local pilot = { goal = 0, level = 0, way = V.new(1, 0, 0), seen = {}, at = at, root = root }
				character.PivotTo = function(_, frame)
					w.pulled += 1
					pilot.at, root.Position, root.CFrame = frame.Position, frame.Position, frame
					table.clear(pilot.seen)
				end
				p.CharacterAdded = { Connect = function() end }
				p.Character = character
				w.pilots[p] = pilot
				p.Parent.PlayerAdded.Fire(p)
				return p, pilot
			end
			function w.fly(seconds)
				for _ = 1, math.floor(seconds * 30 + 0.5) do
					for _, pilot in w.pilots do
						pilot.level = FlockRules.step(pilot.level, pilot.goal, 1 / 30)
						pilot.at += pilot.way * (pilot.speed or FlockRules.speed(Catalog.wings[pilot.wing or "starter"].speed, 1, pilot.level)) / 30
						table.insert(pilot.seen, pilot.at)
						if #pilot.seen > delay * 30 + 1 then
							pilot.root.Position = table.remove(pilot.seen, 1)
							pilot.root.CFrame = roblox.CFrame.new(pilot.root.Position)
						end
					end
					w.advance(1 / 30)
				end
			end
			return w
		end

		local function four(delay, wing)
			local w = server(delay)
			local _, first = w.pilot(1, OPEN)
			first.wing = wing
			local others = {}
			for id = 2, 4 do
				local _, pilot = w.pilot(id, OPEN + V.new(0, 0, (id - 1) * 8))
				pilot.wing = wing
				table.insert(others, pilot)
			end
			w.advance(3)
			w.pulled = 0
			return w, first, others
		end

		t.it("never pulls back an honest player whose partners turn away, on fast and slow lines", function()
			for _, delay in { 0, 0.1, 0.3 } do
				for _, turnAfter in { 1, 2.3, 4 } do
					local w, first, others = four(delay)
					w.fly(turnAfter)
					for i, pilot in others do -- one after the other
						pilot.way = V.new(0, if i == 2 then -1 else 1, 0)
						w.fly(0.4 * i)
					end
					w.fly(4)
					t.expect(first.level).toBe(0)
					t.expect(w.pulled).toBe(0)
					t.expect(w.errors).toEqual({})
				end
			end
		end)

		t.it("makes them faster in about a second, and all four alike", function()
			local w, first, others = four(0.1)
			w.fly(2.5)
			for _, pilot in { first, table.unpack(others) } do
				t.expect(pilot.level).toBeCloseTo(0.3, 1e-6)
			end
			t.expect(w.pulled).toBe(0)
		end)

		t.it("pulls back one who keeps the speed without the others, or flies more than the margin beside them", function()
			local w, first, others = four(0.1, fastest)
			w.fly(3)
			for _, pilot in others do
				pilot.way = V.new(0, 1, 0)
			end
			first.speed = 110 * 1.3 * 1.45
			w.fly(8)
			t.expect(w.pulled > 0).toBe(true)
			w, first = four(0.1)
			first.speed = 60 * 1.3 * 1.6
			w.fly(5)
			t.expect(w.pulled > 0).toBe(true)
		end)
	end)
end
