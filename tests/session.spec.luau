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
			eq(s:grab("p1", "a"), true)
			eq(s:grab("p1", "z"), false)
			eq(s:carrying("p1"), "a")
		end },
		{ "a player without land cannot grab a core", function()
			local s = new({ 1 })
			s:addPlayer("p1")
			s:addPlayer("p2")
			eq(s:grab("p2", "a"), false)
		end },
		{ "dropping a core empties the player's hands", function()
			local s = new()
			s:addPlayer("p1")
			s:grab("p1", "a")
			s:drop("p1")
			eq(s:carrying("p1"), nil)
		end },
		{ "plugging in a core gives a robot of that rarity and uses up the core", function()
			local s = new()
			s:addPlayer("p1")
			s:grab("p1", "a")
			eq(s:plug("p1", 1, 3), "a")
			eq(s:carrying("p1"), nil)
			eq(s:robotAt(1, 3), "a")
		end },
		{ "every robot of a rarity can come out of its core", function()
			local s = new()
			s:addPlayer("p1")
			for i, want in { "a", "b", "c" } do
				eq(s:chooseRobot("scrap", nil, (i - 0.5) / 3), want)
			end
			eq(s:chooseRobot("scrap", nil, 0.999999), "c", "highest roll")
		end },
		{ "the player gets exactly the robot that stood beside the core", function()
			local s = Session.new(Config, { scrap = { "a", "b", "c" } }, { 1 })
			s:addPlayer("p")
			eq(s:chooseRobot("scrap", nil, 0.5), "b")
			eq(s:grab("p", "b"), true)
			eq(s:carrying("p"), "b")
			eq(s:plug("p", 1, 1), "b")
			eq(s:robotAt(1, 1), "b")
			eq(s:carrying("p"), nil)
		end },
		{ "a biome gives only its own robots", function()
			local s = Session.new(Config, { scrap = { "rollalog", "bootsy" }, laser = { "raybit" } }, { 1 })
			for i = 0, 9 do
				eq(s:chooseRobot("scrap", nil, i / 10, 1, "Forest"), "rollalog")
			end
			eq(s:chooseRobot("laser", nil, 0, 1, "Forest"), "raybit", "a rarity without a robot of its own here")
		end },
		{ "every biome has 5 robots, no robot lives in two, and none of its rarities is empty", function()
			local seen = {}
			for biome, rarities in Config.Biomes do
				local count = 0
				for _, entry in rarities do
					local here = Config.BiomeRobots[biome][entry[1]]
					assert(here and #here > 0, biome .. " has no " .. entry[1])
					for _, id in here do
						assert(not seen[id], id .. " is in two biomes")
						seen[id] = true
						count += 1
					end
				end
				eq(count, 5, biome)
			end
		end },
		{ "nobody can grab a robot that doesn't exist", function()
			local s = Session.new(Config, { scrap = { "a" } }, { 1 })
			s:addPlayer("p")
			eq(s:grab("p", "nonsense"), false)
		end },
		{ "a core cannot be plugged into another player's land", function()
			local s = new()
			s:addPlayer("p1")
			s:addPlayer("p2")
			s:grab("p1", "a")
			eq(s:plug("p1", 2, 1), nil)
			eq(s:carrying("p1"), "a", "still carrying")
			eq(s:robotAt(2, 1), nil, "dock")
		end },
		{ "nothing happens at a dock with empty hands", function()
			local s = new()
			s:addPlayer("p1")
			eq(s:plug("p1", 1, 1), nil)
			eq(s:robotAt(1, 1), nil)
		end },
		{ "a core in a full dock replaces the robot and its income", function()
			local s = new()
			s:addPlayer("p1")
			s:grab("p1", "a")
			s:plug("p1", 1, 1)
			s:grab("p1", "z")
			eq(s:plug("p1", 1, 1), "z")
			eq(s:incomeOf("p1"), 2000)
		end },
		{ "robots pay their owner every second", function()
			local s = new()
			s:addPlayer("p1")
			s:addPlayer("p2")
			s:grab("p1", "a")
			s:plug("p1", 1, 1)
			s:grab("p1", "z")
			s:plug("p1", 1, 2)
			s:tick()
			s:tick()
			eq(s:money("p1"), 4002)
			eq(s:money("p2"), 0)
		end },
		{ "a land is empty for the next player", function()
			local s = new({ 1 })
			s:addPlayer("p1")
			s:grab("p1", "z")
			s:plug("p1", 1, 1)
			s:removePlayer("p1")
			s:addPlayer("p2")
			eq(s:robotAt(1, 1), nil)
			eq(s:incomeOf("p2"), 0)
		end },
		{ "everyone starts at normal speed", function()
			local s = new()
			s:addPlayer("p1")
			eq(s:speedOf("p1"), 30)
			eq(s:speedPrice("p1"), 25)
		end },
		{ "an upgrade costs its price and makes the player faster", function()
			local s = new()
			s:addPlayer("p1")
			s.players.p1.money = 30
			eq(s:buySpeed("p1"), true)
			eq(s:money("p1"), 5, "money left")
			eq(s:speedOf("p1"), 33, "speed")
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
			eq(s:speedOf("p1"), 30, "speed")
		end },
		{ "speed stops at 210 after 30 upgrades and costs nothing more", function()
			local s = new()
			s:addPlayer("p1")
			s.players.p1.money = 1e12
			for _ = 1, 30 do
				eq(s:buySpeed("p1"), true)
			end
			local left = s:money("p1")
			eq(s:speedOf("p1"), 210, "speed")
			eq(s:speedPrice("p1"), nil, "price")
			eq(s:buySpeed("p1"), false)
			eq(s:money("p1"), left, "money")
		end },
		{ "every upgrade adds at least as much speed as the one before, and costs more", function()
			eq(#Config.Speeds, #Config.SpeedPrices + 1, "one speed per price, and the start")
			for i = 3, #Config.Speeds do
				assert(Config.Speeds[i] - Config.Speeds[i - 1] >= Config.Speeds[i - 1] - Config.Speeds[i - 2], "upgrade " .. i - 1)
				assert(Config.SpeedPrices[i - 1] > Config.SpeedPrices[i - 2], "price " .. i - 1)
			end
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
			local want = { Forest = "scrap wind-up", Lake = "battery wind-up", Swamp = "battery turbo", Jungle = "laser turbo", ["Coral Reef"] = "fusion laser starcore" }
			for biome, names in want do
				local seen, list = {}, {}
				for i = 0, 999 do seen[Session.pickCore(Config, biome, i / 1000)] = true end
				for rarity in seen do table.insert(list, rarity) end
				table.sort(list)
				eq(table.concat(list, " "), names, biome)
			end
		end },
		{ "a Starcore is very rare in the Coral Reef", function()
			local n = 0
			for i = 0, 9999 do
				if Session.pickCore(Config, "Coral Reef", i / 10000) == "starcore" then n += 1 end
			end
			assert(n >= 60 and n <= 100, "expected 60 to 100 in 10,000, got " .. n)
		end },
		{ "a bigger egg is a little heavier, and its weight goes when it is gone", function()
			local s = Session.new(Config, { scrap = { "rollalog" } }, { 1 })
			s:addPlayer("p", nil, 0)
			local full = s:speedOf("p")
			assert(s:carrySpeedOf("p") == full)
			for size, egg in Config.Eggs do
				assert(s:grab("p", "rollalog", nil, size))
				assert(s:carryingSize("p") == size)
				assert(math.abs(s:carrySpeedOf("p") - full * egg.weight) < 0.001, egg.name)
				assert(s:speedOf("p") == full, "the shop shows the real speed")
				s:drop("p")
				assert(s:carrySpeedOf("p") == full)
			end
			s:grab("p", "rollalog") -- an event core has no size
			assert(math.abs(s:carrySpeedOf("p") - full * Config.Eggs[2].weight) < 0.001)
			s:plug("p", s:landOf("p"), 1)
			assert(s:carrySpeedOf("p") == full)
		end },
		{ "a size that doesn't exist can't be grabbed", function()
			local s = Session.new(Config, { scrap = { "rollalog" } }, { 1 })
			s:addPlayer("p", nil, 0)
			assert(not s:grab("p", "rollalog", nil, 9))
		end },
	}
end
