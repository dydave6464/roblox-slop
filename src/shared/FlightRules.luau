-- Rules of flight that the server (Flight) and the client (FlightController) share: the speed
-- limit, the boost, where a player floats instead of falling, and when cruise ends. Pure Luau.
local Catalog = require("./Catalog")
local FlockRules = require("./FlockRules")
local Layout = require("./Layout")
local Outlands = require("./Outlands")

local FlightRules = {}

FlightRules.SPEED_MARGIN = 1.5
FlightRules.CHECK_INTERVAL = 1 -- seconds between the server's speed checks
FlightRules.OPEN_MARGIN = 400 -- studs outside every place where open space begins
FlightRules.FALL = 25 -- studs a player falls off a hidden place before they float
-- The longest anybody is held on a trip (Travel): while the ground of a planet is written, and after it while the area loads.
FlightRules.HOLD_GROUND, FlightRules.HOLD_LOAD = 8, 8

-- A planet that has to be bought keeps players this many studs from its edge until then: nearer than
-- BARRIER the server puts them back to BARRIER_PUSH. The client stops by itself at WALL, before it comes to that.
-- FlightRules.barrier and wall answer the studs from a planet's middle.
local BARRIER, BARRIER_PUSH, WALL = 200, 210, 212
function FlightRules.barrier(id: string): number
	return Layout.places[id].radius + BARRIER
end
function FlightRules.barrierPush(id: string): number
	return Layout.places[id].radius + BARRIER_PUSH
end
function FlightRules.wall(id: string): number
	return Layout.places[id].radius + WALL
end
local BARRIER_SIGHT = 700 -- studs from a planet's edge at which its barrier is looked at; places lie 1,500 apart
local WALL_TAU = 0.5 -- seconds; the smaller, the later and harder the stop

local BOOST_MAX_FACTOR = 2
local BOOST_MAX_SECONDS = 6
local BOOST_RISE = 0.4 -- seconds to speed up
local BOOST_FALL = 0.5 -- seconds to slow down
local BOOST_DELAY = 0.25 -- the client is slow again this long before its boost ends (network delay)

local VOID_Y = 0 -- near a place
local VOID_UNDER_WALL = 50 -- studs under the wall round a locked planet, where one may float
local DEEP_VOID_Y = -2000 -- anywhere
local KILL_MARGIN = 100 -- studs above the height at which the engine destroys parts

local REACHED_MARGIN = 250 -- studs outside a planet or the station that count as having reached it
local POINT_STEP = 20
local JUMP_SLACK = 25

local INSIDE_HEIGHT = 300 -- studs above and below a place's centre that count as inside it
local CRUISE_BACK = 5 -- studs back toward the place being left that end cruise
local CRUISE_STALL = 1 -- seconds without getting further from it that do

export type Boost = { factor: number, startTime: number, untilTime: number }
-- cruise switched on near place `id`: the furthest from it so far, and the time since it grew
export type Leaving = { id: string, furthest: number, stalled: number }

---------------------------------------------------------------- speed and boost
-- How far a player may have flown between `from` and `now`, in studs. Each boost counts only for its
-- own part of that time, and for one check interval after it: late positions still show it. `flock`: what flying
-- together was granted (FlockRules.grant). `pull`: how much faster cruise is there (FlightRules.pull).
function FlightRules.allowedDistance(
	wingSpeed: number,
	lastWing: number,
	walkSpeed: number,
	boosts: { Boost },
	from: number,
	now: number,
	flock: { FlockRules.Span }?,
	pull: number?
): number
	-- between two neighbouring edges the factor stays the same
	local edges = { from, now }
	for _, boost in boosts do
		for _, edge in { boost.startTime, boost.untilTime + FlightRules.CHECK_INTERVAL } do
			if edge > from and edge < now then
				table.insert(edges, edge)
			end
		end
	end
	for _, edge in if flock then FlockRules.edges(flock) else {} do
		if edge > from and edge < now then
			table.insert(edges, edge)
		end
	end
	table.sort(edges)
	local speed, studs = math.max(wingSpeed, lastWing, walkSpeed), 0
	for i = 2, #edges do
		local a, b = edges[i - 1], edges[i]
		local factor = pull or 1
		for _, boost in boosts do
			if boost.startTime <= a and boost.untilTime + FlightRules.CHECK_INTERVAL >= b then
				factor = math.max(factor, boost.factor)
			end
		end
		studs += FlockRules.speed(speed, factor, if flock then FlockRules.levelAt(flock, a, b) else 0) * (b - a)
	end
	return FlightRules.SPEED_MARGIN * studs
