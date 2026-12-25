-- Economy rules. Mutate profiles in place; failures return nil, reason.
-- Never creates randomness: rolls are passed in as numbers in [0, 1).
local Bonus = require("./Bonus")
local Catalog = require("./Catalog")
local CrewRules = require("./CrewRules")
local GunRules = require("./GunRules")
local Monetization = require("./Monetization")
local Purchases = require("./Purchases")
local WingLimit = require("./WingLimit")

local C = Catalog.constants

local Rules = {}

local function isFinite(n)
	return type(n) == "number" and n == n and n ~= math.huge and n ~= -math.huge
end

-- A usable roll is a number in [0, 1).
local function validRoll(r)
	return type(r) == "number" and r >= 0 and r < 1
end

local function knownPlanet(planetId)
	return type(planetId) == "string" and Catalog.planets[planetId] ~= nil
end

-- Whole number >= 0, or 0 for anything else.
local function cleanAmount(n)
	if isFinite(n) and n > 0 then
		return math.floor(n)
	end
	return 0
end

function Rules.findWing(profile, wingId)
	for _, w in profile.wings do
		if w.id == wingId then
			return w
		end
	end
	return nil
end

function Rules.wingStats(wing)
	local base = WingLimit.base(wing)
	local mut = Catalog.mutations[wing.mutation] or Catalog.mutations.normal
	local stars = wing.stars or 0
	local statMult = 1 + mut.statBonus
	return {
		speed = math.min(C.speedCap, base.speed * statMult * (1 + C.starSpeed * stars)),
		power = base.power * statMult * (1 + C.starPower * stars),
		coinMult = base.coinMult * mut.coinMult * C.starCoin ^ stars,
	}
end

-- The Coin bonus of a wing of this player, worn or on the plot, as far as it counts (WingLimit). For
-- every amount of Coins; wingStats shows what the wing itself has.
function Rules.wingCoins(profile, wing): number
	return WingLimit.coins(profile, wing, Rules.wingStats(wing).coinMult)
end

function Rules.findAura(profile, auraId)
	if type(auraId) ~= "string" then
		return nil
	end
	for i, a in profile.auras do
		if a.id == auraId then
			return a, i
		end
	end
	return nil
end

function Rules.coinMultiplier(profile)
	local mult = 1
	local wing = Rules.findWing(profile, profile.equippedWing)
	if wing then
		mult = Rules.wingCoins(profile, wing)
	end
	local owned = Rules.findAura(profile, profile.equippedAura)
	local auraDef = if owned then Catalog.auras[owned.auraType] else nil
	if auraDef then
		mult *= auraDef.coinMult
	end
	if profile.passes.coins2x then
		mult *= 2
	end
	return mult * (1 + Bonus.saved(profile)) * (1 + Bonus.live(profile))
end

-- The one way to gain Coins. Returns what was added: 0 for an amount that makes no sense.
function Rules.earn(profile, amount): number
	if not isFinite(amount) or amount <= 0 or not isFinite(profile.coins + amount) then
		return 0
	end
	profile.coins += amount
	profile.earned = math.max(profile.earned or 0, 0) + amount
	return amount
end

-- Coins that are not earned (leaderboard): for something the player had already, or bought with Robux.
function Rules.refund(profile, amount): number
	if not isFinite(amount) or amount <= 0 or not isFinite(profile.coins + amount) then
		return 0
	end
	profile.coins += amount
	return amount
end

function Rules.backpackCapacity(profile)
	local level = profile.upgrades.backpack
	local cap = Catalog.backpack.base
	if level > 0 and Catalog.backpack.levels[level] then
		cap = Catalog.backpack.levels[level].capacity
	end
	if profile.passes.backpack then
		cap += C.backpackPassBonus
	end
	return cap
end

function Rules.backpackCount(profile)
	local n = 0
	for _, amount in profile.minerals do
		n += amount
	end
	return n
end

-- How many of each mineral all evolutions take together; the others are only for selling.
local EVOLVE_NEEDS = {}
for _, evolution in Catalog.evolutions do
	for id, n in evolution.minerals do
		EVOLVE_NEEDS[id] = (EVOLVE_NEEDS[id] or 0) + n
	end
end

function Rules.evolveNeeds(mineralId: string): number?
	return EVOLVE_NEEDS[mineralId]
end

-- What "Sell all" leaves of a mineral. "all": the player locked it. "some": nobody has decided, and it keeps
-- what the evolutions take. nil: nothing, it is only for selling or the player unlocked it.
-- profile.locks: true or false by the player; "auto" once the player was told or chose it; else absent.
function Rules.lockOf(profile, mineralId: string): string?
	local lock = profile.locks[mineralId]
	if lock == true then
		return "all"
	end
	return if lock ~= false and EVOLVE_NEEDS[mineralId] then "some" else nil
end

-- How many of a mineral in the backpack are not sold.
function Rules.kept(profile, mineralId: string): number
	local lock, have = Rules.lockOf(profile, mineralId), profile.minerals[mineralId] or 0
	return if lock == "all" then have elseif lock == "some" then math.min(have, EVOLVE_NEEDS[mineralId]) else 0
end

