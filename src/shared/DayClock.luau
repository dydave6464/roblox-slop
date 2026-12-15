-- Day or night. It only depends on the time, so every server and every screen agrees. Only maths.
local DayClock = {}

-- On a player's device: the light of this moment, { clock, brightness, ambient, outdoor, cover }. NightView sets it,
-- and HatchShow goes back to it after its own night.
DayClock.Light = nil

DayClock.HalfWidth = 69 -- studs from the middle of the road to the outside of its side walls

local FADE = 4 -- seconds for the light
local RISE, SINK = 1, 3 -- seconds for the wall
local AT_WALL = 1 -- studs: half as thick as the wall. Who leans against it from home may stay

local function smooth(u)
	u = math.clamp(u, 0, 1)
	return u * u * (3 - 2 * u)
end

-- Seconds since the last day started, and how long a day and a night take together
local function since(config, now)
	local length = config.Day.DaySeconds + config.Day.NightSeconds
	return (now + config.Day.BeforeEvent) % length, length
end

-- This day or night: { night, starts, ends }
function DayClock.at(config, now)
	local into, length = since(config, now)
	local day = config.Day.DaySeconds
	local starts = now - into
	if into < day then
		return { night = false, starts = starts, ends = starts + day }
	end
	return { night = true, starts = starts + day, ends = starts + length }
end

-- For testing: how many seconds to add to now, so that so many are left of the day or the night
function DayClock.shift(config, now, night, left)
	local into, length = since(config, now)
	return ((if night then length else config.Day.DaySeconds) - left - into) % length
end

-- The light. hour: what the clock of Lighting says by day. Returns the hour to show, and how dark it is (0 to 1).
-- In the evening the sun goes on to midnight, in the morning from midnight to the hour of the day.
function DayClock.sky(config, now, hour)
	local phase = DayClock.at(config, now)
	local u = smooth((now - phase.starts) / FADE)
	if phase.night then
		return (hour + (24 - hour) * u) % 24, u
	end
	return hour * u, 1 - u
end

-- How far the wall is up: 0 is under the ground, 1 is closed
function DayClock.wall(config, now)
	local phase = DayClock.at(config, now)
	local into = now - phase.starts
	return if phase.night then smooth(into / RISE) else 1 - smooth(into / SINK)
end

-- The last second of the night
function DayClock.last(config, now)
	local phase = DayClock.at(config, now)
	return phase.night and phase.ends - now <= 1
end

-- Must a player who is here go home at night? homeZ: where the road starts.
-- beside: also when they are next to the road. For who carries an egg, and at the end of the night: nobody gets a head start.
function DayClock.leaves(at, homeZ, beside)
	if beside and at.Z < homeZ then
		return true
	end
	return at.Z < homeZ + AT_WALL and math.abs(at.X) <= DayClock.HalfWidth
end

return DayClock
