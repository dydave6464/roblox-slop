-- The most useful next thing for a player who is past First Flight, for the goal line: what the Coins are there for, what
-- the wings are there for, a first aura, else what to save for: the nearest thing that helps on the way to the next planet
-- or to the ascension, or that itself. Pure Luau.
local Ascension = require("./Ascension")
local Catalog = require("./Catalog")
local Economy = require("./Economy")
local Explore = require("./Explore")
local Format = require("./Format")
local Layout = require("./Layout")
local Rules = require("./Rules")

local NextGoal = {}

-- text: one short line; longest: with progress in it, the widest that the text gets on the way. It is the same as long
-- as the goal is, so the line need not be drawn anew for each Coin. planet: the one to fly to, for the arrow.
export type Next = { text: string, longest: string?, planet: string? }

local WIDEST = "88.8Qa" -- of Format.short
local SMALL = 0.05 -- of the price of the next planet: nobody waits much longer for it because of that

local auraPrice = math.huge -- of the cheapest
for _, aura in Catalog.auras do
	auraPrice = math.min(auraPrice, aura.price or math.huge)
end

local function progress(name: string, coins: number, price: number): Next
	local of = ` of {Format.short(price)} Coins`
	return { text = name .. ": " .. Format.short(coins) .. of, longest = name .. ": " .. WIDEST .. of }
end

-- The first planet that is not unlocked yet; nil: none is left.
local function nextPlanet(profile): string?
	for _, id in Catalog.planetOrder do
		if Layout.planets[id] and not profile.unlocked[id] then
			return id
		end
	end
	return nil
end

-- kind: "pickaxe", "backpack", "blast" or "wing"; id: of the pickaxe or the wings; name: as in "Star Forge: 1T of 5T Coins";
-- buy: what to do when the Coins are there
export type Purchase = { kind: string, id: string?, name: string, price: number, buy: string }

-- What the shops have for this player on the way to `target` Coins: what makes that way shorter, its own price counted, and
-- the next pickaxe, backpack and blast while they are SMALL beside it. Only prices and how many times as many Coins something brings
-- decide, not how many that is a minute: the line must not change because a friend comes or the weather does.
local function purchases(profile, target: number): { Purchase }
	local list: { Purchase } = {}
	local coins, now = profile.coins, Economy.activePerMinute(profile)
	local function offer(one: Purchase, later: number)
		-- both ways from here, in Coins as they come now
		local without = math.max(target - coins, 0)
		local through = math.max(one.price - coins, 0) + math.max(target - math.max(coins - one.price, 0), 0) * now / later
		if (one.kind ~= "wing" and one.price <= SMALL * target) or through < without then
			table.insert(list, one)
		end
	end
	local function with(field: string, value: any): number
		local after = table.clone(profile)
		after[field] = value
		return Economy.activePerMinute(after)
	end

	local pickaxeId = Catalog.pickaxeOrder[Catalog.pickaxes[profile.pickaxe].order + 1]
	if pickaxeId then
		local pickaxe = Catalog.pickaxes[pickaxeId]
		offer({ kind = "pickaxe", id = pickaxeId, name = pickaxe.name, price = pickaxe.price, buy = `Buy the {pickaxe.name} in the Pickaxe Shop` }, with("pickaxe", pickaxeId))
	end
	local upgrades = profile.upgrades
	local backpack, blast = Catalog.backpack.levels[upgrades.backpack + 1], Catalog.blast.levels[upgrades.blast + 1]
	if backpack then
		local later = with("upgrades", { backpack = upgrades.backpack + 1, blast = upgrades.blast })
		offer({ kind = "backpack", name = "Bigger backpack", price = backpack.price, buy = "Buy a bigger backpack in the Upgrade Shop" }, later)
	end
	if blast then
		offer({ kind = "blast", name = "Stronger Wing Blast", price = blast.price, buy = "Buy a stronger Wing Blast in the Upgrade Shop" }, now)
	end
	if #profile.wings < Rules.wingLimit(profile) then
		local best = 0 -- of all they have: a better one than the worn is to be put on, not bought
		for _, wing in profile.wings do
			best = math.max(best, Rules.wingCoins(profile, wing))
		end
		for id, wing in Catalog.wings do
			local worth = if wing.source == "shop" then Rules.wingCoins(profile, { wingType = id, mutation = "normal", stars = 0 }) else 0
			if best > 0 and worth > best then
				offer({ kind = "wing", id = id, name = wing.name, price = wing.price, buy = `Buy the {wing.name} in the Wing Shop` }, now * worth / best)
			end
		end
	end
	return list
end

