# Events, Part 1: Clock, Tiers, Saves and Titan Maths Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Every rule of the events that can be tested without the map.

**Architecture:** `EventClock`, `Traits` and `Titan` are new modules with only maths. `Session` remembers the trait of a carried core and of each robot. `Chase` takes a slower speed and a later wake-up. The game plays exactly as before until part 2 uses them.

**Tech Stack:** Luau, tested in Roblox Studio through `tools/studio.py`.

**Spec:** `docs/superpowers/specs/2026-12-13-events-design.md`

**Later plans:** Part 2: small events on the road, looks and core movement per tier, the line on screen, new space prices. Part 3: the Titan fight on the map. The 6 event robots are modelled separately (`robots/build/designs_events.py`).

## Global Constraints

- Small event every 10 minutes for 180 seconds; Titan Attack at :00 for 300 seconds. Each small event once an hour, never twice in a row.
- Tier chances 60, 25, 12, 3. Event robot inside: 10%, 25%, 50%, always. Titan cores always.
- A trait changes income and the level-up price. It never changes power.
- Titan: 90 health per player who joins, joining for 120 seconds, a stomp every 12 seconds stops a team for 5 seconds, away for 15 seconds ends a player's part.
- Titan reward: rarity of the strongest team robot, at most Fusion.
- Old saves lose no robots, levels or money.
- Commit only when the user asks. Nothing is synced, saved or published without asking.
- One Studio window. Message the other chats and wait until it is free before testing.
- Test command: `~/.local/share/uv/tools/blender-mcp/bin/python -I tools/studio.py test`

**Changed afterwards:** the user decided that no event changes guards, so Task 4 (`Config.Events.Guards` and `change` in `Chase`) no longer applies.

---

### Task 1: The event clock

**Files:**
- Create: `src/shared/EventClock.luau`, `tests/events.spec.luau`
- Modify: `src/shared/Config.luau` (before the last `}`), `tools/studio.py`

**Interfaces:**
- Produces: `EventClock.order(config, hour: number) -> {string}`;
  `EventClock.at(config, now: number) -> (running?, next)`, both `{ id: string, starts: number, ends: number }`.
  Event ids: `storm`, `freeze`, `dark`, `gold`, `meteor`, `titan`.

- [x] **Step 1: Write the failing test** in `tests/events.spec.luau`

```lua
return function(Config, Session, Chase, _Store, _Motion, _CoreEffects, _Roam, EventClock, Traits, Titan)
	local function eq(got, want, what)
		if got ~= want then
			error(string.format("%s: expected %s, got %s", what or "value", tostring(want), tostring(got)), 2)
		end
	end
	local HOUR = 3600 * 490000 -- the start of some hour

	local tests = {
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
	}
	return tests
end
```

- [x] **Step 2: Load the new files in `tools/studio.py`.** In `FILES`, after the `Roam` line:

```python
    "src/shared/EventClock.luau": ('game:GetService("ReplicatedStorage")', "Game", "EventClock", "ModuleScript"),
    "src/shared/Traits.luau": ('game:GetService("ReplicatedStorage")', "Game", "Traits", "ModuleScript"),
    "src/server/Titan.luau": ('game:GetService("ServerScriptService")', "Game", "Titan", "ModuleScript"),
```

In `test_code`, add to the list of files after `("RoamSpec", "tests/roam.spec.luau")`:

```python
, ("EventClock", "src/shared/EventClock.luau"), ("Traits", "src/shared/Traits.luau"), ("Titan", "src/server/Titan.luau"), ("EventsSpec", "tests/events.spec.luau")
```

and change the two loop lines to:

```lua
for _, spec in { SessionSpec, ChaseSpec, SaveSpec, MotionSpec, TeamSpec, CoreFxSpec, LevelsSpec, SpacesSpec, RoamSpec, EventsSpec } do
    for _, t in spec(Config, Session, Chase, Store, Motion, CoreEffects, Roam, EventClock, Traits, Titan) do
```

