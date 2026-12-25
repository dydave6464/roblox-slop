-- The Rift Leviathan, the giant guardian everybody fights together in the Star Arena: its numbers, how its
-- health goes with the players, and what it pays. Pure Luau; the server (Leviathan) and the clients share it.
-- Its body and its poses are in LeviathanRig, its attacks in the server's LeviathanAttacks.
--
-- Everybody helps the same: a shot does LeviathanRules.POWER times its gun's damage, whatever the wing.
-- A fight is { left, dealt, joined, recent }:
--   left   the part of the guardian that is still there, 1 to 0. A shot takes from it what it is worth
--          against the players who fight right now, so it falls at the same speed for one as for twelve, and
--          nobody who comes, goes or stands idle makes it longer or shorter for the others.
--   dealt  [user id] = damage, for the reward
--   joined [user id] = when they were first in the fight; it stays, so that nobody is new twice
--   recent [user id] = { sum, { at, amount }... }: their damage of the last WINDOW seconds
local Bonus = require("./Bonus")
local Catalog = require("./Catalog")
local Economy = require("./Economy")
local Explore = require("./Explore")
local Rewards = require("./Rewards")
local Storage = require("./Storage")

local LeviathanRules = {}

LeviathanRules.ID = "rift_leviathan"
LeviathanRules.PLACE = "star_arena" -- stands where a planet's id stands for the other guardians
LeviathanRules.EVENT = "leviathan" -- its kind in Gather
LeviathanRules.NAME = "Rift Leviathan"
LeviathanRules.CAMERA_TILT = 5 -- degrees up on arrival in its arena: its head is 60 studs over the floor

-- Every gun does its power / 0.35 a second (GunRules), so this is 100 a second for everybody.
LeviathanRules.POWER = 35
LeviathanRules.HEALTH = 18e3 -- for each player who fights: three minutes of steady hits
-- Somebody counts as a fighter by their damage of the last WINDOW seconds: in full from FULL on, two thirds of
-- what steady hits do, and below that by their part of it. All together count as LEAST of a fighter at least.
-- For one player alone that is 180 s with every shot, 275 s with half of them, 285 s with a third, and 375 s with
-- a quarter: too long, for it leaves after 360. A group needs no longer than one alone who hits as often as they do.
-- Whoever is new counts in full for WINDOW seconds, so those who come and hardly shoot cost the others some time.
LeviathanRules.WINDOW = 30
LeviathanRules.FULL = 2000
LeviathanRules.LEAST = 0.5

LeviathanRules.SHARE = 0.03 -- of an equal share of the damage: enough to be paid
LeviathanRules.MINUTES = 10 -- Coins, as minutes of the player's own M
LeviathanRules.AWAY_MINUTES = 5 -- the same if it leaves undefeated
LeviathanRules.AURA_POINTS = 30
LeviathanRules.SPINS = 1
LeviathanRules.WING_CHANCE = 0.25

---------------------------------------------------------------- the fight
-- there: the user ids in the arena when it begins. They count in full until WINDOW seconds have shown who fights,
-- as does whoever comes later, from their first hit on.
function LeviathanRules.begin(there: { number }, now: number)
	local joined, recent = {}, {}
	for _, userId in there do
		joined[userId], recent[userId] = now, { sum = 0, hits = {} }
	end
	return { left = 1, dealt = {}, joined = joined, recent = recent }
end

-- How much of a fighter somebody is now, 0 to 1.
local function weight(fight, userId: number, now: number): number
	local recent = fight.recent[userId]
	if now - fight.joined[userId] <= LeviathanRules.WINDOW then
		return 1
	end
	local hits = recent.hits
	while hits[1] and now - hits[1].at > LeviathanRules.WINDOW do
		recent.sum -= table.remove(hits, 1).amount
	end
	return if #hits == 0 then 0 else math.min(1, recent.sum / LeviathanRules.FULL)
end

-- All of them together, at least LEAST; not a whole number.
function LeviathanRules.fighters(fight, now: number): number
	local count = 0
	for userId in fight.recent do
		count += weight(fight, userId, now)
	end
	return math.max(count, LeviathanRules.LEAST)
