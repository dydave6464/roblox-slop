-- What lies round the heartland of each planet, read from its data (Outlands<Planet>): the relief of the
-- ground and the regions with everything that has a place in them. Layout hangs both on its planets. Regions
-- hold world positions; `y` is the ground there.
local PlanetLooks = require("./PlanetLooks")
local Relief = require("./Relief")

local Outlands = {}

local DATA = {
	crystal = require("./OutlandsCrystal"),
	volcanic = require("./OutlandsVolcanic"),
	frozen = require("./OutlandsFrozen"),
	toxic = require("./OutlandsToxic"),
	celestial = require("./OutlandsCelestial"),
}
local PLAIN = { seed = 1, ground = "Slate", patch = "Slate", patchLength = 80, cliff = "Slate" } -- a planet without a file

Outlands.RADIUS = Relief.RADIUS
Outlands.INNER = 262 -- where the regions begin, in studs from the planet's middle
Outlands.PAD_RADIUS = 7
local SPOT_RADIUS = 8
local NODES_FROM, NODES_TO = 276, 440
local STEEPEST = 0.55 -- studs up per stud where a mineral may grow
local CLUSTER = 6 -- minerals that stand together, so that a way there is worth it
local CLUSTER_ROOM = 30
local NODE_GAP = 12

local PIECE_AT, PIECE_RADIUS = 356, 205 -- the round piece of ground a region of a wide land is: its middle as made, its radius

function Outlands.data(planetId: string)
	return DATA[planetId] or PLAIN
end

-- The colour { r, g, b } of each ground material of a planet, by the material's name. The names of colours in the data
-- ("top", "rock") are those of PlanetLooks.
function Outlands.palette(planetId: string): { [string]: { number } }
	local look, out = PlanetLooks.of(planetId), {}
	for name, color in Outlands.data(planetId).colors or {} do
		out[name] = if type(color) == "string" then look[color] else color
	end
	return out
end

function Outlands.radius(planetId: string): number
	return Outlands.data(planetId).radius or Relief.RADIUS
end

-- The region in whose quarter a place of the data lies.
local function quarterOf(data, x: number, z: number)
	local angle = math.deg(math.atan2(z, x)) % 360
	for _, region in data.regions or {} do
		if angle >= region.from and angle < region.to then
			return region
		end
	end
	return nil
end

-- How far (studs in x and z) that place lies from where its numbers say: regions of a wide land are moved outward as
-- a whole, with everything in them (`shift` of a region).
function Outlands.shiftAt(planetId: string, x: number, z: number): (number, number)
	local region = quarterOf(Outlands.data(planetId), x, z)
	local shift = region and region.shift
	if shift then
		return shift[1], shift[2]
	end
	return 0, 0
end

local function moved(p, dx: number, dz: number)
	return { p[1] + dx, p[2], p[3] + dz }
end

-- The stamps where they really are, each with the id of its region.
function Outlands.stamps(planetId: string)
	local data, out = Outlands.data(planetId), {}
	for i, stamp in data.stamps or {} do
		local first = stamp.ball or stamp.hall or stamp.shaft or (stamp.arch or stamp.tunnel)[1]
		local region, dx, dz = quarterOf(data, first[1], first[3]), Outlands.shiftAt(planetId, first[1], first[3])
		local one = table.clone(stamp)
		one.region = region and region.id
		for _, key in { "ball", "hall", "shaft" } do
			one[key] = stamp[key] and moved(stamp[key], dx, dz)
		end
		for _, key in { "arch", "tunnel" } do
			if stamp[key] then
				one[key] = {}
				for k, p in stamp[key] do
					one[key][k] = moved(p, dx, dz)
				end
			end
		end
		out[i] = one
	end
	for _, stamp in if data.wilds then data.wilds.stamps or {} else {} do
		table.insert(out, stamp) -- those of the wilds have real places
	end
	return out
end