- [x] **Step 3: Run the tests.** Expected: the 4 new tests FAIL with "attempt to call a nil value", all others ok.

- [x] **Step 4: Add the numbers to `Config.luau`**

```lua

	-- Events. All times in seconds. Their order: src/shared/EventClock.luau
	Events = {
		Every = 600,
		Small = { "storm", "freeze", "dark", "gold", "meteor" },
		SmallSeconds = 180,
		TitanSeconds = 300,
	},
```

- [x] **Step 5: Write `src/shared/EventClock.luau`**

```lua
-- Which event runs at a moment. It only depends on the time, so every server agrees.
local EventClock = {}

local HOUR = 3600

local function shuffled(config, hour)
	local list = table.clone(config.Events.Small)
	Random.new(hour):Shuffle(list)
	return list
end

-- The small events of an hour, in order. hour: whole hours since 1970.
function EventClock.order(config, hour)
	local list, before = shuffled(config, hour), shuffled(config, hour - 1)
	-- Changing places 1 and 2 never changes the last one, so the hour before is right too
	if list[1] == before[#before] then
		list[1], list[2] = list[2], list[1]
	end
	return list
end

local function inSlot(config, slot)
	local events = config.Events
	local perHour = HOUR / events.Every
	local starts, place = slot * events.Every, slot % perHour
	if place == 0 then
		return { id = "titan", starts = starts, ends = starts + events.TitanSeconds }
	end
	local id = EventClock.order(config, math.floor(slot / perHour))[place]
	return { id = id, starts = starts, ends = starts + events.SmallSeconds }
end

-- Returns the running event (or nil) and the next one
function EventClock.at(config, now)
	local slot = math.floor(now / config.Events.Every)
	local event = inSlot(config, slot)
	return if now < event.ends then event else nil, inSlot(config, slot + 1)
end

return EventClock
```

- [x] **Step 6: Run the tests.** Expected: all ok, 0 failed.

### Task 2: Traits and tiers

**Files:**
- Create: `src/shared/Traits.luau`
- Modify: `src/shared/Config.luau`, `src/server/Session.luau:5` (`pickCore`)
- Test: `tests/events.spec.luau`

**Interfaces:**
- Produces: a trait is a string, event id + tier: `"gold4"`.
  `Traits.get(config, trait: string?) -> { event, tier, name, income, size, robot, robotChance }?`;
  `Traits.pick(config, event: string, roll: number) -> string`;
  `Session.pickCore(config, biome, roll, rarer: number?)`: `rarer` multiplies the weight of every rarity except the first.

- [x] **Step 1: Write the failing tests.** Add to `tests` in `tests/events.spec.luau`:

```lua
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
```

- [x] **Step 2: Run the tests.** Expected: the 5 new tests FAIL.

- [x] **Step 3: Add to `Config.luau`**, after `Events`:

```lua

	-- Tiers of event cores: chance in 100, size of the core, chance of the event's own robot
	Tiers = {
		{ chance = 60, size = 1, robot = 0.1 },
		{ chance = 25, size = 1.25, robot = 0.25 },
		{ chance = 12, size = 1.6, robot = 0.5 },
		{ chance = 3, size = 2, robot = 1 },
	},
	-- Per event: its own robot, and the name and income of each tier. Prices depend on these:
	-- run tools/economy.py after a change.
	Traits = {
		storm = { robot = "thunderam", { "Static", 1.5 }, { "Charged", 2 }, { "Thunder", 3 }, { "Tempest", 5 } },
		freeze = { robot = "frostusk", { "Frosty", 1.25 }, { "Frozen", 1.5 }, { "Glacier", 2 }, { "Absolute Zero", 3 } },
		dark = { robot = "glimmerbat", { "Dim", 1.25 }, { "Neon", 1.5 }, { "Ultraviolet", 2 }, { "Eclipse", 3 } },
		gold = { robot = "goldoink", { "Gilded", 2 }, { "Golden", 2.5 }, { "Treasure", 3.5 }, { "Midas", 6 } },
		meteor = { robot = "meteordillo", { "Ember", 1.5 }, { "Molten", 2 }, { "Volcanic", 3 }, { "Cataclysm", 5 } },
		titan = { robot = "titanling", always = true, { "Iron", 2.5 }, { "Titan", 3 }, { "Colossus", 4 }, { "Titan King", 6 } },
	},
```

