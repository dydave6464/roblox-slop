-- Rules of the regions round the heartland of a planet: who has found one and what that pays. Pure Luau; the
-- server (Regions) knows where somebody is. In a save: profile.regions[key] = true, the key of Outlands.
local Economy = require("./Economy")
local Layout = require("./Layout")
local Outlands = require("./Outlands")
local Rules = require("./Rules")

local RegionRules = {}

-- Of the player's own mining, for each region. With the chest (regionChestMinutes) 5 minutes a planet: so the
-- wide lands bring a player about 4 % sooner to the next planets at most (`lune run tools/economy.luau features 100`).
RegionRules.MINUTES = 1
local ABOVE = 90 -- studs over the ground that still count as being there
local BELOW = 30 -- studs under the heartland that do, however high the hill is: there are halls in some
local NEARLY_FULL = 0.8 -- of the backpack: from then on the compass leads to the merchant
local AT_PAD, AT_MERCHANT = 30, 16 -- studs at which the compass has done its work

-- Is somebody at a position over the ground of a planet, no higher than one who looks at it?
local function isLow(planetId: string, position): boolean
	if not Layout.onLand(planetId, position.x, position.z) then
		return false
	end
	local ground = Layout.groundHeight(planetId, position.x, position.z)
	local lowest = math.min(ground, Layout.planets[planetId].groundY) - BELOW
	return position.y <= ground + ABOVE and position.y >= lowest
end

-- The region at a position (x, y, z) somebody is really in: not one they fly over high above.
function RegionRules.at(position)
	local planetId = Layout.placeNear(position, 0)
	if not planetId or not Layout.planets[planetId] then
		return nil
	end
	local region = Layout.regionAt(planetId, position.x, position.z)
	return if region and isLow(planetId, position) then region else nil
end

-- The planet in whose wilds (Outlands.wilds) somebody at this position is, or nil.
function RegionRules.wildsAt(position): string?
	local planetId = Layout.placeNear(position, 0)
	local P = planetId and Layout.planets[planetId]
	if not planetId or not P or not P.wilds or (position.x - P.center.x) ^ 2 + (position.z - P.center.z) ^ 2 < P.heartRadius ^ 2 then
		return nil
	end
	return if not Layout.regionAt(planetId, position.x, position.z) and isLow(planetId, position) then planetId else nil
end

function RegionRules.isFound(profile, region): boolean
	return profile.regions[region.key] == true
end

-- How many regions of a planet the player has found, and how many there are. Counted from the data: the list of the map
-- asks for all planets at once, and to make the ground of all of them (Layout.prepare) takes the better part of a second.
function RegionRules.count(profile, planetId: string): (number, number)
	local regions = if Layout.planets[planetId] then Outlands.data(planetId).regions or {} else {}
	local found = 0
	for _, region in regions do
		if profile.regions[`{planetId}_{region.id}`] == true then
			found += 1
		end
	end
	return found, #regions
end

-- Where the compass leads somebody in a region or the wilds who follows nothing else: { id, pos, name, near } of the
-- merchant when the backpack is nearly full, in the wilds of the nearest region they have not found yet, or else of
-- the nearest landing pad. nil elsewhere.
function RegionRules.compass(profile, position)
	local region = RegionRules.at(position)
	local wilds = if region then nil else RegionRules.wildsAt(position)
	local planetId = if region then region.planetId else wilds
	if not planetId then
		return nil
	end
	local planet = Layout.planets[planetId]
	if Rules.backpackCount(profile) >= NEARLY_FULL * Rules.backpackCapacity(profile) then
		return { id = "merchant_" .. planetId, pos = planet.merchant.pos, name = "Merchant", near = AT_MERCHANT }
	end
	if wilds then
		local nearest, least = nil, math.huge
		for _, one in planet.regions do
			local d = (one.middle.x - position.x) ^ 2 + (one.middle.z - position.z) ^ 2
			if d < least and not RegionRules.isFound(profile, one) then
				nearest, least = one, d
			end
		end
		if nearest then
			return { id = nearest.key, pos = nearest.middle, name = "Unknown region", near = AT_PAD }
		end
	end
	local best, bestDistance = nil, math.huge
	local function look(id: string, pos)
		local d = (pos.x - position.x) ^ 2 + (pos.z - position.z) ^ 2
		if d < bestDistance then
			best, bestDistance = { id = id, pos = pos, name = "Landing pad", near = AT_PAD }, d
		end
	end
	look("pad_" .. planetId, planet.pad.pos)
	for _, one in planet.regions do
		for i, pad in one.pads do
			look(`pad_{one.key}_{i}`, pad.pos)
		end
	end
	for _, pad in if planet.wilds then planet.wilds.pads else {} do
		look("pad_" .. pad.id, pad.pos)
	end
	return best
end

-- The first time in a region: { coins, fragment = the planet's id with its last region }, or nil.
function RegionRules.discover(profile, region)
	if not profile.unlocked[region.planetId] or RegionRules.isFound(profile, region) then
		return nil
	end
	profile.regions[region.key] = true
	local coins = math.floor(RegionRules.MINUTES * Economy.rewardPerMinute(profile))
	Rules.earn(profile, coins)
	local found, all = RegionRules.count(profile, region.planetId)
	local fragment = nil
	if found == all then
		fragment = region.planetId
		profile.fragments[fragment] = (profile.fragments[fragment] or 0) + 1
	end
	return { coins = coins, fragment = fragment }
end

return RegionRules
