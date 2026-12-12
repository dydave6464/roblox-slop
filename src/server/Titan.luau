-- The fight against the Titan. It only does the maths, so it can be tested alone.
local Titan = {}
Titan.__index = Titan

function Titan.new(config)
	return setmetatable({
		numbers = config.Titan,
		seconds = config.Events.TitanSeconds,
		time = 0,
		left = 0, -- health
		most = 0,
		team = {}, -- player -> { done, away, stopped }: health taken away, seconds away, seconds still stopped
		stomp = config.Titan.StompEvery, -- seconds until the next one
	}, Titan)
end

-- The health this player has not taken away yet goes too, so the others can still win
function Titan:_remove(player)
	local rest = math.max(0, self.numbers.Health - self.team[player].done)
	self.team[player] = nil
	self.left = math.max(0, self.left - rest)
	self.most = math.max(0, self.most - rest)
	if next(self.team) == nil then
		self.left, self.most = 0, 0 -- no crumbs left over from rounding
	end
end

-- places: player -> { near, ready, hit } for everyone in the server
function Titan:step(dt, places)
	local numbers = self.numbers
	self.time += dt
	for player, place in places do
		if place.near and place.ready and not self.team[player] and self.time <= numbers.JoinSeconds then
			self.team[player] = { done = 0, away = 0, stopped = 0 }
			self.left += numbers.Health
			self.most += numbers.Health
		end
	end

	self.stomp -= dt
	local stomps = self.stomp <= 0
	if stomps then
		self.stomp += numbers.StompEvery
	end

	local fought = false
	for player, helper in table.clone(self.team) do
		local place = places[player]
		helper.away = if place and place.near then 0 else helper.away + dt
		if not place or not place.ready or helper.away > numbers.AwaySeconds then
			self:_remove(player)
			continue
		end
		if stomps and place.hit then
			helper.stopped = numbers.StompStops
		end
		if helper.stopped > 0 then
			helper.stopped -= dt
		elseif place.near then
			helper.done += dt
			self.left -= dt
			fought = true
		end
	end

	if fought and self.left <= 0 then
		return "beaten"
	end
	return if self.time >= self.seconds then "over" else "fighting"
end

function Titan:helpers()
	local out = {}
	for player in self.team do
		table.insert(out, player)
	end
	return out
end

function Titan:isHelping(player)
	return self.team[player] ~= nil
end

-- Health left, and the most it can be
function Titan:health()
	return math.max(0, self.left), self.most
end

-- Seconds until the stomp while its circle must be shown, or nil
function Titan:warning()
	return if self.stomp <= self.numbers.StompWarning then self.stomp else nil
end

return Titan