- [x] **Step 4: Write `src/shared/Traits.luau`**

```lua
-- What an event does to a core and its robot. A trait is the event and its tier: "gold4".
local Traits = {}

-- Everything about a trait, or nil if there is no such trait
function Traits.get(config, trait)
	if type(trait) ~= "string" then
		return nil
	end
	local id, number = string.match(trait, "^(%a+)(%d)$")
	local event, tier = config.Traits[id or ""], tonumber(number)
	local own, shared = event and event[tier], config.Tiers[tier or 0]
	if not own or not shared then
		return nil
	end
	return {
		event = id,
		tier = tier,
		name = own[1],
		income = own[2],
		size = shared.size,
		robot = event.robot,
		robotChance = if event.always then 1 else shared.robot,
	}
end

-- roll is a random number from 0 up to, but not including, 1
function Traits.pick(config, event, roll)
	local left = roll * 100
	for tier, shared in config.Tiers do
		left -= shared.chance
		if left < 0 then
			return event .. tier
		end
	end
	return event .. #config.Tiers
end

return Traits
```

- [x] **Step 5: Change `Session.pickCore`**

```lua
-- roll is a random number from 0 up to, but not including, 1.
-- rarer: how many times more often every rarity except the biome's first comes
function Session.pickCore(config, biome, roll, rarer)
	local list, total = config.Biomes[biome], 0
	local function weight(i)
		return list[i][2] * (if i > 1 then rarer or 1 else 1)
	end
	for i in list do
		total += weight(i)
	end
	local left = roll * total
	for i, entry in list do
		left -= weight(i)
		if left < 0 then
			return entry[1]
		end
	end
	return list[#list][1]
end
```

- [x] **Step 6: Run the tests.** Expected: all ok, 0 failed.

### Task 3: Robots keep their trait

**Files:**
- Modify: `src/server/Session.luau`
- Test: `tests/events.spec.luau`

**Interfaces:**
- Consumes: `Traits.get` and `Traits.pick`. `Session` stays free of `require`: it gets the module as a parameter.
- Produces:
  - `Session.new(config, robots, landIds, traits?, eventRobots?)`: `traits` is the `Traits` module, `eventRobots` is `{ [model id] = true }` for event robots whose model is in the game.
  - `Session:grab(player, rarity, trait?)`, `Session:carryingTrait(player) -> string?`
  - `Session:plug(player, land, slot, roll, eventRoll?) -> string?`: the robot id, such as `"thunderam:laser"` for an event robot.
  - `Session.modelOf(robotId) -> string`: `"thunderam"`. `Session:rarityOfRobot(robotId) -> string`.
  - `Session:traitAt(land, slot) -> string?`, `Session:teamTraitAt(land, spot) -> string?`
  - `Session:bonus(trait?) -> number` (1 without a trait). `Session.strength` does not change.
  - `Session:titanRarity(player) -> string?`
  - Saves gain `dockTraits` and `teamTraits`.

- [x] **Step 1: Write the failing tests.** Above `local tests` add:

```lua
	local ROBOTS = { scrap = { "s" }, laser = { "l" }, starcore = { "z" } }
	local function game(saved, eventRobots)
		local s = Session.new(Config, ROBOTS, { 1, 2 }, Traits, eventRobots or { thunderam = true, titanling = true })
		s:addPlayer("p", saved)
		return s
	end
```

