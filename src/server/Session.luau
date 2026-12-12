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
		players = {}, -- player -> { land, carrying, money, upgrades, docks, team }
		teams = {}, -- land id -> its player's team: { team spot -> robot id }
		docks = {}, -- land id -> its player's docks: { slot id -> robot id }
	}, Session)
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
	self.players[player] = {
		money = saved.money or 0,
		upgrades = math.min(saved.upgrades or 0, #self.config.SpeedPrices),
		docks = known(saved.docks),
		team = known(saved.team),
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
	return { money = p.money, upgrades = p.upgrades, docks = copy(p.docks), team = copy(p.team) }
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

function Session:_power(robot)
	return self.config.Power[self.rarityOf[robot]]
end

function Session:powerOf(player)
	local total = 0
	for _, robot in self.players[player].team do
		total += self:_power(robot)
	end
	return total
end

-- The player, if they may move robots on this land right now
function Session:_mover(player, land)
	local p = self.players[player]
	return p and p.land == land and not p.carrying and p or nil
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
		elseif not spot or self:_power(p.team[i]) < self:_power(p.team[spot]) then
			spot = i
		end
	end
	p.docks[slot], p.team[spot] = p.team[spot], p.docks[slot]
	return spot
end

-- Moves a robot from the team to the first free dock. Returns the dock, or nil if nothing moved.
function Session:toDock(player, land, spot)
	local p = self:_mover(player, land)
	if not p or not p.team[spot] then
		return nil
	end
	for slot = 1, self.config.Docks do
		if not p.docks[slot] then
			p.docks[slot], p.team[spot] = p.team[spot], nil
			return slot
		end
	end
	return nil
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
	local choices = self.robots[p.carrying]
	local robot = choices[math.floor(roll * #choices) + 1]
	self.docks[land][slot] = robot
	p.carrying = nil
	return robot
end

function Session:incomeOf(player)
	local land, total = self:landOf(player), 0
	if land then
		for _, robot in self.docks[land] do
			total += self.config.Income[self.rarityOf[robot]]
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
