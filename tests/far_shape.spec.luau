-- FarShape: the coarse net over a planet's ground: closed, about as high as the ground and never far above it, in
-- the colours of the ground, small enough for the engine.
local FarShape = require("../src/shared/FarShape")
local Layout = require("../src/shared/Layout")
local Outlands = require("../src/shared/Outlands")
local PlanetLooks = require("../src/shared/PlanetLooks")

local built = {}
for id, P in Layout.planets do
	built[id] = FarShape.build(P, id)
end

local function cornerOf(patch, i: number)
	local c = (patch.triangles[i] - 1) * 3
	return patch.corners[c + 1], patch.corners[c + 2], patch.corners[c + 3]
end

local function placeKey(x, y, z): string
	return `{math.round(x * 100)},{math.round(y * 100)},{math.round(z * 100)}`
end

-- How the net and the rock below it lie to the ground, looked at every 8 studs: how many places, how many of them above
-- the ground, and the worst one in studs.
local function lies(patches, P, field: string)
	local STEP = 8
	local known = {}
	local function groundAt(x, z)
		local key = x * 10000 + z
		if known[key] == nil then
			known[key] = if P.relief.inside(x, z) > 8 then P.relief.height(x, z) else false
		end
		return known[key]
	end
	local count, above, worst, where = 0, 0, -math.huge, ""
	for _, patch in patches do
		local function corner(i)
			local k = patch.triangles[i]
			return patch.corners[k * 3 - 2], if field == "tops" then patch.tops[k] else patch.corners[k * 3 - 1], patch.corners[k * 3]
		end
		for i = 1, #patch.triangles, 3 do
			local xa, ya, za = corner(i)
			local xb, yb, zb = corner(i + 1)
			local xc, yc, zc = corner(i + 2)
			local whole = (zb - zc) * (xa - xc) + (xc - xb) * (za - zc)
			for x = math.ceil(math.min(xa, xb, xc) / STEP) * STEP, if math.abs(whole) > 1 then math.max(xa, xb, xc) else -math.huge, STEP do
				for z = math.ceil(math.min(za, zb, zc) / STEP) * STEP, math.max(za, zb, zc), STEP do
					local u, v = ((zb - zc) * (x - xc) + (xc - xb) * (z - zc)) / whole, ((zc - za) * (x - xc) + (xa - xc) * (z - zc)) / whole
					local ground = if u >= 0 and v >= 0 and u + v <= 1 then groundAt(x, z) else false
					if ground then
						local d = ya * u + yb * v + yc * (1 - u - v) - ground
						count += 1
						above += if d > 0 then 1 else 0
						if d > worst then
							worst, where = d, `{x} {z}{if patch.under then ", the rock below" else ""}`
						end
					end
				end
			end
		end
	end
	return count, above, worst, where
end

