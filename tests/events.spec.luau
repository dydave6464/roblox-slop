return function(Config, Session, _Chase, _Store, _Motion, _CoreEffects, _Roam, EventClock, Traits, _Admin, Events, TraitLooks)
	local function eq(got, want, what)
		if got ~= want then
			error(string.format("%s: expected %s, got %s", what or "value", tostring(want), tostring(got)), 2)
		end
	end
	local HOUR = 3600 * 490000 -- the start of some hour

	local ROBOTS = { scrap = { "s" }, laser = { "l" }, starcore = { "z" } }
	local function game(saved, eventRobots)
		local s = Session.new(Config, ROBOTS, { 1, 2 }, Traits, eventRobots or { thunderam = true })
		s:addPlayer("p", saved)
		return s
	end
	-- A pretend road. The event opens at second 0. taken: players take every core at once.
	local function arena(event, taken)
		local log = { dropped = {}, biomes = {}, opened = {}, finished = 0, lying = 0, now = 0 }
		local rolls = Random.new(7)
		local clock = { at = function(_, now)
			local this = { id = event, starts = 0, ends = Config.Events.SmallSeconds }
			local later = { id = "freeze", starts = 1e9, ends = 1e9 + Config.Events.SmallSeconds }
			if now < 0 then
				return nil, this
			end
			return if now < Config.Events.SmallSeconds then this else nil, later
		end }
		local events = Events.new(Config, clock, Traits, {
			prepare = function(plan)
				table.insert(log.biomes, plan.biome)
			end,
			open = function()
				table.insert(log.opened, log.now)
			end,
			count = function()
				return log.lying
			end,
			drop = function(biome, trait, rarer)
				table.insert(log.dropped, { biome = biome, trait = trait, rarer = rarer })
				log.lying += if taken then 0 else 1
			end,
			finish = function()
				log.finished += 1
				log.lying = 0
			end,
			show = function() end,
		}, function()
			return rolls:NextNumber()
		end)
		return function(from, to)
			for now = from, to do
				log.now = now
				events:step(now)
			end
		end, log, events
	end

	return {
		{ "the first core is there for 10 seconds before it opens", function()
			local run, log, events = arena("storm")
			run(-40, -11)
			eq(#log.biomes, 0, "too early")
			run(-10, -1)
			eq(#log.biomes, 1, "place")
			eq(#log.opened, 0, "closed")
			eq(#log.dropped, 1, "the first core is there already")
			eq(events:open(), nil)
			run(0, 0)
			eq(log.opened[1], 0, "opened")
			eq(#log.dropped, 1, "first core")
			eq(events:open().biome, log.biomes[1])
		end },
		{ "a Thunderstorm brings a core every 10 seconds, in one biome", function()
			local run, log = arena("storm", true)
			run(-30, 59)
			eq(#log.dropped, 6)
			for _, core in log.dropped do
				eq(core.biome, log.biomes[1])
				eq(string.sub(core.trait, 1, 5), "storm")
			end
			run(60, 61)
			eq(log.finished, 1, "cleaned up once")
		end },
		{ "no more than 4 cores lie there", function()
			local run, log = arena("storm")
			run(-30, 59)
			eq(#log.dropped, 4)
		end },
		{ "a Gold Rush brings 3 cores, twice", function()
			local run, log = arena("gold", true)
			run(-30, 29)
			eq(#log.dropped, 3)
			run(30, 59)
			eq(#log.dropped, 6)
		end },
		{ "only meteors bring rarer cores", function()
			local run, log = arena("meteor", true)
			run(0, 10)
			eq(log.dropped[1].rarer, 2)
			run, log = arena("freeze", true)
			run(0, 10)
			eq(log.dropped[1].rarer, nil)
		end },
		{ "a server that starts late opens at once and doesn't catch up", function()
			local run, log = arena("storm")
			run(35, 39)
			eq(#log.opened, 1)
			eq(#log.dropped, 1)
		end },
		{ "an admin's event counts down first and replaces the running one", function()
			local run, log, events = arena("storm", true)
			run(0, 20)
			events:force("gold", 21)
			run(21, 30)
			eq(log.finished, 1, "the storm is over")
			eq(events:open(), nil, "counting down")
			assert(log.biomes[2] ~= log.biomes[1], "another place")
			run(31, 31)
			eq(events:open().id, "gold")
			run(32, 91)
			eq(events:open(), nil, "over")
			eq(log.finished, 2)
		end },
		{ "never twice in a row in the same biome", function()
			local run, log, events = arena("storm")
			for i = 1, 40 do -- long after the storm
				events:force("gold", i * 300)
				run(i * 300, i * 300)
			end
			for i = 2, 40 do
				assert(log.biomes[i] ~= log.biomes[i - 1], "the same biome twice")
			end
		end },
		{ "every trait has a look, and higher tiers show more", function()
			for id in Config.Traits do
				local before = 0
				for tier = 1, 4 do
					local look = assert(TraitLooks.get(id .. tier), id .. tier)
					local count = #look.particles
					for _, kind in { "orbit", "spikes", "wave", "strike", "shell", "beam", "float" } do
						count += if look[kind] then 1 else 0
					end
					assert(count >= before, id .. tier .. " shows less than the tier below")
					before = count
				end
				assert(TraitLooks.get(id .. 4).beam, id .. " tier 4 has a pillar of light")
			end
		end },
		{ "no light flashes more than 3 times a second", function()
			for id in Config.Traits do
				for tier = 1, 4 do
					local flashes, bright = 0, true
					for i = 0, 6000 do
						local value = TraitLooks.light(id .. tier, i / 600)
						assert(value >= 0 and value <= 1, "light from 0 to 1")
						if value < 0.4 then
							bright = false
						elseif value > 0.7 and not bright then
							bright, flashes = true, flashes + 1
						end
					end
					assert(flashes <= 30, id .. tier .. " flashes " .. flashes .. " times in 10 seconds")
				end
			end
		end },
		{ "an event starts every 10 minutes, on the hour too", function()
			for slot = 0, 11 do
				local event = assert(EventClock.at(Config, HOUR + slot * 600), "slot " .. slot)
				eq(event.starts, HOUR + slot * 600, "start")
				eq(event.ends - event.starts, 60, "length")
			end
		end },
		{ "events start and end on the second", function()
			assert(EventClock.at(Config, HOUR), "on the hour")
			assert(EventClock.at(Config, HOUR + 59), "last second")
			eq(EventClock.at(Config, HOUR + 60), nil, "over")
			eq(EventClock.at(Config, HOUR + 599), nil, "just before")
			assert(EventClock.at(Config, HOUR + 600), "started")
		end },
		{ "it knows the next event", function()
			local _, after = EventClock.at(Config, HOUR + 10)
			eq(after.starts, HOUR + 600)
			_, after = EventClock.at(Config, HOUR + 3500)
			eq(after.starts, HOUR + 3600)
			eq(after.id, EventClock.at(Config, HOUR + 3600).id)
		end },
		{ "every event comes once in 5 turns and never twice in a row", function()
			local last
			local first = HOUR / 600 - HOUR / 600 % 5
			for round = 0, 300 do
				local seen = {}
				for turn = 0, 4 do
					local id = EventClock.at(Config, (first + round * 5 + turn) * 600).id
					assert(not seen[id], "twice in one round: " .. id)
					assert(id ~= last, "twice in a row: " .. id)
					seen[id], last = true, id
				end
			end
		end },
		{ "the Titan is gone", function()
			eq(Config.Traits.titan, nil)
			eq(Traits.get(Config, "titan1"), nil)
			local s = game({ docks = { ["1"] = "l", ["2"] = "titanling:laser" }, dockTraits = { ["1"] = "titan4" } })
			eq(s:traitAt(1, 1), nil, "an old trait")
			eq(s:robotAt(1, 2), nil, "an old robot")
		end },
		{ "the tiers follow the agreed table", function()
			eq(Traits.growth(Config, "gold1", 20), 1, "tier 1 keeps its size")
			eq(Traits.growth(Config, "gold4", 20), 1.6, "tier 4")
			eq(Traits.growth(Config, "gold4", 40), 1.25, "stops at the tallest")
			eq(Traits.growth(Config, "gold4", 60), 1, "never smaller")
			eq(Traits.growth(Config, nil, 20), 1, "no event")
			local midas = Traits.get(Config, "gold4")
			eq(midas.name, "Midas")
			eq(midas.income, 6)
			eq(midas.size, 2)
			eq(midas.robot, "goldoink")
			eq(midas.robotChance, 1)
			eq(Traits.get(Config, "storm1").robotChance, 0.1, "tier 1")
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
			for _, id in Config.Events.Small do
				local before = 1
				for tier = 1, 4 do
					local trait = assert(Traits.get(Config, id .. tier), id .. tier)
					assert(trait.income > before, id .. tier .. " earns more")
					before = trait.income
				end
			end
		end },
		{ "meteors bring rarer cores", function()
			-- Coral Reef: laser 81.2, fusion 18, starcore 0.8. With double weights 81.2, 36 and 1.6 of 118.8.
			eq(Session.pickCore(Config, "Coral Reef", 0.75), "laser")
			eq(Session.pickCore(Config, "Coral Reef", 0.75, 2), "fusion")
			eq(Session.pickCore(Config, "Coral Reef", 0.998, 2), "starcore")
		end },
		{ "a robot from an event core earns more", function()
			local s = game()
			assert(s:grab("p", "l", "gold2"))
			eq(s:carryingTrait("p"), "gold2")
			eq(s:plug("p", 1, 1), "l")
			eq(s:carryingTrait("p"), nil, "hands are empty")
			eq(s:traitAt(1, 1), "gold2")
			eq(s:incomeOf("p"), 250, "income")
		end },
		{ "levels of an event robot cost and earn more", function()
			local s = game({ money = 750, docks = { ["1"] = "s" }, dockTraits = { ["1"] = "gold2" } })
			eq(s:levelPrice("p", 1, 1), 750)
			eq(s:levelUp("p", 1, 1), 2)
			eq(s:money("p"), 0)
			eq(s:incomeOf("p"), 3.125) -- 1 x 1.25 x 2.5
		end },
		{ "a normal core on a replaced event robot leaves no trait", function()
			local s = game({ docks = { ["1"] = "s" }, dockTraits = { ["1"] = "storm1" } })
			s:grab("p", "l")
			s:plug("p", 1, 1)
			eq(s:traitAt(1, 1), nil)
			eq(s:robotAt(1, 1), "l")
		end },
		{ "dropping a core forgets its trait", function()
			local s = game()
			s:grab("p", "s", "storm4")
			s:drop("p")
			s:grab("p", "s")
			eq(s:carryingTrait("p"), nil)
		end },
		{ "an unknown trait is refused", function()
			local s = game()
			eq(s:grab("p", "s", "storm9"), false)
			eq(s:carrying("p"), nil)
		end },
		{ "event robots come as often as their tier says", function()
			for _, c in { { "storm1", 0.09, true }, { "storm1", 0.11, false }, { "storm2", 0.24, true }, { "storm3", 0.51, false }, { "storm4", 0.999, true } } do
				local s = game()
				eq(s:chooseRobot("laser", c[1], 0, c[2]), if c[3] then "thunderam:laser" else "l", c[1] .. " at " .. c[2])
			end
		end },
		{ "an event robot has the strength of its core's rarity", function()
			local s = game({ docks = { ["1"] = "thunderam:laser" }, dockTraits = { ["1"] = "storm2" } })
			eq(s:incomeOf("p"), 200)
			eq(Session.modelOf("thunderam:laser"), "thunderam")
			eq(Session.modelOf("l"), "l")
			eq(s:rarityOfRobot("thunderam:laser"), "laser")
		end },
		{ "without its model in the game, an event gives a normal robot", function()
			local s = game(nil, {})
			eq(s:chooseRobot("laser", "storm4", 0, 0), "l")
		end },
		{ "a normal core never gives an event robot", function()
			eq(game():chooseRobot("laser", nil, 0, 0), "l")
		end },
		{ "traits and event robots are saved", function()
			local s = game({ docks = { ["2"] = "thunderam:laser" }, dockTraits = { ["2"] = "storm4" }, team = { ["1"] = "l" }, teamTraits = { ["1"] = "gold1" } }) -- an old save
			local later = game(s:export("p"))
			eq(later:robotAt(1, 2), "thunderam:laser")
			eq(later:traitAt(1, 2), "storm4")
			eq(later:traitAt(1, 1), "gold1", "from the old team")
		end },
		{ "old saves and broken traits become normal robots", function()
			local s = game({ docks = { ["1"] = "l", ["2"] = "l", ["3"] = "l" }, dockTraits = { ["2"] = "moon1", ["3"] = 7, ["4"] = "gold1" } })
			for slot = 1, 4 do
				eq(s:traitAt(1, slot), nil, "space " .. slot)
			end
			eq(s:incomeOf("p"), 300)
		end },
	}
end
