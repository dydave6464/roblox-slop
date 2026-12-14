-- Which cores lie on the road, and when new ones come.
return function(Config, Eggs, CoreSlots)
	local function eq(got, want, what)
		if got ~= want then
			error(string.format("%s: expected %s, got %s", what or "value", tostring(want), tostring(got)), 2)
		end
	end
	local function new()
		local slots = CoreSlots.new(Config, Eggs.pick, function() return 0 end)
		slots:step(0)
		return slots
	end
	local BIOME = next(Config.Biomes)
	local function filled(slots, now)
		for _, core in slots:step(now) do
			if core.biome == BIOME and core.slot == 1 then return true end
		end
		return false
	end
	local WAIT, HOME = Config.CoreRespawnSeconds, Config.CoreHomeSeconds
	return {
		{ "every biome starts with its cores, once", function()
			local slots, biomes = CoreSlots.new(Config, Eggs.pick, function() return 0 end), 0
			for _ in Config.Biomes do biomes += 1 end
			eq(#slots:step(0), biomes * Config.CoresPerBiome)
			eq(#slots:step(1000), 0)
		end },
		{ "a new core comes after the old one is plugged in", function()
			local slots = new()
			local token = slots:take(BIOME, 1)
			eq(filled(slots, 500), false, "while it is carried")
			slots:plugged(BIOME, 1, token, 500)
			eq(filled(slots, 500 + WAIT - 1), false, "too early")
			eq(filled(slots, 500 + WAIT), true)
		end },
		{ "keeping a core at home does not block its place", function()
			local slots = new()
			local token = slots:take(BIOME, 1)
			slots:home(BIOME, 1, token, 100)
			slots:home(BIOME, 1, token, 150) -- standing there doesn't start again
			eq(filled(slots, 100 + HOME + WAIT - 1), false)
			eq(filled(slots, 100 + HOME + WAIT), true)
			eq(slots:giveBack(BIOME, 1, token), false, "its place is full")
		end },
		{ "a lost core goes back, and nothing else comes there", function()
			local slots = new()
			local token = slots:take(BIOME, 1)
			eq(slots:giveBack(BIOME, 1, token), true)
			eq(filled(slots, 5000), false)
		end },
		{ "an old theft cannot change a place that was robbed again", function()
			local slots = new()
			local old = slots:take(BIOME, 1)
			slots:home(BIOME, 1, old, 0)
			eq(filled(slots, HOME + WAIT), true)
			slots:take(BIOME, 1)
			slots:plugged(BIOME, 1, old, 1000)
			eq(slots:giveBack(BIOME, 1, old), false)
			eq(filled(slots, 5000), false, "the second player still carries it")
		end },
		{ "a core nobody wants is exchanged at once", function()
			local slots = new()
			slots:renew(BIOME, 1, 300)
			eq(filled(slots, 300), true)
		end },
		{ "a nest holds 5 eggs, each with its own size", function()
			eq(Config.CoresPerBiome, 5)
			for _, egg in CoreSlots.new(Config, Eggs.pick, math.random):step(0) do
				assert(Config.Eggs[egg.size], "no size")
				assert(Config.Income[egg.rarity], "no rarity")
			end
		end },
	}
end
