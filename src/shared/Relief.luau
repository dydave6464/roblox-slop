--!native
-- The shape of a planet's ground, as a pure function of its data (src/shared/Outlands<Planet>.luau) and the
-- place: Layout.groundHeight answers from it, Ground writes the Terrain from it. Every number is local: studs
-- from the planet's middle, heights above its flat heartland.
local Relief = {}

Relief.HEART = 242 -- up to here the ground is flat: today's fields, arenas and spots stand there
local RISE = 56 -- over so many studs the hills come up behind it
Relief.RADIUS = 500 -- to the outermost rocks of the rim, of a planet that says nothing else
local EDGE, EDGE_WAVE, EDGE_FINE = 34, 22, 9 -- the edge lies so far inside that radius, and wanders so far in and out
local BLEND = 70 -- studs over which a region's own ground goes over into the wide land (Relief.join)
local PAINT = 196 -- about here a quarter's materials begin: they run a little into the flat heartland, or it looks like a disc
local CREST = 44 -- studs inside the edge where its broken crest begins

local noise, sqrt, abs, max, min = math.noise, math.sqrt, math.abs, math.max, math.min

local function smooth(t: number): number
	if t <= 0 then
		return 0
	elseif t >= 1 then
		return 1
	end
	return t * t * (3 - 2 * t)
end
Relief.smooth = smooth

