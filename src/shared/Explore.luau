-- Rules of the space between the planets: discovery, portals, the star map, place rewards, the
-- Nomad and the event clock. Pure Luau like Rules: rolls, times and seeds are passed in, and a
-- failing call leaves the profile as it was.
local Catalog = require("./Catalog")
local Days = require("./Days")
local Economy = require("./Economy")
local Format = require("./Format")
local Layout = require("./Layout")
local Rules = require("./Rules")
local Space = require("./Space")

local Explore = {}

-- Coin rewards, in minutes of normal mining at the player's stage (Economy).
-- The first Drift Chests of a day pay a bonus. There are enough of them in space to open one every 20
-- seconds, so the others pay less than mining does in that time.
local DRIFT_BONUS_MINUTES = 2
local DRIFT_MINUTES = 0.2
Explore.DRIFT_BONUSES = 5
local MAP_COIN_MINUTES = 30
local VAULT_MINUTES = 15
local WRECK_SECONDS = 600
local WRECK_CHANCE = 0.1
local VAULT_SECONDS = 1800
-- Studs outside a planet's edge at which it counts as reached. A planet with a price has a barrier
-- (Flight pushes back to 210 from its edge), so it counts a little further out.
local REACH_FREE = 200
local REACH_PRICED = 230

local function isFinite(n): boolean
	return type(n) == "number" and n == n and math.abs(n) ~= math.huge
end

local function validRoll(r): boolean
	return type(r) == "number" and r >= 0 and r < 1
end

local function knownPlace(id): boolean
	return type(id) == "string" and Layout.places[id] ~= nil and not Layout.places[id].soon
end

local function flatDistance(a, b): number
	return math.sqrt((a.x - b.x) ^ 2 + (a.z - b.z) ^ 2)
end

---------------------------------------------------------------- discovery and portals
function Explore.isDiscovered(profile, placeId): boolean
	if not knownPlace(placeId) then
		return false
	end
	if profile.places[placeId] or Layout.places[placeId].kind == "arena" then -- everybody knows the arena
		return true
	end
	-- saves from before this update: a found hidden spot shows that the planet was reached
	local planet = Layout.planets[placeId]
	if planet then
		for spotId in planet.spots do
			if profile.discovered[placeId .. "_" .. spotId] then
				return true
			end
		end
	end
	return false
end

-- True only the first time.
function Explore.discover(profile, placeId): boolean
	if not knownPlace(placeId) or Explore.isDiscovered(profile, placeId) then
		return false
	end
	profile.places[placeId] = true
	return true
end

-- The planet whose neighbourhood this position (x, y, z) is in, or nil.
function Explore.reachedPlanet(position): string?
	for _, id in Layout.placeOrder do
		local planet = Catalog.planets[id]
		if Layout.planets[id] and planet then
			local place = Layout.places[id]
			local c = place.center
			local distance = math.sqrt((position.x - c.x) ^ 2 + (position.y - c.y) ^ 2 + (position.z - c.z) ^ 2)
			if distance <= place.radius + (if planet.unlockCost > 0 then REACH_PRICED else REACH_FREE) then
				return id
			end
		end
	end
	return nil
end

function Explore.portalState(profile, planetId): string
	if type(planetId) ~= "string" or Layout.planets[planetId] == nil or Catalog.planets[planetId] == nil then
		return "soon"
	end
	if not profile.unlocked[planetId] then
		return "locked"
	end
	return if Explore.isDiscovered(profile, planetId) then "open" else "unknown"
end

-- +X is east and +Z is south, as on the star map.
local COMPASS = { "east", "south-east", "south", "south-west", "west", "north-west", "north", "north-east" }

-- The flight from the station: "1 min east", "3 min 30 s north-west".
function Explore.wayTo(placeId): string
	local place = Layout.places[placeId]
	local from = Layout.station.center
	local angle = math.atan2(place.center.z - from.z, place.center.x - from.x)
	local time = Format.time(place.minutes * Layout.SPACE_SCALE * 60, true)
	return time .. " " .. COMPASS[math.floor(angle / (math.pi / 4) + 0.5) % 8 + 1]
