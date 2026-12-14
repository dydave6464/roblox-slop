-- Sizes of eggs, and how often each holds which rarity. Runs with the real numbers.
return function(Config, Eggs)
	local function near(got, want, what)
		assert(math.abs(got - want) < 0.0001, string.format("%s: expected %.4f, got %.4f", what, want, got))
	end
	local function each(check)
		for biome, list in Config.Biomes do
			check(biome, list, Eggs.chances(Config, biome))
		end
	end
	return {
		{ "every rarity stays as common as its biome says", function()
			each(function(biome, list, chances)
				local total = 0
				for _, entry in list do total += entry[2] end
				for _, entry in list do
					local sum = 0
					for _, size in chances do
						for _, part in size do
							sum += if part[1] == entry[1] then part[2] else 0
						end
					end
					near(sum, entry[2] / total, biome .. " " .. entry[1])
				end
			end)
		end },
		{ "75 small, 20 medium and 5 large of 100 eggs, in every biome", function()
			each(function(biome, _, chances)
				for size, egg in Config.Eggs do
					local sum = 0
					for _, part in chances[size] do sum += part[2] end
					near(sum, egg.chance / 100, biome .. " " .. egg.name)
				end
			end)
		end },
		{ "a large egg never holds the biome's first rarity, a small one mostly does", function()
			each(function(biome, list, chances)
				for _, part in chances[3] do
					assert(part[1] ~= list[1][1] or part[2] < 0.0001, biome)
				end
				assert(chances[1][1][2] > 0.5, biome)
			end)
		end },
		{ "picking follows the chances", function()
			local count, n = { 0, 0, 0 }, 20000
			for i = 0, n - 1 do
				local size, rarity = Eggs.pick(Config, "Coral Reef", i / n)
				count[size] += 1
				assert(Config.Income[rarity], tostring(rarity))
			end
			for size, egg in Config.Eggs do
				assert(math.abs(count[size] / n - egg.chance / 100) < 0.001, egg.name)
			end
			local size, rarity = Eggs.pick(Config, "Forest", 0.999999999)
			assert(size and rarity, "the last bit of the chance gives an egg too")
		end },
		{ "every rarity on the road has 3 different looks, the first is the core itself", function()
			local known = { ["core-forest"] = true, ["core-lake"] = true, ["core-swamp"] = true, ["core-jungle"] = true, ["core-coral"] = true }
			each(function(_, list)
				for _, part in list do
					local rarity = part[1]
					local a, b, c = Eggs.shape(Config, rarity, 1), Eggs.shape(Config, rarity, 2), Eggs.shape(Config, rarity, 3)
					assert(a == nil and known[b] and known[c] and b ~= c, rarity)
				end
			end)
		end },
		{ "a look is picked evenly, and an unknown one is the core itself", function()
			local count = { 0, 0, 0 }
			for i = 0, 299 do
				count[Eggs.look(Config, "scrap", i / 300)] += 1
			end
			assert(count[1] == 100 and count[2] == 100 and count[3] == 100)
			assert(Eggs.look(Config, "infinity", 0.9) == 1 and Eggs.shape(Config, "infinity", 1) == nil)
			assert(Eggs.shape(Config, "scrap", nil) == nil and Eggs.shape(Config, "scrap", 9) == nil)
		end },
	}
end
