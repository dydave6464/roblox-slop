# Roaming, Part 1: Rules, Saves and Walking Maths Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Everything roaming needs that can be tested without the map: buying spaces, saving them, and working out where robots walk.

**Architecture:** `Session` keeps its numbered places; a place is now a "space", and each player has their own number of them. `Roam` is only maths on a flat land and knows no Roblox objects. The game itself plays exactly as before until Part 2.

**Tech Stack:** Luau, tested in Roblox Studio through `tools/studio.py`.

**Spec:** `docs/superpowers/specs/2026-12-13-roaming-design.md`

**Part 2** (machine, buttons, list, models that walk, crowd test) gets its own plan when the new robots are approved and uploaded, because it plays their movements.

## Global Constraints

- A land starts with 5 spaces; players buy more, up to 12.
- Space prices: $500, $2,500, $10,000, $50,000, $250,000, $1,000,000, $5,000,000.
- Old saves lose no robots, levels or money.
- Robots rest 2 to 6 seconds; after 3 seconds without progress they pick another spot.
- Nothing is committed, synced to the place, saved or published unless the user asks.
- One chat uses the Main Studio window at a time: ask the other chats first.
- Test command: `~/.local/share/uv/tools/blender-mcp/bin/python -I tools/studio.py test`

---

### Task 1: Spaces in the rules and saves

**Files:**
- Modify: `src/shared/Config.luau`, `src/server/Session.luau`, `tools/studio.py` (spec list)
- Test: `tests/spaces.spec.luau`

**Interfaces:**
- Produces: `Config.StartSpaces: number`, `Config.SpacePrices: {number}`;
  `Session:spacesOf(player) -> number`, `Session:spacePrice(player) -> number?`,
  `Session:buySpace(player, land) -> number?` (the new number of spaces),
  `Session:freeSpace(player) -> number?`. `Session:plug(player, land, slot, roll)` now
  refuses a slot outside the player's spaces. Saves gain `spaces`.

- [x] **Step 1: Write the failing tests** in `tests/spaces.spec.luau`

