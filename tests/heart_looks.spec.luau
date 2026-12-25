-- What decorates the heartlands (Decor<Planet>, SpotBuilder) and the Energy Crystal: shapes melted from many pieces
-- (HeartShapes, ShapeKit) in place of plain blocks, bars, balls and cylinders, and no more parts than there were.
local roblox = require("@lune/roblox")

local Engine = require("./helpers/engine")
local Hollow = require("./helpers/hollow")
local Layout = require("../src/shared/Layout")
local World = require("./helpers/world")

-- parts before the shapes: in the decoration, and in the whole heartland
local BEFORE = {
	crystal = { 344, 891 },
	volcanic = { 338, 885 },
	frozen = { 218, 774 },
	toxic = { 187, 743 },
	celestial = { 227, 774 },
}
local MOST_CRYSTAL_NEAR = 1020 -- within 600 studs of any place of the first planet, its outlands with it; it was 1238
local MOST_LAMPS = 14
local FLAT = 1.4 -- studs: a floor, a lake, a line on the ground may be a plain disc or strip
local OVER_HEADS = 14
local SLACK = 1 -- studs so near may a leaning crystal come to a way or a place that is kept free
local LARGE = 6 -- higher than anybody
local ENERGY_ROOM = Layout.nodeRadius.common -- its places are scattered with the common minerals'
-- what is a plain part on purpose: everything of the volcano
local function approved(part): boolean
	return part:FindFirstAncestor("Volcano") ~= nil
end

