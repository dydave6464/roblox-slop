-- Where robots walk on a land. Only maths: it knows nothing about the map or the models.
-- Every robot is a circle. X is across the land, Y goes from the entrance to the back.
local Roam = {}

local REST_MIN, REST_MAX = 2, 6 -- seconds between walks
local GIVE_UP = 3 -- seconds without progress
local TRIES = 30 -- spots to try before resting again
local STUCK = 10 -- seconds without a step; then it may walk through the others
local SHORTEST = 4 -- studs; shorter walks look like twitching

-- An open square with a fence (tools/build_lands.py). Big things on the land go in "blocks",
-- as { at = Vector2, radius = studs }, so robots and cores keep clear of them.
Roam.Land = {
	half = 92, -- from the middle to just inside the fence
	blocks = {},
}

-- Can a circle go from one point to the other without getting closer than "apart" to a point?
-- Moving away from something it already touches is allowed.
local function clear(from, to, at, apart)
	local way = to - from
	local length = way.Magnitude
	if length == 0 then
		return (at - from).Magnitude >= apart
	end
	local along = math.clamp((at - from):Dot(way) / (length * length), 0, 1)
	if (from - at).Magnitude < apart then
		return along == 0 and (to - at).Magnitude >= apart
	end
	return (from + way * along - at).Magnitude >= apart
end

local function open(land, others, robot, from, to, radius)
	for _, block in land.blocks do
		if not clear(from, to, block.at, block.radius + radius) then
			return false
		end
	end
	for _, other in others do
		if other ~= robot and not clear(from, to, other.position, other.radius + radius) then
			return false
		end
	end
	return true
end

-- A spot to stand, or nil for a robot that is too big for the land
function Roam.place(land, others, radius, random)
	local most = land.half - radius
	if most < 0 then
		return nil
	end
	for _, avoid in { others, {} } do -- on a full land, a spot where another robot is will do
		for _ = 1, 2000 do
			local spot = Vector2.new(random:NextNumber(-most, most), random:NextNumber(-most, most))
			if open(land, avoid, nil, spot, spot, radius) then
				return spot
			end
		end
	end
	return nil
end

-- Where a core can stand, as close as possible to where the player wants it, or nil.
-- radius: the core's, which keeps it off the other cores. room: its robot's, which must fit there too.
function Roam.free(land, cores, wanted, radius, room)
	room = math.max(radius, room)
	local most = land.half - room
	if most < 0 then
		return nil
	end
	local function fits(spot)
		if math.abs(spot.X) > most or math.abs(spot.Y) > most then
			return false
		end
		for _, block in land.blocks do
			if (spot - block.at).Magnitude < block.radius + room then
				return false
			end
		end
		for _, core in cores do
			if (spot - core.position).Magnitude < core.radius + radius then
				return false
			end
		end
		return true
	end
	local start = Vector2.new(math.clamp(wanted.X, -most, most), math.clamp(wanted.Y, -most, most))
	for away = 0, land.half * 3, 1 do -- in wider and wider circles
		local steps = math.max(1, math.ceil(away * 3))
		for i = 1, steps do
			local angle = i / steps * 2 * math.pi
			local spot = start + away * Vector2.new(math.cos(angle), math.sin(angle))
			if fits(spot) then
				return spot
			end
		end
	end
	return nil
end

function Roam.new(position, radius, speed)
	return {
		position = position,
		radius = radius,
		speed = speed,
		direction = Vector2.new(0, -1), -- towards the entrance
		moving = false,
		rest = 0,
		blocked = 0,
		still = 0, -- seconds since its last step
		passing = false, -- walks through the others
		walks = 0,
		goal = nil,
	}
end

local function pickGoal(land, robot, others, random)
	local most = land.half - robot.radius
	if most < 0 then
		return nil
	end
	for _ = 1, TRIES do
		local goal = Vector2.new(random:NextNumber(-most, most), random:NextNumber(-most, most))
		if (goal - robot.position).Magnitude >= SHORTEST and open(land, others, robot, robot.position, goal, robot.radius) then
			return goal
		end
	end
	return nil
end

function Roam.step(land, robot, others, dt, random)
	robot.moving = false
	robot.still += dt
	if robot.rest > 0 then
		robot.rest -= dt
		return
	end
	if not robot.goal then
		robot.passing = robot.still > STUCK
		robot.goal, robot.blocked = pickGoal(land, robot, if robot.passing then {} else others, random), 0
		if not robot.goal then
			robot.rest = REST_MIN
			return
		end
	end
	local way = robot.goal - robot.position
	local left = way.Magnitude
	local nextSpot = if left <= robot.speed * dt then robot.goal else robot.position + way.Unit * robot.speed * dt
	for _, other in if robot.passing then {} else others do
		local now, after = (robot.position - other.position).Magnitude, (nextSpot - other.position).Magnitude
		if other ~= robot and after < robot.radius + other.radius and after <= now then
			robot.blocked += dt
			if robot.blocked >= GIVE_UP then
				robot.goal = nil
			end
			return
		end
	end
	robot.blocked, robot.still = 0, 0
	robot.moving = true
	if left > 0 then
		robot.direction = way.Unit
	end
	robot.position = nextSpot
	if nextSpot == robot.goal then
		robot.goal = nil
		robot.walks += 1
		robot.rest = random:NextNumber(REST_MIN, REST_MAX)
	end
end

return Roam
