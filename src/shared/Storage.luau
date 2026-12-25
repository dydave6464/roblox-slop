-- Room for wings and auras: won wings that wait while the storage is full, wings sold for Coins, auras turned into
-- Aura points. Pure rules; src/server/Storage asks them, My Wings shows them.
local Bonus = require("./Bonus")
local Catalog = require("./Catalog")
local Economy = require("./Economy")
local Rules = require("./Rules")
local WingLimit = require("./WingLimit")

local C = Catalog.constants

local Storage = {}

Storage.WAITING = 10 -- so many won wings wait at most
Storage.KEPT = 3 -- spare ones of a kind that "Sell spare ones" leaves: as many as the laboratory joins
local SHOP_PART = 1 / 4 -- of the shop price
local SELL_MINUTES = 1 -- of M: no wing gives more
local AURA_PART = 1 / 5 -- of the price in the Aura Shop; with a third they gave as much as the points of meditation

function Storage.isFull(profile): boolean
	return #profile.wings >= Rules.wingLimit(profile)
end

---------------------------------------------------------------- what a wing gives
-- What the shop took for one wing of this kind, also for one evolved from it; nil for all others.
local function shopPrice(wingType: string): number?
	local def = Catalog.wings[wingType]
	while def.evolvedFrom do
		def = Catalog.wings[def.evolvedFrom]
	end
	return if def.source == "shop" then def.price else nil
end

-- The Coins for selling a wing: one minute of the player's own mining (M), no planet after the wing's counted. A wing
-- of the shop at most a quarter of what was paid for all that are in it, so buying to sell never pays. The minute
-- holds for them too: wings are kept through an ascension, and one that was cheap before it would buy planets after it.
-- Nothing for a wing from a trade: a friend far ahead could hand over any number. Nor do borrowed ones raise it (Economy.rewardPerMinute).
function Storage.value(profile, wing): number
	if wing.traded then
		return 0
	end
	local minute = SELL_MINUTES * Economy.rewardPerMinute(Bonus.lasting(profile), WingLimit.home(wing.wingType))
	local price = shopPrice(wing.wingType)
	return math.floor(if price then math.min(minute, SHOP_PART * price * 3 ^ (wing.stars or 0)) else minute)
end

-- Why a wing cannot be sold: "exclusive", "equipped", "displayed" or "last"; nil if it can.
function Storage.problem(profile, wing): string?
	local def = Catalog.wings[wing.wingType]
	if def.rarity == "exclusive" or def.source == "robux" or def.source == "map" then
		return "exclusive" -- a gift of the star map would come back when the profile is loaded (Profile)
	elseif wing.id == profile.equippedWing then
		return "equipped"
	elseif Rules.isDisplayed(profile, wing.id) then
		return "displayed"
	elseif #profile.wings <= 1 then
		return "last"
	end
	return nil
end

-- Whether the window asks once more before selling it: everything but a plain wing that the player has twice and does
-- not use. One that filled a weapon slot by itself has a twin to take its place.
function Storage.asks(profile, wing): boolean
	local def = Catalog.wings[wing.wingType]
	if wing.traded or wing.mutation ~= "normal" or (wing.stars or 0) > 0 or def.rarity ~= "common" or def.evolvedFrom then
		return true
	end
	for _, id in profile.gunSlots or {} do
		if id == wing.id then
			return true
		end
	end
	local worn = Rules.findWing(profile, profile.equippedWing)
	if worn and Rules.wingCoins(profile, wing) >= Rules.wingCoins(profile, worn) then
		return true
	end
	local count = 0
	for _, one in profile.wings do
		count += if one.wingType == wing.wingType then 1 else 0
	end
	return count <= 1
end

local function remove(profile, wing)
	table.remove(profile.wings, table.find(profile.wings, wing))
	for slot, id in profile.gunSlots do
		if id == wing.id then
			profile.gunSlots[slot] = nil
		end
	end
end

-- Returns { wingType, mutation, coins }, or nil and why.
function Storage.sell(profile, wingId): (any, string?)
	local wing = if type(wingId) == "string" then Rules.findWing(profile, wingId) else nil
	if not wing then
		return nil, "not_owned"
	end
	local problem = Storage.problem(profile, wing)
	if problem then
		return nil, problem
	end
	local coins = Storage.value(profile, wing)
	remove(profile, wing)
	Rules.refund(profile, coins)
	return { wingType = wing.wingType, mutation = wing.mutation, coins = coins }
end

-- The spare wings of a kind and what they give together: Normal, without stars, none on a cube or from a trade.
-- Storage.KEPT of them stay, first the ones that cannot be sold or are in a weapon slot. held(wing): it is in a trade.
function Storage.spare(profile, wingType, held: ((any) -> boolean)?): ({ any }, number)
	local free, stay, slots = {}, 0, {}
	for _, wing in Rules.gunSlots(profile) do
		slots[wing] = true
	end
	for _, wing in profile.wings do
		if wing.wingType == wingType and wing.mutation == "normal" and (wing.stars or 0) == 0 and not Rules.isDisplayed(profile, wing.id) then
			if wing.traded or slots[wing] or Storage.problem(profile, wing) or (held and held(wing)) then
				stay += 1
			else
				table.insert(free, wing)
			end
		end
	end
	for _ = stay + 1, Storage.KEPT do
		table.remove(free, 1)
	end
	return free, if free[1] then #free * Storage.value(profile, free[1]) else 0 -- all of them are the same
end