--[[ One change of the ground. Where: `at = { x, z }`, or a way `path = { { x, z, y? }, ... }`. It is full
up to `r` studs from there and gone `edge` studs further out. What: `add` = studs up or down, `level` = a
height of its own, or (a path) the heights y along it. `rough`: studs by which its outline wanders. mat: the
ground's material where it is full (`matEdge`: also so far out). A slope stays walkable (45 degrees) while `edge` is 1.5 times the height or more. ]]
type Change = {
	at: { number }?,
	path: { { number } }?,
	r: number,
	edge: number,
	add: number?,
	level: number?,
	rough: number?,
	mat: string?,
	matEdge: number?,
	round: boolean?, -- the way round a wide land: its material goes on through the regions (wayAt)
}

--[[ What the open ground between the regions is like in one quarter, so that each is told apart from the air:
`quarters = { { from, to, ground?, patch?, cliff?, patchLength?, patchFrom?, shapes = { Shape, ... } } }`, degrees from east toward
south. The shapes come one after the other, fade out toward the next quarter, and lie under all `changes`:
  { kind = "roll", height, length }                more hills
  { kind = "ridges", height, length, width, mat? }  winding lines, `length` apart: up, or with a height below 0 down
                                                    (cracks, dry beds). width: share of `length`, 0.05 to 0.3
  { kind = "dunes", height, length, turn, mat? }    waves side by side, their crests `turn` degrees from north
  { kind = "terraces", step, riser, mat? }          all of it so far in steps; riser: the sloping share, 0.3 to 0.6
mat: the material of the line, the crest or the riser. Walkable (45 degrees)
while height / (length * width) of ridges stays below 0.35, height / length of dunes below 0.15. ]]
type Shape = {
	kind: string,
	height: number?,
	length: number?,
	width: number?,
	turn: number?,
	step: number?,
	riser: number?,
	mat: string?,
}
local SEAM = 9 -- degrees over which a quarter's shapes fade out at its sides
local SHALLOW = -9 -- valleys deeper than this get flatter: under them comes the planet's rock
local WANDER = 26 -- degrees by which the border between two quarters winds, at most

-- Materials whose surface is uneven by 0.4 stud and more: nothing that must rest on the ground stands on them.
Relief.BUMPY = { Slate = true, CrackedLava = true, Ice = true, Basalt = true, Rock = true, Brick = true, WoodPlanks = true, Concrete = true, Pavement = true }

-- How far x, z is from the nearest of a change's stretches { x, z, dx, dz, length squared, height, its rise }, and
-- the height of the way there. A change at one place has one stretch without a length.
local function farFrom(stretches, x: number, z: number): (number, number)
	local best, height = math.huge, 0
	for _, s in stretches do
		local px, pz, long = x - s[1], z - s[2], s[5]
		local t = if long > 0 then max(0, min(1, (px * s[3] + pz * s[4]) / long)) else 0
		local dx, dz = px - s[3] * t, pz - s[4] * t
		local d = dx * dx + dz * dz
		if d < best then
			best = d
			height = s[6] + s[7] * t
		end
	end
	return sqrt(best), height
end

local function stretchesOf(change)
	local path = change.path
	if not path then
		return { { change.at[1], change.at[2], 0, 0, 0, 0, 0 } }
	end
	local list = {}
	for i = 1, #path - 1 do
		local a, b = path[i], path[i + 1]
		local dx, dz, y = b[1] - a[1], b[2] - a[2], a[3] or 0
		list[i] = { a[1], a[2], dx, dz, dx * dx + dz * dz, y, (b[3] or 0) - y }
	end
	return list
end

-- A change matters only near its place, and a planet has up to two hundred: so each square of CELL studs has its own
-- list { change, the stretches that reach into it }, made when somebody first asks for it.
local CELL = 32
local function near(changes, reachOf, cx: number, cz: number)
	local x0, z0 = cx * CELL, cz * CELL
	local list = {}
	for _, change in changes do
		local reach = reachOf(change)
		local own = {}
		for _, s in change.stretches do
			if min(s[1], s[1] + s[3]) - reach <= x0 + CELL and max(s[1], s[1] + s[3]) + reach >= x0
				and min(s[2], s[2] + s[4]) - reach <= z0 + CELL and max(s[2], s[2] + s[4]) + reach >= z0 then
				table.insert(own, s)
			end
		end
		if #own > 0 then
			table.insert(list, { change = change, stretches = own })
		end
	end
	return list
end

local function shapeReach(change): number
	return change.r + change.edge + (change.rough or 0)
end
local WAVER = 4 -- studs by which the border of a material winds
local function matReach(change): number
	return if change.mat then change.r + (change.matEdge or 0) + WAVER * 1.5 else -math.huge -- noise may pass 1 a little
end

--[[ spec: seed; roll = { { height, length }, ... } the waves of the open ground; crest = height of the
broken edge; changes, in the order in which they are made; ground, patch, cliff = materials, the
first two of the smooth ones (see Ground), because everything in the heartland stands on them; patchLength;
radius of the planet; changesBefore = how many entries were taken away at the front of `changes`: the rough outline of
each comes from its number, which must stay; endless = the ground goes on beyond its edge (the inner ground of Relief.join); inside() still tells of it.
Answers { height(x, z), inside(x, z) = studs to the edge, below 0 outside, material(x, z, slope) }. ]]
function Relief.new(spec)
	local seed = (spec.seed % 977) + 0.37 -- noise is 0 at whole numbers
	local rolls = spec.roll or {}
	local crest = spec.crest or 12
	local radius = spec.radius or Relief.RADIUS
	local wide = radius / Relief.RADIUS
	local edgeMiddle, wave = radius - EDGE - EDGE_WAVE * (sqrt(wide) - 1), EDGE_WAVE * sqrt(wide)
	local edgeLeast = if spec.endless then math.huge else edgeMiddle - wave - EDGE_FINE
	local changes = {}
	for i, change: Change in spec.changes or {} do
		local own: any = table.clone(change :: any)
		own.stretches = stretchesOf(change)
		own.seed = seed + (i + (spec.changesBefore or 0)) * 3.1
		changes[i] = own
	end

	local shapesAt, matsAt = {}, {} -- [cell] = see near()
	local function nearby(cells, reachOf, x: number, z: number)
		local cx, cz = x // CELL, z // CELL
		local key = cx * 4096 + cz
		local list = cells[key]
		if not list then
			list = near(changes, reachOf, cx, cz)
			cells[key] = list
		end
		return list
	end

	local relief = { cliff = spec.cliff, outermost = edgeMiddle + wave + EDGE_FINE }

	local quarters, ownCliffs = {}, false
	-- on a wide land the border winds in longer bends, or it frays
	local wander, bend = WANDER / sqrt(wide), 95 * wide
	for i, quarter in spec.quarters or {} do
		local own = table.clone(quarter)
		own.middle, own.half = (quarter.from + quarter.to) / 2, (quarter.to - quarter.from) / 2
		own.shapes = {}
		for k, shape: Shape in quarter.shapes or {} do
			local one: any = table.clone(shape :: any)
			one.seed = seed + 120 + i * 11 + k * 2.3
			if shape.turn then
				one.along, one.across = math.cos(math.rad(shape.turn)), math.sin(math.rad(shape.turn))
			end
			own.shapes[k] = one
		end
		quarters[i] = own
		ownCliffs = ownCliffs or own.cliff ~= nil
	end

	-- The quarter at a place, and the degrees to its nearer side.
	local function quarterAt(x: number, z: number)
		local angle = math.deg(math.atan2(z, x)) + wander * noise(x / bend, z / bend, seed + 95)
		for _, quarter in quarters do
			local off = abs((angle - quarter.middle + 180) % 360 - 180)
			if off <= quarter.half then
				return quarter, quarter.half - off
			end
		end
		return nil, 0
	end

	-- The open ground without its crest and changes, and the material a shape gives it there.
	local function open(x: number, z: number, quarter, side: number): (number, string?)
		local h = 0
		for i, roll in rolls do
			h += roll[1] * noise(x / roll[2], z / roll[2], seed + i * 7)
		end
		if not quarter then
			return h, nil
		end
		local plain, mat = h, nil
		for _, shape in quarter.shapes do
			local kind = shape.kind
			if kind == "terraces" then
				local t = h / shape.step
				local whole = math.floor(t)
				local up = (t - whole - 1 + shape.riser) / shape.riser
				h = shape.step * (whole + smooth(up))
				if up > 0.12 and up < 0.95 and shape.mat then
					mat = shape.mat
				end
			elseif kind == "dunes" then
				local u = (x * shape.along + z * shape.across) / shape.length + 1.1 * noise(x / shape.length / 3.5, z / shape.length / 3.5, shape.seed)
				local s = (0.5 + 0.5 * math.sin(u * 2 * math.pi)) * max(0, min(1, 0.75 + 1.4 * noise(x / 80, z / 80, shape.seed + 1)))
				h += shape.height * s
				if s > 0.6 and shape.mat then
					mat = shape.mat
				end
			else
				local n = noise(x / shape.length, z / shape.length, shape.seed)
				if kind == "roll" then
					h += shape.height * n
				else
					local s = smooth(1 - abs(n) / shape.width)
					h += shape.height * s
					if s > 0.45 and shape.mat then
						mat = shape.mat
					end
				end
			end
		end
		h = if h < SHALLOW then SHALLOW + (h - SHALLOW) * 0.35 else h
		local share = smooth(side / SEAM)
		return plain + (h - plain) * share, if share > 0.5 then mat else nil
	end

	local function edgeAt(x: number, z: number, r: number): number
		local ux, uz = x / r, z / r
		return edgeMiddle + wave * max(-1, min(1, 1.6 * noise(ux * 2.3 * wide, uz * 2.3 * wide, seed + 50))) + EDGE_FINE * max(-1, min(1, 1.6 * noise(ux * 9 * wide, uz * 9 * wide, seed + 60)))
	end

	function relief.inside(x: number, z: number): number
		local r = sqrt(x * x + z * z)
		return if r < 1 then edgeMiddle else edgeAt(x, z, r) - r
	end

	-- `edge`: the studs to the edge, if they are known already.
	function relief.height(x: number, z: number, edge: number?): number
		local r = sqrt(x * x + z * z)
		if r <= Relief.HEART then
			return 0
		end
		local rise = smooth((r - Relief.HEART) / RISE)
		local h = open(x, z, quarterAt(x, z))
		-- the crest: teeth of rock with gaps between them
		local s = edge or (if r < edgeLeast - CREST then CREST else edgeAt(x, z, r) - r)
		if s < CREST then
			local teeth = 0.55 + 1.3 * noise(x / 46, z / 46, seed + 70) + 0.5 * noise(x / 15, z / 15, seed + 80)
			h += crest * max(0, teeth) * smooth((CREST - s) / 26)
		end
		for _, one in nearby(shapesAt, shapeReach, x, z) do
			local change = one.change
			local d, way = farFrom(one.stretches, x, z)
			if change.rough then
				local length = change.roughLength or 21
				d += change.rough * noise(x / length, z / length, change.seed)
			end
			local w = smooth((change.r + change.edge - d) / change.edge)
			if w > 0 then
				if change.add then
					h += change.add * w
				else
					h += ((change.level or way) - h) * w
				end
			end
		end
		return h * rise
	end

	-- The studs to the edge, or less than there are where they are more than `enough`: that takes no noise.
	function relief.atLeast(x: number, z: number, enough: number): number
		local r = sqrt(x * x + z * z)
		return if edgeLeast - r > enough then edgeLeast - r else edgeAt(x, z, r) - r
	end

	-- The rock under the ground there, which shows in steep walls.
	function relief.cliffAt(x: number, z: number): string
		return ownCliffs and (quarterAt(x, z) or spec).cliff or spec.cliff
	end

	-- The material of the way round the land, or nil beside it.
	function relief.wayAt(x: number, z: number): string?
		for _, one in nearby(matsAt, matReach, x, z) do
			local change = one.change
			if change.round and farFrom(one.stretches, x, z) + WAVER * noise(x / 9, z / 9, change.seed + 1) <= change.r then
				return change.mat
			end
		end
		return nil
	end

	-- slope: studs up per stud. The last change that names a material wins; then steep ground, then patches.
	function relief.material(x: number, z: number, slope: number): string
		local mats = nearby(matsAt, matReach, x, z)
		for i = #mats, 1, -1 do
			local change = mats[i].change
			local d = farFrom(mats[i].stretches, x, z) + WAVER * noise(x / 9, z / 9, change.seed + 1)
			if d <= change.r + (change.matEdge or 0) then
				return change.mat
			end
		end
		if slope > 0.95 or relief.atLeast(x, z, 9) < 9 then
			return relief.cliffAt(x, z)
		end
		local quarter, side = nil, 0
		local r2 = x * x + z * z
		if r2 > (PAINT + 70 * noise(x / 58, z / 58, seed + 97)) ^ 2 then
			local mat
			quarter, side = quarterAt(x, z)
			_, mat = open(x, z, quarter, side)
			if mat and (r2 > (Relief.HEART + 14) ^ 2 or not Relief.BUMPY[mat]) then
				return mat
			end
		end
		local length = quarter and quarter.patchLength or spec.patchLength
		local patch = noise(x / length, z / length, seed + 90)
		return if patch > (quarter and quarter.patchFrom or 0.22) then quarter and quarter.patch or spec.patch else quarter and quarter.ground or spec.ground
	end

	return relief
end

--[[ A wide land: `outer` is its ground, and in it lie round pieces of `inner`, the ground on which the regions were made,
each moved outward as a whole: { x, z = its middle in the inner ground, r, shift = { x, z } }. So the inside of a region
keeps its numbers. The answer is a relief like any other; at(x, z) gives the piece somebody is in. The way round the land
is painted on their ground too, but for steep rock and where `covered(x, z, height)` says that something lies on it. ]]
function Relief.join(outer, inner, pieces, covered: ((number, number, number) -> boolean)?)
	local relief = { cliff = outer.cliff, outermost = outer.outermost, inside = outer.inside, atLeast = outer.atLeast, inner = inner }

	local function find(x: number, z: number, more: number)
		for _, piece in pieces do
			local dx, dz = x - piece.x - piece.shift[1], z - piece.z - piece.shift[2]
			local d = dx * dx + dz * dz
			if d < (piece.r + more) ^ 2 then
				return piece, sqrt(d)
			end
		end
		return nil, 0
	end

	-- more: studs beyond its own radius that still count
	function relief.at(x: number, z: number, more: number?)
		return (find(x, z, more or 0))
	end

	function relief.height(x: number, z: number, edge: number?): number
		local piece, d = find(x, z, BLEND)
		if not piece then
			return outer.height(x, z, edge)
		end
		local own = inner.height(x - piece.shift[1], z - piece.shift[2])
		if d <= piece.r then
			return own
		end
		local h = outer.height(x, z, edge)
		return h + (own - h) * smooth(1 - (d - piece.r) / BLEND)
	end

	function relief.cliffAt(x: number, z: number): string
		return if find(x, z, BLEND / 2) then inner.cliff else outer.cliffAt(x, z)
	end

	function relief.material(x: number, z: number, slope: number): string
		local piece, d = find(x, z, BLEND)
		if piece and d < piece.r + BLEND * (0.5 + 0.6 * noise(x / 24, z / 24, 7.3)) then
			local way = if slope <= 0.95 then outer.wayAt(x, z) else nil
			if way and not (covered and covered(x, z, relief.height(x, z))) then
				return way
			end
			return inner.material(x - piece.shift[1], z - piece.shift[2], slope)
		end
		return outer.material(x, z, slope)
	end

	return relief
end

return Relief