end

-- What one hit adds to the last seconds; those of the same second are one entry.
local function remember(fight, userId: number, amount: number, now: number)
	fight.joined[userId] = fight.joined[userId] or now
	local recent = fight.recent[userId]
	if not recent then
		recent = { sum = 0, hits = {} }
		fight.recent[userId] = recent
	end
	local last = recent.hits[#recent.hits]
	if last and now - last.at < 1 then
		last.amount += amount
	else
		table.insert(recent.hits, { at = now, amount = amount })
	end
	recent.sum += amount
end

-- What the bar shows: health and the most it can be, against those who fight now, and never less than against one. Whoever
-- counts as less than one takes more from it with each shot instead: for a player alone it only ever falls, also when they
-- shoot again after a rest.
function LeviathanRules.health(fight, now: number): (number, number)
	local most = LeviathanRules.HEALTH * math.max(LeviathanRules.fighters(fight, now), 1)
	return fight.left * most, most
end

-- Answers how much of the hit counted: no more than there is left.
function LeviathanRules.hit(fight, userId: number, amount: number, now: number): number
	if not (amount > 0 and amount < math.huge) or fight.left <= 0 then
		return 0
	end
	remember(fight, userId, amount, now)
	local most = LeviathanRules.HEALTH * LeviathanRules.fighters(fight, now)
	local health = fight.left * most
	local counted = math.min(amount, health)
	fight.dealt[userId] = (fight.dealt[userId] or 0) + counted
	fight.left = if counted >= health then 0 else fight.left - counted / most
	return counted
end

-- Somebody has left the game: they do not count any more. What they did stays theirs.
function LeviathanRules.gone(fight, userId: number)
	fight.recent[userId] = nil
end

---------------------------------------------------------------- the pay
-- [user id] = { share, enough }: their part of all the damage, and whether it is SHARE of an equal one.
function LeviathanRules.shares(fight): { [number]: { share: number, enough: boolean } }
	local total, players = 0, 0
	for _, damage in fight.dealt do
		total += damage
		players += 1
	end
	local shares = {}
	for userId, damage in fight.dealt do
		shares[userId] = { share = damage / total, enough = damage * players >= total * LeviathanRules.SHARE }
	end
	return shares
end

-- The player's own M for a reward that is paid at once: without wings and auras that somebody lent them.
local function perMinute(profile): number
	return Economy.rewardPerMinute(Bonus.lasting(profile))
end

-- The reward as Rewards.give wants it; spins come on top (Spins). The rolls in [0, 1): whether there is a
-- wing, which one, and its mutation.
function LeviathanRules.reward(profile, defeated: boolean, chance: number, wingRoll: number, mutationRoll: number)
	if not defeated then
		return { coins = LeviathanRules.AWAY_MINUTES * perMinute(profile) }
	end
	local reward: any = { coins = LeviathanRules.MINUTES * perMinute(profile), auraPoints = LeviathanRules.AURA_POINTS }
	if chance < LeviathanRules.WING_CHANCE then
		reward.wing = Rewards.guardianWing(profile, wingRoll, mutationRoll)
	else
		reward.materials = LeviathanRules.material(profile)
	end
	return reward
end

-- Gives it, and answers as Rewards.give does. Without room the wing waits, like that of any guardian (Storage.win):
-- `waits` and `gone` are what that answers.
function LeviathanRules.pay(profile, reward)
	local rest = table.clone(reward)
	rest.wing = nil
	local given: any = Rewards.give(profile, rest)
	if reward.wing then
		given.wing, given.waits, given.gone = Storage.win(profile, reward.wing.wingType, 0, reward.wing.mutation)
	end
	return given
end

-- One of the material of the guardian of the player's highest planet.
function LeviathanRules.material(profile): { [string]: number }
	return { [Catalog.bosses[Catalog.planets[Explore.highestPlanet(profile)].boss].material] = 1 }
end

return LeviathanRules
