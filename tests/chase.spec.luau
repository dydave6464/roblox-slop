-- Models chasing a thief on the real road: home starts at Z 540, biomes are 300 long.
return function(Config, _Session, Chase)
	local HOME = 540
	local function eq(got, want, what)
		if got ~= want then
			error(string.format("%s: expected %s, got %s", what or "value", tostring(want), tostring(got)), 2)
		end
	end
	-- away: studs from home to the core. The model stands 10 studs behind it.
	local function run(rarity, away, speed)
		local z = HOME - away
		local chase = Chase.new(Config, rarity, Vector3.new(0, 1, z - 10), HOME, speed)
		for _ = 1, 60 * 200 do
			z += speed / 60
			local state = chase:step(1 / 60, Vector3.new(0, 4, z))
			if state == "safe" or state == "caught" then return state end
		end
		return "never ended"
	end
	-- rarity -> upgrades needed, and the first and last stud of its biomes as seen from home
	local AGREED = {
		scrap = { 0, 0, 300 }, ["wind-up"] = { 0, 0, 600 }, battery = { 3, 300, 900 }, turbo = { 6, 600, 1200 },
		laser = { 9, 900, 1500 }, fusion = { 12, 1200, 1500 }, starcore = { 15, 1200, 1500 },
	}
	local tests = {
		{ "a model waits a moment, then runs at the thief", function()
			local chase = Chase.new(Config, "scrap", Vector3.new(0, 1, 0), HOME, 30)
			local thief = Vector3.new(0, 4, 100)
			eq(chase:step(Config.ModelWaitSeconds * 0.9, thief), "waiting")
			eq(chase.position.Z, 0)
			chase:step(Config.ModelWaitSeconds * 0.2, thief)
			eq(chase:step(0.1, thief), "chasing")
			assert(chase.position.Z > 0, "did not move")
		end },
		{ "a thief who stands still is caught, also while jumping", function()
			for _, y in { 4, 12 } do
				local chase = Chase.new(Config, "scrap", Vector3.new(0, 1, 0), HOME, 30)
				chase:step(1, Vector3.new(0, y, 60))
				eq(chase:step(10, Vector3.new(0, y, 60)), "caught")
			end
		end },
		{ "the thief is safe at home", function()
			eq(Chase.new(Config, "scrap", Vector3.zero, HOME, 30):step(0.1, Vector3.new(0, 4, HOME + 1)), "safe")
		end },
		{ "a model never runs past the thief", function()
			local chase = Chase.new(Config, "starcore", Vector3.zero, HOME, 30)
			chase:step(1, Vector3.new(0, 4, 50))
			chase:step(100, Vector3.new(0, 4, 50))
			assert(chase.position.Z <= 50, "overshot to " .. chase.position.Z)
		end },
		{ "a model stays close behind a much faster thief", function()
			eq(Chase.new(Config, "scrap", Vector3.zero, HOME, 75).speed, 75 * Config.ModelKeepsUp)
			eq(run("scrap", 290, 75), "safe")
		end },
	}
	for rarity, agreed in AGREED do
		table.insert(tests, { rarity .. " needs " .. agreed[1] .. " upgrades", function()
			local speed = Config.Speeds[agreed[1] + 1]
			eq(run(rarity, agreed[3], speed), "safe", "from the far end")
			if agreed[1] >= 2 then
				eq(run(rarity, agreed[2] + 15, Config.Speeds[agreed[1] - 1]), "caught", "two upgrades less, nearest core")
			end
		end })
	end
	return tests
end
