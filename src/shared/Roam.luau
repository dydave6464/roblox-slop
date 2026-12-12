-- Where robots walk on a land. Only maths: it knows nothing about the map or the models.
-- Every robot is a circle. X is across the land, Y goes from the entrance to the back.
local Roam = {}

local REST_MIN, REST_MAX = 2, 6 -- seconds between walks
local GIVE_UP = 3 -- seconds without progress
local TRIES = 30 -- spots to try before resting again
local STUCK = 10 -- seconds without a step; then it may walk through the others
local SHORTEST = 4 -- studs; shorter walks look like twitching

-- The same places as MACHINE, TEAM and charging_home in plots/build/designs.py (there Y is turned round)
Roam.Machine = Vector2.new(0, -62)
Roam.Team = { Vector2.new(-40, 64), Vector2.new(0, 64), Vector2.new(40, 64) }
Roam.Land = {
	half = 92, -- from the middle to the posts along the walls
	blocks = {
		{ at = Roam.Machine, radius = 12 },
		{ at = Roam.Team[1], radius = 10 },
		{ at = Roam.Team[2], radius = 10 },
		{ at = Roam.Team[3], radius = 10 },
		{ at = Vector2.new(-36, 91), radius = 7.5 }, -- batteries
		{ at = Vector2.new(36, 91), radius = 7.5 },
		{ at = Vector2.new(-38, -97), radius = 3 }, -- gate
		{ at = Vector2.new(38, -97), radius = 3 },
	},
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
