-- Which biome a place on the road is in, and what the screen says about it (BiomeName).
local Places = {}

-- The colour of a biome's name. A biome that isn't here gets white.
Places.Colors = {
	Forest = Color3.fromRGB(126, 224, 108), Lake = Color3.fromRGB(112, 205, 255), Swamp = Color3.fromRGB(196, 214, 104),
	Jungle = Color3.fromRGB(72, 222, 140), ["Coral Reef"] = Color3.fromRGB(255, 150, 130),
}
local EDGE = 12 -- studs: not on the border itself, or the name would keep changing there

-- floors: the parts of the road, each with the name of its biome. Returns nil at home, on a border and beside the biomes.
-- What isn't a biome, such as the ground at home, isn't in biomes.
function Places.at(biomes, floors, position)
	for _, floor in floors do
		if biomes[floor.Name] and math.abs(position.Z - floor.Position.Z) <= floor.Size.Z / 2 - EDGE then
			return floor.Name
		end
	end
	return nil
end

-- "Laser, Fusion and Starcore cores"
function Places.cores(chances)
	local names = {}
	for _, chance in chances do
		table.insert(names, (string.gsub(chance[1], "%a+", function(word)
			return string.upper(string.sub(word, 1, 1)) .. string.sub(word, 2)
		end)))
	end
	local last = table.remove(names)
	return (if #names > 0 then table.concat(names, ", ") .. " and " else "") .. last .. " cores"
end

return Places
