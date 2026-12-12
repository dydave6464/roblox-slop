-- Returns a list of { name, test }. Run with: tools/studio.py test
return function(Config, Session)
	local ROBOTS = { scrap = { "a", "b", "c" }, starcore = { "z" } }
	local function new(lands)
		return Session.new(Config, ROBOTS, lands or { 1, 2 })
	end
	local function eq(got, want, what)
		if got ~= want then
			error(string.format("%s: expected %s, got %s", what or "value", tostring(want), tostring(got)), 2)
		end
	end

	return {
		{ "each player gets their own land", function()
			local s = new()
			eq(s:addPlayer("p1"), 1)
			eq(s:addPlayer("p2"), 2)
		end },
		{ "a player waits when every land is taken, then gets the next free one", function()
			local s = new({ 1 })
			s:addPlayer("p1")
			eq(s:addPlayer("p2"), nil)
			local freed, nextPlayer = s:removePlayer("p1")
			eq(freed, 1, "freed land")
			eq(nextPlayer, "p2", "next player")
			eq(s:landOf("p2"), 1, "land")
		end },
		{ "a waiting player who leaves is not given a land", function()
			local s = new({ 1 })
			s:addPlayer("p1")
			s:addPlayer("p2")
			s:removePlayer("p2")
			local _, nextPlayer = s:removePlayer("p1")
			eq(nextPlayer, nil)
			eq(s:addPlayer("p3"), 1, "land is free again")
		end },
		{ "a player can carry only one core", function()
			local s = new()
			s:addPlayer("p1")
			eq(s:grab("p1", "scrap"), true)
			eq(s:grab("p1", "starcore"), false)
			eq(s:carrying("p1"), "scrap")
		end },
		{ "a player without land cannot grab a core", function()
			local s = new({ 1 })
			s:addPlayer("p1")
			s:addPlayer("p2")
			eq(s:grab("p2", "scrap"), false)
		end },
		{ "dropping a core empties the player's hands", function()
			local s = new()
			s:addPlayer("p1")
			s:grab("p1", "scrap")
			s:drop("p1")
			eq(s:carrying("p1"), nil)
		end },
		{ "plugging in a core gives a robot of that rarity and uses up the core", function()
			local s = new()
			s:addPlayer("p1")
			s:grab("p1", "scrap")
			eq(s:plug("p1", 1, 3, 0), "a")
			eq(s:carrying("p1"), nil)
			eq(s:robotAt(1, 3), "a")
		end },
		{ "every robot of a rarity can come out of its core", function()
			local s = new()
			s:addPlayer("p1")
			for i, want in { "a", "b", "c" } do
				s:grab("p1", "scrap")
				eq(s:plug("p1", 1, 1, (i - 0.5) / 3), want)
			end
			s:grab("p1", "scrap")
			eq(s:plug("p1", 1, 1, 0.999999), "c", "highest roll")
		end },
		{ "a core cannot be plugged into another player's land", function()
			local s = new()
			s:addPlayer("p1")
			s:addPlayer("p2")
			s:grab("p1", "scrap")
			eq(s:plug("p1", 2, 1, 0), nil)
			eq(s:carrying("p1"), "scrap", "still carrying")
			eq(s:robotAt(2, 1), nil, "dock")
		end },
		{ "nothing happens at a dock with empty hands", function()
			local s = new()
			s:addPlayer("p1")
			eq(s:plug("p1", 1, 1, 0), nil)
			eq(s:robotAt(1, 1), nil)
		end },
		{ "a core in a full dock replaces the robot and its income", function()
			local s = new()
			s:addPlayer("p1")
			s:grab("p1", "scrap")
			s:plug("p1", 1, 1, 0)
			s:grab("p1", "starcore")
			eq(s:plug("p1", 1, 1, 0), "z")
			eq(s:incomeOf("p1"), 2000)
		end },
		{ "robots pay their owner every second", function()
			local s = new()
			s:addPlayer("p1")
			s:addPlayer("p2")
			s:grab("p1", "scrap")
			s:plug("p1", 1, 1, 0)
			s:grab("p1", "starcore")
			s:plug("p1", 1, 2, 0)
			s:tick()
			s:tick()
			eq(s:money("p1"), 4002)
			eq(s:money("p2"), 0)
		end },
		{ "a land is empty for the next player", function()
			local s = new({ 1 })
			s:addPlayer("p1")
			s:grab("p1", "starcore")
			s:plug("p1", 1, 1, 0)
			s:removePlayer("p1")
			s:addPlayer("p2")
			eq(s:robotAt(1, 1), nil)
			eq(s:incomeOf("p2"), 0)
		end },
		{ "everyone starts at normal speed", function()
			local s = new()
			s:addPlayer("p1")
			eq(s:speedOf("p1"), 16)
			eq(s:speedPrice("p1"), 25)
		end },
		{ "an upgrade costs its price and makes the player faster", function()
			local s = new()
			s:addPlayer("p1")
			s.players.p1.money = 30
			eq(s:buySpeed("p1"), true)
			eq(s:money("p1"), 5, "money left")
			eq(s:speedOf("p1"), 18, "speed")
			eq(s:speedPrice("p1"), 40, "next price")
		end },
		{ "an upgrade can be bought with exactly enough money", function()
			local s = new()
			s:addPlayer("p1")
			s.players.p1.money = 25
			eq(s:buySpeed("p1"), true)
			eq(s:money("p1"), 0)
		end },
		{ "an upgrade is refused without enough money", function()
			local s = new()
			s:addPlayer("p1")
			s.players.p1.money = 24
			eq(s:buySpeed("p1"), false)
			eq(s:money("p1"), 24, "money")
			eq(s:speedOf("p1"), 16, "speed")
		end },
		{ "speed stops at 46 after 15 upgrades and costs nothing more", function()
			local s = new()
			s:addPlayer("p1")
			s.players.p1.money = 1000000
			for _ = 1, 15 do
				eq(s:buySpeed("p1"), true)
			end
			local left = s:money("p1")
			eq(s:speedOf("p1"), 46, "speed")
			eq(s:speedPrice("p1"), nil, "price")
			eq(s:buySpeed("p1"), false)
			eq(s:money("p1"), left, "money")
		end },
		{ "a stranger cannot buy speed", function()
			eq(new():buySpeed("nobody"), false)
		end },
		{ "income matches the agreed table", function()
			for rarity, want in { scrap = 1, ["wind-up"] = 3, battery = 10, turbo = 30, laser = 100, fusion = 400, starcore = 2000 } do
				eq(Config.Income[rarity], want, rarity)
			end
		end },
		{ "each biome gives only its own cores", function()
			local want = { Forest = "scrap wind-up", Lake = "battery wind-up", Desert = "battery turbo", Snow = "laser turbo", Volcano = "fusion laser starcore" }
			for biome, names in want do
				local seen, list = {}, {}
				for i = 0, 999 do seen[Session.pickCore(Config, biome, i / 1000)] = true end
				for rarity in seen do table.insert(list, rarity) end
				table.sort(list)
				eq(table.concat(list, " "), names, biome)
			end
		end },
		{ "a Starcore is very rare in the Volcano", function()
			local n = 0
			for i = 0, 999 do
				if Session.pickCore(Config, "Volcano", i / 1000) == "starcore" then n += 1 end
			end
			assert(n >= 5 and n <= 30, "expected 5 to 30 in 1000, got " .. n)
		end },
	}
end
