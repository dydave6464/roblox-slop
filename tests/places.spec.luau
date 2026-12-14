return function(Config, Places)
	local floors = {
		{ Name = "Base", Position = Vector3.new(0, 0, 350), Size = Vector3.new(480, 1, 700) },
		{ Name = "Forest", Position = Vector3.new(0, 0, -150), Size = Vector3.new(80, 1, 300) },
		{ Name = "Lake", Position = Vector3.new(0, 0, -450), Size = Vector3.new(80, 1, 300) },
	}
	return {
		{ "the screen knows which biome a player is in", function()
			assert(Places.at(Config.Biomes, floors, Vector3.new(0, 5, -150)) == "Forest")
			assert(Places.at(Config.Biomes, floors, Vector3.new(30, 60, -400)) == "Lake", "also while jumping")
			assert(Places.at(Config.Biomes, floors, Vector3.new(0, 5, 300)) == nil, "home is not a biome")
			assert(Places.at(Config.Biomes, floors, Vector3.new(0, 5, -9000)) == nil)
		end },
		{ "on the border between two biomes the name doesn't keep changing", function()
			for z = -305, -295 do
				assert(Places.at(Config.Biomes, floors, Vector3.new(0, 5, z)) == nil)
			end
		end },
		{ "every biome says which cores it has, without percentages", function()
			assert(Places.cores(Config.Biomes.Forest) == "Scrap and Wind-Up cores", Places.cores(Config.Biomes.Forest))
			assert(Places.cores({ { "laser", 1 }, { "fusion", 1 }, { "starcore", 1 } }) == "Laser, Fusion and Starcore cores")
			assert(Places.cores({ { "scrap", 1 } }) == "Scrap cores")
			for biome, chances in Config.Biomes do
				assert(Places.Colors[biome], biome .. " has no colour")
				assert(not string.find(Places.cores(chances), "%d"))
			end
		end },
	}
end
