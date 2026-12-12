-- What the admin panel may change about a player. Main decides who is an admin.
-- It only changes the numbers in Session, so it can be tested alone.
local Admin = {}
Admin.__index = Admin

function Admin.new(config, session)
	return setmetatable({ config = config, session = session }, Admin)
end

-- A whole number between low and high, or nil if it isn't a number
local function whole(value, low, high)
	if type(value) ~= "number" or value ~= value or math.abs(value) == math.huge then
		return nil
	end
	return math.clamp(math.floor(value), low, high)
end

local actions = {}

function actions:speed(p, speed)
	local steps = whole(speed, 0, 1e6)
	if not steps then
		return nil
	end
	local config = self.config
	p.upgrades = math.clamp(math.floor((steps - config.StartSpeed) / config.SpeedPerUpgrade), 0, #config.SpeedPrices)
	return "Speed " .. config.StartSpeed + config.SpeedPerUpgrade * p.upgrades
end

function actions:money(p, amount)
	local change = whole(amount, -1e15, 1e15)
	if not change then
		return nil
	end
	p.money = math.max(p.money + change, 0)
	return "Money changed"
end

function actions:spaces(p, spaces)
	local wanted = whole(spaces, 0, 1e3)
	if not wanted then
		return nil
	end
	p.spaces = self.session:_spaces(wanted, p.docks)
	return p.spaces .. " spaces"
end

function actions:_level(level)
	return whole(level, 1, #self.config.LevelSeconds + 1)
end

-- Onto the land. A full land gets one more space.
function actions:robot(p, id, level, player)
	local at = actions._level(self, level)
	if not at or not self.session:rarityOfRobot(id) then
		return nil
	end
	local slot = self.session:freeSpace(player)
	if not slot then
		if p.spaces >= self.config.StartSpaces + #self.config.SpacePrices then
			return nil, "Your land is full."
		end
		p.spaces += 1
		slot = p.spaces
	end
	p.docks[slot], p.dockLevels[slot], p.dockTraits[slot] = id, at, nil
	return "Robot summoned"
end

-- Into the team. In a full team it takes the place of the weakest robot.
function actions:team(p, id, level)
	local at = actions._level(self, level)
	if not at or not self.session:rarityOfRobot(id) then
		return nil
	end
	local spot, least = nil, math.huge
	for i = 1, self.config.TeamSize do
		local power = p.team[i] and self.session:_power(p.team[i], p.teamLevels[i]) or -1
		if power < least then
			spot, least = i, power
		end
	end
	p.team[spot], p.teamLevels[spot], p.teamTraits[spot] = id, at, nil
	return "Robot joined the team"
end

function actions:levels(p, level)
	local at = actions._level(self, level)
	if not at then
		return nil
	end
	for _, levels in { p.dockLevels, p.teamLevels } do
		for spot in levels do
			levels[spot] = at
		end
	end
	return "All robots are level " .. at
end

-- The tables stay the same ones: Session also keeps them per land
function actions:clear(p)
	for _, robots in { p.docks, p.team, p.dockLevels, p.teamLevels, p.dockTraits, p.teamTraits } do
		table.clear(robots)
	end
	return "All robots removed"
end

function actions:new(p)
	actions.clear(self, p)
	p.money, p.upgrades, p.spaces = 0, 0, self.config.StartSpaces
	return "You are a new player"
end

local public = { speed = true, money = true, spaces = true, robot = true, team = true, levels = true, clear = true, new = true }

-- Returns what happened, or nil (and sometimes why not)
function Admin:run(player, action, a, b)
	local p = self.session.players[player]
	if not p or not public[action] then
		return nil
	end
	return actions[action](self, p, a, b, player)
end

return Admin