and to `tests`:

```lua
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
```

- [x] **Step 2: Run the tests.** Expected: the 13 new tests FAIL, all old ones ok.

- [x] **Step 3: Change `Session.luau`.** Start of `Session.new`, and the two new fields:

```lua
-- robots: rarity -> list of robot ids. traits: the Traits module.
-- eventRobots: model id -> true, for the event robots that are in the game.
-- An event robot's id holds its rarity too: "thunderam:laser".
function Session.new(config, robots, landIds, traits, eventRobots)
	local rarityOf = {}
	for rarity, ids in robots do
		for _, id in ids do
			rarityOf[id] = rarity
		end
	end
	for id in eventRobots or {} do
		for rarity in config.Income do
			rarityOf[id .. ":" .. rarity] = rarity
		end
	end
	return setmetatable({
		config = config,
		traits = traits,
		eventRobots = eventRobots or {},
```

(the other fields stay). In `addPlayer`, after the local function `levels`:

```lua
	local function traits(saved, robots) -- a missing or unknown trait means a normal robot
		local out = {}
		for spot in robots do
			local trait = type(saved) == "table" and saved[tostring(spot)] or nil
			out[spot] = if self:_trait(trait) then trait else nil
		end
		return out
	end
```

and in the player's table, after `teamLevels`:

```lua
		dockTraits = traits(saved.dockTraits, docks),
		teamTraits = traits(saved.teamTraits, team),
```

In `export`, after `teamLevels`:

```lua
		dockTraits = copy(p.dockTraits),
		teamTraits = copy(p.teamTraits),
```

After `teamLevelAt` add:

```lua
function Session:_trait(trait)
	return self.traits and self.traits.get(self.config, trait)
end

-- The trait of a robot, or nil for a normal one
function Session:traitAt(land, slot)
	local p = self.players[self:ownerOf(land) or false]
	return p and p.dockTraits[slot]
end

function Session:teamTraitAt(land, spot)
	local p = self.players[self:ownerOf(land) or false]
	return p and p.teamTraits[spot]
end

function Session:carryingTrait(player)
	local p = self.players[player]
	return p and p.carryingTrait
end

-- How many times more a robot with this trait earns
function Session:bonus(trait)
	local found = self:_trait(trait)
	return found and found.income or 1
end

-- The model of a robot: the same for every rarity of an event robot
function Session.modelOf(robotId)
	return (string.match(robotId, "^[^:]+"))
end

function Session:rarityOfRobot(robotId)
	return self.rarityOf[robotId]
end

-- The rarity of the Titan core this player can win, or nil without a team
function Session:titanRarity(player)
	local p, best, most = self.players[player], nil, 0
	for spot, robot in p.team do
		local power = self:_power(robot, p.teamLevels[spot])
		if power > most then
			best, most = self.rarityOf[robot], power
		end
	end
	if best and self.config.Income[best] > self.config.Income[self.config.TitanBest] then
		return self.config.TitanBest
	end
	return best
end
```

`_income` gets the trait:

```lua
function Session:_income(robot, level, trait)
	local income = Session.strength(self.config, self.rarityOf[robot], level)
	return income * self:bonus(trait)
end
```

In `toTeam`, after the line that swaps the levels:

```lua
	p.dockTraits[slot], p.teamTraits[spot] = p.teamTraits[spot], p.dockTraits[slot]
```

In `toDock`, after the line that moves the level:

```lua
		p.dockTraits[slot], p.teamTraits[spot] = p.teamTraits[spot], nil
```

The last line of `levelPrice`:

```lua
	return seconds and seconds * self:_income(p.docks[slot], 1, p.dockTraits[slot])
```

In `incomeOf`:

```lua
			total += self:_income(robot, p.dockLevels[slot], p.dockTraits[slot])
```

`grab`, `drop` and `plug`:

