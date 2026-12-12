return function(Config, Session, _Chase, _Store, _Motion, _CoreEffects, _Roam, _EventClock, Traits, _Titan, Admin)
	local function eq(got, want, what)
		if got ~= want then
			error(string.format("%s: expected %s, got %s", what or "value", tostring(want), tostring(got)), 2)
		end
	end
	local ROBOTS = { scrap = { "s" }, laser = { "l" }, starcore = { "z" } }
	local TOP_LEVEL = #Config.LevelSeconds + 1
	local MOST = Config.StartSpaces + #Config.SpacePrices
	local function game(saved)
		local s = Session.new(Config, ROBOTS, { 1, 2 }, Traits)
		s:addPlayer("p", saved)
		return s, Admin.new(Config, s)
	end

	return {
		{ "speed can be set to the start, the top and between", function()
			local s, a = game({ upgrades = 12 })
			assert(a:run("p", "speed", Config.StartSpeed))
			eq(s:speedOf("p"), Config.StartSpeed)
			a:run("p", "speed", 26)
			eq(s:speedOf("p"), 26)
			a:run("p", "speed", 9999)
			eq(s:speedPrice("p"), nil, "top speed")
			a:run("p", "speed", -5)
			eq(s:speedOf("p"), Config.StartSpeed, "never below the start")
		end },
		{ "money can be added and taken, but never goes below 0", function()
			local s, a = game({ money = 10 })
			a:run("p", "money", 1000)
			eq(s:money("p"), 1010)
			a:run("p", "money", -5000)
			eq(s:money("p"), 0)
		end },
		{ "a summoned robot goes to a free space, at the chosen level", function()
			local s, a = game()
			assert(a:run("p", "robot", "l", 3))
			eq(s:robotAt(1, 1), "l")
			eq(s:levelAt(1, 1), 3)
			a:run("p", "robot", "s", 99)
			eq(s:levelAt(1, 2), TOP_LEVEL, "highest level")
		end },
		{ "a full land gets more spaces, and at the maximum says no", function()
			local s, a = game()
			for _ = 1, MOST do
				assert(a:run("p", "robot", "s", 1))
			end
			eq(s:spacesOf("p"), MOST)
			eq(a:run("p", "robot", "l", 1), nil)
			eq(s:robotAt(1, MOST), "s", "nothing was replaced")
		end },
		{ "a robot can be summoned into the team, where it takes the place of the weakest", function()
			local s, a = game()
			for _, id in { "l", "s", "l" } do
				assert(a:run("p", "team", id, 1))
			end
			a:run("p", "team", "z", 1)
			eq(s:teamAt(1, 2), "z")
			eq(s:powerOf("p"), 2 * Config.Power.laser + Config.Power.starcore)
		end },
		{ "all robots can be set to one level, and all can be removed", function()
			local s, a = game({ docks = { ["1"] = "s", ["3"] = "l" }, team = { ["1"] = "z" } })
			a:run("p", "levels", 2)
			eq(s:levelAt(1, 3), 2)
			eq(s:teamLevelAt(1, 1), 2)
			a:run("p", "clear")
			eq(s:robotAt(1, 1), nil)
			eq(s:teamAt(1, 1), nil)
			eq(s:incomeOf("p") + s:powerOf("p"), 0)
		end },
		{ "spaces can be set, but never hide a robot", function()
			local s, a = game({ docks = { ["7"] = "s" }, spaces = 9 })
			a:run("p", "spaces", 5)
			eq(s:spacesOf("p"), 7)
			a:run("p", "spaces", 99)
			eq(s:spacesOf("p"), MOST)
		end },
		{ "starting over is the same as being a new player", function()
			local s, a = game({ money = 500, upgrades = 4, spaces = 8, docks = { ["1"] = "l" }, team = { ["1"] = "z" } })
			a:run("p", "new")
			local fresh = Session.new(Config, ROBOTS, { 1 }, Traits)
			fresh:addPlayer("q")
			local function text(t)
				local keys = {}
				for k, v in t do
					table.insert(keys, k .. "=" .. (if type(v) == "table" then "{" .. text(v) .. "}" else tostring(v)))
				end
				table.sort(keys)
				return table.concat(keys, ",")
			end
			eq(text(s:export("p")), text(fresh:export("q")))
		end },
		{ "what was changed is saved", function()
			local s, a = game()
			a:run("p", "robot", "l", 2)
			a:run("p", "speed", 20)
			local later = Session.new(Config, ROBOTS, { 1 }, Traits)
			later:addPlayer("p", s:export("p"))
			eq(later:levelAt(1, 1), 2)
			eq(later:speedOf("p"), 20)
		end },
		{ "nonsense changes nothing", function()
			local s, a = game({ money = 7 })
			for _, bad in { { "robot", "unknown", 1 }, { "robot" }, { "robot", "l", "x" }, { "speed", "fast" }, { "money", 0 / 0 }, { "money", math.huge }, { "spaces", {} }, { "levels" }, { "fly" }, {} } do
				eq(a:run("p", bad[1], bad[2], bad[3]), nil, tostring(bad[1]) .. " " .. tostring(bad[2]))
			end
			eq(a:run("nobody", "money", 5), nil)
			eq(s:money("p"), 7)
			eq(s:robotAt(1, 1), nil)
		end },
	}
end
