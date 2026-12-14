-- The places for cores along the road: which is full, what comes next, and when.
-- Only rules, no map, so it can be tested alone.
local CoreSlots = {}
CoreSlots.__index = CoreSlots

-- pickEgg: Eggs.pick. roll: gives a random number from 0 up to, but not including, 1
function CoreSlots.new(config, pickEgg, roll)
	local self = setmetatable({ config = config, pickEgg = pickEgg, roll = roll, places = {}, thefts = 0 }, CoreSlots)
	for biome in config.Biomes do
		self.places[biome] = {}
		for slot = 1, config.CoresPerBiome do
			self.places[biome][slot] = { ready = 0 }
		end
	end
	return self
end

-- The new cores to put on the road now: { { biome, slot, rarity, size } }
function CoreSlots:step(now)
	local new = {}
	for biome, places in self.places do
		for slot, place in places do
			if place.ready and now >= place.ready then
				place.ready, place.token = nil, nil
				local size, rarity = self.pickEgg(self.config, biome, self.roll())
				table.insert(new, { biome = biome, slot = slot, rarity = rarity, size = size })
			end
		end
	end
	return new
end

-- A player grabs the core. The token belongs to this theft: an old one can't change the place.
function CoreSlots:take(biome, slot)
	self.thefts += 1
	self.places[biome][slot].token = self.thefts
	return self.thefts
end

function CoreSlots:_wait(biome, slot, token, ready)
	local place = self.places[biome][slot]
	if place.token == token then
		place.ready = math.min(place.ready or math.huge, ready)
	end
end

-- The player is home, but still holds the core
function CoreSlots:home(biome, slot, token, now)
	self:_wait(biome, slot, token, now + self.config.CoreHomeSeconds + self.config.CoreRespawnSeconds)
end

function CoreSlots:plugged(biome, slot, token, now)
	self:_wait(biome, slot, token, now + self.config.CoreRespawnSeconds)
end

-- The player lost the core. True: put it back in its place. False: a newer one is already there.
function CoreSlots:giveBack(biome, slot, token)
	local place = self.places[biome][slot]
	if place.token ~= token then
		return false
	end
	place.ready, place.token = nil, nil
	return true
end

-- Nobody wanted the core that lies here: the next step brings another one
function CoreSlots:renew(biome, slot, now)
	local place = self.places[biome][slot]
	if not place.token then
		place.ready = now
	end
end

return CoreSlots
