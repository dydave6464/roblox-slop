-- The shapes a guardian's attack marks on the ground: who stands in one (server) and the flat pieces it is
-- drawn with (client). Both come from here, so that what is drawn is what hurts. A new shape needs an
-- entry in `inside`, one in `outline` for its light edge and, unless BossFx draws it in a way of its own, one
-- in `pieces`.
--   circle  center, radius
--   line    from, to, width
--   donut   center, inner, outer: safe in its middle
--   cone    from, to (the middle of its far edge), angle (degrees from side to side); with `inner` it
--           begins that far out
--   pool    center, inner, outer, grows, stays: lands as wide as `inner`, spreads to `outer` in `grows`
--           seconds and hurts for `stays` seconds more
--   fan     as a cone, but safe nearer than `inner`; a spray crosses it from the guardian's right to its
--           left in `seconds`
-- Any zone may have `after`: seconds from the attack's landing to its own.
-- One with `safe` hurts nobody: it only shows where to go.
-- Every zone has `height`: it is drawn that high when it lands, and hurts whose feet are lower (`reaches`).
-- Points are Vector3 or anything else with X and Z; `inside` looks at them from above.
-- "ring" moves: see BossAttacks.
local GunRules = require("./GunRules")

local AttackZones = {}

-- What a jump clears (GunRules.JUMP lifts the feet 14 studs): waves and sprays over the ground.
AttackZones.LOW = 5
-- What no jump clears: a blow from above, a high breath, what breaks out of the ground. It hurts at any
-- height; its picture reaches over a jump from the top of the arena's posts, the highest place to stand on.
AttackZones.TALL = 34
local STANDS = 3 -- the middle of a character above its feet

-- height: of the middle of a character (its root) above the ground.
function AttackZones.reaches(zone, height: number): boolean
	return zone.height >= AttackZones.TALL or height - STANDS < zone.height
end

-- Whether somebody is higher than a jump takes them from the ground: they stand on something, or fly.
-- The middle of a tall avatar is up to 4.2 above its feet, hence the 2 studs more.
function AttackZones.overJump(height: number): boolean
	return height - STANDS > GunRules.JUMP + 2
end

local function flatDistance(a, b): number
	return math.sqrt((a.X - b.X) ^ 2 + (a.Z - b.Z) ^ 2)
end

local inside = {}

function inside.circle(zone, at): boolean
	return flatDistance(at, zone.center) <= zone.radius
end

function inside.line(zone, at): boolean
	local dx, dz = zone.to.X - zone.from.X, zone.to.Z - zone.from.Z
	local px, pz = at.X - zone.from.X, at.Z - zone.from.Z
	local length2 = dx * dx + dz * dz
	if length2 < 1e-6 then
		return false -- BossFx draws none either
	end
	local along = (px * dx + pz * dz) / length2
	if along < 0 or along > 1 then
		return false -- straight ends, as it is drawn: nothing behind the guardian
	end
	return math.sqrt((px - along * dx) ^ 2 + (pz - along * dz) ^ 2) <= zone.width / 2
end

function inside.donut(zone, at): boolean
	local distance = flatDistance(at, zone.center)
	return distance >= zone.inner and distance <= zone.outer
end

function inside.cone(zone, at): boolean
	local dx, dz = zone.to.X - zone.from.X, zone.to.Z - zone.from.Z
	local px, pz = at.X - zone.from.X, at.Z - zone.from.Z
	local distance, reach = math.sqrt(px * px + pz * pz), math.sqrt(dx * dx + dz * dz)
	if distance > reach or distance < (zone.inner or 0) then
		return false
	end
	return px * dx + pz * dz >= math.cos(math.rad(zone.angle / 2)) * distance * reach
end

-- since: seconds after the landing. nil before it and once the pool has dried up.
function AttackZones.poolRadius(zone, since: number): number?
	if since < 0 or since > zone.grows + zone.stays then
		return nil
	end
	return zone.inner + (zone.outer - zone.inner) * math.min(since / zone.grows, 1)
end

function inside.pool(zone, at, since): boolean
	local radius = AttackZones.poolRadius(zone, since)
	return radius ~= nil and flatDistance(at, zone.center) <= radius
end

-- When the spray comes to somebody: 0 at the guardian's right edge of the fan, 1 at the left one. Below 0
-- and above 1 for those beside the fan and behind the guardian.
function AttackZones.fanShare(zone, at): number
	local dx, dz = zone.to.X - zone.from.X, zone.to.Z - zone.from.Z
	local px, pz = at.X - zone.from.X, at.Z - zone.from.Z
	local toRight = math.deg(math.atan2(pz * dx - px * dz, px * dx + pz * dz))
	return 0.5 - toRight / zone.angle
