--!native
-- Writes the ground of the planets into the Terrain when the server starts, from Layout.groundHeight and the
-- data of the outlands. A few milliseconds a frame: the surroundings of the first planet's pad come first, and a
-- place somebody is on the way to goes before everything else at once (Ground.await). A planet that fails is tried
-- again. The Terrain is made anew on every start and belongs to no place file.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Layout = require(ReplicatedStorage.Shared.Layout)
local Outlands = require(ReplicatedStorage.Shared.Outlands)
local Relief = require(ReplicatedStorage.Shared.Relief)

local VOXEL = 4
local SLICE = 32 -- columns each way that are written at once
local BUDGET = 0.008 -- seconds of work before the next frame
local TRIES, AGAIN_AFTER = 5, 2 -- how often a planet or a stamp is tried, and the seconds before the second time; each time twice as long
local FLOOR = -28 -- the crust of the ground reaches down to here; the rock below it comes from Ground.body
local THIN, TAPER, DEEP = 10, 0.95, 62 -- the crust at the edge, how it thickens inward, at most
local CRUST = 16 -- so thick is the ground of a wide land outside its regions and its heartland: nothing is dug there;
-- counted from the lowest of a column and its four neighbours, or a steep wall would have holes
local NEAR = 330 -- studs round somebody who arrives in which all must stand
local LOOK, LEAD = 0.5, 1.5 -- seconds between two looks where the players are; so far ahead of them it is written
local RIM = 70 -- studs from the edge up to which a slice is one of the rim, with a torn underside
local MATERIAL = Enum.Material

local Ground = {}

-- Of each planet that is begun: which slices are still to come ([cx][cz] and the middle), the stamps that are, in groups
-- { list, x0, z0, x1, z1, left = slices under it that are not written }, and all = every slice and stamp is there. Places
-- are local: focus = where the writing goes outward from, asked = where somebody wants to arrive and there is no
-- ground yet (and since when), ahead = the same for those who are on the planet. fails = how often a stamp has failed,
-- rounds = how often all of them were tried.
type Work = { slices: { { number } }, stamps: { any }, focus: { number }, asked: { { number } }, ahead: { { number } }, count: number, all: boolean, fails: { [any]: number }, rounds: number }
local work: { [string]: Work } = {}
local wanted: { string } = {} -- planets somebody is on the way to: they go first, in this order
local coming: { [string]: boolean } = {} -- planets that are still to be written, or to be tried again

---------------------------------------------------------------- how full a voxel is
-- Measured in the engine (Dec 2026): over the topmost voxel with something in it the surface lies at that voxel's bottom
-- + 2 studs + 4 times its fullness, so half a voxel further out than its share would say. The smooth materials keep
-- to that exactly; Slate, Rock, Ice, Basalt and CrackedLava are bumpy by 0.4 to 1 stud, Brick and WoodPlanks go
-- in steps. So solid ground from `low` to `high` is written as low + SKIN to high - SKIN.
local SKIN = 2
Ground.SKIN = SKIN

-- The ground a stamp can reach, local to the planet.
local function boxOf(one)
	local reach = (one.r or one.width) + VOXEL
	local box = { x0 = math.huge, z0 = math.huge, x1 = -math.huge, z1 = -math.huge }
	for _, p in one.arch or one.tunnel or { one.ball or one.hall or one.shaft } do
		box.x0, box.z0 = math.min(box.x0, p[1] - reach), math.min(box.z0, p[3] - reach)
		box.x1, box.z1 = math.max(box.x1, p[1] + reach), math.max(box.z1, p[3] + reach)
	end
	return box
end