end

-- Adds a boost given at `now` to the list and answers it, or nil for nonsense. Boosts never add up:
-- the new one takes over what is stronger or longer in the running one. Those that were over before
-- `since` (the start of the window being measured) are forgotten.
function FlightRules.addBoost(boosts: { Boost }, factor: any, seconds: any, now: number, since: number): Boost?
	if type(factor) ~= "number" or type(seconds) ~= "number" or not (factor > 1) or not (seconds > 0) then
		return nil
	end
	local boost = {
		factor = math.min(factor, BOOST_MAX_FACTOR),
		startTime = now,
		untilTime = now + math.min(seconds, BOOST_MAX_SECONDS),
	}
	for i = #boosts, 1, -1 do
		local old = boosts[i]
		if old.untilTime > now then
			boost.factor = math.max(boost.factor, old.factor)
			boost.untilTime = math.max(boost.untilTime, old.untilTime)
		elseif old.untilTime + FlightRules.CHECK_INTERVAL <= since then
			table.remove(boosts, i)
		end
	end
	table.insert(boosts, boost)
	return boost
end

-- The client's share of a boost, from 1 to `factor`: `level` one frame later, `elapsed` seconds after
-- the boost arrived.
function FlightRules.stepBoost(level: number, factor: number, seconds: number, elapsed: number, dt: number): number
	local left = seconds - BOOST_DELAY - elapsed
	local ceiling = 1 + (factor - 1) * math.clamp(left / BOOST_FALL, 0, 1)
	return math.min(level + (factor - 1) / BOOST_RISE * dt, ceiling)
end

-- The highest speed toward the middle, `away` studs from it. It is flown during the next frame, whose
-- length nobody knows yet: one of up to WALL_TAU seconds, or as long as this one (`dt`), does not
-- pass the wall. Negative inside the wall: that leads back out.
function FlightRules.wallSpeed(id: string, away: number, dt: number): number
	return (away - FlightRules.wall(id)) / math.max(WALL_TAU, dt)
end

---------------------------------------------------------------- open space
local function placeCenter(id: string)
	return if id == "station" then Layout.station.center else Layout.places[id].center
end

function FlightRules.inOpenSpace(x: number, z: number): boolean
	return Layout.placeNear({ x = x, z = z }, FlightRules.OPEN_MARGIN) == nil
end

-- Is `id` a planet that has to be bought and that this player has not? unlocked: of the profile, or nil
-- while there is none (no barrier then).
local function isLocked(id: string?, unlocked: { [string]: boolean }?): boolean
	local planet = id and Catalog.planets[id]
	return planet ~= nil and unlocked ~= nil and planet.unlockCost > 0 and not unlocked[id :: string]
end

-- The planet near this point whose barrier is up for the player, or nil.
function FlightRules.barrierAt(x: number, z: number, unlocked: { [string]: boolean }?): string?
	local id = Layout.placeNear({ x = x, z = z }, BARRIER_SIGHT)
	return if isLocked(id, unlocked) then id else nil
end

-- Where a player who does not fly floats: in open space, and near a planet that is locked for them.
-- Nobody can land there, and the barrier would throw a falling player back again and again.
function FlightRules.mayFloat(x: number, z: number, unlocked: { [string]: boolean }?): boolean
	local id = Layout.placeNear({ x = x, z = z }, FlightRules.OPEN_MARGIN)
	return id == nil or isLocked(id, unlocked)
end

-- What somebody reads who comes too near to a locked planet.
function FlightRules.barrierNotice(id: string): string
	return `Unlock the {Layout.places[id].name} first`
end

-- Around a hidden place and the Star Arena a player floats only after a fall of FALL studs, and only with no ground below:
-- nobody should pay for a wrong step with the whole flight, but jumps and drops inside stay as they are.
function FlightRules.nearHidden(x: number, z: number): boolean
	local id = Layout.placeNear({ x = x, z = z }, FlightRules.OPEN_MARGIN)
	return id ~= nil and id ~= "station" and Layout.places[id].kind ~= "planet"
