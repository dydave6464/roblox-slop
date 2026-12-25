-- The yardstick of every Coin reward: M, the Coins a minute of normal, active mining pays at the
-- player's stage, selling and walking included. Pure Luau.
-- The numbers of the model below are measured with tools/economy.luau, which plays whole players on the
-- real layout; tests/economy.spec.luau checks that the two agree.
local Catalog = require("./Catalog")
local Rules = require("./Rules")

local C = Catalog.constants

local Economy = {}

-- Rewards in Coins are a number of minutes of M: `minutes * Economy.rewardPerMinute(profile)`, given with
-- Rules.earn. What the other incomes are worth, as parts of M:
Economy.MEDITATION_SHARE = 0.10 -- a minute of meditation
Economy.PLOT_SHARE = 0.05 -- a minute of a plot whose six wings are as good as the worn one
Economy.CUBE_SHARE = Economy.PLOT_SHARE / C.plotCubes -- one such wing; bonus cubes earn the same
Economy.PILE_MINUTES = 480 -- the pile of a plot stops growing at this much of its income

-- Times to the next step for a normal player: what the simulation is checked against.
Economy.targets = {
	firstPickaxeMinutes = { 3, 5 },
	volcanicHours = { 1.5, 3 },
	nextPlanetFactor = { 1.4, 2 }, -- each planet takes this many times as long as the one before
	longestStepHours = 12, -- before the first ascension
	purchaseMinutes = 90, -- between two purchases on a planet, from the second one on, at most
	guardianSeconds = 300, -- of shooting alone at the guardian of a planet one has just reached
	purchaseJump = 9, -- times M by one pickaxe or backpack level within a planet's stage, at most
	planetJump = { 200, 1250 }, -- times M by a new planet, with the pickaxe one arrives with
}

---------------------------------------------------------------- mining
-- One planet as its layout has it, field and hidden spots together. OTHERS: the part of the minerals
-- that somebody else took. Seconds: `hop` from one mineral of a kind to the next, `trip` to the merchant
-- and back. PACE: the part of the time a normal player uses well.
local TIERS = { "special", "uncommon", "common" }
local NODES = { special = 12, uncommon = 19, common = 31 }
Economy.NODES = NODES
local HOP = { special = 3.6, uncommon = 2.2, common = 1.6 }
local TRIP = 11
local OTHERS = 0.25
local PACE = 0.65

-- Coins a minute without any multiplier: first the minerals that pay most for their time, then the
-- others as far as time is left and they are worth their room in the backpack.
function Economy.minedPerMinute(planetId: string, pickaxeId: string, capacity: number): number
	local planet, pickaxe = Catalog.planets[planetId], Catalog.pickaxes[pickaxeId]
	local kinds = {}
	for _, tier in TIERS do
		local mineral = Catalog.minerals[planet.minerals[tier]]
		local each = (math.ceil(mineral.health / pickaxe.power) * C.mineCooldown + HOP[tier]) / PACE
		table.insert(kinds, {
			each = each,
			there = NODES[tier] * (1 - OTHERS) * 60 / (mineral.respawn + each),
			value = pickaxe.yield * mineral.value,
		})
	end
	table.sort(kinds, function(a, b)
		return a.value / a.each > b.value / b.each
	end)
	local best, used, items, worth = 0, 0, 0, 0
	for _, kind in kinds do
		local mined = math.min(kind.there, math.max(60 - used, 0) / kind.each)
		used += mined * kind.each
		items += mined * pickaxe.yield
		worth += mined * kind.value
		-- waiting for the dear ones to come back is time for the merchant
		local seconds = math.max(used + items / math.max(capacity, 1) * TRIP / PACE, 60)
		best = math.max(best, worth * 60 / seconds)
	end
	return best
end

-- `upTo`: a planet; those after it do not count.
local function mined(profile, upTo: string?): number
	local last = if upTo then Catalog.planets[upTo].order else math.huge
	local capacity = Rules.backpackCapacity(profile)
	local best = 0
	for planetId, planet in Catalog.planets do
		if profile.unlocked[planetId] and planet.order <= last then
			best = math.max(best, Economy.minedPerMinute(planetId, profile.pickaxe, capacity))
		end
	end
	return best
end

-- M with everything that multiplies the player's Coins; with `upTo` as if they had no planet after that one.
function Economy.activePerMinute(profile, upTo: string?): number
	return mined(profile, upTo) * Rules.coinMultiplier(profile)
end

-- The profile without the lent things it wears: a wing or an aura from a trade counts as the player's own best one, or
-- as none; only when that is less, so it never raises M. The profile itself when nothing is lent. Only to read from.
function Economy.withoutLoans(profile)
	local wing, aura = Rules.findWing(profile, profile.equippedWing), Rules.findAura(profile, profile.equippedAura)
	if not (wing and wing.traded) and not (aura and aura.traded) then
		return profile
	end
	local copy = table.clone(profile)
	if wing and wing.traded then
		local best, most = nil, 0
		for _, own in profile.wings do
			local coins = if own.traded then 0 else Rules.wingCoins(profile, own)
			if coins > most then
				best, most = own.id, coins
			end
		end
		if most < Rules.wingCoins(profile, wing) then
			copy.equippedWing = best
		end
	end
	if aura and aura.traded then
		local best, most = nil, 1
		for _, own in profile.auras do
			local def = Catalog.auras[own.auraType]
			if not own.traded and def and def.coinMult > most then
				best, most = own.id, def.coinMult
			end
		end
		local def = Catalog.auras[aura.auraType]
		if def and most < def.coinMult then
			copy.equippedAura = best
		end
	end
	return copy
end

-- M for everything that is paid at once: a friend's wing, worn for a moment, must not multiply it. What takes its time
-- (mining, meditation, the plot) pays by what is really worn, only the time away does not (Rules.markLeft). tests/loans.spec.luau knows who may ask for which.
function Economy.rewardPerMinute(profile, upTo: string?): number
	return Economy.activePerMinute(Economy.withoutLoans(profile), upTo)
end

-- M without the worn wing and aura: what a displayed wing multiplies. Without the live bonuses too
-- (friends, group, weather), because a plot earns while its owner is away.
function Economy.basePerMinute(profile): number
	local bare = table.clone(profile)
	bare.equippedWing, bare.equippedAura, bare.live = nil, nil, nil
	return mined(profile) * Rules.coinMultiplier(bare)
end

return Economy
