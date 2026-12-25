-- Bookkeeping of the small finds: which cells are there, who opened which chest, when a mined
-- asteroid is back, and passing a ring. Pure Luau; times are passed in. Positions
-- are { x, y, z } tables; a find is what Space.finds gives: { id, kind, pos, facing = { x, z } }.
local FlightRules = require("./FlightRules")
local Space = require("./Space")

local FindRules = {}

FindRules.MAX_PARTS = 16 -- for one find
FindRules.RING_RADIUS = 30 -- studs from a ring's centre that count as through it
FindRules.ORE_SECONDS = 300 -- until a mined asteroid is back

local REACH = 2000 -- a cell appears when a player is this near
local SLACK = 500 -- and goes when nobody is within this much more

local CLAIMS_PER_USER = 1000 -- the oldest are forgotten: hours of opening nothing but chests
local USERS_LEFT = 100 -- players who left and whose chests are still remembered

local RING_SECONDS = 10
-- The furthest a trusted player moves between two looks: the best speed with a boost and the speed
-- check's margin, and packets that come up to 0.4 s late. More than that was a teleport.
local FASTEST = 330
local STEP_SLACK = 100

local BEACON_BESIDE = 24 -- studs from a beacon's middle to where players come back

---------------------------------------------------------------- cells
-- Brings `cells` (key -> { key, cx, cz, finds }) up to date with where the players are. Returns
-- the cells that came and those that went.
function FindRules.updateCells(cells, positions)
	local added, removed = {}, {}
	local kept = Space.activeCells(positions, REACH + SLACK)
	for key, cell in cells do
		if not kept[key] then
			cells[key] = nil
			table.insert(removed, cell)
		end
	end
	for key, at in Space.activeCells(positions, REACH) do
		if not cells[key] then
			local cell = { key = key, cx = at[1], cz = at[2], finds = Space.finds(at[1], at[2]) }
			cells[key] = cell
			table.insert(added, cell)
		end
	end
	return added, removed
end

---------------------------------------------------------------- chests
-- users: userId -> { ids = { [findId] = true }, order = list used as a ring, next }
-- left: the userIds that are not in the server, the first to leave first
function FindRules.newClaims()
	return { users = {}, left = {} }
end

function FindRules.claimed(claims, userId, id: string): boolean
	local user = claims.users[userId]
	return user ~= nil and user.ids[id] == true
end

-- True only the first time.
function FindRules.claim(claims, userId, id: string): boolean
	if FindRules.claimed(claims, userId, id) then
		return false
	end
	local user = claims.users[userId]
	if not user then
		user = { ids = {}, order = {}, next = 1 }
		claims.users[userId] = user
	end
	local oldest = user.order[user.next]
	if oldest then
		user.ids[oldest] = nil
	end
	user.order[user.next] = id
	user.next = user.next % CLAIMS_PER_USER + 1
	user.ids[id] = true
	return true
end

-- The ids of the chests a player has opened here, in no order.
function FindRules.openedChests(claims, userId): { string }
	local user = claims.users[userId]
	return if user then table.clone(user.order) else {}
end

function FindRules.claimsBack(claims, userId)
	local index = table.find(claims.left, userId)
	if index then
		table.remove(claims.left, index)
	end
end

function FindRules.claimsLeft(claims, userId)
	FindRules.claimsBack(claims, userId)
	if not claims.users[userId] then
		return
	end
	table.insert(claims.left, userId)
	if #claims.left > USERS_LEFT then
		claims.users[table.remove(claims.left, 1)] = nil
	end
end

---------------------------------------------------------------- Star Ore
-- ores: findId -> when a mined asteroid is back. Only those whose model was taken away meanwhile.
function FindRules.rememberOre(ores, id: string, readyAt: number)
	ores[id] = readyAt
end

function FindRules.oreReady(ores, id: string, now: number): boolean
	return ores[id] == nil or now >= ores[id]
end

function FindRules.sweepOres(ores, now: number)
	for id, readyAt in ores do
		if now >= readyAt then
			ores[id] = nil
		end
	end
end

---------------------------------------------------------------- Slipstream Ring
-- True if the straight way between two trusted positions, `seconds` apart, goes through the ring's
-- disc. From either side: the ring is as welcome on the way home.
function FindRules.crosses(from, to, ring, seconds: number): boolean
	local pos, n = ring.pos, ring.facing
	local before = (from.x - pos.x) * n.x + (from.z - pos.z) * n.z
	local after = (to.x - pos.x) * n.x + (to.z - pos.z) * n.z
	if (before < 0) == (after < 0) then
		return false
	end
	local dx, dy, dz = to.x - from.x, to.y - from.y, to.z - from.z
	local most = FASTEST * math.min(seconds, 1) + STEP_SLACK
	if not (dx * dx + dy * dy + dz * dz <= most * most) then
		return false
	end
	local share = before / (before - after)
	local x, y, z = from.x + dx * share - pos.x, from.y + dy * share - pos.y, from.z + dz * share - pos.z
	return x * x + y * y + z * z <= FindRules.RING_RADIUS ^ 2
end

-- passes: player -> { [ringId] = time }, emptied as the times pass
function FindRules.ringReady(passes, player, id: string, now: number): boolean
	local last = passes[player] and passes[player][id]
	return last == nil or now - last >= RING_SECONDS
end

function FindRules.ringUsed(passes, player, id: string, now: number)
	local mine = passes[player] or {}
	passes[player] = mine
	for ring, last in mine do
		if now - last >= RING_SECONDS then
			mine[ring] = nil
		end
	end
	mine[id] = now
end

---------------------------------------------------------------- Lost Beacon
-- Where a player comes back at a beacon: beside it, on the side that is in open space.
function FindRules.beaconPoint(find)
	local pos, facing = find.pos, find.facing
	for _, side in { 1, -1 } do
		local x, z = pos.x + facing.x * BEACON_BESIDE * side, pos.z + facing.z * BEACON_BESIDE * side
		if FlightRules.inOpenSpace(x, z) then
			return { x = x, y = pos.y, z = z }
		end
	end
	return table.clone(pos)
end

return FindRules
