-- The rules of the Star Heart, the giant crystal that everybody in the Star Arena mines together: how many hits it
-- takes, when its pieces break off, who has worked enough, and what they get. Pure Luau; times are in seconds
-- on any one clock.
--
-- HITS of them break it, whatever the pickaxe, and up to one good player's pace each counts in full. What all together
-- do beyond that counts too, but less and less: with n good players it goes about n ^ POWER times as fast. For that
-- the hits go through LAYERS, one after the other, each worth less and with its own room, which fills up again by the
-- second; a hit takes the best room there is. When the time gets short every hit is worth more, so that one at full pace
-- can still do it. One more hit never makes it take longer, whoever does it and whenever: it can only push a later hit into a
-- worse layer, by as much as it did itself.
local Bonus = require("./Bonus")
local Catalog = require("./Catalog")
local Economy = require("./Economy")
local Explore = require("./Explore")
local Rules = require("./Rules")

local StarHeartRules = {}

StarHeartRules.HITS = 240
StarHeartRules.GOOD = 110 -- seconds that one good player needs for them, at one each 0.43 s and now and then a look around
StarHeartRules.IDLE = 20 -- seconds without a hit after which somebody no longer works on it
StarHeartRules.NEAR = 6 -- the same for "Together x3", which is about right now
StarHeartRules.STAGES = { 0.75, 0.5, 0.25 } -- of the crystal left when a piece breaks off
StarHeartRules.LEAST = 0.03 -- of the hits it takes: enough for the whole reward, whatever the others do
StarHeartRules.SIZE = { x = 16, y = 38, z = 16 } -- what can be hit, on the floor in the middle: as wide as it is at its foot

-- minutes: of the player's own mining (perMinute); minerals: of the special kind of their highest planet
StarHeartRules.reward = { minutes = 4, minerals = 5, energy = 3, spins = 1 }
StarHeartRules.pieceMinutes = 1
StarHeartRules.luckyFragments = 1

local PACE = StarHeartRules.HITS / StarHeartRules.GOOD -- hits a second of one good player
local POWER = 0.3
local AT_ONCE = 2 -- seconds of its hits that a layer has room for: people do not hit in step
local SPARE = 10 -- seconds before the end when one at full pace is through who began late
local SHORTEST = 10 -- seconds that they need for it at least

-- Up to 1, 2, 3, 6 and 12 good players: the room of each layer, how fast it fills (a second) and what a hit in it is worth.
local LAYERS = {}
do
	local below = 0
	for _, players in { 1, 2, 3, 6, 12 } do
		local fills = (players - below) * PACE
		table.insert(LAYERS, { room = fills * AT_ONCE, fills = fills, worth = (players ^ POWER - below ^ POWER) / (players - below) })
		below = players
	end
end

type Worker = { hits: number, last: number }
-- left: the part of it that is there; todo: the hits in full that it still takes; rooms: what each layer had free at `at`
export type Heart = {
	left: number, todo: number, rooms: { number }, at: number, endsAt: number, workers: { [any]: Worker }, stage: number, broken: boolean,
}

-- endsAt: when its time is over, on the same clock as `now`.
function StarHeartRules.new(now: number, endsAt: number): Heart
	local rooms = {}
	for i, layer in LAYERS do
		rooms[i] = layer.room
	end
	return { left = 1, todo = StarHeartRules.HITS, rooms = rooms, at = now, endsAt = endsAt, workers = {}, stage = 0, broken = false }
end

-- How many worked on it within the last `within` seconds (IDLE unless given).
function StarHeartRules.workers(heart: Heart, now: number, within: number?): number
	local n = 0
	for _, worker in heart.workers do
		n += if now - worker.last <= (within or StarHeartRules.IDLE) then 1 else 0
	end
	return n
end

function StarHeartRules.isWorking(heart: Heart, id: any, now: number): boolean
	local worker = heart.workers[id]
	return worker ~= nil and now - worker.last <= StarHeartRules.IDLE