---------------------------------------------------------------- the crust
-- One slice of a planet: SLICE x SLICE columns from the column numbers cx, cz (in voxels from the world's
-- middle). Answers the voxels to write: { region min and max in studs, materials, occupancies, water? }, or nil
-- where the planet has no ground. pause() is called after every row of columns: a slice may take longer than
-- the work of a frame.
function Ground.slice(planetId: string, cx: number, cz: number, pause: (() -> ())?)
	local P = Layout.planets[planetId]
	local relief = P.relief
	local ox, oy, oz = P.center.x, P.groundY, P.center.z
	local height, atLeast = relief.height, relief.atLeast
	local n = SLICE + 2 -- one more on each side, for the slopes
	local heights, edges = table.create(n * n, 0), table.create(n * n, 0)
	local lowest, highest, land, rim = math.huge, -math.huge, false, false
	for i = 0, n - 1 do
		local x = (cx + i - 1) * VOXEL + VOXEL / 2 - ox
		for k = 0, n - 1 do
			local z = (cz + k - 1) * VOXEL + VOXEL / 2 - oz
			local at = i * n + k + 1
			local s = atLeast(x, z, RIM)
			edges[at] = s
			local h = height(x, z, s)
			heights[at] = h
			if s > -VOXEL / 2 then
				lowest = math.min(lowest, h) -- also of the neighbours outside
				if i > 0 and i < n - 1 and k > 0 and k < n - 1 then
					land = true
					rim = rim or s < RIM
					highest = math.max(highest, h)
				end
			end
		end
		if pause then
			pause()
		end
	end
	if not land then
		return nil
	end
	local lakes = {} -- those that reach into the slice
	for _, area in Outlands.lakes(planetId) do
		local dx = math.max(cx * VOXEL - ox - area.at[1], 0, area.at[1] - (cx + SLICE) * VOXEL + ox)
		local dz = math.max(cz * VOXEL - oz - area.at[2], 0, area.at[2] - (cz + SLICE) * VOXEL + oz)
		if dx * dx + dz * dz < area.r * area.r then
			table.insert(lakes, area)
			highest = math.max(highest, area.level)
		end
	end
	-- in the wilds of a wide land a thin crust is enough
	local thin = relief.at ~= nil and not rim
	if thin then
		for _, corner in { { 0, 0 }, { SLICE, 0 }, { 0, SLICE }, { SLICE, SLICE }, { SLICE / 2, SLICE / 2 } } do
			local x, z = (cx + corner[1]) * VOXEL - ox, (cz + corner[2]) * VOXEL - oz
			thin = thin and x * x + z * z > (Relief.HEART + SLICE * VOXEL) ^ 2 and not relief.at(x, z, SLICE * VOXEL / 2)
		end
		-- nor where a stamp digs into a hill
		local x0, z0, reach = cx * VOXEL - ox, cz * VOXEL - oz, SLICE * VOXEL
		for _, one in if thin then Outlands.stamps(planetId) else {} do
			local box = boxOf(one)
			thin = thin and not (box.x1 > x0 and box.x0 < x0 + reach and box.z1 > z0 and box.z0 < z0 + reach)
		end
	end
	local bottom = if rim then math.min(-DEEP - 12, lowest - CRUST) elseif thin then lowest - CRUST - VOXEL else math.min(FLOOR, lowest - 2 * VOXEL)
	local y0 = math.floor((oy + bottom) / VOXEL)
	local y1 = math.ceil((oy + highest) / VOXEL) + 1
	local layers = y1 - y0
	local materials, occupancy, liquid = table.create(SLICE), table.create(SLICE), if #lakes > 0 then table.create(SLICE) else nil
	local air = MATERIAL.Air
	for i = 1, SLICE do
		local x = (cx + i - 1) * VOXEL + VOXEL / 2 - ox
		local mats, occs, liqs = table.create(layers), table.create(layers), table.create(layers)
		for j = 1, layers do
			mats[j], occs[j] = table.create(SLICE, air), table.create(SLICE, 0)
			if liquid then
				liqs[j] = table.create(SLICE, 0)
			end
		end
		for k = 1, SLICE do
			local at = i * n + k + 1
			local s = edges[at]
			if s > -VOXEL / 2 then
				local z = (cz + k - 1) * VOXEL + VOXEL / 2 - oz
				local h = heights[at]
				local sx, sz = (heights[at + n] - heights[at - n]) / (2 * VOXEL), (heights[at + 1] - heights[at - 1]) / (2 * VOXEL)
				local slope = math.sqrt(sx * sx + sz * sz)
				local top = MATERIAL[relief.material(x, z, slope)]
				local cliff = MATERIAL[relief.cliffAt(x, z)]
				-- at the edge the crust is thin and ragged, further in it goes down to the rock
				local low = h
				for _, side in { n, -n, 1, -1 } do
					if edges[at + side] > -VOXEL / 2 and heights[at + side] < low then
						low = heights[at + side]
					end
				end
				local under = if rim then -(THIN + TAPER * math.min(math.max(s, 0), 54)) + 9 * math.noise(x / 23, z / 23, 5.5) elseif thin then low - CRUST else bottom
				local share = math.clamp(0.5 + s / VOXEL, 0, 1)
				local topY, underY = oy + h - SKIN, oy + math.min(under, low - 3 * VOXEL) + SKIN
				local first = math.max(1, math.floor(underY / VOXEL) - y0 + 1)
				local last = math.min(layers, math.floor(topY / VOXEL) - y0 + 1)
				for j = first, last do
					local y = (y0 + j - 1) * VOXEL
					local full = (math.min(topY, y + VOXEL) - math.max(underY, y)) / VOXEL * share
					if full > 0.004 then
						mats[j][k] = if topY - y > 3 * VOXEL then cliff else top
						occs[j][k] = full
					end
				end
				local level = h
				for _, lake in lakes do
					if lake.level > level and (x - lake.at[1]) ^ 2 + (z - lake.at[2]) ^ 2 < lake.r * lake.r then
						level = lake.level
					end
				end
				if level > h then
					local surface = oy + level
					for j = math.max(1, math.floor(topY / VOXEL) - y0 + 1), math.min(layers, math.ceil(surface / VOXEL) - y0) do
						local y = (y0 + j - 1) * VOXEL
						liqs[j][k] = math.clamp((surface - y) / VOXEL, 0, 1)
					end
				end
			end
		end
		materials[i], occupancy[i] = mats, occs
		if liquid then
			liquid[i] = liqs
		end
		if pause then
			pause()
		end
	end
	return {
		min = Vector3.new(cx, y0, cz) * VOXEL,
		max = Vector3.new(cx + SLICE, y1, cz + SLICE) * VOXEL,
		materials = materials,
		occupancy = occupancy,
		liquid = liquid,
	}
