-- One model chasing one thief. It only does the maths, so it can be tested alone.
local FLAT = Vector3.new(1, 0, 1)
local Chase = {}
Chase.__index = Chase

-- from: where the model stands. homeZ: players past this line are safe.
-- playerSpeed: a model is always almost as fast as a fast player, so it stays close behind.
function Chase.new(config, rarity, from, homeZ, playerSpeed)
	return setmetatable({
		position = from,
		homeZ = homeZ,
		speed = math.max(config.ModelSpeeds[rarity], (playerSpeed or 0) * config.ModelKeepsUp),
		reach = config.ModelReach,
		wait = config.ModelWaitSeconds,
	}, Chase)
end

-- Moves the model for dt seconds. Returns "waiting", "chasing", "caught" or "safe".
-- The target may be another player every time.
function Chase:step(dt, target)
	if target.Z >= self.homeZ then
		return "safe"
	end
	if self.wait > 0 then
		self.wait -= dt
		return "waiting"
	end
	local offset = (target - self.position) * FLAT -- height doesn't matter
	local distance = offset.Magnitude
	local move = math.min(self.speed * dt, distance)
	if distance > 0 then
		self.position += offset.Unit * move
	end
	return if distance - move <= self.reach then "caught" else "chasing"
end

return Chase