-- locked: true, false, or "auto" for a mineral that an evolution needs.
function Rules.setLock(profile, mineralId, locked)
	local known = type(mineralId) == "string" and Catalog.minerals[mineralId] ~= nil
	if not known or not (type(locked) == "boolean" or (locked == "auto" and EVOLVE_NEEDS[mineralId])) then
		return nil, "bad_request"
	end
	profile.locks[mineralId] = locked
	return true
end

-- How much of the backpack is not sold.
function Rules.lockedCount(profile): number
	local n = 0
	for id in profile.minerals do
		n += Rules.kept(profile, id)
	end
	return n
end

-- Answers { gained, fragment, locked }; locked: the first of a mineral that is kept for the evolutions,
-- so that the player can be told once.
function Rules.collectNode(profile, mineralId, fragmentRoll, inHiddenSpot)
	local mineral = Catalog.minerals[mineralId]
	if not mineral or not profile.unlocked[mineral.planet] then
		return nil, "locked"
	end
	local free = Rules.backpackCapacity(profile) - Rules.backpackCount(profile)
	if free <= 0 then
		return nil, "backpack_full"
	end
	local gained = math.min(Catalog.pickaxes[profile.pickaxe].yield, free)
	local chance = C.fragmentChance
	if inHiddenSpot then
		chance *= C.hiddenFragmentMult
	end
	local fragment = validRoll(fragmentRoll) and fragmentRoll < chance
	profile.minerals[mineralId] = (profile.minerals[mineralId] or 0) + gained
	if fragment then
		profile.fragments[mineral.planet] = (profile.fragments[mineral.planet] or 0) + 1
	end
	local locked = EVOLVE_NEEDS[mineralId] ~= nil and profile.locks[mineralId] == nil
	if locked then
		profile.locks[mineralId] = "auto"
	end
	return { gained = gained, fragment = fragment, locked = locked }
end

-- Mining side by side: a part of what broke, noted at the breaking and paid with the next sale, whoever is near then
-- and whatever becomes of the minerals. `share`: 0.05 for each crewmate beside (CrewRules.bonus). Before multipliers.
function Rules.noteCrew(profile, mineralId, gained: number, share: number)
	local mineral = Catalog.minerals[mineralId]
	if mineral and gained > 0 and share > 0 then
		profile.crewNote += mineral.value * gained * math.min(share, CrewRules.BONUS)
		profile.crewNote = Rules.crewNote(profile)
	end
end

-- What is noted, never more than a full backpack of the best mineral could have brought.
function Rules.crewNote(profile): number
	local best = 0
	for _, mineral in Catalog.minerals do
		best = if profile.unlocked[mineral.planet] then math.max(best, mineral.value) else best
	end
	return math.min(profile.crewNote, CrewRules.BONUS * Rules.backpackCapacity(profile) * best)
end

-- Sells what is not kept. Answers all Coins, and how many of them the crew has added. Without a sale the note waits.
function Rules.sellAll(profile): (number, number)
	local base, kept = 0, {}
	for id, amount in profile.minerals do
		local mineral = Catalog.minerals[id]
		if mineral then
			local stays = Rules.kept(profile, id)
			base += mineral.value * (amount - stays)
			kept[id] = if stays > 0 then stays else nil
		end
	end
	local coins, crew = 0, 0
	if base > 0 then
		coins = math.floor(base * Rules.coinMultiplier(profile))
		crew = math.floor(Rules.crewNote(profile) * Rules.coinMultiplier(profile))
		profile.crewNote = 0
	end
	profile.minerals = kept
	Rules.earn(profile, coins + crew)
	return coins + crew, crew
end

function Rules.buyPickaxe(profile, id)
	local pickaxe = Catalog.pickaxes[id]
	if not pickaxe then
		return nil, "unknown"
	end
	local current = Catalog.pickaxes[profile.pickaxe]
	if pickaxe.order ~= current.order + 1 then
		return nil, "not_next"
	end
	if profile.coins < pickaxe.price then
		return nil, "not_enough"
	end
	profile.coins -= pickaxe.price
	profile.pickaxe = id
	return true
end

function Rules.buyUpgrade(profile, kind)
	if kind ~= "backpack" and kind ~= "blast" then
		return nil, "unknown"
	end
	local levels = Catalog[kind].levels
	local nextLevel = levels[profile.upgrades[kind] + 1]
	if not nextLevel then
		return nil, "maxed"
	end
	if profile.coins < nextLevel.price then
		return nil, "not_enough"
	end
	profile.coins -= nextLevel.price
	profile.upgrades[kind] += 1
	return true
end

function Rules.unlockPlanet(profile, planetId)
	local planet = Catalog.planets[planetId]
	if not planet then
		return nil, "unknown"
	end
	if profile.unlocked[planetId] then
		return nil, "already"
	end
	if profile.coins < planet.unlockCost then
		return nil, "not_enough"
	end
	profile.coins -= planet.unlockCost
	profile.unlocked[planetId] = true
	profile.reached = WingLimit.reached(profile)
	WingLimit.grow(profile)
	return true
end

