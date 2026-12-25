-- The rules of the Core, the column in the station that everybody fills with common and uncommon minerals until it
-- calls the Star Heart: what a mineral is worth to it, how much it takes from whom, what the giver gets, who helped
-- most today. Pure Luau; times are os.time().
--
-- A mineral counts by the minutes of the giver's own mining (M) that it is worth, so a new player's quartz fills it
-- as well as a rich player's star glass. It is kept as a part of 1, not in minutes: how many minutes the whole takes
-- follows the players who are here, and nothing jumps when somebody comes or goes.
local Catalog = require("./Catalog")
local Days = require("./Days")
local Economy = require("./Economy")
local Rules = require("./Rules")

local CoreRules = {}

CoreRules.MINUTES = 20 -- of play of everybody here for the whole Core
-- of them go into it: mining only what it takes brings 0.4 to 1 M a minute, and not everybody mines for it all the time
CoreRules.SHARE = 0.5
CoreRules.MOST = 0.5 -- of one Core from one player, while others here help too
CoreRules.HELPING = 300 -- seconds after a gift for which its giver counts as helping; an idle one limits nobody
CoreRules.PAID = 0.5 -- of the Coins the Merchant would pay
CoreRules.REST = 3600 -- seconds from one Star Heart it calls to the next
CoreRules.POWER = 10 -- "power" of the helpers' list for one minute of M
CoreRules.BEST = 3 -- names on that list
CoreRules.TIERS = { common = true, uncommon = true }
CoreRules.RANGE = 25 -- studs from its middle at which somebody can give

local NEARLY = 1e-9 -- of a part: what is lost in adding many small ones

type Helper = { name: string, power: number }
-- filled: 0 to 1; shared: by player, what they gave to this one while others were here; gaveAt: by player, when they
-- last gave to this one; day: Days.day of `today`; calledAt: when it last called the Star Heart.
export type Core = {
	filled: number, shared: { [any]: number }, gaveAt: { [any]: number }, day: number, today: { [any]: Helper }, calledAt: number?,
}
export type Plan = { list: { { mineralId: string, count: number } }, count: number, part: number, coins: number }

function CoreRules.new(): Core
	return { filled = 0, shared = {}, gaveAt = {}, day = 0, today = {} }
end

---------------------------------------------------------------- what somebody can give
-- Minutes of M that the whole Core takes.
function CoreRules.need(players: number): number
	return CoreRules.MINUTES * CoreRules.SHARE * math.max(players, 1)
end

-- How many of a mineral may go into the Core: 0 for one it does not take, and never those that the Merchant leaves
-- in the backpack, too (Rules.kept).
function CoreRules.spare(profile, mineralId: any): number
	local mineral = if type(mineralId) == "string" then Catalog.minerals[mineralId] else nil
	if not mineral or not CoreRules.TIERS[mineral.tier] then
		return 0
	end
	return math.max((profile.minerals[mineralId] or 0) - Rules.kept(profile, mineralId), 0)
end

-- What of the backpack may go into it, the cheapest first.
function CoreRules.givable(profile): { string }
	local ids = {}
	for id in profile.minerals do
		if CoreRules.spare(profile, id) > 0 then
			table.insert(ids, id)
		end
	end
	table.sort(ids, function(a, b)
		return Catalog.minerals[a].value < Catalog.minerals[b].value
	end)
	return ids
end

-- Minutes of the player's own mining that one of a mineral is worth. What multiplies their Coins (wings, also lent
-- ones, auras, friends) multiplies both, so it does not count.
function CoreRules.minutesOf(profile, mineralId: string): number
	return Catalog.minerals[mineralId].value * Rules.coinMultiplier(profile) / Economy.activePerMinute(profile)
end

-- Whether `id` may give only half of this one: while somebody else is here and has just given to it.
function CoreRules.limited(core: Core, id: any, players: number, now: number): boolean
	if players > 1 then
		for other, at in core.gaveAt do
			if other ~= id and now - at < CoreRules.HELPING then
				return true
			end
		end
	end
	return false
end

