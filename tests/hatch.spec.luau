return function(Config, Session, _Guard, _Store, _Motion, _CoreEffects, Roam, _EventClock, Traits, Admin, _Events, _TraitLooks, Hatch)
	local function eq(got, want, what)
		if got ~= want then
			error(string.format("%s: expected %s, got %s", what or "value", tostring(want), tostring(got)), 2)
		end
	end
	local ROBOTS = { scrap = { "s" }, laser = { "l" }, starcore = { "z" } }
	local function game(saved, now)
		local s = Session.new(Config, ROBOTS, { 1, 2 }, Traits)
		s:addPlayer("p", saved, now or 1000)
		return s
	end
	local function place(s, robot, slot, at, trait)
		assert(s:grab("p", robot, trait))
		return s:plug("p", 1, slot, { at = at, x = 10, z = -20, biome = "Lake" })
	end

	return {
		{ "every rarity has a hatch time, and rarer takes longer", function()
			local list = {}
			for rarity, income in Config.Income do
				table.insert(list, { income, assert(Config.HatchSeconds[rarity], rarity .. " has no hatch time") })
			end
			table.sort(list, function(a, b) return a[1] < b[1] end)
			for i = 2, #list do
				assert(list[i][2] > list[i - 1][2], "hatch time " .. i)
			end
		end },
		{ "a hatching core earns nothing and can't be levelled, until its moment", function()
			local s = game({ money = 1e6 })
			eq(place(s, "l", 1, 1300), "l")
			eq(s:incomeOf("p"), 0, "income while hatching")
			eq(s:levelPrice("p", 1, 1), nil, "level price while hatching")
			eq(s:levelUp("p", 1, 1), nil, "level while hatching")
			eq(s:hatchingAt(1, 1).at, 1300)
			eq(#s:hatchDue(1299), 0, "a second too early")
			local due = s:hatchDue(1300)
			eq(#due, 1, "hatched")
			eq(due[1].player, "p") eq(due[1].land, 1) eq(due[1].slot, 1) eq(due[1].robot, "l") eq(due[1].hatch.x, 10)
			eq(due[1].ready, true, "a laser waits to be opened")
			eq(#s:hatchDue(1301), 0, "only once")
			eq(s:incomeOf("p"), 100, "earns from the moment it is ready")
			eq(s:levelPrice("p", 1, 1), nil, "no levels before it is open")
			eq(s:openCore("p", 2, 1), nil, "another land")
			eq(s:openCore("p", 1, 1).x, 10)
			eq(s:openCore("p", 1, 1), nil, "open already")
			eq(s:hatchingAt(1, 1), nil, "after opening")
			eq(s:levelUp("p", 1, 1), 2)
		end },
		{ "cores hatch next to each other and each takes a space", function()
			local s = game()
			place(s, "l", 1, 1300)
			place(s, "s", 2, 1005)
			eq(s:freeSpace("p"), 3)
			eq(#s:hatchDue(1005), 1)
			eq(s:incomeOf("p"), 1)
			eq(#s:hatchDue(5000), 1)
			eq(s:incomeOf("p"), 101, "a robot and a ready core")
		end },
		{ "a core can't be opened too early", function()
			local s = game()
			place(s, "l", 1, 1300)
			eq(s:openCore("p", 1, 1), nil)
			eq(s:hatchingAt(1, 1).at, 1300)
		end },
		{ "a ready core is still ready after saving", function()
			local s = game()
			place(s, "l", 1, 1300)
			s:hatchDue(1300)
			local later = game(s:export("p"), 5000)
			eq(later:incomeOf("p"), 0, "until the first look")
			eq(later:hatchDue(5000)[1].ready, true)
			eq(later:incomeOf("p"), 100)
			assert(later:openCore("p", 1, 1))
		end },
		{ "common robots hatch by themselves, rare ones and the best event cores wait", function()
			local s = game()
			for _, case in { { "s", nil, 1 }, { "s", "gold2", 1 }, { "s", "gold3", 2 }, { "l", nil, 2 }, { "z", nil, 4 }, { "z", "gold4", 5 } } do
				eq(s:hatchSteps(case[1], case[2]), case[3], case[1] .. tostring(case[2]))
			end
			place(s, "s", 1, 1005)
			eq(s:hatchDue(1005)[1].ready, false)
			eq(s:hatchingAt(1, 1), nil)
		end },
		{ "the odds are the real ones", function()
			local real = Session.new(Config, { starcore = { "cosmowhale" }, laser = { "photonray", "prismoth" } }, { 1 }, Traits, { goldoink = true })
			local function near(got, want, what)
				assert(got and math.abs(got / want - 1) < 0.001, what .. ": " .. tostring(got))
			end
			near(real:oddsOf("cosmowhale", nil, "Coral Reef"), 125, "starcore")
			near(real:oddsOf("photonray", nil, "Coral Reef"), 2 / 0.812, "one of two lasers")
			near(real:oddsOf("goldoink:starcore", "gold4", "Coral Reef"), 125 / 0.03, "event robot, always in tier 4")
			near(real:oddsOf("cosmowhale", "gold1", "Coral Reef"), 125 / 0.6 / 0.9, "tier 1, not the event robot")
			eq(real:oddsOf("cosmowhale", "gold4", "Coral Reef"), nil, "never in tier 4")
			eq(real:oddsOf("cosmowhale", nil, "Forest"), nil, "doesn't live there")
			eq(real:oddsOf("cosmowhale", nil, nil), nil)
		end },
		{ "the odds on screen climb to the real ones", function()
			for _, case in { { 125, 4 }, { 4166.7, 5 }, { 11.1, 3 }, { 2.46, 2 }, { 10, 2 } } do
				local list = Hatch.ladder(case[1], case[2])
				eq(#list, case[2])
				eq(list[#list], math.floor(case[1] + 0.5))
				for i = 2, #list do
					assert(list[i] >= list[i - 1], "goes down")
				end
			end
			eq(Hatch.number(4167), "4,167") eq(Hatch.number(125), "125") eq(Hatch.number(1234567), "1,234,567")
		end },
		{ "the core goes from small to biggest, rises, and ends as a dot", function()
			for steps = 2, 5 do
				local plan = Hatch.plan(steps)
				local last = 0
				for step = 1, steps do
					local now = Hatch.show(plan.intro + (step - 1) * plan.hold + 0.7, steps)
					eq(now.step, step)
					assert(now.size > last * 1.2, "not bigger")
					last = now.size
				end
				assert(Hatch.show(plan.boom - 0.01, steps).size < 1, "no dot")
				assert(Hatch.show(plan.boom - 0.01, steps).up > 10, "not in the sky")
				assert(plan.boom < 10, "too long")
			end
		end },
		{ "replacing a robot or a hatching core starts the new time", function()
			local s = game({ docks = { ["1"] = "l" } })
			place(s, "s", 1, 1005)
			eq(s:incomeOf("p"), 0, "the old robot left")
			place(s, "z", 1, 3700)
			eq(#s:hatchDue(1005), 0, "the old time is gone")
			eq(s:hatchingAt(1, 1).at, 3700)
			assert(s:grab("p", "s"))
			s:plug("p", 1, 1)
			eq(s:hatchingAt(1, 1), nil, "a core without a time is a robot at once")
		end },
		{ "a core is placed only on the player's own land", function()
			local s = game()
			s:grab("p", "l")
			eq(s:plug("p", 2, 1, { at = 1300, x = 0, z = 0 }), nil)
			eq(s:carrying("p"), "l")
		end },
		{ "the time goes on while the player is away", function()
			local s = game()
			place(s, "l", 2, 1300, "gold2")
			local saved = s:export("p")
			local half = game(saved, 1200)
			local hatch = half:hatchingAt(1, 2)
			eq(hatch.at, 1300) eq(hatch.x, 10) eq(hatch.z, -20) eq(hatch.biome, "Lake")
			eq(half:traitAt(1, 2), "gold2")
			eq(half:incomeOf("p"), 0)
			eq(#game(saved, 9000):hatchDue(9000), 1, "ready when they come back")
		end },
		{ "a save is a copy, not the live hatching", function()
			local s = game()
			place(s, "l", 1, 1300)
			local saved = s:export("p")
			s:hatchingAt(1, 1).at = 1
			eq(saved.hatching["1"].at, 1300)
		end },
		{ "it also hatches for a player who waits for a land", function()
			local s = Session.new(Config, ROBOTS, { 1 }, Traits)
			s:addPlayer("first", nil, 1000)
			s:addPlayer("p", { docks = { ["1"] = "l" }, hatching = { ["1"] = { at = 1010, x = 0, z = 0 } } }, 1000)
			eq(s:hatchDue(1010)[1].land, nil)
			s:removePlayer("first")
			eq(s:incomeOf("p"), 100)
		end },
		{ "robots in old saves are hatched", function()
			local s = game({ docks = { ["1"] = "l" }, team = { ["1"] = "s" } })
			eq(s:hatchingAt(1, 1), nil) eq(s:hatchingAt(1, 2), nil)
			eq(s:incomeOf("p"), 101)
		end },
		{ "damaged times never break a save or last too long", function()
			local full = 1000 + Config.HatchSeconds.laser
			for _, case in { { 1e12, full }, { math.huge, full }, { 1200, 1200 }, { 0 / 0, nil }, { "x", nil }, { {}, nil } } do
				local s = game({ docks = { ["1"] = "l" }, hatching = { ["1"] = { at = case[1], x = 0 / 0, z = "y", biome = 5 } } })
				local hatch = s:hatchingAt(1, 1)
				eq(hatch and hatch.at, case[2], tostring(case[1]))
				if hatch then
					eq(hatch.x, nil) eq(hatch.z, nil) eq(hatch.biome, nil)
				end
			end
			eq(game({ docks = { ["1"] = "l" }, hatching = 7 }):incomeOf("p"), 100, "not a list")
			eq(game({ docks = { ["1"] = "l" }, hatching = { ["1"] = 7 } }):incomeOf("p"), 100, "not a hatch")
			eq(game({ hatching = { ["3"] = { at = 1200 } } }):hatchingAt(1, 3), nil, "no robot there")
		end },
		{ "the admin can hatch everything, and removing robots removes their time", function()
			local s = game()
			local a = Admin.new(Config, s)
			place(s, "z", 1, 1e12)
			assert(a:run("p", "hatch", 0))
			eq(#s:hatchDue(os.time()), 1)
			place(s, "z", 1, 1e12)
			a:run("p", "clear")
			eq(s:hatchingAt(1, 1), nil)
		end },
		{ "a core lands where the player wants it, or on the nearest free spot", function()
			local land = Roam.Land
			eq(Roam.free(land, {}, Vector2.new(40, 10), 2, 5), Vector2.new(40, 10))
			local edge = Roam.free(land, {}, Vector2.new(140, 10), 2, 5)
			assert(edge.X <= 87 and edge.X > 80 and math.abs(edge.Y - 10) < 5, "edge " .. tostring(edge))
			local rock = { at = Vector2.new(0, -62), radius = 12 }
			local beside = Roam.free({ half = land.half, blocks = { rock } }, {}, rock.at, 2, 5)
			local distance = (beside - rock.at).Magnitude
			assert(distance >= 17 and distance < 21, "block " .. distance)
		end },
		{ "12 cores placed on one spot never touch", function()
			local cores = {}
			for i = 1, 12 do
				local spot = assert(Roam.free(Roam.Land, cores, Vector2.new(0, 20), 4, 12), "no room for core " .. i)
				for _, other in cores do
					assert((other.position - spot).Magnitude >= 8 - 0.01, "cores touch")
				end
				table.insert(cores, { position = spot, radius = 4 })
			end
		end },
		{ "a robot too big for the land gets no spot", function()
			eq(Roam.free(Roam.Land, {}, Vector2.zero, 2, 120), nil)
		end },
		{ "the time is easy to read", function()
			for seconds, text in { [0] = "0:00", [5] = "0:05", [272] = "4:32", [2700] = "45:00", [3910] = "1:05:10", [-3] = "0:00" } do
				eq(Hatch.clock(seconds), text)
			end
			eq(Hatch.words(5), "5 seconds") eq(Hatch.words(60), "1 minute") eq(Hatch.words(2700), "45 minutes") eq(Hatch.words(5400), "1.5 hours")
		end },
		{ "a core only shakes at the end, and harder and harder", function()
			eq(Hatch.shake(11, 3), CFrame.identity)
			local function most(left)
				local far = 0
				for i = 1, 200 do
					local _, angle = Hatch.shake(left, i * 0.013):ToAxisAngle()
					far = math.max(far, math.abs(angle))
				end
				return far
			end
			assert(most(9) > 0 and most(5) > most(9) and most(0.5) > most(5), "not harder")
			assert(most(0) < 0.5, "falls over")
		end },
	}
end
