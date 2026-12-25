-- When an earned trail shows, and how much of it. Plain Luau, so the Lune tests can read it.
local TrailRules = {}

-- A trail follows a flying player. Other clients only see how fast somebody moves, so that decides:
-- walking (16 studs/s) is too slow, and a jump is over before HOLD.
local ON_SPEED = 30 -- studs/s; the slowest wings fly faster
local OFF_SPEED = 18
local HOLD = 0.35 -- seconds above ON_SPEED before the trail starts

function TrailRules.new()
	return { on = false, fast = 0 }
end

-- Whether the trail shows after `dt` more seconds at `speed`.
function TrailRules.step(state, speed: number, dt: number, still: boolean): boolean
	if still or speed < OFF_SPEED then
		state.on, state.fast = false, 0
	elseif speed >= ON_SPEED then
		state.fast += dt
		state.on = state.on or state.fast >= HOLD
	elseif not state.on then
		state.fast = 0
	end
	return state.on
end

-- A step no wing can fly in one frame: a portal or a respawn. The ribbon must not be drawn across it.
function TrailRules.jumped(distance: number, dt: number): boolean
	return distance > 20 + 400 * dt
end

-- sparks: per second, for both wing tips together. lifetime: of a ribbon. minLength: studs between a ribbon's segments, which is
-- what keeps it cheap when many fly together.
local FULL = { sparks = 30, lifetime = 1.1, minLength = 3 }
local LIGHT = { sparks = 10, lifetime = 0.55, minLength = 6 }

-- Whether to draw less. quality: the player's saved graphics level, 1 to 10, or 0 for automatic.
function TrailRules.isLight(touch: boolean, quality: number): boolean
	return touch or (quality >= 1 and quality <= 3)
end

function TrailRules.amount(touch: boolean, quality: number)
	return if TrailRules.isLight(touch, quality) then LIGHT else FULL
end

return TrailRules