end

-- "station" or the planet the player has reached, where its pad takes over from a lit beacon.
function FlightRules.reachedPad(x: number, z: number): string?
	local id = Layout.placeNear({ x = x, z = z }, REACHED_MARGIN)
	return if id == "station" or (id and Layout.places[id].kind == "planet") then id else nil
end

-- The flat direction in which somebody put on the pad at x, z looks: on a planet toward its middle,
-- because the portal home stands beside the pad. At the station straight between two gates.
function FlightRules.padFacing(x: number, z: number): (number, number)
	local id = Layout.placeNear({ x = x, z = z }, 0)
	if id and id ~= "station" then
		local center = placeCenter(id)
		local dx, dz = center.x - x, center.z - z
		local length = math.sqrt(dx * dx + dz * dz)
		if length > 1 then
			return dx / length, dz / length
		end
	end
	return 0, -1
end

-- True where a player is brought back. `killHeight` is Workspace.FallenPartsDestroyHeight: the
-- engine destroys a character there, so the return comes before it. With `unlocked` the void near a
-- planet locked for the player begins only under its wall: they float there like in open space.
function FlightRules.inVoid(
	x: number,
	y: number,
	z: number,
	killHeight: number?,
	unlocked: { [string]: boolean }?
): boolean
	local deep = if killHeight then math.max(DEEP_VOID_Y, killHeight + KILL_MARGIN) else DEEP_VOID_Y
	if y < deep then
		return true
	elseif y >= VOID_Y or FlightRules.inOpenSpace(x, z) then
		return false
	end
	local locked = FlightRules.barrierAt(x, z, unlocked)
	return locked == nil or y < placeCenter(locked).y - FlightRules.wall(locked) - VOID_UNDER_WALL
end

-- The nearest point (going straight away from the place) where a player floats.
function FlightRules.floatPoint(x: number, y: number, z: number): (number?, number?, number?)
	for _ = 1, 200 do
		local id = Layout.placeNear({ x = x, z = z }, FlightRules.OPEN_MARGIN)
		if not id then
			return x, y, z
		end
		local center = placeCenter(id)
		local dx, dz = x - center.x, z - center.z
		local length = math.sqrt(dx * dx + dz * dz)
		if length < 1 then
			dx, dz, length = 1, 0, 1
		end
		x += dx / length * POINT_STEP
		z += dz / length * POINT_STEP
	end
	return nil, nil, nil
end

---------------------------------------------------------------- cruise
-- A wide land lies further out than a narrow one, and that far its middle is behind its edge. So that nobody needs
-- longer to get to the landing pad, such a planet pulls: over so much open space before its edge cruise is PULL times as
-- fast, both ways, and saves as many studs as the land has more. Not a planet that is locked for the player.
FlightRules.PULL = 2
local PULL_RAMP = 150 -- studs over which it comes and goes
local PULL_LOST = PULL_RAMP * (2 * math.log(2) - 1) * 2 -- what the two ramps save less than the full pull would

type Unlocked = { [string]: boolean }?

local function widthOf(id: string): number
	return Layout.places[id].radius - Layout.places[id].near
end

-- How much faster cruise is at a place (flat): 1 to PULL.
function FlightRules.pull(x: number, z: number, unlocked: Unlocked): number
	for id in Layout.planets do
		local wider = widthOf(id)
		if wider > 0 and not isLocked(id, unlocked) then
			local place = Layout.places[id]
			local out = math.sqrt((x - place.center.x) ^ 2 + (z - place.center.z) ^ 2) - place.radius
			local reach = wider * FlightRules.PULL / (FlightRules.PULL - 1) + PULL_LOST
			if out > 0 and out < reach then
				return 1 + (FlightRules.PULL - 1) * math.min(1, out / PULL_RAMP, (reach - out) / PULL_RAMP)
			end
		end
	end
	return 1
end