-- The same for the lakes.
function Outlands.lakes(planetId: string)
	local water, out = Outlands.data(planetId).water, {}
	for i, area in if water then water.areas else {} do
		local dx, dz = Outlands.shiftAt(planetId, area.at[1], area.at[2])
		out[i] = { at = { area.at[1] + dx, area.at[2] + dz }, r = area.r, level = area.level }
	end
	local wilds = Outlands.data(planetId).wilds
	for _, area in if wilds and wilds.water then wilds.water.areas else {} do
		table.insert(out, area)
	end
	return out
end

---------------------------------------------------------------- the wilds
--[[ The wide land between the heartland and the regions, `wilds` in the data. All its numbers are real: studs from the
planet's middle (x east, z south), heights above the heartland; a height that is left out is the ground's own. What
stands at the top of Relief.new's spec may stand here too (roll, crest, quarters, changes ...). Besides:
  stamps, water = { areas }   as beside `changes`, but at their real places
  sights = { { id, at = { x, z }, radius, flats = { { x, z, r, y? } }, nodes = { [tier] = count }, pad = { x, z, y? }? } }
                              what there is to find; the numbers in flats and pad count from `at`. SIGHTS[id] of the
                              planet's builder sets it up (RegionBuilder). wet = true: its middle lies in its own shallow
                              pool on purpose
  pads = { { x, z, y? } }     one a quarter
  path = { points = { { x, z, y? } }, mat, width? }  once round through all four regions and back to its beginning.
                              Inside a region it is only painted on the region's own ground. `path` of a quarter: its material there.
  far = { { at = { x, up, z }, size = { x, y, z }, color, kind? } }  what of it shows from afar and from space as one simple
                              shape: its middle (up: above the ground there) and size in studs (FarShape.marks) ]]
local PATH_STEP = 40 -- studs between two of the places by which the path follows the ground
local PATH_STEEP = 0.36 -- studs up per stud on it, at most: what is steeper is cut or filled
local PATH_WIDTH, PATH_EDGE = 9, 22

-- The builders below take up to a tenth of a second on a slow device, so all of them call `pause` between their steps.
local function noPause() end

