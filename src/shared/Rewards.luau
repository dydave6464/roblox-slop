-- The one way to give a reward: daily ladder, quests, first flight, codes, steps of the book. All of it
-- is given or nothing: with a full wing storage nothing changes, and the claim waits for room. So mark a
-- claim as taken only after `give` has answered with what was given. Pure Luau; rolls are passed in.
--
-- A reward is a table; every field may be left out:
--   minutes     Coins, as minutes of active mining at the player's stage (Rewards.perMinute)
--   coins       Coins, a fixed amount
--   auraPoints  number
--   energy      number of Energy Crystals
--   fragments   number of blueprint fragments
--   planetId    of the energy and the fragments; without one the highest unlocked planet
--   materials   { [material id] = number }
--   wing        { wingType, mutation }; the mutation is sure (Rewards.guardianWing draws one)
--   trail       trail id
local Bonus = require("./Bonus")
local Catalog = require("./Catalog")
local Economy = require("./Economy")
local Explore = require("./Explore")
local Format = require("./Format")
local Rules = require("./Rules")

local Rewards = {}

local TRAIL_LENGTH = 40 -- what Profile keeps

-- Coins of a minute of active mining for a reward, without the bonuses of friends, group and weather: what a window
-- shows must not change while the player reads it.
function Rewards.perMinute(profile): number
	return Economy.rewardPerMinute(Bonus.lasting(profile))
end

local function amount(n): number?
	if n == nil then
		return nil
	end
	assert(type(n) == "number" and n >= 0 and n < math.huge, "bad amount in a reward")
	return if n >= 1 then math.floor(n) else nil
end

-- What this reward would be for this player now, in the shape `give` answers, except that `wing` is no
-- owned one yet. Changes nothing. Throws for a reward that is written wrongly.
function Rewards.preview(profile, reward)
	local out = {
		coins = amount((reward.minutes or 0) * Rewards.perMinute(profile) + (reward.coins or 0)),
		auraPoints = amount(reward.auraPoints),
		energy = amount(reward.energy),
		fragments = amount(reward.fragments),
		planetId = nil :: string?,
		materials = nil :: { [string]: number }?,
		wing = nil :: any,
		trail = reward.trail :: string?,
	}
	if out.energy or out.fragments then
		out.planetId = reward.planetId or Explore.highestPlanet(profile)
		assert(Catalog.planets[out.planetId], "unknown planet in a reward")
	end
	if reward.materials then
		out.materials = {}
		for id, n in reward.materials do
			assert(Catalog.materials[id], "unknown material in a reward")
			out.materials[id] = amount(n)
		end
	end
	if reward.wing then
		local wing = reward.wing
		assert(Catalog.wings[wing.wingType] and Catalog.mutations[wing.mutation], "unknown wing in a reward")
		out.wing = { wingType = wing.wingType, mutation = wing.mutation }
	end
	if out.trail ~= nil then
		assert(type(out.trail) == "string" and out.trail ~= "" and #out.trail <= TRAIL_LENGTH, "bad trail in a reward")
	end
	return out
end

-- Gives the reward. Returns what was given (the shape of `preview`, `wing` being the new one in the
-- profile), or nil, "inventory_full" with nothing changed.
function Rewards.give(profile, reward): (any, string?)
	local given = Rewards.preview(profile, reward)
	if given.wing then
		local wing, reason = Rules.addWing(profile, given.wing.wingType, 0)
		if not wing then
			return nil, reason
		end
		wing.mutation = given.wing.mutation
		given.wing = wing
	end
	-- nothing below can fail
	if given.coins then
		given.coins = Rules.earn(profile, given.coins)
	end
	profile.auraPoints += given.auraPoints or 0
	for field, n in { energy = given.energy, fragments = given.fragments } do
		profile[field][given.planetId] = (profile[field][given.planetId] or 0) + n
	end
	for id, n in given.materials or {} do
		profile.materials[id] = (profile.materials[id] or 0) + n
	end
	if given.trail then
		profile.trails[given.trail] = true
		profile.trail = given.trail -- worn at once, like the star map's
	end
	return given
end

-- The common and the rare wing of a planet's guardian, and their chances together. Without a planet, or
-- with one that this version does not have: the player's highest.
local function guardianDrops(profile, planetId: string?)
	local drops, total = {}, 0
	local planet = planetId and Catalog.planets[planetId] or Catalog.planets[Explore.highestPlanet(profile)]
	for _, drop in Catalog.bosses[planet.boss].drops do
		if drop.rarity == "common" or drop.rarity == "rare" then
			table.insert(drops, drop)
			total += drop.chance
		end
	end
	return drops, total
end

-- What guardianWing can be, for windows: "Mutated Shard Wings or Crystal Wings".
function Rewards.guardianText(profile, planetId: string?): string
	local names = {}
	for _, drop in (guardianDrops(profile, planetId)) do
		table.insert(names, Catalog.wings[drop.wing].name)
	end
	return "Mutated " .. table.concat(names, " or ")
end

-- One of them, in the proportions of the drops, always with a mutation. Both rolls in [0, 1).
function Rewards.guardianWing(profile, wingRoll: number, mutationRoll: number, planetId: string?)
	local drops, total = guardianDrops(profile, planetId)
	local at, picked = wingRoll * total, drops[1]
	for _, drop in drops do
		picked = drop
		at -= drop.chance
		if at < 0 then
			break
		end
	end
	return { wingType = picked.wing, mutation = Explore.sureMutation(mutationRoll) }
end

local function counted(n: number, one: string, many: string): string
	return Format.short(n) .. " " .. (if n == 1 then one else many)
end

function Rewards.wingName(wing): string
	local name = Catalog.wings[wing.wingType].name
	return if wing.mutation == "normal" then name else Catalog.mutations[wing.mutation].name .. " " .. name
end

-- "8K Coins, 30 Aura points", for toasts and windows; from what `preview` or `give` answered.
function Rewards.text(given): string
	local parts = {}
	if given.coins then
		table.insert(parts, Format.short(given.coins) .. " Coins")
	end
	if given.auraPoints then
		table.insert(parts, counted(given.auraPoints, "Aura point", "Aura points"))
	end
	local planet = given.planetId and string.gsub(Catalog.planets[given.planetId].name, " Planet$", "")
	if given.energy then
		table.insert(parts, counted(given.energy, "Energy Crystal", "Energy Crystals") .. ` ({planet})`)
	end
	if given.fragments then
		table.insert(parts, counted(given.fragments, `{planet} blueprint fragment`, `{planet} blueprint fragments`))
	end
	local materials = {}
	for id, n in given.materials or {} do
		table.insert(materials, Format.short(n) .. " " .. Catalog.materials[id].name)
	end
	table.sort(materials)
	table.move(materials, 1, #materials, #parts + 1, parts)
	if given.wing then
		table.insert(parts, Rewards.wingName(given.wing))
	end
	if given.trail then
		table.insert(parts, "a new wing trail")
	end
	return table.concat(parts, ", ")
end

return Rewards