end

-- What somebody who has paid for a planet, or is about to, still has to do; nil once they were there.
function Explore.flyOnce(profile, planetId): string?
	if not knownPlace(planetId) or Explore.isDiscovered(profile, planetId) then
		return nil
	end
	return "Fly there once to open the portal: " .. Explore.wayTo(planetId) .. "."
end

-- What stands under a portal's name for one of the states of portalState. reached: false when the
-- player has not been there, so that paying alone does not open it: two lines then.
function Explore.portalSign(planetId, state, reached: boolean?): string
	if state == "open" then
		return "Fly in"
	elseif state == "unknown" then
		return "Fly there first: " .. Explore.wayTo(planetId)
	elseif state == "locked" then
		local price = Format.short(Catalog.planets[planetId].unlockCost) .. " Coins"
		return if reached == false then price .. "\nthen fly " .. Explore.wayTo(planetId) else price
	end
	return "Coming soon"
end

-- Why a portal does not let this player through; nil when it does.
function Explore.portalRefusal(profile, planetId): string?
	local state = Explore.portalState(profile, planetId)
	local place = Layout.places[planetId]
	if state == "open" then
		return nil
	elseif state == "unknown" then
		return "Fly there first: " .. place.name .. ", " .. Explore.wayTo(planetId)
	elseif state == "locked" then
		return place.name .. ": " .. Explore.portalSign(planetId, state) .. " to unlock"
	end
	return (if place then place.name .. ": coming" else "Coming") .. " soon"
end

-- For a player from before portals had to be earned: which of theirs are shut and the way there; nil
-- when none is.
function Explore.portalNews(profile): string?
	local ways = {}
	for _, id in Layout.placeOrder do
		if Explore.portalState(profile, id) == "unknown" then
			table.insert(ways, Layout.places[id].name .. ": " .. Explore.wayTo(id))
		end
	end
	if #ways == 0 then
		return nil
	end
	return "A portal now opens once you have flown to its planet yourself. Your planets are still yours. Fly there once from the station:\n"
		.. table.concat(ways, "\n")
end

function Explore.unlockFromMap(profile, planetId): (boolean, string?)
	if type(planetId) ~= "string" or Catalog.planets[planetId] == nil then
		return false, "unknown"
	end
	if not Explore.isDiscovered(profile, planetId) then
		return false, "not_discovered"
	end
	local ok, reason = Rules.unlockPlanet(profile, planetId)
	return ok == true, reason
end

---------------------------------------------------------------- star map
-- The planets, their hidden spots, then the hidden places.
function Explore.mapEntries(profile)
	local entries = {}
	local function add(id, name, kind, planetId, found)
		table.insert(entries, { id = id, name = name, kind = kind, planetId = planetId, found = found == true })
	end
	for _, id in Layout.placeOrder do
		if Layout.places[id].kind == "planet" then
			add(id, Layout.places[id].name, "planet", id, Explore.isDiscovered(profile, id))
		end
	end
	for _, spotId in Layout.spotIds do
		local planetId, spot = string.match(spotId, "^(.-)_(%a+)$")
		add(spotId, Layout.planets[planetId].spots[spot].name, "spot", planetId, profile.discovered[spotId])
	end
	for _, id in Layout.placeOrder do
		if Layout.places[id].kind == "hidden" then
			add(id, Layout.places[id].name, "hidden", nil, Explore.isDiscovered(profile, id))
		end
	end
	return entries
end

function Explore.mapCount(profile): (number, number)
	local entries = Explore.mapEntries(profile)
	local found = 0
	for _, entry in entries do
		if entry.found then
			found += 1
		end
	end
	return found, #entries
end

function Explore.highestPlanet(profile): string
	local best = Catalog.planetOrder[1]
	for id, planet in Catalog.planets do
		if profile.unlocked[id] and planet.order > Catalog.planets[best].order then
			best = id
		end
	end
	return best