```lua
return function(Config, Session)
	local function eq(got, want, what)
		if got ~= want then
			error(string.format("%s: expected %s, got %s", what or "value", tostring(want), tostring(got)), 2)
		end
	end
	local ROBOTS = { scrap = { "s" }, laser = { "l" } }
	local function game(saved)
		local s = Session.new(Config, ROBOTS, { 1, 2 })
		s:addPlayer("p", saved)
		return s
	end
	local function docks(n)
		local out = {}
		for i = 1, n do
			out[tostring(i)] = "s"
		end
		return out
	end

	return {
		{ "everyone starts with 5 spaces", function()
			eq(game():spacesOf("p"), 5)
		end },
		{ "spaces cost the agreed prices and stop at 12", function()
			local s = game({ money = 6312500 })
			for i, want in { 500, 2500, 10000, 50000, 250000, 1000000, 5000000 } do
				eq(s:spacePrice("p"), want, "price " .. i)
				if i < 7 then
					eq(s:buySpace("p", 1), 5 + i, "spaces")
				end
			end
			eq(s:money("p"), 4999500, "money")
			eq(s:buySpace("p", 1), nil, "not enough money")
			eq(s:spacesOf("p"), 11)
			s.players.p.money = 5000000
			eq(s:buySpace("p", 1), 12, "exactly enough money")
			eq(s:money("p"), 0, "money left")
			s.players.p.money = 1e9
			eq(s:spacePrice("p"), nil, "price at the maximum")
			eq(s:buySpace("p", 1), nil, "space 13")
			eq(s:money("p"), 1e9, "money kept")
		end },
		{ "spaces are bought only on the player's own land, with empty hands", function()
			local s = game({ money = 1e9 })
			eq(s:buySpace("p", 2), nil, "another land")
			eq(s:buySpace("nobody", 1), nil, "a stranger")
			s:grab("p", "scrap")
			eq(s:buySpace("p", 1), nil, "carrying a core")
			eq(s:spacesOf("p"), 5)
		end },
		{ "the first free space is found, or none on a full land", function()
			eq(game({ docks = { ["1"] = "s", ["3"] = "s" } }):freeSpace("p"), 2)
			eq(game({ docks = docks(5) }):freeSpace("p"), nil, "full")
			eq(game({ docks = docks(5), spaces = 6 }):freeSpace("p"), 6, "bought space")
		end },
		{ "a core needs one of the player's spaces, and is kept without one", function()
			local s = game({ docks = docks(5) })
			s:grab("p", "laser")
			for _, slot in { 6, 0, 1.5, 0 / 0, "1", {} } do
				eq(s:plug("p", 1, slot, 0), nil, "space " .. tostring(slot))
			end
			eq(s:plug("p", 1, nil, 0), nil, "no choice")
			eq(s:carrying("p"), "laser", "core")
			eq(s:plug("p", 1, 4, 0), "l", "chosen robot")
			eq(s:robotAt(1, 4), "l")
			eq(s:incomeOf("p"), 104, "income")
		end },
		{ "a bought space holds a robot that earns", function()
			local s = game({ docks = docks(5), money = 500 })
			s:buySpace("p", 1)
			s:grab("p", "laser")
			eq(s:plug("p", 1, 6, 0), "l")
			eq(s:incomeOf("p"), 105)
		end },
		{ "a team robot goes back to a bought space, and stays when the land is full", function()
			local s = game({ docks = docks(5), team = { ["1"] = "l" }, money = 500 })
			eq(s:toDock("p", 1, 1), nil, "full")
			eq(s:teamAt(1, 1), "l")
			s:buySpace("p", 1)
			eq(s:toDock("p", 1, 1), 6)
		end },
		{ "spaces are saved", function()
			local s = game({ money = 500 })
			s:buySpace("p", 1)
			eq(game(s:export("p")):spacesOf("p"), 6)
		end },
		{ "an old save keeps everything and has 5 spaces", function()
			local s = game({ money = 7, upgrades = 1, docks = docks(5), dockLevels = { ["5"] = 3 } })
			eq(s:spacesOf("p"), 5)
			eq(s:robotAt(1, 5), "s")
			eq(s:levelAt(1, 5), 3)
			eq(s:money("p"), 7)
		end },
		{ "wrong numbers of spaces are put right, without losing a robot", function()
			for _, case in { { -3, 5 }, { 99, 12 }, { "x", 5 }, { 7.9, 7 }, { 0 / 0, 5 } } do
				eq(game({ spaces = case[1] }):spacesOf("p"), case[2], tostring(case[1]))
			end
			eq(game({ spaces = 5, docks = { ["9"] = "s" } }):spacesOf("p"), 9, "robot in space 9")
		end },
	}
end
```

- [x] **Step 2: Add the spec to `test_code()` in `tools/studio.py`**: put
  `("SpacesSpec", "tests/spaces.spec.luau")` at the end of the file list and `SpacesSpec`
  at the end of the spec list. Run the tests. Expected: the new tests FAIL, the old pass.

- [x] **Step 3: Implement.** In `Config.luau` replace `Docks = 5,` with

```lua
	-- Spaces for earning robots: how many a land starts with, and one price per extra space
	StartSpaces = 5,
	SpacePrices = { 500, 2500, 10000, 50000, 250000, 1000000, 5000000 },
```

In `Session.luau`, before `Session:_giveLand`:

```lua
-- A saved number of spaces, put right if it is missing or wrong. Never hides a robot.
function Session:_spaces(saved, docks)
	local start = self.config.StartSpaces
	local spaces = tonumber(saved) or start
	if spaces ~= spaces then -- not a number
		spaces = start
	end
	spaces = math.clamp(math.floor(spaces), start, start + #self.config.SpacePrices)
	for slot in docks do
		spaces = math.max(spaces, slot)
	end
	return spaces
end
```

In `addPlayer`'s player table: `spaces = self:_spaces(saved.spaces, docks),`.
In `export`: `spaces = p.spaces,`. Replace the loop of `toDock` with

```lua
	local slot = self:freeSpace(player)
	if slot then
		p.docks[slot], p.team[spot] = p.team[spot], nil
		p.dockLevels[slot], p.teamLevels[spot] = p.teamLevels[spot], nil
	end
	return slot
```

Before `toTeam` add

```lua
function Session:spacesOf(player)
	return self.players[player].spaces
end

-- The first space without a robot, or nil on a full land
function Session:freeSpace(player)
	local p = self.players[player]
	for slot = 1, p.spaces do
		if not p.docks[slot] then
			return slot
		end
	end
	return nil
end

-- Price of the next space, or nil at the maximum
function Session:spacePrice(player)
	return self.config.SpacePrices[self.players[player].spaces - self.config.StartSpaces + 1]
end

-- Returns the new number of spaces, or nil if nothing was bought
function Session:buySpace(player, land)
	local p = self:_mover(player, land)
	local price = p and self:spacePrice(player)
	if not price or p.money < price then
		return nil
	end
	p.money -= price
	p.spaces += 1
	return p.spaces
end
```

