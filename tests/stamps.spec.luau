-- What is no height in the ground: the geodes, arches, halls and tunnels. There the ground is on purpose not where
-- Layout.groundHeight has it (the floor of Crystal's great shell lies up to 30 studs lower, a geode's wall stands 40 above).
-- So it is looked at as it is drawn: never a hole one falls through, and never a pit one cannot walk out of.
local roblox = require("@lune/roblox")

local FarShape = require("../src/shared/FarShape")
local Layout = require("../src/shared/Layout")
local Outlands = require("../src/shared/Outlands")
local stamped = require("./helpers/stamped")
local terrain = require("./helpers/terrain")

local VOXEL, SLICE = terrain.VOXEL, terrain.SLICE
local BODY, CLIMB = 5.5, 6 -- the room a player needs; how much higher the next place, 4 studs on, may lie (a jump is 7)
local AIR = roblox.Enum.Material.Air

local shapesFor = stamped.shapesFor

return function(t)
	t.describe("Geodes, arches, halls and tunnels", function()
		for id, P in Layout.planets do
			local stamps = Outlands.stamps(id)
			if #stamps == 0 then
				continue
			end
			t.it(`leave ground under everybody on {id}, and a way out`, function()
				local O, relief = P.center, P.relief
				local shapes = shapesFor(id)
				t.expect(#shapes >= #stamps).toBe(true)
				local real, size = terrain.load(), SLICE * VOXEL
				local bottoms = {} -- how deep the crust goes, by slice
				local function bottomAt(wx, wz)
					local key = `{wx // size} {wz // size}`
					if bottoms[key] == nil then
						local slice = real.Ground.slice(id, wx // size * SLICE, wz // size * SLICE)
						bottoms[key] = if slice then { slice.min.Y, slice } else false
					end
					return bottoms[key]
				end
				-- the places in and round the stamps: columns[i][k] = { floors }, from the top; nil = away from them
				local columns, edge, all, holes = {}, {}, 0, {} -- edge[floors] = true where no stamp is any more
				local function near(x, z, more)
					local found = {}
					for _, shape in shapes do
						if (x - shape.x) ^ 2 + (z - shape.z) ^ 2 < (shape.reach + more) ^ 2 then
							table.insert(found, shape)
						end
					end
					return found
				end
				local function look(i, k)
					local x, z = i * VOXEL + VOXEL / 2, k * VOXEL + VOXEL / 2
					local round = near(x, z, 3 * VOXEL)
					if #round == 0 or relief.inside(x - O.x, z - O.z) < 12 then
						return nil
					end
					all += 1
					local crust, h = bottomAt(x, z), P.groundY + relief.height(x - O.x, z - O.z)
					local under, top = near(x, z, 0), h
					for _, shape in under do
						top = math.max(top, h + 140)
					end
					local low = if crust then crust[1] + VOXEL else h -- its lowest voxel may be half full
					local floors, room, solid = {}, math.huge, false
					edge[floors] = #under == 0
					for y = math.ceil(top), math.min(low, h) - 60, -1 do
						local now = y < h and y > low
						for _, shape in under do
							if shape.inside(x, y, z) then
								now = shape.solid
							end
						end
						if now and not solid then
							table.insert(floors, { y = y, room = room, i = i, k = k })
						elseif solid and not now then
							room = y -- the ceiling over what comes below
						end
						solid = now
					end
					if #floors == 0 then
						table.insert(holes, `{x - O.x} {z - O.z}`)
					end
					for n = #floors, 1, -1 do
						local floor = floors[n]
						floor.sky = floor.room == math.huge
						if not floor.sky and floor.room - floor.y < BODY then
							table.remove(floors, n)
						end
					end
					return floors
				end
				for _, shape in shapes do
					local reach = shape.reach + 3 * VOXEL
					for i = (shape.x - reach) // VOXEL, (shape.x + reach) // VOXEL do
						columns[i] = columns[i] or {}
						for k = (shape.z - reach) // VOXEL, (shape.z + reach) // VOXEL do
							if columns[i][k] == nil then
								columns[i][k] = look(i, k) or false
							end
						end
					end
				end
				t.expect(all > 1000).toBe(true)
				t.expect(holes).toEqual({})

				local function passes(from, to) -- may one go from here to there?
					return to.y - from.y <= CLIMB and math.min(from.room, to.room) - math.max(from.y, to.y) >= BODY
				end
				-- all that is joined to `list`: by ways that lead there (back), or from there
				local function spread(list, mark, back)
					while #list > 0 do
						local here = table.remove(list)
						for _, step in { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } } do
							local row = columns[here.i + step[1]]
							for _, there in row and row[here.k + step[2]] or {} do
								if not there[mark] and (if back then passes(there, here) else passes(here, there)) then
									there[mark] = true
									table.insert(list, there)
								end
							end
						end
					end
				end
				local out, reached = {}, {}
				for _, row in columns do
					for _, floors in row do
						for _, floor in floors or {} do
							if edge[floors] then
								floor.free = true
								table.insert(out, floor)
							end
							if floor.sky then
								floor.met = true
								table.insert(reached, floor)
							end
						end
					end
				end
				spread(out, "free", true)
				spread(reached, "met", false)
				local caught, some, dug = 0, {}, 0
				for _, row in columns do
					for _, floors in row do
						for _, floor in floors or {} do
							if floor.met and not floor.free then
								caught += 1
								some[#some + 1] = if #some < 6 then `{floor.i * VOXEL + 2 - O.x} {floor.y - P.groundY} {floor.k * VOXEL + 2 - O.z}` else nil
							end
							if floor.met and floor.y - P.groundY < relief.height(floor.i * VOXEL + 2 - O.x, floor.k * VOXEL + 2 - O.z) - 3 then
								dug += 1
							end
						end
					end
				end
				t.expect({ caught, some }).toEqual({ 0, {} })
				local hollow = false -- a planet may have stamps of solid rock only
				for _, shape in shapes do
					hollow = hollow or not shape.solid
				end
				if hollow then
					t.expect(dug > 100).toBe(true) -- else this says nothing
				end
			end)

			t.it(`have no sheet of the far land hanging in them on {id}`, function()
				-- at the lowest graphics level a patch of the net shows also where one stands, if it reaches far
				local shapes, hung, looked = shapesFor(id), {}, 0
				for _, patch in FarShape.build(P, id) do
					local function corner(i)
						local c = (patch.triangles[i] - 1) * 3
						return patch.corners[c + 1], patch.corners[c + 2], patch.corners[c + 3]
					end
					for i = 1, #patch.triangles, 3 do
						local xa, ya, za = corner(i)
						local xb, yb, zb = corner(i + 1)
						local xc, yc, zc = corner(i + 2)
						local whole = (zb - zc) * (xa - xc) + (xc - xb) * (za - zc)
						if math.abs(whole) < 1 then
							continue
						end
						local round, hollow, x0, x1, z0, z1 = {}, {}, math.huge, -math.huge, math.huge, -math.huge -- and where something is dug
						for _, shape in shapes do
							local x, z, r = shape.x - P.center.x, shape.z - P.center.z, shape.reach
							if x + r > math.min(xa, xb, xc) and x - r < math.max(xa, xb, xc) and z + r > math.min(za, zb, zc) and z - r < math.max(za, zb, zc) then
								table.insert(round, shape)
								if not shape.solid then
									table.insert(hollow, shape)
									x0, x1, z0, z1 = math.min(x0, x - r), math.max(x1, x + r), math.min(z0, z - r), math.max(z1, z + r)
								end
							end
						end
						local step = 2.3
						for x = math.max(x0, math.min(xa, xb, xc)), math.min(x1, math.max(xa, xb, xc)), step do
							for z = math.max(z0, math.min(za, zb, zc)), math.min(z1, math.max(za, zb, zc)), step do
								local u, v = ((zb - zc) * (x - xc) + (xc - xb) * (z - zc)) / whole, ((zc - za) * (x - xc) + (xa - xc) * (z - zc)) / whole
								if u < 0 or v < 0 or u + v > 1 then
									continue
								end
								local y, dug = ya * u + yb * v + yc * (1 - u - v), false
								for _, shape in hollow do
									dug = dug or shape.inside(P.center.x + x, P.groundY + y, P.center.z + z)
								end
								for _, shape in if dug then round else {} do
									if shape.inside(P.center.x + x, P.groundY + y, P.center.z + z) then
										dug = not shape.solid
									end
								end
								looked += 1
								if dug and y < P.relief.height(x, z) then
									table.insert(hung, `{math.round(x)} {math.round(y)} {math.round(z)}{if patch.under then " (the rock below)" else ""}`)
								end
							end
						end
					end
				end
				if #hung > 0 then
					error(`{#hung} of {looked} places hang in a hollow, such as {table.concat(hung, "; ", 1, math.min(8, #hung))}`, 0)
				end
			end)
		end
	end)
end
