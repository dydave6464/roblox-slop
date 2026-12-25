-- The outlands of the Celestial Planet: the glass flowers open near somebody, whoever falls off the floating
-- steps lands on the planet, and the god's face covers the rock that fills it.
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local roblox = require("@lune/roblox")

local World = require("./helpers/world")

local Layout = require("../src/shared/Layout")
local OutlandsCelestial = require("../src/shared/OutlandsCelestial")

local V, CF = roblox.Vector3, roblox.CFrame
local GRAVITY = 196.2
local P = Layout.planets.celestial

local function signal()
	local s = { handlers = {} }
	function s.Connect(_, f)
		table.insert(s.handlers, f)
	end
	function s.fire(...)
		for _, f in s.handlers do
			f(...)
		end
	end
	return s
end

-- StarFlowers with one flower and players at the given places.
local function setup(options)
	options = options or {}
	local s = { clock = 0, moved = 0, sounds = {}, warnings = {} }
	local added, removed, frame = signal(), signal(), signal()
	local petal = { Name = "Petal", CFrame = CF.new(0, 14, -2) }
	local attributes = { Turn = 0, Room = 2, Lift = 0, Shut = 0.2, Open = 1.2 }
	function petal.GetAttribute(_, name)
		return attributes[name]
	end
	local flowerAttributes = { Near = 30, Pitch = 1, Rest = options.rest }
	local heart = { Name = "Heart", CFrame = CF.new(0, 10, 0), GetAttribute = function() end }
	local flower = {
		PrimaryPart = if options.broken then nil else heart,
		GetChildren = function()
			return { heart, petal }
		end,
		GetAttribute = function(_, name)
			return flowerAttributes[name]
		end,
		IsDescendantOf = function()
			return true
		end,
	}
	s.players = {}
	function s.stand(...)
		s.players = {}
		for _, at in { ... } do
			local root = { Position = at }
			table.insert(s.players, { Character = { FindFirstChild = function()
				return root
			end } })
		end
	end
	s.camera = { CFrame = CF.new(0, 20, 60) }
	local services = {
		CollectionService = {
			GetInstanceAddedSignal = function()
				return added
			end,
			GetInstanceRemovedSignal = function()
				return removed
			end,
			GetTagged = function()
				return { flower }
			end,
		},
		Players = { GetPlayers = function()
			return s.players
		end },
		RunService = { Heartbeat = frame },
	}
	local env = {
		game = { GetService = function(_, name)
			return services[name]
		end },
		script = { Parent = { Sounds = { playAt = function(key)
			table.insert(s.sounds, key)
		end } } },
		require = function(m)
			return m
		end,
		workspace = {
			CurrentCamera = s.camera,
			BulkMoveTo = function(_, parts, frames)
				s.moved += 1
				for i, part in parts do
					part.CFrame = frames[i]
				end
			end,
		},
		os = { clock = function()
			return s.clock
		end },
		task = { defer = function(f)
			f()
		end },
		warn = function(text)
			table.insert(s.warnings, text)
		end,
		Enum = roblox.Enum, Vector3 = V, CFrame = CF,
	}
	s.module = luau.load(luau.compile(fs.readFile("src/client/StarFlowers.luau")), {
		debugName = "StarFlowers",
		environment = setmetatable(env, { __index = getfenv() }),
	})()
	s.module.start()
	s.petal, s.flower, s.removed = petal, flower, removed
	function s.run(seconds)
		for _ = 1, math.ceil(seconds * 30) do
			s.clock += 1 / 30
			frame.fire(1 / 30)
		end
	end
	return s
end

local function away(a, b): number
	return (a.Position - b.Position).Magnitude
end

