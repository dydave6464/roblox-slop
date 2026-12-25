-- The coarse shape of a planet for the far land (src/client/FarLand.luau): a net of triangles over the same ground
-- that Layout.groundHeight describes, in the colours of its materials, with the torn rim and the rock below.
-- Pure numbers, local to the planet's middle; any radius. The net is made of rings from the flat heartland out to
-- the winding edge; where a ring gets long its corners double, so that all triangles are about alike.
local Outlands = require("./Outlands")
local PlanetLooks = require("./PlanetLooks")

local FarShape = {}

local HEART = 242 -- the flat middle (Relief.HEART)
local STEP = 60 -- studs from ring to ring
local WIDEST = 90 -- studs from corner to corner on a ring, at most
local SPOKES = 24 -- corners of the innermost ring
local CREST = 20 -- studs inside the edge where one more ring takes in the broken crest
local BAND = 5 -- rings of a patch, from the middle outward
local ACROSS = 480 -- studs of a patch sideways, at most: more, and a band has 16 of them instead of 8
local NEAR = 20 -- how far round a corner the ground is asked
local SINK = 5 -- studs below the real ground, for the engine's own coarse ground wavers too
local CLEAR = 2 -- studs the net has to lie below the ground between its corners
local EDGE, FINE = 2, 3 -- studs beyond the wall of a hall or a tunnel, and from place to place, where the net is kept under its floor
local PEAK = 0.3 -- of what a corner rises above the lowest ground round it, so much is kept
-- The rim lies inside the real rock, or it would stick out of that beside and under somebody who flies there: so many
-- studs from the edge, wherever it winds, and the foot of the cliff so many more and so deep, where the crust is thickest
-- enough (THIN and TAPER in Ground).
local INSIDE, FINER = 8, 4 -- and so many looks at the edge from one corner of the rim to the next
local FOOT = { 10, 14 }
local OVER = 3 -- studs over the crust's underside that the corners there stay at least
-- The underside, from the foot to the tip: share of the edge's distance, studs down, share of the radius down. The
-- real crust is thinner than this, but no valley and no tunnel reaches so deep.
local UNDER = { { 1, 0, 0 }, { 0.93, 40, 0.02 }, { 0.72, 60, 0.09 }, { 0.42, 70, 0.2 }, { 0.14, 80, 0.36 } }
local TIP = { 90, 0.5 }
local WALL = 2 -- studs from the lowest corner of the rim down to the foot of the cliff there, at least
local CLIFF = 10.5 -- and at least so many where the rim is higher than the heartland
local SHALLOW, LOT = -8, 60 -- so deep the net above may come to the rock below; the size of a cell of such places
local ROOM = 8 -- studs from the edge inward, where there surely is ground to be asked for
-- Where the crust is whole, so many studs from the edge, the net and the underside lie inside it, a stud at least; so many looks
-- along the side of a triangle, and so many rounds of moving corners, the last ones only down (fitRim).
local WHOLE, KEEP, LOOKS, ROUNDS, DOWN = 66, 1, 9, 40, 8
local SAG = 2.5 -- so far a corner of the net there may end below where it was; further in none does (fitRim)
local PIECE = 160 -- lookups in the relief between two pauses there
local TORN = 0.28 -- by how much of its depth a corner of the underside wanders

-- Where in a triangle the ground is asked, as shares of its corners: 15 places, about 15 studs apart.
local INNER = {}
for i = 0, 4 do
	for k = 0, 4 - i do
		table.insert(INNER, { (i + 1 / 3) / 5, (k + 1 / 3) / 5, 1 - (i + k + 2 / 3) / 5 })
	end
end

export type Patch = {
	corners: { number }, -- x, y, z of each corner
	tops: { number }, -- their y as seen from space, where no hollow in the ground pulls the net down
	normals: { number }, -- the same way
	colors: { number }, -- r, g, b of each corner, 0 to 1
	triangles: { number }, -- three numbers of corners each, counterclockwise from outside
	min: { number },
	max: { number },
	probes: { { number } }, -- { x, y, z }: ground of the patch; {} for the underside
	under: boolean,
}

local function rgbOf(look, color): { number }
	return if type(color) == "string" then look[color] else color
end

-- The engine draws no terrain material in just its colour: by so much more or less red, green and blue, measured in
-- Studio beside a part of Sand in the same colour (Dec 2026). Rock is darker still, by eye: its bumps
-- shade it on a slope.
local SHADE = {
	Sandstone = { 1.12, 0.85, 1.12 }, Rock = { 0.65, 0.67, 0.6 }, Sand = { 1.29, 1.02, 1.26 }, Cobblestone = { 1.48, 1.38, 1.19 },
	Slate = { 0.87, 0.92, 0.86 }, Basalt = { 1.17, 1.35, 1.18 }, Ground = { 1.03, 1, 1 }, Mud = { 1.06, 1.19, 1.11 },
	Grass = { 0.6, 1.31, 0.93 }, LeafyGrass = { 0.82, 1.33, 1.07 }, Snow = { 1.09, 1.16, 1.2 }, Ice = { 1.16, 1.16, 1.17 },
	Glacier = { 1.45, 1.17, 1.07 }, Salt = { 1.18, 1.21, 1.18 }, Limestone = { 1.44, 1.09, 1.38 }, Pavement = { 0.68, 0.65, 0.62 },
	Concrete = { 1.14, 1.04, 0.94 }, Asphalt = { 1.28, 1.23, 1.28 }, Brick = { 1.08, 1.16, 1.22 }, CrackedLava = { 0.43, 0.48, 1.1 },
	WoodPlanks = { 1.06, 1.13, 0.98 },
}
local AS_IS = { 1, 1, 1 }

