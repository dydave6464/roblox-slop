-- The guard of one nest: it sleeps, wakes when an egg is stolen, and chases one thief at a time.
-- It only does the maths, so it can be tested alone. A thief can be any value that identifies a player.
local FLAT = Vector3.new(1, 0, 1)
local Guard = {}
Guard.__index = Guard

-- nest: where it sleeps. homeZ: players past this line are safe.
function Guard.new(config, biome, nest, homeZ)
	return setmetatable({
		config = config,
		base = config.GuardSpeeds[biome],
		speed = config.GuardSpeeds[biome],
		nest = nest,
		position = nest,
		homeZ = homeZ,
		state = "asleep",
		wait = 0,
		thief = nil,
	}, Guard)
end

-- Somebody takes an egg. Asleep it always wakes. Awake it only notices a thief while it is
-- anywhere in its own biome, and then lets the old one go.
-- carrySpeed: how fast the thief is with the egg. pace: from the admin panel.
-- Returns whether it chases this thief, and who it let go.
function Guard:steal(thief, carrySpeed, pace)
	if self.state ~= "asleep" and math.abs(self.position.Z - self.nest.Z) > self.config.GuardNotices then
		return false, nil
	end
	local letGo = self.thief
	self.thief = thief
	self.state, self.wait = "waking", self.config.ModelWaitSeconds
	self.speed = math.max(self.base, carrySpeed * self.config.ModelKeepsUp) * (pace or 1)
	return true, letGo
end

-- This thief is gone, home or caught. If the guard was after them, it goes back.
function Guard:leave(thief)
	if thief ~= nil and self.thief == thief then
		self.thief, self.state = nil, "returning"
	end
end

-- Runs towards a place for dt seconds and stops there. Returns how many studs are left.
function Guard:_run(dt, to)
	local offset = (to - self.position) * FLAT -- height doesn't matter
	local distance = offset.Magnitude
	local move = math.min(self.speed * dt, distance)
	if distance > 0 then
		self.position += offset.Unit * move
	end
	return distance - move
end

-- Moves the guard for dt seconds. at: where its thief is, or nil if that isn't known right now.
-- Returns "caught", "safe" or "asleep" when that happens, or else nil.
function Guard:step(dt, at)
	if self.state == "returning" then
		if self:_run(dt, self.nest) <= 0.01 then
			self.position, self.state = self.nest, "asleep"
			return "asleep"
		end
	elseif self.thief ~= nil and at then
		if at.Z >= self.homeZ then
			self:leave(self.thief)
			return "safe"
		elseif self.state == "waking" then
			self.wait -= dt
			if self.wait <= 0 then
				self.state = "chasing"
			end
		elseif self:_run(dt, at) <= self.config.ModelReach then
			self:leave(self.thief)
			return "caught"
		end
	end
	return nil
end

return Guard
