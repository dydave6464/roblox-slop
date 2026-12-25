-- Where the small finds lie in open space. Space is cut into cells of CELL x CELL studs; a cell's
-- finds come from its own numbers, so every call (and every server) gives the same. Pure Luau.
local Layout = require("./Layout")

local Space = {}

Space.CELL = 1000

-- Finds keep further from every place than FlightRules.OPEN_MARGIN (400), so that a player who stops
-- at one floats. The station's radius is 220.
local STATION_CLEAR = 620
local PLACE_CLEAR = 400 -- beyond a place's radius
local CELL_LIMIT = 3
local FIND_GAP = 120 -- a cell's own find keeps this far from the others, so no rock lies in a ring
local LOW, HIGH = 350, 1100

-- Finds along the direct way from the station to each planet: the first at ROUTE_START, the last
-- ROUTE_END short of the planet's edge, at most ROUTE_STEP apart. With the jitter that is at most
-- 1400 studs, under the 1800 that the slowest trip covers in 30 seconds.
local ROUTE_START = 750
local ROUTE_END = 500 -- PLACE_CLEAR and the jitter
local ROUTE_STEP = 1200
local ROUTE_JITTER_ALONG = 100
local ROUTE_JITTER_SIDE = 150
local ROUTE_JITTER_UP = 60
local ROUTE_WIDTH = 250 -- this near a route a ring points along it

-- A fall on a long flight must not cost minutes: such a route has a Lost Beacon near its middle, in
-- place of the find that is nearest to it. 0.46 to 0.54 of the way keeps it well inside the middle
-- tenth, and moves it so little that the finds beside it are still less than 1800 studs away.
local LONG_ROUTE = 6000
local BEACON_FROM, BEACON_TO = 0.46, 0.54

-- Kind and share of the finds.
local KINDS = {
	{ "drift_chest", 0.3 },
	{ "star_ore", 0.35 },
	{ "lost_beacon", 0.1 },
	{ "slipstream_ring", 0.25 },
}

-- The first flight of a new player must not feel empty: besides the ring near ROUTE_START, a Drift Chest
-- lies right beside the way to the first planet, 20 seconds from the station (60 studs/s): near enough
-- to be opened from the way itself.
local FIRST_CHEST = { along = 1200, side = -18, up = 12 }

-- Positions further out than this on x or z are broken ones. Far beyond it, a cell number plus one
-- is the same number and a loop over cells would never end.
local FAR = 1e6
local MAX_REACH = 5000

local function inSpace(position): boolean
	local x, z = position.x, position.z
	-- also false for NaN
	return type(x) == "number" and type(z) == "number" and math.abs(x) <= FAR and math.abs(z) <= FAR
end

-- a * b modulo 2^32 for whole a and b below 2^32, in halves so that every product stays exact.
local function multiply32(a: number, b: number): number
	local high, low = math.floor(a / 65536), a % 65536
	return ((high * b) % 65536 * 65536 + low * b) % 4294967296
end

-- Scrambles a whole number below 2^32 (the last step of MurmurHash3): neighbours come out unrelated.
local function scramble(n: number): number
	n = multiply32(bit32.bxor(n, bit32.rshift(n, 16)), 0x85ebca6b)
	n = multiply32(bit32.bxor(n, bit32.rshift(n, 13)), 0xc2b2ae35)
	return bit32.bxor(n, bit32.rshift(n, 16))
end

-- A repeatable sequence of numbers in [0, 1) for a pair of whole numbers (Lune has no Random).
function Space.generator(a: number, b: number): () -> number
	local state = scramble((scramble(a % 4294967296) + b) % 4294967296) % 2147483646 + 1
	return function(): number
		state = (state * 48271) % 2147483647
		return state / 2147483647
	end
end

local function cellKey(cx: number, cz: number): string
	return cx .. ":" .. cz
end

function Space.cellOf(position): (number, number)
	return math.floor(position.x / Space.CELL), math.floor(position.z / Space.CELL)
end

local function flatDistance(a, b): number
	return math.sqrt((a.x - b.x) ^ 2 + (a.z - b.z) ^ 2)
end

local function apart(pos, finds): boolean
	for _, other in finds do
		if flatDistance(pos, other.pos) < FIND_GAP and math.abs(pos.y - other.pos.y) < FIND_GAP then
			return false
		end
	end
	return true
end

local function clear(pos): boolean
	if not inSpace(pos) then
		return false
	end
	if flatDistance(pos, Layout.station.center) <= STATION_CLEAR then
		return false
	end
	for _, place in Layout.places do
		if flatDistance(pos, place.center) <= place.radius + PLACE_CLEAR then
			return false
		end
	end
	return true
end
Space.isOpen = clear -- also where the Nomad may stop