-- Returns { wingType, count, coins }, or nil, "none".
function Storage.sellSpare(profile, wingType, held: ((any) -> boolean)?): (any, string?)
	local spare, coins = Storage.spare(profile, wingType, held)
	if #spare == 0 then
		return nil, "none"
	end
	for _, wing in spare do
		remove(profile, wing)
	end
	Rules.refund(profile, coins)
	return { wingType = wingType, count = #spare, coins = coins }
end

---------------------------------------------------------------- won wings that wait
local function cheapest(wings): number
	local index, least = 1, math.huge
	for i, wing in wings do
		local worth = Rules.wingStats(wing).coinMult
		if worth < least then
			index, least = i, worth
		end
	end
	return index
end

-- A wing that was won: into the storage, or it waits. Returns the wing, whether it waits, and the one that had to go
-- for it: { wing, coins }, with more than Storage.WAITING of them the cheapest is sold. `mutation`: a sure one, not drawn.
function Storage.win(profile, wingType: string, mutationRoll: number, mutation: string?): (any, boolean, any)
	local wing = Rules.addWing(profile, wingType, mutationRoll)
	if wing or not Catalog.wings[wingType] then
		if wing and mutation then
			wing.mutation = mutation
		end
		return wing, false, nil
	end
	wing = { wingType = wingType, mutation = mutation or Rules.newMutation(wingType, mutationRoll), stars = 0 }
	profile.waiting = profile.waiting or {}
	table.insert(profile.waiting, wing)
	if #profile.waiting <= Storage.WAITING then
		return wing, true, nil
	end
	local gone = table.remove(profile.waiting, cheapest(profile.waiting))
	local coins = Storage.value(profile, gone)
	Rules.refund(profile, coins)
	return wing, gone ~= wing, { wing = gone, coins = coins }
end

-- Brings waiting wings in while there is room, the oldest first. Returns them.
function Storage.deliver(profile): { any }
	local came = {}
	while profile.waiting and profile.waiting[1] and not Storage.isFull(profile) do
		local wing = table.remove(profile.waiting, 1)
		wing.id = "w" .. profile.nextItemId
		profile.nextItemId += 1
		table.insert(profile.wings, wing)
		table.insert(came, wing)
	end
	return came
end

---------------------------------------------------------------- auras
local TIERS = {}
for i, entry in Catalog.auraTiers do
	TIERS[entry.tier] = i
end

-- By aura: a part of its price in the Aura Shop; one that is not sold there like the dearest of the nearest tier
-- below it that is. None for the gift of a place: it would come back when the profile is loaded (Profile).
local points = {}
for auraType, def in Catalog.auras do
	if def.source ~= "place" then
		local price, tier = def.price, TIERS[def.tier]
		while not price and tier > 1 do
			tier -= 1
			for _, other in Catalog.auras do
				if TIERS[other.tier] == tier and other.price then
					price = math.max(price or 0, other.price)
				end
			end
		end
		points[auraType] = math.floor(AURA_PART * (price or 0))
	end
end

-- The Aura points for an aura; 0 for one from a trade: a second account could meditate for the first.
function Storage.auraPoints(aura): number
	return if aura.traded then 0 else points[aura.auraType] or 0
end

function Storage.auraProblem(profile, aura): string?
	if Catalog.auras[aura.auraType].source == "place" then
		return "exclusive"
	end
	return if aura.id == profile.equippedAura then "equipped" else nil
end

-- Turns an aura into Aura points. Returns { auraType, points }, or nil and why.
function Storage.turnAura(profile, auraId): (any, string?)
	local aura, index = Rules.findAura(profile, auraId)
	if not aura then
		return nil, "not_owned"
	end
	local problem = Storage.auraProblem(profile, aura)
	if problem then
		return nil, problem
	end
	local gain = Storage.auraPoints(aura)
	table.remove(profile.auras, index)
	profile.auraPoints += gain
	return { auraType = aura.auraType, points = gain }
end

-- The auras that may go for a better one: the weakest first, only of kinds the player keeps another one of. nil if
-- they do not make enough room. held(aura): it is in a trade.
local function makingRoom(profile, auraType: string, held: ((any) -> boolean)?): { any }?
	local count, weaker = {}, {}
	for _, one in profile.auras do
		count[one.auraType] = (count[one.auraType] or 0) + 1
		if Catalog.auras[one.auraType].coinMult < Catalog.auras[auraType].coinMult and not Storage.auraProblem(profile, one) and not (held and held(one)) then
			table.insert(weaker, one)
		end
	end
	table.sort(weaker, function(a, b)
		local x, y = Catalog.auras[a.auraType].coinMult, Catalog.auras[b.auraType].coinMult
		return if x ~= y then x < y else a.id < b.id
	end)
	local out = {}
	for _, one in weaker do
		if #profile.auras - #out >= C.auraLimit and count[one.auraType] > 1 then
			count[one.auraType] -= 1
			table.insert(out, one)
		end
	end
	return if #profile.auras - #out < C.auraLimit then out else nil
end

-- An aura that was found. Without room it is turned into its points; but if it is better than some that the player
-- has twice, the weakest of those is. Returns the new aura or nil, and what was turned: { auraType, points } or nil.
function Storage.findAura(profile, auraType: string, held: ((any) -> boolean)?): (any, any)
	local aura, reason = Rules.addAura(profile, auraType)
	if aura or reason ~= "full" then
		return aura, nil
	end
	local weaker = makingRoom(profile, auraType, held)
	if not weaker then
		local gain = Storage.auraPoints({ auraType = auraType })
		profile.auraPoints += gain
		return nil, { auraType = auraType, points = gain }
	end
	local turned = { auraType = weaker[1].auraType, points = 0 }
	for _, one in weaker do
		turned.points += Storage.turnAura(profile, one.id).points
	end
	return Rules.addAura(profile, auraType), turned
end

-- For the toast about it.
function Storage.turnedText(turned): string
	return `Aura storage full: {Catalog.auras[turned.auraType].name} turned into {turned.points} Aura points.`
end

return Storage
