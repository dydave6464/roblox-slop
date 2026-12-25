-- The hidden places' own positions and rules: where things stand in each place's frame, the
-- ship's power cells and vault as a plain state machine, and the nebula's whispers. Pure Luau;
-- players are any key (`who`) and times are passed in.
local Layout = require("./Layout")

local PlaceRules = {}

PlaceRules.ids = { "hollow_moon", "wingfall_graveyard", "long_silence", "whisper_nebula" }

---------------------------------------------------------------- frames
-- Every place has its own frame: the centre comes from Layout, -z looks at the station (turned by
-- TURN degrees), +x is to the right of that and y is up. Positions below are { x, y, z } in it.
local TURN = { hollow_moon = 0, wingfall_graveyard = 0, long_silence = 48, whisper_nebula = 0 }

local frames = {}
for _, id in PlaceRules.ids do
	local c, s = Layout.places[id].center, Layout.station.center
	local dx, dz = s.x - c.x, s.z - c.z
	local length = math.sqrt(dx * dx + dz * dz)
	dx, dz = dx / length, dz / length
	local a = math.rad(TURN[id])
	frames[id] = {
		center = c,
		look = { x = dx * math.cos(a) - dz * math.sin(a), z = dx * math.sin(a) + dz * math.cos(a) },
	}
end

-- centre and the flat unit direction of -z
function PlaceRules.frame(placeId)
	return frames[placeId]
end

function PlaceRules.toWorld(placeId, p)
	local f = frames[placeId]
	local look, c = f.look, f.center
	return { x = c.x - look.z * p[1] - look.x * p[3], y = c.y + p[2], z = c.z + look.x * p[1] - look.z * p[3] }
end

function PlaceRules.toLocal(placeId, position)
	local f = frames[placeId]
	local look = f.look
	local dx, dy, dz = position.x - f.center.x, position.y - f.center.y, position.z - f.center.z
	return { dx * -look.z + dz * look.x, dy, -(dx * look.x + dz * look.z) }
end

local function distance(a, b): number
	return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2 + (a.z - b.z) ^ 2)
end

-- The hidden place a position is in, by its real distance: flying past far below does not count.
function PlaceRules.at(position): string?
	for _, id in PlaceRules.ids do
		if distance(position, frames[id].center) <= Layout.places[id].radius then
			return id
		end
	end
	return nil
end

---------------------------------------------------------------- where things stand
PlaceRules.moon = {
	radius = 80,
	floorY = -32,
	nodes = { { -34, -32, 4 }, { -22, -32, 34 }, { 22, -32, 34 }, { 34, -32, 4 } },
	chest = { 0, -32, 46 },
}

PlaceRules.graveyard = {
	-- the ground in front of each wreck
	wrecks = { { 0, -92, -30 }, { -150, -40, 20 }, { 140, -58, -20 } },
}

PlaceRules.ship = {
	-- foot of each pedestal
	cells = { { 44, 14, -70 }, { -20, 0, -10 }, { -66, 6, 84 } },
	sockets = { { -10, 0, 36 }, { 10, 0, 36 }, { 0, 0, 53 } },
	reactor = { 0, 0, 42 },
	claim = { 0, 0, 79 },
	door = { z = 61, halfWidth = 8.5, height = 16 },
	vault = { halfWidth = 14, height = 20, zMin = 62, zMax = 90 },
}

PlaceRules.nebula = {
	heart = { 70, -30, 60 },
	falseSources = { { -140, 50, -40 }, { 10, 80, -170 } },
}
PlaceRules.fogRadius = 250
PlaceRules.heartRadius = 16

-- Every spot of a place, for the specs.
function PlaceRules.spots(placeId)
	local all = {}
	local function add(list)
		for _, p in list do
			table.insert(all, p)
		end
	end
	if placeId == "hollow_moon" then
		add(PlaceRules.moon.nodes)
		add({ PlaceRules.moon.chest })
	elseif placeId == "wingfall_graveyard" then
		add(PlaceRules.graveyard.wrecks)
	elseif placeId == "long_silence" then
		add(PlaceRules.ship.cells)
		add(PlaceRules.ship.sockets)
		add({ PlaceRules.ship.claim })
	else
		add({ PlaceRules.nebula.heart })
		add(PlaceRules.nebula.falseSources)
	end
	return all
end

---------------------------------------------------------------- the ship
PlaceRules.CARRY_SECONDS = 120
PlaceRules.OPEN_SECONDS = 60
PlaceRules.RESET_SECONDS = 300 -- from the opening

--[[ cells[i] = { state = "home" | "carried" | "placed", by, deadline, socket }
openedAt: when the vault opened, nil before; closed: true once it shut again. ]]
function PlaceRules.newShip()
	return {
		cells = { { state = "home" }, { state = "home" }, { state = "home" } },
		openedAt = nil,
		closed = false,
		claimed = {},
	}
end

function PlaceRules.carriedBy(ship, who): number?
	for i, cell in ship.cells do
		if cell.state == "carried" and cell.by == who then
			return i
		end
	end
	return nil
end

function PlaceRules.placedCount(ship): number
	local count = 0
	for _, cell in ship.cells do
		if cell.state == "placed" then
			count += 1
		end
	end
	return count
end

