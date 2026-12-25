-- The leaderboards of the station: what is counted, how it is stored and shown. The store of ordered
-- values takes whole numbers only, and Coins outgrow them, so Coins are stored as a logarithm.
local Bonus = require("./Bonus")
local Format = require("./Format")

local Boards = {}

Boards.order = { "coins", "guardians", "book" }
Boards.list = {
	coins = { name = "Coins earned", store = "BoardCoins1" },
	guardians = { name = "Guardians defeated", store = "BoardGuardians1" },
	book = { name = "Collection", store = "BoardBook1" },
}
Boards.shown = 50 -- rows on a board
Boards.fetched = 100 -- rows read from the store: up to here a player's own place is known

local SCALE = 1e6

function Boards.encodeCoins(coins): number
	if type(coins) ~= "number" or not (coins > 0 and coins < math.huge) then
		return 0
	end
	return math.floor(math.log10(1 + coins) * SCALE)
end

-- The largest amount that is stored as `value`, so that showing it (which rounds down) does not turn
-- 1,000 into 999. Small amounts come back exactly.
function Boards.decodeCoins(value: number): number
	if value <= 0 then
		return 0
	end
	local coins = 10 ^ ((value + 1) / SCALE) - 1
	return if coins < 1e5 then math.floor(coins + 0.5) else coins
end

-- What a profile has on a board, as it is stored: a whole number, 0 for nothing.
function Boards.value(boardId: string, profile): number
	if boardId == "coins" then
		return Boards.encodeCoins(profile.earned)
	elseif boardId == "book" then
		return (Bonus.bookCount(profile))
	end
	local sum = 0
	for _, count in profile.defeated do
		sum += count
	end
	return if sum < 2 ^ 53 then math.floor(sum) else 2 ^ 53
end

function Boards.text(boardId: string, value: number): string
	return Format.short(if boardId == "coins" then Boards.decodeCoins(value) else value)
end

-- One board: the stored rows, best first, with the present players at the values they have right now.
-- Rows are { id = user id, value }. `least` is the last value of a full page, else 0: nobody knows the
-- place of who has less. Returns the rows in order and the places of the present players by user id.
function Boards.merge(stored: { any }, present: { any }, least: number): ({ any }, { [number]: number })
	local here, rows = {}, {}
	for _, row in present do
		here[row.id] = true
		if row.value > 0 and row.value >= least then
			table.insert(rows, row)
		end
	end
	for _, row in stored do
		if not here[row.id] and row.value > 0 then
			table.insert(rows, row)
		end
	end
	table.sort(rows, function(a, b)
		return if a.value ~= b.value then a.value > b.value else a.id < b.id
	end)
	local places = {}
	for place, row in rows do
		if here[row.id] then
			places[row.id] = place
		end
	end
	return rows, places
end

return Boards
