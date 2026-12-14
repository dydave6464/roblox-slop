-- How long every robot is in the game. Only maths.
local Sizes = {}

-- range: the shortest and longest of a rarity, in studs. own: robot id -> the longest side it was made with.
-- Returns robot id -> its longest side in the game. The order inside a rarity stays the same.
function Sizes.lengths(range, own)
	local low, high = math.huge, 0
	for _, length in own do
		low, high = math.min(low, length), math.max(high, length)
	end
	local out = {}
	for id, length in own do
		local part = if high - low > 0.01 then (length - low) / (high - low) else 0.5
		out[id] = range[1] + (range[2] - range[1]) * part
	end
	return out
end

return Sizes
