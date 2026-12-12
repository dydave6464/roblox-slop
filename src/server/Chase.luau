-- One guard chasing one player. It only does the maths, so it can be tested alone.
local FLAT = Vector3.new(1, 0, 1)
local Chase = {}
Chase.__index = Chase

-- from: where the guard sleeps. homeZ: players past this line are safe.
-- teamPower: how strong the player's team is (0 without a team).
-- playerSpeed: a guard is always almost as fast as a fast player, so it stays close behind.
function Chase.new(config, biome, from, homeZ, teamPower, playerSpeed)
	local strength = math.min((teamPower or 0) / config.GuardPower[biome], 1)
	return setmetatable({
		config = config,
		position = from,
		homeZ = homeZ,
		speed = math.max(config.GuardSpeeds[biome], (playerSpeed or 0) * config.GuardKeepsUp),
		reach = config.GuardReach,
		sleep = config.GuardWakeSeconds,
		start = nil, -- where the player took the core
		run = 0, -- how far the guard has run
		fight = strength > 0 and math.max(config.FightSeconds * strength, config.FightLeast) or 0, -- seconds of fight left
		teamWins = strength >= 1,
	}, Chase)
end

-- Moves the guard for dt seconds.
-- Returns "asleep", "chasing", "fighting" (the team stands in its way), "beaten", "caught" or
-- "safe". A guard always charges first. Then it meets the team, if there is one.
function Chase:step(dt, target)
	if target.Z >= self.homeZ then
		return "safe"
	end
	local flat = target * FLAT -- height doesn't matter
	self.start = self.start or flat
	if self.sleep > 0 then
		if (flat - self.start).Magnitude < self.config.GuardWakeStuds then
			self.sleep -= dt
			return "asleep"
		end
		self.sleep = 0
	end

	local offset = flat - self.position * FLAT
	local distance = offset.Magnitude
	if self.fight > 0 and (self.run >= self.config.MeetStuds or distance <= self.config.MeetDistance) then
		self.fight -= dt
		if self.fight > 0 or not self.teamWins then
			return "fighting"
		end
	end
	if self.teamWins and self.fight <= 0 then
		return "beaten"
	end

	local move = math.min(self.speed * dt, distance)
	if distance > 0 then
		self.position += offset.Unit * move
		self.run += move
	end
	return distance - move <= self.reach and "caught" or "chasing"
end

return Chase
