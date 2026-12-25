-- How much of a wing's Coin bonus counts for the player who wears it or shows it on the plot. A wing that
-- was lent or traded by somebody far ahead must not skip whole planets: one from a planet its owner has
-- never reached counts as Normal and without stars, and at most as much as the best wing of the highest
-- planet they have reached. Speed, power and everything else of the wing stay. Pure rules.
local Catalog = require("./Catalog")

local WingLimit = {}

-- wing type -> the number (1 is the first) of the planet it comes from: guardians' and ancient wings, and
-- evolved ones by what the evolution needs, a shop wing by the first planet with a wing as good. Robux, map
-- and event wings and the first one have none: they always count in full.
local planetOf: { [string]: number } = {}
-- by number: the planet's id, and the best Coin bonus of its wings and those of the planets before
local planets: { { id: string, best: number } } = {}
-- a wing that grows -> by number of the planet: its speed, power and Coin bonus there
local grown: { [string]: { { speed: number, power: number, coinMult: number } } } = {}
do
	local number, byMaterial = {}, {}
	local legendary = {} -- by number: the legendary wing of the planet
	for index, id in Catalog.planetOrder do
		local planet = Catalog.planets[id]
		local boss = Catalog.bosses[planet.boss]
		number[id], byMaterial[boss.material] = index, index
		planetOf[planet.ancientWing] = index
		for _, drop in boss.drops do
			planetOf[drop.wing] = index
			legendary[index] = if drop.rarity == "legendary" then drop.wing else legendary[index]
		end
	end
	local function ofEvolution(from: string, evolution): number
		local index = planetOf[from] or 1
		for material in evolution.materials do
			index = math.max(index, byMaterial[material])
		end
		for mineral in evolution.minerals do
			index = math.max(index, number[Catalog.minerals[mineral].planet])
		end
		return index
	end
	for from, evolution in Catalog.evolutions do
		planetOf[evolution.to] = ofEvolution(from, evolution)
	end
	local best = 0
	for index, id in Catalog.planetOrder do
		for wingType, of in planetOf do
			if of == index then
				best = math.max(best, Catalog.wings[wingType].coinMult)
			end
		end
		planets[index] = { id = id, best = best }
	end
	for wingType, def in Catalog.wings do
		if def.grows then
			grown[wingType] = {}
			for index in planets do
				local like = Catalog.wings[legendary[index]]
				grown[wingType][index] = {
					speed = math.max(def.speed, like.speed), power = math.max(def.power, like.power), coinMult = math.max(def.coinMult, like.coinMult),
				}
			end
		end
		if def.source == "shop" then
			planetOf[wingType] = #planets
			for index, planet in planets do
				if def.coinMult <= planet.best then
					planetOf[wingType] = index
					break
				end
			end
		end
	end
end

-- The id of the planet a wing comes from, by the same rule; the first one for those that have none.
function WingLimit.home(wingType: string): string
	return planets[planetOf[wingType] or 1].id
end

-- The number of the highest planet the player has ever unlocked. `profile.reached` keeps it through an
-- ascension; a number above the planets of this version is one of a newer version.
function WingLimit.reached(profile): number
	local saved = profile.reached
	local reached = if type(saved) == "number" and saved >= 1 and saved < math.huge then math.floor(saved) else 1
	for index, planet in planets do
		if index > reached and profile.unlocked[planet.id] then
			reached = index
		end
	end
	return reached
end

-- The numbers a wing starts from: its own, or for one that grows those of the legendary wing of planet `grade` where
-- they are higher.
function WingLimit.base(wing)
	local def = Catalog.wings[wing.wingType]
	if not def.grows then
		return def
	end
	local grade = if type(wing.grade) == "number" and wing.grade == wing.grade then math.floor(math.clamp(wing.grade, 1, #planets)) else 1
	return grown[wing.wingType][grade]
end

-- Brings the wings that grow up to the highest planet the player has ever reached. After that number changed, after a
-- new one of them, and with each load.
function WingLimit.grow(profile)
	local reached = WingLimit.reached(profile)
	for _, wing in profile.wings do
		wing.grade = if Catalog.wings[wing.wingType].grows then reached else nil
	end
end

-- The Coin bonus that counts for this player; `full` is all that the wing has (Rules.wingStats). Use
-- Rules.wingCoins.
function WingLimit.coins(profile, wing, full: number): number
	local reached = WingLimit.reached(profile)
	if reached >= (planetOf[wing.wingType] or 1) then
		return full
	end
	return math.min(Catalog.wings[wing.wingType].coinMult, planets[reached].best)
end

-- For the windows: the id of the planet from which on this wing counts in full, nil if it does already. For
-- a wing that is only offered, `{ wingType = id }` is enough.
function WingLimit.planet(profile, wing): string?
	local Rules = require("./Rules") -- here, not at the top: Rules needs this module
	local full = Rules.wingStats(wing).coinMult
	return if WingLimit.coins(profile, wing, full) >= full then nil else planets[planetOf[wing.wingType]].id
end

-- The same in words, nil for a wing that counts in full.
function WingLimit.text(profile, wing): string?
	local id = WingLimit.planet(profile, wing)
	return if id then `Full Coins from the {Catalog.planets[id].name} on` else nil
end

return WingLimit
