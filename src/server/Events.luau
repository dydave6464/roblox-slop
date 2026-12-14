-- Runs the events. Each one has a random place where its cores appear. The first ones are there
-- during the countdown, but nobody can take them yet (Main refuses it). It reaches the map only through "api", so it can be tested alone.
local Events = {}
Events.__index = Events

-- roll: gives a random number from 0 up to, but not including, 1
function Events.new(config, clock, traits, api, roll)
	local biomes = {}
	for biome in config.Biomes do
		table.insert(biomes, biome)
	end
	table.sort(biomes)
	return setmetatable({ config = config, clock = clock, traits = traits, api = api, roll = roll, biomes = biomes }, Events)
end

-- The event whose cores are open: { id, biome, starts, ends }, or nil
function Events:open()
	return self.opened and self.plan or nil
end

-- Starts the countdown of an event now, in place of any other one
function Events:force(id, now)
	local starts = now + self.config.Events.WarnSeconds
	self.forced = { id = id, starts = starts, ends = starts + self.config.Events.SmallSeconds }
end

function Events:_any(list)
	return list[math.floor(self.roll() * #list) + 1]
end

-- The event that should have a place at this moment, or nil
function Events:_wanted(now)
	if self.forced then
		if now < self.forced.ends then
			return self.forced
		end
		self.forced = nil
	end
	local event, after = self.clock.at(self.config, now)
	event = event or (after.starts - now <= self.config.Events.WarnSeconds and after or nil)
	return event
end

-- How many turns an event has had after this many seconds
function Events:_turns(id, seconds)
	if id == "gold" then
		local turns = 0
		for _, at in self.config.Events.GoldTurns do
			turns += if seconds >= at then 1 else 0
		end
		return turns
	end
	return math.floor(seconds / self.config.Events.TurnSeconds) + 1
end

function Events:_turn()
	local numbers, plan = self.config.Events, self.plan
	for _ = 1, if plan.id == "gold" then numbers.GoldCores else 1 do
		if self.api.count() >= numbers.MostCores then
			return
		end
		self.api.drop(plan.biome, self.traits.pick(self.config, plan.id, self.roll()), if plan.id == "meteor" then numbers.MeteorRarer else nil)
	end
end

function Events:step(now)
	local wanted = self:_wanted(now)
	local plan = self.plan
	if plan and (not wanted or wanted.id ~= plan.id or wanted.starts ~= plan.starts) then
		self.plan, self.opened = nil, false
		self.api.finish()
	end
	if wanted and not self.plan then
		-- Never twice in a row in the same biome
		local choices = {}
		for _, biome in self.biomes do
			if biome ~= self.last then
				table.insert(choices, biome)
			end
		end
		self.last = self:_any(choices)
		self.plan = { id = wanted.id, biome = self.last, starts = wanted.starts, ends = wanted.ends }
		self.done = 0
		self.api.prepare(self.plan)
	end
	plan = self.plan
	if plan then
		if now >= plan.starts and not self.opened then
			self.opened = true
			self.api.open(plan)
		end
		local turns = self:_turns(plan.id, math.max(0, now - plan.starts))
		if turns > self.done then
			self.done = turns -- missed turns are not made up for
			self:_turn()
		end
	end
	local _, after = self.clock.at(self.config, now)
	self.api.show(plan, after, now)
end

return Events