-- The colour in which the engine draws the ground of a material (0 to 255).
local function drawnColor(data, look, material: string): { number }
	local color, drawn = rgbOf(look, (data.colors or {})[material] or "top"), SHADE[material] or AS_IS
	return { math.min(255, color[1] * drawn[1]), math.min(255, color[2] * drawn[2]), math.min(255, color[3] * drawn[3]) }
end

-- The height and colour of the far land at a corner: a little below the ground there, so that the real ground hides it.
local function sample(P, data, look, lakes, x: number, z: number): (number, { number })
	local relief = P.relief
	local heights, sum, lowest = {}, 0, math.huge
	local spots = { { x, z }, { x + NEAR, z }, { x - NEAR, z }, { x, z + NEAR }, { x, z - NEAR } }
	for i, spot in spots do
		local h = relief.height(spot[1], spot[2])
		heights[i] = h
		lowest = math.min(lowest, h)
	end
	local sx, sz = (heights[2] - heights[3]) / (2 * NEAR), (heights[4] - heights[5]) / (2 * NEAR)
	local slope = math.sqrt(sx * sx + sz * sz)
	local r, g, b = 0, 0, 0
	for i, spot in spots do
		local material = relief.material(spot[1], spot[2], slope)
		local color = drawnColor(data, look, material)
		for _, area in lakes do
			if heights[i] < area.level and (spot[1] - area.at[1]) ^ 2 + (spot[2] - area.at[2]) ^ 2 < area.r ^ 2 then
				color = data.water.color
				if i == 1 then
					lowest, heights[1] = area.level, area.level
				end
			end
		end
		r, g, b = r + color[1], g + color[2], b + color[3]
	end
	sum = 5 * 255
	return lowest + PEAK * math.max(0, heights[1] - lowest) - SINK, { r / sum, g / sum, b / sum }
end

-- The crust's own underside where the ground is not deep; `inside`: studs from the edge. As in Ground.slice.
local function crustDepth(x: number, z: number, inside: number): number
	return -(10 + 0.95 * math.clamp(inside, 0, 54)) + 9 * math.noise(x / 23, z / 23, 5.5)
end

-- How low a corner of the rim may lie to be inside the real crust. The same rule as in Ground.slice.
local function crustUnder(relief, x: number, z: number): number
	local low = relief.height(x, z)
	for _, side in { { 4, 0 }, { -4, 0 }, { 0, 4 }, { 0, -4 } } do
		low = math.min(low, relief.height(x + side[1], z + side[2]))
	end
	return math.min(crustDepth(x, z, relief.inside(x, z)), low - 12) + OVER
end

-- The shares of a triangle's corners at the place x, z; one is below 0 outside it.
local function sharesAt(xa: number, za: number, xb: number, zb: number, xc: number, zc: number, x: number, z: number): (number, number, number)
	local whole = (zb - zc) * (xa - xc) + (xc - xb) * (za - zc)
	local u, v = ((zb - zc) * (x - xc) + (xc - xb) * (z - zc)) / whole, ((zc - za) * (x - xc) + (xa - xc) * (z - zc)) / whole
	return u, v, 1 - u - v
end

