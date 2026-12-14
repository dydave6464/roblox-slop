-- The size of an egg and the rarity inside: a bigger egg more often holds a rarer robot of its biome. Only maths.
local Eggs = {}

-- Fills the large eggs first, then the medium ones, each time from the rarest rarity down. The small ones get the rest.
-- Returns size -> { { rarity, part of all eggs } }
function Eggs.chances(config, biome)
	local list, total, left, out = config.Biomes[biome], 0, {}, {}
	for _, entry in list do
		total += entry[2]
	end
	for i, entry in list do
		left[i] = entry[2] / total
	end
	for size = #config.Eggs, 2, -1 do
		local egg = config.Eggs[size]
		local need = egg.chance / 100
		out[size] = {}
		for i = #list, 1, -1 do
			local take = math.min(need, left[i] * egg.share)
			left[i] -= take
			need -= take
			out[size][i] = { list[i][1], take }
		end
	end
	out[1] = {}
	for i, entry in list do
		out[1][i] = { entry[1], left[i] }
	end
	return out
end

-- roll: a random number from 0 up to, but not including, 1
function Eggs.pick(config, biome, roll)
	local lastSize, lastRarity
	for size, parts in Eggs.chances(config, biome) do
		for _, part in parts do
			if part[2] > 0 then
				roll -= part[2]
				lastSize, lastRarity = size, part[1]
				if roll < 0 then
					return lastSize, lastRarity
				end
			end
		end
	end
	return lastSize, lastRarity
end

-- Which look an egg gets. 1: the core of its rarity itself, higher: one of EggShapes. roll: from 0 up to, but not including, 1
function Eggs.look(config, rarity, roll)
	return 1 + math.floor(roll * (1 + #(config.EggShapes[rarity] or {})))
end

-- The name of the shape of this look, or nil for the core itself
function Eggs.shape(config, rarity, look)
	local shapes = config.EggShapes[rarity]
	return shapes and look and shapes[look - 1]
end

-- Where an egg of a nest lies: in half a circle round the guard, on the side of the road and of home
-- radius: of the guard. Returns studs towards the middle of the road, and studs towards home.
function Eggs.spot(config, radius, slot)
	local angle = math.rad(-35 + 150 * (slot - 1) / (config.CoresPerBiome - 1))
	return Vector2.new(math.cos(angle), math.sin(angle)) * (radius + 8)
end

return Eggs
