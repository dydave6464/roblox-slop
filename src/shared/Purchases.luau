-- Coin packs on their way: whoever pays real money gets at least the Coins the store showed. The server
-- fixes the amount when it opens the prompt, and it waits in the profile for the receipt, which may come
-- days later on another server. profile.purchases = { open = { [pack id] = Coins }, bought = { [pack id] =
-- { Coins, ... } } }: of the last prompt, and of finished purchases without a receipt yet, oldest first.
-- Pure Luau.
local Purchases = {}

local MOST = 3 -- bought ones of a pack that wait: a changed client could keep old amounts here

-- The prompt of a pack opens with this amount; what an earlier one left is replaced.
function Purchases.open(profile, packId: string, coins: number)
	profile.purchases.open[packId] = coins
end

-- What the store shows while the prompt is open must not be more than what is paid. Answers the amount,
-- and whether it has grown.
function Purchases.raise(profile, packId: string, coins: number): (number, boolean)
	local fixed = profile.purchases.open[packId] or 0
	if coins > fixed then
		profile.purchases.open[packId] = coins
		return coins, true
	end
	return fixed, false
end

-- True when a purchase of `coins` has to wait for the receipts of earlier ones. None that waits is ever
-- dropped. One worth as much as each of them needs no place: its receipt pays the amount of its day.
function Purchases.isFull(profile, packId: string, coins: number): boolean
	local list = profile.purchases.bought[packId] or {}
	return #list >= MOST and coins < math.max(table.unpack(list))
end

-- The prompt has closed, with a purchase or without.
function Purchases.close(profile, packId: string, bought: boolean)
	local purchases = profile.purchases
	local coins = purchases.open[packId]
	purchases.open[packId] = nil
	if bought and coins then
		local list = purchases.bought[packId] or {}
		purchases.bought[packId] = list
		if #list < MOST then
			table.insert(list, coins)
		end
	end
end

-- For a receipt: the amount fixed for it, and whether it was a "bought" one or that of an "open" prompt,
-- whose receipt was faster than the word of its end. nil: none.
function Purchases.take(profile, packId: string): (number?, string?)
	local purchases = profile.purchases
	local list = purchases.bought[packId]
	if list and #list > 0 then
		local coins = table.remove(list, 1)
		if #list == 0 then
			purchases.bought[packId] = nil
		end
		return coins, "bought"
	end
	local coins = purchases.open[packId]
	purchases.open[packId] = nil
	return coins, if coins then "open" else nil
end

local function good(coins): boolean
	return type(coins) == "number" and coins > 0 and coins < math.huge
end

-- What a loaded profile keeps. Packs that this version does not know stay.
function Purchases.clean(purchases)
	local out = { open = {}, bought = {} }
	for packId, coins in purchases.open do
		if type(packId) == "string" and good(coins) then
			out.open[packId] = coins
		end
	end
	for packId, list in purchases.bought do
		if type(packId) == "string" and type(list) == "table" then
			local kept = {}
			for _, coins in ipairs(list) do
				if good(coins) then
					table.insert(kept, coins)
				end
			end
			if #kept > 0 then
				out.bought[packId] = kept
			end
		end
	end
	return out
end

return Purchases
