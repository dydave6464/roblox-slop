-- Spins for the Star Recycler that events give (Rift Leviathan, Star Heart). They lie in profile.spins until they
-- are used, on top of the machine's own spins out of wings (Recycler). Pure Luau, needs no other module.
local Spins = {}

Spins.MOST = 20 -- so many are kept

-- How many a saved or broken value is.
function Spins.clean(n): number
	return if type(n) == "number" and n == n then math.clamp(math.floor(n), 0, Spins.MOST) else 0
end

function Spins.count(profile): number
	return Spins.clean(profile.spins)
end

-- Gives up to `count` spins. Returns how many found room: 0 when Spins.MOST wait already. `source` is who gives
-- them, by name ("leviathan", "star_heart"). Whether somebody may have them is up to the giver (Arena.paid), and so
-- is Data.changed.
function Spins.give(profile, count: number, source: string): number
	assert(type(source) == "string" and source ~= "", "spins need a source")
	local before = Spins.count(profile)
	profile.spins = Spins.clean(before + Spins.clean(count))
	return profile.spins - before
end

-- Takes one. False when there is none.
function Spins.take(profile): boolean
	local before = Spins.count(profile)
	if before < 1 then
		return false
	end
	profile.spins = before - 1
	return true
end

return Spins
