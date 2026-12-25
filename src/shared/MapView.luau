-- What the star map and the tracker show, and where. Plain numbers and tables (no Roblox types):
-- the client draws it, the server uses the same rules for what may be tracked.
-- `revealed` is a set of place ids whose direction a Lost Beacon has shown this session.
local Catalog = require("./Catalog")
local Explore = require("./Explore")
local Format = require("./Format")
local Layout = require("./Layout")
local RegionRules = require("./RegionRules")

local MapView = {}

local UNKNOWN = "???"
local NAMED = Catalog.planetOrder[1] -- First Flight sends new players there, also by the map: it has its name from the start
local EDGE_MINUTES = 5 -- the outer ring

MapView.RINGS = { 1, 3, 5 }
MapView.HINT_RADIUS = 0.94 -- a revealed place shows only its direction, near the rim
MapView.CONFIRM_SECONDS = 4
MapView.NOMAD = "nomad" -- what the client tracks while it follows the Nomad; the server never hears of it
MapView.HIDE_DISTANCE = 300 -- the tracker is hidden this near its target

-- How large everything on the map is, in design pixels. planet, hidden, arena: radius of a ball; text: size of a name,
-- letter: a wide guess of one letter, line: its height; edge: from the rim to the edge of the pane; reach: of a
-- finger; ring: from a ball to the outside of the ring around a tracked one, event: of that around an event;
-- station: half its width.
export type Look = {
	planet: number, hidden: number, arena: number, text: number, letter: number, line: number,
	edge: number, reach: number, ring: number, event: number, station: number,
}
MapView.LOOKS = {
	desktop = { planet = 34, hidden = 26, arena = 20, text = 20, letter = 11, line = 24, edge = 44, reach = 46, ring = 10, event = 14, station = 15 } :: Look,
	phone = { planet = 18, hidden = 14, arena = 11, text = 16, letter = 9, line = 19, edge = 24, reach = 30, ring = 7, event = 9, station = 10 } :: Look,
}

local function isFinite(n): boolean
	return type(n) == "number" and n == n and math.abs(n) ~= math.huge
end