function PlaceRules.isOpen(ship, now: number): boolean
	return ship.openedAt ~= nil and now - ship.openedAt < PlaceRules.OPEN_SECONDS
end

-- Seconds until the cells are back, while the vault is shut after an opening; nil otherwise.
function PlaceRules.spentFor(ship, now: number): number?
	if not ship.openedAt or PlaceRules.isOpen(ship, now) then
		return nil
	end
	return math.max(ship.openedAt + PlaceRules.RESET_SECONDS - now, 0)
end

function PlaceRules.takeCell(ship, index, who, now: number): (boolean, string?)
	if ship.openedAt then
		return false, "spent"
	end
	if PlaceRules.carriedBy(ship, who) then
		return false, "carrying"
	end
	local cell = ship.cells[index]
	if not cell or cell.state ~= "home" then
		return false, "taken"
	end
	ship.cells[index] = { state = "carried", by = who, deadline = now + PlaceRules.CARRY_SECONDS }
	return true
end

-- "placed", "opened" for the last one, or nil and why not.
function PlaceRules.placeCell(ship, socket, who, now: number): (string?, string?)
	local index = PlaceRules.carriedBy(ship, who)
	if not index or now >= ship.cells[index].deadline then
		return nil, "no_cell"
	end
	if socket ~= 1 and socket ~= 2 and socket ~= 3 then
		return nil, "full"
	end
	for _, cell in ship.cells do
		if cell.socket == socket then
			return nil, "full"
		end
	end
	ship.cells[index] = { state = "placed", socket = socket }
	if PlaceRules.placedCount(ship) < #ship.cells then
		return "placed"
	end
	ship.openedAt = now
	ship.closed = false
	ship.claimed = {}
	return "opened"
end

-- The carrier died, left or flew away: the cell is back on its pedestal. Returns its number.
function PlaceRules.dropCell(ship, who): number?
	local index = PlaceRules.carriedBy(ship, who)
	if index then
		ship.cells[index] = { state = "home" }
	end
	return index
end

-- What time has changed since the last tick, in order.
function PlaceRules.tick(ship, now: number)
	local events = {}
	for i, cell in ship.cells do
		if cell.state == "carried" and now >= cell.deadline then
			table.insert(events, { kind = "expired", who = cell.by, cell = i })
			ship.cells[i] = { state = "home" }
		end
	end
	if ship.openedAt then
		if not ship.closed and not PlaceRules.isOpen(ship, now) then
			ship.closed = true
			table.insert(events, { kind = "closed" })
		end
		if now - ship.openedAt >= PlaceRules.RESET_SECONDS then
			local fresh = PlaceRules.newShip()
			ship.cells, ship.openedAt, ship.closed, ship.claimed = fresh.cells, nil, false, {}
			table.insert(events, { kind = "reset" })
		end
	end
	return events
end

-- One claim per player and opening; the 30 minutes per player are Explore.openVault's.
function PlaceRules.claim(ship, who, now: number): (boolean, string?)
	if not PlaceRules.isOpen(ship, now) then
		return false, "closed"
	end
	if ship.claimed[who] then
		return false, "claimed"
	end
	ship.claimed[who] = true
	return true
end

-- Is this position (in the ship's frame) in the vault or in its doorway?
function PlaceRules.inVault(p): boolean
	local vault, door = PlaceRules.ship.vault, PlaceRules.ship.door
	if p[2] < -3 or p[2] > vault.height + 3 then
		return false
	end
	if p[3] >= vault.zMin and p[3] <= vault.zMax then
		return math.abs(p[1]) <= vault.halfWidth + 1
	end
	return p[3] >= door.z - 1 and p[3] < vault.zMin and math.abs(p[1]) <= door.halfWidth
end

-- Where the n-th player shut in is put: in the hall beside the reactor, never on one spot.
function PlaceRules.vaultExit(n: number)
	local slot = (n - 1) % 12
	local side, k = if slot % 2 == 0 then -1 else 1, slot // 2
	return { side * (14 + (k // 3) * 4), 4, 46 + (k % 3) * 5 }
end

---------------------------------------------------------------- the nebula
local WHISPER_REACH = 420 -- past the nebula's far side, 400 studs from the heart
local FALSE_BEST = 110 -- a false whisper is loudest this far off and dies as you come closer

-- 0 to 1. The true whisper grows all the way to the heart; a false one fades near its source.
function PlaceRules.whisperVolume(isTrue: boolean, d: number): number
	if not (d >= 0 and d < WHISPER_REACH) then
		return 0
	end
	if isTrue then
		return 0.08 + 0.92 * (1 - d / WHISPER_REACH) ^ 1.5
	end
	if d >= FALSE_BEST then
		return 0.45 * (1 - (d - FALSE_BEST) / (WHISPER_REACH - FALSE_BEST))
	end
	return 0.45 * math.clamp((d - 25) / (FALSE_BEST - 25), 0, 1)
end

-- 0 outside the fog, 1 well inside it.
function PlaceRules.fogDepth(d: number): number
	if not (d < PlaceRules.fogRadius) then
		return 0
	end
	return math.min((PlaceRules.fogRadius - d) / 70, 1)
end

function PlaceRules.inHeart(position): boolean
	return distance(position, PlaceRules.toWorld("whisper_nebula", PlaceRules.nebula.heart)) <= PlaceRules.heartRadius
end

return PlaceRules
