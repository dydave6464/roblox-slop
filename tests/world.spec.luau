-- The world as World.start builds it, whole: the heartlands of the first two planets stay exactly as they were
-- approved, whatever their code is made of, and every planet has what the services look for.
local roblox = require("@lune/roblox")

local World = require("./helpers/world")

local Catalog = require("../src/shared/Catalog")
local FlightRules = require("../src/shared/FlightRules")
local Layout = require("../src/shared/Layout")
local MoverRules = require("../src/shared/MoverRules")
local Outlands = require("../src/shared/Outlands")

local GRAVITY = 196.2 -- of the workspace

-- Taken from the build before the planets became data; since then Volcanic has got its high volcano, the minerals their
-- shapes, of which only the special ones cast a shadow, and the decoration, the rock and crystals of the hidden spots and
-- the Energy Crystals melted shapes in place of plain blocks, balls and cylinders (891 and 885 parts before; pads,
-- arenas, merchants, ground and volcano are as they were), and the chests of the hidden spots look to the way in here too, as they
-- always did in the engine. Changed on purpose? `lune run tools/dump_world.luau <folder>` writes both versions for a diff. Only the
-- heartland counts here, without "Outlands" and "Landmass"; a failing test shows its new numbers.
local APPROVED = {
	crystal = { parts = 669, digest = "105862937606a53a" },
	volcanic = { parts = 775, digest = "98cd2429fd2ddb89" },
}
-- in the outlands of a planet: within so many studs of any place, and in all; its regions together as many as near
local NEAR_STUDS, MOST_NEAR, MOST_ALL = 600, 900, 2500
local MOST_PARTS = 786 -- in the heartland of a newer planet: as many as Volcanic had before its high volcano