-- The places of the round path { x, z, y, own = the ground is a region's }, the last one before the first again.
local function roundPath(path, joined, pause: () -> ())
	local out = {}
	for i, a in path.points do
		local b = path.points[i % #path.points + 1]
		local dx, dz = b[1] - a[1], b[2] - a[2]
		local steps = math.max(1, math.round(math.sqrt(dx * dx + dz * dz) / PATH_STEP))
		for k = 0, steps - 1 do
			local x, z = a[1] + dx * k / steps, a[2] + dz * k / steps
			local own = joined.at(x, z) ~= nil
			table.insert(out, { x, z, if k == 0 and a[3] and not own then a[3] else joined.height(x, z), own = own, fixed = own or (k == 0 and a[3] ~= nil) })
		end
		pause()
	end
	-- lower the tops and lift the hollows between two neighbours until nothing is too steep
	for _ = 1, 400 do
		local worst = 0
		for i, p in out do
			local q = out[i % #out + 1]
			local far = math.sqrt((p[1] - q[1]) ^ 2 + (p[2] - q[2]) ^ 2)
			local over = math.abs(q[3] - p[3]) - PATH_STEEP * far
			if over > 0 and not (p.fixed and q.fixed) then
				worst = math.max(worst, over)
				local toward = if q[3] > p[3] then 1 else -1
				local share = if p.fixed then 0 elseif q.fixed then 1 else 0.5
				p[3] += toward * over * share
				q[3] -= toward * over * (1 - share)
			end
		end
		if worst < 0.05 then
			break
		end
		pause()
	end
	return out
end

-- `spec` of the wide ground with the flat places and the path of the wilds in it, and the path. join(spec): the relief.
local function wildGround(wilds, spec, join, pause: () -> ())
	spec.changes = table.clone(spec.changes or {})
	local before = join(spec)
	local flats = {}
	local function flat(x, z, y, r, edge)
		table.insert(flats, { at = { x, z }, r = r, edge = edge, level = y or before.height(x, z) })
	end
	for _, sight in wilds.sights or {} do
		for _, f in sight.flats or {} do
			flat(sight.at[1] + f[1], sight.at[2] + f[2], f[4], f[3], math.max(14, f[3] * 0.7))
		end
		if sight.pad then
			flat(sight.at[1] + sight.pad[1], sight.at[2] + sight.pad[2], sight.pad[3], Outlands.PAD_RADIUS + 2, 18)
		end
		pause()
	end
	for _, pad in wilds.pads or {} do
		flat(pad[1], pad[2], pad[3], Outlands.PAD_RADIUS + 2, 18)
	end
	table.move(flats, 1, #flats, #spec.changes + 1, spec.changes)
	local path = nil
	if wilds.path then
		path = roundPath(wilds.path, join(spec), pause)
		local width = (wilds.path.width or PATH_WIDTH) / 2
		-- one way for each stretch of the same material, the next one from where it ends
		local first, list, mat = #spec.changes - #flats + 1, nil, nil
		for i, p in path do
			local own = wilds.path.mat
			for _, quarter in wilds.quarters or {} do
				local angle = math.deg(math.atan2(p[2], p[1])) % 360
				own = if quarter.path and angle >= quarter.from and angle < quarter.to then quarter.path else own
			end
			if own ~= mat then
				list, mat = {}, own
				-- before the flat places: those stay flat where the path touches them
				table.insert(spec.changes, first, { path = list, r = width, edge = PATH_EDGE, mat = mat, matEdge = 0, round = true })
				table.insert(list, p)
			end
			table.insert(list, path[i % #path + 1])
		end
	end
	return path
end

-- Circles { x, z, radius } on the ground that the stamps of a planet cover.
local function footprints(stamps)
	local out = {}
	for _, stamp in stamps or {} do
		local at = stamp.ball or stamp.hall or stamp.shaft
		if at then
			table.insert(out, { at[1], at[3], stamp.r })
		else
			local list, r = stamp.arch or stamp.tunnel, (stamp.width or 0) / 2 + (stamp.r or 0)
			for i = 1, #list - 1 do
				local a, b = list[i], list[i + 1]
				local steps = math.max(1, math.ceil(math.sqrt((a[1] - b[1]) ^ 2 + (a[3] - b[3]) ^ 2) / math.max(r, 4)))
				for k = 0, steps do
					local t = k / steps
					table.insert(out, { a[1] + (b[1] - a[1]) * t, a[3] + (b[3] - a[3]) * t, r })
				end
			end
		end
	end
	return out
end

local paths = {} -- [planet id] = the places of its round path

-- The relief with the flat places for all that stands in the regions. In a wide land (`wilds` in the data: the
-- fields in which the wide ground differs) the regions lie in it as pieces of the ground they were made on.
function Outlands.relief(planetId: string, pause: (() -> ())?)
	local data = Outlands.data(planetId)
	local inner = Outlands.innerRelief(data)
	if not data.wilds then
		return inner
	end
	local spec = table.clone(data)
	for key, value in data.wilds do
		spec[key] = value
	end
	spec.sights, spec.pads, spec.path, spec.stamps, spec.far = nil, nil, nil, nil, nil
	local pieces = {}
	for i, region in data.regions do
		local middle = math.rad((region.from + region.to) / 2)
		pieces[i] = { x = math.cos(middle) * PIECE_AT, z = math.sin(middle) * PIECE_AT, r = PIECE_RADIUS, shift = region.shift, id = region.id }
	end
	local function join(own)
		return Relief.join(Relief.new(own), inner, pieces)
	end
	local rest = pause or noPause
	rest()
	paths[planetId] = wildGround(data.wilds, spec, join, rest)
	rest()
	-- the way is not painted under water, nor where a rock, an arch or a hall stands on the old ground
	local lakes, stones = Outlands.lakes(planetId), footprints(Outlands.stamps(planetId))
	return Relief.join(Relief.new(spec), inner, pieces, function(x, z, height)
		for _, lake in lakes do
			if height < lake.level and (x - lake.at[1]) ^ 2 + (z - lake.at[2]) ^ 2 < lake.r ^ 2 then
				return true
			end
		end
		for _, circle in stones do
			if (x - circle[1]) ^ 2 + (z - circle[2]) ^ 2 < circle[3] ^ 2 then
				return true
			end
		end
		return false
	end)
end

function Outlands.innerRelief(data)
	local spec = table.clone(data)
	if data.wilds then
		spec.radius, spec.endless, spec.crest = nil, true, 0
	end
	spec.changes = table.clone(data.changes or {})
	local function flat(x, z, y, r, edge)
		table.insert(spec.changes, { at = { x, z }, r = r, edge = edge, level = y })
	end
	for _, region in data.regions or {} do
		local mark = region.landmark
		flat(mark[1], mark[2], mark[3], mark[4], 14)
		flat(region.spot[1], region.spot[2], region.spot[3], SPOT_RADIUS, 16)
		for _, pad in region.pads do
			flat(pad[1], pad[2], pad[3], Outlands.PAD_RADIUS + 2, 18)
		end
	end
	return Relief.new(spec)
end

local BED = { { 3, 0 }, { -3, 0 }, { 0, 3 }, { 0, -3 } } -- studs round a mineral

-- How much the ground rises over the footprint of something `reach` studs wide each way, and its lowest height.
local function lie(relief, x: number, z: number, reach: number): (number, number)
	local lowest, highest = math.huge, -math.huge
	for _, d in { { 0, 0 }, { reach, 0 }, { -reach, 0 }, { 0, reach }, { 0, -reach } } do
		local h = relief.height(x + d[1], z + d[2])
		lowest, highest = math.min(lowest, h), math.max(highest, h)
	end
	return highest - lowest, lowest
end

-- The lowest height round a mineral there, or nil where none may grow: on a slope, or on uneven rock, where it would hang
-- over the ground or sink into it. A cluster can need thousands of tries for its last mineral, so what is
-- soonest known comes first: the material does not depend on a slope that is walkable.
local function bedFor(relief, x: number, z: number): number?
	if Relief.BUMPY[relief.material(x, z, 0)] then
		return nil
	end
	local middle = relief.height(x, z)
	local lowest, highest = middle, middle
	for _, d in BED do
		local h = relief.height(x + d[1], z + d[2])
		lowest, highest = math.min(lowest, h), math.max(highest, h)
		if (highest - lowest) / 6 >= STEEPEST or middle - lowest >= 1.8 then
			return nil
		end
	end
	return lowest
end

--[[ The regions of a planet with world positions, and the circles (local) that nothing else may stand in:
{ id, planetId, name, from, to, middle, landmark = { pos, radius }, spot = { id, chest, look }, pads = { { pos, radius } },
nodes = { [tier] = { pos } }, shift = { x, z }, piece = { x, z, radius } (wide lands) }. rand() gives [0, 1). ]]
function Outlands.regions(planetId: string, center, relief, rand: () -> number, pause: (() -> ())?)
	local rest = pause or noPause
	local data = Outlands.data(planetId)
	local keepOut = {}
	local wide = data.wilds ~= nil
	relief = relief.inner or relief -- from here on in the numbers of the data
	local function world(x, z, y)
		return { x = center.x + x, y = center.y + y, z = center.z + z }
	end
	for _, circle in footprints(data.stamps) do
		table.insert(keepOut, { circle[1], circle[2], circle[3] + 3 })
	end
	local regions = {}
	for _, r in data.regions or {} do
		local mark, spot = r.landmark, r.spot
		local out = math.sqrt(spot[1] ^ 2 + spot[2] ^ 2)
		local region = {
			id = r.id,
			key = planetId .. "_" .. r.id, -- in a save: a discovered region, an opened chest
			planetId = planetId,
			name = r.name,
			from = r.from,
			to = r.to,
			landmark = { pos = world(mark[1], mark[2], mark[3]), radius = mark[4] },
			-- the chest looks toward the planet's middle
			spot = { chest = world(spot[1], spot[2], spot[3]), look = { x = -spot[1] / out, z = -spot[2] / out }, radius = SPOT_RADIUS },
			pads = {},
			nodes = {},
		}
		local middle = math.rad((r.from + r.to) / 2)
		region.middle = world(math.cos(middle) * 370, math.sin(middle) * 370, relief.height(math.cos(middle) * 370, math.sin(middle) * 370))
		table.insert(keepOut, { mark[1], mark[2], mark[4] + 6 })
		table.insert(keepOut, { spot[1], spot[2], SPOT_RADIUS + 3 })
		for _, pad in r.pads do
			table.insert(region.pads, { pos = world(pad[1], pad[2], pad[3]), radius = Outlands.PAD_RADIUS })
			table.insert(keepOut, { pad[1], pad[2], Outlands.PAD_RADIUS + 9 })
		end
		table.insert(regions, region)
	end
	local ways = {} -- the paths stay free, or somebody has to mine a way through
	for _, change in data.changes or {} do
		if change.path and not change.add then
			table.insert(ways, change)
		end
	end

	local placed = {}
	local function free(x: number, z: number, room: number, gap: number): boolean
		for _, k in keepOut do
			if (x - k[1]) ^ 2 + (z - k[2]) ^ 2 < (k[3] + room) ^ 2 then
				return false
			end
		end
		for _, area in if data.water then data.water.areas else {} do
			if relief.height(x, z) < area.level + 1.5 and (x - area.at[1]) ^ 2 + (z - area.at[2]) ^ 2 < (area.r + room) ^ 2 then
				return false
			end
		end
		for _, q in placed do
			if (x - q[1]) ^ 2 + (z - q[2]) ^ 2 < gap * gap then
				return false
			end
		end
		return true
	end
	for i, region in regions do
		local wanted = {}
		for tier, count in data.regions[i].nodes do
			table.insert(wanted, { tier, count })
		end
		table.sort(wanted, function(a, b)
			return a[1] < b[1]
		end)
		local list, total = {}, 0
		for _, entry in wanted do
			total += entry[2]
			region.nodes[entry[1]] = {}
		end
		while #list < total do -- the tiers in turn, so that each cluster has some of all
			for _, entry in wanted do
				if entry[2] > 0 then
					entry[2] -= 1
					table.insert(list, entry[1])
				end
			end
		end
		local clusters, tries = {}, 0
		local half = math.rad((region.from + region.to) / 2)
		local pieceX, pieceZ = math.cos(half) * PIECE_AT, math.sin(half) * PIECE_AT
		local from, span = math.rad(region.from + 5), math.rad(region.to - region.from - 10)
		local function somewhere(): (number, number)
			local a = from + rand() * span
			local d = math.sqrt(NODES_FROM ^ 2 + rand() * (NODES_TO ^ 2 - NODES_FROM ^ 2))
			return math.cos(a) * d, math.sin(a) * d
		end
		while #clusters < math.ceil(total / CLUSTER) and tries < 2000 do
			tries += 1
			if tries % 8 == 0 then
				rest()
			end
			local x, z = somewhere()
			local apart = true
			for _, c in clusters do
				apart = apart and (x - c[1]) ^ 2 + (z - c[2]) ^ 2 > 70 ^ 2
			end
			if apart and (not wide or (x - pieceX) ^ 2 + (z - pieceZ) ^ 2 < (PIECE_RADIUS - 8) ^ 2) and free(x, z, 4, 0) and lie(relief, x, z, 9) / 18 < STEEPEST then
				table.insert(clusters, { x, z })
			end
		end
		tries = 0
		local n = 0
		while n < total and tries < 8000 do
			tries += 1
			if tries % 8 == 0 then
				rest()
			end
			local x, z
			if tries < 5000 and #clusters > 0 then
				local c = clusters[(n // CLUSTER) % #clusters + 1]
				local a, d = rand() * math.pi * 2, math.sqrt(rand()) * CLUSTER_ROOM
				x, z = c[1] + math.cos(a) * d, c[2] + math.sin(a) * d
			else
				x, z = somewhere()
			end
			local angle, far = math.deg(math.atan2(z, x)) % 360, math.sqrt(x * x + z * z)
			if angle < region.from or angle > region.to or far < Outlands.INNER or far > NODES_TO + 10 or not free(x, z, 4, NODE_GAP) then
				continue
			end
			if wide and (x - pieceX) ^ 2 + (z - pieceZ) ^ 2 > (PIECE_RADIUS - 8) ^ 2 then
				continue
			end
			local onWay = false
			for _, way in ways do
				for k = 1, #way.path - 1 do
					local a, b = way.path[k], way.path[k + 1]
					local bx, bz = b[1] - a[1], b[2] - a[2]
					local t = math.clamp(((x - a[1]) * bx + (z - a[2]) * bz) / (bx * bx + bz * bz), 0, 1)
					onWay = onWay or (x - a[1] - bx * t) ^ 2 + (z - a[2] - bz * t) ^ 2 < 7 ^ 2
				end
			end
			local lowest = if onWay then nil else bedFor(relief, x, z)
			if lowest then
				n += 1
				table.insert(placed, { x, z })
				table.insert(keepOut, { x, z, 5 })
				table.insert(region.nodes[list[n]], world(x, z, lowest))
			end
		end
		assert(n == total, `Outlands: could not place {total} minerals in {region.key} (placed {n})`)
	end
	-- all of it was found in the numbers of the data; now each region goes where it belongs
	for i, region in regions do
		local shift = data.regions[i].shift
		region.shift = { x = if shift then shift[1] else 0, z = if shift then shift[2] else 0 }
		if wide then -- the ground it was made on ends here
			local half = math.rad((region.from + region.to) / 2)
			region.piece = { x = center.x + math.cos(half) * PIECE_AT + region.shift.x, z = center.z + math.sin(half) * PIECE_AT + region.shift.z, radius = PIECE_RADIUS }
		end
		if shift then
			local function move(p)
				p.x += shift[1]
				p.z += shift[2]
			end
			move(region.landmark.pos)
			move(region.spot.chest)
			move(region.middle)
			for _, pad in region.pads do
				move(pad.pos)
			end
			for _, list in region.nodes do
				for _, pos in list do
					move(pos)
				end
			end
		end
	end
	if wide then
		for _, circle in keepOut do
			local dx, dz = Outlands.shiftAt(planetId, circle[1], circle[2])
			circle[1] += dx
			circle[2] += dz
		end
	end
	return regions, keepOut
end

---------------------------------------------------------------- what stands in the wilds
local function hash(text: string): number
	local h = 5381
	for i = 1, #text do
		h = (h * 33 + string.byte(text, i)) % 2147483647
	end
	return h
end

--[[ What stands in the wilds, with world positions, or nil on a planet without them:
{ sights = { { id, key, planetId, pos, radius, seed, flats = { { pos, radius } }, pad = { pos, radius }?, nodes = { [tier] = { pos } } } },
  pads = { { pos, radius, id } } = those of the sights too, path = { pos } }
Its circles are added to `keepOut`. rngOf(seed) gives a function for numbers in [0, 1). ]]
function Outlands.wilds(planetId: string, center, relief, keepOut, rngOf: (number) -> () -> number, pause: (() -> ())?)
	local rest = pause or noPause
	local data = Outlands.data(planetId)
	local wilds = data.wilds
	if not wilds then
		return nil
	end
	local function world(x, z)
		return { x = center.x + x, y = center.y + relief.height(x, z), z = center.z + z }
	end
	local out = { sights = {}, pads = {}, path = {} }
	local own = {} -- circles
	for _, circle in footprints(wilds.stamps) do
		table.insert(own, { circle[1], circle[2], circle[3] + 3 })
	end
	local function addPad(x, z, id)
		local pad = { pos = world(x, z), radius = Outlands.PAD_RADIUS, id = id }
		table.insert(out.pads, pad)
		table.insert(own, { x, z, Outlands.PAD_RADIUS + 9 })
		return pad
	end
	for i, pad in wilds.pads or {} do
		addPad(pad[1], pad[2], `{planetId}_wilds_{i}`)
	end
	for i, p in paths[planetId] or {} do
		table.insert(out.path, world(p[1], p[2]))
		if i % 8 == 0 then
			rest()
		end
	end
	for i, p in paths[planetId] or {} do
		local q = paths[planetId][i % #paths[planetId] + 1]
		for t = 0, 0.75, 0.25 do -- circles close enough that nothing stands on the way
			local x, z = p[1] + (q[1] - p[1]) * t, p[2] + (q[2] - p[2]) * t
			if not relief.at(x, z) then
				table.insert(own, { x, z, 8 })
			end
		end
		if i % 8 == 0 then
			rest()
		end
	end
	local waters = if wilds.water then wilds.water.areas else {}
	for _, s in wilds.sights or {} do
		local sight = {
			id = s.id, key = `{planetId}_{s.id}`, planetId = planetId, pos = world(s.at[1], s.at[2]), radius = s.radius,
			seed = hash(`{planetId}_{s.id}`), flats = {}, nodes = {}, pad = nil :: any,
		}
		for _, f in s.flats or {} do
			local x, z = s.at[1] + f[1], s.at[2] + f[2]
			table.insert(sight.flats, { pos = world(x, z), radius = f[3] })
			table.insert(own, { x, z, f[3] + 4 })
		end
		if s.pad then
			sight.pad = addPad(s.at[1] + s.pad[1], s.at[2] + s.pad[2], `{sight.key}_pad`)
		end
		table.insert(out.sights, sight)
		rest()
	end
	-- the minerals last: they know then where all else stands
	local placed = {}
	for i, s in wilds.sights or {} do
		local rand = rngOf(out.sights[i].seed)
		local total, tries, n = 0, 0, 0
		local wanted = {}
		for _, tier in { "common", "uncommon", "special", "outland" } do
			for _ = 1, (s.nodes or {})[tier] or 0 do
				table.insert(wanted, tier)
				total += 1
			end
			if (s.nodes or {})[tier] then
				out.sights[i].nodes[tier] = {}
			end
		end
		while n < total and tries < 6000 do
			tries += 1
			if tries % 8 == 0 then
				rest()
			end
			local a, d = rand() * math.pi * 2, math.sqrt(rand()) * s.radius
			local x, z = s.at[1] + math.cos(a) * d, s.at[2] + math.sin(a) * d
			local clear = relief.inside(x, z) > 30 and not relief.at(x, z, 10)
			for _, k in own do
				clear = clear and (x - k[1]) ^ 2 + (z - k[2]) ^ 2 > (k[3] + 5) ^ 2
			end
			for _, q in placed do
				clear = clear and (x - q[1]) ^ 2 + (z - q[2]) ^ 2 > NODE_GAP ^ 2
			end
			if not clear then
				continue
			end
			local lowest = bedFor(relief, x, z)
			if not lowest then
				continue
			end
			for _, area in waters do
				clear = clear and not (lowest < area.level + 1.5 and (x - area.at[1]) ^ 2 + (z - area.at[2]) ^ 2 < area.r ^ 2)
			end
			if clear then
				n += 1
				table.insert(placed, { x, z })
				table.insert(out.sights[i].nodes[wanted[n]], { x = center.x + x, y = center.y + lowest, z = center.z + z })
			end
		end
		assert(n == total, `Outlands: could not place {total} minerals round the sight {s.id} of {planetId} (placed {n})`)
	end
	table.move(own, 1, #own, #keepOut + 1, keepOut)
	for _, q in placed do
		table.insert(keepOut, { q[1], q[2], 5 })
	end
	return out
end

return Outlands