end

local function writeSlice(terrain, slice)
	local region = Region3.new(slice.min, slice.max)
	if slice.liquid then
		-- ground and water in one voxel: a shore. An engine without it gets the ground alone
		local ok, err = pcall(function()
			terrain:WriteVoxelChannels(region, VOXEL, {
				SolidMaterial = slice.materials,
				SolidOccupancy = slice.occupancy,
				LiquidOccupancy = slice.liquid,
			})
		end)
		if ok then
			return
		end
		warn("Ground: no water: " .. tostring(err))
	end
	terrain:WriteVoxels(region, VOXEL, slice.materials, slice.occupancy)
end

---------------------------------------------------------------- what is no height: arches, halls, tunnels
-- The engine's own shapes come out SKIN larger in rock and SKIN smaller in air, so they are given that much less
-- or more.
local function stamp(terrain, P, one)
	local base = Vector3.new(P.center.x, P.groundY, P.center.z)
	local function at(p): Vector3
		return base + Vector3.new(p[1], p[2], p[3])
	end
	local air, mat = MATERIAL.Air, if one.mat then MATERIAL[one.mat] else nil
	local function floorOf(cf, size)
		if one.floor then
			terrain:FillBlock(cf * CFrame.new(0, -SKIN, 0), size, MATERIAL[one.floor])
		end
	end
	if one.ball then
		terrain:FillBall(at(one.ball), one.r + (if mat == air then SKIN else -SKIN), mat)
	elseif one.arch then
		local a, b = at(one.arch[1]), at(one.arch[2])
		local steps = math.ceil((b - a).Magnitude / (one.r * 0.6))
		for i = 0, steps do
			local t = i / steps
			terrain:FillBall(a:Lerp(b, t) + Vector3.new(0, one.rise * 4 * t * (1 - t) - one.r, 0), one.r - SKIN, mat)
		end
	elseif one.tunnel then
		local w, h = one.width, one.height
		for i = 1, #one.tunnel - 1 do
			local a, b = at(one.tunnel[i]), at(one.tunnel[i + 1])
			local cf, long = CFrame.lookAt((a + b) / 2, b), (b - a).Magnitude + w / 3
			terrain:FillBlock(cf * CFrame.new(0, (h - w / 2 - SKIN) / 2, 0), Vector3.new(w + 2 * SKIN, h - w / 2 + SKIN, long), air)
			terrain:FillCylinder(cf * CFrame.new(0, h - w / 2, 0) * CFrame.Angles(math.pi / 2, 0, 0), long, w / 2 + SKIN, air) -- the vault
			floorOf(cf * CFrame.new(0, -VOXEL / 2, 0), Vector3.new(w + 2 * SKIN, VOXEL, long))
		end
	elseif one.hall then
		local middle = at(one.hall)
		terrain:FillCylinder(CFrame.new(middle + Vector3.new(0, one.height / 4 - SKIN / 2, 0)), one.height / 2 + SKIN, one.r + SKIN, air)
		-- a low dome: balls round the middle
		for i = 0, 7 do
			local a = i / 8 * math.pi * 2
			terrain:FillBall(middle + Vector3.new(math.cos(a) * one.r * 0.5, one.height / 2, math.sin(a) * one.r * 0.5), one.height / 2 + SKIN, air)
		end
		terrain:FillBall(middle + Vector3.new(0, one.height / 2, 0), one.height / 2 + SKIN, air)
		if one.floor then
			terrain:FillCylinder(CFrame.new(middle - Vector3.new(0, VOXEL / 2 + SKIN, 0)), VOXEL, one.r + SKIN, MATERIAL[one.floor])
		end
	elseif one.shaft then
		local from = at(one.shaft) + Vector3.new(0, VOXEL, 0)
		local high = one.top - one.shaft[2] - VOXEL
		terrain:FillCylinder(CFrame.new(from + Vector3.new(0, high / 2, 0)), high, one.r + SKIN, air)
	end
