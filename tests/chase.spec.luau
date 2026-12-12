-- Simulated chases on the real road: home starts at Z 540, biomes are 300 long.
return function(Config, _Session, Chase)
	local HOME = 540
	local FAR_END = { Forest = 240, Lake = -60, Desert = -360, Snow = -660, Volcano = -960 }
	local function eq(got, want, what)
		if got ~= want then
			error(string.format("%s: expected %s, got %s", what or "value", tostring(want), tostring(got)), 2)
		end
	end
	local function start(biome)
		return Chase.new(Config, biome, Vector3.new(0, 1, FAR_END[biome]), HOME)
	end
	-- The player grabs a core and runs straight home. fromFarEnd: 12 is the deepest core, 288 the nearest.
	local function run(biome, fromFarEnd, speed)
		local chase, z = start(biome), FAR_END[biome] + fromFarEnd
		for _ = 1, 60 * 200 do
			z += speed / 60
			local state = chase:step(1 / 60, Vector3.new(0, 4, z))
			if state == "safe" or state == "caught" then
				return state
			end
		end
		return "never ended"
	end

	local tests = {
		{ "the guard sleeps at first, then chases", function()
			local chase = start("Forest")
			local from = chase.position
			eq(chase:step(1, Vector3.new(0, 4, 500)), "asleep")
			eq(chase.position, from, "position")
			chase:step(2, Vector3.new(0, 4, 500))
			eq(chase:step(1, Vector3.new(0, 4, 500)), "chasing")
			assert(chase.position.Z > from.Z, "moved towards the player")
		end },
		{ "the guard cannot catch anyone while asleep", function()
			local chase = start("Forest")
			eq(chase:step(0.1, chase.position), "asleep")
		end },
		{ "a player who stands still is caught", function()
			eq(run("Forest", 150, 0), "caught")
		end },
		{ "jumping does not stop the guard", function()
			local chase = start("Forest")
			chase:step(3, Vector3.new(0, 4, 400))
			eq(chase:step(60, Vector3.new(0, 12, 400)), "caught")
		end },
		{ "the player is safe at home", function()
			eq(start("Forest"):step(0.1, Vector3.new(0, 4, 541)), "safe")
		end },
		{ "the guard never runs past the player", function()
			local chase = start("Forest")
			local target = Vector3.new(0, 4, 300)
			chase:step(3, target)
			chase:step(100, target)
			assert(chase.position.Z <= 300, "overshot to " .. chase.position.Z)
		end },
		{ "a new player can escape from anywhere in the Forest, with time to react", function()
			-- 15.5 instead of 16 stands for about half a second lost at the start
			eq(run("Forest", 12, 15.5), "safe", "deepest")
			eq(run("Forest", 288, 15.5), "safe", "nearest")
		end },
	}
	-- biome, nearest core: speed that is enough, too slow; deepest core: enough, too slow
	for _, c in {
		{ "Lake", 16, nil, 22, 18 },
		{ "Desert", 18, 16, 26, 24 },
		{ "Snow", 26, 24, 34, 32 },
		{ "Volcano", 34, 32, 42, 40 },
	} do
		table.insert(tests, { c[1] .. " needs the speed in the agreed table", function()
			eq(run(c[1], 288, c[2]), "safe", "nearest core at " .. c[2])
			if c[3] then
				eq(run(c[1], 288, c[3]), "caught", "nearest core at " .. c[3])
			end
			eq(run(c[1], 12, c[4]), "safe", "deepest core at " .. c[4])
			eq(run(c[1], 12, c[5]), "caught", "deepest core at " .. c[5])
		end })
	end
	return tests
end
