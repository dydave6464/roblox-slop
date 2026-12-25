-- How the moving things of the regions move, from the server's clock alone, so that they stand the same for
-- everybody: jump geysers, lifts, bouncing caps and swinging bridges. Pure numbers; Movers (client) moves the parts.
local MoverRules = {}

local TAU = math.pi * 2

-- The speed that throws somebody `height` studs up.
function MoverRules.launchSpeed(height: number, gravity: number): number
	return math.sqrt(2 * gravity * math.max(height, 0))
end

-- Seconds until somebody thrown `height` studs up has come down onto ground `rise` studs higher.
function MoverRules.flightTime(height: number, rise: number, gravity: number): number
	return math.sqrt(2 * height / gravity) + math.sqrt(2 * math.max(height - rise, 0) / gravity)
end

--[[ A geyser rests, bubbles for WARNING seconds and then throws for `lasts` seconds, once in `every`.
Answers "rest", "warning" or "on", and how far into that it is, 0 to 1. ]]
MoverRules.WARNING = 1.4
function MoverRules.geyser(now: number, every: number, lasts: number): (string, number)
	local t = now % every
	if t < lasts then
		return "on", t / lasts
	elseif t >= every - MoverRules.WARNING then
		return "warning", (t - every + MoverRules.WARNING) / MoverRules.WARNING
	end
	return "rest", (t - lasts) / (every - lasts - MoverRules.WARNING)
end

--[[ A lift: waits `rest` seconds below, goes up `rise` studs in `travel` seconds, waits above, comes down.
Answers its height and its speed upward. It starts and stops softly: at most 1.6 times its mean speed. ]]
function MoverRules.lift(now: number, rise: number, travel: number, rest: number): (number, number)
	local t = now % (2 * (travel + rest))
	local down = t >= travel + rest
	t = if down then t - travel - rest else t
	if t < rest then
		return if down then rise else 0, 0
	end
	local s = (t - rest) / travel
	local share, speed = (1 - math.cos(math.pi * s)) / 2, math.pi / 2 * math.sin(math.pi * s) * rise / travel
	return if down then rise * (1 - share) else rise * share, if down then -speed else speed
end

--[[ A plank of a swinging bridge: `along` 0 to 1 from end to end, `weight` 0 to 1 how much somebody presses it
down. Answers sideways and downward studs and the roll in radians. The ends hold still. ]]
function MoverRules.sway(now: number, along: number, weight: number): (number, number, number)
	local free = math.sin(math.pi * math.clamp(along, 0, 1))
	local swing = math.sin(now * TAU / 4.6 + along * 1.3)
	return 0.55 * free * swing, 0.18 * free * math.sin(now * TAU / 3.1 + along * 4) + 0.5 * free * weight, 0.05 * free * swing
end

return MoverRules