end

---------------------------------------------------------------- the rock below
--[[ The torn underside as balls { x, y, z, radius } and standing cylinders { x, y, z, radius, height } in
world studs, all below the ground over them: rings of boulders that narrow downward and spikes that hang from them. The first
RIM_BALLS lie under the edge, all round (PlanetBuilder sets the glowing veins on them). pause() is called after every
boulder of a wide land: the ground over each is looked at, which takes a few milliseconds. Made once a planet. ]]
Ground.RIM_BALLS = 26
function Ground.rimBalls(planetId: string): number
	return math.floor(Ground.RIM_BALLS * Outlands.radius(planetId) / Relief.RADIUS)
end
local TOP = -26 -- no valley is deeper, but for the rifts of a wide land
local RINGS = { { Ground.RIM_BALLS, 388, 34, 50, 0 }, { 17, 300, 56, 78, 26 }, { 11, 192, 70, 92, 66 }, { 5, 84, 68, 88, 122 } } -- count, distance, radii, how far below TOP
local CORES = { { 372, 40 }, { 292, 46 }, { 186, 60 }, { 90, 70 } } -- radius, height, from TOP downward: they fill the middle
local SPIKES = 15

-- How high the middle of a boulder of radius r may lie at x, z (local), so that it stays under the ground everywhere over it:
-- a voxel lower, or it would show on a steep wall between two of the places that are looked at. Not under the lowest place
-- of all: that would take it off the crust where only its side reaches under a rift.
local function roomFor(relief, x: number, z: number, r: number): number
	local own, room = r + SKIN, math.huge
	for dx = -own, own, VOXEL do
		for dz = -own, own, VOXEL do
			local up = own * own - dx * dx - dz * dz
			local s = if up > 0 then relief.inside(x + dx, z + dz) else -math.huge
			if s > -VOXEL / 2 then
				room = math.min(room, relief.height(x + dx, z + dz, s) - math.sqrt(up) - VOXEL)
			end
		end
	end
	return room