end

-- Anywhere in the fan, wherever the spray is.
function inside.fan(zone, at): boolean
	local distance, share = flatDistance(at, zone.from), AttackZones.fanShare(zone, at)
	return distance >= zone.inner and distance <= flatDistance(zone.to, zone.from) and share >= 0 and share <= 1
end

-- How far a wave ("ring") runs, and hurts: its front, `speed` a second, until all of it is through.
function AttackZones.waveReach(zone): number
	return (zone.maxRadius or 140) + (zone.thickness or 10)
end

-- since: seconds after the zone's landing; only a pool changes with it.
function AttackZones.inside(zone, at, since: number?): boolean
	return not zone.safe and inside[zone.shape](zone, at, since or 0)
end

---------------------------------------------------------------- drawing
-- A piece is a rectangle (whole = true) or the right-angled half of one: `corner` with the sides `a` and
-- `b`, all { x, z }. The pieces of a zone touch but never overlap, for they are see-through.
local pieces = {}

local function along(angle: number, length: number)
	return { x = math.cos(angle) * length, z = math.sin(angle) * length }
end

local function moved(from, by)
	return { x = from.x + by.x, z = from.z + by.z }
end

-- Adds the part of a ring from `inner` to `outer` that lies `half` (radians) to either side of `out`.
local function sector(list, center, inner: number, outer: number, out: number, half: number, share: number?)
	local near, narrow = inner * math.cos(half), inner * math.sin(half)
	local flare = outer * math.tan(half) - narrow
	local side = out + math.pi / 2
	local edge = moved(center, along(out, outer))
	table.insert(list, { corner = moved(edge, along(side, -narrow)), a = along(out, near - outer), b = along(side, 2 * narrow), whole = true, share = share })
	for _, s in { -1, 1 } do
		table.insert(list, { corner = moved(edge, along(side, s * narrow)), a = along(out, near - outer), b = along(side, s * flare), whole = false, share = share })
	end
end

local DONUT_SECTORS = 18
function pieces.donut(zone)
	local list = {}
	for i = 1, DONUT_SECTORS do
		sector(list, { x = zone.center.X, z = zone.center.Z }, zone.inner, zone.outer, i / DONUT_SECTORS * math.pi * 2, math.pi / DONUT_SECTORS)
	end
	return list
end

-- In the order of the spray; `share`: how far it has come when it leaves the piece behind.
local FAN_STEP = 20 -- degrees, about
function pieces.fan(zone)
	local list = {}
	local count = math.ceil(zone.angle / FAN_STEP)
	local step = math.rad(zone.angle) / count
	local dx, dz = zone.to.X - zone.from.X, zone.to.Z - zone.from.Z
	local first = math.atan2(dz, dx) + math.rad(zone.angle) / 2
	for i = 1, count do
		sector(list, { x = zone.from.X, z = zone.from.Z }, zone.inner, math.sqrt(dx * dx + dz * dz), first - (i - 0.5) * step, step / 2, i / count)
	end
	return list
end

local CONE_STEP = 12 -- degrees, about: the far edge is made of straight pieces
function pieces.cone(zone)
	local list = {}
	local count = math.max(1, math.ceil(zone.angle / CONE_STEP))
	local half = math.rad(zone.angle) / count / 2
	local dx, dz = zone.to.X - zone.from.X, zone.to.Z - zone.from.Z
	local middle, reach = math.atan2(dz, dx), math.sqrt(dx * dx + dz * dz)
	local from = { x = zone.from.X, z = zone.from.Z }
	for i = 1, count do
		local out = middle + (2 * i - 1 - count) * half
		if zone.inner then
			sector(list, from, zone.inner, reach, out, half)
			continue
		end
		for _, s in { -1, 1 } do
			table.insert(list, {
				corner = moved(from, along(out, reach)),
				a = along(out, -reach),
				b = along(out + math.pi / 2, s * reach * math.tan(half)),
				whole = false,
			})
		end
	end
	return list
end

-- nil for a shape that is drawn in another way, or one this version does not know.
function AttackZones.pieces(zone)
	local draw = pieces[zone.shape]
	return draw and draw(zone)
end

-- The edge of a zone, as strips RIM wide that lie inside it. A strip: `x`, `z`, the middle of its outer side;
-- `out`, the direction (radians) in which it stops hurting; `length`; in a fan `share`, as for a piece.
AttackZones.RIM = 1
local BULGE = 0.4 -- studs that a straight strip may be off a round edge: less takes more strips
local JOINS = 0.25 -- seconds: marks that land this close together are one for whoever runs
local outline = {}

