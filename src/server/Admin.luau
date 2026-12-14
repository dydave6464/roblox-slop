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
	p.upgrades = 0
	for upgrade = 1, #self.config.SpeedPrices do
		if self.config.Speeds[upgrade + 1] <= steps then
			p.upgrades = upgrade
		end
	end
	return "Speed " .. self.config.Speeds[p.upgrades + 1]
end

function actions:money(p, amount)
	local change = whole(amount, -1e21, 1e21)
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
	p.docks[slot], p.dockLevels[slot], p.dockTraits[slot], p.hatching[slot] = id, at, nil, nil
	return "Robot summoned"
end

function actions:levels(p, level)
	local at = actions._level(self, level)
	if not at then
		return nil
	end
	for slot in p.dockLevels do
		if not p.hatching[slot] then
			p.dockLevels[slot] = at
		end
	end
	return "All robots are level " .. at
end

-- The tables stay the same ones: Session also keeps them per land
function actions:clear(p)
	for _, robots in { p.docks, p.dockLevels, p.dockTraits, p.hatching } do
		table.clear(robots)
	end
	return "All robots removed"
end

-- All cores on the land, this many seconds from now or sooner
function actions:hatch(p, seconds)
	local left = whole(seconds, 0, 1e6)
	if not left then
		return nil
	end
	for _, hatch in p.hatching do
		hatch.at = math.min(hatch.at, os.time() + left)
	end
	return "Hatching your cores"
end

function actions:new(p)
	actions.clear(self, p)
	p.money, p.upgrades, p.spaces = 0, 0, self.config.StartSpaces
	return "You are a new player"
end

local public = { speed = true, money = true, spaces = true, robot = true, levels = true, clear = true, hatch = true, new = true }

-- Returns what happened, or nil (and sometimes why not)
function Admin:run(player, action, a, b)
	local p = self.session.players[player]
	if not p or not public[action] then
		return nil
	end
	return actions[action](self, p, a, b, player)
end

return Admin