return function(t)
	t.describe("StarFlowers", function()
		t.it("opens the nearer somebody is, and never less than it rests", function()
			local goal = setup().module.goal
			t.expect(goal(5, 30, 0)).toBe(1)
			t.expect(goal(30, 30, 0)).toBe(1)
			t.expect(goal(300, 30, 0)).toBe(0)
			t.expect(goal(300, 30, 0.4)).toBe(0.4)
			local last = 1
			for d = 30, 60 do
				local now = goal(d, 30, 0.2)
				t.expect(now <= last and now >= 0.2).toBe(true)
				last = now
			end
		end)
		t.it("opens for whoever comes, shuts behind them, and then leaves the parts alone", function()
			local s = setup()
			local bud = s.petal.CFrame
			s.run(2)
			t.expect(s.moved).toBe(0)
			s.stand(V.new(400, 10, 0), V.new(6, 3, 0)) -- another player than the first
			s.run(4)
			t.expect(s.petal.CFrame.Position.Z < bud.Position.Z - 2).toBe(true) -- outward
			t.expect(s.sounds).toEqual({ "tree_chime" })
			local moved = s.moved
			s.run(3)
			t.expect(s.moved).toBe(moved) -- open: nothing to do
			s.stand(V.new(400, 10, 0))
			s.run(5)
			t.expect(away(s.petal.CFrame, bud) < 0.01).toBe(true)
			t.expect(#s.warnings).toBe(0)
		end)
		t.it("does nothing far from the camera, for a flower that is gone, or for a broken one", function()
			local s = setup()
			s.camera.CFrame = CF.new(900, 0, 0)
			s.stand(V.new(6, 3, 0))
			s.run(2)
			t.expect(s.moved).toBe(0)
			s.camera.CFrame = CF.new(0, 20, 60)
			s.removed.fire(s.flower)
			s.run(2)
			t.expect(s.moved).toBe(0)
			local broken = setup({ broken = true })
			broken.stand(V.new(6, 3, 0))
			broken.run(1)
			t.expect(broken.moved).toBe(0)
		end)
	end)

	t.describe("The outlands of the Celestial Planet", function()
		local w = World.build()
		local all = w.root:FindFirstChild("celestial"):FindFirstChild("Outlands")
		local function ground(p): number
			return Layout.groundHeight("celestial", p.X, p.Z)
		end
		-- the middle from which the numbers of a region count: it was moved outward as a whole
		local function middleOf(id: string)
			for _, region in P.regions do
				if region.id == id then
					return { x = P.center.x + region.shift.x, z = P.center.z + region.shift.z }
				end
			end
			error(id)
		end
		local steps, temple = middleOf("floating_steps"), middleOf("fallen_temple")
		local function inside(x, z): number
			return P.relief.inside(x - P.center.x, z - P.center.z)
		end

		t.it("catches whoever falls off the floating steps, also when they jump outward", function()
			local checked = 0
			local function check(x, y, z)
				checked += 1
				local high = y - Layout.groundHeight("celestial", x, z) + 7.2
				local far = 26 * (math.sqrt(2 * 7.2 / GRAVITY) + math.sqrt(2 * math.max(high, 0) / GRAVITY)) -- running as in a fight
				for a = 0, 330, 30 do
					t.expect(inside(x + math.cos(math.rad(a)) * far, z + math.sin(math.rad(a)) * far) > 4).toBe(true)
				end
			end
			for _, d in all:FindFirstChild("floating_steps"):GetDescendants() do
				if d:IsA("BasePart") and (d.Name == "Stairs" or d.Name == "Slide") then
					for _, end_ in { -0.5, 0, 0.5 } do
						local p = (d.CFrame * CF.new(0, 0, end_ * d.Size.Z)).Position
						check(p.X, p.Y, p.Z)
					end
				end
			end
			for _, island in ipairs(OutlandsCelestial.islands) do
				for a = 0, 330, 30 do
					check(steps.x + island.at[1] + math.cos(math.rad(a)) * island.r, P.groundY + island.at[2], steps.z + island.at[3] + math.sin(math.rad(a)) * island.r)
				end
			end
			t.expect(checked > 60).toBe(true)
		end)

		t.it("leads over them without a gap, no steeper than one walks, with head room under each flight", function()
			local flights = {}
			for _, d in all:FindFirstChild("floating_steps"):GetDescendants() do
				if d.Name == "Stairs" then
					table.insert(flights, d)
					t.expect(math.abs(d.CFrame.LookVector.Y) < math.sin(math.rad(42))).toBe(true)
					t.expect(d.CanCollide and d.Size.X >= 8).toBe(true)
				elseif d.Name == "LightStep" then
					t.expect(d.CanCollide).toBe(false) -- drawn on the ramp: nothing to trip over
				end
			end
			t.expect(#flights).toBe(5)
			-- what lies above another flight or an island leaves room for the tallest avatar
			for _, a in flights do
				for _, island in ipairs(OutlandsCelestial.islands) do
					local top = V.new(steps.x + island.at[1], P.groundY + island.at[2], steps.z + island.at[3])
					local flat = (a.CFrame.Position - top) * V.new(1, 0, 1)
					local up = a.CFrame.Position.Y - top.Y
					t.expect(flat.Magnitude > island.r or up > 14 or up < 0).toBe(true)
				end
			end
		end)

		t.it("keeps the way free that runs through the gate", function()
			local stones = 0
			for _, stone in all:FindFirstChild("floating_steps"):GetDescendants() do
				if stone.Name ~= "Gate" then
					continue
				end
				stones += 1
				for _, d in all:FindFirstChild("floating_steps"):GetDescendants() do
					if d.Name == "Stairs" then
						local off = d.CFrame:PointToObjectSpace(stone.CFrame.Position)
						local beside = math.abs(off.X) > d.Size.X / 2 + 4 or math.abs(off.Z) > d.Size.Z / 2 + 3
						t.expect(beside or off.Y > 14 or off.Y < -1).toBe(true)
					end
				end
			end
			t.expect(stones).toBe(15)
		end)

		t.it("ends the way of light on the needle and the slide on the ground", function()
			local lowest, last = math.huge, nil
			for _, d in all:FindFirstChild("floating_steps"):GetDescendants() do
				if d.Name == "Slide" then
					local foot = d.CFrame * CF.new(0, 0.5, -d.Size.Z / 2)
					t.expect(d.CFrame.LookVector.Y < 0).toBe(true) -- always down
					t.expect(foot.Position.Y - ground(foot.Position) > -0.8).toBe(true)
					if foot.Position.Y < lowest then
						lowest, last = foot.Position.Y, foot.Position
					end
				end
			end
			t.expect(lowest - ground(last) < 2.5).toBe(true)
		end)

		t.it("lets no ground come through the slide", function()
			local slabs = 0
			for _, d in all:FindFirstChild("floating_steps"):GetDescendants() do
				if d.Name == "Slide" then
					slabs += 1
					for side = -0.5, 0.5, 0.25 do
						for along = -0.5, 0.5, 0.05 do
							local top = (d.CFrame * CF.new(side * d.Size.X, d.Size.Y / 2, along * d.Size.Z)).Position
							t.expect(ground(top) - top.Y < 0.3).toBe(true)
						end
					end
				end
			end
			t.expect(slabs >= 3).toBe(true)
		end)

		t.it("lets everybody walk out of each crater of the wilds, in many directions", function()
			local height = P.relief.height
			for _, c in OutlandsCelestial.craters do
				local ways = 0
				for a = 0, 350, 10 do
					local ux, uz, steepest = math.cos(math.rad(a)), math.sin(math.rad(a)), 0
					for d = 0, c[3] + c[4] * 1.7, 2 do
						local up = height(c[1] + ux * (d + 3), c[2] + uz * (d + 3)) - height(c[1] + ux * d, c[2] + uz * d)
						steepest = math.max(steepest, up / 3)
					end
					ways += if steepest < 1 then 1 else 0
				end
				if ways < 6 then
					error(string.format("crater %d, %d: only %d of 36 ways out are flatter than 45 degrees", c[1], c[2], ways))
				end
			end
		end)
		t.it("lets only big shapes throw a shadow", function()
			local casting = 0
			for _, d in all:GetDescendants() do
				casting += if d:IsA("BasePart") and d.CastShadow then 1 else 0
			end
			t.expect(casting > 30 and casting < 120).toBe(true)
		end)
		t.it("covers the edge of each pane of glass with ground, and lets no mineral grow under it", function()
			local mirrors = OutlandsCelestial.mirrors
			local panes, shown = 0, 0
			for _, d in all:FindFirstChild("Wilds"):GetDescendants() do
				if d.Name == "Mirror" then
					panes += 1
					t.expect(math.abs(d.CFrame.Position.Y + d.Size.X / 2 - P.groundY - mirrors.level) < 0.01).toBe(true)
				end
			end
			t.expect(panes).toBe(#mirrors)
			for _, lake in ipairs(mirrors) do
				for a = 0, 357, 3 do
					local x, z = lake[1] + math.cos(math.rad(a)) * lake[3], lake[2] + math.sin(math.rad(a)) * lake[3]
					t.expect(P.relief.height(x, z) > mirrors.level + 1).toBe(true)
				end
				local open = 0 -- of the way along its bed, where the islands leave the glass free
				for _, p in lake.bed do
					open += if P.relief.height(lake[1] + p[1], lake[2] + p[2]) < mirrors.level then 1 else 0
				end
				shown += if open >= 2 then 1 else 0
			end
			t.expect(shown).toBe(#mirrors)
			local minerals = 0
			for _, sight in P.wilds.sights do
				for _, list in sight.nodes do
					for _, p in list do
						minerals += 1
						for _, lake in ipairs(mirrors) do
							local flat = (p.x - P.center.x - lake[1]) ^ 2 + (p.z - P.center.z - lake[2]) ^ 2
							t.expect(flat > lake[3] ^ 2 or p.y - P.groundY > mirrors.level).toBe(true)
						end
					end
				end
			end
			t.expect(minerals > 70).toBe(true)
		end)

		t.it("lets everybody walk up the winding stairs, one step after the other, with room over their head", function()
			local stairs = {}
			for _, d in all:FindFirstChild("Wilds"):FindFirstChild("lost_stairs"):GetChildren() do
				if d.Name == "Stair" then
					table.insert(stairs, d)
				end
			end
			for i, a in stairs do
				local b = stairs[i + 1]
				if b then
					t.expect(b.CFrame.Position.Y - a.CFrame.Position.Y < 1.8).toBe(true)
					t.expect((b.CFrame.Position - a.CFrame.Position).Magnitude < a.Size.Z).toBe(true)
				end
				for k = i + 3, #stairs do
					local flat = (stairs[k].CFrame.Position - a.CFrame.Position) * V.new(1, 0, 1)
					t.expect(flat.Magnitude > 12 or stairs[k].CFrame.Position.Y - a.CFrame.Position.Y > 14).toBe(true)
				end
			end
			t.expect(#stairs).toBe(42)
		end)

		-- the same rule as for the regions (outlands.spec)
		t.it("keeps the minerals of the wilds clear of what stands in the sights", function()
			local problems = {}
			for _, sight in P.wilds.sights do
				local solid = {}
				for _, d in all:FindFirstChild("Wilds"):FindFirstChild(sight.id):GetDescendants() do
					if d:IsA("BasePart") and d.CanCollide and not d:FindFirstAncestor("Nodes") then
						table.insert(solid, d)
					end
				end
				for _, list in sight.nodes do
					for _, p in list do
						local middle = V.new(p.x, p.y + 1.5, p.z)
						for _, d in solid do
							local off, half = d.CFrame:PointToObjectSpace(middle), d.Size / 2
							local beside = V.new(math.max(math.abs(off.X) - half.X, 0), math.max(math.abs(off.Y) - half.Y, 0), math.max(math.abs(off.Z) - half.Z, 0))
							if d.Name ~= "Mirror" and beside.Magnitude < 3 then
								table.insert(problems, string.format("%s: a mineral at %.0f, %.0f in %s", sight.id, p.x - P.center.x, p.z - P.center.z, d.Name))
							end
						end
					end
				end
			end
			t.expect(table.concat(problems, "\n")).toBe("")
		end)

		t.it("covers the rock in the god's head with its face", function()
			local builder = w.load("RegionsCelestial")
			local face = OutlandsCelestial.face
			local seen = 0
			for x = -30, 30, 3 do
				for y = 12, 92, 4 do
					local z = builder.skinAt(x, y)
					if z then
						seen += 1
						for _, b in face.rock do
							local flat = b[4] ^ 2 - (x - b[1]) ^ 2 - (y - b[2]) ^ 2
							t.expect(flat <= 0 or b[3] + math.sqrt(flat) < z - 0.5).toBe(true)
						end
					end
				end
			end
			t.expect(seen > 250).toBe(true)
			-- and data and builder turn the same way
			for _, d in all:FindFirstChild("fallen_temple"):GetDescendants() do
				if d.Name == "EyeSlit" then
					local near = math.huge
					for _, side in { -1, 1 } do
						local p = face.place(15.6 * side, 58.2, 18.6)
						near = math.min(near, (d.CFrame.Position - V.new(temple.x + p[1], P.center.y + p[2], temple.z + p[3])).Magnitude)
					end
					t.expect(near < 0.01).toBe(true)
				end
			end
		end)
	end)
end