end

local function minutesOfMining(profile, minutes: number): number
	local coins = math.floor(minutes * Economy.rewardPerMinute(profile))
	return if isFinite(coins) and coins > 0 then coins else 0
end

local MAP_REWARDS = {
	[4] = function(profile)
		local coins = minutesOfMining(profile, MAP_COIN_MINUTES)
		Rules.earn(profile, coins)
		return { coins = coins }
	end,
	[8] = function(profile)
		profile.trail = "stardust"
		profile.trails.stardust = true
		return { trail = "stardust" }
	end,
	[12] = function(profile)
		-- earned once, so it is added even when the wing storage is full
		local wing = { id = "w" .. profile.nextItemId, wingType = "pathfinder", mutation = "normal", stars = 0 }
		profile.nextItemId += 1
		table.insert(profile.wings, wing)
		return { wing = wing }
	end,
	[16] = function(profile)
		profile.trail = "aurora"
		profile.trails.aurora = true
		return { trail = "aurora" }
	end,
	[20] = function(profile)
		profile.trail = "spores"
		profile.trails.spores = true
		return { trail = "spores" }
	end,
	[24] = function(profile)
		profile.trail = "starfall"
		profile.trails.starfall = true
		return { trail = "starfall" }
	end,
}

function Explore.claimMapReward(profile, step): (any, string?)
	local grant = if isFinite(step) then MAP_REWARDS[step] else nil
	if not grant then
		return nil, "bad_step"
	end
	local key = tostring(step)
	if profile.mapRewards[key] then
		return nil, "claimed"
	end
	if Explore.mapCount(profile) < step then
		return nil, "not_yet"
	end
	profile.mapRewards[key] = true
	return grant(profile)
end

