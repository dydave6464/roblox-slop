return function(Config, Sizes, Scales, Spots)
	local function eq(got, want, what)
		if got ~= want then
			error(string.format("%s: expected %s, got %s", what or "value", tostring(want), tostring(got)), 2)
		end
	end
	return {
		{ "every rarity is bigger than the one before", function()
			local list = {}
			for rarity, income in Config.Income do
				table.insert(list, { income, assert(Config.RobotLengths[rarity], rarity .. " has no size") })
			end
			table.sort(list, function(a, b) return a[1] < b[1] end)
			for i, entry in list do
				assert(entry[2][1] < entry[2][2], "wrong way round")
				assert(i == 1 or entry[2][1] > list[i - 1][2][2], "rarity " .. i .. " overlaps")
				assert(entry[2][2] <= Config.TallestRobot)
			end
		end },
		{ "the smallest and biggest robot of a rarity get its ends, the others lie between", function()
			local out = Sizes.lengths({ 30, 34 }, { a = 19, b = 21, c = 20 })
			eq(out.a, 30) eq(out.b, 34) eq(out.c, 32)
		end },
		{ "one robot, or all the same size, gets the middle", function()
			eq(Sizes.lengths({ 30, 34 }, { a = 19 }).a, 32)
			eq(Sizes.lengths({ 30, 34 }, { a = 19, b = 19 }).b, 32)
		end },
		{ "every rare robot has its scales, and they are not too many", function()
			for _, robots in Config.BiomeRobots do
				for rarity, ids in robots do
					for _, id in if Scales.Looks[rarity] then ids else {} do
						assert(Spots[id], id .. " has no scales: run robots/build/export_scales.py")
					end
				end
			end
			for id, info in Spots do
				assert(#info.spots >= 25 and #info.spots <= 110, id .. " has " .. #info.spots)
			end
		end },
		{ "rarer robots have more scales, commons have none", function()
			eq(Scales.count("scrap", 100), 0)
			assert(Scales.count("laser", 100) < Scales.count("fusion", 100))
			eq(Scales.count("starcore", 100), 100)
			eq(Scales.count("starcore", 34), 34)
		end },
		{ "a wave of light runs from tail to head and lights every scale once in a round", function()
			local seen = {}
			for _, along in { -0.5, 0, 0.5 } do
				local best, at = 0, 0
				for i = 0, 99 do
					local t = i / 100 * Scales.Round
					local light = Scales.light(along, 0.5, t)
					assert(light >= 0.2 and light <= 1.01, "light " .. light)
					if light > best then best, at = light, t end
				end
				assert(best > 0.95, "never bright at " .. along)
				table.insert(seen, at)
			end
			assert(seen[1] < seen[2] and seen[2] < seen[3], "wrong way")
		end },
		{ "nothing flashes: a scale needs at least a third of a second to light up", function()
			for i = 0, 400 do
				local t = i / 100
				assert(math.abs(Scales.light(0.1, 0.5, t + 0.05) - Scales.light(0.1, 0.5, t)) < 0.2, "too fast")
			end
		end },
	}
end