local function pickKind(roll: number): string
	local sum = 0
	for _, entry in KINDS do
		sum += entry[2]
		if roll < sum then
			return entry[1]
		end
	end
	return KINDS[#KINDS][1]
end

-- One route per built planet, in the order of Layout.placeOrder.
local routes = {}
local routeFinds = {} -- cell key -> list of { kind, pos, facing }
local function addToRoute(kind, pos, facing)
	if clear(pos) then
		local key = cellKey(Space.cellOf(pos))
		routeFinds[key] = routeFinds[key] or {}
		table.insert(routeFinds[key], { kind = kind, pos = pos, facing = facing })
	end
end
for index, id in Layout.placeOrder do
	local planet = Layout.planets[id]
	if planet then
		local start = Layout.station.center
		local length = flatDistance(planet.center, start)
		local ux, uz = (planet.center.x - start.x) / length, (planet.center.z - start.z) / length
		table.insert(routes, { x = start.x, z = start.z, ux = ux, uz = uz, length = length })

		local rand = Space.generator(index, 1009)
		local last = length - Layout.places[id].radius - ROUTE_END
		local gaps = math.max(1, math.ceil((last - ROUTE_START) / ROUTE_STEP))
		local middle = if length > LONG_ROUTE
			then math.clamp(math.round((length / 2 - ROUTE_START) / (last - ROUTE_START) * gaps), 0, gaps)
			else nil
		for i = 0, gaps do
			local along = ROUTE_START + i * (last - ROUTE_START) / gaps + (rand() * 2 - 1) * ROUTE_JITTER_ALONG
			if i == middle then
				along = math.clamp(along, BEACON_FROM * length, BEACON_TO * length)
			end
			local side = (rand() * 2 - 1) * ROUTE_JITTER_SIDE
			local pos = {
				x = start.x + ux * along - uz * side,
				y = planet.center.y + (rand() * 2 - 1) * ROUTE_JITTER_UP,
				z = start.z + uz * along + ux * side,
			}
			local rolled = pickKind(rand())
			local kind = if i == middle then "lost_beacon" else rolled
			addToRoute(kind, pos, { x = ux, z = uz })
		end
		if #routes == 1 then
			addToRoute("drift_chest", {
				x = start.x + ux * FIRST_CHEST.along - uz * FIRST_CHEST.side,
				y = planet.center.y + FIRST_CHEST.up,
				z = start.z + uz * FIRST_CHEST.along + ux * FIRST_CHEST.side,
			}, { x = ux, z = uz })
		end
	end
end

-- The direction of the route passing `pos`, if one does.
local function routeFacing(pos)
	for _, route in routes do
		local dx, dz = pos.x - route.x, pos.z - route.z
		local along = dx * route.ux + dz * route.uz
		local side = math.abs(dx * route.uz - dz * route.ux)
		if along >= 0 and along <= route.length and side <= ROUTE_WIDTH then
			return { x = route.ux, z = route.uz }
		end
	end
	return nil
end

-- The finds of one cell when `onRoute` ({ kind, pos, facing }) lie in it: those first, then the
-- cell's own, at most CELL_LIMIT together.
function Space.fillCell(cx: number, cz: number, onRoute)
	local out = {}
	if not inSpace({ x = cx * Space.CELL, z = cz * Space.CELL }) then
		return out
	end
	local function add(kind, pos, facing)
		if #out < CELL_LIMIT then
			table.insert(out, {
				id = `find:{cx}:{cz}:{#out + 1}`,
				kind = kind,
				pos = table.clone(pos),
				facing = table.clone(facing),
			})
		end
	end
	for _, f in onRoute do
		add(f.kind, f.pos, f.facing)
	end
	local rand = Space.generator(cx, cz)
	-- 0, 1 or 2 more, anywhere in the cell
	local roll = rand()
	for _ = 1, if roll < 0.45 then 0 elseif roll < 0.85 then 1 else 2 do
		local pos = {
			x = (cx + rand()) * Space.CELL,
			y = LOW + rand() * (HIGH - LOW),
			z = (cz + rand()) * Space.CELL,
		}
		local kind = pickKind(rand())
		local angle = rand() * math.pi * 2
		if clear(pos) and apart(pos, out) then
			add(kind, pos, routeFacing(pos) or { x = math.cos(angle), z = math.sin(angle) })
		end
	end
	return out
end

-- The finds of one cell: { { id, kind, pos = {x,y,z}, facing = {x,z} } }.
function Space.finds(cx: number, cz: number)
	return Space.fillCell(cx, cz, routeFinds[cellKey(cx, cz)] or {})
end

-- The cells that come within `reach` studs (flat) of any of the positions. Broken positions
-- are skipped; `reach` counts up to MAX_REACH.
function Space.activeCells(positions, reach: number): { [string]: { number } }
	local out = {}
	if not (reach >= 0) then
		return out
	end
	reach = math.min(reach, MAX_REACH)
	for _, p in positions do
		if inSpace(p) then
			local minX, minZ = Space.cellOf({ x = p.x - reach, z = p.z - reach })
			local maxX, maxZ = Space.cellOf({ x = p.x + reach, z = p.z + reach })
			for cx = minX, maxX do
				for cz = minZ, maxZ do
					local dx = math.max(cx * Space.CELL - p.x, 0, p.x - (cx + 1) * Space.CELL)
					local dz = math.max(cz * Space.CELL - p.z, 0, p.z - (cz + 1) * Space.CELL)
					if dx * dx + dz * dz <= reach * reach then
						out[cellKey(cx, cz)] = { cx, cz }
					end
				end
			end
		end
	end
	return out
end

return Space