end

-- The part that is left, 1 to 0.
function StarHeartRules.left(heart: Heart): number
	return heart.left
end

-- One hit of `id`. Answers how many pieces have broken off by it, and whether it breaks now; that is said once.
function StarHeartRules.hit(heart: Heart, id: any, now: number): (number, boolean)
	if heart.broken then
		return 0, false
	end
	local worker = heart.workers[id] or { hits = 0, last = now }
	heart.workers[id] = worker
	worker.last = now
	worker.hits += 1

	local passed, taken = math.max(now - heart.at, 0), 0
	heart.at = math.max(heart.at, now)
	for i, layer in LAYERS do
		heart.rooms[i] = math.min(heart.rooms[i] + passed * layer.fills, layer.room)
		taken += (layer.room - heart.rooms[i]) * layer.worth
	end
	-- No more to do than one can in the time there is. What the last seconds' hits have taken of the rooms goes off it too:
	-- else those would be lost here, and later ones find less room for nothing.
	heart.todo = math.min(heart.todo, PACE * math.max(heart.endsAt - now - SPARE, SHORTEST) - taken)

	local rest, does = 1, 0
	for i, layer in LAYERS do
		local part = math.min(heart.rooms[i], rest)
		heart.rooms[i] -= part
		rest -= part
		does += part * layer.worth
	end
	heart.broken = does >= heart.todo - 1e-9
	heart.left = if heart.broken then 0 else heart.left * (1 - does / heart.todo)
	heart.todo -= does

	local left, before = StarHeartRules.left(heart), heart.stage
	for i, at in StarHeartRules.STAGES do
		if left <= at then
			heart.stage = math.max(heart.stage, i)
		end
	end
	return heart.stage - before, heart.broken
end

-- Whether `id` has done enough for the reward.
function StarHeartRules.hasWorked(heart: Heart, id: any): boolean
	local worker = heart.workers[id]
	return worker ~= nil and worker.hits >= StarHeartRules.LEAST * StarHeartRules.HITS
end

---------------------------------------------------------------- what it pays
-- Coins of a minute of the player's own mining, without what a friend has lent.
function StarHeartRules.perMinute(profile): number
	return Economy.rewardPerMinute(Bonus.lasting(profile))
end

-- Gives the Coins of a piece. Answers them.
function StarHeartRules.payPiece(profile): number
	return Rules.earn(profile, math.floor(StarHeartRules.pieceMinutes * StarHeartRules.perMinute(profile)))
end

-- Gives the whole reward but the spin, which Spins gives. Minerals without room in the backpack are paid as the
-- merchant pays them without a lent wing. Answers { coins, energy, fragments?, planetId, mineralId, minerals }.
function StarHeartRules.pay(profile, lucky: boolean)
	local reward = StarHeartRules.reward
	local planetId = Explore.highestPlanet(profile)
	local mineralId = Catalog.planets[planetId].minerals.special
	local room = math.max(Rules.backpackCapacity(profile) - Rules.backpackCount(profile), 0)
	local kept = math.min(reward.minerals, room)
	local sold = (reward.minerals - kept) * Catalog.minerals[mineralId].value * Rules.coinMultiplier(Economy.withoutLoans(Bonus.lasting(profile)))
	local coins = reward.minutes * StarHeartRules.perMinute(profile) + sold
	if kept > 0 then
		profile.minerals[mineralId] = (profile.minerals[mineralId] or 0) + kept
	end
	Rules.addEnergy(profile, planetId, reward.energy)
	local fragments = if lucky then StarHeartRules.luckyFragments else nil
	if fragments then
		profile.fragments[planetId] = (profile.fragments[planetId] or 0) + fragments
	end
	return {
		coins = Rules.earn(profile, math.floor(coins)), energy = reward.energy, fragments = fragments, planetId = planetId,
		mineralId = mineralId, minerals = kept,
	}
end

return StarHeartRules