-- Cruise ends on coming near a place, but it may be switched on near one to get away from it. To a wide land one comes
-- `near` + OPEN_MARGIN studs from its middle; switched on over the land, cruise goes on wherever one flies there, and ends
-- on coming in to `near`.
local function distanceTo(id: string, x: number, y: number, z: number): number
	local center = placeCenter(id)
	return math.sqrt((x - center.x) ^ 2 + (y - center.y) ^ 2 + (z - center.z) ^ 2)
end

-- The place cruise is near, and the flat distance to its middle if it is a wide land one may enter.
local function cruiseNear(x: number, z: number, unlocked: Unlocked): (string?, number?)
	local id = Layout.placeNear({ x = x, z = z }, FlightRules.OPEN_MARGIN)
	if not id or id == "station" or widthOf(id) <= 0 or isLocked(id, unlocked) then
		return id, nil
	end
	local center = placeCenter(id)
	return id, math.sqrt((x - center.x) ^ 2 + (z - center.z) ^ 2)
end

function FlightRules.startCruise(x: number, y: number, z: number, unlocked: Unlocked): Leaving?
	local id, wide = cruiseNear(x, z, unlocked)
	if id and wide and wide > Layout.places[id].radius then
		return nil -- before its edge: as in space
	end
	return if id then { id = id, furthest = wide or distanceTo(id, x, y, z), stalled = 0 } else nil
end

-- One frame later: whether cruise ends here, and the place still being left.
function FlightRules.cruiseArrived(leaving: Leaving?, x: number, y: number, z: number, dt: number, unlocked: Unlocked): (boolean, Leaving?)
	local near, wide = cruiseNear(x, z, unlocked)
	if near == nil or wide and wide > Layout.places[near].radius then
		return false, nil
	elseif wide and not leaving and wide > Layout.places[near].near + FlightRules.OPEN_MARGIN then
		return false, nil -- still on the way in
	end
	if not leaving or leaving.id ~= near then
		return true, nil
	end
	if wide then
		-- over a wide land one may fly round its middle as long as one likes; coming in from further out it ends there
		local edge = Layout.places[near].near
		if wide <= edge and leaving.furthest > edge + CRUISE_BACK then
			return true, nil
		end
		return false, { id = near, furthest = math.max(leaving.furthest, wide), stalled = 0 }
	end
	-- Crossing the place itself is part of leaving it. Not from far above or below: there a locked
	-- planet's barrier (a ball round all of it) would hold the player for ever.
	if Layout.placeNear({ x = x, z = z }, 0) == near and math.abs(y - placeCenter(near).y) <= INSIDE_HEIGHT then
		return false, FlightRules.startCruise(x, y, z, unlocked)
	end
	local distance = distanceTo(near, x, y, z)
	if distance > leaving.furthest then
		return false, { id = near, furthest = distance, stalled = 0 }
	end
	local stalled = leaving.stalled + dt
	if distance < leaving.furthest - CRUISE_BACK or stalled > CRUISE_STALL then
		return true, nil
	end
	return false, { id = near, furthest = leaving.furthest, stalled = stalled }
end

-- Seconds of cruise from the station's middle to a planet's landing pad at this speed; it is flown by hand after cruise ends.
function FlightRules.tripSeconds(id: string, speed: number): number
	local from, pad = Layout.station.center, Layout.planets[id].pad.pos
	local dx, dz = pad.x - from.x, pad.z - from.z
	local length, seconds = math.sqrt(dx * dx + dz * dz), 0
	local step = 10
	for at = step / 2, length, step do
		seconds += step / speed / FlightRules.pull(from.x + dx * at / length, from.z + dz * at / length, nil)
	end
	return seconds
end

