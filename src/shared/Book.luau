-- The collection book: one page per wing family, one entry per wing type and mutation. What an entry
-- is worth stands in Bonus; here is what can be found, where, and the gifts for 5 to 100 entries.
-- Entries come from Progress ("wing"), so a traded wing never counts.
local Bonus = require("./Bonus")
local Catalog = require("./Catalog")
local Families = require("./Families")
local Format = require("./Format")
local Rewards = require("./Rewards")

local Book = {}

-- Rewards of Rewards.give; the fragments are those of the highest unlocked planet.
Book.steps = {
	{ entries = 5, reward = { auraPoints = 50 } },
	{ entries = 10, reward = { fragments = 2 } },
	{ entries = 20, reward = { auraPoints = 100, trail = "skyglow" } },
	{ entries = 40, reward = { auraPoints = 250, fragments = 5 } },
	{ entries = 70, reward = { auraPoints = 1000, fragments = 5 } },
	{ entries = 100, reward = { auraPoints = 2000, trail = "prism" } },
}

local ONLY_NORMAL = { start = true, map = true, robux = true, wheel = true } -- sources that never give a mutation

-- The mutations in which a wing type can be found, in their usual order.
function Book.mutations(wingType: string): { string }
	return if ONLY_NORMAL[Catalog.wings[wingType].source] then { "normal" } else Catalog.mutationOrder
end

function Book.has(profile, wingType: string, mutation: string): boolean
	return profile.book[Bonus.bookKey(wingType, mutation)] == true
end

-- True if this is a new entry.
function Book.add(profile, wingType, mutation): boolean
	if type(wingType) ~= "string" or not Catalog.wings[wingType] or not Catalog.mutations[mutation] then
		return false
	end
	if Book.has(profile, wingType, mutation) then
		return false
	end
	profile.book[Bonus.bookKey(wingType, mutation)] = true
	return true
end

-- All mutations of the wing are found, which gives the extra bonus.
function Book.isComplete(profile, wingType: string): boolean
	for _, mutation in Catalog.mutationOrder do
		if not Book.has(profile, wingType, mutation) then
			return false
		end
	end
	return true
end

local function planetName(planetId: string): string
	return Catalog.planets[planetId].name
end

-- "Where to find it", for a dark shape in the book.
function Book.where(wingType: string): string
	local wing = Catalog.wings[wingType]
	if wing.source == "start" then
		return "Every player starts with them"
	elseif wing.source == "shop" then
		return `Wing Shop, {Format.short(wing.price)} Coins`
	elseif wing.source == "evolve" then
		return `Evolve {Catalog.wings[wing.evolvedFrom].name} in the Wing Lab`
	elseif wing.source == "map" then
		return "Star map: find 12 places"
	elseif wing.source == "robux" then
		return "Robux Store"
	elseif wing.source == "wheel" then
		return "Star Recycler: a prize of the wheel"
	elseif wing.source == "craft" then
		for planetId, planet in Catalog.planets do
			if planet.ancientWing == wingType then
				return `Wing Lab, {Catalog.constants.fragmentsPerCraft} blueprint fragments of the {planetName(planetId)}`
			end
		end
	elseif wing.source == "boss" then
		for _, boss in Catalog.bosses do
			for _, drop in boss.drops do
				if drop.wing == wingType then
					return `{boss.name}, {planetName(boss.planet)}`
				end
			end
		end
	end
	return "Not found yet"
end

-- The pages with at least one wing of this version, in order: { id, name, found, total, wings },
-- each wing { wingType, name, rarity, where, complete, entries = { { mutation, found } } }.
function Book.pages(profile)
	local pages = {}
	local groups = {}
	for _, family in Families.order do
		table.insert(groups, { id = family, name = Families.list[family].name, wings = Families.list[family].wings })
	end
	table.insert(groups, Families.special)
	for _, group in groups do
		local page = { id = group.id, name = group.name, found = 0, total = 0, wings = {} }
		for _, wingType in group.wings do
			local def = Catalog.wings[wingType]
			if not def then
				continue -- of a planet that is not built yet
			end
			local entries = {}
			for _, mutation in Book.mutations(wingType) do
				local found = Book.has(profile, wingType, mutation)
				page.found += if found then 1 else 0
				page.total += 1
				table.insert(entries, { mutation = mutation, found = found })
			end
			table.insert(page.wings, {
				wingType = wingType,
				name = def.name,
				rarity = def.rarity,
				where = Book.where(wingType),
				complete = Book.isComplete(profile, wingType),
				entries = entries,
			})
		end
		if #page.wings > 0 then
			table.insert(pages, page)
		end
	end
	return pages
end

-- How many entries there are to find in this version.
function Book.total(): number
	local total = 0
	for wingType in Catalog.wings do
		total += #Book.mutations(wingType)
	end
	return total
end

local function stepOf(entries)
	for _, step in Book.steps do
		if step.entries == entries then
			return step
		end
	end
	return nil
end

-- "locked", "ready" or "claimed"; nil for a number that is no step.
function Book.stepState(profile, entries): string?
	if not stepOf(entries) then
		return nil
	elseif profile.bookSteps[tostring(entries)] then
		return "claimed"
	end
	return if Bonus.bookCount(profile) >= entries then "ready" else "locked"
end

-- Gives the gift of a step, once. A trail is worn at once only if none is worn. Returns what was given (see Rewards.give), or nil, reason.
function Book.claim(profile, entries): (any, string?)
	local state = Book.stepState(profile, entries)
	if state ~= "ready" then
		return nil, if state == nil then "unknown" elseif state == "claimed" then "claimed" else "locked"
	end
	local worn = profile.trail
	local given, reason = Rewards.give(profile, (stepOf(entries) :: any).reward)
	if not given then
		return nil, reason
	end
	profile.trail = worn or profile.trail
	profile.bookSteps[tostring(entries)] = true
	return given
end

return Book