---------------------------------------------------------------- finds and place rewards
-- Opens a Drift Chest (that the player has not opened it yet is the server's to know). Returns the Coins
-- and, for one with the daily bonus, which one of the day it was.
function Explore.openDriftChest(profile, now: number): (number, number?)
	local drift, today = profile.drift, Days.day(now)
	if today > drift.day then -- a clock that runs back brings no new day
		drift.day, drift.count = today, 0
	end
	if drift.count >= Explore.DRIFT_BONUSES then
		return Rules.earn(profile, minutesOfMining(profile, DRIFT_MINUTES)), nil
	end
	drift.count += 1
	return Rules.earn(profile, minutesOfMining(profile, DRIFT_BONUS_MINUTES)), drift.count
end

-- The gift of the Whisper Nebula's heart; the caller has checked that the player is there. Earned
-- once, so it is added even when the aura storage is full. False when it was given before.
function Explore.claimWhisperAura(profile): boolean
	if profile.placeRewards.whisper_aura then
		return false
	end
	table.insert(profile.auras, { id = "a" .. profile.nextItemId, auraType = "whisper_aura" })
	profile.nextItemId += 1
	profile.placeRewards.whisper_aura = true
	return true
end

-- The nearest place (flat) the player has not been to; nil when all are known.
function Explore.nearestUnknown(profile, position): string?
	local best, bestDistance = nil, math.huge
	for _, id in Layout.placeOrder do
		local d = flatDistance(position, Layout.places[id].center)
		if d < bestDistance and not Explore.isDiscovered(profile, id) then
			best, bestDistance = id, d
		end
	end
	return best
end

-- True when `seconds` have passed since the timer started, or it never did. A start far ahead of
-- the clock is a broken one and does not hold.
function Explore.timerReady(profile, key, now, seconds): boolean
	if not Catalog.timerKeys[key] or not isFinite(now) then
		return false
	end
	local last = profile.timers[key]
	return last == nil or now - last >= seconds or last - now > Catalog.clockSlack
end

function Explore.startTimer(profile, key, now)
	if Catalog.timerKeys[key] and isFinite(now) and now >= 0 then
		profile.timers[key] = now
	end
end

local function addOne(tbl, key)
	tbl[key] = (tbl[key] or 0) + 1
end

-- "wait" also answers a wreck or time that makes no sense; it changes nothing.
function Explore.searchWreck(profile, wreck, now, roll): string
	if (wreck ~= 1 and wreck ~= 2 and wreck ~= 3) or not isFinite(now) or now < 0 then
		return "wait"
	end
	local key = "wreck" .. wreck
	local first = profile.timers[key] == nil
	if not Explore.timerReady(profile, key, now, WRECK_SECONDS) then
		return "wait"
	end
	Explore.startTimer(profile, key, now)
	if first or (validRoll(roll) and roll < WRECK_CHANCE) then
		addOne(profile.fragments, Explore.highestPlanet(profile))
		return "fragment"
	end
	return "nothing"
end

function Explore.openVault(profile, now): (any, string?)
	if not isFinite(now) or now < 0 or not Explore.timerReady(profile, "vault", now, VAULT_SECONDS) then
		return nil, "wait"
	end
	Explore.startTimer(profile, "vault", now)
	local coins = minutesOfMining(profile, VAULT_MINUTES)
	local planet = Catalog.planets[Explore.highestPlanet(profile)]
	local material = Catalog.bosses[planet.boss].material
	Rules.earn(profile, coins)
	addOne(profile.materials, material)
	return { coins = coins, material = material }
end

---------------------------------------------------------------- the Nomad
-- What the Nomad may carry, from Catalog: the fragments of the built planets, then the materials, then the wings.
local GOODS = {}
do
	local fragments, materials, wings = {}, {}, {}
	for _, planetId in Catalog.planetOrder do
		local planet = Catalog.planets[planetId]
		if not planet.nomad or not Layout.planets[planetId] then
			continue
		end
		local materialId = Catalog.bosses[planet.boss].material
		local function add(list, good, offer)
			good.price, good.currency = offer.price, offer.currency
			table.insert(list, good)
		end
		add(fragments, {
			id = planetId .. "_fragment",
			kind = "fragment",
			planetId = planetId,
			name = string.gsub(planet.name, " Planet$", "") .. " blueprint fragment",
		}, planet.nomad.fragment)
		add(materials, { id = materialId, kind = "material", materialId = materialId, name = Catalog.materials[materialId].name }, planet.nomad.material)
		for _, offer in planet.nomad.wings do
			add(wings, { id = offer.wingType, kind = "wing", wingType = offer.wingType, name = "Mutated " .. Catalog.wings[offer.wingType].name }, offer)
		end
	end
	for _, list in { fragments, materials, wings } do
		table.move(list, 1, #list, #GOODS + 1, GOODS)
	end
end

local function goodsById(id)
	for _, good in GOODS do
		if good.id == id then
			return good
		end
	end
	return nil
end

local function wholeSeed(seed): number
	return if isFinite(seed) then math.floor(math.abs(seed)) % 1000003 else 0
end

-- The one item of a visit.
function Explore.nomadStock(seed)
	local rand = Space.generator(wholeSeed(seed), 7001)
	return table.clone(GOODS[math.floor(rand() * #GOODS) + 1])
end

-- One of the mutations other than normal, in their usual proportions.
function Explore.sureMutation(roll): string
	local total = 100 - Catalog.mutations.normal.chance
	local at = (if validRoll(roll) then roll else 0) * total
	local sum = 0
	for _, id in Catalog.mutationOrder do
		if id ~= "normal" then
			sum += Catalog.mutations[id].chance
			if at < sum then
				return id
			end
		end
	end
	return "shiny"
end

-- Only the offer's id is read: price and goods come from the list here. Third result: the wing, if it is one.
function Explore.nomadBuy(profile, offer, visitId, mutationRoll): (boolean, string?, any)
	local good = if type(offer) == "table" then goodsById(offer.id) else nil
	if not good or type(visitId) ~= "string" or visitId == "" or #visitId > Catalog.nomadVisitIdLength then
		return false, "unknown"
	end
	-- more than the last one, or changing servers and back would allow a second purchase
	if table.find(profile.nomadVisits, visitId) then
		return false, "already"
	end
	local purse = if good.currency == "coins" then "coins" else "auraPoints"
	if not (profile[purse] >= good.price) then
		return false, "not_enough"
	end
	local wing, reason
	if good.kind == "wing" then
		wing, reason = Rules.addWing(profile, good.wingType, 0)
		if not wing then
			return false, reason
		end
		wing.mutation = Explore.sureMutation(mutationRoll)
		wing.bought = true -- the Star Recycler takes only won ones
	elseif good.kind == "material" then
		addOne(profile.materials, good.materialId)
	else
		addOne(profile.fragments, good.planetId)
	end
	profile[purse] -= good.price
	table.insert(profile.nomadVisits, visitId)
	while #profile.nomadVisits > Catalog.nomadVisitsKept do
		table.remove(profile.nomadVisits, 1)
	end
	return true, nil, wing
end

---------------------------------------------------------------- events
local METEOR_SECONDS = 180
local NOMAD_SECONDS = 300
-- One hour of the clock: meteors every 20 minutes, the Nomad every 30, set apart so that the two
-- never meet even with the jitter.
local CYCLE = 3600
local SCHEDULE = { { "meteor", 0 }, { "nomad", 240 }, { "meteor", 1200 }, { "nomad", 2040 }, { "meteor", 2400 } }
local FIRST_EVENT = 300 -- a new server is quiet for this long
local JITTER = 25

local NOMAD_NEAR = 900 -- clear of the station, whatever the scale
local NOMAD_FAR = 90 * 60 -- 1:30 from the station at 60 studs/s, times SPACE_SCALE
local LAST_CLOCK = 1e12 -- far beyond it a clock no longer counts single seconds

local function nomadPlace(rand)
	local centre = Layout.station.center
	local far = NOMAD_FAR * Layout.SPACE_SCALE
	-- almost every draw is open space; the loop only skips those inside a place
	for _ = 1, 50 do
		local angle = rand() * math.pi * 2
		local distance = NOMAD_NEAR + rand() * (far - NOMAD_NEAR)
		local pos = {
			x = centre.x + math.cos(angle) * distance,
			y = 450 + rand() * 150,
			z = centre.z + math.sin(angle) * distance,
		}
		if Space.isOpen(pos) then
			return pos
		end
	end
	return { x = centre.x + NOMAD_NEAR, y = centre.y, z = centre.z }
end

local function eventAt(cycle: number, index: number, seed: number)
	local entry = SCHEDULE[index]
	local rand = Space.generator(seed, cycle * #SCHEDULE + index)
	local startsAt = cycle * CYCLE + FIRST_EVENT + entry[2] + math.floor((rand() * 2 - 1) * JITTER)
	if entry[1] == "meteor" then
		local open = {}
		for _, id in Layout.placeOrder do
			if Layout.planets[id] then
				table.insert(open, id)
			end
		end
		local planetId = open[math.floor(rand() * #open) + 1]
		return { kind = "meteor", startsAt = startsAt, endsAt = startsAt + METEOR_SECONDS, planetId = planetId }
	end
	return { kind = "nomad", startsAt = startsAt, endsAt = startsAt + NOMAD_SECONDS, pos = nomadPlace(rand) }
end

-- The event running at `clock` seconds, or the next one. The same seed gives the same timetable.
function Explore.nextEvent(clock, seed)
	local now = if isFinite(clock) and clock > 0 and clock < LAST_CLOCK then clock else 0
	local whole = wholeSeed(seed)
	local cycle = math.max(math.floor(now / CYCLE) - 1, 0)
	while true do
		for index = 1, #SCHEDULE do
			local event = eventAt(cycle, index, whole)
			if event.endsAt > now then
				return event
			end
		end
		cycle += 1
	end
end

return Explore