return function(t)
	local w = World.build()

	local function partsOf(root)
		local list = {}
		for _, d in root:GetDescendants() do
			if d:IsA("BasePart") and World.isDrawn(d) then
				table.insert(list, d)
			end
		end
		return list
	end
	local function extent(part): number
		local low, high = math.huge, -math.huge
		for _, at in World.placesOf(part) do
			low, high = math.min(low, at.Y), math.max(high, at.Y)
		end
		return high - low
	end

	for id, planet in Layout.planets do
		t.describe(`The decoration of the {id} planet's heartland`, function()
			local region = w.root[id]
			local decor = partsOf(region.Decor)

			t.it("stands no plain block, bar, ball or cylinder about", function()
				for _, part in decor do
					if part.Transparency < 1 and not approved(part) and part:GetAttribute("Melted") == nil and part.Name ~= "Step" then
						t.expect(if extent(part) <= FLAT then "flat" else `{part.Name} {part.Size}`).toBe("flat")
					end
				end
			end)

			t.it("costs no more parts and lights than before", function()
				t.expect(#decor <= BEFORE[id][1]).toBe(true)
				local heart = World.partCount(region) - World.partCount(region.Landmass) - (if region:FindFirstChild("Outlands") then World.partCount(region.Outlands) else 0)
				t.expect(if heart <= BEFORE[id][2] then "no more" else heart).toBe("no more")
				local lamps = 0
				for _, d in region.Decor:GetDescendants() do
					if d:IsA("PointLight") and not approved(d) then
						lamps += 1
					end
				end
				t.expect(if lamps <= MOST_LAMPS then "few" else lamps).toBe("few")
			end)

			t.it("is solid where it is large, throws shadows only there, and leaves the ways and the field free", function()
				local mark = planet.landmark
				for _, part in decor do
					if part:GetAttribute("Melted") == nil or approved(part) then
						continue
					end
					local high = extent(part)
					if part.Material.Name == "Neon" then
						t.expect(part.CanCollide or part.CanQuery or part.CastShadow).toBe(false)
					elseif part.CastShadow then
						t.expect(if part.CanCollide and high > LARGE then "large" else `{part.Name} {part.Material.Name} {high} high`).toBe("large")
					end
					t.expect(part.CanTouch).toBe(false)
					if part.CanCollide then
						for _, at in World.placesOf(part) do
							if at.Y < planet.groundY + OVER_HEADS then
								local fromMark = math.sqrt((at.X - mark.pos.x) ^ 2 + (at.Z - mark.pos.z) ^ 2)
								local free = fromMark <= mark.radius + 4 or Layout.isClear(id, at.X, at.Z, -SLACK)
								t.expect(if free then "free" else `{part.Name} at {at.X - planet.center.x}, {at.Z - planet.center.z}`).toBe("free")
							end
						end
					end
				end
			end)
		end)

		t.describe(`The hidden deposit of the {id} planet`, function()
			t.it("is ringed by leaning shapes, open toward the rim, with room for the chest", function()
				local spot = planet.spots.deposit
				local ring, sparks = 0, 0
				for _, part in partsOf(w.root[id].Spot_deposit) do
					if part.Parent ~= w.root[id].Spot_deposit or part:GetAttribute("Melted") == nil then
						continue
					end
					if part.CanCollide then
						ring += 1
						t.expect(extent(part) > 18).toBe(true)
						for _, at in World.placesOf(part) do
							if at.Y < planet.groundY + 8 then
								t.expect(math.sqrt((at.X - spot.center.x) ^ 2 + (at.Z - spot.center.z) ^ 2) > 12).toBe(true)
							end
						end
					elseif math.sqrt((part.CFrame.X - spot.center.x) ^ 2 + (part.CFrame.Z - spot.center.z) ^ 2) < 8 and extent(part) > 1 then
						sparks += 1
					end
				end
				t.expect(ring >= 7 and ring <= 11).toBe(true)
				t.expect(sparks).toBe(5)
			end)
		end)
	end

	t.describe("The rock of the cave and before the laboratory", function()
		t.it("is broken rock, leaves the cave's room free and hides the laboratory's door, with a way round it", function()
			for id, planet in Layout.planets do
				local function rockOf(name)
					local spot, group = planet.spots[name], w.root[id][`Spot_{name}`]
					local right = roblox.Vector3.new(spot.right.x, 0, spot.right.z)
					local base = roblox.CFrame.fromMatrix(roblox.Vector3.new(spot.center.x, planet.groundY, spot.center.z), right, roblox.Vector3.yAxis)
					local list = {}
					for _, at in World.placesOf(group.Rock) do
						table.insert(list, base:PointToObjectSpace(at))
					end
					for _, d in group:GetDescendants() do
						t.expect(d:IsA("SpecialMesh") and d.Parent.Transparency < 1 and d.Parent.Parent == group).toBe(false)
					end
					return list, group.Rock.CanCollide
				end
				local cave, solid = rockOf("cave")
				t.expect(solid).toBe(false)
				for _, at in cave do
					local within = math.abs(at.X) < 9.8 and at.Z > -8.5 and at.Z < 16 and at.Y < 11
					t.expect(if within then `{at}` else "free").toBe("free")
				end
				local lab, stops = rockOf("lab")
				t.expect(stops).toBe(true)
				local before = 0
				for _, at in lab do
					before += if at.X > 4 and at.X < 10 and at.Y > 4 then 1 else 0
					-- none in the room; the way in is through the gap left of the rock before the door, and along behind it
					t.expect(at.Z < -9.25).toBe(true)
					local inTheWay = at.Y < 7 and ((at.X > -2 and at.X < 2) or (at.X > 2 and at.X < 10 and at.Z > -16.2))
					t.expect(if inTheWay then `{at}` else "free").toBe("free")
				end
				t.expect(before > 0).toBe(true)
			end
		end)
	end)

	t.describe("The first planet", function()
		t.it("has at most so many parts near any place, with its outlands", function()
			local centre, all = Layout.planets.crystal.center, {}
			for _, part in partsOf(w.root.crystal) do
				table.insert(all, { part.CFrame.X - centre.x, part.CFrame.Z - centre.z })
			end
			local most = 0
			for x = -800, 800, 100 do
				for z = -800, 800, 100 do
					local near = 0
					for _, at in all do
						near += if (at[1] - x) ^ 2 + (at[2] - z) ^ 2 < 600 ^ 2 then 1 else 0
					end
					most = math.max(most, near)
				end
			end
			t.expect(if most <= MOST_CRYSTAL_NEAR then "few" else most).toBe("few")
		end)
	end)

	t.describe("What decorates the ground", function()
		t.it("lies over the foot of no mineral", function()
			for id, planet in Layout.planets do
				local nodes = {}
				for tier, list in planet.nodes do
					for _, node in list do
						table.insert(nodes, { node.x, node.z, (Layout.nodeRadius[tier] or ENERGY_ROOM) * 0.8 })
					end
				end
				for _, part in partsOf(w.root[id].Decor) do
					if part:GetAttribute("Melted") == nil then
						continue
					end
					for _, piece in World.piecesOf(part) do
						local half = piece.size / 2
						local top = 0
						for _, corner in World.cornersOf(piece.class, piece.size, false) do
							top = math.max(top, (piece.cf * corner).Y - planet.groundY)
						end
						if piece.cf.Position.Y - planet.groundY > OVER_HEADS or top < 1 then
							continue -- over the heads, or no higher than a leaf on the water
						end
						for _, node in nodes do
							local at = piece.cf:PointToObjectSpace(roblox.Vector3.new(node[1], piece.cf.Position.Y, node[2]))
							local x, y, z = math.max(0, math.abs(at.X) - half.X), math.max(0, math.abs(at.Y) - half.Y), math.max(0, math.abs(at.Z) - half.Z)
							t.expect(if x * x + y * y + z * z >= node[3] ^ 2 then "free" else `{id} {part.Name} {part.Material.Name} {top} high over {node[1] - planet.center.x}, {node[2] - planet.center.z}`).toBe("free")
						end
					end
				end
			end
		end)

		t.it("holds nobody who falls between crystals that stand close on the first planet, and jumps 7 studs", function()
			local planet, solids = Layout.planets.crystal, {}
			for _, part in partsOf(w.root.crystal.Decor) do
				if part.CanCollide then
					local one = { pieces = {}, low = nil, high = nil }
					for _, piece in World.piecesOf(part) do
						table.insert(one.pieces, { CFrame = piece.cf, Size = piece.size, kind = if piece.shape == "Ball" or piece.shape == "Cylinder" then piece.shape else piece.class })
					end
					for _, at in World.placesOf(part) do
						one.low, one.high = if one.low then one.low:Min(at) else at, if one.high then one.high:Max(at) else at
					end
					table.insert(solids, one)
				end
			end
			local looked = 0
			for _, one in solids do
				-- where two clusters touch, and where one leans low
				local near = false
				for _, spot in { { 31, 212 }, { -137, -135 } } do
					local x, z = planet.center.x + spot[1], planet.center.z + spot[2]
					near = near or (x > one.low.X - 2 and x < one.high.X + 2 and z > one.low.Z - 2 and z < one.high.Z + 2)
				end
				if not near then
					continue
				end
				looked += 1
				local from = { math.floor(one.low.X) - 4, planet.groundY + 0.5, math.floor(one.low.Z) - 4 }
				local to = { one.high.X + 4, math.min(one.high.Y, planet.groundY + 60) + 7, one.high.Z + 4 }
				local pieces = {}
				for _, other in solids do
					if other.low.X < to[1] and other.high.X > from[1] and other.low.Z < to[3] and other.high.Z > from[3] then
						table.move(other.pieces, 1, #other.pieces, #pieces + 1, pieces)
					end
				end
				local grid = Hollow.new(Hollow.inside, from, to)
				t.expect(#grid.pits(grid.fits(grid.filled(pieces)), 7)).toBe(0)
			end
			t.expect(looked >= 2).toBe(true)
			-- the measure finds a well of four walls, and not one that is low
			for high, held in { [12] = true, [5] = false } do
				local walls = {}
				for i = 0, 3 do
					table.insert(walls, { CFrame = roblox.CFrame.Angles(0, i * math.pi / 2, 0) * roblox.CFrame.new(5, high / 2, 0), Size = roblox.Vector3.new(2, high, 12), kind = "Part" })
				end
				local grid = Hollow.new(Hollow.inside, { -12, 0.5, -12 }, { 12, 30, 12 })
				t.expect(#grid.pits(grid.fits(grid.filled(walls)), 7) > 0).toBe(held)
			end
		end)
	end)

	t.describe("The time until the shapes stand", function()
		local function playerAt(position, velocity)
			local root = { Position = position, AssemblyLinearVelocity = velocity or roblox.Vector3.zero }
			return { Character = { FindFirstChild = function(_, name)
				return if name == "HumanoidRootPart" then root else nil
			end }, root = root }
		end
		local function centreOf(id)
			local c = Layout.planets[id].center
			return roblox.Vector3.new(c.x, c.y, c.z)
		end
		-- the planets in the order in which their decoration was whole
		local function orderFor(players)
			local threads, left = {}, {}
			local world = World.build({ UnionAsync = function(...)
				table.insert(threads, coroutine.running())
				coroutine.yield()
				return World.geometry.UnionAsync(...)
			end }, players)
			for id in Layout.planets do
				left[id] = #w.root[id].Decor:GetChildren()
			end
			local order = {}
			while threads[1] do
				coroutine.resume(table.remove(threads, 1))
				for id, wanted in left do
					if #world.root[id].Decor:GetChildren() == wanted then
						left[id] = nil
						table.insert(order, id)
					end
				end
			end
			return order
		end

		t.it("is shortest on the first planet, then on the one where somebody is or flies to", function()
			local from, to = centreOf("crystal"), centreOf("toxic")
			local flies = playerAt(from:Lerp(to, 0.4), (to - from).Unit * 900) -- still nearer to where he comes from
			local order = orderFor({ flies, playerAt(centreOf("celestial")) })
			t.expect(`{order[1]} {order[2]} {order[3]}`).toBe("crystal celestial toxic")
			t.expect(#order).toBe(5)
		end)

		t.it("shuts nobody in: a shape that comes where somebody stands is solid only once he is gone", function()
			local players = {}
			local mark = Layout.planets.crystal.landmark.pos
			players[1] = playerAt(roblox.Vector3.new(mark.x, mark.y + 3, mark.z))
			Engine.within = { "his arm" }
			local world = World.build(nil, players)
			local function solidAt()
				local list = {}
				for _, part in world.root.crystal.Decor:GetChildren() do
					if part.Name == "Shape" then
						local far = math.sqrt((part.CFrame.X - mark.x) ^ 2 + (part.CFrame.Z - mark.z) ^ 2)
						table.insert(list, { part.CanCollide, far < 12, part.CastShadow })
					end
				end
				return list
			end
			local held = 0
			for _, one in solidAt() do
				held += if one[1] then 0 else 1
				t.expect(one[1] or one[2]).toBe(true) -- the others are solid at once
				t.expect(one[3]).toBe(true)
			end
			t.expect(held).toBe(1)
			world.later(1)
			t.expect(#world.root.crystal.Decor:GetChildren() > 0).toBe(true)
			for _, one in solidAt() do
				t.expect(one[1]).toBe(not one[2])
			end
			Engine.within = {}
			world.later(1)
			for _, one in solidAt() do
				t.expect(one[1]).toBe(true)
			end
		end)

		t.it("ends with plain pieces in place of the large ones, and plain Energy Crystals, if the engine melts none", function()
			local plain = World.build({ UnionAsync = function()
				error("not here")
			end })
			for _ = 1, 8 do -- every try, and what waits behind it
				plain.later(1e6)
			end
			for _, node in plain.tags.EnergyNode do -- they are plain posts
				t.expect({ node.Transparency, node.CanCollide, node:FindFirstChild("Shape") == nil }).toEqual({ 0, true, true })
			end
			for id, planet in Layout.planets do
				local tall, count = 0, 0
				for _, part in partsOf(plain.root[id].Decor) do
					if approved(part) then
						continue
					end
					count += 1
					if part.CanCollide and extent(part) > 8 then
						tall += 1
						t.expect({ part.Anchored, part.CanTouch }).toEqual({ true, false })
						local mark = planet.landmark
						for _, at in World.placesOf(part) do
							if at.Y < planet.groundY + OVER_HEADS then
								local fromMark = math.sqrt((at.X - mark.pos.x) ^ 2 + (at.Z - mark.pos.z) ^ 2)
								t.expect(fromMark <= mark.radius + 4 or Layout.isClear(id, at.X, at.Z, -SLACK)).toBe(true)
							end
						end
					end
				end
				t.expect(if tall >= 20 then "enough" else `{id} {tall}`).toBe("enough")
				t.expect(if count <= BEFORE[id][1] + 60 then "few" else `{id} {count}`).toBe("few")
			end
		end)
	end)

	t.describe("The Energy Crystal", function()
		t.it("hangs over its claw, higher than anybody, and is clicked by the same unseen post as before", function()
			for _, node in w.tags.EnergyNode do
				t.expect((node.Size - roblox.Vector3.new(8.5, 3.2, 3.2)).Magnitude < 1e-3).toBe(true)
				t.expect({ node.Transparency, node.CanQuery, node.CanCollide, node.CastShadow }).toEqual({ 1, true, false, false })
				t.expect(node:FindFirstChildOfClass("PointLight") ~= nil and node:FindFirstChildOfClass("ParticleEmitter") ~= nil).toBe(true)
				local shape, glow = node:FindFirstChild("Shape"), node:FindFirstChild("Glow")
				t.expect({ shape.CanCollide, shape.CanQuery, glow.CanCollide, glow.CanQuery }).toEqual({ true, true, false, false })
				local high = 0
				for _, at in World.placesOf(shape) do
					high = math.max(high, at.Y - node.CFrame.Y + 4.05)
					local out = math.sqrt((at.X - node.CFrame.X) ^ 2 + (at.Z - node.CFrame.Z) ^ 2)
					t.expect(out <= ENERGY_ROOM).toBe(true)
				end
				t.expect(high > 7 and high < 11).toBe(true)
			end
		end)
	end)
end