In `plug`, after the first check:

```lua
	if type(slot) ~= "number" or slot % 1 ~= 0 or slot < 1 or slot > p.spaces then
		return nil -- not one of the player's spaces
	end
```

- [x] **Step 4: Run the tests.** Expected: all pass, 0 failed.

### Task 2: Where robots walk

**Files:**
- Create: `src/shared/Roam.luau`
- Modify: `tools/studio.py` (the file list and the spec list of `test_code`)
- Test: `tests/roam.spec.luau`

**Interfaces:**
- Produces: `Roam.Land` (the standard land: `half`, `blocks`), `Roam.Machine: Vector2`;
  `Roam.place(land, others, radius, random) -> Vector2?`;
  `Roam.new(position, radius, speed) -> robot`;
  `Roam.step(land, robot, others, dt, random)`. `others` may include the robot itself.
  After a step, `robot.position` and `robot.direction` (`Vector2`) say where to draw it and
  `robot.moving` whether it walks. `Vector2.X` is across the land and `Vector2.Y` is
  towards the back; the entrance is at negative `Y`.

- [x] **Step 1: Write the failing tests** in `tests/roam.spec.luau`

```lua
return function(_Config, _Session, _Chase, _Store, _Idle, _CoreEffects, Roam)
	local WIDEST = 10 -- studs: Astrolarch, the biggest of today's 24 robots, (width + depth) / 4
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
	local function crowd(count, radius, random)
		local robots = {}
		for i = 1, count do
			local at = assert(Roam.place(Roam.Land, robots, radius, random), "no place for robot " .. i)
			table.insert(robots, Roam.new(at, radius, 8))
		end
		return robots
	end

	return {
		{ "robots are placed inside, clear of the machine, team spots and each other", function()
			for seed = 1, 20 do
				local robots = crowd(12, 5, Random.new(seed))
				for i, a in robots do
					assert(inside(Roam.Land, a) and free(Roam.Land, a), "bad place")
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
				local walked, still, longest = table.create(12, 0), table.create(12, 0), 0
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
						assert(free(Roam.Land, robot), "walked into the machine or a team spot")
						for j, other in robots do
							assert(i == j or (robot.position - other.position).Magnitude >= 2 * WIDEST - 0.01, "walked into another robot")
						end
					end
				end
				for i, distance in walked do
					assert(distance > 100, "robot " .. i .. " walked only " .. distance)
				end
				assert(longest < 120, "a robot stood still for " .. longest .. " seconds")
			end
		end },
		{ "a new robot walks out of the machine", function()
			local random = Random.new(1)
			local robot = Roam.new(Roam.Machine, WIDEST, 8)
			for _ = 1, 60 * 20 do
				Roam.step(Roam.Land, robot, {}, 1 / 20, random)
			end
			assert(free(Roam.Land, robot), "still in the machine")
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
			local random, robot = Random.new(1), Roam.new(Vector2.zero, 70, 8)
			for _ = 1, 200 do
				Roam.step(Roam.Land, robot, {}, 1 / 20, random)
			end
			assert(robot.position == Vector2.zero)
			assert(Roam.place(Roam.Land, {}, 70, random) == nil)
		end },
	}
end
```

- [x] **Step 2: Register it in `test_code()` of `tools/studio.py`:** add
  `("Roam", "src/shared/Roam.luau"), ("RoamSpec", "tests/roam.spec.luau")` to the files,
  `RoamSpec` to the specs, and `Roam` after `CoreEffects` in the call `spec(...)`. Run the
  tests. Expected: the roaming tests FAIL. (`FILES`, which copies scripts into the place,
  gets its `Roam` line in Part 2, when the game first uses it.)

- [x] **Step 3: Implement** `src/shared/Roam.luau`

