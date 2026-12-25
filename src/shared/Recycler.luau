-- The Star Recycler: spare wings that were won become Stardust, ten Stardust are a spin of the wheel. Pure rules, the
-- rolls are passed in; src/server/Recycler asks them, client RecyclerUi shows them.
-- Nothing that can be bought may lead to a spin, neither for Robux nor for Coins, which are sold for Robux: only wings
-- that guardians drop are taken, and none that was bought (mark `bought`) or came by a trade (mark `traded`).
local Catalog = require("./Catalog")
local Days = require("./Days")
local Explore = require("./Explore")
local Rewards = require("./Rewards")
local Rules = require("./Rules")
local Spins = require("./Spins")
local Storage = require("./Storage")
local WingLimit = require("./WingLimit")

local Recycler = {}

Recycler.COST = 10 -- Stardust for a spin
Recycler.A_DAY = 10 -- spins out of Stardust in a day (UTC); those of events are on top
Recycler.SURE = 80 -- so many spins without the Fortune Wings at most, the last of them gives them
Recycler.WING = "fortune"

Recycler.DUST = { common = 2, rare = 4, legendary = 15, mythical = 60 }
Recycler.STAR, Recycler.MUTATED = 3, 2 -- times: each star, any mutation
local FAR = 0.5 -- times: a planet more than one below the highest

-- The wheel: what is shown and what is drawn. chance: percent, whole numbers that make 100. `reward` as in Rewards;
-- the guardian's wing is drawn (Rewards.guardianWing).
Recycler.prizes = {
	{ id = "coins", chance = 30, art = "coins", reward = { minutes = 3 } },
	{ id = "aura", chance = 24, art = "aura", reward = { auraPoints = 20 } },
	{ id = "energy", chance = 18, art = "crystal", reward = { energy = 3 } },
	{ id = "more_coins", chance = 14, art = "coins", reward = { minutes = 10 } },
	{ id = "fragment", chance = 8, art = "fragment", reward = { fragments = 1 } },
	{ id = "wing", chance = 5, art = "wings" },
	{ id = "fortune", chance = 1, reward = { wing = { wingType = Recycler.WING, mutation = "normal" } } },
}
Recycler.instead = { fragments = 3 } -- for the Fortune Wings, who has them already
Recycler.exchange = { minutes = 4, auraPoints = 20 } -- for a spin, where Roblox allows no wheel

---------------------------------------------------------------- wings to Stardust
-- Where the wing comes from in the end: an evolved one like the wing it was.
local function origin(wingType: string): string
	local def = Catalog.wings[wingType]
	while def.evolvedFrom do
		def = Catalog.wings[def.evolvedFrom]
	end
	return def.source
end

-- What the machine gives for a wing.
function Recycler.dust(profile, wing): number
	local dust = Recycler.DUST[Catalog.wings[wing.wingType].rarity] or 0
	dust *= Recycler.STAR ^ (wing.stars or 0) * (if wing.mutation ~= "normal" then Recycler.MUTATED else 1)
	local highest = Catalog.planets[Explore.highestPlanet(profile)].order
	if highest - Catalog.planets[WingLimit.home(wing.wingType)].order > 1 then
		dust = math.max(math.floor(dust * FAR), 1)
	end
	return dust
end

-- For every wing by its id: { dust, problem }. problem: why it cannot go in, nil if it can. "made": of the shop, the
-- laboratory or the start; "bought", "traded", "slot", "last" (of its kind); and as in Storage.problem "exclusive",
-- "equipped", "displayed".
function Recycler.wings(profile): { [string]: { dust: number, problem: string? } }
	local slots, count = {}, {}
	for _, wing in Rules.gunSlots(profile) do
		slots[wing.id] = true
	end
	for _, wing in profile.wings do
		count[wing.wingType] = (count[wing.wingType] or 0) + 1
	end
	local out = {}
	for _, wing in profile.wings do
		local problem = Storage.problem(profile, wing)
		out[wing.id] = {
			dust = Recycler.dust(profile, wing),
			problem = if problem == "exclusive" then problem
				elseif origin(wing.wingType) ~= "boss" then "made"
				elseif wing.bought then "bought"
				elseif wing.traded then "traded"
				elseif problem then problem
				elseif slots[wing.id] then "slot"
				elseif count[wing.wingType] <= 1 then "last"
				else nil,
		}
	end
	return out