```lua
-- trait: what an event did to this core, or nil for a normal core
function Session:grab(player, rarity, trait)
	local p = self.players[player]
	if not p or not p.land or p.carrying or (trait and not self:_trait(trait)) then
		return false
	end
	p.carrying, p.carryingTrait = rarity, trait
	return true
end

function Session:drop(player)
	local p = self.players[player]
	if p then
		p.carrying, p.carryingTrait = nil, nil
	end
end

-- Returns the new robot's id, or nil if the core cannot be plugged in here.
-- eventRoll decides whether an event core holds the event's own robot.
function Session:plug(player, land, slot, roll, eventRoll)
	local p = self.players[player]
	if not p or not p.carrying or p.land ~= land then
		return nil
	end
	if type(slot) ~= "number" or slot % 1 ~= 0 or slot < 1 or slot > p.spaces then
		return nil -- not one of the player's spaces
	end
	local choices = self.robots[p.carrying]
	local robot = choices[math.floor(roll * #choices) + 1]
	local trait = self:_trait(p.carryingTrait)
	if trait and self.eventRobots[trait.robot] and (eventRoll or 1) < trait.robotChance then
		robot = trait.robot .. ":" .. p.carrying
	end
	p.docks[slot], p.dockLevels[slot], p.dockTraits[slot] = robot, 1, p.carryingTrait
	p.carrying, p.carryingTrait = nil, nil
	return robot
end
```

In `Config.luau`, after `Traits`:

```lua
	TitanBest = "fusion", -- the rarest core the Titan gives
```

- [x] **Step 4: Run the tests.** Expected: all ok, 0 failed. The old level tests prove that robots without a trait cost and earn the same as before.

### Task 4: Guards during Deep Freeze and Power Cut

**Files:**
- Modify: `src/shared/Config.luau` (`Events`), `src/server/Chase.luau:9-21`
- Test: `tests/events.spec.luau`

**Interfaces:**
- Produces: `Config.Events.Guards: { [event id] = { speed: number?, wake: number? } }`;
  `Chase.new(config, biome, from, homeZ, teamPower, change?)`: `change.speed` multiplies the speed, `change.wake` replaces the seconds asleep.

- [x] **Step 1: Write the failing tests**

```lua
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
```

- [x] **Step 2: Run the tests.** Expected: the 3 new tests FAIL.

- [x] **Step 3: Add to `Events` in `Config.luau`**

```lua
		Guards = { freeze = { speed = 0.8 }, dark = { wake = 5 } }, -- for chases that start during the event
```

- [x] **Step 4: Change `Chase.new`**

```lua
-- from: where the guard sleeps. homeZ: players past this line are safe.
-- teamPower: how strong the player's team is (0 without a team).
-- change: what an event does to guards: { speed = 0.8 } or { wake = 5 }, or nil.
function Chase.new(config, biome, from, homeZ, teamPower, change)
	local strength = math.min((teamPower or 0) / config.GuardPower[biome], 1)
	change = change or {}
	return setmetatable({
		position = from,
		homeZ = homeZ,
		speed = config.GuardSpeeds[biome] * (change.speed or 1),
		reach = config.GuardReach,
		sleep = change.wake or config.GuardWakeSeconds,
		fight = config.FightSeconds * strength,
		teamWins = strength >= 1,
	}, Chase)
end
```

- [x] **Step 5: Run the tests.** Expected: all ok, 0 failed.

### Task 5: The Titan fight, only the maths

**Files:**
- Create: `src/server/Titan.luau`
- Modify: `src/shared/Config.luau`
- Test: `tests/events.spec.luau`

**Interfaces:**
- Produces: `Titan.new(config)`;
  `titan:step(dt, places) -> "fighting" | "beaten" | "over"`, where `places` is
  `{ [player] = { near: boolean, ready: boolean, hit: boolean } }` for everyone in the server.
  `near`: within 100 studs. `ready`: has a land and a team and carries no core. `hit`: inside the red circle.
  `titan:helpers() -> {player}`, `titan:isHelping(player) -> boolean`, `titan:health() -> (left, most)`,
  `titan:warning() -> number?`: seconds until the stomp, only in the last 2 seconds.

