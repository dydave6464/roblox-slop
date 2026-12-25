-- The hollows of the planets (geodes, arches, halls, tunnels) as tests for a point, as the engine draws them.
local roblox = require("@lune/roblox")

local Layout = require("../../src/shared/Layout")
local Outlands = require("../../src/shared/Outlands")
local terrain = require("./terrain")

local SKIN = 2 -- the engine draws rock so much larger than it is filled in, and air so much smaller
local AIR = roblox.Enum.Material.Air

-- The fills as tests for a point in plain numbers: { inside(x, y, z), solid, x, z, reach }.
local function shapesOf(fills)
	local out = {}
	for _, fill in fills do
		local kind, at, solid = fill[1], fill[2], fill[#fill] ~= AIR
		local grow = if solid then SKIN else -SKIN
		if kind == "FillBall" then
			local x0, y0, z0, r = at.X, at.Y, at.Z, fill[3] + grow
			table.insert(out, { solid = solid, x = x0, z = z0, reach = r, inside = function(x, y, z)
				return (x - x0) ^ 2 + (y - y0) ^ 2 + (z - z0) ^ 2 < r * r
			end })
		else
			local x0, y0, z0, xx, yx, zx, xy, yy, zy, xz, yz, zz = at:GetComponents()
			local block = kind == "FillBlock"
			local a, b, c = 0, 0, 0
			if block then
				a, b, c = fill[3].X / 2 + grow, fill[3].Y / 2 + grow, fill[3].Z / 2 + grow
			else
				a, b, c = fill[4] + grow, fill[3] / 2 + grow, fill[4] + grow
			end
			table.insert(out, { solid = solid, x = x0, z = z0, reach = math.sqrt(a * a + b * b + c * c), inside = function(x, y, z)
				local dx, dy, dz = x - x0, y - y0, z - z0
				local lx, ly, lz = dx * xx + dy * xy + dz * xz, dx * yx + dy * yy + dz * yz, dx * zx + dy * zy + dz * zz
				if math.abs(ly) >= b then
					return false
				end
				return if block then math.abs(lx) < a and math.abs(lz) < c else lx * lx + lz * lz < a * a
			end })
		end
	end
	return out
end

-- The shapes that make the stamps of a planet, without the rock that hangs below its rim.
local known = {}
local function shapesFor(id: string)
	if known[id] then
		return known[id]
	end
	local P, stamps = Layout.planets[id], Outlands.stamps(id)
	local g = terrain.load({ only = { id }, simple = true })
	g.Ground.write(g.terrain, id, function() end)
	local shapes = shapesOf(g.fills)
	for n = #shapes, 1, -1 do
		local shape, own = shapes[n], false
		for _, stamp in stamps do
			for _, p in stamp.arch or stamp.tunnel or { stamp.ball or stamp.hall or stamp.shaft } do
				own = own or math.sqrt((shape.x - P.center.x - p[1]) ^ 2 + (shape.z - P.center.z - p[3]) ^ 2) < math.max(shape.reach, 20)
			end
		end
		if not own then
			table.remove(shapes, n)
		end
	end
	known[id] = shapes
	return shapes
end

-- Is there rock of the planet at a world x, y, z? The ground is as deep as anybody gets.
local function solidOn(id: string)
	local shapes = shapesFor(id)
	return function(x: number, y: number, z: number): boolean
		local solid = y < Layout.groundHeight(id, x, z)
		for _, shape in shapes do
			if (x - shape.x) ^ 2 + (z - shape.z) ^ 2 < shape.reach ^ 2 and shape.solid ~= solid and shape.inside(x, y, z) then
				solid = shape.solid
			end
		end
		return solid
	end
end

return { shapesFor = shapesFor, solidOn = solidOn }