--[[ Moves the corners at the rim up and down together until the net and the underside lie in the rock there: under the ground
and over the crust's underside. For until then the corners only went down, each by itself, and between them the dark
underside came out of the rock, as somebody sees who flies beside the planet or under it. Where the rock is too thin or too
steep for triangles so large, the ground counts more: beside a rift something may still show below.
faces: { a, b, c, under }, of all patches. twins: [corner] = the other one in its place. feet: { corner, the corners of the wall over it }. ]]
local function fitRim(relief, X, Y, Z, T, faces, twins, feet, pause: () -> ())
	local done = 0
	local function rest(work: number) -- `work`: about so many lookups in the relief; most triangles need few
		done += work
		if done >= PIECE then
			done = 0
			pause()
		end
	end
	local at: { [number]: { any } } = {} -- [corner] = its triangles
	local list = {}
	local function take(one)
		table.insert(list, one)
		one.places = {} -- the places in it that were looked at, with what the relief said there
		for k = 1, 3 do
			at[one[k]] = at[one[k]] or {}
			table.insert(at[one[k]], one)
		end
	end
	local near, edges = {}, {} -- [corner]
	for k, x in X do
		edges[k] = relief.atLeast(x, Z[k], WHOLE)
		near[k] = edges[k] < WHOLE
		rest(1)
	end
	local others = {}
	for _, one in faces do
		one.stale = near[one[1]] or near[one[2]] or near[one[3]]
		if one.stale then
			take(one)
		else
			table.insert(others, one)
		end
		rest(2)
	end
	local known = table.clone(at)
	for _, one in others do -- those beside them must not come out of the ground with a corner they share
		if known[one[1]] or known[one[2]] or known[one[3]] then
			take(one)
		end
		rest(2)
	end
	local cells: { [number]: { any } } = {} -- the triangles of the net by where they lie
	local onNet = {} -- [corner]
	for _, one in faces do
		if not one.under then
			onNet[one[1]], onNet[one[2]], onNet[one[3]] = true, true, true
			local xa, xb, xc, za, zb, zc = X[one[1]], X[one[2]], X[one[3]], Z[one[1]], Z[one[2]], Z[one[3]]
			for cx = math.min(xa, xb, xc) // LOT, math.max(xa, xb, xc) // LOT do
				for cz = math.min(za, zb, zc) // LOT, math.max(za, zb, zc) // LOT do
					local key = cx * 1000 + cz
					cells[key] = cells[key] or {}
					table.insert(cells[key], one)
				end
			end
		end
		rest(4)
	end
	-- the net over a place of the underside: its triangle and the shares there
	local function netOver(x: number, z: number): { any }?
		for _, one in cells[x // LOT * 1000 + z // LOT] or {} do
			local a, b, c = one[1], one[2], one[3]
			local u, v, q = sharesAt(X[a], Z[a], X[b], Z[b], X[c], Z[c], x, z)
			if u >= 0 and v >= 0 and q >= 0 then
				return { a, b, c, u, v, q, rim = near[a] or near[b] or near[c] }
			end
		end
		return nil
	end

	local still, first = true, table.clone(Y)
	local function move(corner: number, by: number)
		still = false
		for _, k in { corner, twins[corner] } do
			Y[k] += by
			if T[k] then
				T[k] += by
			end
			for _, one in at[k] or {} do
				one.stale, one.moved, one.raised = true, true, one.raised or by > 0
			end
		end
	end
	-- the same for a place in a triangle, the nearest corner most
	local function shift(a: number, b: number, c: number, u: number, v: number, q: number, by: number)
		by /= u * u + v * v + q * q
		move(a, by * u)
		move(b, by * v)
		move(c, by * q)
	end
	-- How far down a corner may go. The net: to where it was at first, under the ground, and SAG more at the rim; so whatever
	-- was raised gives way, and no hill behind the rim sinks for it. The underside: to the crust's own, and further in as far
	-- as it has to.
	local floors: { [number]: number } = {}
	local function floorOf(corner: number): number
		if not floors[corner] then
			if onNet[corner] or onNet[twins[corner]] then
				floors[corner] = first[corner] - (if near[corner] then SAG else 0)
			elseif near[corner] then
				floors[corner] = math.min(first[corner], crustUnder(relief, X[corner], Z[corner]) - OVER)
				rest(6)
			else
				floors[corner] = -math.huge
			end
		end
		return floors[corner]
	end
	local function sink(one, u: number, v: number, q: number, by: number)
		local a, b, c = one[1], one[2], one[3]
		local la, lb, lc = floorOf(a), floorOf(b), floorOf(c)
		local fu, fv, fq = if Y[a] > la then u else 0, if Y[b] > lb then v else 0, if Y[c] > lc then q else 0
		local share = fu * u + fv * v + fq * q
		for _, way in { { a, fu, la }, { b, fv, lb }, { c, fq, lc } } do
			if way[2] > 0 then
				move(way[1], math.max(by * way[2] / share, way[3] - Y[way[1]]))
			end
		end
	end
	local function groundAt(place): number
		if not place.ground then
			place.inside = place.inside or relief.atLeast(place.x, place.z, WHOLE)
			place.ground = relief.height(place.x, place.z, place.inside)
			rest(1)
		end
		return place.ground
	end
	local function lowestAt(place): number -- of the ground there and close by, as Ground asks for it
		if not place.lowest then
			place.lowest = groundAt(place)
			for _, side in { { 4, 0 }, { -4, 0 }, { 0, 4 }, { 0, -4 } } do
				place.lowest = math.min(place.lowest, relief.height(place.x + side[1], place.z + side[2]))
			end
			rest(4)
		end
		return place.lowest
	end
	-- By how much the net has to go up (or down) at a place, where it is y high now; `up`: how much going up counts. The
	-- ground is asked only where it matters: the crust (crustUnder) reaches 12 below it and to its own depth at least, and a
	-- triangle that never went up is under the ground.
	local function wrongBy(place, y: number, raised: boolean, up: number): number
		if up > 0 and y < -1 then
			if not place.inside then
				place.inside = relief.atLeast(place.x, place.z, WHOLE)
				rest(1)
			end
			if place.inside < WHOLE and y < -1 - 0.95 * math.clamp(place.inside, 0, 54) then
				place.crust = place.crust or crustDepth(place.x, place.z, place.inside)
				if y < place.crust then
					local below = math.min(place.crust, lowestAt(place) - 12)
					if y < below then
						return (below + KEEP - y) * up
					end
				end
			end
		end
		if raised and y > groundAt(place) - 20 and y > lowestAt(place) then -- on a steep wall also the ground close by
			return lowestAt(place) - KEEP - y
		end
		return 0
	end
	for round = 1, ROUNDS do
		still = true
		local up = math.max(0, 1 - (round - 1) / (ROUNDS - DOWN))
		for _, one in list do
			if not one.stale then
				continue
			end
			one.stale = false
			local a, b, c = one[1], one[2], one[3]
			local places = one.places
			local inmost = if edges[a] >= edges[b] and edges[a] >= edges[c] then a elseif edges[b] >= edges[c] then b else c
			for i = 0, LOOKS do
				for k = 0, LOOKS - i do
					local u, v = i / LOOKS, k / LOOKS
					local q = 1 - u - v
					local y = Y[a] * u + Y[b] * v + Y[c] * q
					if y >= -1 and not one.moved then
						continue
					end
					local key = i * (LOOKS + 1) + k
					local place = places[key]
					if not place then
						local x, z = X[a] * u + X[b] * v + X[c] * q, Z[a] * u + Z[b] * v + Z[c] * q
						-- the edge comes nearer by less than 1.5 studs a stud: far from it the crust is deep enough unasked
						local edge = edges[inmost] - 1.5 * math.sqrt((x - X[inmost]) ^ 2 + (z - Z[inmost]) ^ 2)
						if not one.moved and y >= -1 - 0.95 * math.min(edge, 54) then
							continue
						end
						place = { x = x, z = z }
						places[key] = place
					end
					local by = wrongBy(place, y, one.raised, up)
					if by ~= 0 then
						by *= 1.2 -- a little too far: that ends sooner
						if by < 0 then
							sink(one, u, v, q, by)
						else
							shift(a, b, c, u, v, q, by)
						end
					elseif one.under and one.moved then -- nor may the underside come out over the net
						if place.over == nil then
							place.over = netOver(place.x, place.z) or false
						end
						local over = place.over
						if over then
							by = Y[over[1]] * over[4] + Y[over[2]] * over[5] + Y[over[3]] * over[6] - y
							if by < -0.1 then
								local share = if over.rim then up / 2 else 0
								sink(one, u, v, q, by * (1 - share))
								if share > 0 then
									shift(over[1], over[2], over[3], over[4], over[5], over[6], -by * share)
								end
							end
						end
					end
				end
			end
			rest(4) -- the sums alone
		end
		for _, foot in feet do -- a cliff keeps its height, and its foot stays below the land
			local own = foot[1]
			if Y[own] > -KEEP then
				move(own, -KEEP - Y[own])
			end
			for _, over in foot[2] do
				local by = Y[own] - Y[over] + math.clamp(Y[over] + CLIFF, WALL, CLIFF)
				if by > 0.01 then
					move(own, -by * (1 - up / 2))
					move(over, by * up / 2)
				end
			end
		end
		if still then
			break
		end
	end
end

--[[ Everything that is dug out below the ground (Outlands.stamps): { x0, z0, x1, z1, floor(x, z) }, the height of its
floor there or nil beside it. As wide as Ground makes it, and EDGE more. ]]
local function hollowsOf(planetId: string)
	local out = {}
	local function round(x: number, z: number, r: number, floor: (number) -> number) -- of the distance from the middle, squared
		r += EDGE
		table.insert(out, { x0 = x - r, z0 = z - r, x1 = x + r, z1 = z + r, floor = function(px: number, pz: number): number?
			local d = (px - x) ^ 2 + (pz - z) ^ 2
			return if d < r * r then floor(d) else nil
		end })
	end
	for _, stamp in Outlands.stamps(planetId) do
		if stamp.ball and stamp.mat == "Air" then
			local r = stamp.r
			round(stamp.ball[1], stamp.ball[3], r, function(d)
				return stamp.ball[2] - math.sqrt(math.max(0, r * r - d))
			end)
		elseif stamp.hall or stamp.shaft then
			local at = stamp.hall or stamp.shaft
			round(at[1], at[3], stamp.r, function()
				return at[2]
			end)
		elseif stamp.tunnel then
			local half = stamp.width / 2 + EDGE
			for i = 1, #stamp.tunnel - 1 do
				local a, b = stamp.tunnel[i], stamp.tunnel[i + 1]
				local dx, dz = b[1] - a[1], b[3] - a[3]
				local long = math.max(math.sqrt(dx * dx + dz * dz), 1e-3)
				dx, dz = dx / long, dz / long
				table.insert(out, {
					x0 = math.min(a[1], b[1]) - 2 * half, z0 = math.min(a[3], b[3]) - 2 * half,
					x1 = math.max(a[1], b[1]) + 2 * half, z1 = math.max(a[3], b[3]) + 2 * half,
					floor = function(px: number, pz: number): number?
						local along, aside = (px - a[1]) * dx + (pz - a[3]) * dz, (px - a[1]) * dz - (pz - a[3]) * dx
						if math.abs(aside) >= half or along < -half or along > long + half then
							return nil
						end
						return a[2] + (b[2] - a[2]) * along / long
					end,
				})
			end
		end
	end
	return out
end

-- Every patch with corners of its own, numbered from 1.
local function cut(patches, at, tops, normal, colors, inside, rest: () -> ()): { Patch }
	local out: { Patch } = {}
	for _, patch in patches do
		local one: Patch = { corners = {}, tops = {}, normals = {}, colors = {}, triangles = {}, min = { math.huge, math.huge, math.huge }, max = { -math.huge, -math.huge, -math.huge }, probes = {}, under = patch.under }
		local own, n = {}, 0
		for _, i in patch.faces do
			if not own[i] then
				n += 1
				own[i] = n
				table.insert(one.tops, tops[i])
				local long = math.sqrt(normal[1][i] ^ 2 + normal[2][i] ^ 2 + normal[3][i] ^ 2)
				for axis = 1, 3 do
					local v = at[axis][i]
					table.insert(one.corners, v)
					table.insert(one.normals, normal[axis][i] / math.max(long, 1e-6))
					table.insert(one.colors, colors[i][axis])
					one.min[axis], one.max[axis] = math.min(one.min[axis], v), math.max(one.max[axis], v)
				end
			end
			table.insert(one.triangles, own[i])
		end
		if not patch.under then
			for i = 1, #patch.faces, 3 do
				local a, b, c = patch.faces[i], patch.faces[i + 1], patch.faces[i + 2]
				local x, z = (at[1][a] + at[1][b] + at[1][c]) / 3, (at[3][a] + at[3][b] + at[3][c]) / 3
				if inside(x, z) > ROOM then
					table.insert(one.probes, { x, (at[2][a] + at[2][b] + at[2][c]) / 3, z })
				end
			end
		end
		table.insert(out, one)
		rest()
	end
	return out
end

--[[ The patches of a planet. pause() is called after every little piece: the whole takes longer than one frame may. ]]
function FarShape.build(P, planetId: string, pause: (() -> ())?): { Patch }
	local data, look = Outlands.data(planetId), PlanetLooks.of(planetId)
	local lakes = Outlands.lakes(planetId)
	local radius = P.landRadius
	local rest = pause or function() end

	-- one net of corners for all patches, so that neighbours share heights and light
	local X, Y, Z, C = {}, {}, {}, {}
	local NX, NY, NZ = {}, {}, {}
	local count = 0
	local function corner(x: number, y: number, z: number, color: { number }): number
		count += 1
		X[count], Y[count], Z[count], C[count] = x, y, z, color
		NX[count], NY[count], NZ[count] = 0, 0, 0
		return count
	end
	local patches: { any } = {}
	local byKey = {}
	local function patchOf(key: string, under: boolean)
		local patch = byKey[key]
		if not patch then
			patch = { faces = {}, under = under }
			byKey[key] = patch
			table.insert(patches, patch)
		end
		return patch
	end
	local function face(patch, a: number, b: number, c: number)
		local faces = patch.faces
		table.insert(faces, a)
		table.insert(faces, b)
		table.insert(faces, c)
	end

	-- how many corners a ring at this distance has
	local function cornersAt(r: number): number
		local n = SPOKES
		while 2 * math.pi * r / n > WIDEST do
			n *= 2
		end
		return n
	end
	-- The studs to the edge in direction ux, uz; its fine teeth are the crest's.
	local function edgeAt(ux: number, uz: number): number
		local at = radius * 0.7
		return at + P.relief.inside(ux * at, uz * at)
	end
	local most = cornersAt(radius)
	local looks = {}
	for j = 0, most * FINER - 1 do
		local a = j / (most * FINER) * 2 * math.pi
		looks[j] = edgeAt(math.cos(a), math.sin(a))
		rest()
	end
	-- the least distance to the edge from corner to corner of a ring with n of them, a little inside
	local function within(j: number, n: number): number
		local least, one = math.huge, most * FINER / n
		for k = -one, one do
			least = math.min(least, looks[(j * one + k) % (most * FINER)])
		end
		return least - INSIDE
	end
	local edges = {}
	for j = 0, most - 1 do
		edges[j] = within(j, most)
	end

	-- Triangles between an inner ring and an outer one with as many corners or twice as many. `down`: seen from below.
	local function strip(inner, outer, down: boolean, keyOf)
		local n, twice = #inner, #outer == 2 * #inner
		for j = 1, n do
			local a, b = inner[j], inner[j % n + 1]
			local patch = keyOf(j - 1, n)
			local function put(p, q, r)
				if down then
					face(patch, p, r, q)
				else
					face(patch, p, q, r)
				end
			end
			if twice then
				local c, d, e = outer[2 * j - 1], outer[2 * j], outer[(2 * j) % #outer + 1]
				put(a, d, c)
				put(a, b, d)
				put(b, e, d)
			else
				local c, d = outer[j], outer[j % n + 1]
				put(a, b, c)
				put(b, d, c)
			end
		end
	end

	local steps = math.max(2, math.round((radius - HEART) / STEP))
	local rings = {}
	local function ring(n: number, distanceAt: (number) -> number)
		local list = {}
		for j = 0, n - 1 do
			local a = j / n * 2 * math.pi
			local d = distanceAt(edges[j * most / n])
			local x, z = math.cos(a) * d, math.sin(a) * d
			local h, color = sample(P, data, look, lakes, x, z)
			list[j + 1] = corner(x, h, z, color)
			rest()
		end
		table.insert(rings, list)
	end
	local middle = corner(0, -SINK, 0, select(2, sample(P, data, look, lakes, 0, 0)))
	ring(SPOKES, function()
		return HEART / 2
	end)
	for k = 0, steps - 1 do
		ring(cornersAt(HEART + (radius - HEART) * k / steps), function(edge)
			return HEART + (edge - CREST - HEART) * k / (steps - 1)
		end)
	end
	ring(most, function(edge)
		return edge
	end)

	-- the patches of a band share it by the angle, whatever number of corners its rings have
	local function above(band: number)
		local out = HEART + (band + 0.5) * BAND * STEP
		local sectors = if 2 * math.pi * out / 8 > ACROSS then 16 else 8
		return function(j: number, n: number)
			return patchOf(`{band}:{j * sectors // n}`, false)
		end
	end
	local heart = patchOf("heart", false)
	for j = 1, SPOKES do
		face(heart, middle, rings[1][j % SPOKES + 1], rings[1][j])
	end
	for i = 1, #rings - 1 do
		local keyOf = above((i - 2) // BAND)
		strip(rings[i], rings[i + 1], false, if i == 1 then function()
			return heart
		end else keyOf)
	end

	-- The rim may not be pushed out below the real crust: the corners behind it go down instead.
	local least: { [number]: number } = {}
	for _, at in rings[#rings] do
		least[at] = crustUnder(P.relief, X[at], Z[at]) + WALL
		rest()
	end
	-- Lowers a triangle by `over` at the place with these shares, the nearest corner most.
	local function lower(a: number, b: number, c: number, u: number, v: number, q: number, over: number)
		for _ = 1, 3 do
			local fu, fv, fq = if least[a] and Y[a] <= least[a] then 0 else u, if least[b] and Y[b] <= least[b] then 0 else v, if least[c] and Y[c] <= least[c] then 0 else q
			local share = fu * u + fv * v + fq * q
			if over < 0.01 or share < 0.01 then
				return
			end
			local by = over / share
			for _, one in { { a, fu, u }, { b, fv, v }, { c, fq, q } } do
				local at = one[1]
				local to = math.max(Y[at] - by * one[2], if one[2] > 0 then least[at] or -math.huge else -math.huge)
				over -= (Y[at] - to) * one[3]
				Y[at] = to
			end
		end
	end

	-- Between its corners the net would still cut through a steep slope and cover a rift. So the ground is asked all over
	-- each triangle too, and where the net is not CLEAR under it the corners go down, the nearest one most.
	for _, patch in patches do
		local faces = patch.faces
		for i = 1, #faces, 3 do
			local a, b, c = faces[i], faces[i + 1], faces[i + 2]
			for _, w in INNER do
				local u, v, q = w[1], w[2], w[3]
				local x, z = X[a] * u + X[b] * v + X[c] * q, Z[a] * u + Z[b] * v + Z[c] * q
				local edge = P.relief.atLeast(x, z, WHOLE)
				if edge > 0 then
					local over = Y[a] * u + Y[b] * v + Y[c] * q - P.relief.height(x, z, edge) + CLEAR
					if over > 0 then
						lower(a, b, c, u, v, q, over)
					end
				end
			end
			if i % 2 == 0 then -- every second triangle: one alone is little work
				rest()
			end
		end
	end

	-- And it goes below the floor of whatever is dug out there: no height tells of a hall under a hill, and the net would
	-- hang in it like a sheet. The hill sinks with it, for a net cannot be over a tunnel and in front of its mouth. So
	-- from space, where nobody stands in one, the net is drawn as it was before: T.
	local T = table.clone(Y)
	for _, hollow in hollowsOf(planetId) do
		for _, patch in patches do
			local faces = patch.faces
			for i = 1, #faces, 3 do
				local a, b, c = faces[i], faces[i + 1], faces[i + 2]
				local xa, za, xb, zb, xc, zc = X[a], Z[a], X[b], Z[b], X[c], Z[c]
				local x0, x1 = math.max(hollow.x0, math.min(xa, xb, xc)), math.min(hollow.x1, math.max(xa, xb, xc))
				local z0, z1 = math.max(hollow.z0, math.min(za, zb, zc)), math.min(hollow.z1, math.max(za, zb, zc))
				if x0 > x1 or z0 > z1 then
					continue
				end
				local whole = (zb - zc) * (xa - xc) + (xc - xb) * (za - zc)
				for x = x0, x1, FINE do
					for z = z0, z1, FINE do
						local u, v = ((zb - zc) * (x - xc) + (xc - xb) * (z - zc)) / whole, ((zc - za) * (x - xc) + (xa - xc) * (z - zc)) / whole
						local q = 1 - u - v
						local floor = if u >= 0 and v >= 0 and q >= 0 then hollow.floor(x, z) else nil
						local over = if floor then Y[a] * u + Y[b] * v + Y[c] * q - floor + CLEAR else 0
						if over > 0 then
							lower(a, b, c, u, v, q, over)
						end
					end
				end
			end
			rest()
		end
	end

	-- The rock below, with a hard line at the rim: it has corners of its own. The land may end in a cliff, 100 studs high.
	-- That one is as Ground makes it, in the material of the steep ground there, and faces outward: it has a foot of its own,
	-- or the light would take it for a part of the underside, and it would stand there as a black hole.
	local rock, dark = look.rock, look.under
	local under = {}
	local function shade(color, share: number): { number }
		return { color[1] / 255 * share, color[2] / 255 * share, color[3] / 255 * share }
	end
	local function below(n: number, share: number, yOf: (number, number, number) -> number, colorOf: (number, number) -> { number })
		local list = {}
		for j = 0, n - 1 do
			local a = j / n * 2 * math.pi
			local d = if share == 1 and n < most then within(j, n) - FOOT[1] else edges[j * most / n] * share
			local x, z = math.cos(a) * d, math.sin(a) * d
			list[j + 1] = corner(x, yOf(j, x, z), z, colorOf(x, z))
		end
		rest()
		return list
	end
	local function depth(down: number, x: number, z: number): number
		return -down * (1 + TORN * 2 * math.noise(x / 90 + 7.3, z / 90 + 2.1, down / 70))
	end
	local function cliff(x: number, z: number): { number }
		return shade(drawnColor(data, look, P.relief.cliffAt(x, z)), 1)
	end
	local crest = rings[#rings]
	local wall = below(most, 1, function(j)
		return Y[crest[j + 1]]
	end, cliff)
	for j, at in wall do
		T[at] = T[crest[j]]
	end
	local foot
	for i, u in UNDER do
		local n = math.min(most, cornersAt(radius * u[1] * 0.6))
		local function deep(j: number, x: number, z: number): number
			local y = if i == 1 then -FOOT[2] else depth(u[2] + u[3] * radius, x, z)
			for k = -1, if i == 1 then 1 else -2 do -- never over the rim, which it would cover
				y = math.min(y, Y[wall[(j * most / n + k * most / n / 2) // 1 % most + 1]] - WALL)
			end
			return y
		end
		foot = foot or below(n, u[1], deep, cliff)
		table.insert(under, below(n, u[1], deep, function()
			return shade(if i == 1 then rock else dark, 0.7)
		end))
	end
	local tip = corner(0, -(TIP[1] + TIP[2] * radius), 0, shade(dark, 0.6))
	local function belowKey(name: string)
		return function(j: number, n: number)
			return patchOf(`under:{name}:{j * 6 // n}`, true)
		end
	end
	strip(foot, wall, true, belowKey("rim"))
	for i = 1, #under - 1 do
		strip(under[i + 1], under[i], true, belowKey(if i <= 2 then "rim" else "core"))
	end
	local last = under[#under]
	for j = 1, #last do
		face(belowKey("core")(j - 1, #last), tip, last[j], last[j % #last + 1])
	end
	-- A rift may be deeper than the rock below is there: that would cross it as a dark sheet. So it goes below the net above
	-- it, which lies under every floor by now. Its uppermost corners are the rim's and stay.
	local low: { [number]: { { number } } } = {} -- the deep places of the net above, in cells
	for _, patch in patches do
		local faces = patch.faces
		for i = 1, if patch.under then 0 else #faces, 3 do
			local a, b, c = faces[i], faces[i + 1], faces[i + 2]
			if math.min(Y[a], Y[b], Y[c]) < SHALLOW then
				for _, w in INNER do
					local x, z = X[a] * w[1] + X[b] * w[2] + X[c] * w[3], Z[a] * w[1] + Z[b] * w[2] + Z[c] * w[3]
					local key = x // LOT * 1000 + z // LOT
					low[key] = low[key] or {}
					table.insert(low[key], { x, z, Y[a] * w[1] + Y[b] * w[2] + Y[c] * w[3] - CLEAR })
				end
			end
		end
		rest()
	end
	for _, at in wall do
		least[at] = Y[at]
	end
	for i, list in { foot, under[1] } do
		for _, at in list do
			least[at] = math.min(Y[at], crustUnder(P.relief, X[at], Z[at]))
			rest()
		end
	end
	for _, patch in patches do
		local faces = patch.faces
		for i = 1, if patch.under then #faces else 0, 3 do
			local a, b, c = faces[i], faces[i + 1], faces[i + 2]
			local xa, za, xb, zb, xc, zc = X[a], Z[a], X[b], Z[b], X[c], Z[c]
			local whole = (zb - zc) * (xa - xc) + (xc - xb) * (za - zc)
			for cx = math.min(xa, xb, xc) // LOT, math.max(xa, xb, xc) // LOT do
				for cz = math.min(za, zb, zc) // LOT, math.max(za, zb, zc) // LOT do
					for _, p in low[cx * 1000 + cz] or {} do
						local u, v = ((zb - zc) * (p[1] - xc) + (xc - xb) * (p[2] - zc)) / whole, ((zc - za) * (p[1] - xc) + (xa - xc) * (p[2] - zc)) / whole
						local q = 1 - u - v
						if u < 0 or v < 0 or q < 0 then
							continue
						end
						local over = Y[a] * u + Y[b] * v + Y[c] * q - p[3]
						if over > 0 then
							lower(a, b, c, u, v, q, over)
						end
					end
				end
			end
			rest()
		end
	end
	for j, at in foot do -- it stands on the rock
		Y[at] = math.min(Y[at], Y[under[1][j]])
		Y[under[1][j]] = Y[at]
	end
	do
		local all, twins, feet = {}, {}, {}
		for _, patch in patches do
			for i = 1, #patch.faces, 3 do
				table.insert(all, { patch.faces[i], patch.faces[i + 1], patch.faces[i + 2], under = patch.under })
			end
			rest()
		end
		for j, at in wall do
			twins[at], twins[crest[j]] = crest[j], at
		end
		local each = most // #foot -- corners of the wall for one of its foot
		for j, at in foot do
			local over = {}
			for k = -each, each do
				table.insert(over, wall[((j - 1) * each + k) % most + 1])
			end
			feet[j] = { at, over }
			twins[at], twins[under[1][j]] = under[1][j], at
		end
		fitRim(P.relief, X, Y, Z, T, all, twins, feet, rest)
	end
	for at = 1, count do
		T[at] = T[at] or Y[at]
	end
	for _, patch in patches do
		local faces = patch.faces
		for i = 1, #faces, 3 do
			local a, b, c = faces[i], faces[i + 1], faces[i + 2]
			local ux, uy, uz = X[b] - X[a], T[b] - T[a], Z[b] - Z[a]
			local vx, vy, vz = X[c] - X[a], T[c] - T[a], Z[c] - Z[a]
			local nx, ny, nz = uy * vz - uz * vy, uz * vx - ux * vz, ux * vy - uy * vx
			for k = i, i + 2 do
				local at = faces[k]
				NX[at], NY[at], NZ[at] = NX[at] + nx, NY[at] + ny, NZ[at] + nz
			end
		end
		rest()
	end
	-- The cliff has the light of an upright one, though its foot stands further in. Its edge is round, as the engine's is:
	-- the light goes over from the land's to the cliff's.
	for _, at in foot do
		NY[at] = 0
	end
	for j, at in wall do
		NY[at] = 0
		local over = crest[j]
		local own = math.sqrt(NX[at] ^ 2 + NY[at] ^ 2 + NZ[at] ^ 2)
		local land = math.sqrt(NX[over] ^ 2 + NY[over] ^ 2 + NZ[over] ^ 2)
		NX[at], NY[at], NZ[at] = NX[at] / own + NX[over] / land, NY[at] / own + NY[over] / land, NZ[at] / own + NZ[over] / land
	end
	return cut(patches, { X, Y, Z }, T, { NX, NY, NZ }, C, P.relief.inside, rest)
end

-- A patch to be kept: some 2 KB instead of 16. unpack gives it back, exact to a thousandth of a stud.
-- lowest, highest: of its tops.
local LISTS = { "corners", "tops", "normals", "colors", "probes" }
function FarShape.pack(patch: Patch)
	local out: { [string]: any } = { min = patch.min, max = patch.max, under = patch.under, lowest = math.min(table.unpack(patch.tops)), highest = math.max(table.unpack(patch.tops)) }
	for _, name in LISTS do
		local list = (patch :: any)[name]
		if name == "probes" then
			list = {}
			for _, probe in patch.probes do
				table.move(probe, 1, 3, #list + 1, list)
			end
		end
		local data = buffer.create(#list * 4)
		for i, value in list do
			buffer.writef32(data, (i - 1) * 4, value)
		end
		out[name] = data
	end
	local triangles = buffer.create(#patch.triangles * 2)
	for i, corner in patch.triangles do
		buffer.writeu16(triangles, (i - 1) * 2, corner)
	end
	out.triangles = triangles
	return out
end

function FarShape.unpack(packed): Patch
	local out: { [string]: any } = { min = packed.min, max = packed.max, under = packed.under, probes = {} }
	for _, name in LISTS do
		local data = packed[name]
		local count = buffer.len(data) / 4
		local list = table.create(count, 0)
		for i = 1, count do
			list[i] = buffer.readf32(data, (i - 1) * 4)
		end
		if name == "probes" then
			for i = 1, count, 3 do
				table.insert(out.probes, { list[i], list[i + 1], list[i + 2] })
			end
		else
			out[name] = list
		end
	end
	local count = buffer.len(packed.triangles) / 2
	local triangles = table.create(count, 0)
	for i = 1, count do
		triangles[i] = buffer.readu16(packed.triangles, (i - 1) * 2)
	end
	out.triangles = triangles
	return out :: any
end

local OLD_RADIUS = 500 -- `far` of a planet's data is measured in this radius, whatever the planet's is

export type Mark = {
	at: { number }, -- its middle, local to the planet's
	size: { number }, -- x, height, z
	color: { number }?, -- nil: the planet's rock; a colour glows
	kind: string?, -- "cylinder", or else a ball that may be flat
	probe: { number }, -- the ground it belongs to: where that is there, the real thing is too
}

--[[ The landmarks of a planet as simple shapes: those of the regions (`far` in their data; a region may have been
moved outward since, and they go with it), those of the wilds and those of the heartland (`far` in PlanetLooks). ]]
function FarShape.marks(P, planetId: string): { Mark }
	local data, look = Outlands.data(planetId), PlanetLooks.of(planetId)
	local out: { Mark } = {}
	for _, far in data.far or {} do
		local x, y, z = far.offset[1] * OLD_RADIUS, far.offset[2] * OLD_RADIUS, far.offset[3] * OLD_RADIUS
		local angle = math.deg(math.atan2(z, x)) % 360
		local probe = { x, 0, z }
		for i, region in P.regions do
			if angle >= region.from and angle < region.to then
				local mark, pos = data.regions[i].landmark, region.landmark.pos
				x, y, z = x + pos.x - P.center.x - mark[1], y + pos.y - P.center.y - mark[3], z + pos.z - P.center.z - mark[2]
				probe = { pos.x - P.center.x, pos.y - P.center.y, pos.z - P.center.z }
			end
		end
		table.insert(out, { at = { x, y, z }, size = { far.size[1] * OLD_RADIUS, far.size[2] * OLD_RADIUS, far.size[3] * OLD_RADIUS }, color = far.color, kind = far.kind, probe = probe })
	end
	for _, far in if data.wilds then data.wilds.far or {} else {} do -- real places and sizes, the height above the ground there
		local x, up, z = far.at[1], far.at[2], far.at[3]
		local ground = P.relief.height(x, z)
		table.insert(out, { at = { x, ground + up, z }, size = far.size, color = far.color, kind = far.kind, probe = { x, ground, z } })
	end
	local r, mark = P.heartRadius, P.landmark.pos
	local lx, lz = mark.x - P.center.x, mark.z - P.center.z
	for _, top in look.far or { { lift = 0.15, size = { 0.14, 0.3, 0.14 }, color = look.accent } } do
		local at = if top.offset then { top.offset[1] * r, top.offset[2] * r, top.offset[3] * r } else { lx, (top.lift or 0) * r, lz }
		table.insert(out, { at = at, size = { top.size[1] * r, top.size[2] * r, top.size[3] * r }, color = top.color, kind = top.kind, probe = { at[1], 0, at[3] } })
	end
	return out
end

return FarShape
