-- One guard, its nest and several thieves, on the real road: home starts at Z 540, biomes are 300 long.
return function(Config, Guard, Eggs)
	local HOME, NEST = 540, Vector3.new(0, 1, 0)
	local function eq(got, want, what)
		if got ~= want then
			error(string.format("%s: expected %s, got %s", what or "value", tostring(want), tostring(got)), 2)
		end
	end
	local function new(biome, nest)
		return Guard.new(Config, biome or "Forest", nest or NEST, HOME)
	end
	local function at(z)
		return Vector3.new(0, 4, z)
	end
	-- Studs from home to each nest, and how wide its widest guard is (attribute Radius, see grow in Main)
	local PLACES = { Forest = { 150, 5 }, Lake = { 450, 6.3 }, Swamp = { 750, 8.8 }, Jungle = { 1050, 9.3 }, ["Coral Reef"] = { 1350, 14.7 } }
	local function egg(biome, slot)
		local spot = Eggs.spot(Config, PLACES[biome][2], slot)
		return Vector3.new(spot.X, 4, HOME - PLACES[biome][1] + spot.Y)
	end
	-- A thief takes this egg and runs straight home
	local function run(biome, slot, speed)
		local guard, thief = new(biome, Vector3.new(0, 1, HOME - PLACES[biome][1])), egg(biome, slot)
		guard:steal("a", speed)
		for _ = 1, 60 * 200 do
			thief += Vector3.new(0, 0, speed / 60)
			local event = guard:step(1 / 60, thief)
			if event then return event, guard end
		end
		return "never ended", guard
	end
	local tests = {
		{ "asleep it waits for a thief, then wakes and runs", function()
			local guard = new()
			eq(guard:step(5), nil)
			eq(guard.state, "asleep")
			eq(guard:steal("a", 30), true)
			guard:step(Config.ModelWaitSeconds * 0.9, at(100))
			eq(guard.position.Z, 0, "still waking")
			guard:step(Config.ModelWaitSeconds * 0.2, at(100))
			guard:step(0.1, at(100))
			eq(guard.state, "chasing")
			assert(guard.position.Z > 0, "did not move")
		end },
		{ "it catches who stands still, then goes back to sleep", function()
			local guard = new()
			guard:steal("a", 30)
			guard:step(1, at(50))
			eq(guard:step(10, at(50)), "caught")
			eq(guard.thief, nil)
			eq(guard.state, "returning")
			eq(guard:step(100), "asleep")
			eq(guard.position, NEST)
			eq(guard.state, "asleep")
		end },
		{ "home is safe, and the guard goes back", function()
			local guard = new()
			guard:steal("a", 30)
			eq(guard:step(0.1, at(HOME + 1)), "safe")
			eq(guard.state, "returning")
		end },
		{ "a second thief while the guard is in its biome becomes the new target, and the first gets away", function()
			local guard = new()
			guard:steal("a", 30)
			guard:step(1, at(50))
			local chased, letGo = guard:steal("b", 30)
			eq(chased, true)
			eq(letGo, "a")
			eq(guard.thief, "b")
		end },
		{ "a thief gets off free once the guard has left its biome", function()
			local guard = new()
			guard:steal("a", 100)
			guard:step(1, at(400))
			guard:step(2, at(400))
			assert(guard.position.Z > Config.GuardNotices + 20, "the test needs it outside its biome")
			local chased, letGo = guard:steal("b", 30)
			eq(chased, false)
			eq(letGo, nil)
			eq(guard.thief, "a")
		end },
		{ "on its way back through its biome it notices a new thief", function()
			local guard = new()
			guard:steal("a", 30)
			guard:step(1, at(30))
			guard:leave("a")
			eq(guard.state, "returning")
			eq(guard:steal("b", 30), true)
			eq(guard.thief, "b")
		end },
		{ "somebody else who leaves changes nothing", function()
			local guard = new()
			guard:steal("a", 30)
			guard:leave("b")
			eq(guard.thief, "a")
		end },
		{ "it stays close behind a fast thief, and runs back as fast", function()
			local guard = new()
			guard:steal("a", 200)
			eq(guard.speed, 200 * Config.ModelKeepsUp)
			guard:leave("a")
			eq(guard.speed, 200 * Config.ModelKeepsUp)
		end },
		{ "a thief it can't see for a moment is not caught", function()
			local guard = new()
			guard:steal("a", 30)
			eq(guard:step(1, nil), nil)
			eq(guard.thief, "a")
		end },
		{ "beginners can't lure the guard out of the Swamp, the Jungle or the Coral Reef", function()
			for _, biome in { "Swamp", "Jungle", "Coral Reef" } do
				for slot = 1, Config.CoresPerBiome do
					local event, guard = run(biome, slot, Config.Speeds[1])
					eq(event, "caught", biome)
					eq(guard:steal("b", Config.Speeds[1]), true, biome .. " egg " .. slot)
				end
			end
		end },
	}
	-- The upgrades needed for a small, medium and large egg, from the worst place in the nest
	for biome, agreed in {
		Forest = { 0, 0, 0 }, Lake = { 2, 3, 4 }, Swamp = { 5, 6, 7 }, Jungle = { 9, 9, 10 }, ["Coral Reef"] = { 12, 13, 14 },
	} do
		table.insert(tests, { biome .. " guard: upgrades needed for each egg", function()
			for size, kind in Config.Eggs do
				local needed = 0
				for slot = 1, Config.CoresPerBiome do
					while run(biome, slot, Config.Speeds[needed + 1] * kind.weight) == "caught" do
						needed += 1
					end
				end
				eq(needed, agreed[size], kind.name)
			end
		end })
	end
	return tests
end