end

local bodies: { [string]: { any } } = {} -- [planet] = { balls, cylinders }
function Ground.body(planetId: string, pause: (() -> ())?)
	if bodies[planetId] then
		return bodies[planetId][1], bodies[planetId][2]
	end
	local P = Layout.planets[planetId]
	local cx, cy, cz = P.center.x, P.groundY, P.center.z
	local rand = Random.new(Outlands.data(planetId).seed)
	local balls, cylinders = {}, {}
	if P.relief.at then -- a wide land: only what hangs under its edge
		local count = Ground.rimBalls(planetId)
		for i = 1, count do
			local a = (i + rand:NextNumber(-0.3, 0.3)) / count * math.pi * 2
			local r = rand:NextNumber(34, 50)
			local d = P.landRadius - 112 + rand:NextNumber(-14, 14)
			local x, z = math.cos(a) * d, math.sin(a) * d
			table.insert(balls, { cx + x, cy + math.min(TOP - r - rand:NextNumber(0, 8), roomFor(P.relief, x, z, r)), cz + z, r })
			if pause then
				pause()
			end
		end
		bodies[planetId] = { balls, cylinders }
		return balls, cylinders
	end
	for index, ring in RINGS do
		for i = 1, ring[1] do
			local a = (i + rand:NextNumber(-0.3, 0.3)) / ring[1] * math.pi * 2 + index
			local d, r = ring[2] + rand:NextNumber(-14, 14), rand:NextNumber(ring[3], ring[4])
			table.insert(balls, { cx + math.cos(a) * d, cy + TOP - ring[5] - r - rand:NextNumber(0, 8), cz + math.sin(a) * d, r })
		end
	end
	local y = TOP
	for _, core in CORES do
		table.insert(cylinders, { cx, cy + y - core[2] / 2, cz, core[1], core[2] })
		y -= core[2]
	end
	for i = 1, SPIKES do
		local a, d = (i + rand:NextNumber(-0.4, 0.4)) / SPIKES * math.pi * 2, rand:NextNumber(40, 350)
		local r = rand:NextNumber(20, 30) + 14 * (1 - d / 350)
		local top = cy + TOP - 40 - 190 * (1 - d / 350)
		local lean, turn = rand:NextNumber(0, 0.22), rand:NextNumber(0, math.pi * 2)
		local x, z = cx + math.cos(a) * d, cz + math.sin(a) * d
		while r > 4 do
			table.insert(balls, { x, top, z, r })
			top -= r * 1.05
			x, z = x + math.cos(turn) * r * lean, z + math.sin(turn) * r * lean
			r *= 0.82
		end
	end
	bodies[planetId] = { balls, cylinders }
	return balls, cylinders
end

---------------------------------------------------------------- writing
-- Does a slice (see workOf) lie under a group of stamps?
local function touches(group, slice): boolean
	local half = SLICE * VOXEL / 2
	return slice[3] + half > group.x0 and slice[3] - half < group.x1 and slice[4] + half > group.z0 and slice[4] - half < group.z1
end

-- The colours for the first frames and wherever no client sets its own: each client gives Terrain those of the planet
-- it is near (GroundColors). Where planets share a material, the first one's counts. Only once, at the start: every
-- colour set later sends all of them to the clients again.
local function paint(terrain)
	local colored, wet = {}, false
	for _, planetId in Layout.placeOrder do
		if not Layout.planets[planetId] then
			continue
		end
		local data = Outlands.data(planetId)
		for name, rgb in Outlands.palette(planetId) do
			if not colored[name] then
				colored[name] = true
				terrain:SetMaterialColor(MATERIAL[name], Color3.fromRGB(rgb[1], rgb[2], rgb[3]))
			end
		end
		if data.water and not wet then
			wet = true
			local c = data.water.color
			terrain.WaterColor = Color3.fromRGB(c[1], c[2], c[3])
			terrain.WaterWaveSize, terrain.WaterWaveSpeed = 0.03, 5 -- nearly still
			terrain.WaterReflectance, terrain.WaterTransparency = 1, 0.35
		end
	end
