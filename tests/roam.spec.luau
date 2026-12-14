return function(_Config, _Session, _Guard, _Store, _Idle, _CoreEffects, Roam)
	local WIDEST = 10 -- studs: Astrolarch, the biggest of today's 24 robots, (width + depth) / 4
	-- A land with something big on it: today's land is empty, but blocks must keep working
	local ROCK = { at = Vector2.new(0, -62), radius = 12 }
	local Rocky = { half = Roam.Land.half, blocks = { ROCK } }
	local function free(land, robot)
		for _, block in land.blocks do
			if (robot.position - block.at).Magnitude < block.radius + robot.radius - 0.01 then
				return false
			end
		end
		return true
	end
	local function inside(land, robot)
		local most = land.half - robot.radius + 0.01
		return math.abs(robot.position.X) <= most and math.abs(robot.position.Y) <= most
	end
	local function crowd(count, radius, random, land)
		local robots = {}
		for i = 1, count do
			local at = assert(Roam.place(land or Roam.Land, robots, radius, random), "no place for robot " .. i)
			table.insert(robots, Roam.new(at, radius, 8))
		end
		return robots
	end

	return {
		{ "robots are placed inside, clear of blocks and each other", function()
			for seed = 1, 20 do
				local robots = crowd(12, 5, Random.new(seed), Rocky)
				for i, a in robots do
					assert(inside(Rocky, a) and free(Rocky, a), "bad place")
					for j = 1, i - 1 do
						assert((a.position - robots[j].position).Magnitude >= 10 - 0.01, "two robots in one place")
					end
				end
			end
		end },
		{ "12 of the widest robots walk for 10 minutes without trouble", function()
			for seed = 1, 3 do
				local random = Random.new(seed)
				local robots = crowd(12, WIDEST, random)
				local walked, still, longest, touched = table.create(12, 0), table.create(12, 0), 0, 0
				for _ = 1, 600 * 20 do
					for i, robot in robots do
						local before = robot.position
						Roam.step(Roam.Land, robot, robots, 1 / 20, random)
						local moved = (robot.position - before).Magnitude
						assert(moved <= 8 / 20 + 0.01, "jumped")
						walked[i] += moved
						still[i] = if moved > 0 then 0 else still[i] + 1 / 20
						longest = math.max(longest, still[i])
						assert(inside(Roam.Land, robot), "left the land")
						assert(free(Roam.Land, robot), "walked into the machine")
						for j, other in robots do
							local touching = i ~= j and (robot.position - other.position).Magnitude < 2 * WIDEST - 0.01
							touched += if touching then 1 / 20 else 0
						end
					end
				end
				for i, distance in walked do
					assert(distance > 100, "robot " .. i .. " walked only " .. distance)
				end
				assert(longest < 20, "a robot stood still for " .. longest .. " seconds")
				-- Each pair counts twice, in 12 x 600 seconds of walking
				assert(touched < 360, "robots overlap too often: " .. touched)
			end
		end },
		{ "12 giants all find a place and none is stuck, even if they pass through each other", function()
			local random = Random.new(1)
			local robots = crowd(12, 22, random)
			local still = table.create(12, 0)
			for _ = 1, 600 * 20 do
				for i, robot in robots do
					local before = robot.position
					Roam.step(Roam.Land, robot, robots, 1 / 20, random)
					still[i] = if robot.position ~= before then 0 else still[i] + 1 / 20
					assert(still[i] < 25, "giant " .. i .. " is stuck")
					assert(inside(Roam.Land, robot) and free(Roam.Land, robot), "walked into something")
				end
			end
		end },
		{ "robots stay inside the fence of the 200 x 200 land", function()
			assert(Roam.Land.half > 85 and Roam.Land.half < 99)
		end },
		{ "robots never walk into a block, and one that starts in it walks out", function()
			local random = Random.new(1)
			local robots = crowd(6, WIDEST, random, Rocky)
			for _ = 1, 300 * 20 do
				for _, robot in robots do
					Roam.step(Rocky, robot, robots, 1 / 20, random)
					assert(inside(Rocky, robot) and free(Rocky, robot), "walked into something")
				end
			end
			local robot = Roam.new(ROCK.at, WIDEST, 8)
			for _ = 1, 60 * 20 do
				Roam.step(Rocky, robot, {}, 1 / 20, random)
			end
			assert(free(Rocky, robot), "still in the block")
		end },
		{ "robots rest between walks", function()
			local random, robot = Random.new(1), Roam.new(Vector2.new(35, 0), 3, 8)
			local rests, rest = 0, 0
			for _ = 1, 120 * 20 do
				Roam.step(Roam.Land, robot, {}, 1 / 20, random)
				if robot.moving then
					if rest > 0 then
						assert(rest >= 1.9 and rest <= 6.2, "rested " .. rest)
						rests += 1
					end
					rest = 0
				elseif rests > 0 or robot.walks > 0 then
					rest += 1 / 20
				end
			end
			assert(rests >= 3, "only " .. rests .. " rests")
		end },
		{ "a blocked robot gives up after 3 seconds and goes elsewhere", function()
			local random = Random.new(1)
			local robot = Roam.new(Vector2.new(35, 0), 5, 8)
			robot.goal, robot.rest = Vector2.new(35, 40), 0
			local wall = Roam.new(Vector2.new(35, 11), 5, 8)
			for _ = 1, 3.5 * 20 do
				Roam.step(Roam.Land, robot, { wall }, 1 / 20, random)
			end
			assert(robot.goal ~= Vector2.new(35, 40), "still trying")
		end },
		{ "a robot too big for the land stands still instead of breaking", function()
			local random, robot = Random.new(1), Roam.new(Vector2.zero, 120, 8)
			for _ = 1, 200 do
				Roam.step(Roam.Land, robot, {}, 1 / 20, random)
			end
			assert(robot.position == Vector2.zero)
			assert(Roam.place(Roam.Land, {}, 120, random) == nil)
		end },
	}
end
