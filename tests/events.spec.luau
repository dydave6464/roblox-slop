return function(Config, Session, Chase, _Store, _Motion, _CoreEffects, _Roam, EventClock, Traits, Titan)
	local function eq(got, want, what)
		if got ~= want then
			error(string.format("%s: expected %s, got %s", what or "value", tostring(want), tostring(got)), 2)
		end
	end
	local HOUR = 3600 * 490000 -- the start of some hour

	local ROBOTS = { scrap = { "s" }, laser = { "l" }, starcore = { "z" } }
	local function game(saved, eventRobots)
		local s = Session.new(Config, ROBOTS, { 1, 2 }, Traits, eventRobots or { thunderam = true, titanling = true })
		s:addPlayer("p", saved)
		return s
	end
	local HERE, AWAY = { near = true, ready = true }, { near = false, ready = true }
	-- Runs the fight with the same places, for at most this many seconds
	local function fight(titan, seconds, places)
		local state = "fighting"
		for _ = 1, seconds * 10 do
			state = titan:step(0.1, places)
			if state ~= "fighting" then
				break
			end
		end
		return state
	end

	return {
		{ "the Titan comes on the hour, a small event every 10 minutes", function()
			eq(EventClock.at(Config, HOUR).id, "titan")
			for slot = 1, 5 do
				local order = EventClock.order(Config, HOUR / 3600)
				local event = EventClock.at(Config, HOUR + slot * 600)
				eq(event.id, order[slot])
				eq(event.ends - event.starts, 180, "length")
			end
		end },
		{ "events start and end on the second", function()
			eq(EventClock.at(Config, HOUR + 299).id, "titan", "last second")
			eq(EventClock.at(Config, HOUR + 300), nil, "over")
			eq(EventClock.at(Config, HOUR + 599), nil, "just before")
			assert(EventClock.at(Config, HOUR + 600), "started")
			assert(EventClock.at(Config, HOUR + 779), "last second")
			eq(EventClock.at(Config, HOUR + 780), nil, "over")
		end },
		{ "it knows the next event", function()
			local _, after = EventClock.at(Config, HOUR + 10)
			eq(after.starts, HOUR + 600)
			_, after = EventClock.at(Config, HOUR + 3500)
			eq(after.id, "titan")
			eq(after.starts, HOUR + 3600)
		end },
		{ "every small event comes once an hour and never twice in a row", function()
			local last
			for hour = 490000, 490300 do
				local seen = {}
				for _, id in EventClock.order(Config, hour) do
					assert(not seen[id], "twice in one hour: " .. id)
					assert(id ~= last, "twice in a row: " .. id)
					seen[id], last = true, id
				end
				for _, id in Config.Events.Small do
					assert(seen[id], "missing: " .. id)
				end
			end
		end },
		{ "the tiers follow the agreed table", function()
			local midas = Traits.get(Config, "gold4")
			eq(midas.name, "Midas")
			eq(midas.income, 6)
			eq(midas.size, 2)
			eq(midas.robot, "goldoink")
			eq(midas.robotChance, 1)
			eq(Traits.get(Config, "storm1").robotChance, 0.1, "tier 1")
			eq(Traits.get(Config, "titan1").robotChance, 1, "Titan cores always give Titanling")
		end },
		{ "unknown traits are nil", function()
			for _, wrong in { "gold5", "gold0", "moon1", "", "gold" } do
				eq(Traits.get(Config, wrong), nil, wrong)
			end
			eq(Traits.get(Config, nil), nil, "nil")
			eq(Traits.get(Config, 4), nil, "a number")
		end },
		{ "tiers come as often as agreed", function()
			for _, c in { { 0, 1 }, { 0.599, 1 }, { 0.601, 2 }, { 0.849, 2 }, { 0.851, 3 }, { 0.969, 3 }, { 0.971, 4 }, { 0.9999, 4 } } do
				eq(Traits.pick(Config, "storm", c[1]), "storm" .. c[2], "roll " .. c[1])
			end
		end },
		{ "every event has 4 tiers, each better than the one before", function()
			local ids = table.clone(Config.Events.Small)
			table.insert(ids, "titan")
			for _, id in ids do
				local before = 1
				for tier = 1, 4 do
					local trait = assert(Traits.get(Config, id .. tier), id .. tier)
					assert(trait.income > before, id .. tier .. " earns more")
					before = trait.income
				end
			end
		end },
		{ "meteors bring rarer cores", function()
			-- Volcano: laser 75, fusion 24, starcore 1. With double weights 75, 48 and 2 of 125.
			eq(Session.pickCore(Config, "Volcano", 0.7), "laser")
			eq(Session.pickCore(Config, "Volcano", 0.7, 2), "fusion")
			eq(Session.pickCore(Config, "Volcano", 0.985, 2), "starcore")
		end },
		{ "a robot from an event core earns more but fights the same", function()
			local s = game()
			assert(s:grab("p", "laser", "gold2"))
			eq(s:carryingTrait("p"), "gold2")
			eq(s:plug("p", 1, 1, 0, 0.99), "l")
			eq(s:carryingTrait("p"), nil, "hands are empty")
			eq(s:traitAt(1, 1), "gold2")
			eq(s:incomeOf("p"), 250, "income")
			s:toTeam("p", 1, 1)
			eq(s:teamTraitAt(1, 1), "gold2", "in the team")
			eq(s:traitAt(1, 1), nil, "left its space")
			eq(s:powerOf("p"), 200, "power")
			s:toDock("p", 1, 1)
			eq(s:traitAt(1, 1), "gold2", "back")
			eq(s:teamTraitAt(1, 1), nil, "left the team")
		end },
		{ "levels of an event robot cost and earn more", function()
			local s = game({ money = 750, docks = { ["1"] = "s" }, dockTraits = { ["1"] = "gold2" } })
			eq(s:levelPrice("p", 1, 1), 750)
			eq(s:levelUp("p", 1, 1), 2)
			eq(s:money("p"), 0)
			eq(s:incomeOf("p"), 3.125) -- 1 x 1.25 x 2.5
		end },
		{ "robots that swap places keep their own traits", function()
			local s = game({ docks = { ["1"] = "l" }, dockTraits = { ["1"] = "storm3" }, team = { ["1"] = "s", ["2"] = "s", ["3"] = "s" }, teamTraits = { ["1"] = "dark1" } })
			eq(s:toTeam("p", 1, 1), 1)
			eq(s:teamTraitAt(1, 1), "storm3")
			eq(s:traitAt(1, 1), "dark1")
		end },
		{ "a normal core on a replaced event robot leaves no trait", function()
			local s = game({ docks = { ["1"] = "s" }, dockTraits = { ["1"] = "storm1" } })
			s:grab("p", "laser")
			s:plug("p", 1, 1, 0, 0)
			eq(s:traitAt(1, 1), nil)
			eq(s:robotAt(1, 1), "l")
		end },
		{ "dropping a core forgets its trait", function()
			local s = game()
			s:grab("p", "scrap", "storm4")
			s:drop("p")
			s:grab("p", "scrap")
			eq(s:carryingTrait("p"), nil)
		end },
		{ "an unknown trait is refused", function()
			local s = game()
			eq(s:grab("p", "scrap", "storm9"), false)
			eq(s:carrying("p"), nil)
		end },
		{ "event robots come as often as their tier says", function()
			for _, c in { { "storm1", 0.09, true }, { "storm1", 0.11, false }, { "storm2", 0.24, true }, { "storm3", 0.51, false }, { "storm4", 0.999, true } } do
				local s = game()
				s:grab("p", "laser", c[1])
				eq(s:plug("p", 1, 1, 0, c[2]), if c[3] then "thunderam:laser" else "l", c[1] .. " at " .. c[2])
			end
		end },
		{ "an event robot has the strength of its core's rarity", function()
			local s = game({ docks = { ["1"] = "thunderam:laser" }, dockTraits = { ["1"] = "storm2" }, team = { ["1"] = "thunderam:scrap" } })
			eq(s:incomeOf("p"), 200)
			eq(s:powerOf("p"), 5)
			eq(Session.modelOf("thunderam:laser"), "thunderam")
			eq(Session.modelOf("l"), "l")
			eq(s:rarityOfRobot("thunderam:laser"), "laser")
		end },
		{ "without its model in the game, an event gives a normal robot", function()
			local s = game(nil, {})
			s:grab("p", "laser", "storm4")
			eq(s:plug("p", 1, 1, 0, 0), "l")
			eq(s:traitAt(1, 1), "storm4")
		end },
		{ "a normal core never gives an event robot", function()
			local s = game()
			s:grab("p", "laser")
			eq(s:plug("p", 1, 1, 0, 0), "l")
		end },
		{ "traits and event robots are saved", function()
			local s = game({ docks = { ["2"] = "thunderam:laser" }, dockTraits = { ["2"] = "storm4" }, team = { ["1"] = "l" }, teamTraits = { ["1"] = "gold1" } })
			local later = game(s:export("p"))
			eq(later:robotAt(1, 2), "thunderam:laser")
			eq(later:traitAt(1, 2), "storm4")
			eq(later:teamTraitAt(1, 1), "gold1")
		end },
		{ "old saves and broken traits become normal robots", function()
			local s = game({ docks = { ["1"] = "l", ["2"] = "l", ["3"] = "l" }, dockTraits = { ["2"] = "moon1", ["3"] = 7, ["4"] = "gold1" } })
			for slot = 1, 4 do
				eq(s:traitAt(1, slot), nil, "space " .. slot)
			end
			eq(s:incomeOf("p"), 300)
		end },
		{ "a Titan core has the rarity of the strongest team robot, at most Fusion", function()
			eq(game({ team = { ["1"] = "s", ["2"] = "l" } }):titanRarity("p"), "laser")
			eq(game({ team = { ["1"] = "z" } }):titanRarity("p"), "fusion")
			eq(game():titanRarity("p"), nil, "no team")
		end },
		{ "Deep Freeze makes guards 20% slower", function()
			local chase = Chase.new(Config, "Snow", Vector3.zero, 1000, 0, Config.Events.Guards.freeze)
			chase:step(3, Vector3.new(0, 0, 900))
			chase:step(1, Vector3.new(0, 0, 900))
			eq(math.round(chase.position.Z * 100) / 100, 28.8) -- 36 x 0.8
		end },
		{ "in a Power Cut guards sleep 5 seconds", function()
			local chase = Chase.new(Config, "Snow", Vector3.zero, 1000, 0, Config.Events.Guards.dark)
			eq(chase:step(4.9, Vector3.new(0, 0, 900)), "asleep")
			eq(chase:step(0.2, Vector3.new(0, 0, 900)), "asleep")
			eq(chase:step(0.1, Vector3.new(0, 0, 900)), "chasing")
		end },
		{ "other events leave guards alone", function()
			local chase = Chase.new(Config, "Snow", Vector3.zero, 1000, 0, Config.Events.Guards.gold)
			eq(chase.speed, 36)
			eq(chase.sleep, 2.5)
		end },
		{ "1 player or 6 beat the Titan in about 90 seconds", function()
			for _, n in { 1, 6 } do
				local titan, places = Titan.new(Config), {}
				for i = 1, n do
					places["p" .. i] = HERE
				end
				eq(fight(titan, 88, places), "fighting", n .. " players, too early")
				eq(fight(titan, 4, places), "beaten", n .. " players")
				eq(#titan:helpers(), n, "rewards")
			end
		end },
		{ "joining stops after 2 minutes", function()
			local titan = Titan.new(Config)
			fight(titan, 121, {})
			fight(titan, 1, { p = HERE })
			eq(titan:isHelping("p"), false)
		end },
		{ "a player who joins in the last second can still win", function()
			local titan = Titan.new(Config)
			fight(titan, 119, {})
			eq(fight(titan, 181, { p = HERE }), "beaten")
		end },
		{ "without a team or with a core nobody can join", function()
			local titan = Titan.new(Config)
			fight(titan, 10, { p = { near = true, ready = false } })
			eq(titan:isHelping("p"), false)
		end },
		{ "nobody helping means the Titan walks away", function()
			eq(fight(Titan.new(Config), 299, {}), "fighting")
			local titan = Titan.new(Config)
			eq(fight(titan, 301, {}), "over")
		end },
		{ "somebody who leaves doesn't spoil it for the others", function()
			local titan = Titan.new(Config)
			fight(titan, 30, { p = HERE, q = HERE })
			eq(fight(titan, 63, { p = HERE }), "beaten") -- q left the game
			eq(titan:helpers()[1], "p")
			eq(#titan:helpers(), 1)
		end },
		{ "staying away for 15 seconds ends a player's part", function()
			local titan = Titan.new(Config)
			fight(titan, 10, { p = HERE, q = HERE })
			fight(titan, 14, { p = HERE, q = AWAY })
			eq(titan:isHelping("q"), true, "14 seconds")
			fight(titan, 2, { p = HERE, q = AWAY })
			eq(titan:isHelping("q"), false, "16 seconds")
		end },
		{ "grabbing a core ends a player's part at once", function()
			local titan = Titan.new(Config)
			fight(titan, 10, { p = HERE })
			titan:step(0.1, { p = { near = true, ready = false } })
			eq(titan:isHelping("p"), false)
			eq((titan:health()), 0)
		end },
		{ "a stomp stops the team of those it hits", function()
			local safe, hit = Titan.new(Config), Titan.new(Config)
			fight(safe, 20, { p = HERE })
			fight(hit, 20, { p = { near = true, ready = true, hit = true } })
			local lost = (hit:health()) - (safe:health())
			assert(math.abs(lost - 5) < 0.3, "lost 5 seconds, got " .. lost)
		end },
		{ "the circle shows for the 2 seconds before a stomp", function()
			local titan = Titan.new(Config)
			fight(titan, 9.5, { p = HERE })
			eq(titan:warning(), nil, "too early")
			fight(titan, 1, { p = HERE })
			assert(titan:warning() and titan:warning() <= 2, "shown")
		end },
	}
end
