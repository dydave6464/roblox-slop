-- How much of a player's picture the marks of an attack colour: 0 none of it, 1 all of it to the full. They are
-- see-through parts on a flat floor, drawn from outside only: one round the camera cannot be seen.
local Redness = {}

local HALF = math.tan(math.rad(35)) -- the camera's 70 degrees from top to bottom
local WIDE = 16 / 9
local COLUMNS, ROWS = 16, 9

-- How much of what is behind a part comes through. One of Neon colours far more than its Transparency says: measured
-- in Studio on the floors of all five arenas, at 0.6 it is as good as solid, at 0.8 half, at 0.9 a quarter. In the light
-- World sets, 2.1 to 2.8 times between 0.8 and 0.85, by the floor.
local GLOW = 2.5
function Redness.through(part): number
	return if part.Material.Name == "Neon" then math.max(1 - GLOW * (1 - part.Transparency), 0) else part.Transparency
end

-- Where a ray enters a convex part: how far out in lengths of `d`; nil when it misses or begins inside.
-- The part is told in its own measures, from -0.5 to 0.5 each way.
local function enters(shape: string, ox, oy, oz, dx, dy, dz): number?
	local from, to = 0, math.huge
	local outside = false
	local function plane(at: number, by: number, limit: number): boolean -- inside where at + by * t <= limit
		if at > limit then
			outside = true
		end
		if math.abs(by) < 1e-9 then
			return at <= limit
		end
		local t = (limit - at) / by
		if by < 0 then
			from = math.max(from, t)
		else
			to = math.min(to, t)
		end
		return from <= to
	end
	if not (plane(ox, dx, 0.5) and plane(-ox, -dx, 0.5)) then
		return nil
	end
	if shape == "cylinder" then -- its axis is its X
		local a, b, c = dy * dy + dz * dz, oy * dy + oz * dz, oy * oy + oz * oz - 0.25
		outside = outside or c > 0
		local root = b * b - a * c
		if a < 1e-12 then
			return if outside and c <= 0 then from else nil
		elseif root < 0 then
			return nil
		end
		from, to = math.max(from, (-b - math.sqrt(root)) / a), math.min(to, (-b + math.sqrt(root)) / a)
		return if outside and from <= to then from else nil
	end
	if not (plane(oy, dy, 0.5) and plane(-oy, -dy, 0.5) and plane(oz, dz, 0.5) and plane(-oz, -dz, 0.5)) then
		return nil
	end
	if shape == "wedge" and not plane(oy - oz, dy - dz, 0) then -- solid at its bottom and its back
		return nil
	end
	return if outside then from else nil
end

-- parts: those that count; view: the camera's CFrame; floor: the height nothing is seen through.
function Redness.of(parts: { any }, view, floor: number): number
	local eye, right, up, look = view.Position, view.RightVector, view.UpVector, view.LookVector
	local list = {}
	for _, p in parts do
		if p.Transparency < 1 then
			local at, size = p.CFrame:PointToObjectSpace(eye), p.Size
			local function own(v)
				local o = p.CFrame:VectorToObjectSpace(v)
				return { o.X / size.X, o.Y / size.Y, o.Z / size.Z }
			end
			table.insert(list, {
				shape = if p.ClassName == "WedgePart" then "wedge" elseif p.Shape and p.Shape.Name == "Cylinder" then "cylinder" else "block",
				x = at.X / size.X, y = at.Y / size.Y, z = at.Z / size.Z,
				right = own(right), up = own(up), look = own(look), through = Redness.through(p),
			})
		end
	end
	local sum = 0
	for column = 1, COLUMNS do
		local a = ((column - 0.5) / COLUMNS * 2 - 1) * WIDE * HALF
		for row = 1, ROWS do
			local b = ((row - 0.5) / ROWS * 2 - 1) * HALF
			local down = look.Y + right.Y * a + up.Y * b
			local ends = if down < 0 and eye.Y > floor then (floor - eye.Y) / down else math.huge
			local through = 1
			for _, p in list do
				local r, u, l = p.right, p.up, p.look
				local t = enters(p.shape, p.x, p.y, p.z, l[1] + r[1] * a + u[1] * b, l[2] + r[2] * a + u[2] * b, l[3] + r[3] * a + u[3] * b)
				if t and t < ends then
					through *= p.through
				end
			end
			sum += 1 - through
		end
	end
	return sum / (COLUMNS * ROWS)
end

return Redness
