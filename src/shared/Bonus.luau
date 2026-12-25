-- The bonuses on all Coins a player gains, as fractions (0.1 = +10 %). Saved ones belong to the
-- profile: collection book and ascension. Live ones (profile.live: friends, group, weather) hold only
-- now and here; the server sets them, and they are never saved.
local Catalog = require("./Catalog")

local Bonus = {}

local ENTRY = 0.01 -- for each wing type x mutation in the book
local COMPLETE = 0.05 -- more, for all mutations of one wing
local ASCENSION = 0.5 -- for each ascension
local LIVE_MAX = { friends = 0.3, group = 0.1, weather = 0.25 }

local function atLeastZero(n): number
	return if type(n) == "number" and n > 0 and n < math.huge then n else 0
end

function Bonus.bookKey(wingType: string, mutation: string): string
	return wingType .. ":" .. mutation
end

-- Entries in the book, and wings with all their mutations. What this version does not know is not counted.
function Bonus.bookCount(profile): (number, number)
	local entries, complete = 0, 0
	local book = profile.book
	if not book or next(book) == nil then
		return 0, 0
	end
	for wingType in Catalog.wings do
		local found = 0
		for _, mutation in Catalog.mutationOrder do
			if book[Bonus.bookKey(wingType, mutation)] == true then
				found += 1
			end
		end
		entries += found
		if found == #Catalog.mutationOrder then
			complete += 1
		end
	end
	return entries, complete
end

function Bonus.book(profile): number
	local entries, complete = Bonus.bookCount(profile)
	return ENTRY * entries + COMPLETE * complete
end

function Bonus.ascension(profile): number
	return ASCENSION * atLeastZero(profile.ascension)
end

function Bonus.saved(profile): number
	return Bonus.book(profile) + Bonus.ascension(profile)
end

function Bonus.live(profile): number
	local live = profile.live
	if type(live) ~= "table" then
		return 0
	end
	local sum = 0
	for name, most in LIVE_MAX do
		sum += math.min(atLeastZero(live[name]), most)
	end
	return sum
end

-- The profile without its live bonuses, for amounts that must not depend on who is here now. A shallow
-- copy: only to read from.
function Bonus.lasting(profile)
	local copy = table.clone(profile)
	copy.live = nil
	return copy
end

return Bonus