-- From `first` over `angle` (radians) toward smaller ones. side: 1 when it hurts within the radius, else -1.
local function arc(list, center, radius: number, first: number, angle: number, side: number, shares: boolean?)
	local count = math.ceil(angle / (2 * math.acos(radius / (radius + BULGE))))
	local step = angle / count
	local near = if side > 0 then radius else radius * math.cos(step / 2)
	local length = 2 * (if side > 0 then near else near + AttackZones.RIM) * math.tan(step / 2)
	for i = 1, count do
		local out = first - (i - 0.5) * step
		local at = moved(center, along(out, near))
		table.insert(list, { x = at.x, z = at.z, out = if side > 0 then out else out + math.pi, length = length, share = if shares then i / count else nil })
	end
end

local function circle(list, center, radius: number, side: number)
	arc(list, { x = center.X, z = center.Z }, radius, 0, math.pi * 2, side)
end

function outline.circle(list, zone)
	circle(list, zone.center, zone.radius, 1)
end

function outline.donut(list, zone)
	circle(list, zone.center, zone.outer, 1)
	circle(list, zone.center, zone.inner, -1)
end

function outline.pool(list, zone)
	circle(list, zone.center, zone.outer, 1)
end

function outline.ring(list, zone)
	circle(list, zone.center, AttackZones.waveReach(zone), 1)
end

function outline.line(list, zone)
	local dx, dz = zone.to.X - zone.from.X, zone.to.Z - zone.from.Z
	local length, way = math.sqrt(dx * dx + dz * dz), math.atan2(dz, dx)
	if length <= 0.1 then
		return
	end
	local middle = { x = zone.from.X + dx / 2, z = zone.from.Z + dz / 2 }
	for quarter = 0, 3 do
		local ends = quarter % 2 == 0
		local out = way + quarter * math.pi / 2
		local at = moved(middle, along(out, (if ends then length else zone.width) / 2))
		table.insert(list, { x = at.x, z = at.z, out = out, length = if ends then zone.width else length })
	end
end

function outline.cone(list, zone)
	local dx, dz = zone.to.X - zone.from.X, zone.to.Z - zone.from.Z
	local from, reach, inner = { x = zone.from.X, z = zone.from.Z }, math.sqrt(dx * dx + dz * dz), zone.inner or 0
	local angle, fan = math.rad(zone.angle), zone.shape == "fan"
	local first = math.atan2(dz, dx) + angle / 2
	arc(list, from, reach, first, angle, 1, fan)
	if inner > 0 then
		arc(list, from, inner, first, angle, -1, fan)
	end
	for share = 0, 1 do
		local way = first - share * angle
		local at = moved(from, along(way, (inner + reach) / 2))
		table.insert(list, { x = at.x, z = at.z, out = way + (0.5 - share) * math.pi, length = reach - inner, share = if fan then share else nil })
	end
end
outline.fan = outline.cone

-- zones: all marks of the attack. There is no edge where another of them goes on at the same time: only the
-- open stretches of a strip are left, looked for every LOOK studs or so.
local LOOK = 2
function AttackZones.outline(zone, zones)
	local all, others, list = {}, {}, {}
	if outline[zone.shape] then
		outline[zone.shape](all, zone)
	end
	for _, other in zones or {} do
		if other ~= zone and not other.safe and inside[other.shape] and math.abs((other.after or 0) - (zone.after or 0)) < JOINS then
			table.insert(others, other)
		end
	end
	if #others == 0 then
		return all
	end
	for _, strip in all do
		local count = math.max(1, math.round(strip.length / LOOK))
		local step, side = strip.length / count, strip.out + math.pi / 2
		local beyond = moved(strip, along(strip.out, 0.6))
		local function open(i: number): boolean
			local spot = moved(beyond, along(side, (i - 0.5) * step - strip.length / 2))
			for _, other in others do
				if AttackZones.inside(other, { X = spot.x, Z = spot.z }) then
					return false
				end
			end
			return true
		end
		local first = nil
		for i = 1, count + 1 do
			if i <= count and open(i) then
				first = first or i
			elseif first then
				local stretch = table.clone(strip)
				local middle = moved(strip, along(side, (first + i - 2) / 2 * step - strip.length / 2))
				stretch.x, stretch.z, stretch.length = middle.x, middle.z, (i - first) * step
				table.insert(list, stretch)
				first = nil
			end
		end
	end
	return list
end

return AttackZones