-- What to buy now, or else what to save for before the next planet or the ascension: always the cheapest, so that what was
-- saved for is also what is bought, and more Coins never lead back to something that was named before. nil: nothing.
function NextGoal.purchase(profile): Purchase?
	local nextId = nextPlanet(profile)
	local cheapest = nil :: Purchase?
	for _, one in purchases(profile, if nextId then Catalog.planets[nextId].unlockCost else Ascension.price(profile.ascension)) do
		if not cheapest or one.price < cheapest.price then
			cheapest = one
		end
	end
	return cheapest
end

local function has(own: { [string]: number }, needs: { [string]: number }): boolean
	for id, n in needs do
		if (own[id] or 0) < n then
			return false
		end
	end
	return true
end

-- What a new wing has to beat to be of use: the worn one, or the weakest on the plot where that is less. In Coins.
local function toBeat(profile): number
	local least = math.huge
	for _, wing in profile.wings do
		if wing.id == profile.equippedWing or Rules.isDisplayed(profile, wing.id) then
			least = math.min(least, Rules.wingCoins(profile, wing))
		end
	end
	return if least < math.huge then least else 0
end

-- What the Wing Lab can do now with wings that are the player's own and not on the plot: what makes the best wing, and
-- nothing that makes one of no use.
local function atLab(profile): string?
	local text, most = nil, toBeat(profile)
	local function offer(new, what: string)
		local worth = Rules.wingCoins(profile, new)
		if worth > most then
			text, most = what .. " in the Wing Lab", worth
		end
	end
	local groups = {} -- wing type and stars -> how many, and the best of them, which would be kept
	for _, wing in profile.wings do
		if wing.traded or Rules.isDisplayed(profile, wing.id) then
			continue
		end
		local name, stars = Catalog.wings[wing.wingType].name, wing.stars or 0
		local evolution = Catalog.evolutions[wing.wingType]
		if evolution and has(profile.materials, evolution.materials) and has(profile.minerals, evolution.minerals) and profile.coins >= evolution.coins then
			offer({ wingType = evolution.to, mutation = wing.mutation, stars = stars }, `Evolve your {name}`)
		end
		local key = wing.wingType .. stars
		local group = groups[key] or { count = 0, best = wing }
		groups[key] = group
		group.count += 1
		if Rules.wingCoins(profile, wing) > Rules.wingCoins(profile, group.best) then
			group.best = wing
		end
		if group.count >= 3 and stars < Catalog.constants.maxStars then
			offer({ wingType = wing.wingType, mutation = group.best.mutation, stars = stars + 1, grade = wing.grade }, `Combine 3 {name}`)
		end
	end
	return text
end

-- A planet that is paid, or could be now, and that the player has yet to fly to: its portal is shut, and the Star Map does
-- not sell it. Of the paid ones only the last, and only above all whose portals are open: nobody is sent back.
local function flight(profile, nextId: string?): Next?
	local to = if nextId and profile.coins >= Catalog.planets[nextId].unlockCost and not Explore.isDiscovered(profile, nextId) then nextId else nil
	local paid = nil
	for _, id in Catalog.planetOrder do
		local state = Explore.portalState(profile, id)
		if state == "unknown" then
			paid = id
		elseif state == "open" then
			paid = nil
		end
	end
	to = paid or to
	return if to then { text = `Fly to the {Catalog.planets[to].name}: {Explore.wayTo(to)}`, planet = to } else nil
end

function NextGoal.next(profile): Next?
	local nextId = nextPlanet(profile)
	local planet = if nextId then Catalog.planets[nextId] else nil
	local ascension = if planet then nil else Ascension.needs(profile)
	if ascension and ascension.ready then
		return { text = "You can ascend: go to the Ascension Gate" }
	end
	local fly = flight(profile, nextId)
	if fly then
		return fly
	elseif planet and profile.coins >= planet.unlockCost then
		return { text = `Unlock the {planet.name} on the Star Map` }
	end
	local saving = NextGoal.purchase(profile)
	local text = if saving and profile.coins >= saving.price then saving.buy else atLab(profile)
	if not text and #profile.auras == 0 then
		text = if profile.auraPoints >= auraPrice then "Buy your first aura in the Aura Shop" else "Meditate in the Aura Zone for your first aura"
	end
	if text then
		return { text = text }
	elseif saving then
		return progress(saving.name, profile.coins, saving.price)
	elseif planet then
		return progress(planet.name, profile.coins, planet.unlockCost)
	end
	for _, need in (ascension :: any).list do
		if not need.done then
			return if need.need then progress("Ascension", need.have, need.need) else { text = need.text .. " to ascend" }
		end
	end
	return nil
end

return NextGoal