function Rules.rollMutation(r)
	if not validRoll(r) then
		return "normal"
	end
	-- Work in percent: cumulative sums (80, 92, 97, 99.5) are exact doubles.
	local roll = r * 100
	local cumulative = 0
	for _, id in Catalog.mutationOrder do
		cumulative += Catalog.mutations[id].chance
		if roll < cumulative then
			return id
		end
	end
	return Catalog.mutationOrder[#Catalog.mutationOrder]
end

function Rules.wingLimit(profile)
	if profile.passes.storage then
		return Catalog.wingLimitPass
	end
	return C.wingLimit
end

-- The mutation of a new wing: the paid wing, the star map's and the Fortune Wings have their printed stats, never one.
function Rules.newMutation(wingType, mutationRoll)
	local source = Catalog.wings[wingType].source
	local fixed = wingType == "nebula" or source == "map" or source == "wheel"
	return if fixed then "normal" else Rules.rollMutation(mutationRoll)
end

function Rules.addWing(profile, wingType, mutationRoll)
	if not Catalog.wings[wingType] then
		return nil, "unknown"
	end
	if #profile.wings >= Rules.wingLimit(profile) then
		return nil, "inventory_full"
	end
	local wing = { id = "w" .. profile.nextItemId, wingType = wingType, mutation = Rules.newMutation(wingType, mutationRoll), stars = 0 }
	profile.nextItemId += 1
	table.insert(profile.wings, wing)
	return wing
end

function Rules.buyWing(profile, wingType, mutationRoll)
	local def = Catalog.wings[wingType]
	if not def or def.source ~= "shop" then
		return nil, "not_for_sale"
	end
	if profile.coins < def.price then
		return nil, "not_enough"
	end
	if #profile.wings >= Rules.wingLimit(profile) then
		return nil, "inventory_full"
	end
	local wing = Rules.addWing(profile, wingType, mutationRoll)
	profile.coins -= def.price
	return wing
end

function Rules.equipWing(profile, wingId)
	if not Rules.findWing(profile, wingId) then
		return nil, "not_owned"
	end
	profile.equippedWing = wingId
	return true
end

-- Boss rules ---------------------------------------------------------------

function Rules.rollBossDrop(bossId, r)
	local boss = Catalog.bosses[bossId]
	if not boss or not validRoll(r) then
		return nil
	end
	-- Work in percent, rarest first: cumulative sums (0.5, 5, 20, 55) are exact.
	local roll = r * 100
	local cumulative = 0
	for i = #boss.drops, 1, -1 do
		local drop = boss.drops[i]
		cumulative += drop.chance
		if roll < cumulative then
			return drop.wing
		end
	end
	return nil
end

function Rules.bossHealth(bossId, contributors)
	local boss = Catalog.bosses[bossId]
	return boss.health * (1 + C.bossExtraPlayerHealth * (math.max(contributors, 1) - 1))
end

-- The blast power of one of the profile's wings.
function Rules.gunDamage(profile, wing)
	if not wing then
		return 0
	end
	local level = Catalog.blast.levels[profile.upgrades.blast]
	local bonus = if level then level.bonus else 0
	return Rules.wingStats(wing).power * (1 + bonus)
end

function Rules.blastDamage(profile)
	return Rules.gunDamage(profile, Rules.findWing(profile, profile.equippedWing))
end

-- Weapon slots --------------------------------------------------------------

-- The wings of the weapon slots: the worn one, then those chosen for slots 2 and 3. A slot without a
-- choice, or whose wing is gone or worn, gets the strongest wing of a gun type that is not in the slots
-- yet, else the strongest one left. No gaps: with fewer than three wings there are fewer slots.
-- held: { slot, id } of the weapon in the hands during a fight. It stays there while it is owned, and the
-- other slots are filled round it: a stronger new wing takes nothing out of the hands.
function Rules.gunSlots(profile, held)
	local worn = Rules.findWing(profile, profile.equippedWing)
	if not worn then
		return {}
	end
	local slots, used, guns = {}, {}, {}
	local function put(slot, wing)
		slots[slot] = wing
		used[wing] = true
		guns[GunRules.gunOf(wing.wingType)] = true
	end
	put(1, worn)
	if held and (held.slot == 2 or held.slot == 3) then
		local wing = Rules.findWing(profile, held.id)
		if wing and not used[wing] then
			put(held.slot, wing)
		end
	end
	-- both choices first: what fills slot 2 must not repeat the gun of slot 3
	local chosen = profile.gunSlots or {}
	for slot = 2, 3 do
		local wing = Rules.findWing(profile, chosen[tostring(slot)])
		if wing and not used[wing] and not slots[slot] then
			put(slot, wing)
		end
	end
	local function strongest(newGun)
		local best, bestPower
		for _, wing in profile.wings do
			if not used[wing] and not (newGun and guns[GunRules.gunOf(wing.wingType)]) then
				local power = Rules.wingStats(wing).power
				if best == nil or power > bestPower then
					best, bestPower = wing, power
				end
			end
		end
		return best
	end
	for slot = 2, 3 do
		if not slots[slot] then
			local wing = strongest(true) or strongest(false)
			if wing then
				put(slot, wing)
			end
		end
	end
	local list = {}
	for slot = 1, 3 do
		if slots[slot] then
			table.insert(list, slots[slot])
		end
	end
	return list
end

-- Chooses the wing of slot 2 or 3; nil: the slot fills itself again. A wing shown in the other slot
-- changes places with the one chosen here. held: as in gunSlots, for what is shown during a fight.
function Rules.setGunSlot(profile, slot, wingId, held)
	if slot ~= 2 and slot ~= 3 then
		return nil, "bad_slot"
	end
	local chosen = profile.gunSlots
	local here, there = tostring(slot), tostring(5 - slot)
	if wingId == nil then
		chosen[here] = nil
		return true
	end
	if not Rules.findWing(profile, wingId) then
		return nil, "not_owned"
	end
	if wingId == profile.equippedWing then
		return nil, "equipped"
	end
	local shown = Rules.gunSlots(profile, held)[5 - slot]
	if chosen[here] ~= wingId and (chosen[there] == wingId or (shown and shown.id == wingId)) then
		local before = Rules.findWing(profile, chosen[here])
		if before then
			chosen[there] = before.id
		elseif chosen[there] == wingId then
			chosen[there] = nil -- any other choice there waits for its wing, which is worn now
		end
	end
	chosen[here] = wingId
	return true
end

-- What a guardian pays somebody who did `share` of the damage, when that was the health it has for so many `players`
-- (not a whole number: they come and go). A guardian has more health for each player, and pays more in the same
-- measure: the same damage earns the same. But only up to `guardianMost`.
-- Planets after the guardian's do not count, else the first Golem would pay more than any mining.
function Rules.guardianCoins(profile, bossId, share: number, players: number): number
	local Economy = require("./Economy") -- here, not at the top: Economy needs Rules
	local minute = Economy.rewardPerMinute(Bonus.lasting(profile), Catalog.bosses[bossId].planet)
	local part = math.min(share * (1 + C.bossExtraPlayerHealth * (players - 1)), C.guardianMost)
	return math.floor(C.guardianMinutes * minute * part)
end

-- [user id] = { share, players, eligible } for everybody who did damage. baseHealth: the guardian's for one player;
-- `players`: how many players' health they shot away all together, see guardianCoins.
function Rules.splitRewards(damageByUserId, baseHealth: number)
	local total = 0
	for _, damage in damageByUserId do
		if damage > 0 then
			total += damage
		end
	end
	local players = 1 + math.max(total / baseHealth - 1, 0) / C.bossExtraPlayerHealth
	local result = {}
	if total <= 0 then
		return result
	end
	for userId, damage in damageByUserId do
		if damage > 0 then
			result[userId] = {
				share = damage / total,
				players = players,
				-- compare in percent to avoid division rounding at the 5% edge
				eligible = damage * 100 >= total * (C.minContribution * 100),
			}
		end
	end
	return result
end

function Rules.addEnergy(profile, planetId, n)
	if not knownPlanet(planetId) then
		return
	end
	profile.energy[planetId] = (profile.energy[planetId] or 0) + cleanAmount(n)
end

function Rules.depositEnergy(profile, planetId, needed)
	if not knownPlanet(planetId) then
		return 0
	end
	local have = profile.energy[planetId] or 0
	local deposited = math.min(have, cleanAmount(needed))
	profile.energy[planetId] = have - deposited
	return deposited
end

function Rules.grantBossRewards(profile, bossId, reward, dropRoll, mutationRoll)
	local boss = Catalog.bosses[bossId]
	if not boss then
		return nil, "unknown"
	end
	local good = type(reward) == "table"
		and isFinite(reward.share)
		and reward.share >= 0
		and reward.share <= 1
		and isFinite(reward.players)
		and reward.players >= 1
		and type(reward.eligible) == "boolean"
	if not good then
		return nil, "bad_reward"
	end
	local result = { coins = Rules.earn(profile, Rules.guardianCoins(profile, bossId, reward.share, reward.players)) }
	if reward.eligible then
		for _, field in { "defeated", "defeatedSince" } do
			profile[field] = profile[field] or {}
			profile[field][bossId] = (profile[field][bossId] or 0) + 1
		end
		profile.materials[boss.material] = (profile.materials[boss.material] or 0) + 1
		result.material = boss.material
		local wingType = Rules.rollBossDrop(bossId, dropRoll)
		if wingType then
			local Storage = require("./Storage") -- here, not at the top: Storage needs Rules
			result.wing, result.waits, result.gone = Storage.win(profile, wingType, mutationRoll)
		end
	end
	return result
end

-- Laboratory, discovery and chests -----------------------------------------

function Rules.isDisplayed(profile, wingId)
	for _, id in profile.plot do
		if id == wingId then
			return true
		end
	end
	return false
end

function Rules.evolve(profile, wingId)
	local wing = Rules.findWing(profile, wingId)
	if not wing then
		return nil, "not_owned"
	end
	if Rules.isDisplayed(profile, wingId) then
		return nil, "displayed"
	end
	local evo = Catalog.evolutions[wing.wingType]
	if not evo then
		return nil, "no_evolution"
	end
	for id, n in evo.materials do
		if (profile.materials[id] or 0) < n then
			return nil, "missing_materials"
		end
	end
	for id, n in evo.minerals do
		if (profile.minerals[id] or 0) < n then
			return nil, "missing_materials"
		end
	end
	if profile.coins < evo.coins then
		return nil, "not_enough"
	end
	for id, n in evo.materials do
		profile.materials[id] -= n
	end
	for id, n in evo.minerals do
		profile.minerals[id] -= n
	end
	profile.coins -= evo.coins
	wing.wingType = evo.to
	wing.owner = nil -- no longer what its first owner gave away (tradeMark)
	return wing
end

function Rules.combine(profile, wingIds, keepId)
	if type(wingIds) ~= "table" then
		return nil, "need_three"
	end
	if wingIds[4] ~= nil then
		return nil, "need_three"
	end
	local ids = { wingIds[1], wingIds[2], wingIds[3] }
	for i = 1, 3 do
		if type(ids[i]) ~= "string" then
			return nil, "need_three"
		end
	end
	if ids[1] == ids[2] or ids[1] == ids[3] or ids[2] == ids[3] then
		return nil, "need_three"
	end
	local seen = { [ids[1]] = true, [ids[2]] = true, [ids[3]] = true }
	local wings = {}
	for i, id in ids do
		local wing = Rules.findWing(profile, id)
		if not wing then
			return nil, "not_owned"
		end
		wings[i] = wing
	end
	for _, id in ids do
		if Rules.isDisplayed(profile, id) then
			return nil, "displayed"
		end
	end
	for _, wing in wings do
		if wing.wingType ~= wings[1].wingType or (wing.stars or 0) ~= (wings[1].stars or 0) then
			return nil, "mismatch"
		end
	end
	if (wings[1].stars or 0) >= C.maxStars then
		return nil, "max_stars"
	end
	if type(keepId) ~= "string" or not seen[keepId] then
		return nil, "bad_keep"
	end

	local kept = Rules.findWing(profile, keepId)
	for i = #profile.wings, 1, -1 do
		local id = profile.wings[i].id
		if seen[id] and id ~= keepId then
			table.remove(profile.wings, i)
		end
	end
	for _, wing in wings do
		kept.traded = kept.traded or wing.traded -- like one from a trade it gives nothing when it is sold (Storage)
	end
	kept.owner = nil -- no longer what its first owner gave away (tradeMark)
	kept.stars = (kept.stars or 0) + 1
	if not Rules.findWing(profile, profile.equippedWing) then
		profile.equippedWing = keepId
	end
	for _, wing in wings do
		kept.bought = kept.bought or wing.bought -- one bought wing in it keeps it out of the Star Recycler
	end
	return kept
end

function Rules.craft(profile, planetId, mutationRoll)
	if not knownPlanet(planetId) then
		return nil, "unknown"
	end
	local planet = Catalog.planets[planetId]
	if (profile.fragments[planetId] or 0) < C.fragmentsPerCraft then
		return nil, "not_enough_fragments"
	end
	if #profile.wings >= Rules.wingLimit(profile) then
		return nil, "inventory_full"
	end
	local wing = Rules.addWing(profile, planet.ancientWing, mutationRoll)
	profile.fragments[planetId] -= C.fragmentsPerCraft
	return wing
end

function Rules.discover(profile, spotId)
	if type(spotId) ~= "string" or spotId == "" then
		return false
	end
	if profile.discovered[spotId] then
		return false
	end
	profile.discovered[spotId] = true
	return true
end

-- Alphabetical ids of the auras of one tier that a roll can give.
local function auraIdsOfTier(tier)
	local ids = {}
	for id, def in Catalog.auras do
		if def.tier == tier and def.source ~= "place" then
			table.insert(ids, id)
		end
	end
	table.sort(ids)
	return ids
end

-- auraRoll / pickRoll are optional: a first opening with auraRoll < chestAuraChance grants a random
-- rare aura (chosen by pickRoll); without room see Storage.findAura, also for heldAura. Missing or invalid rolls: no aura.
function Rules.openChest(profile, spotId, planetId, now, auraRoll, pickRoll, heldAura)
	if not knownPlanet(planetId) or type(spotId) ~= "string" or spotId == "" or not isFinite(now) then
		return nil, "unknown"
	end
	if not profile.unlocked[planetId] then
		return nil, "locked"
	end
	local Economy = require("./Economy") -- here, not at the top: Economy needs Rules
	local last = profile.chests[spotId]
	local first = last == nil
	-- A planet has three chests in its hidden spots, which fill again, and one in each of its four regions,
	-- which opens once: a round over all seven every ten minutes would pay far more than mining.
	local ofRegion = require("./Layout").regionOf(spotId) ~= nil
	if ofRegion and not first then
		return nil, "opened"
	end
	-- as if the chest's planet were the last one, like a guardian's pay
	local coins = (if ofRegion then C.regionChestMinutes else C.chestMinutes) * Economy.rewardPerMinute(profile, planetId)
	if not first then
		local left = C.chestRepeatSeconds - (now - last)
		if left > 0 then
			return nil, "cooldown", left
		end
		coins *= C.chestRepeatFraction
	end
	coins = math.floor(coins)
	profile.chests[spotId] = now
	Rules.earn(profile, coins)
	local result = { coins = coins, first = first }
	if first and validRoll(auraRoll) and validRoll(pickRoll) and auraRoll < C.chestAuraChance then
		local ids = auraIdsOfTier("rare")
		if #ids > 0 then
			local Storage = require("./Storage") -- here, not at the top: Storage needs Rules
			result.aura, result.turned = Storage.findAura(profile, ids[math.floor(pickRoll * #ids) + 1], heldAura)
		end
	end
	return result
end

-- Stage 2: meditation, auras, plots, trades and receipts ------------------

local function isWhole(n)
	return isFinite(n) and n == math.floor(n)
end

-- Coins a minute, 10 % of what mining pays.
function Rules.meditationRate(profile)
	local Economy = require("./Economy") -- here, not at the top: Economy needs Rules
	local rate = Economy.MEDITATION_SHARE * Economy.activePerMinute(profile)
	if profile.passes.meditation2x then
		rate *= 2
	end
	return rate
end

-- What meditation paid before it became a part of M: by the common mineral of the highest planet. The
-- coin packs were sold with it, so they never give less.
local function firstMeditationRate(profile)
	local best = Catalog.planets[Catalog.planetOrder[1]]
	for id, planet in Catalog.planets do
		if profile.unlocked[id] and planet.order > best.order then
			best = planet
		end
	end
	local rate = C.meditationMineralMult * Catalog.minerals[best.minerals.common].value * Rules.coinMultiplier(profile)
	return if profile.passes.meditation2x then rate * 2 else rate
end

function Rules.meditateCoins(profile)
	local coins = math.floor(Rules.meditationRate(profile))
	Rules.earn(profile, coins)
	return coins
end

function Rules.auraPointTick(profile)
	local points = if profile.passes.meditation2x then 2 else 1
	profile.auraPoints += points
	return points
end

function Rules.rollAura(tierRoll, pickRoll)
	if not validRoll(tierRoll) or not validRoll(pickRoll) then
		return nil
	end
	-- Work in percent: cumulative sums (4, 5, 5.2, 5.22) compare exactly at the edges.
	local roll = tierRoll * 100
	local cumulative = 0
	for _, entry in Catalog.auraTiers do
		cumulative += entry.chance
		if roll < cumulative then
			local ids = auraIdsOfTier(entry.tier)
			if #ids == 0 then
				return nil
			end
			return ids[math.floor(pickRoll * #ids) + 1]
		end
	end
	return nil
end

function Rules.addAura(profile, auraType)
	if type(auraType) ~= "string" or Catalog.auras[auraType] == nil then
		return nil, "unknown"
	end
	if #profile.auras >= C.auraLimit then
		return nil, "full"
	end
	local aura = { id = "a" .. profile.nextItemId, auraType = auraType }
	profile.nextItemId += 1
	table.insert(profile.auras, aura)
	return aura
end

function Rules.buyAura(profile, auraType)
	if type(auraType) ~= "string" or Catalog.auras[auraType] == nil then
		return nil, "unknown"
	end
	local price = Catalog.auras[auraType].price
	if price == nil then
		return nil, "not_for_sale"
	end
	if profile.auraPoints < price then
		return nil, "poor"
	end
	if #profile.auras >= C.auraLimit then
		return nil, "full"
	end
	local aura = Rules.addAura(profile, auraType)
	profile.auraPoints -= price
	return aura
end

function Rules.equipAura(profile, auraId)
	if auraId == nil then
		profile.equippedAura = nil
		return true
	end
	if Rules.findAura(profile, auraId) == nil then
		return nil, "not_owned"
	end
	profile.equippedAura = auraId
	return true
end

function Rules.markLeft(profile, now)
	if not isFinite(now) or now < 0 then
		return nil, "bad_time"
	end
	local Economy = require("./Economy") -- here, not at the top: Economy needs Rules
	profile.leftAt = now
	-- friends and weather do not go with you, nor do lent things
	profile.leftRate = Rules.meditationRate(Economy.withoutLoans(Bonus.lasting(profile)))
	return true
end

function Rules.offlinePay(profile, now)
	if not isFinite(now) then
		return nil
	end
	local leftAt = profile.leftAt
	if not isFinite(leftAt) or leftAt <= 0 then
		return nil
	end
	profile.leftAt = 0
	local minutes = math.floor(math.min(C.offlineCapMinutes, (now - leftAt) / 60))
	if minutes < 1 then
		return nil
	end
	local rate = if isFinite(profile.leftRate) and profile.leftRate > 0 then profile.leftRate else 0
	local coins = math.floor(C.offlineFraction * rate * minutes)
	if coins <= 0 or not isFinite(coins) or not isFinite(profile.coins + coins) then
		return nil
	end
	Rules.earn(profile, coins)
	return { coins = coins, minutes = minutes }
end

-- The first ascensions add a cube each; with the pass all are there from the start.
function Rules.plotCubes(profile)
	if profile.passes.cubes then
		return C.plotCubesPass
	end
	return C.plotCubes + math.min(profile.ascension or 0, C.plotCubesAscension)
end

local function validCube(profile, cube)
	return isWhole(cube) and cube >= 1 and cube <= Rules.plotCubes(profile)
end

function Rules.placeWing(profile, cube, wingId)
	if not validCube(profile, cube) then
		return nil, "bad_cube"
	end
	if Rules.findWing(profile, wingId) == nil then
		return nil, "not_owned"
	end
	-- a wing sits in one cube at most: moving it frees its old cube
	for key, id in profile.plot do
		if id == wingId then
			profile.plot[key] = nil
		end
	end
	profile.plot[tostring(cube)] = wingId
	return true
end

function Rules.clearCube(profile, cube)
	-- Any real cube, even one above the current cube count (a pass can lapse).
	if not (isWhole(cube) and cube >= 1 and cube <= C.plotCount) then
		return nil, "bad_cube"
	end
	profile.plot[tostring(cube)] = nil
	return true
end

function Rules.tradable(profile, kind, id)
	if (kind ~= "wing" and kind ~= "aura") or type(id) ~= "string" then
		return nil, "bad_item"
	end
	if kind == "aura" and not C.aurasTradeable then
		return nil, "auras_stay"
	end
	if kind == "wing" then
		local wing = Rules.findWing(profile, id)
		if wing == nil then
			return nil, "not_owned"
		end
		if profile.equippedWing == id then
			return nil, "equipped"
		end
		if Rules.isDisplayed(profile, id) then
			return nil, "displayed"
		end
		local def = Catalog.wings[wing.wingType]
		if wing.wingType == "nebula" or (def ~= nil and (def.rarity == "exclusive" or def.source == "map")) then
			return nil, "exclusive"
		end
		return true
	end
	local aura = Rules.findAura(profile, id)
	if aura == nil then
		return nil, "not_owned"
	end
	if profile.equippedAura == id then
		return nil, "equipped"
	end
	local def = Catalog.auras[aura.auraType]
	if def ~= nil and def.source == "place" then
		return nil, "exclusive"
	end
	return true
end

-- A well-formed offer: an array of { kind, id } of at most tradeMaxItems, no repeats.
local function offerOk(offer)
	if type(offer) ~= "table" then
		return false
	end
	local count = 0
	for _ in offer do
		count += 1
	end
	if count ~= #offer or count > C.tradeMaxItems then
		return false
	end
	local seen = {}
	for _, item in offer do
		if type(item) ~= "table" or type(item.kind) ~= "string" or type(item.id) ~= "string" then
			return false
		end
		local key = item.kind .. ":" .. item.id
		if seen[key] then
			return false
		end
		seen[key] = true
	end
	return true
end

local function countKind(offer, kind)
	local n = 0
	for _, item in offer do
		if item.kind == kind then
			n += 1
		end
	end
	return n
end

function Rules.validateTrade(profileA, profileB, offerA, offerB)
	if type(profileA) ~= "table" or type(profileB) ~= "table" or profileA == profileB then
		return nil, "bad_profile"
	end
	if not offerOk(offerA) then
		return nil, "bad_offer", "a"
	end
	if not offerOk(offerB) then
		return nil, "bad_offer", "b"
	end
	if #offerA == 0 and #offerB == 0 then
		return nil, "empty"
	end
	for _, item in offerA do
		local ok, reason = Rules.tradable(profileA, item.kind, item.id)
		if not ok then
			return nil, reason, "a"
		end
	end
	for _, item in offerB do
		local ok, reason = Rules.tradable(profileB, item.kind, item.id)
		if not ok then
			return nil, reason, "b"
		end
	end
	local sides = {
		{ "a", profileA, offerA, offerB },
		{ "b", profileB, offerB, offerA },
	}
	for _, s in sides do
		local side, profile, out, incoming = s[1], s[2], s[3], s[4]
		-- A kind is refused only when it grows and ends above its limit, so a
		-- profile already above a limit can still make trades that do not grow it.
		local wingsIn, wingsOut = countKind(incoming, "wing"), countKind(out, "wing")
		if wingsIn > wingsOut and #profile.wings - wingsOut + wingsIn > Rules.wingLimit(profile) then
			return nil, "wings_full", side
		end
		local aurasIn, aurasOut = countKind(incoming, "aura"), countKind(out, "aura")
		if aurasIn > aurasOut and #profile.auras - aurasOut + aurasIn > C.auraLimit then
			return nil, "auras_full", side
		end
	end
	return true
end

-- The offered items of `from`, as { kind, item }. Changes nothing.
local function offeredItems(from, offer)
	local wingIds, auraIds = {}, {}
	for _, item in offer do
		if item.kind == "wing" then
			wingIds[item.id] = true
		else
			auraIds[item.id] = true
		end
	end
	local taken = {}
	local function sweep(list, ids, kind)
		for i = #list, 1, -1 do
			if ids[list[i].id] then
				taken[#taken + 1] = { kind = kind, item = list[i] }
			end
		end
	end
	sweep(from.wings, wingIds, "wing")
	sweep(from.auras, auraIds, "aura")
	return taken
end

-- The mark of an item that goes from one player to another: traded, and the user id of its first owner. A traded one
-- gives nothing when it is sold (Storage) and raises no rewards (Economy.withoutLoans). When it comes back to its first
-- owner as it was, it is his own again; Rules.combine and Rules.evolve forget the owner, so a changed one stays marked.
local function tradeMark(item, giver: number?, receiver: number?): (boolean?, number?)
	local owner = if item.traded then item.owner else giver
	if owner ~= nil and owner == receiver then
		return nil, nil
	end
	return true, owner
end

-- A profile's lists after giving `out` and receiving `incoming`, built as new
-- tables; the profile itself is not touched. giver and receiver: user ids.
local function afterTrade(profile, out, incoming, giver: number?, receiver: number?)
	local leaving = {}
	for _, t in out do
		leaving[t.item] = true
	end
	local function keep(list)
		local kept = {}
		for _, item in list do
			if not leaving[item] then
				table.insert(kept, item)
			end
		end
		return kept
	end
	local after = { wings = keep(profile.wings), auras = keep(profile.auras), nextItemId = profile.nextItemId }
	for _, t in incoming do
		local traded, owner = tradeMark(t.item, giver, receiver)
		if t.kind == "wing" then
			table.insert(after.wings, {
				id = "w" .. after.nextItemId,
				wingType = t.item.wingType,
				mutation = t.item.mutation,
				stars = t.item.stars,
				traded = traded,
				owner = owner,
				bought = t.item.bought, -- also back at its first owner (Recycler)
			})
		else
			table.insert(after.auras, { id = "a" .. after.nextItemId, auraType = t.item.auraType, traded = traded, owner = owner })
		end
		after.nextItemId += 1
	end
	return after
end

-- userA and userB: whose profiles these are.
function Rules.swapTrade(profileA, profileB, offerA, offerB, userA: number?, userB: number?)
	local ok, reason, side = Rules.validateTrade(profileA, profileB, offerA, offerB)
	if not ok then
		return nil, reason, side
	end
	local fromA = offeredItems(profileA, offerA)
	local fromB = offeredItems(profileB, offerB)
	-- Build both sides before changing either: an error leaves both untouched.
	local afterA = afterTrade(profileA, fromA, fromB, userB, userA)
	local afterB = afterTrade(profileB, fromB, fromA, userA, userB)
	for profile, after in { [profileA] = afterA, [profileB] = afterB } do
		profile.wings, profile.auras, profile.nextItemId = after.wings, after.auras, after.nextItemId
	end
	return true
end

-- What each profile must know to make this trade later without the other one: { gave, got }, see Data.tradePending.
function Rules.tradeSides(profileA, profileB, offerA, offerB)
	local function side(profile, out, from, incoming)
		local gave = {}
		for _, item in out do
			table.insert(gave, { kind = item.kind, id = item.id })
		end
		local got = {}
		for _, t in offeredItems(from, incoming) do
			table.insert(got, { kind = t.kind, item = table.clone(t.item) })
		end
		return { gave = gave, got = got }
	end
	return side(profileA, offerA, profileB, offerB), side(profileB, offerB, profileA, offerA)
end

-- One side of a trade, as swapTrade would have made it. It asks no Rules.tradable: the trade counts already. user: whose profile this is, with: the other one.
function Rules.finishTrade(profile, side, user: number?, with: number?)
	local after = afterTrade(profile, offeredItems(profile, side.gave), side.got, with, user)
	profile.wings, profile.auras, profile.nextItemId = after.wings, after.auras, after.nextItemId
end

function Rules.coinPackAmount(profile, packId)
	local pack = if type(packId) == "string" then Monetization.packs[packId] else nil
	if pack == nil then
		return nil
	end
	local Economy = require("./Economy") -- here, not at the top: Economy needs Rules
	-- without the live bonuses: the amount shown must not shrink while the player decides; and without lent things
	local own = Economy.withoutLoans(Bonus.lasting(profile))
	local rate = math.max(Rules.meditationRate(own), firstMeditationRate(own))
	return math.max(pack.min, math.floor(pack.minutes * rate))
end

-- Returns the Coins paid (and as the third what Purchases.take says), or nil, reason.
function Rules.applyReceipt(profile, purchaseId, packId, now)
	if type(purchaseId) ~= "string" or purchaseId == "" or not isFinite(now) then
		return nil, "unknown"
	end
	local amount = Rules.coinPackAmount(profile, packId)
	if amount == nil then
		return nil, "unknown"
	end
	if profile.receipts[purchaseId] ~= nil then
		return nil, "duplicate"
	end
	-- at least what the store showed: the player may have ascended since
	local fixed, from = Purchases.take(profile, packId)
	amount = math.max(amount, fixed or 0)
	profile.receipts[purchaseId] = now
	Rules.refund(profile, amount)
	local count = 0
	for _ in profile.receipts do
		count += 1
	end
	while count > C.receiptsKept do
		local oldestId, oldestAt
		for id, at in profile.receipts do
			if id ~= purchaseId and (oldestAt == nil or at < oldestAt or (at == oldestAt and id < oldestId)) then
				oldestId, oldestAt = id, at
			end
		end
		profile.receipts[oldestId] = nil
		count -= 1
	end
	return amount, nil, from
end

function Rules.setPass(profile, passKey, owned)
	if type(passKey) ~= "string" or Monetization.passes[passKey] == nil or type(owned) ~= "boolean" then
		return false
	end
	if (profile.passes[passKey] == true) == owned then
		return false
	end
	profile.passes[passKey] = owned
	return true
end

function Rules.grantNebula(profile)
	if not profile.passes.nebula or profile.passes.nebulaGranted then
		return nil
	end
	-- Paid for, so it is added even when the wing limit is reached.
	local wing = { id = "w" .. profile.nextItemId, wingType = "nebula", mutation = "normal", stars = 0 }
	profile.nextItemId += 1
	table.insert(profile.wings, wing)
	profile.passes.nebulaGranted = true
	WingLimit.grow(profile)
	return wing
end

-- For the store: how many minutes of normal mining the Coins of a pack are, counted as Rules.coinPackAmount does: with
-- friends, the group or an event a player mines them faster.
function Rules.packMinutes(profile, coins: number): number
	local Economy = require("./Economy")
	return math.max(1, math.round(coins / Economy.rewardPerMinute(Bonus.lasting(profile))))
end

return Rules