-- What the Core would take of `id` now, of one mineral or of all: only as many as it still needs. Changes nothing.
-- players: how many are here. nil and why: "full", "half" (their half is in it), "nothing" (to give).
function CoreRules.plan(core: Core, profile, id: any, players: number, now: number, mineralId: string?): (Plan?, string?)
	if core.filled >= 1 then
		return nil, "full"
	end
	local room = 1 - core.filled
	if CoreRules.limited(core, id, players, now) then
		room = math.min(room, CoreRules.MOST - (core.shared[id] or 0))
	end
	if room <= NEARLY then
		return nil, "half"
	end
	local need = CoreRules.need(players)
	local plan: Plan = { list = {}, count = 0, part = 0, coins = 0 }
	local worth = 0
	for _, each in if mineralId ~= nil then { mineralId } else CoreRules.givable(profile) do
		local spare = CoreRules.spare(profile, each)
		if spare > 0 and room - plan.part > NEARLY then
			local one = CoreRules.minutesOf(profile, each) / need
			-- the last one may be worth more than what is missing; it is paid all the same
			local count = math.min(spare, math.max(math.ceil((room - plan.part) / one - NEARLY), 1))
			table.insert(plan.list, { mineralId = each, count = count })
			plan.count += count
			plan.part += count * one
			worth += count * Catalog.minerals[each].value
		end
	end
	if plan.count == 0 then
		return nil, "nothing"
	end
	plan.coins = math.floor(CoreRules.PAID * worth * Rules.coinMultiplier(profile))
	return plan, nil
end

---------------------------------------------------------------- giving
-- The list of today's helpers begins anew at 00:00 UTC. True when it did.
function CoreRules.newDay(core: Core, now: number): boolean
	local day = Days.day(now)
	if core.day == day then
		return false
	end
	core.day, core.today = day, {}
	return true
end

-- Takes the minerals, pays for them and fills the Core. Answers what was taken, as `plan` does. What crewmates have
-- added to them (profile.crewNote) stays and comes with the next sale at the Merchant.
function CoreRules.give(core: Core, profile, id: any, name: string, players: number, now: number, mineralId: string?): (Plan?, string?)
	local plan, why = CoreRules.plan(core, profile, id, players, now, mineralId)
	if not plan then
		return nil, why
	end
	for _, one in plan.list do
		local left = profile.minerals[one.mineralId] - one.count
		profile.minerals[one.mineralId] = if left > 0 then left else nil
	end
	plan.coins = Rules.earn(profile, plan.coins)
	core.filled += plan.part
	if core.filled > 1 - NEARLY then
		core.filled = 1
	end
	if players > 1 then
		core.shared[id] = (core.shared[id] or 0) + plan.part
	end
	core.gaveAt[id] = now
	CoreRules.newDay(core, now)
	local helper = core.today[id] or { name = name, power = 0 }
	helper.name = name
	helper.power += plan.part * CoreRules.need(players) * CoreRules.POWER
	core.today[id] = helper
	return plan, nil
end

-- Today's best helpers, the best first, also those who have left: { name, power } with whole numbers.
function CoreRules.best(core: Core): { Helper }
	local list = {}
	for id, helper in core.today do
		table.insert(list, { id = tostring(id), name = helper.name, power = helper.power })
	end
	table.sort(list, function(a, b)
		return if a.power ~= b.power then a.power > b.power else a.id < b.id
	end)
	local out = {}
	for i = 1, math.min(#list, CoreRules.BEST) do
		out[i] = { name = list[i].name, power = math.max(math.floor(list[i].power + 0.5), 1) }
	end
	return out
end

---------------------------------------------------------------- when it is full
-- From when on a full Core may call the Star Heart, as far as it is up to the Core.
function CoreRules.readyAt(core: Core, now: number): number
	return if core.calledAt then math.max(core.calledAt + CoreRules.REST, now) else now
end

-- It has called: empty again. Today's helpers stay.
function CoreRules.called(core: Core, now: number)
	core.filled, core.shared, core.gaveAt, core.calledAt = 0, {}, {}, now
end

-- "43 %": rounded down, so that 100 % is really full; what is in it at all shows.
function CoreRules.percent(filled: number): string
	local whole = math.floor(filled * 100 + NEARLY)
	return (if filled > 0 then math.max(whole, 1) else 0) .. " %"
end

return CoreRules