return function(t)
	local w = World.build()

	local function tagged(tag, planetId)
		local list = {}
		for _, inst in w.tags[tag] or {} do
			if inst:GetAttribute("PlanetId") == planetId then
				table.insert(list, inst)
			end
		end
		return list
	end

	local function outlandsOf(id)
		return w.root:FindFirstChild(id):FindFirstChild("Outlands")
	end

	-- The parts of a planet's heartland and their digest: without its outlands and its landmass, whose rocks lie
	-- on the ground out there and move with it.
	local function heartland(id): (number, string)
		local planet, away = w.root:FindFirstChild(id), {}
		for _, name in { "Outlands", "Landmass" } do
			local one = planet:FindFirstChild(name)
			if one then
				one.Parent = nil
				table.insert(away, one)
			end
		end
		local parts, digest = World.partCount(planet), string.sub(World.digest(w, planet), 1, 16)
		for _, one in away do
			one.Parent = planet
		end
		return parts, digest
	end

	t.describe("The outlands", function()
		for id, planet in Layout.planets do
			if #planet.regions == 0 then
				t.it(`leaves {id} without outlands until it has regions`, function()
					t.expect(outlandsOf(id)).toBeNil()
				end)
				continue
			end
			-- What counts for a phone is what is near: it has the parts of some hundred studs round itself.
			t.it(`builds those of {id} from few enough parts`, function()
				local all = outlandsOf(id)
				local spots, regions = {}, 0
				for _, part in all:GetDescendants() do
					if World.isDrawn(part) then
						table.insert(spots, part.CFrame.Position)
					end
				end
				for _, region in planet.regions do
					regions += World.partCount(all:FindFirstChild(region.id))
				end
				local most, where = 0, ""
				local reach = planet.landRadius // 100 * 100
				for x = -reach, reach, 100 do
					for z = -reach, reach, 100 do
						if planet.relief.inside(x, z) > 0 then
							local near = 0
							for _, p in spots do
								near += if (p.X - planet.center.x - x) ^ 2 + (p.Z - planet.center.z - z) ^ 2 < NEAR_STUDS ^ 2 then 1 else 0
							end
							if near > most then
								most, where = near, `{x}, {z}`
							end
						end
					end
				end
				if most > MOST_NEAR or #spots > MOST_ALL or regions > MOST_NEAR then
					error(`{#spots} parts, {regions} of them in the regions, {most} within {NEAR_STUDS} studs of {where}`, 0)
				end
				for _, region in planet.regions do
					t.expect(World.partCount(all:FindFirstChild(region.id)) > 60).toBe(true)
				end
			end)

			t.it(`marks a landing pad with a lamp in each region of {id}, none of which is the planet's own`, function()
				for _, region in planet.regions do
					local pads = 0
					for _, inst in w.tags.LandingPad do
						if inst:GetAttribute("Region") == region.key then
							pads += 1
							t.expect(inst:GetAttribute("PlanetId")).toBeNil()
							t.expect(inst:GetAttribute("TopY") > 0 and inst:GetAttribute("Radius") > 0).toBe(true)
						end
					end
					t.expect(pads).toBe(#region.pads)
				end
			end)

			t.it(`keeps what stands on {id} on its ground: nothing solid floats in a way or hangs under it`, function()
				for _, d in outlandsOf(id):GetDescendants() do
					if d:IsA("BasePart") then
						t.expect(Layout.onLand(id, d.CFrame.X, d.CFrame.Z)).toBe(true)
						local up = d.CFrame.Y - Layout.groundHeight(id, d.CFrame.X, d.CFrame.Z)
						t.expect(up > -75 and up < 190).toBe(true) -- the giants of the wilds are 160 studs high
					end
				end
			end)
		end

		t.it("throws nobody further than the server lets the slowest wings go", function()
			local slowest = math.huge
			for _, wing in Catalog.wings do
				slowest = math.min(slowest, wing.speed)
			end
			local thrown = 0
			for _, tag in { "Geyser", "Bouncer" } do
				for _, inst in w.tags[tag] or {} do
					thrown += 1
					local height, to, side = inst:GetAttribute("Height"), inst:GetAttribute("Target"), 16
					if to then
						local way = to - inst.CFrame.Position
						t.expect(height > way.Y + 4).toBe(true) -- it comes down on the ledge
						side = math.sqrt(way.X ^ 2 + way.Z ^ 2) / MoverRules.flightTime(height, way.Y, GRAVITY)
					end
					local up = math.sqrt(2 * height / GRAVITY)
					t.expect(up < 1).toBe(true)
					t.expect(math.sqrt(height ^ 2 + side ^ 2) < FlightRules.SPEED_MARGIN * slowest * FlightRules.CHECK_INTERVAL).toBe(true)
				end
			end
			t.expect(thrown > 0).toBe(true)
		end)
	end)

	t.describe("The whole world", function()
		t.it("is built without a warning", function()
			t.expect(table.concat(w.warnings, "\n")).toBe("")
		end)

		t.it("leaves the server its frames: all but the station comes a few milliseconds at a time", function()
			t.expect(w.frames > 20).toBe(true)
			t.expect(w.longest < 0.03).toBe(true) -- the budget is 0.005 and eight parts more; counted in instances, not on a clock
		end)

		t.it("keeps the discs under the wings on the plots darker than the wings need", function()
			local discs = 0
			for _, d in w.root:GetDescendants() do
				if string.find(d.Name, "^PedestalGlow") then
					discs += 1
					t.expect(math.max(d.Color.R, d.Color.G, d.Color.B) <= 0.4).toBe(true) -- brighter, dark wings are lost over them
				end
			end
			t.expect(discs > 100).toBe(true)
		end)

		t.it("lets the lights of the outlands sleep, but not those that mining and opening switch", function()
			local asleep = {}
			for _, one in w.tags.NearOnly or {} do
				asleep[one] = true
			end
			for id in Layout.planets do
				local all = outlandsOf(id)
				for _, d in if all then all:GetDescendants() else {} do
					if d:IsA("Light") or d:IsA("ParticleEmitter") then
						t.expect(asleep[d] == true).toBe(d:FindFirstAncestor("Nodes") == nil and d:FindFirstAncestor("Chest") == nil)
					end
				end
			end
		end)

		t.it("tells the clients of every slide the speed it has, also where a planet sets its own", function()
			local walls, speeds = 0, {}
			for _, one in w.tags.Slide do
				local speed = one:GetAttribute("Speed")
				-- Movers sets just this
				t.expect((one.CFrame.LookVector * speed - one.AssemblyLinearVelocity).Magnitude < 1e-3).toBe(true)
				t.expect(speed > 0).toBe(true)
				if one.Name == "SlideWall" then
					walls += 1
				elseif one:IsDescendantOf(w.root.frozen) then
					speeds[speed] = true
				end
			end
			t.expect(walls).toBe(2 * (#Outlands.data("frozen").slide - 1))
			t.expect(speeds).toEqual({ [22] = true, [46] = true, [20] = true })
			-- and nothing carries anybody without being tagged
			for _, d in w.root:GetDescendants() do
				local moves = d:IsA("BasePart") and pcall(function() -- Lune knows it only where it was set
					return d.AssemblyLinearVelocity
				end)
				if moves then
					t.expect(table.find(w.tags.Slide, d) ~= nil).toBe(true)
				end
			end
		end)

		t.it("rests at once when the time of a frame is used up, but only who builds with pauses", function()
			local parts, board = w.load("WorldParts"), roblox.Instance.new("Part")
			local function work() -- far more than a frame's share, without a rest
				for _ = 1, 20 do
					parts.sign(board, "x", 0, 1, 1, roblox.Color3.new(), 10)
				end
			end
			local before = w.frames
			assert(coroutine.resume(coroutine.create(function()
				parts.breathe(true)
				parts.restNow()
				t.expect(w.frames).toBe(before)
				work()
				parts.restNow()
				t.expect(w.frames).toBe(before + 1)
				parts.breathe(false)
				work()
				parts.restNow()
				t.expect(w.frames).toBe(before + 1)
			end)))
		end)

		t.it("sends everything that floats as a whole: Movers turns it about its main part", function()
			t.expect(#w.tags.Floater > 20).toBe(true)
			for _, model in w.tags.Floater do
				t.expect({ model:GetFullName(), model.ModelStreamingMode.Name, model.PrimaryPart ~= nil }).toEqual({ model:GetFullName(), "Atomic", true })
			end
		end)

		for id, approved in APPROVED do
			t.it(`keeps every part of the {id} planet's heartland`, function()
				local parts, digest = heartland(id)
				t.expect(parts).toBe(approved.parts)
				t.expect(digest).toBe(approved.digest)
			end)
		end

		for id, planet in Layout.planets do
			t.it(`gives {id} all that the services look for`, function()
				for _, tag in { "LandingPad", "Merchant", "Arena", "SummonDevice" } do
					t.expect(#tagged(tag, id)).toBe(1)
				end
				t.expect(#tagged("PlanetRim", id)).toBe(8)
				t.expect(#tagged("HiddenSpot", id)).toBe(3)
				t.expect(#tagged("Chest", id)).toBe(3 + #planet.regions)
				t.expect(#tagged("PlanetGate", id)).toBe(1)
				t.expect(#tagged("EnergyNode", id)).toBe(#planet.nodes.energy)
				local minerals = {}
				for _, node in tagged("OreNode", id) do
					local mineral = node:GetAttribute("MineralId")
					minerals[mineral] = (minerals[mineral] or 0) + 1
				end
				for tier, mineral in Catalog.planets[id].minerals do
					local outside = 0
					for _, region in planet.regions do
						outside += #(region.nodes[tier] or {})
					end
					t.expect(minerals[mineral] >= #planet.nodes[tier] + outside).toBe(true)
				end
			end)

			-- the first two are what they are; a new one has at most MOST_PARTS
			if not APPROVED[id] then
				t.it(`builds {id} from few enough parts`, function()
					t.expect(heartland(id) <= MOST_PARTS).toBe(true)
				end)
			end
		end
	end)
end
