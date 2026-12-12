return function(Config, Session, Chase, _Store, Idle)
	local function eq(got, want, what)
		if got ~= want then
			error(string.format("%s: expected %s, got %s", what or "value", tostring(want), tostring(got)), 2)
		end
	end
	local ROBOTS = { scrap = { "s" }, ["wind-up"] = { "w" }, battery = { "b" }, laser = { "l" }, starcore = { "z" } }
	-- docks: robots on docks 1, 2, ... ; team: robots in the team
	local function player(docks, team)
		local s = Session.new(Config, ROBOTS, { 1, 2 })
		local saved = { docks = {}, team = {} }
		for i, r in docks do saved.docks[tostring(i)] = r end
		for i, r in team or {} do saved.team[tostring(i)] = r end
		s:addPlayer("p", saved)
		return s
	end
	local function chase(biome, power)
		return Chase.new(Config, biome, Vector3.new(0, 1, 0), 540, power)
	end
	local RUNNER = Vector3.new(0, 4, 400)

	return {
		{ "a robot moved to the team fights instead of earning", function()
			local s = player({ "l" })
			eq(s:incomeOf("p"), 100, "income before")
			eq(s:powerOf("p"), 0, "power before")
			eq(s:toTeam("p", 1, 1), 1, "team spot")
			eq(s:robotAt(1, 1), nil, "dock")
			eq(s:teamAt(1, 1), "l", "team")
			eq(s:incomeOf("p"), 0, "income")
			eq(s:powerOf("p"), 200, "power")
		end },
		{ "a team robot can go back to the first free dock", function()
			local s = player({ "s" }, { "l" })
			eq(s:toDock("p", 1, 1), 2, "dock")
			eq(s:robotAt(1, 2), "l")
			eq(s:teamAt(1, 1), nil)
		end },
		{ "a robot stays in the team when all docks are full", function()
			local s = player({ "s", "s", "s", "s", "s" }, { "l" })
			eq(s:toDock("p", 1, 1), nil)
			eq(s:teamAt(1, 1), "l")
		end },
		{ "joining a full team swaps with its weakest robot", function()
			local s = player({ "l" }, { "b", "s", "w" })
			eq(s:toTeam("p", 1, 1), 2, "spot of the weakest")
			eq(s:teamAt(1, 2), "l", "team")
			eq(s:robotAt(1, 1), "s", "dock")
			eq(s:powerOf("p"), 30 + 200 + 12, "power")
		end },
		{ "players cannot touch robots on another land, or empty spots", function()
			local s = player({ "l" }, { "s" })
			s:addPlayer("q")
			eq(s:toTeam("q", 1, 1), nil)
			eq(s:toDock("q", 1, 1), nil)
			eq(s:toTeam("p", 1, 3), nil, "empty dock")
			eq(s:toDock("p", 1, 2), nil, "empty spot")
		end },
		{ "the team cannot change while carrying a core", function()
			local s = player({ "l" }, { "s" })
			s:grab("p", "scrap")
			eq(s:toTeam("p", 1, 1), nil)
			eq(s:toDock("p", 1, 1), nil)
		end },
		{ "the team is saved", function()
			local s = player({ "s" }, { "l", "b" })
			local saved = s:export("p")
			local later = Session.new(Config, ROBOTS, { 2 })
			later:addPlayer("p", saved)
			eq(later:teamAt(2, 1), "l")
			eq(later:powerOf("p"), 230)
		end },
		{ "old saves without a team still load", function()
			local s = Session.new(Config, ROBOTS, { 1 })
			s:addPlayer("p", { money = 5, upgrades = 1, docks = { ["1"] = "s" } })
			eq(s:powerOf("p"), 0)
			eq(s:robotAt(1, 1), "s")
		end },
		{ "the agreed teams beat their guards, and slightly weaker ones don't", function()
			local P, G = Config.Power, Config.GuardPower
			assert(2 * P.scrap >= G.Forest and P.scrap < G.Forest, "Forest")
			assert(P.battery + P["wind-up"] >= G.Lake and 3 * P["wind-up"] < G.Lake, "Lake")
			assert(P.turbo + 2 * P.battery >= G.Desert and 3 * P.battery < G.Desert, "Desert")
			assert(2 * P.laser >= G.Snow and 3 * P.turbo < G.Snow, "Snow")
			assert(3 * P.fusion >= G.Volcano and P.starcore >= G.Volcano and 3 * P.laser < G.Volcano, "Volcano")
		end },
		{ "a strong team knocks the guard out within 3 seconds", function()
			local c = chase("Forest", 10)
			c:step(Config.GuardWakeSeconds, RUNNER)
			eq(c:step(1, RUNNER), "fighting")
			eq(c:step(1.9, RUNNER), "fighting")
			eq(c:step(0.2, RUNNER), "beaten")
		end },
		{ "a weaker team holds the guard back in proportion to its power", function()
			local c = chase("Forest", 5)
			local from = c.position
			c:step(Config.GuardWakeSeconds, RUNNER)
			eq(c:step(1.4, RUNNER), "fighting")
			eq(c.position, from, "guard stands still")
			eq(c:step(0.2, RUNNER), "fighting", "last moment")
			eq(c:step(0.1, RUNNER), "chasing")
		end },
		{ "without a team the chase starts right away", function()
			local c = chase("Forest", 0)
			c:step(Config.GuardWakeSeconds, RUNNER)
			eq(c:step(0.1, RUNNER), "chasing")
		end },
		{ "nobody is caught during the fight, and home is still safe", function()
			local c = chase("Forest", 5)
			c:step(Config.GuardWakeSeconds, RUNNER)
			eq(c:step(0.1, c.position), "fighting")
			eq(c:step(0.1, Vector3.new(0, 4, 541)), "safe")
		end },
		{ "fighting robots jump at the guard without sinking", function()
			local far = 0
			for i = 0, 600 do
				local cf = Idle.offset("fight", i / 60)
				assert(cf.Y >= 0, "sank")
				far = math.min(far, cf.Z)
			end
			assert(far < -3, "never jumped forward")
		end },
		{ "every guard is at least 50% taller than the tallest robot", function()
			for biome in Config.Biomes do
				assert(Config.GuardHeights[biome] >= 20 * 1.5, biome)
			end
		end },
	}
end