-- Cruise climbs over the hills of a land in time: how much of its way up, per stud forward, one needs who flies at x, y, z
-- toward (dx, dz) (flat, length 1). 0 where there is nothing to climb, and under a roof of rock. within: look only so far
-- ahead, for a flight that is steered by hand and shall rise over the ground right before it.
local CLIMB_ROOM = 9 -- studs over the ground
local CLIMB_LOOK = { 15, 35, 60, 90, 130 } -- studs ahead
function FlightRules.climb(x: number, y: number, z: number, dx: number, dz: number, within: number?): number
	local id = Layout.placeNear({ x = x, z = z }, CLIMB_LOOK[#CLIMB_LOOK])
	if not id or not Layout.planets[id] or y < Layout.groundHeight(id, x, z) - CLIMB_ROOM and Layout.onLand(id, x, z) then
		return 0
	end
	local most = 0
	for _, ahead in CLIMB_LOOK do
		if within and ahead > within then
			break
		end
		local ax, az = x + dx * ahead, z + dz * ahead
		if Layout.onLand(id, ax, az) then
			most = math.max(most, (Layout.groundHeight(id, ax, az) + CLIMB_ROOM - y) / ahead)
		end
	end
	return most
end

-- The tunnels of a planet in the world: their pieces from bend to bend, and their mouths (an end inside a hall is none).
-- ux, uz: the flat way along a piece, or inward from a mouth. roof: the height under which one is in it.
type Piece = { x: number, z: number, ux: number, uz: number, length: number, half: number, roof: number }
type Mouth = { x: number, z: number, ux: number, uz: number, roof: number }
local tunnelsOf: { [string]: { pieces: { Piece }, mouths: { Mouth } } } = {}
local function tunnels(id: string)
	if tunnelsOf[id] then
		return tunnelsOf[id]
	end
	local P, stamps = Layout.planets[id], Outlands.stamps(id)
	local pieces: { Piece }, mouths: { Mouth } = {}, {}
	local function inHall(p): boolean
		for _, stamp in stamps do
			local hall = stamp.hall
			if hall and (hall[1] - p[1]) ^ 2 + (hall[3] - p[3]) ^ 2 < stamp.r ^ 2 then
				return true
			end
		end
		return false
	end
	for _, stamp in stamps do
		local way = stamp.tunnel
		for k = 2, if way then #way else 0 do
			local from, to = way[k - 1], way[k]
			local dx, dz = to[1] - from[1], to[3] - from[3]
			local length = math.sqrt(dx * dx + dz * dz)
			local x, z, ux, uz = P.center.x + from[1], P.center.z + from[3], dx / length, dz / length
			local function roof(p): number
				return P.groundY + p[2] + stamp.height
			end
			table.insert(pieces, { x = x, z = z, ux = ux, uz = uz, length = length, half = stamp.width / 2, roof = math.max(roof(from), roof(to)) })
			if k == 2 and not inHall(from) then
				table.insert(mouths, { x = x, z = z, ux = ux, uz = uz, roof = roof(from) })
			end
			if k == #way and not inHall(to) then
				table.insert(mouths, { x = x + dx, z = z + dz, ux = -ux, uz = -uz, roof = roof(to) })
			end
		end
	end
	tunnelsOf[id] = { pieces = pieces, mouths = mouths }
	return tunnelsOf[id]
end

-- Is somebody at x, y, z who flies toward (dx, dz) (flat, length 1) in a tunnel, or heading for its mouth no higher than its
-- roof? The heights of the land know only the hill over it. Also from the side: the ways to the mouths have bends.
local MOUTH_NEAR = 75 -- studs: from where one heads for a mouth
local MOUTH_SIDE = 0.5 -- cosine of how far beside the flight the mouth may lie, and its way inward turn from it
function FlightRules.entersTunnel(x: number, y: number, z: number, dx: number, dz: number): boolean
	local id = Layout.placeNear({ x = x, z = z }, 0)
	if not id or not Layout.planets[id] then
		return false
	end
	local own = tunnels(id)
	for _, piece in own.pieces do
		local px, pz = x - piece.x, z - piece.z
		local along = px * piece.ux + pz * piece.uz
		if y < piece.roof and along > -piece.half and along < piece.length + piece.half and math.abs(px * piece.uz - pz * piece.ux) < piece.half then
			return true
		end
	end
	for _, mouth in own.mouths do
		local mx, mz = mouth.x - x, mouth.z - z
		local far = math.sqrt(mx * mx + mz * mz)
		if y < mouth.roof and far < MOUTH_NEAR and dx * mouth.ux + dz * mouth.uz > MOUTH_SIDE and mx * dx + mz * dz > MOUTH_SIDE * far then
			return true
		end
	end
	return false
end

-- True if `distance` in one frame was a teleport and not flight.
function FlightRules.jumped(distance: number, speed: number, dt: number): boolean
	return distance > 2 * speed * dt + JUMP_SLACK
end

return FlightRules
