return function(Config, Session)
	local function eq(got, want, what)
		if got ~= want then
			error(string.format("%s: expected %s, got %s", what or "value", tostring(want), tostring(got)), 2)
		end
	end
	local ROBOTS = { scrap = { "s" }, laser = { "l" }, starcore = { "z" } }
	local function game(saved)
		local s = Session.new(Config, ROBOTS, { 1, 2 })
		s:addPlayer("p", saved)
		return s
	end
	local function rich(docks, team)
		return game({ money = 1e9, docks = docks, team = team })
	end

	return {
		{ "a robot starts at level 1", function()
			local s = game()
			s:grab("p", "scrap")
			s:plug("p", 1, 2, 0)
			eq(s:levelAt(1, 2), 1)
		end },
		{ "prices follow the agreed table", function()
			local s = rich({ ["1"] = "s", ["2"] = "z" })
			for _, want in { { 300, 600000 }, { 600, 1200000 }, { 1200, 2400000 }, { 2400, 4800000 } } do
				eq(s:levelPrice("p", 1, 1), want[1], "Scrap")
				eq(s:levelPrice("p", 1, 2), want[2], "Starcore")
				s:levelUp("p", 1, 1)
				s:levelUp("p", 1, 2)
			end
			eq(s:levelAt(1, 1), 5, "highest level")
			eq(s:levelPrice("p", 1, 1), nil, "price at the highest level")
			eq(s:levelUp("p", 1, 1), nil, "level 6")
		end },
		{ "a level costs its price", function()
			local s = game({ money = 350, docks = { ["1"] = "s" } })
			eq(s:levelUp("p", 1, 1), 2)
			eq(s:money("p"), 50)
		end },
		{ "a level is refused without enough money", function()
			local s = game({ money = 299, docks = { ["1"] = "s" } })
			eq(s:levelUp("p", 1, 1), nil)
			eq(s:money("p"), 299, "money")
			eq(s:levelAt(1, 1), 1, "level")
		end },
		{ "each level earns 25% more, level 5 twice as much", function()
			local s = rich({ ["1"] = "l" })
			for _, want in { 125, 150, 175, 200 } do
				s:levelUp("p", 1, 1)
				eq(s:incomeOf("p"), want, "income")
			end
		end },
		{ "a robot keeps its level and gets stronger in the team", function()
			local s = rich({ ["1"] = "l" })
			s:levelUp("p", 1, 1)
			s:toTeam("p", 1, 1)
			eq(s:teamLevelAt(1, 1), 2, "in the team")
			eq(s:powerOf("p"), 250, "power")
			s:toDock("p", 1, 1)
			eq(s:levelAt(1, 1), 2, "back on the dock")
			eq(s:teamLevelAt(1, 1), nil, "empty spot")
		end },
		{ "robots that swap places keep their own levels", function()
			local s = rich({ ["1"] = "l" }, { ["1"] = "s", ["2"] = "s", ["3"] = "s" })
			s:levelUp("p", 1, 1)
			local spot = s:toTeam("p", 1, 1)
			eq(s:teamLevelAt(1, spot), 2, "the laser robot")
			eq(s:levelAt(1, 1), 1, "the scrap robot")
		end },
		{ "a full team swaps out the weakest robot, counting levels", function()
			local s = game({ docks = { ["1"] = "z" }, team = { ["1"] = "l", ["2"] = "l", ["3"] = "l" }, teamLevels = { ["1"] = 3, ["2"] = 1, ["3"] = 2 } })
			eq(s:toTeam("p", 1, 1), 2)
		end },
		{ "a new robot on a full dock starts at level 1 again", function()
			local s = rich({ ["1"] = "s" })
			s:levelUp("p", 1, 1)
			s:grab("p", "laser")
			s:plug("p", 1, 1, 0)
			eq(s:levelAt(1, 1), 1)
		end },
		{ "nobody can level another player's robot, or an empty dock", function()
			local s = rich({ ["1"] = "s" })
			s:addPlayer("q", { money = 1e9 })
			eq(s:levelUp("q", 1, 1), nil, "a stranger")
			eq(s:levelUp("p", 1, 2), nil, "empty dock")
			eq(s:levelAt(1, 1), 1)
		end },
		{ "levels are saved", function()
			local s = rich({ ["1"] = "l", ["2"] = "l" })
			s:levelUp("p", 1, 1)
			s:levelUp("p", 1, 2)
			s:levelUp("p", 1, 2)
			s:toTeam("p", 1, 1)
			local later = game(s:export("p"))
			eq(later:teamLevelAt(1, 1), 2, "team")
			eq(later:levelAt(1, 2), 3, "dock")
		end },
		{ "old saves start at level 1, and broken levels are put right", function()
			local s = game({ docks = { ["1"] = "s", ["2"] = "s", ["3"] = "s" }, dockLevels = { ["2"] = 99, ["3"] = "x" } })
			eq(s:levelAt(1, 1), 1, "no level saved")
			eq(s:levelAt(1, 2), 5, "too high")
			eq(s:levelAt(1, 3), 1, "not a number")
		end },
	}
end
