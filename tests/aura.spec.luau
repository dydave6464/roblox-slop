return function(Config, Sizes, Aura)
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
		{ "rare robots have an aura, commons have none", function()
			for _, rarity in { "scrap", "wind-up", "battery", "turbo" } do
				eq(Aura.Looks[rarity], nil, rarity)
			end
			for _, rarity in { "laser", "fusion", "starcore" } do
				assert(Aura.Looks[rarity], rarity .. " has no aura")
			end
		end },
		{ "rarer robots shine more", function()
			assert(Aura.clear("laser", 1) > Aura.clear("fusion", 1) and Aura.clear("fusion", 1) > Aura.clear("starcore", 1))
		end },
		{ "the edge always shines, gets stronger with the wave, and never covers the robot", function()
			for rarity in Aura.Looks do
				local last = 0
				for i = 25, 100, 5 do
					local clear = Aura.clear(rarity, i / 100)
					assert(clear < last, rarity .. " does not get stronger")
					assert(clear > -6, rarity .. " hides its body") -- at -20 only the colour of the aura is left
					last = clear
				end
			end
		end },
		{ "small pieces get no edge of their own", function()
			assert(Aura.covers(Vector3.new(4, 4, 4), 20))
			assert(not Aura.covers(Vector3.new(0.5, 0.5, 0.5), 20))
			assert(Aura.covers(Vector3.new(0.2, 3, 0.2), 20), "a long thin leg has one")
		end },
		{ "a wave of light runs from tail to head and lights every part once in a round", function()
			local seen = {}
			for _, along in { -0.5, 0, 0.5 } do
				local best, at = 0, 0
				for i = 0, 99 do
					local t = i / 100 * Aura.Round
					local light = Aura.light(along, 0.5, t)
					assert(light >= 0.2 and light <= 1.01, "light " .. light)
					if light > best then best, at = light, t end
				end
				assert(best > 0.95, "never bright at " .. along)
				table.insert(seen, at)
			end
			assert(seen[1] < seen[2] and seen[2] < seen[3], "wrong way")
		end },
		{ "nothing flashes: a part needs at least a third of a second to light up", function()
			for i = 0, 400 do
				local t = i / 100
				assert(math.abs(Aura.light(0.1, 0.5, t + 0.05) - Aura.light(0.1, 0.5, t)) < 0.2, "too fast")
			end
		end },
	}
end
