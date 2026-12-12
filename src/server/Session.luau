-- The rules of the game. It knows nothing about the map, so it can be tested alone.
-- A "player" here can be any value that identifies one.
local Session = {}
Session.__index = Session

-- roll is a random number from 0 up to, but not including, 1
function Session.pickCore(config, biome, roll)
	local list, total = config.Biomes[biome], 0
	for _, entry in list do
		total += entry[2]
	end
	local left = roll * total
	for _, entry in list do
		left -= entry[2]
		if left < 0 then
			return entry[1]
		end
	end
	return list[#list][1]
end

-- robots: rarity -> list of robot ids
function Session.new(config, robots, landIds)
	local rarityOf = {}
	for rarity, ids in robots do
		for _, id in ids do
			rarityOf[id] = rarity
		end
	end
	return setmetatable({
		config = config,
		robots = robots,
		rarityOf = rarityOf,
		freeLands = table.clone(landIds),
		waiting = {},
		players = {}, -- player -> { land, carrying, money, upgrades, spaces, docks, team, dockLevels, teamLevels }
		teams = {}, -- land id -> its player's team: { team spot -> robot id }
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

function Session:_giveLand(player)
	local land = table.remove(self.freeLands, 1)
	local p = self.players[player]
	p.land = land
	if land then
		self.docks[land] = p.docks
		self.teams[land] = p.team
	end
	return land
end

-- saved: what export returned last time, or nil for a new player.
-- Returns the player's land, or nil if they have to wait for one.
function Session:addPlayer(player, saved)
	saved = saved or {}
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
	local docks, team = known(saved.docks), known(saved.team)
	self.players[player] = {
		money = saved.money or 0,
		upgrades = math.min(saved.upgrades or 0, #self.config.SpeedPrices),
		spaces = self:_spaces(saved.spaces, docks),
		docks = docks,
		team = team,
		dockLevels = levels(saved.dockLevels, docks),
		teamLevels = levels(saved.teamLevels, team),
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
	return {
		money = p.money,
		upgrades = p.upgrades,
		spaces = p.spaces,
		docks = copy(p.docks),
		team = copy(p.team),
		dockLevels = copy(p.dockLevels),
		teamLevels = copy(p.teamLevels),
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
	self.teams[land] = nil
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

function Session:teamAt(land, spot)
	return self.teams[land] and self.teams[land][spot]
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

function Session:teamLevelAt(land, spot)
	local p = self.players[self:ownerOf(land) or false]
	return p and p.teamLevels[spot]
end

-- What a robot of this rarity earns, and how hard it fights, at this level
function Session.strength(config, rarity, level)
	local times = 1 + config.LevelBonus * (level - 1)
	return config.Income[rarity] * times, config.Power[rarity] * times
end

function Session:_income(robot, level)
	local income = Session.strength(self.config, self.rarityOf[robot], level)
	return income
end

function Session:_power(robot, level)
	local _, power = Session.strength(self.config, self.rarityOf[robot], level)
	return power
end

function Session:powerOf(player)
	local p, total = self.players[player], 0
	for spot, robot in p.team do
		total += self:_power(robot, p.teamLevels[spot])
	end
	return total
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

-- Moves a robot from a dock to the team. In a full team it swaps with the weakest robot.
-- Returns the team spot, or nil if nothing moved.
function Session:toTeam(player, land, slot)
	local p = self:_mover(player, land)
	if not p or not p.docks[slot] then
		return nil
	end
	local spot
	for i = 1, self.config.TeamSize do
		if not p.team[i] then
			spot = i
			break
		elseif not spot or self:_power(p.team[i], p.teamLevels[i]) < self:_power(p.team[spot], p.teamLevels[spot]) then
			spot = i
		end
	end
	p.docks[slot], p.team[spot] = p.team[spot], p.docks[slot]
	p.dockLevels[slot], p.teamLevels[spot] = p.teamLevels[spot], p.dockLevels[slot]
	return spot
end

-- Moves a robot from the team to the first free dock. Returns the dock, or nil if nothing moved.
function Session:toDock(player, land, spot)
	local p = self:_mover(player, land)
	if not p or not p.team[spot] then
		return nil
	end
	local slot = self:freeSpace(player)
	if slot then
		p.docks[slot], p.team[spot] = p.team[spot], nil
		p.dockLevels[slot], p.teamLevels[spot] = p.teamLevels[spot], nil
	end
	return slot
end

-- Price of the next level of a docked robot, or nil if there is none
function Session:levelPrice(player, land, slot)
	local p = self.players[player]
	if not p or not p.land or p.land ~= land or not p.docks[slot] then
		return nil
	end
	local seconds = self.config.LevelSeconds[p.dockLevels[slot]]
	return seconds and seconds * self:_income(p.docks[slot], 1)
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

function Session:grab(player, rarity)
	local p = self.players[player]
	if not p or not p.land or p.carrying then
		return false
	end
	p.carrying = rarity
	return true
end

function Session:drop(player)
	local p = self.players[player]
	if p then
		p.carrying = nil
	end
end

-- Returns the new robot's id, or nil if the core cannot be plugged in here
function Session:plug(player, land, slot, roll)
	local p = self.players[player]
	if not p or not p.carrying or p.land ~= land then
		return nil
	end
	if type(slot) ~= "number" or slot % 1 ~= 0 or slot < 1 or slot > p.spaces then
		return nil -- not one of the player's spaces
	end
	local choices = self.robots[p.carrying]
	local robot = choices[math.floor(roll * #choices) + 1]
	p.docks[slot], p.dockLevels[slot] = robot, 1
	p.carrying = nil
	return robot
end

function Session:incomeOf(player)
	local p, total = self.players[player], 0
	if self:landOf(player) then
		for slot, robot in p.docks do
			total += self:_income(robot, p.dockLevels[slot])
		end
	end
	return total
end

function Session:speedOf(player)
	return self.config.StartSpeed + self.config.SpeedPerUpgrade * self.players[player].upgrades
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
