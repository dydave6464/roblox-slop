-- One guard chasing one player. It only does the maths, so it can be tested alone.
local Chase = {}
Chase.__index = Chase

-- from: where the guard sleeps. homeZ: players past this line are safe.
-- teamPower: how strong the player's team is (0 without a team).
-- change: what an event does to guards: { speed = 0.8 } or { wake = 5 }, or nil.
function Chase.new(config, biome, from, homeZ, teamPower, change)
	local strength = math.min((teamPower or 0) / config.GuardPower[biome], 1)
	change = change or {}
	return setmetatable({
		position = from,
		homeZ = homeZ,
		speed = config.GuardSpeeds[biome] * (change.speed or 1),
		reach = config.GuardReach,
		sleep = change.wake or config.GuardWakeSeconds,
		fight = config.FightSeconds * strength,
		teamWins = strength >= 1,
	}, Chase)
end

-- Moves the guard for dt seconds.
-- Returns "asleep", "fighting", "beaten", "chasing", "caught" or "safe".
function Chase:step(dt, target)
	if target.Z >= self.homeZ then
		return "safe"
	end
	if self.sleep > 0 then
		self.sleep -= dt
		return "asleep"
	end
	if self.fight > 0 then
		self.fight -= dt
		if self.fight > 0 or not self.teamWins then
			return "fighting"
		end
	end
	if self.teamWins then
		return "beaten"
	end
	local offset = (target - self.position) * Vector3.new(1, 0, 1) -- height doesn't matter
	local distance = offset.Magnitude
	local move = math.min(self.speed * dt, distance)
	if distance > 0 then
		self.position += offset.Unit * move
	end
	return distance - move <= self.reach and "caught" or "chasing"
end

return Chase
