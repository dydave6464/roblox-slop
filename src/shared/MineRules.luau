-- What a node is for one player and how long it takes to break: the server mines by it, the client shows it.
-- Pure Luau: a node is anything with GetAttribute, Size and CFrame.
local Catalog = require("./Catalog")
local Explore = require("./Explore")
local PlanetLooks = require("./PlanetLooks")

local C = Catalog.constants

local MineRules = {}

MineRules.EASY_SECONDS = 10
MineRules.HARD_SECONDS = 45 -- a node that takes longer is too hard for the pickaxe; it can be mined all the same
MineRules.PACE = C.mineCooldown + 0.03 -- seconds from hit to hit of a held button

-- The planet and the mineral (nil for an Energy Crystal). A node with the attribute ByVisitor ("common",
-- "uncommon", "special", or true for special) holds that mineral of the player's own highest planet.
function MineRules.contents(node, profile): (string?, string?)
	local tier = node:GetAttribute("ByVisitor")
	if tier then
		local planetId = Explore.highestPlanet(profile)
		return planetId, Catalog.planets[planetId].minerals[if tier == true then "special" else tier]
	end
	return node:GetAttribute("PlanetId"), node:GetAttribute("MineralId")
end

-- Studs from a place to the nearest point of the node, so that a tall one does not reach further.
function MineRules.distance(node, position): number
	local at, half = node.CFrame:PointToObjectSpace(position), node.Size / 2
	local x, y, z = math.max(math.abs(at.X) - half.X, 0), math.max(math.abs(at.Y) - half.Y, 0), math.max(math.abs(at.Z) - half.Z, 0)
	return math.sqrt(x * x + y * y + z * z)
end

-- Health and name; nil when the node's attributes are unusable.
function MineRules.health(planetId: string?, mineralId: string?): (number?, string?)
	if mineralId then
		local mineral = Catalog.minerals[mineralId]
		if mineral then
			return mineral.health, mineral.name
		end
		return nil, nil
	end
	local planet = planetId and Catalog.planets[planetId]
	if planet then
		return planet.energyNodeHealth, "Energy Crystal"
	end
	return nil, nil
end

-- From the first hit of a held button to the last.
function MineRules.seconds(health: number, pickaxe: string): number
	return (math.ceil(health / Catalog.pickaxes[pickaxe].power) - 1) * MineRules.PACE
end

-- The pickaxe to get for a node that is too hard for this one: the next, for the shop sells them in their order only. It
-- may still be too slow for the node. Else nil.
function MineRules.betterPickaxe(health: number, pickaxe: string): string?
	if MineRules.seconds(health, pickaxe) <= MineRules.HARD_SECONDS then
		return nil
	end
	return Catalog.pickaxeOrder[Catalog.pickaxes[pickaxe].order + 1]
end

--[[ Of these nodes, for a player at `position`, within `most` studs: the nearest that breaks within EASY_SECONDS, else the
quickest that is not too hard, or nil; its mineral (nil for an Energy Crystal); and the studs to the nearest node of all, a
hard or a mined out one too (exact only when it is near). What is mined out or lies in a hidden spot is not offered. ]]
function MineRules.easiest(nodes: { any }, position, profile, most: number?): (any?, string?, number)
	local best, bestMineral, bestWait, bestAway = nil, nil, math.huge, math.huge
	local nearest = math.huge
	for _, node in nodes do
		local away = (node.CFrame.Position - position).Magnitude
		if bestWait == 0 and away >= math.max(nearest, bestAway) then
			continue -- there are hundreds, and nothing better can come of this one
		end
		local planetId, mineralId = MineRules.contents(node, profile)
		local health = MineRules.health(planetId, mineralId)
		if not health or not profile.unlocked[planetId] then
			continue
		end
		nearest = math.min(nearest, if away < 40 then MineRules.distance(node, position) else away)
		local seconds = MineRules.seconds(health, profile.pickaxe)
		local wait = if seconds <= MineRules.EASY_SECONDS then 0 else seconds
		if seconds > MineRules.HARD_SECONDS or away > (most or math.huge) or node:GetAttribute("Depleted") == true or node:GetAttribute("Hidden") == true then
			continue
		elseif wait < bestWait or (wait == bestWait and away < bestAway) then
			best, bestMineral, bestWait, bestAway = node, mineralId, wait, away
		end
	end
	return best, bestMineral, nearest
end

-- "white Quartz"
function MineRules.called(mineralId: string): string
	local look = PlanetLooks.minerals[mineralId]
	local name = Catalog.minerals[mineralId].name
	return if look and look.word then `{look.word} {name}` else name
end

return MineRules