---------------------------------------------------------------- positions
-- Distance and minutes of every place, nearest first. Farther places assume faster wings, so
-- minutes are read between these points rather than at one speed.
local SCALE_POINTS = { { 0, 0 } }
do
	local c = Layout.station.center
	local points = {}
	for _, place in Layout.places do
		local distance = math.sqrt((place.center.x - c.x) ^ 2 + (place.center.z - c.z) ^ 2)
		table.insert(points, { distance, place.minutes * Layout.SPACE_SCALE })
	end
	table.sort(points, function(a, b)
		return a[1] < b[1]
	end)
	for _, point in points do
		local last = SCALE_POINTS[#SCALE_POINTS]
		if point[1] > last[1] + 1 and point[2] > last[2] then
			table.insert(SCALE_POINTS, point)
		end
	end
end

-- Minutes of flight from the station to a point this far away.
function MapView.minutesAt(distance: number): number
	if not isFinite(distance) or distance <= 0 then
		return 0
	end
	local a, b = SCALE_POINTS[1], SCALE_POINTS[2]
	for i = 2, #SCALE_POINTS do
		a, b = SCALE_POINTS[i - 1], SCALE_POINTS[i]
		if distance <= b[1] then
			break
		end
	end
	return a[2] + (distance - a[1]) * (b[2] - a[2]) / (b[1] - a[1])
end

-- Where a ring lies, 0 (station) to 1 (rim). The root gives the near places more room.
function MapView.ringRadius(minutes: number): number
	return math.sqrt(math.clamp(minutes / EDGE_MINUTES, 0, 1))
end

-- A world position on the map: x to the right, y down, the rim at distance 1.
function MapView.point(pos)
	local dx, dz = pos.x - Layout.station.center.x, pos.z - Layout.station.center.z
	local distance = math.sqrt(dx * dx + dz * dz)
	if not isFinite(distance) or distance < 1e-3 then
		return { x = 0, y = 0 }
	end
	local radius = MapView.ringRadius(MapView.minutesAt(distance))
	return { x = dx / distance * radius, y = dz / distance * radius }
end

-- The middle of the map and the length of its radius, in a pane of this size.
function MapView.frame(width: number, height: number, look: Look): (number, number, number)
	return width / 2, height / 2, math.max(math.min(width, height) / 2 - look.edge, 0)
end

---------------------------------------------------------------- times
function MapView.flightSeconds(distance: number, speed: number): number
	return if speed > 0 then distance / speed else 0
end

---------------------------------------------------------------- places
local function spotOf(id)
	if type(id) ~= "string" or not table.find(Layout.spotIds, id) then
		return nil, nil
	end
	local planetId, spotId = string.match(id, "^(.-)_(%a+)$")
	return Layout.planets[planetId].spots[spotId], planetId
end

local function placeOf(id)
	local place = if type(id) == "string" then Layout.places[id] else nil
	return if place and not place.soon then place else nil
end

local function placeTime(place): string
	return Format.time(place.minutes * Layout.SPACE_SCALE * 60)
end

-- Only what the player can see on the map: anything else would give a hidden place away.
function MapView.canTrack(profile, revealed, id): boolean
	local spot = spotOf(id)
	if spot then
		return profile.discovered[id] == true
	end
	local place = placeOf(id)
	if not place then
		return false
	end
	return place.kind == "planet"
		or Explore.isDiscovered(profile, id)
		or (revealed ~= nil and revealed[id] == true)
		or profile.tracked == id
end

-- { pos, name, planet? } of a tracked id; nil for one that is not there. A planet has its name before
-- it is reached, as on its portal and in the first goal.
function MapView.target(profile, id)
	local spot, planetId = spotOf(id)
	if spot then
		return {
			pos = spot.center,
			name = if profile.discovered[id] then spot.name else UNKNOWN,
			planet = Layout.places[planetId :: string].name,
		}
	end
	local place = placeOf(id)
	if not place then
		return nil
	end
	local named = place.kind == "planet" or Explore.isDiscovered(profile, id)
	return { pos = place.center, name = if named then place.name else UNKNOWN }
end

-- The places drawn on the map. state: "found" | "unknown" (a planet not reached yet) | "hint" (only
-- the direction is known). time is the flight from the station.
function MapView.markers(profile, revealed, tracked)
	local _, trackedPlanet = spotOf(tracked)
	local markers = {}
	for _, id in Layout.placeOrder do
		local place = Layout.places[id]
		local found = Explore.isDiscovered(profile, id)
		local hint = not found and place.kind ~= "planet"
		if not hint or (revealed and revealed[id]) or tracked == id then
			local at = MapView.point(place.center)
			if hint then
				local length = math.sqrt(at.x ^ 2 + at.y ^ 2)
				at = { x = at.x / length * MapView.HINT_RADIUS, y = at.y / length * MapView.HINT_RADIUS }
			end
			table.insert(markers, {
				id = id,
				kind = place.kind,
				state = if found then "found" elseif hint then "hint" else "unknown",
				name = if found or id == NAMED then place.name else UNKNOWN,
				time = if hint then nil else placeTime(place),
				color = place.color,
				tracked = tracked == id or trackedPlanet == id,
				x = at.x,
				y = at.y,
			})
		end
	end
	return markers
end

-- The lines of the list.
function MapView.rows(profile, revealed, tracked)
	local rows = {}
	for _, entry in Explore.mapEntries(profile) do
		local place = Layout.places[entry.id]
		local detail
		if entry.kind == "spot" then
			local known = Explore.isDiscovered(profile, entry.planetId)
			local planet = if known then Layout.places[entry.planetId].name else "an unknown planet"
			detail = if entry.found then planet else "Hidden spot on " .. planet
		elseif entry.found then
			detail = placeTime(place) .. " from station"
			local found, all = RegionRules.count(profile, entry.id)
			if all > 0 then
				detail ..= `. Regions {found}/{all}`
			end
		elseif entry.kind == "planet" then
			detail = "Planet, " .. placeTime(place) .. " from station"
		elseif (revealed and revealed[entry.id]) or tracked == entry.id then
			detail = "Direction known"
		else
			detail = "Hidden place"
		end
		table.insert(rows, {
			id = entry.id,
			kind = entry.kind,
			found = entry.found,
			title = if entry.found or entry.id == NAMED then entry.name else UNKNOWN,
			detail = detail,
			color = Layout.places[entry.planetId or entry.id].color,
			tracked = tracked == entry.id,
			trackable = tracked == entry.id or MapView.canTrack(profile, revealed, entry.id),
		})
	end
	for _, id in Layout.placeOrder do -- known from the start, so not one of the finds
		local place = Layout.places[id]
		if place.kind == "arena" then
			table.insert(rows, {
				id = id,
				kind = "arena",
				found = true,
				title = place.name,
				detail = "Meeting place, " .. placeTime(place) .. " from station",
				color = place.color,
				tracked = tracked == id,
				trackable = true,
			})
		end
	end
	return rows
end

-- The nearest hidden place (flat) that is neither found nor revealed; nil when none is left.
function MapView.nearestHidden(profile, revealed, position): string?
	local best, bestDistance = nil, math.huge
	for _, id in Layout.placeOrder do
		local place = Layout.places[id]
		if place.kind == "hidden" and not (revealed and revealed[id]) and not Explore.isDiscovered(profile, id) then
			local d = math.sqrt((place.center.x - position.x) ^ 2 + (place.center.z - position.z) ^ 2)
			if d < bestDistance then
				best, bestDistance = id, d
			end
		end
	end
	return best
end

---------------------------------------------------------------- portal price
-- state: "fly" (not reached yet) | "open" | "buy" | "short" (with `missing`, a text).
function MapView.unlock(profile, planetId)
	local price = Catalog.planets[planetId].unlockCost
	if not Explore.isDiscovered(profile, planetId) then
		return { state = "fly", price = price }
	elseif profile.unlocked[planetId] then
		return { state = "open", price = price }
	elseif profile.coins >= price then
		return { state = "buy", price = price }
	end
	return { state = "short", price = price, missing = Format.missing(price - profile.coins) }
end

-- What a tap on the price does; `armedAt` is the time of the first tap. A double tap is one tap.
function MapView.confirmTap(armedAt: number?, now: number): string
	if not armedAt or now - armedAt > MapView.CONFIRM_SECONDS then
		return "arm"
	end
	return if now - armedAt < 0.4 then "wait" else "spend"
end

---------------------------------------------------------------- rewards
local REWARDS = {
	{ step = 4, name = "Coins" },
	{ step = 8, name = "Stardust trail" },
	{ step = 12, name = "Pathfinder Wings", rarity = "legendary" },
	{ step = 16, name = "Aurora trail" },
	{ step = 20, name = "Spore trail" },
	{ step = 24, name = "Starfall trail" },
}

function MapView.rewards(profile)
	local found = Explore.mapCount(profile)
	local out = {}
	for _, reward in REWARDS do
		table.insert(out, {
			step = reward.step,
			name = reward.name,
			rarity = reward.rarity,
			found = found,
			state = if profile.mapRewards[tostring(reward.step)]
				then "claimed"
				elseif found >= reward.step then "ready"
				else "locked",
		})
	end
	return out
end

---------------------------------------------------------------- events
-- What SpaceEvent sent, checked: { kind, name, endsAt, planetId } or { kind, name, endsAt, x, y, pos }.
function MapView.event(raw)
	if type(raw) ~= "table" or not isFinite(raw.endsAt) then
		return nil
	end
	if raw.kind == "meteor" then
		local place = placeOf(raw.planetId)
		if place and place.kind == "planet" then
			return { kind = "meteor", name = "Meteor Shower", endsAt = raw.endsAt, planetId = raw.planetId }
		end
	elseif raw.kind == "nomad" and raw.pos ~= nil and isFinite(raw.pos.x) and isFinite(raw.pos.z) then
		local at = MapView.point(raw.pos)
		local height = if isFinite(raw.pos.y) then raw.pos.y else Layout.station.center.y
		local pos = { x = raw.pos.x, y = height, z = raw.pos.z }
		return { kind = "nomad", name = "The Nomad", endsAt = raw.endsAt, x = at.x, y = at.y, pos = pos }
	end
	return nil
end

---------------------------------------------------------------- labels and taps
local GAP = 3
local APART = 8 -- from the words of a place to other places, so nobody takes them for theirs
local RING_APART = 14 -- from the name of a ring to all places
local ROUNDS = 8
local FARTHEST = 22 -- from a place to words that find no room next to it

-- What must have its name on the map: the tracked place, and the Nomad, whom its card says to look for here.
local function needsName(marker): boolean
	return marker.tracked == true or marker.id == MapView.NOMAD
end

-- Radius of a drawn place; the Nomad is as large as a hidden one.
function MapView.markerSize(marker, look: Look): number
	return if marker.kind == "planet" then look.planet elseif marker.kind == "arena" then look.arena else look.hidden
end

-- How far the drawing of a marker reaches: the ring around a tracked place or an event counts.
function MapView.markerReach(marker, look: Look): number
	if marker.kind == "event" then
		return (if marker.id == MapView.NOMAD then look.hidden else look.planet) + look.event
	end
	return MapView.markerSize(marker, look) + (if marker.tracked then look.ring else 0)
end

-- The name on two lines of about the same length, or nil for one word.
local function halves(name: string): (string?, string?)
	local best, bestLength = nil, math.huge
	for at in string.gmatch(name, "() ") do
		local length = math.max(at - 1, #name - at)
		if length < bestLength then
			best, bestLength = at, length
		end
	end
	if not best then
		return nil, nil
	end
	return string.sub(name, 1, best - 1), string.sub(name, best + 1)
end

-- What a label may say, best first: { lines, named }.
local function variants(marker)
	local first, second = halves(marker.name)
	local names = { { marker.name } }
	if first then
		table.insert(names, { first, second })
	end
	if marker.id == MapView.NOMAD then
		table.insert(names, { "Nomad" })
	end
	local out = {}
	if marker.time then
		for _, name in names do
			local lines = table.clone(name)
			table.insert(lines, marker.time)
			table.insert(out, { lines = lines, named = true })
		end
	end
	for _, name in names do
		table.insert(out, { lines = name, named = true })
	end
	if marker.time then
		table.insert(out, { lines = { marker.time }, named = false })
	end
	return out
end

local function hits(a, b): boolean
	return a.x < b.x + b.w and b.x < a.x + a.w and a.y < b.y + b.h and b.y < a.y + a.h
end

-- The words beside the markers: { id, lines, named, x, y, w, h, align }, none over another, over a marker
-- or outside the pane. Where both have no room the time goes first, then the name; the list has the name.
-- The second list holds the names of the rings, each where its ring has room left.
function MapView.labels(markers, width: number, height: number, look: Look): (any, any)
	local cx, cy, radius = MapView.frame(width, height, look)
	local half = look.station
	local taken = { { x = cx - half, y = cy - half, w = 2 * half, h = 2 * half } } -- the station
	local order = {}
	for i, marker in markers do
		local r = MapView.markerReach(marker, look)
		for _, other in markers do -- an event lies around its planet: both stay outside the wider ring
			if math.abs(other.x - marker.x) + math.abs(other.y - marker.y) < 1e-6 then
				r = math.max(r, MapView.markerReach(other, look))
			end
		end
		local x, y = cx + marker.x * radius, cy + marker.y * radius
		table.insert(taken, { x = x - r, y = y - r, w = 2 * r, h = 2 * r, of = marker })
		local rank = if marker.tracked then 0 elseif marker.kind == "event" then 1 elseif marker.kind == "planet" then 2 else 3
		table.insert(order, { marker = marker, x = x, y = y, r = r, rank = rank * 100 + i })
	end
	table.sort(order, function(a, b)
		return a.rank < b.rank
	end)

	-- of: the place the words belong to; apart: how far they stay from the others
	local function free(box, of, apart: number): boolean
		if box.x < 0 or box.y < 0 or box.x + box.w > width or box.y + box.h > height then
			return false
		end
		for _, other in taken do
			local owner = other.of
			local far = if owner and not (of and owner.x == of.x and owner.y == of.y) then apart else 0
			if hits(box, if far == 0 then other else { x = other.x - far, y = other.y - far, w = other.w + 2 * far, h = other.h + 2 * far }) then
				return false
			end
		end
		return true
	end

	local labels = {}
	local function try(item, lines, named, apart, far: boolean?): boolean
		local longest = 0
		for _, line in lines do
			longest = math.max(longest, #line)
		end
		local w, h = longest * look.letter, #lines * look.line
		local x, y, r = item.x, item.y, item.r + GAP
		local spots = {
			{ x + r, y - h / 2, "left" },
			{ x - r - w, y - h / 2, "right" },
			{ x - w / 2, y + r, "center" },
			{ x - w / 2, y - r - h, "center" },
			{ x + r * 0.7, y + r * 0.7, "left" },
			{ x - r * 0.7 - w, y + r * 0.7, "right" },
			{ x + r * 0.7, y - r * 0.7 - h, "left" },
			{ x - r * 0.7 - w, y - r * 0.7 - h, "right" },
			{ x - w * 0.25, y + r, "center" },
			{ x - w * 0.75, y + r, "center" },
			{ x - w * 0.25, y - r - h, "center" },
			{ x - w * 0.75, y - r - h, "center" },
		}
		if far or needsName(item.marker) then -- it must find room: also anywhere along the four sides, and a little further off
			for _, off in { r, r + 1, r + 4, r + 8, r + 14, r + FARTHEST } do
				for i = 0, 10 do
					local across, down = x - off - w + i / 10 * (w + 2 * off), y - off - h + i / 10 * (h + 2 * off)
					table.insert(spots, { across, y + off, "center" })
					table.insert(spots, { across, y - off - h, "center" })
					table.insert(spots, { x + off, down, "left" })
					table.insert(spots, { x - off - w, down, "right" })
				end
			end
		end
		for _, spot in spots do
			local box = { x = spot[1], y = spot[2], w = w, h = h }
			if free(box, item.marker, apart) then
				table.insert(taken, box)
				table.insert(labels, { id = item.marker.id, lines = lines, named = named, x = box.x, y = box.y, w = w, h = h, align = spot[3] })
				return true
			end
		end
		return false
	end
	-- Clear of other places if possible: a time alone is better than a name that seems to be another's. But some
	-- must have their name. Returns whether it is named.
	local function place(item): boolean
		local all = variants(item.marker)
		for _, apart in { APART, 0 } do
			for _, variant in all do
				if (variant.named or not needsName(item.marker)) and try(item, variant.lines, variant.named, apart) then
					return variant.named
				end
			end
		end
		return false
	end
	-- first come, first served; a place that got no name goes to the front of another round
	local best, bestScore, markersOnly = nil, -math.huge, #taken
	for _ = 1, ROUNDS do
		local named, unnamed, missing = 0, {}, 0
		for i, item in order do
			named += if place(item) then 1 else 0
			if #labels == 0 or labels[#labels].id ~= item.marker.id or not labels[#labels].named then
				table.insert(unnamed, i)
				missing += if needsName(item.marker) then 1 else 0
			end
		end
		-- first the names that must be there, then that every place says something, then the other names
		local score = #labels * 100 + named - missing * 1e4
		if score > bestScore then
			best, bestScore = labels, score
		end
		if #unnamed == 0 then
			break
		end
		-- those that must have a name keep their turn
		local kept = 0
		while kept < #order and needsName(order[kept + 1].marker) do
			kept += 1
		end
		if missing > 0 and kept > 1 then -- the other one first
			table.insert(order, 1, table.remove(order, kept))
		end
		for front, i in unnamed do
			if i > kept then
				table.insert(order, math.min(kept + front, i), table.remove(order, i))
			end
		end
		labels = {}
		while #taken > markersOnly do
			table.remove(taken)
		end
	end
	labels = best
	while #taken > markersOnly do
		table.remove(taken)
	end
	local says = {}
	for _, label in labels do
		table.insert(taken, label)
		says[label.id] = true
	end
	-- a place that says nothing yet: a little further off there may be room for it
	local function sayAnything(item, short: boolean?): boolean
		for _, variant in variants(item.marker) do
			if not (short and variant.named) and try(item, variant.lines, variant.named, 0, true) then
				return true
			end
		end
		return false
	end
	local function named(): number
		local count = 0
		for _, label in labels do
			count += if label.named then 1 else 0
		end
		return count
	end
	for _, item in order do
		if says[item.marker.id] or sayAnything(item) then
			continue
		end
		-- none at all: one other label moves for it, the one that costs the fewest names
		local labelsBefore, takenBefore, namedBefore = labels, taken, named()
		local bestLabels, bestTaken, most = labels, taken, -1
		local reach = item.r + GAP + FARTHEST + #(item.marker.time or "") * look.letter -- as far as its time may stand
		for _, other in order do
			if most >= namedBefore then
				break
			end
			local at = nil
			for i, label in labelsBefore do
				at = if label.id == other.marker.id then i else at
			end
			if not at or needsName(other.marker) then
				continue
			end
			local old = labelsBefore[at]
			if not hits(old, { x = item.x - reach, y = item.y - reach, w = 2 * reach, h = 2 * reach }) then
				continue
			end
			for _, short in { true, false } do
				if most >= namedBefore then
					break
				end
				labels, taken = table.clone(labelsBefore), {}
				table.remove(labels, at)
				for _, box in takenBefore do
					if box.of or box.x ~= old.x or box.y ~= old.y or box.w ~= old.w or box.h ~= old.h then
						table.insert(taken, box)
					end
				end
				local count = #labels
				if sayAnything(item, short) then
					place(other)
					if #labels == count + 2 or sayAnything(other) then
						if named() > most then
							bestLabels, bestTaken, most = labels, taken, named()
						end
					end
				end
			end
		end
		labels, taken = bestLabels, bestTaken
	end

	local rings = {}
	for _, minutes in MapView.RINGS do
		local text = minutes .. " min"
		local w, h = #text * look.letter, look.line
		for step = 0, 71 do
			local angle = math.rad(-90 + step * 5)
			local length = MapView.ringRadius(minutes) * radius
			local x, y = cx + math.cos(angle) * length, cy + math.sin(angle) * length
			local box = { x = x - w / 2, y = y - h / 2, w = w, h = h }
			if free(box, nil, RING_APART) then
				table.insert(taken, box)
				table.insert(rings, { minutes = minutes, text = text, x = box.x, y = box.y, w = w, h = h })
				break
			end
		end
	end
	return labels, rings
end

-- The place nearest to a tap, within a finger's reach; nil when there is none.
function MapView.pick(markers, width: number, height: number, x: number, y: number, look: Look): string?
	local cx, cy, radius = MapView.frame(width, height, look)
	local best, bestDistance = nil, look.reach
	for _, marker in markers do
		local d = math.sqrt((cx + marker.x * radius - x) ^ 2 + (cy + marker.y * radius - y) ^ 2)
		if d <= bestDistance then
			best, bestDistance = marker.id, d
		end
	end
	return best
end

---------------------------------------------------------------- the map of a wide land
-- The planet whose own map there is to see where somebody stands: a wide land, the outermost studs of its sky too.
function MapView.landAt(position): string?
	local id = Layout.placeNear(position, 60)
	local P = id and Layout.planets[id]
	return if P and P.wilds then id else nil
end

-- A world position on the map of a planet's land: x to the right, y down, the outermost rocks at distance 1.
function MapView.landPoint(planetId: string, pos)
	local P = Layout.planets[planetId]
	local x, y = (pos.x - P.center.x) / P.landRadius, (pos.z - P.center.z) / P.landRadius
	local out = math.sqrt(x * x + y * y)
	if not (out <= 1) then
		x, y = if isFinite(out) then x / out else 0, if isFinite(out) then y / out else 0
	end
	return { x = x, y = y }
end

--[[ What the map of a land shows: { edge = { { x, y } } = its outline, path = { { x, y } }, heart = the radius of the heartland,
marks = { { id, kind = "region" | "pad" | "merchant", name?, found, x, y, r?, goal = { pos, name, near } } } }. A region not found
yet is there without its name. `goal` is what the tracker can lead to. ]]
function MapView.land(profile, planetId: string)
	local P = Layout.planets[planetId]
	local out = { edge = {}, path = {}, marks = {}, heart = P.heartRadius / P.landRadius }
	for i = 0, 71 do
		local a = i / 72 * math.pi * 2
		local far = P.landRadius * 0.8
		local d = (far + P.relief.inside(math.cos(a) * far, math.sin(a) * far)) / P.landRadius
		out.edge[i + 1] = { x = math.cos(a) * d, y = math.sin(a) * d }
	end
	for i, pos in P.wilds.path do
		out.path[i] = MapView.landPoint(planetId, pos)
	end
	local function mark(id: string, kind: string, name: string?, pos, near: number, found: boolean, r: number?)
		local at = MapView.landPoint(planetId, pos)
		table.insert(out.marks, {
			id = "land_" .. id, kind = kind, name = name, found = found, x = at.x, y = at.y, r = r and r / P.landRadius,
			goal = { pos = pos, name = name or UNKNOWN, near = near, planet = Layout.places[planetId].name },
		})
	end
	for _, region in P.regions do
		local found = RegionRules.isFound(profile, region)
		mark(region.key, "region", if found then region.name else nil, region.middle, 60, found, if region.piece then region.piece.radius else 0)
	end
	for _, region in P.regions do
		for i, pad in region.pads do
			mark(`{region.key}_pad{i}`, "pad", "Landing pad", pad.pos, 30, true)
		end
	end
	for _, pad in P.wilds.pads do
		mark(pad.id, "pad", "Landing pad", pad.pos, 30, true)
	end
	mark("pad", "pad", "Landing pad", P.pad.pos, 30, true)
	mark("merchant", "merchant", "Merchant", P.merchant.pos, 16, true)
	return out
end

---------------------------------------------------------------- tracker
-- How the tracker's arrow, which points up at 0, is turned: like a compass, up is ahead and down is behind.
-- rel: the target in the camera's space (x right, -z ahead).
function MapView.heading(rel): number
	return if rel.x == 0 and rel.z == 0 then 0 else math.deg(math.atan2(rel.x, -rel.z))
end

return MapView