```lua
-- Where robots walk on a land. Only maths: it knows nothing about the map or the models.
-- Every robot is a circle. X is across the land, Y goes from the entrance to the back.
local Roam = {}

local REST_MIN, REST_MAX = 2, 6 -- seconds between walks
local GIVE_UP = 3 -- seconds without progress
local TRIES = 30 -- spots to try before resting again
local SHORTEST = 4 -- studs; shorter walks look like twitching

Roam.Machine = Vector2.new(0, 40)
Roam.Land = {
	half = 58, -- from the middle to the inside of the walls
	blocks = {
		{ at = Roam.Machine, radius = 12 },
		{ at = Vector2.new(-20, 54), radius = 5 }, -- batteries
		{ at = Vector2.new(20, 54), radius = 5 },
		{ at = Vector2.new(-28, -57), radius = 2.2 }, -- gate
		{ at = Vector2.new(28, -57), radius = 2.2 },
		{ at = Vector2.new(0, -36), radius = 10 }, -- team spots
		{ at = Vector2.new(0, -12), radius = 10 },
		{ at = Vector2.new(0, 12), radius = 10 },
	},
}

-- Can a circle go from one point to the other without getting closer than "apart" to a point?
-- Moving away from something it already touches is allowed.
local function clear(from, to, at, apart)
	local way = to - from
	local length = way.Magnitude
	if length == 0 then
		return (at - from).Magnitude >= apart
	end
	local along = math.clamp((at - from):Dot(way) / (length * length), 0, 1)
	if (from - at).Magnitude < apart then
		return along == 0 and (to - at).Magnitude >= apart
	end
	return (from + way * along - at).Magnitude >= apart
end

local function open(land, others, robot, from, to, radius)
	for _, block in land.blocks do
		if not clear(from, to, block.at, block.radius + radius) then
			return false
		end
	end
	for _, other in others do
		if other ~= robot and not clear(from, to, other.position, other.radius + radius) then
			return false
		end
	end
	return true
end

-- A free spot, or nil if none was found
function Roam.place(land, others, radius, random)
	local most = land.half - radius
	if most < 0 then
		return nil
	end
	for _ = 1, 2000 do
		local spot = Vector2.new(random:NextNumber(-most, most), random:NextNumber(-most, most))
		if open(land, others, nil, spot, spot, radius) then
			return spot
		end
	end
	return nil
end

function Roam.new(position, radius, speed)
	return {
		position = position,
		radius = radius,
		speed = speed,
		direction = Vector2.new(0, -1), -- towards the entrance
		moving = false,
		rest = 0,
		blocked = 0,
		walks = 0,
		goal = nil,
	}
end

local function pickGoal(land, robot, others, random)
	local most = land.half - robot.radius
	if most < 0 then
		return nil
	end
	for _ = 1, TRIES do
		local goal = Vector2.new(random:NextNumber(-most, most), random:NextNumber(-most, most))
		if (goal - robot.position).Magnitude >= SHORTEST and open(land, others, robot, robot.position, goal, robot.radius) then
			return goal
		end
	end
	return nil
end

function Roam.step(land, robot, others, dt, random)
	robot.moving = false
	if robot.rest > 0 then
		robot.rest -= dt
		return
	end
	if not robot.goal then
		robot.goal, robot.blocked = pickGoal(land, robot, others, random), 0
		if not robot.goal then
			robot.rest = REST_MIN
			return
		end
	end
	local way = robot.goal - robot.position
	local left = way.Magnitude
	local nextSpot = if left <= robot.speed * dt then robot.goal else robot.position + way.Unit * robot.speed * dt
	for _, other in others do
		local now, after = (robot.position - other.position).Magnitude, (nextSpot - other.position).Magnitude
		if other ~= robot and after < robot.radius + other.radius and after <= now then
			robot.blocked += dt
			if robot.blocked >= GIVE_UP then
				robot.goal = nil
			end
			return
		end
	end
	robot.blocked = 0
	robot.moving = true
	if left > 0 then
		robot.direction = way.Unit
	end
	robot.position = nextSpot
	if nextSpot == robot.goal then
		robot.goal = nil
		robot.walks += 1
		robot.rest = random:NextNumber(REST_MIN, REST_MAX)
	end
end

return Roam
```

- [x] **Step 4: Run the tests.** Expected: all pass, 0 failed. If 12 of the widest robots
  don't fit or get stuck, that is a finding about the maximum of 12: tell the user, don't
  weaken the test.

### Task 3: Notes

- [x] Update `HANDOFF.md`: design approved, Part 1 done, Part 2 waits for the movements and
  upload. Set the spec's status to approved. Tell the other chats that `src/` is free.
