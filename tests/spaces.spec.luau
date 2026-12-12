return function(Config, Session)
	local function eq(got, want, what)
		if got ~= want then
			error(string.format("%s: expected %s, got %s", what or "value", tostring(want), tostring(got)), 2)
		end
	end
	local ROBOTS = { scrap = { "s" }, laser = { "l" } }
	local function game(saved)
		local s = Session.new(Config, ROBOTS, { 1, 2 })
		s:addPlayer("p", saved)
		return s
	end
	local function docks(n)
		local out = {}
		for i = 1, n do
			out[tostring(i)] = "s"
		end
		return out
	end

	return {
		{ "everyone starts with 5 spaces", function()
			eq(game():spacesOf("p"), 5)
		end },
		{ "spaces cost the agreed prices and stop at 12", function()
			local s = game({ money = 6312500 })
			for i, want in { 500, 2500, 10000, 50000, 250000, 1000000, 5000000 } do
				eq(s:spacePrice("p"), want, "price " .. i)
				if i < 7 then
					eq(s:buySpace("p", 1), 5 + i, "spaces")
				end
			end
			eq(s:money("p"), 4999500, "money")
			eq(s:buySpace("p", 1), nil, "not enough money")
			eq(s:spacesOf("p"), 11)
			s.players.p.money = 5000000
			eq(s:buySpace("p", 1), 12, "exactly enough money")
			eq(s:money("p"), 0, "money left")
			s.players.p.money = 1e9
			eq(s:spacePrice("p"), nil, "price at the maximum")
			eq(s:buySpace("p", 1), nil, "space 13")
			eq(s:money("p"), 1e9, "money kept")
		end },
		{ "spaces are bought only on the player's own land, with empty hands", function()
			local s = game({ money = 1e9 })
			eq(s:buySpace("p", 2), nil, "another land")
			eq(s:buySpace("nobody", 1), nil, "a stranger")
			s:grab("p", "scrap")
			eq(s:buySpace("p", 1), nil, "carrying a core")
			eq(s:spacesOf("p"), 5)
		end },
		{ "the first free space is found, or none on a full land", function()
			eq(game({ docks = { ["1"] = "s", ["3"] = "s" } }):freeSpace("p"), 2)
			eq(game({ docks = docks(5) }):freeSpace("p"), nil, "full")
			eq(game({ docks = docks(5), spaces = 6 }):freeSpace("p"), 6, "bought space")
		end },
		{ "a core needs one of the player's spaces, and is kept without one", function()
			local s = game({ docks = docks(5) })
			s:grab("p", "laser")
			for _, slot in { 6, 0, 1.5, 0 / 0, "1", {} } do
				eq(s:plug("p", 1, slot, 0), nil, "space " .. tostring(slot))
			end
			eq(s:plug("p", 1, nil, 0), nil, "no choice")
			eq(s:carrying("p"), "laser", "core")
			eq(s:plug("p", 1, 4, 0), "l", "chosen robot")
			eq(s:robotAt(1, 4), "l")
			eq(s:incomeOf("p"), 104, "income")
		end },
		{ "a bought space holds a robot that earns", function()
			local s = game({ docks = docks(5), money = 500 })
			s:buySpace("p", 1)
			s:grab("p", "laser")
			eq(s:plug("p", 1, 6, 0), "l")
			eq(s:incomeOf("p"), 105)
		end },
		{ "a team robot goes back to a bought space, and stays when the land is full", function()
			local s = game({ docks = docks(5), team = { ["1"] = "l" }, money = 500 })
			eq(s:toDock("p", 1, 1), nil, "full")
			eq(s:teamAt(1, 1), "l")
			s:buySpace("p", 1)
			eq(s:toDock("p", 1, 1), 6)
		end },
		{ "spaces are saved", function()
			local s = game({ money = 500 })
			s:buySpace("p", 1)
			eq(game(s:export("p")):spacesOf("p"), 6)
		end },
		{ "an old save keeps everything and has 5 spaces", function()
			local s = game({ money = 7, upgrades = 1, docks = docks(5), dockLevels = { ["5"] = 3 } })
			eq(s:spacesOf("p"), 5)
			eq(s:robotAt(1, 5), "s")
			eq(s:levelAt(1, 5), 3)
			eq(s:money("p"), 7)
		end },
		{ "wrong numbers of spaces are put right, without losing a robot", function()
			for _, case in { { -3, 5 }, { 99, 12 }, { "x", 5 }, { 7.9, 7 }, { 0 / 0, 5 } } do
				eq(game({ spaces = case[1] }):spacesOf("p"), case[2], tostring(case[1]))
			end
			eq(game({ spaces = 5, docks = { ["9"] = "s" } }):spacesOf("p"), 9, "robot in space 9")
		end },
	}
end