end

-- What is to be done on a planet; on a later try the work goes on where it stopped.
local function workOf(planetId: string): Work
	if work[planetId] then
		return work[planetId]
	end
	local P = Layout.planets[planetId]
	local size, reach = SLICE * VOXEL, P.relief.outermost
	local slices = {}
	for cx = math.floor((P.center.x - reach) / size), math.floor((P.center.x + reach) / size) do
		for cz = math.floor((P.center.z - reach) / size), math.floor((P.center.z + reach) / size) do
			-- its columns, its middle (local)
			table.insert(slices, { cx * SLICE, cz * SLICE, (cx + 0.5) * size - P.center.x, (cz + 0.5) * size - P.center.z })
		end
	end
	-- the stamps of a region, and those of the wilds that touch each other, come together and in their order, once all
	-- the ground under them is there
	local groups: { any } = {}
	for index, one in Outlands.stamps(planetId) do
		local group: any = boxOf(one)
		group.region, group.list, group.left = one.region, { { index, one } }, 0
		for i = #groups, 1, -1 do
			local other = groups[i]
			if other.region == group.region and (group.region or other.x0 < group.x1 and other.x1 > group.x0 and other.z0 < group.z1 and other.z1 > group.z0) then
				group.x0, group.z0 = math.min(group.x0, other.x0), math.min(group.z0, other.z0)
				group.x1, group.z1 = math.max(group.x1, other.x1), math.max(group.z1, other.z1)
				table.move(other.list, 1, #other.list, #group.list + 1, group.list)
				table.remove(groups, i)
			end
		end
		table.insert(groups, group)
	end
	for _, group in groups do
		table.sort(group.list, function(p, q)
			return p[1] < q[1]
		end)
		for i, item in group.list do
			group.list[i] = item[2]
		end
	end
	for _, slice in slices do
		for _, group in groups do
			group.left += if touches(group, slice) then 1 else 0
		end
	end
	local pad = P.pad.pos
	local own = { slices = slices, stamps = groups, focus = { pad.x - P.center.x, pad.z - P.center.z }, asked = {}, ahead = {}, count = #slices, all = false, fails = {}, rounds = 1 }
	work[planetId] = own
	return own
end

-- Is the ground there, NEAR studs round a point (local) of a planet?
local function standsAt(planetId: string, x: number, z: number): boolean
	local own = work[planetId]
	if not own then
		return false
	elseif own.all then
		return true
	end
	local half = SLICE * VOXEL / 2
	for _, slice in own.slices do
		if math.abs(slice[3] - x) < NEAR + half and math.abs(slice[4] - z) < NEAR + half then
			return false
		end
	end
	for _, group in own.stamps do
		if x > group.x0 - NEAR and x < group.x1 + NEAR and z > group.z0 - NEAR and z < group.z1 + NEAR then
			return false
		end
	end
	return true
end

-- Makes the stamps that have all their ground, each group in its order. One the engine refuses holds up its group only,
-- until all slices are there (`again`); after TRIES failures it is dropped, for a planet without an arch is better than none.
local function makeStamps(terrain, planetId: string, own: Work, again: boolean?)
	for i = #own.stamps, 1, -1 do
		local group = own.stamps[i]
		while group.left == 0 and #group.list > 0 and (again or not group.failed) do
			local one = group.list[1]
			local ok, err = pcall(stamp, terrain, Layout.planets[planetId], one)
			if not ok then
				group.failed = true
				own.fails[one] = (own.fails[one] or 0) + 1
				if own.fails[one] == 1 or own.fails[one] == TRIES then
					warn(`Ground: could not dig or build on {planetId}, try {own.fails[one]} of {TRIES}: {err}`)
				end
				if own.fails[one] < TRIES then
					if own.rounds < TRIES then
						break -- the next round
					end
					continue -- the last round: at once
				end
			end
			table.remove(group.list, 1)
		end
		if #group.list == 0 then
			table.remove(own.stamps, i)
		end
	end
end

-- Writes one planet: first where somebody waits, then ahead of those who are there, then from the focus outward.
-- pause() is called after every piece of work, pause(seconds) when there is nothing to do for so long.
function Ground.write(terrain, planetId: string, pause: (number?) -> ())
	local P, data, own = Layout.planets[planetId], Outlands.data(planetId), workOf(planetId)
	while #own.slices > 0 do
		local from = own.asked[1] or own.ahead[1] or own.focus
		local best, least = 1, math.huge
		for i, slice in own.slices do
			local d = (slice[3] - from[1]) ^ 2 + (slice[4] - from[2]) ^ 2
			if d < least then
				best, least = i, d
			end
		end
		local at = own.slices[best]
		local slice = Ground.slice(planetId, at[1], at[2], pause)
		if slice then
			writeSlice(terrain, slice)
		end
		table.remove(own.slices, table.find(own.slices, at))
		for _, group in own.stamps do
			group.left -= if touches(group, at) then 1 else 0
		end
		makeStamps(terrain, planetId, own)
		for _, list in { own.asked, own.ahead } do
			for i = #list, 1, -1 do
				if standsAt(planetId, list[i][1], list[i][2]) then
					table.remove(list, i)
				end
			end
		end
		pause()
	end
	while #own.stamps > 0 do -- what the engine has refused
		own.rounds += 1
		makeStamps(terrain, planetId, own, true)
		pause(if #own.stamps > 0 then AGAIN_AFTER * 2 ^ (own.rounds - 2) else nil)
	end
	own.all = true
	local rock = MATERIAL[data.cliff]
	local balls, cylinders = Ground.body(planetId, pause)
	for _, c in cylinders do
		terrain:FillCylinder(CFrame.new(c[1], c[2], c[3]), c[5], c[4], rock)
		pause()
	end
	for _, b in balls do
		terrain:FillBall(Vector3.new(b[1], b[2], b[3]), b[4], rock)
		pause()
	end
end

-- Is all the ground of this planet there?
function Ground.isWritten(planetId: string): boolean
	return work[planetId] ~= nil and work[planetId].all
end

-- Is there ground round `position`, or none to wait for?
function Ground.stands(position: Vector3): boolean
	local id = Layout.placeNear({ x = position.X, z = position.Z }, 0)
	local P = id and Layout.planets[id]
	return not id or not P or standsAt(id, position.X - P.center.x, position.Z - P.center.z)
end

-- Waits until there is ground round `position`, at most `limit` seconds; it is written before all other from now
-- on. Answers whether one can stand there: at once where there is no ground to wait for, and where it has failed too often.
function Ground.await(position: Vector3, limit: number): boolean
	local id = Layout.placeNear({ x = position.X, z = position.Z }, 0)
	local P = id and Layout.planets[id]
	if not id or not P then
		return true
	end
	local x, z = position.X - P.center.x, position.Z - P.center.z
	if standsAt(id, x, z) then
		return true
	end
	if coming[id] then
		local own = workOf(id)
		own.focus = { x, z }
		local known = false
		for _, place in own.asked do
			known = known or (place[1] - x) ^ 2 + (place[2] - z) ^ 2 < 1
		end
		if not known then
			table.insert(own.asked, { x, z, os.clock() }) -- stays until there is ground, also if this one gives up waiting
		end
		if not table.find(wanted, id) then
			table.insert(wanted, id)
		end
	end
	local waited = 0
	while coming[id] and not standsAt(id, x, z) and waited < limit do
		waited += task.wait()
	end
	return standsAt(id, x, z)
end

-- Each planet is a job of its own, so that a wanted one can go before one that is begun.
type Job = { id: string, thread: thread, tries: number, notBefore: number }

local function newThread(terrain, planetId: string): thread
	return coroutine.create(function()
		Layout.prepare(planetId, "relief", coroutine.yield)
		Ground.write(terrain, planetId, coroutine.yield)
	end)
end

-- Where the players on unfinished planets will be in a moment, if there is no ground yet: a fast one would fly out of
-- what was written for the arrival.
local function lookAhead()
	for _, own in work do
		table.clear(own.ahead)
	end
	for _, player in Players:GetPlayers() do
		local root: any = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
		if root then
			local at = root.Position + root.AssemblyLinearVelocity * LEAD
			local id = Layout.placeNear({ x = root.Position.X, z = root.Position.Z }, 0)
			if id and coming[id] and not Ground.isWritten(id) then
				local P, own = Layout.planets[id], workOf(id)
				local x, z = at.X - P.center.x, at.Z - P.center.z
				own.focus = { x, z }
				if not standsAt(id, x, z) then
					table.insert(own.ahead, { x, z })
				end
				if not table.find(wanted, id) then
					table.insert(wanted, id)
				end
			end
		end
	end
end

local turn = 0

-- The job that goes on now. First the planet where somebody has waited longest for ground to arrive on, one after the
-- other: they are held until it is there. Then those where somebody will soon be without take turns; on a server that
-- has just started, one who flies may be over missing ground for some seconds.
-- Then comes the first wanted one, or else the first in the list. nil while all wait to be tried again.
local function nextJob(jobs: { Job }): Job?
	local now = os.clock()
	local ready = {}
	for _, job in jobs do
		if job.notBefore <= now then
			ready[job.id] = job
		end
	end
	local longest, since = nil, math.huge
	for _, id in wanted do
		local asked = ready[id] and (work[id] :: any).asked[1]
		if asked and asked[3] < since then
			longest, since = id, asked[3]
		end
	end
	if longest then
		return ready[longest]
	end
	for k = 1, #wanted do
		local i = (turn + k - 1) % #wanted + 1
		local id = wanted[i]
		if ready[id] and #(work[id] :: any).ahead > 0 then
			turn = i
			return ready[id]
		end
	end
	for _, id in wanted do
		if ready[id] and not Ground.isWritten(id) then
			return ready[id]
		end
	end
	for _, job in jobs do
		if ready[job.id] then
			return job
		end
	end
	return nil
end

function Ground.start()
	local terrain = workspace.Terrain
	terrain:Clear()
	paint(terrain)
	local jobs: { Job } = {}
	for _, id in Layout.placeOrder do
		if Layout.planets[id] then
			table.insert(jobs, { id = id, thread = newThread(terrain, id), tries = 1, notBefore = 0 })
			coming[id] = true
		end
	end
	local began, looked = os.clock(), -math.huge
	while #jobs > 0 do
		if os.clock() - looked > LOOK then
			looked = os.clock()
			lookAhead()
		end
		local job = nextJob(jobs)
		if job then
			local ok, err = coroutine.resume(job.thread) -- or for how long it has nothing to do
			if ok and type(err) == "number" then
				job.notBefore = os.clock() + err
			end
			if not ok then
				local text = `Ground: could not write {job.id}, try {job.tries} of {TRIES}: {err}`
				if job.tries < TRIES then
					job.notBefore = os.clock() + AGAIN_AFTER * 2 ^ (job.tries - 1)
					job.tries += 1
					job.thread = newThread(terrain, job.id)
				else
					text ..= " (gives up)"
					coming[job.id] = nil
					table.remove(jobs, table.find(jobs, job))
				end
				warn(text)
			elseif coroutine.status(job.thread) == "dead" then
				coming[job.id] = nil
				table.remove(jobs, table.find(jobs, job))
			end
		end
		if not job or os.clock() - began > BUDGET then
			task.wait()
			began = os.clock()
		end
	end
end

return Ground
