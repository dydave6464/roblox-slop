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
		{ "the guard wakes as soon as the player walks off with the core", function()
			local chase = start("Forest")
			eq(chase:step(0.1, Vector3.new(0, 4, 400)), "asleep", "standing")
			eq(chase:step(0.1, Vector3.new(0, 4, 401)), "asleep", "turning round")
			eq(chase:step(0.1, Vector3.new(0, 4, 403)), "chasing", "walking")
			assert(chase.position.Z > 240, "runs at the player at once")
		end },
		{ "jumping on the spot does not wake the guard", function()
			local chase = start("Forest")
			chase:step(0.1, Vector3.new(0, 4, 400))
			eq(chase:step(0.1, Vector3.new(0, 12, 400)), "asleep")
		end },
		{ "the guard also wakes when the player just stands there", function()
			local chase = start("Forest")
			eq(chase:step(Config.GuardWakeSeconds, Vector3.new(0, 4, 500)), "asleep")
			eq(chase:step(0.1, Vector3.new(0, 4, 500)), "chasing")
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
		{ "a new player without a team gets home from the nearest half of the Forest", function()
			-- 15.5 instead of 16 stands for about half a second lost at the start
			eq(run("Forest", 288, 15.5), "safe", "nearest")
			eq(run("Forest", 155, 15.5), "safe", "halfway")
			eq(run("Forest", 12, 15.5), "caught", "deepest: needs a team or more speed")
		end },
		{ "every guard is faster than the one before, and the fastest player reaches some cores everywhere", function()
			local last = Config.StartSpeed
			for _, biome in { "Forest", "Lake", "Desert", "Snow", "Volcano" } do
				assert(Config.GuardSpeeds[biome] > last, biome .. " is not faster than the one before")
				last = Config.GuardSpeeds[biome]
				eq(run(biome, 288, Config.StartSpeed + Config.SpeedPerUpgrade * #Config.SpeedPrices), "safe", biome)
			end
		end },
		{ "a guard keeps up with a faster player, but doesn't catch one who keeps running", function()
			local chase = Chase.new(Config, "Forest", Vector3.new(0, 1, 240), HOME, 0, 46)
			assert(chase.speed > 40 and chase.speed < 46, "runs " .. chase.speed)
			eq(Chase.new(Config, "Forest", Vector3.new(0, 1, 240), HOME, 0, 16).speed, Config.GuardSpeeds.Forest)
			local z = 252 -- the deepest core
			for _ = 1, 60 * 60 do
				z += 46 / 60
				local state = chase:step(1 / 60, Vector3.new(0, 4, z))
				assert(state ~= "caught", "caught at " .. z)
				if state == "safe" then
					return
				end
			end
			error("never got home")
		end },
	}
	-- Without a team. biome, speed that is enough for the nearest core, too slow
	for _, c in { { "Lake", 22, 18 }, { "Desert", 30, 26 }, { "Snow", 38, 34 }, { "Volcano", 46, 42 } } do
		table.insert(tests, { c[1] .. " needs the speed in the agreed table", function()
			eq(run(c[1], 288, c[2]), "safe", "nearest core at " .. c[2])
			eq(run(c[1], 288, c[3]), "caught", "nearest core at " .. c[3])
		end })
	end
	return tests
end
