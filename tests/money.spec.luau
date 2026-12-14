-- The real numbers of the game. The other specs test the rules with fixed numbers (FIXED in tools/studio.py).
return function(Config, Session, Short)
	local function eq(got, want, what)
		if got ~= want then
			error(string.format("%s: expected %s, got %s", what or "value", tostring(want), tostring(got)), 2)
		end
	end
	local ORDER = { "scrap", "wind-up", "battery", "turbo", "laser", "fusion", "starcore" }
	local ROBOTS = { scrap = { "s" }, laser = { "l" }, starcore = { "z" } }
	local function game(saved)
		local s = Session.new(Config, ROBOTS, { 1, 2 })
		s:addPlayer("p", saved, 1000)
		return s
	end
	local function rising(list, what)
		for i = 2, #list do
			assert(list[i] > list[i - 1], what .. " " .. i .. " is not more than the one before")
		end
	end
	return {
		{ "every rarity earns at least 10 times more than the one before", function()
			for i = 2, #ORDER do
				assert(Config.Income[ORDER[i]] >= 10 * Config.Income[ORDER[i - 1]], ORDER[i])
			end
		end },
		{ "every price is higher than the one before", function()
			rising(Config.SpacePrices, "space")
			rising(Config.SpeedPrices, "speed")
			eq(#Config.SpeedPrices, #Config.Speeds - 1)
		end },
		{ "a new player has room for 1 robot and can buy up to 12", function()
			local s = game()
			eq(s:spacesOf("p"), 1)
			eq(s:money("p"), 0)
			s.players.p.money = 1e15
			for spaces = 2, 12 do
				eq(s:buySpace("p", 1), spaces)
			end
			eq(s:spacePrice("p"), nil)
			eq(s:buySpace("p", 1), nil)
		end },
		{ "the first upgrade takes the first robot less than a minute", function()
			assert(Config.SpacePrices[1] / Config.Income.scrap <= 60)
		end },
		{ "an old save gets its money in new money, and keeps its spaces", function()
			local s = game({ money = 1000, spaces = 8, docks = { ["1"] = "l", ["2"] = "s" } })
			local old, new = 101, Config.Income.laser + Config.Income.scrap
			assert(math.abs(s:money("p") / (1000 * new / old) - 1) < 1e-9, "money " .. s:money("p"))
			eq(s:spacesOf("p"), 8)
			eq(s:spacePrice("p"), Config.SpacePrices[8])
		end },
		{ "an old save never gets less money, also without robots", function()
			eq(game({ money = 700, spaces = 5 }):money("p"), 700)
			eq(game({ money = 700, spaces = 5, docks = { ["1"] = "s" } }):money("p"), 700)
		end },
		{ "money is changed only once", function()
			local first = game({ money = 1000, docks = { ["1"] = "l" } })
			local again = game(first:export("p"))
			eq(again:money("p"), first:money("p"))
		end },
		{ "a very old save without a number of spaces has the 5 of that time", function()
			eq(game({ money = 5 }):spacesOf("p"), 5)
			eq(game({ docks = { ["2"] = "s" } }):spacesOf("p"), 5)
		end },
		{ "damaged money becomes 0", function()
			for _, bad in { 0 / 0, math.huge, "x", -5 } do
				eq(game({ money = bad, spaces = 5 }):money("p"), 0, tostring(bad))
			end
		end },
		{ "big numbers have names", function()
			for number, text in { [2.5e6] = "2.5M", [1e9] = "1B", [1.5e12] = "1.5T", [1e15] = "1Qa", [2.5e16] = "25Qa", [3e18] = "3Qi", [4e21] = "4Sx", [361.75] = "361", [1.25] = "1.25", [9.99e14] = "999T" } do
				eq(Short(number), text)
			end
		end },
	}
end