return function(t)
	t.describe("FarShape.build", function()
		for id, P in Layout.planets do
			t.it(`closes {id} all round: every side of a triangle has its neighbour, no hole anywhere`, function()
				local sides = {}
				for _, patch in built[id] do
					for i = 1, #patch.triangles, 3 do
						local keys = {}
						for k = 0, 2 do
							keys[k + 1] = placeKey(cornerOf(patch, i + k))
						end
						for k = 1, 3 do
							local a, b = keys[k], keys[k % 3 + 1]
							t.expect(a ~= b).toBe(true)
							t.expect(sides[a .. "|" .. b]).toBe(nil) -- twice the same way round: one of them faces inward
							sides[a .. "|" .. b] = true
						end
					end
				end
				for side in sides do
					local a, b = string.match(side, "(.+)|(.+)")
					if not sides[b .. "|" .. a] then
						error(`a hole at {side}`, 0)
					end
				end
			end)

			t.it(`looks upward on top of {id}, and downward or outward below`, function()
				local wrong, below = 0, 0
				for _, patch in built[id] do
					for i = 1, #patch.triangles, 3 do
						local ax, _, az = cornerOf(patch, i)
						local bx, _, bz = cornerOf(patch, i + 1)
						local cx, _, cz = cornerOf(patch, i + 2)
						local up = (bz - az) * (cx - ax) - (bx - ax) * (cz - az)
						if patch.under then
							below += 1
							wrong += if up > 1 then 1 else 0 -- a tooth of the rim may lean over
						else
							t.expect(up > 0).toBe(true)
						end
					end
				end
				t.expect(wrong / below < 0.05).toBe(true)
			end)

			t.it(`reaches to the edge of {id} and lies below its ground everywhere, but not far`, function()
				-- where the real ground is loaded the net must not come through it, on steep slopes neither
				local above, deep, count, highest, farthest = 0, 0, 0, 0, 0
				for _, patch in built[id] do
					for i = 1, if patch.under then 0 else #patch.triangles, 3 do
						local a, b, c = { cornerOf(patch, i) }, { cornerOf(patch, i + 1) }, { cornerOf(patch, i + 2) }
						for _, p in { a, b, c } do
							t.expect(P.relief.inside(p[1], p[3]) > -30).toBe(true)
							farthest = math.max(farthest, math.sqrt(p[1] * p[1] + p[3] * p[3]))
						end
						-- other places than those FarShape itself asks
						for _, w in { { 0.34, 0.33 }, { 0.5, 0.48 }, { 0.48, 0.02 }, { 0.02, 0.5 }, { 0.7, 0.15 }, { 0.15, 0.7 }, { 0.15, 0.15 } } do
							local u, v, q = w[1], w[2], 1 - w[1] - w[2]
							local x, y, z = a[1] * u + b[1] * v + c[1] * q, a[2] * u + b[2] * v + c[2] * q, a[3] * u + b[3] * v + c[3] * q
							if P.relief.inside(x, z) > 0 then
								local d = y - P.relief.height(x, z)
								count += 1
								above += if d > 0 then 1 else 0
								deep += if d < -60 then 1 else 0 -- beside a rift or under a sharp crest
								highest = math.max(highest, d)
							end
						end
					end
				end
				t.expect({ id, above / count < 0.005, highest < 6, deep / count < 0.02 }).toEqual({ id, true, true, true })
				t.expect(farthest > P.landRadius * 0.93 and farthest < P.landRadius + 5).toBe(true)
			end)

			t.it(`ends {id}'s land in cliffs of its own ground, that nobody sees as dark holes, from whatever side`, function()
				local data, look = Outlands.data(id), PlanetLooks.of(id)
				local walls, highest = 0, 0
				local rim = {} -- the places where the land above ends too; the other corners of a cliff are its foot's
				for _, patch in built[id] do
					for i = 1, if patch.under then 0 else #patch.triangles do
						rim[placeKey(cornerOf(patch, i))] = true
					end
				end
				for _, patch in built[id] do
					for i = 1, if patch.under then #patch.triangles else 0, 3 do
						local a, b, c = { cornerOf(patch, i) }, { cornerOf(patch, i + 1) }, { cornerOf(patch, i + 2) }
						local high = math.max(a[2], b[2], c[2])
						if high < 0 then
							continue -- the underside, and an edge that is hardly higher
						end
						local nx = (b[2] - a[2]) * (c[3] - a[3]) - (b[3] - a[3]) * (c[2] - a[2])
						local ny = (b[3] - a[3]) * (c[1] - a[1]) - (b[1] - a[1]) * (c[3] - a[3])
						local nz = (b[1] - a[1]) * (c[2] - a[2]) - (b[2] - a[2]) * (c[1] - a[1])
						-- seen from space, 15 degrees over the land, from the side it faces
						if math.sqrt(nx * nx + nz * nz) * math.cos(math.rad(15)) + ny * math.sin(math.rad(15)) <= 0 then
							continue
						end
						walls += 1
						highest = math.max(highest, high)
						local lowest, top, foot = math.huge, -math.huge, -math.huge
						for _, p in { a, b, c } do
							if rim[placeKey(p[1], p[2], p[3])] then
								lowest, top = math.min(lowest, p[2]), math.max(top, p[2])
							else
								foot = math.max(foot, p[2])
							end
						end
						t.expect({ foot < lowest, top - foot > 10 }).toEqual({ true, true }) -- its foot stands below the land, not over it
						for k = 0, 2 do
							local at = patch.triangles[i + k] * 3
							local x, z = patch.corners[at - 2], patch.corners[at]
							local wanted = (data.colors or {})[P.relief.cliffAt(x, z)] or "top"
							wanted = if type(wanted) == "string" then look[wanted] else wanted
							local light = patch.colors[at - 2] + patch.colors[at - 1] + patch.colors[at]
							t.expect(light > 0.6 * (wanted[1] + wanted[2] + wanted[3]) / 255).toBe(true)
							t.expect(patch.normals[at - 1] > -0.6).toBe(true) -- what looks down has no light
						end
					end
				end
				t.expect(walls > 150 and highest > 20).toBe(true)
			end)

			t.it(`keeps {id}'s rim inside the real rock, for somebody who flies beside and under it`, function()
				local relief, count, out, worst = P.relief, 0, 0, 0
				for _, patch in built[id] do
					for i = 1, #patch.triangles, 3 do
						local a, b, c = { cornerOf(patch, i) }, { cornerOf(patch, i + 1) }, { cornerOf(patch, i + 2) }
						if math.min(relief.inside(a[1], a[3]), relief.inside(b[1], b[3]), relief.inside(c[1], c[3])) > 66 then
							continue
						end
						for k = 0, 168 do -- a corner, a side, or a place between: about every 6 studs
							local u, v = (k // 13) / 12, (k % 13) / 12
							local q = 1 - u - v
							if q < -1e-6 then
								continue
							end
							local x, y, z = a[1] * u + b[1] * v + c[1] * q, a[2] * u + b[2] * v + c[2] * q, a[3] * u + b[3] * v + c[3] * q
							local inside = relief.inside(x, z)
							t.expect(inside > 2).toBe(true) -- the edge winds, and nothing stands out over it
							if y < 0 and inside < 66 then -- further in the dark rock hangs below the crust
								-- the crust as Ground.slice writes it
								local low = math.min(relief.height(x, z), relief.height(x + 4, z), relief.height(x - 4, z), relief.height(x, z + 4), relief.height(x, z - 4))
								local bottom = math.min(-(10 + 0.95 * math.min(inside, 54)) + 9 * math.noise(x / 23, z / 23, 5.5), low - 12)
								count += 1
								out += if y < bottom - 0.5 then 1 else 0
								worst = math.max(worst, bottom - y)
							end
						end
					end
				end
				-- studs: on Crystal the rock is in one place too thin for triangles so large. Where Frozen's deep rift comes to
				-- the rim, the net is under its floor and the underside under the net: 60 studs from the edge both hang out below
				local most = if id == "frozen" then 14 elseif id == "crystal" then 6 else 2
				t.expect({ id, count > 10000, out / count < 0.002, worst < most }).toEqual({ id, true, true, true })
			end)

			t.it(`lets no hill of {id} behind the rim sink for it`, function()
				-- the same land without an edge near: there the rim is not fitted
				local relief = setmetatable({
					atLeast = function()
						return math.huge
					end,
					height = function(x, z)
						return P.relief.height(x, z)
					end,
				}, { __index = P.relief })
				local count, most = 0, 0
				for i, patch in FarShape.build(setmetatable({ relief = relief }, { __index = P }), id) do
					for k = 1, if patch.under then 0 else #patch.corners, 3 do
						if P.relief.inside(patch.corners[k], patch.corners[k + 2]) >= 66 then
							count += 1
							most = math.max(most, patch.corners[k + 1] - built[id][i].corners[k + 1], patch.tops[(k + 2) / 3] - built[id][i].tops[(k + 2) / 3])
						end
					end
				end
				t.expect({ id, count > 1000, most < 3 }).toEqual({ id, true, true })
			end)

			t.it(`shows none of {id}'s dark underside through the net above it`, function()
				local STEP = 6
				local net, crossed, count, worst = {}, 0, 0, 0
				for pass = 1, 2 do -- the net, then the underside
					for _, patch in built[id] do
						if patch.under ~= (pass == 2) then
							continue
						end
						for i = 1, #patch.triangles, 3 do
							local xa, ya, za = cornerOf(patch, i)
							local xb, yb, zb = cornerOf(patch, i + 1)
							local xc, yc, zc = cornerOf(patch, i + 2)
							local whole = (zb - zc) * (xa - xc) + (xc - xb) * (za - zc)
							if math.abs(whole) < 1 or math.max(xa * xa + za * za, xb * xb + zb * zb, xc * xc + zc * zc) < (P.landRadius - 250) ^ 2 then
								continue
							end
							for x = math.ceil(math.min(xa, xb, xc) / STEP) * STEP, math.max(xa, xb, xc), STEP do
								for z = math.ceil(math.min(za, zb, zc) / STEP) * STEP, math.max(za, zb, zc), STEP do
									local u, v = ((zb - zc) * (x - xc) + (xc - xb) * (z - zc)) / whole, ((zc - za) * (x - xc) + (xa - xc) * (z - zc)) / whole
									if u >= 0 and v >= 0 and u + v <= 1 then
										local key, y = x * 10000 + z, ya * u + yb * v + yc * (1 - u - v)
										if pass == 1 then
											net[key] = y
										elseif net[key] then
											count += 1
											crossed += if y > net[key] + 0.1 then 1 else 0
											worst = math.max(worst, y - net[key])
										end
									end
								end
							end
						end
					end
				end
				t.expect({ id, count > 40000, crossed / count < 0.001, worst < 4 }).toEqual({ id, true, true, true })
			end)

			t.it(`crosses no rift on {id}, neither with the net nor with the rock below it`, function()
				for _, field in { "corners", "tops" } do -- near, and from space
					local count, above, worst, where = lies(built[id], P, field)
					if above > count * 0.001 or worst > 5 then
						error(`{above} of {count} places above the ground, {math.round(worst * 10) / 10} studs at {where} ({field})`, 0)
					end
				end
			end)

			t.it(`cuts {id} into few patches the engine can take, each with places that tell whether its ground is there`, function()
				local triangles = 0
				for _, patch in built[id] do
					triangles += #patch.triangles / 3
					for axis = 1, 3 do
						t.expect(patch.max[axis] - patch.min[axis] <= 2000).toBe(true) -- a part may be 2048 wide
					end
					t.expect(#patch.normals).toBe(#patch.corners)
					t.expect(#patch.colors).toBe(#patch.corners)
					for i = 1, #patch.normals, 3 do
						t.expect(patch.normals[i] ^ 2 + patch.normals[i + 1] ^ 2 + patch.normals[i + 2] ^ 2).toBeCloseTo(1, 0.01)
					end
					for _, c in patch.colors do
						t.expect(c >= 0 and c <= 1).toBe(true)
					end
					t.expect(#patch.probes > 0).toBe(not patch.under)
					for _, probe in patch.probes do
						t.expect(P.relief.inside(probe[1], probe[3]) > 0).toBe(true)
					end
				end
				t.expect(#built[id] <= 90 and triangles <= 6000).toBe(true)
			end)
		end

		t.it("goes under the floor of a rift that is deeper than the rock below is there", function()
			local real = Layout.planets.crystal
			local P, relief = table.clone(real), table.clone(real.relief)
			P.relief = relief
			function relief.height(x, z, edge)
				local off = math.abs(x * 0.6 + z * 0.8 - 1180) -- a long straight one, 1,180 studs out
				return math.min(real.relief.height(x, z, edge), math.max(-95, (off - 14) * 4 - 95))
			end
			local patches = FarShape.build(P, "crystal")
			for _, field in { "corners", "tops" } do
				local count, above, worst, where = lies(patches, P, field)
				t.expect(count > 50000).toBe(true)
				if above > count * 0.002 or worst > 12 then
					error(`{above} of {count} places above the ground, {math.round(worst * 10) / 10} studs at {where} ({field})`, 0)
				end
			end
			local floor, high = 0, -math.huge -- along its middle
			for _, patch in patches do
				for _, probe in patch.probes do
					if math.abs(probe[1] * 0.6 + probe[3] * 0.8 - 1180) < 8 then
						floor += 1
						high = math.max(high, probe[2])
					end
				end
			end
			t.expect(floor > 3 and high < -95).toBe(true)
		end)

		t.it("packs a patch small, and gives it back as it was", function()
			local bytes = 0
			for _, patch in built.crystal do
				local packed = FarShape.pack(patch)
				local back = FarShape.unpack(packed)
				for name, list in patch do
					if name == "under" then
						t.expect(back.under).toBe(list)
						continue
					end
					t.expect(#back[name]).toBe(#list)
					for i, value in list do
						if name == "probes" then
							for axis = 1, 3 do
								t.expect(math.abs(back.probes[i][axis] - value[axis]) < 1e-3).toBe(true)
							end
						else
							t.expect(math.abs(back[name][i] - value) < 1e-3).toBe(true)
						end
					end
				end
				for _, value in packed do
					bytes += if type(value) == "buffer" then buffer.len(value) else 0
				end
				t.expect(math.abs(packed.lowest - math.min(table.unpack(patch.tops))) < 1e-3).toBe(true)
			end
			t.expect(bytes < 250000).toBe(true) -- of a planet of radius 1,500
		end)

		t.it("works in pieces: it rests after every corner", function()
			local rests = 0
			FarShape.build(Layout.planets.crystal, "crystal", function()
				rests += 1
			end)
			t.expect(rests > 200).toBe(true)
		end)

		t.it("shows a lake as water, flat and in its colour", function()
			local data = Outlands.data("crystal")
			local P, area = Layout.planets.crystal, data.water.areas[1]
			local region
			for i, one in P.regions do
				if data.regions[i].id == "mirror_lake" then
					region = { one.landmark.pos.x - P.center.x - data.regions[i].landmark[1], one.landmark.pos.z - P.center.z - data.regions[i].landmark[2] }
				end
			end
			local found = false
			for _, patch in built.crystal do
				for i = 1, #patch.corners, 3 do
					local x, z = patch.corners[i] - region[1], patch.corners[i + 2] - region[2]
					if not patch.under and (x - area.at[1]) ^ 2 + (z - area.at[2]) ^ 2 < 80 ^ 2 then
						found = found or patch.colors[i + 2] > patch.colors[i] * 1.8
					end
				end
			end
			t.expect(found).toBe(true)
		end)
	end)

	t.describe("FarShape.marks", function()
		for id, P in Layout.planets do
			t.it(`stands {id}'s landmarks on its land, in studs`, function()
				local marks = FarShape.marks(P, id)
				t.expect(#marks > 0).toBe(true)
				for _, mark in marks do
					t.expect(P.relief.inside(mark.at[1], mark.at[3]) > 0).toBe(true)
					t.expect(P.relief.inside(mark.probe[1], mark.probe[3]) > 0).toBe(true)
					t.expect(mark.at[2] > -20 and mark.at[2] < 200).toBe(true)
					for axis = 1, 3 do
						t.expect(mark.size[axis] > 0 and mark.size[axis] < 260).toBe(true)
					end
				end
			end)
		end

		t.it("takes them along when a region has been moved outward", function()
			local P = Layout.planets.crystal
			local moved = table.clone(P)
			moved.regions = {}
			for i, region in P.regions do
				local one = table.clone(region)
				local pos = region.landmark.pos
				one.landmark = { pos = { x = pos.x + 300, y = pos.y + 5, z = pos.z - 200 }, radius = region.landmark.radius }
				moved.regions[i] = one
			end
			local before, after = FarShape.marks(P, "crystal"), FarShape.marks(moved, "crystal")
			for i = 1, #Outlands.data("crystal").far do
				t.expect(after[i].at[1] - before[i].at[1]).toBeCloseTo(300, 1e-6)
				t.expect(after[i].at[2] - before[i].at[2]).toBeCloseTo(5, 1e-6)
				t.expect(after[i].at[3] - before[i].at[3]).toBeCloseTo(-200, 1e-6)
			end
		end)
	end)
end
