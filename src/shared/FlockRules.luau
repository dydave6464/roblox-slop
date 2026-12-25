-- Flying together: who flies beside whom in open space, and how much faster that makes them. The server
-- (Flock) decides it from positions it trusts, its speed check (FlightRules.allowedDistance) knows what was
-- granted, and the client (FlightController) flies it. Pure Luau; points and velocities are { x, y, z }.
local FlockRules = {}

FlockRules.RADIUS = 60 -- studs between two who fly together
FlockRules.EACH, FlockRules.MOST = 0.1, 0.3 -- of the own speed, for each other one
local SAME_WAY = math.cos(math.rad(45))
local SLOWEST = 30 -- studs a second; the slowest wings make 60, and nobody walks as fast

-- The fastest anybody flies: the best wings in a Slipstream Ring. The world was seen to load in time at this
-- speed (exploration, checks 2 and 5), so flying together never goes beyond it.
FlockRules.TOP = 220

FlockRules.HOLD = 0.6 -- seconds a partner still counts after a look that did not see them together
local CHANGE = 1 -- seconds from nothing to MOST and back
local NEWS = 0.5 -- seconds until a player has heard of a change, and their slower flight is seen here
local LATE = 1 -- seconds more, as after a boost: late positions still show the faster flight

-- What the server granted, from when to when. `untilTime` is math.huge while it goes on.
export type Span = { level: number, startTime: number, untilTime: number }

local function length(v): number
	return math.sqrt(v.x * v.x + v.y * v.y + v.z * v.z)
end

-- Do these two fly beside each other, roughly the same way? False for anything that is not a number.
function FlockRules.together(posA, velA, posB, velB): boolean
	local apart = length({ x = posA.x - posB.x, y = posA.y - posB.y, z = posA.z - posB.z })
	local a, b = length(velA), length(velB)
	if not (apart <= FlockRules.RADIUS) or not (a >= SLOWEST) or not (b >= SLOWEST) then
		return false
	end
	return velA.x * velB.x + velA.y * velB.y + velA.z * velB.z >= SAME_WAY * a * b
end

function FlockRules.bonus(others: number): number
	return math.min(others * FlockRules.EACH, FlockRules.MOST)
end

-- Studs a second with wings of `speed`, a boost of `boost` times (1: none) and `level` of flying together. The two
-- are added, up to TOP; a boost alone is never made less.
function FlockRules.speed(speed: number, boost: number, level: number): number
	local alone = speed * boost
	return math.max(alone, math.min(speed * (boost + level), FlockRules.TOP))
end

-- The client's share one frame later, on its way to `goal`.
function FlockRules.step(level: number, goal: number, dt: number): number
	local most = FlockRules.MOST / CHANGE * dt
	return level + math.clamp(goal - level, -most, most)
end

-- From `now` on the player may have `level`. What they had stays allowed until their client has heard of it and
-- has slowed down. Those that were over before `since` (the start of the window being measured) are forgotten.
function FlockRules.grant(spans: { Span }, level: number, now: number, since: number)
	for i = #spans, 1, -1 do
		local span = spans[i]
		if span.untilTime == math.huge then
			if span.level == level then
				return
			end
			span.untilTime = now + NEWS + CHANGE
		elseif span.untilTime + LATE <= since then
			table.remove(spans, i)
		end
	end
	if level > 0 then
		table.insert(spans, { level = math.min(level, FlockRules.MOST), startTime = now, untilTime = math.huge })
	end
end

-- The moments between which the granted level may change, for a window that is measured in parts.
function FlockRules.edges(spans: { Span }): { number }
	local edges = {}
	for _, span in spans do
		table.insert(edges, span.startTime)
		table.insert(edges, span.untilTime + LATE)
	end
	return edges
end

-- The most that was granted at any time of the part from `a` to `b`, which has no edge inside.
function FlockRules.levelAt(spans: { Span }, a: number, b: number): number
	local level = 0
	for _, span in spans do
		if span.startTime <= a and span.untilTime + LATE >= b then
			level = math.max(level, span.level)
		end
	end
	return level
end

return FlockRules