- [x] **Step 1: Write the failing tests.** Above `local tests` add:

```lua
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
```

and to `tests`:

```lua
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
```

- [x] **Step 2: Run the tests.** Expected: the 10 new tests FAIL.

- [x] **Step 3: Add to `Config.luau`**, after `TitanBest`:

```lua
	Titan = {
		Health = 90, -- per player; a team takes 1 away per second
		JoinSeconds = 120,
		AwaySeconds = 15,
		StompEvery = 12,
		StompWarning = 2,
		StompStops = 5,
		Reach = 100,
		Height = 60,
	},
```

- [x] **Step 4: Write `src/server/Titan.luau`**

```lua
-- The fight against the Titan. It only does the maths, so it can be tested alone.
local Titan = {}
Titan.__index = Titan

function Titan.new(config)
	return setmetatable({
		numbers = config.Titan,
		seconds = config.Events.TitanSeconds,
		time = 0,
		left = 0, -- health
		most = 0,
		team = {}, -- player -> { done, away, stopped }: health taken away, seconds away, seconds still stopped
		stomp = config.Titan.StompEvery, -- seconds until the next one
	}, Titan)
end

-- The health this player has not taken away yet goes too, so the others can still win
function Titan:_remove(player)
	local rest = math.max(0, self.numbers.Health - self.team[player].done)
	self.team[player] = nil
	self.left = math.max(0, self.left - rest)
	self.most = math.max(0, self.most - rest)
	if next(self.team) == nil then
		self.left, self.most = 0, 0 -- no crumbs left over from rounding
	end
end

-- places: player -> { near, ready, hit } for everyone in the server
function Titan:step(dt, places)
	local numbers = self.numbers
	self.time += dt
	for player, place in places do
		if place.near and place.ready and not self.team[player] and self.time <= numbers.JoinSeconds then
			self.team[player] = { done = 0, away = 0, stopped = 0 }
			self.left += numbers.Health
			self.most += numbers.Health
		end
	end

	self.stomp -= dt
	local stomps = self.stomp <= 0
	if stomps then
		self.stomp += numbers.StompEvery
	end

	local fought = false
	for player, helper in table.clone(self.team) do
		local place = places[player]
		helper.away = if place and place.near then 0 else helper.away + dt
		if not place or not place.ready or helper.away > numbers.AwaySeconds then
			self:_remove(player)
			continue
		end
		if stomps and place.hit then
			helper.stopped = numbers.StompStops
		end
		if helper.stopped > 0 then
			helper.stopped -= dt
		elseif place.near then
			helper.done += dt
			self.left -= dt
			fought = true
		end
	end

	if fought and self.left <= 0 then
		return "beaten"
	end
	return if self.time >= self.seconds then "over" else "fighting"
end

function Titan:helpers()
	local out = {}
	for player in self.team do
		table.insert(out, player)
	end
	return out
end

function Titan:isHelping(player)
	return self.team[player] ~= nil
end

-- Health left, and the most it can be
function Titan:health()
	return math.max(0, self.left), self.most
end

-- Seconds until the stomp while its circle must be shown, or nil
function Titan:warning()
	return if self.stomp <= self.numbers.StompWarning then self.stomp else nil
end

return Titan
```

- [x] **Step 5: Run the tests.** Expected: all ok, 0 failed.

- [x] **Step 6: Update `HANDOFF.md`:** part 1 done, number of tests, and that nothing of it shows in the game yet.

## Not covered here, on purpose

Locking the team during the Titan fight, the messages, looks, weather, the line on screen and the new space prices belong to parts 2 and 3, because they need `Main` or the map.
