-- The slide of the outlands (RegionBuilder.slide): a floor without a gap in its bends, walls that meet there and
-- none that stands in the way.
local roblox = require("@lune/roblox")
local World = require("./helpers/world")

local V3 = roblox.Vector3
local WIDTH = 9

-- a way down with bends of `degrees`, in turns to the right and to the left (or all to one side)
local function way(degrees: number, oneSide: boolean?)
	local points, at, heading = { V3.new(0, 60, 0) }, V3.new(0, 60, 0), 0
	for i = 1, 6 do
		at += V3.new(math.sin(heading) * 14, -7, -math.cos(heading) * 14)
		table.insert(points, at)
		heading += math.rad(degrees) * (if oneSide or i % 2 == 1 then 1 else -1)
	end
	return points
end

return function(t)
	local world = World.build()
	local kit = world.load("RegionBuilder")

	local function build(points)
		local parent = roblox.Instance.new("Folder")
		kit.slide(parent, points, WIDTH, 30, roblox.Color3.new(1, 1, 1), roblox.Enum.Material.Glass)
		local floors, walls = {}, {}
		for _, one in parent:GetChildren() do
			table.insert(if one.Name == "Slide" then floors else walls, one)
		end
		return floors, walls
	end

	-- does one of the parts lie over or under this place, seen from above?
	local function covers(parts, x: number, z: number): boolean
		for _, one in parts do
			local up, on = one.CFrame.UpVector, one.CFrame.Position
			local y = on.Y - ((x - on.X) * up.X + (z - on.Z) * up.Z) / up.Y
			local p = one.CFrame:PointToObjectSpace(V3.new(x, y, z))
			if math.abs(p.X) <= one.Size.X / 2 + 0.01 and math.abs(p.Z) <= one.Size.Z / 2 + 0.01 then
				return true
			end
		end
		return false
	end

	-- Calls `check(x, z, side, bend, past)` on the line where the two pieces of a bend meet and beside it on both;
	-- `past`: beyond that line, on the inner side of the bend, where the piece has ended.
	local function acrossBends(points, sides, check)
		for i = 2, #points - 1 do
			local a, b = (points[i] - points[i - 1]) * V3.new(1, 0, 1), (points[i + 1] - points[i]) * V3.new(1, 0, 1)
			a, b = a.Unit, b.Unit
			local bisector = (a + b).Unit
			local across = V3.new(-bisector.Z, 0, bisector.X)
			local wide = 1 / math.max(across:Dot(V3.new(-a.Z, 0, a.X)), 0.1) -- the line through the bend is longer than the slide is wide
			for _, side in sides do
				check(points[i].X + across.X * side * wide, points[i].Z + across.Z * side * wide, side, i, false)
				local inner = (a.X * b.Z - a.Z * b.X) * side > 0
				local cut = math.abs(side) * math.sqrt(math.max(wide * wide - 1, 0))
				for back = 1, 3 do -- and along the two pieces beside it
					local along = if back % 2 == 0 then a * -back else b * back
					local n = if back % 2 == 0 then V3.new(-a.Z, 0, a.X) else V3.new(-b.Z, 0, b.X)
					check(points[i].X + along.X + n.X * side, points[i].Z + along.Z + n.Z * side, side, i, inner and back < cut)
				end
			end
		end
	end

	t.describe("The slide of the outlands", function()
		for _, degrees in { 0, 15, 42, 75 } do
			for _, oneSide in { false, true } do
				local name = string.format("bends of %d degrees%s", degrees, if oneSide then ", all to the right" else "")
				local points = way(degrees, oneSide)
				if oneSide and degrees == 75 then
					continue -- it would run into itself
				end
				local floors, walls = build(points)

				t.it("has no gap in its floor: " .. name, function()
					local gaps = {}
					acrossBends(points, { -4.4, -3, -1.5, 0, 1.5, 3, 4.4 }, function(x, z, side, i)
						if not covers(floors, x, z) then
							table.insert(gaps, string.format("bend %d, side %.1f", i, side))
						end
					end)
					t.expect(table.concat(gaps, " | ")).toBe("")
				end)

				t.it("has walls that meet and leave the way free: " .. name, function()
					local wrong = {}
					acrossBends(points, { -4.5, 4.5 }, function(x, z, side, i, past)
						if not past and not covers(walls, x, z) then
							table.insert(wrong, string.format("bend %d, side %.1f: open", i, side))
						end
					end)
					acrossBends(points, { -3.2, 0, 3.2 }, function(x, z, side, i, past)
						if not past and covers(walls, x, z) then
							table.insert(wrong, string.format("bend %d, side %.1f: in the way", i, side))
						end
					end)
					t.expect(table.concat(wrong, " | ")).toBe("")
				end)
			end
		end

		t.it("keeps its pieces: a conveyor and two walls each, that carry on along the way", function()
			local points = way(30)
			local floors, walls = build(points)
			t.expect(#floors).toBe(#points - 1)
			t.expect(#walls).toBe(2 * (#points - 1))
			for i, one in floors do
				local d = (points[i + 1] - points[i]).Unit
				t.expect(one.AssemblyLinearVelocity:Dot(d)).toBeCloseTo(30, 0.01)
			end
		end)

		t.it("tells every client how fast each floor carries: its velocity does not come along when it is streamed in", function()
			local floors, walls = build(way(30))
			for _, one in floors do
				t.expect(one:GetAttribute("Speed")).toBe(30)
				t.expect(table.find(world.tags.Slide, one) ~= nil).toBe(true)
			end
			for _, one in walls do
				t.expect(table.find(world.tags.Slide, one)).toBeNil()
			end
		end)
	end)
end
