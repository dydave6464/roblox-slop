-- The rules of the game. It knows nothing about the map, so it can be tested alone.
-- A "player" here can be any value that identifies one.
local Session = {}
Session.__index = Session

local ECONOMY = 2 -- the money of today. Saves without this number are from before 2026-12-14
local OLD_SPACES = 5 -- what everyone started with then

-- roll is a random number from 0 up to, but not including, 1.
-- rarer: how many times more often every rarity except the biome's first comes
function Session.pickCore(config, biome, roll, rarer)
	local list, total = config.Biomes[biome], 0
	local function weight(i)
		return list[i][2] * (if i > 1 then rarer or 1 else 1)
	end
	for i in list do
		total += weight(i)
	end
	local left = roll * total
	for i, entry in list do
		left -= weight(i)
		if left < 0 then
			return entry[1]
		end
	end
	return list[#list][1]
end

-- robots: rarity -> list of robot ids. traits: the Traits module.
-- eventRobots: model id -> true, for the event robots that are in the game.
-- An event robot's id holds its rarity too: "thunderam:laser".
function Session.new(config, robots, landIds, traits, eventRobots)
	local rarityOf = {}
	for rarity, ids in robots do
		for _, id in ids do
			rarityOf[id] = rarity
		end
	end
	for id in eventRobots or {} do
		for rarity in config.Income do
			rarityOf[id .. ":" .. rarity] = rarity
		end
	end
	return setmetatable({
		config = config,
		traits = traits,
		eventRobots = eventRobots or {},
		robots = robots,
		rarityOf = rarityOf,
		freeLands = table.clone(landIds),
		waiting = {},
		players = {}, -- player -> { land, carrying (a robot id), money, upgrades, spaces, docks, dockLevels, dockTraits, hatching, carryingTrait, carryingSize }
		docks = {}, -- land id -> its player's docks: { slot id -> robot id }
	}, Session)
end

-- A saved number of spaces, put right if it is missing or wrong. Never hides a robot.
function Session:_spaces(saved, docks)
	local start = self.config.StartSpaces
	local spaces = tonumber(saved) or start
	if spaces ~= spaces then -- not a number
		spaces = start
	end
	spaces = math.clamp(math.floor(spaces), start, start + #self.config.SpacePrices)
	for slot in docks do
		spaces = math.max(spaces, slot)
	end
	return spaces
end

-- Saved money, in the money of today: it grows as much as what the player's own robots earn
function Session:_money(saved, docks, dockTraits)
	local money = if type(saved.money) == "number" and saved.money > 0 and saved.money < math.huge then saved.money else 0
	if saved.economy == ECONOMY then
		return money
	end
	local old, new = 0, 0
	for slot, robot in docks do
		local rarity, bonus = self.rarityOf[robot], self:bonus(dockTraits[slot])
		old += (self.config.OldIncome[rarity] or 0) * bonus
		new += self.config.Income[rarity] * bonus
	end
	return money * (if old > 0 then math.max(1, new / old) else 1)
end

function Session:_giveLand(player)
	local land = table.remove(self.freeLands, 1)
	local p = self.players[player]
	p.land = land
	if land then
		self.docks[land] = p.docks
	end
	return land
end

-- saved: what export returned last time, or nil for a new player.
-- now: the time in seconds, which goes on while the player is away.
-- Returns the player's land, or nil if they have to wait for one.
function Session:addPlayer(player, saved, now)
	saved = saved or {}
	now = now or os.time()
	local function known(robots)
		local out = {}
		for spot, robot in robots or {} do
			if self.rarityOf[robot] then
				out[tonumber(spot)] = robot
			end
		end
		return out
	end
	local function levels(saved, robots) -- robots without a saved level are level 1
		local out, highest = {}, #self.config.LevelSeconds + 1
		for spot in robots do
			local level = saved and tonumber(saved[tostring(spot)]) or 1
			out[spot] = math.clamp(math.floor(level), 1, highest)
		end
		return out
	end
	local function traits(saved, robots) -- a missing or unknown trait means a normal robot
		local out = {}
		for spot in robots do
			local trait = type(saved) == "table" and saved[tostring(spot)] or nil
			out[spot] = if self:_trait(trait) then trait else nil
		end
		return out
	end
	local function number(value)
		return if type(value) == "number" and value == value and math.abs(value) < math.huge then value else nil
	end
	local function hatching(saved, robots) -- without a good moment, the robot is there already
		local out = {}
		for spot, robot in robots do
			local hatch = type(saved) == "table" and saved[tostring(spot)] or nil
			local at = type(hatch) == "table" and type(hatch.at) == "number" and hatch.at == hatch.at and hatch.at
			if at then
				out[spot] = {
					at = math.min(at, now + (self.config.HatchSeconds[self.rarityOf[robot]] or 0)), -- never longer than a new one
					x = number(hatch.x),
					z = number(hatch.z),
					biome = if self.config.Biomes[hatch.biome or ""] then hatch.biome else nil,
					size = if type(hatch.size) == "number" and self.config.Eggs[hatch.size] then hatch.size else nil,
					look = if type(hatch.look) == "number" and hatch.look >= 1 and hatch.look <= 9 and hatch.look % 1 == 0 then hatch.look else nil,
				}
			end
		end
		return out
	end
	local docks = known(saved.docks)
	local hatches = hatching(saved.hatching, docks)
	local dockLevels, dockTraits = levels(saved.dockLevels, docks), traits(saved.dockTraits, docks)
	-- Old saves have a team. Its robots walk on the land now; _spaces makes room for all of them.
	local team = known(saved.team)
	local teamLevels, teamTraits = levels(saved.teamLevels, team), traits(saved.teamTraits, team)
	local spots = {}
	for spot in team do
		table.insert(spots, spot)
	end
	table.sort(spots)
	local slot = 1
	for _, spot in spots do
		while docks[slot] do
			slot += 1
		end
		docks[slot], dockLevels[slot], dockTraits[slot] = team[spot], teamLevels[spot], teamTraits[spot]
	end
	self.players[player] = {
		money = self:_money(saved, docks, dockTraits),
		upgrades = math.min(saved.upgrades or 0, #self.config.SpeedPrices),
		spaces = self:_spaces(saved.spaces or (if next(saved) ~= nil then OLD_SPACES else nil), docks),
		docks = docks,
		dockLevels = dockLevels,
		dockTraits = dockTraits,
		hatching = hatches,
	}
	local land = self:_giveLand(player)
	if not land then
		table.insert(self.waiting, player)
	end
	return land
end

-- A copy of everything worth saving. Data stores need text as keys.
function Session:export(player)
	local p = self.players[player]
	local function copy(robots)
		local out = {}
		for spot, robot in robots do
			out[tostring(spot)] = robot
		end
		return out
	end
	local hatching = {}
	for slot, hatch in p.hatching do
		hatching[tostring(slot)] = table.clone(hatch)
	end
	return {
		economy = ECONOMY,
		money = p.money,
		upgrades = p.upgrades,
		spaces = p.spaces,
		docks = copy(p.docks),
		dockLevels = copy(p.dockLevels),
		dockTraits = copy(p.dockTraits),
		hatching = hatching,
	}
end

-- Returns the land that became free, and the waiting player who got it
function Session:removePlayer(player)
	local land = self:landOf(player)
	self.players[player] = nil
	local place = table.find(self.waiting, player)
	if place then
		table.remove(self.waiting, place)
	end
	if not land then
		return nil, nil
	end
	self.docks[land] = nil
	table.insert(self.freeLands, land)
	local nextPlayer = table.remove(self.waiting, 1)
	if nextPlayer then
		self:_giveLand(nextPlayer)
	end
	return land, nextPlayer
end

function Session:landOf(player)
	local p = self.players[player]
	return p and p.land
end

function Session:carrying(player)
	local p = self.players[player]
	return p and p.carrying
end

function Session:money(player)
	return self.players[player].money
end

function Session:robotAt(land, slot)
	return self.docks[land] and self.docks[land][slot]
end

-- The player who has this land, or nil
function Session:ownerOf(land)
	for player, p in self.players do
		if p.land == land then
			return player
		end
	end
	return nil
end

-- A robot's level, or nil if there is no robot
function Session:levelAt(land, slot)
	local p = self.players[self:ownerOf(land) or false]
	return p and p.dockLevels[slot]
end

-- When and where the robot in this space hatches: { at, x, z, biome, size, look }, or nil if it is there already
function Session:hatchingAt(land, slot)
	local p = self.players[self:ownerOf(land) or false]
	return p and p.hatching[slot]
end

-- In how many steps the core of this robot grows when it is opened. 1: it hatches by itself.
function Session:hatchSteps(robot, trait)
	local info = self:_trait(trait)
	return (self.config.HatchSteps[self.rarityOf[robot]] or 1) + (if info and info.tier >= self.config.HatchStepTier then 1 else 0)
end

-- How rare a robot is: 1 in so many cores of this biome (or of this event there). nil if it can't come from there
function Session:oddsOf(robot, trait, biome)
	local rarity, list = self.rarityOf[robot], self.config.Biomes[biome or ""]
	if not rarity or not list then
		return nil
	end
	local info, total, mine = self:_trait(trait), 0, 0
	for i, entry in list do
		local weight = entry[2] * (if i > 1 and info and info.event == "meteor" then self.config.Events.MeteorRarer else 1)
		total += weight
		mine += if entry[1] == rarity then weight else 0
	end
	local chance = mine / total
	local own = info and self.eventRobots[info.robot] and info.robotChance or 0 -- of the event's own robot
	if info then
		chance *= self.config.Tiers[info.tier].chance / 100
	end
	if info and robot == info.robot .. ":" .. rarity then
		chance *= own
	else
		local here = self.config.BiomeRobots[biome]
		local choices = {}
		for _, id in here and here[rarity] or {} do
			if self.rarityOf[id] == rarity then
				table.insert(choices, id)
			end
		end
		chance *= if table.find(choices, robot) then (1 - own) / #choices else 0
	end
	return if chance > 0 then 1 / chance else nil
end

-- Everything whose time is over: { { player, land, slot, robot, hatch, ready } }
-- ready: a rare core, which earns from now on but stays a core until its owner opens it. The others are robots now.
function Session:hatchDue(now)
	local due = {}
	for player, p in self.players do
		for slot, hatch in table.clone(p.hatching) do
			if hatch.at <= now and not hatch.ready then
				hatch.ready = self:hatchSteps(p.docks[slot], p.dockTraits[slot]) > 1
				if not hatch.ready then
					p.hatching[slot] = nil
				end
				table.insert(due, { player = player, land = p.land, slot = slot, robot = p.docks[slot], hatch = hatch, ready = hatch.ready })
			end
		end
	end
	return due
end

-- Makes a robot of a ready core. Returns where it stood, or nil if it can't be opened
function Session:openCore(player, land, slot)
	local p = self.players[player]
	local hatch = p and p.land == land and p.hatching[slot]
	if not hatch or not hatch.ready then
		return nil
	end
	p.hatching[slot] = nil
	return hatch
end

function Session:_trait(trait)
	return self.traits and self.traits.get(self.config, trait)
end

-- The trait of a robot, or nil for a normal one
function Session:traitAt(land, slot)
	local p = self.players[self:ownerOf(land) or false]
	return p and p.dockTraits[slot]
end

function Session:carryingTrait(player)
	local p = self.players[player]
	return p and p.carryingTrait
end

-- How many times more a robot with this trait earns
function Session:bonus(trait)
	local found = self:_trait(trait)
	return found and found.income or 1
end

-- The model of a robot: the same for every rarity of an event robot
function Session.modelOf(robotId)
	return (string.match(robotId, "^[^:]+"))
end

function Session:rarityOfRobot(robotId)
	return self.rarityOf[robotId]
end

-- What a robot of this rarity earns at this level
function Session.strength(config, rarity, level)
	return config.Income[rarity] * (1 + config.LevelBonus * (level - 1))
end

function Session:_income(robot, level, trait)
	local income = Session.strength(self.config, self.rarityOf[robot], level)
	return income * self:bonus(trait)
end

-- The player, if they may move robots on this land right now
function Session:_mover(player, land)
	local p = self.players[player]
	return p and p.land == land and not p.carrying and p or nil
end

function Session:spacesOf(player)
	return self.players[player].spaces
end

-- The first space without a robot, or nil on a full land
function Session:freeSpace(player)
	local p = self.players[player]
	for slot = 1, p.spaces do
		if not p.docks[slot] then
			return slot
		end
	end
	return nil
end

-- Price of the next space, or nil at the maximum
function Session:spacePrice(player)
	return self.config.SpacePrices[self.players[player].spaces - self.config.StartSpaces + 1]
end

-- Returns the new number of spaces, or nil if nothing was bought
function Session:buySpace(player, land)
	local p = self:_mover(player, land)
	local price = p and self:spacePrice(player)
	if not price or p.money < price then
		return nil
	end
	p.money -= price
	p.spaces += 1
	return p.spaces
end

-- Price of the next level of a docked robot, or nil if there is none
function Session:levelPrice(player, land, slot)
	local p = self.players[player]
	if not p or not p.land or p.land ~= land or not p.docks[slot] or p.hatching[slot] then
		return nil
	end
	local seconds = self.config.LevelSeconds[p.dockLevels[slot]]
	return seconds and seconds * self:_income(p.docks[slot], 1, p.dockTraits[slot])
end

-- Returns the new level, or nil if nothing changed
function Session:levelUp(player, land, slot)
	local p = self:_mover(player, land)
	local price = p and self:levelPrice(player, land, slot)
	if not price or p.money < price then
		return nil
	end
	p.money -= price
	p.dockLevels[slot] += 1
	return p.dockLevels[slot]
end

-- The robot a new core holds. roll: which of its rarity. eventRoll: whether it is the event's own robot.
-- biome: only the robots that live there, if it has any of this rarity.
function Session:chooseRobot(rarity, trait, roll, eventRoll, biome)
	local info = self:_trait(trait)
	if info and self.eventRobots[info.robot] and (eventRoll or 1) < info.robotChance then
		return info.robot .. ":" .. rarity
	end
	local choices = {}
	local here = self.config.BiomeRobots[biome or ""]
	for _, id in here and here[rarity] or {} do
		if self.rarityOf[id] == rarity then -- a robot without a model in the game is skipped
			table.insert(choices, id)
		end
	end
	if #choices == 0 then
		choices = self.robots[rarity]
	end
	return choices[math.floor(roll * #choices) + 1]
end

-- robotId: the robot inside the core. trait: what an event did to it, or nil for a normal core.
-- size: of the egg. A core from an event has none and weighs as much as a medium egg.
function Session:grab(player, robotId, trait, size)
	local p = self.players[player]
	size = size or 2
	if not p or not p.land or p.carrying or not self.rarityOf[robotId] or (trait and not self:_trait(trait)) or not self.config.Eggs[size] then
		return false
	end
	p.carrying, p.carryingTrait, p.carryingSize = robotId, trait, size
	return true
end

function Session:drop(player)
	local p = self.players[player]
	if p then
		p.carrying, p.carryingTrait, p.carryingSize = nil, nil, nil
	end
end

function Session:carryingSize(player)
	local p = self.players[player]
	return p and p.carryingSize
end

-- How fast a player walks right now: a bigger egg is a little heavier
function Session:carrySpeedOf(player)
	local size = self.players[player].carryingSize
	return self:speedOf(player) * (if size then self.config.Eggs[size].weight else 1)
end

-- hatch: { at, x, z, biome, size, look }, when and where on the land it hatches. Without it the robot is there at once.
-- Returns the new robot's id, or nil if the core cannot be placed here
function Session:plug(player, land, slot, hatch)
	local p = self.players[player]
	if not p or not p.carrying or p.land ~= land then
		return nil
	end
	if type(slot) ~= "number" or slot % 1 ~= 0 or slot < 1 or slot > p.spaces then
		return nil -- not one of the player's spaces
	end
	local robot = p.carrying
	p.docks[slot], p.dockLevels[slot], p.dockTraits[slot] = robot, 1, p.carryingTrait
	p.hatching[slot] = hatch
	p.carrying, p.carryingTrait, p.carryingSize = nil, nil, nil
	return robot
end

function Session:incomeOf(player)
	local p, total = self.players[player], 0
	if self:landOf(player) then
		for slot, robot in p.docks do
			if not p.hatching[slot] or p.hatching[slot].ready then
				total += self:_income(robot, p.dockLevels[slot], p.dockTraits[slot])
			end
		end
	end
	return total
end

function Session:speedOf(player)
	return self.config.Speeds[self.players[player].upgrades + 1]
end

-- Price of the next upgrade, or nil at top speed
function Session:speedPrice(player)
	return self.config.SpeedPrices[self.players[player].upgrades + 1]
end

function Session:buySpeed(player)
	local p = self.players[player]
	local price = p and self:speedPrice(player)
	if not price or p.money < price then
		return false
	end
	p.money -= price
	p.upgrades += 1
	return true
end

-- One second of income for everyone
function Session:tick()
	for player, p in self.players do
		p.money += self:incomeOf(player)
	end
end

return Session