end

-- The wings of these ids and what they give together, or nil and why: "bad_request", "not_owned", or a problem as above.
-- "last" also when together they are all of a kind.
function Recycler.check(profile, ids: any): (any, (string | number)?)
	if type(ids) ~= "table" then
		return nil, "bad_request"
	end
	local entries = 0
	for _ in ids do
		entries += 1
	end
	if entries == 0 or entries ~= #ids or entries > #profile.wings then
		return nil, "bad_request"
	end
	local known, seen, wings, dust, left = Recycler.wings(profile), {}, {}, 0, {}
	for _, wing in profile.wings do
		left[wing.wingType] = (left[wing.wingType] or 0) + 1
	end
	for _, id in ids do
		if type(id) ~= "string" or seen[id] then
			return nil, "bad_request"
		end
		seen[id] = true
		local wing, about = Rules.findWing(profile, id), known[id]
		if not wing then
			return nil, "not_owned"
		elseif about.problem then
			return nil, about.problem
		end
		left[wing.wingType] -= 1
		if left[wing.wingType] < 1 then
			return nil, "last"
		end
		dust += about.dust
		table.insert(wings, wing)
	end
	return wings, dust
end

-- Puts wings in. Returns { count, dust } or nil and why; all of them or none.
function Recycler.put(profile, ids: any): (any, string?)
	local wings, dust = Recycler.check(profile, ids)
	if not wings then
		return nil, dust :: string
	end
	for _, wing in wings do
		table.remove(profile.wings, table.find(profile.wings, wing))
	end
	profile.recycler.dust += dust :: number
	return { count = #wings, dust = dust }
end

-- The ids that "Spare ones" chooses: Common and Rare, without mutation and stars, of kinds that earn less than what the
-- player wears. One of each kind stays, or more if they are in use.
function Recycler.spare(profile): { string }
	local known, count = Recycler.wings(profile), {}
	for _, wing in profile.wings do
		count[wing.wingType] = (count[wing.wingType] or 0) + 1
	end
	local worn = Rules.findWing(profile, profile.equippedWing)
	local most = if worn then Rules.wingStats(worn).coinMult else 0
	local out = {}
	for _, wing in profile.wings do
		local def = Catalog.wings[wing.wingType]
		local plain = wing.mutation == "normal" and (wing.stars or 0) == 0 and (def.rarity == "common" or def.rarity == "rare")
		if plain and not known[wing.id].problem and def.coinMult < most and count[wing.wingType] > 1 then
			count[wing.wingType] -= 1
			table.insert(out, wing.id)
		end
	end
	return out
end

-- Whether the window asks once more before this wing goes in.
function Recycler.asks(wing): boolean
	local rarity = Catalog.wings[wing.wingType].rarity
	return wing.mutation ~= "normal" or (wing.stars or 0) > 0 or rarity == "legendary" or rarity == "mythical"
end

---------------------------------------------------------------- spins
-- Spins out of Stardust that the day still allows. A clock that runs back brings no new day.
function Recycler.leftToday(profile, now: number): number
	local own = profile.recycler
	return if Days.day(now) > own.day then Recycler.A_DAY else math.max(Recycler.A_DAY - own.used, 0)
end

-- The spins that can be made now: those of events, those out of Stardust.
function Recycler.spins(profile, now: number): (number, number)
	return Spins.count(profile), math.min(profile.recycler.dust // Recycler.COST, Recycler.leftToday(profile, now))
end

function Recycler.hasFortune(profile): boolean
	if profile.recycler.fortune then
		return true
	end
	for _, wing in profile.wings do
		if wing.wingType == Recycler.WING then
			return true
		end
	end
	return false
end

-- In how many spins at the latest the Fortune Wings come; nil for who has them.
function Recycler.sureIn(profile): number?
	return if Recycler.hasFortune(profile) then nil else math.max(Recycler.SURE - profile.recycler.dry, 1)
end

-- The prize for a roll in [0, 1).
function Recycler.draw(roll: number): any
	local at, sum = roll * 100, 0 -- in percent: the sums are whole numbers
	for _, prize in Recycler.prizes do
		sum += prize.chance
		if at < sum then
			return prize
		end
	end
	return Recycler.prizes[1]
end

-- What a prize is for this player, a reward as in Rewards. The guardian's wing needs its two rolls.
function Recycler.reward(profile, prize, wingRoll: number, mutationRoll: number): any
	if prize.id == "wing" then
		return { wing = Rewards.guardianWing(profile, wingRoll, mutationRoll) }
	elseif prize.id == "fortune" and Recycler.hasFortune(profile) then
		return Recycler.instead
	end
	return prize.reward
end

-- What a prize is, in words, for the list beside the wheel.
function Recycler.text(profile, prize): string
	if prize.id == "wing" then -- "Mutated Shard or Crystal Wings"
		return (string.gsub(Rewards.guardianText(profile), " Wings or ", " or "))
	end
	return Rewards.text(Rewards.preview(profile, Recycler.reward(profile, prize, 0, 0)))
end

local function pay(profile, now: number)
	if Spins.take(profile) then -- first those that have a limit in store
		return
	end
	local own, today = profile.recycler, Days.day(now)
	if today > own.day then
		own.day, own.used = today, 0
	end
	own.used += 1
	own.dust -= Recycler.COST
end

local function mayPay(profile, now: number): string?
	local events, dust = Recycler.spins(profile, now)
	if events + dust > 0 then
		return nil
	end
	return if profile.recycler.dust >= Recycler.COST then "day_over" else "no_spins"
end

-- Gives a prize, also with a full wing storage, and answers as Rewards.give does. A guardian's wing waits then, like
-- any won one (Storage.win): `waits`; `gone` = { wing, coins }, the one sold for it because too many wait; `sold` = the
-- Coins for the won wing, if that was the cheapest itself.
local function give(profile, reward): any
	local wing = reward.wing
	if not wing then
		return Rewards.give(profile, reward)
	end
	local given = Rewards.preview(profile, reward)
	if wing.wingType == Recycler.WING then -- it comes once, so it is added even when the storage is full
		given.wing = { id = "w" .. profile.nextItemId, wingType = wing.wingType, mutation = wing.mutation, stars = 0 }
		profile.nextItemId += 1
		table.insert(profile.wings, given.wing)
		return given
	end
	local own, waits, gone = Storage.win(profile, wing.wingType, 0, wing.mutation)
	given.wing, given.waits = own, waits or nil
	if gone and gone.wing == own then
		given.sold = gone.coins
	else
		given.gone = gone
	end
	return given
end

-- One spin. Returns { prize = its id, given = what `give` answered }, or nil and why ("no_spins", "day_over") with
-- nothing changed.
function Recycler.spin(profile, now: number, prizeRoll: number, wingRoll: number, mutationRoll: number): (any, string?)
	local problem = mayPay(profile, now)
	if problem then
		return nil, problem
	end
	local own, had = profile.recycler, Recycler.hasFortune(profile)
	local prize = Recycler.draw(prizeRoll)
	if Recycler.sureIn(profile) == 1 then
		prize = Recycler.prizes[#Recycler.prizes]
	end
	local given = give(profile, Recycler.reward(profile, prize, wingRoll, mutationRoll))
	pay(profile, now)
	if prize.id == "fortune" and not had then
		own.fortune = true
		WingLimit.grow(profile)
	end
	own.dry = if had or prize.id == "fortune" then 0 else own.dry + 1
	return { prize = prize.id, given = given }
end

-- The fixed exchange of one spin. It draws nothing and does not count for the Fortune Wings.
function Recycler.swap(profile, now: number): (any, string?)
	local problem = mayPay(profile, now)
	if problem then
		return nil, problem
	end
	pay(profile, now)
	return { given = Rewards.give(profile, Recycler.exchange) }
end

return Recycler
