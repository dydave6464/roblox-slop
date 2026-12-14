# Events, Part 2: Events on the Road Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** The 5 small events run in the game: event cores with 4 tiers on the road, their movement and effects, weather, a countdown, and the event robots.

**Architecture:** `Events` (server) decides when something happens and calls a few functions that `Main` gives it, so it can be tested without a map. `TraitLooks` (shared) holds only data and maths of the 24 looks; the client script of `CoreEffects` draws them. `EventView` (client) shows weather and the countdown from attributes the server sets.

**Tech Stack:** Luau, Roblox Studio, `tools/studio.py`.

**Spec:** `docs/superpowers/specs/2026-12-13-events-design.md`. **Before this:** part 1, `2026-12-13-events-rules.md` (done).

**Changed while building (2026-12-13):** events got an arena at a random place with a 10-second countdown (`src/server/Arena.luau`), event cores only appear inside it, only event cores glow, and the space prices stay as they were. The spec has the rules as built; Tasks 1 and 4 below show the first version.

## Global Constraints

- Every 10 seconds one more event core; Gold Rush one per biome at 0 and 90 seconds; meteors are extra cores with double weight for rarer rarities.
- At the end of an event, cores on the road become normal and leftover meteor cores disappear. A carried core keeps its trait.
- No event changes the guards. Robots keep their size; only cores grow (1, 1.25, 1.6, 2), carried cores at most 1.25.
- No light flashes more than 3 times a second.
- No new uploads. Event robots come from `robots/roblox/assets.json`.
- Space prices become 500, 2500, 10000, 50000, 300000, 1500000, 7500000 in the same step as the events.
- Clients can't start an event. Starting one by hand works only in Studio.
- `Main` already has `onRoad[core] = { biome, spot, rarity }` from the rule that moves normal cores after 90 seconds. Add `trait` and `extra` to it, don't make a second table. That rule must skip cores with a `trait`.
- If the admin panel (`src/server/Admin.luau`) is in the game, start events from there with `events:force(id, os.time())` instead of the `TryEvent` attribute in Task 4.
- One Studio window: ask the other chats first. Commit, save and publish only when the user asks.
- Tests: `~/.local/share/uv/tools/blender-mcp/bin/python -I tools/studio.py test`

---

### Task 1: The server part that runs events

**Files:** Create `src/server/Events.luau`. Modify `src/shared/Config.luau`, `tools/studio.py` (add `Events` like `Titan`, and pass it as the last argument of the specs), `tests/spaces.spec.luau` (the new prices). Test: `tests/events.spec.luau`.

**Interfaces:**
- Consumes: `EventClock.at`, `Traits.pick`.
- Produces: `Events.new(config, EventClock, Traits, api, roll) -> events`; `events:step(now: number)`, called once a second; `events:running() -> string?` (event id); `events:force(id, now)`.
- `api`: `cores() -> {core}` (normal cores on the road), `biomeOf(core) -> string`, `change(core, trait)`, `drop(biome, trait)`, `finish()`, `show(running?, next)`. `roll() -> number` from 0 up to 1.

- [ ] **Step 1: Write the failing tests** (`Events` is the new last parameter of the spec)

```lua
		{ "a Thunderstorm changes one core every 10 seconds", function()
			local run, log = road("storm", 5)
			run(0, 179)
			eq(#log.changed, 18)
			eq(log.finished, 0, "still running")
			run(180, 181)
			eq(log.finished, 1, "cleaned up once")
		end },
		{ "a Gold Rush changes one core per biome, twice", function()
			local run, log = road("gold", 5)
			run(0, 89)
			eq(#log.changed, 5)
			run(90, 179)
			eq(#log.changed, 10)
		end },
		{ "meteors go from biome to biome", function()
			local run, log = road("meteor", 5)
			run(0, 59)
			eq(table.concat(log.dropped, " "), "Desert Forest Lake Snow Volcano Desert")
			eq(#log.changed, 0)
		end },
		{ "a server that starts late doesn't catch up", function()
			local run, log = road("storm", 5)
			run(100, 105)
			eq(#log.changed, 1)
		end },
		{ "without normal cores a turn is skipped", function()
			local run, log = road("storm", 0)
			run(0, 60)
			eq(#log.changed, 0)
		end },
		{ "the new space prices are in", function()
			eq(Config.SpacePrices[7], 7500000)
		end },
```

with this helper above `return {`:

```lua
	-- A pretend road. event: starts at second 0. perBiome: normal cores in each biome.
	local function road(event, perBiome)
		local log = { changed = {}, dropped = {}, finished = 0 }
		local list = {}
		for biome in Config.Biomes do
			for _ = 1, perBiome * 4 do
				table.insert(list, { biome = biome })
			end
		end
		local clock = { at = function(_, now)
			local this = { id = event, starts = 0, ends = 180 }
			return if now < 180 then this else nil, { id = "titan", starts = 3600, ends = 3900 }
		end }
		local events = Events.new(Config, clock, Traits, {
			cores = function() return list end,
			biomeOf = function(core) return core.biome end,
			change = function(core, trait)
				table.remove(list, table.find(list, core))
				table.insert(log.changed, trait)
			end,
			drop = function(biome) table.insert(log.dropped, biome) end,
			finish = function() log.finished += 1 end,
			show = function() end,
		}, function() return 0.5 end)
		return function(from, to)
			for now = from, to do
				events:step(now)
			end
		end, log
	end
```

- [ ] **Step 2: Run the tests.** Expected: the 6 new tests FAIL.

- [ ] **Step 3: `Config.luau`:** the new `SpacePrices`, and in `Events`:

```lua
		TurnSeconds = 10, -- another event core this often
		GoldTurns = { 0, 90 }, -- in a Gold Rush: one core per biome at these seconds
		MeteorRarer = 2, -- how many times more often a meteor is not the biome's first rarity
```

- [ ] **Step 4: Write `src/server/Events.luau`**

```lua
-- Runs the events: when something happens to which core. It reaches the map only through
-- "api", so it can be tested alone.
local Events = {}
Events.__index = Events

function Events.new(config, clock, traits, api, roll)
	local biomes = {}
	for biome in config.Biomes do
		table.insert(biomes, biome)
	end
	table.sort(biomes)
	return setmetatable({ config = config, clock = clock, traits = traits, api = api, roll = roll, biomes = biomes }, Events)
end

function Events:running()
	return self.event and self.event.id
end

-- Starts an event now. Only for trying things out in Studio.
function Events:force(id, now)
	local length = if id == "titan" then self.config.Events.TitanSeconds else self.config.Events.SmallSeconds
	self.forced = { id = id, starts = now, ends = now + length }
end

-- How many turns an event has had after this many seconds
function Events:_turns(id, seconds)
	if id == "gold" then
		local turns = 0
		for _, at in self.config.Events.GoldTurns do
			turns += if seconds >= at then 1 else 0
		end
		return turns
	end
	return math.floor(seconds / self.config.Events.TurnSeconds) + 1
end

function Events:_any(list)
	return list[math.floor(self.roll() * #list) + 1]
end

function Events:_turn(id, turn)
	local api = self.api
	local function trait()
		return self.traits.pick(self.config, id, self.roll())
	end
	if id == "meteor" then
		api.drop(self.biomes[(turn - 1) % #self.biomes + 1], trait())
	elseif id == "gold" then
		for _, biome in self.biomes do
			local here = {}
			for _, core in api.cores() do
				if api.biomeOf(core) == biome then
					table.insert(here, core)
				end
			end
			if #here > 0 then
				api.change(self:_any(here), trait())
			end
		end
	else
		local cores = api.cores()
		if #cores > 0 then
			api.change(self:_any(cores), trait())
		end
	end
end

function Events:step(now)
	local event, after = self.clock.at(self.config, now)
	if self.forced then
		if now < self.forced.ends then
			event = self.forced
		else
			self.forced = nil
		end
	end
	local old = self.event
	if old and (not event or event.starts ~= old.starts or event.id ~= old.id) then
		self.event = nil
		self.api.finish()
	end
	if event and not self.event then
		self.event, self.done = event, 0
	end
	self.api.show(event, after)
	if event and event.id ~= "titan" then
		local turns = self:_turns(event.id, now - event.starts)
		if turns > self.done then
			self.done = turns -- missed turns are not made up for
			self:_turn(event.id, turns)
		end
	end
end

return Events
```

- [ ] **Step 5: Run the tests.** Expected: all ok.

### Task 2: The 24 looks as data

**Files:** Create `src/shared/TraitLooks.luau`. Modify `tools/studio.py` (add it like `Traits`, pass it after `Events`). Test: `tests/events.spec.luau`.

**Interfaces:**
- Produces: `TraitLooks.Looks[event] = { color, tiers = { look × 4 } }`; `TraitLooks.get(trait) -> look?` with everything of the lower tiers included;
  `TraitLooks.motion(trait, t) -> CFrame`; `TraitLooks.scale(trait, t) -> number`; `TraitLooks.light(trait, t) -> number` (0 to 1).
- A look: `particles` (the same format as `CoreEffects.Looks`), `orbit`, `spikes`, `wave`, `strike`, `shell`, `beam`, `float`, `body` (a colour for the core's dark parts, or nil).

- [ ] **Step 1: Write the failing tests**

```lua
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
```

- [ ] **Step 2: Run the tests.** Expected: both FAIL.

- [ ] **Step 3: Write `src/shared/TraitLooks.luau`**

```lua
-- How event cores look and move, for each event and tier. Only for looks. Change them here.
-- A tier has everything of the tiers below it, unless it gives its own.
local TraitLooks = {}

local SPARKLE = "rbxasset://textures/particles/sparkles_main.dds"
local SMOKE = "rbxasset://textures/particles/smoke_main.dds"
local FIRE = "rbxasset://textures/particles/fire_main.dds"

-- orbit: n shapes turning round the core. Sizes are parts of the core's height.
--   pulse: seconds in which they fly out and slam back. up: height above the middle.
-- spikes: n points that grow out of the ground and sink back. wave: a ring running over the
-- ground. strike: lightning from the sky. shell: a ball round the core that bursts.
-- every: seconds. beam: pillar height in studs. float: studs above its place.
TraitLooks.Looks = {
	storm = { color = "ffe94a", body = "3a4468", tiers = {
		{ particles = { { at = "body", texture = SPARKLE, rate = 10, life = { 0.2, 0.4 }, speed = { 4, 8 }, size = { 0.8, 0 }, spread = 180, color = "bfe3ff", shine = 1 } } },
		{ particles = { { at = "body", texture = SPARKLE, burst = 14, life = { 0.2, 0.4 }, speed = { 8, 13 }, size = { 1, 0 }, spread = 180, color = "ffe94a", shine = 1 } } },
		{ orbit = { n = 5, shape = "Ball", color = "8d99b8", size = 0.5, radius = 0.45, up = 1.1, turn = 0.15 }, beam = 60, arcs = 2 },
		{ orbit = { n = 9, shape = "Ball", color = "59658a", size = 0.6, radius = 0.9, up = 1.1, turn = 0.6 }, float = 5, strike = { every = 4 }, wave = { every = 4, radius = 26 }, beam = 150 },
	} },
	freeze = { color = "b8f6ff", body = "bfe6f7", tiers = {
		{ particles = { { at = "bottom", texture = SMOKE, rate = 5, life = { 1.5, 2.5 }, speed = { 0.5, 1 }, size = { 1.5, 4 }, spread = 80, color = "d8f3ff", clear = 0.6 } } },
		{ particles = { { at = "body", texture = SPARKLE, rate = 8, life = { 0.8, 1.4 }, speed = { 0.5, 1 }, size = { 0.7, 0 }, spread = 180, color = "ffffff", fall = -3 } } },
		{ spikes = { n = 7, radius = 1.1, height = 1.1, every = 5 }, beam = 60 },
		{ spikes = { n = 11, radius = 1.5, height = 1.7, every = 6 }, shell = { every = 6, color = "cfefff", clear = 0.45 }, wave = { every = 6, radius = 30 }, float = 4, beam = 150,
			particles = { { at = "body", texture = SPARKLE, rate = 40, life = { 2, 3 }, speed = { 5, 8 }, size = { 0.6, 0.2 }, spread = 180, color = "ffffff" } } },
	} },
	dark = { color = "3dffd2", body = "15121d", tiers = {
		{ particles = { { at = "body", texture = SPARKLE, rate = 5, life = { 0.5, 1 }, speed = { 0, 0.5 }, size = { 1, 0 }, spread = 180, color = "3dffd2", shine = 1 } } },
		{ particles = { { at = "arms", texture = SPARKLE, rate = 14, life = { 0.5, 0.8 }, speed = { 0, 0.1 }, size = { 0.9, 0 }, spread = 180, color = "ff3df0", shine = 1 } } },
		{ orbit = { n = 4, shape = "Block", color = "3dffd2", glow = true, size = 0.22, radius = 1.2, up = 0, turn = -0.5 }, beam = 60 },
		{ orbit = { n = 14, shape = "Block", color = "ff8a3d", glow = true, size = 0.26, radius = 1.4, up = 0, turn = 0.9 }, shell = { every = 5, color = "050308", clear = 0 }, wave = { every = 5, radius = 34 }, float = 4, beam = 170,
			particles = { { at = "body", texture = SPARKLE, rate = 40, life = { 0.6, 0.9 }, speed = { 5, 7 }, size = { 1, 0.1 }, spread = 0, inward = true, color = "b06bff" } } },
	} },
	gold = { color = "ffd54a", body = "e0a020", tiers = {
		{ particles = { { at = "body", texture = SPARKLE, rate = 5, life = { 0.5, 0.9 }, speed = { 0, 0.4 }, size = { 1.4, 0 }, spread = 180, color = "fff2a6", shine = 1 } } },
		{ particles = { { at = "body", texture = SPARKLE, rate = 12, life = { 0.8, 1.2 }, speed = { 2, 4 }, size = { 0.8, 0 }, spread = 180, color = "ffd54a", fall = -8 } } },
		{ orbit = { n = 6, shape = "Coin", color = "ffc21a", size = 0.28, radius = 1.15, up = 0.1, turn = 0.35 }, beam = 70 },
		{ orbit = { n = 12, shape = "Coin", color = "ffc21a", size = 0.34, radius = 1.4, up = 0.1, turn = 0.6, pulse = 5 }, wave = { every = 2.5, radius = 26 }, float = 5, beam = 180,
			particles = { { at = "bottom", texture = SPARKLE, rate = 45, life = { 1, 1.5 }, speed = { 14, 20 }, size = { 1, 0.3 }, spread = 14, color = "ffd54a", fall = -30 } } },
	} },
	meteor = { color = "ff8a24", body = "3b2b2a", tiers = {
		{ particles = { { at = "top", texture = SMOKE, rate = 6, life = { 1, 2 }, speed = { 2, 4 }, size = { 0.8, 3 }, spread = 15, color = "4a403c", clear = 0.35, dull = true } } },
		{ particles = { { at = "body", texture = FIRE, rate = 16, life = { 0.4, 0.7 }, speed = { 2, 4 }, size = { 1.4, 0.2 }, spread = 30, shine = 1 } } },
		{ orbit = { n = 6, shape = "Rock", color = "4a3734", size = 0.3, radius = 1.1, up = 0, turn = 0.3 }, beam = 60,
			particles = { { at = "bottom", texture = FIRE, rate = 10, life = { 0.5, 0.9 }, speed = { 1, 2 }, size = { 1, 0.2 }, spread = 40, down = true, fall = -12, shine = 1 } } },
		{ orbit = { n = 14, shape = "Rock", color = "2e2224", size = 0.42, radius = 1.6, up = 0, turn = 0.25, pulse = 4 }, wave = { every = 4, radius = 30 }, float = 5, beam = 170 },
	} },
	titan = { color = "ff3b30", body = "2d3040", tiers = {
		{ particles = { { at = "body", texture = SPARKLE, rate = 6, life = { 0.6, 1 }, speed = { 1, 2 }, size = { 0.9, 0 }, spread = 180, color = "ff3b30", shine = 1 } } },
		{ particles = { { at = "body", texture = SPARKLE, burst = 12, life = { 0.4, 0.7 }, speed = { 5, 8 }, size = { 1, 0 }, spread = 180, color = "ff3b30", shine = 1 } } },
		{ wave = { every = 1.5, radius = 18 }, beam = 70 },
		{ wave = { every = 1.5, radius = 32 }, orbit = { n = 2, shape = "Block", color = "ff3b30", glow = true, clear = 0.5, size = 1.1, radius = 1.8, up = 0, turn = 0.1, pulse = 1.5 }, float = 6, beam = 220 },
	} },
}

local function split(trait)
	local id, tier = string.match(trait or "", "^(%a+)(%d)$")
	return TraitLooks.Looks[id or ""], tonumber(tier), id
end

local made = {}
function TraitLooks.get(trait)
	if made[trait or ""] then
		return made[trait]
	end
	local event, tier = split(trait)
	if not event or not event.tiers[tier] then
		return nil
	end
	local look = { color = event.color, body = event.body, particles = {} }
	for i = 1, tier do
		for key, value in event.tiers[i] do
			if key == "particles" then
				for _, spec in value do
					table.insert(look.particles, spec)
				end
			else
				look[key] = value
			end
		end
	end
	made[trait] = look
	return look
end

-- A bump from 0 to 1 and back, between two parts of a loop
local function bump(u, from, to)
	return if u > from and u < to then math.sin(math.pi * (u - from) / (to - from)) else 0
end

local MOVE = {
	-- Trembles; from tier 2 it jumps every 2 seconds
	storm = function(t, tier)
		local shake = 0.06 * tier
		local jump = if tier > 1 then bump(t / 2 % 1, 0, 0.25) * 2 else 0
		return CFrame.new(shake * math.sin(t * 41), jump, shake * math.sin(t * 37)) * CFrame.Angles(0, t * 0.5, 0)
	end,
	-- Turns slowly; from tier 2 it stops for a moment and shivers
	freeze = function(t, tier)
		local u = t / 5 % 1
		local turned = if tier > 1 then math.floor(t / 5) + math.min(u / 0.7, 1) else t / 5
		local shiver = if tier > 1 and u > 0.7 then 0.05 * math.sin(t * 50) else 0
		return CFrame.new(shiver, 0, 0) * CFrame.Angles(0, turned * math.pi / 2, 0)
	end,
	-- Quick quarter steps
	dark = function(t, tier)
		local step, u = math.floor(t), t % 1
		local q = if tier > 1 then math.min(u / 0.12, 1) else u
		return CFrame.Angles(0, (step + q) * math.pi / 2, 0)
	end,
	-- Like a tossed coin: spins fast, comes down, bounces twice
	gold = function(t, tier)
		if tier == 1 then
			return CFrame.new(0, 0.3 - 0.3 * math.cos(t * 1.8), 0) * CFrame.Angles(0, t, 0)
		end
		local u = t / 3 % 1
		local high = bump(u, 0, 0.6) * 3 + bump(u, 0.6, 0.8) * 0.9 + bump(u, 0.8, 0.92) * 0.35
		return CFrame.new(0, high, 0) * CFrame.Angles(0, (math.floor(t / 3) + 1 - (1 - u) ^ 2) * 4 * math.pi, 0)
	end,
	-- Rocks heavily from side to side
	meteor = function(t, tier)
		local lean = if tier > 1 then 0.16 else 0.05
		return CFrame.Angles(lean * math.sin(t * 2.2), t * 0.2, lean * math.cos(t * 2.2))
	end,
	titan = function(t)
		return CFrame.Angles(0, t * 0.15, 0)
	end,
}

function TraitLooks.motion(trait, t)
	local _, tier, id = split(trait)
	local look = TraitLooks.get(trait)
	if not look then
		return CFrame.identity
	end
	return CFrame.new(0, look.float or 0, 0) * MOVE[id](t, tier)
end

-- Two thumps, then a rest: 0 to 1
local function heart(t)
	local u = t / 1.5 % 1
	return math.max(bump(u, 0, 0.18), 0.7 * bump(u, 0.22, 0.4))
end

-- How much bigger the core is at this moment
function TraitLooks.scale(trait, t)
	local _, tier, id = split(trait)
	if id == "titan" then
		return 1 + 0.06 * (tier + 1) * heart(t)
	elseif id == "meteor" and tier > 1 then
		return 1 + 0.07 * (0.5 + 0.5 * math.sin(t * 3)) * (tier - 1)
	end
	return 1
end

function TraitLooks.light(trait, t)
	local _, _, id = split(trait)
	if id == "storm" then
		return 0.75 + 0.25 * bump(t / 2 % 1, 0, 0.3)
	elseif id == "dark" then
		return if t % 1 < 0.15 then 0.1 else 1 -- out for a moment, once a second
	elseif id == "titan" then
		return 0.45 + 0.55 * heart(t)
	elseif id == "meteor" then
		return 0.8 + 0.2 * math.sin(t * 3)
	end
	return 0.85 + 0.15 * math.sin(t * 1.5)
end

return TraitLooks
```

- [ ] **Step 4: Run the tests.** Expected: all ok.

### Task 3: Event robots in the place

**Files:** Modify `tools/build_robots.py`, `src/client/RobotMotion.client.luau:19-34`, `src/client/RobotRoam.client.luau:29`.

Event robots live in `ServerStorage.EventRobots`, not in `RobotDisplay`: `Main` makes a rarity of everything on display.

- [ ] **Step 1: `build_robots.py`:** before `local home = model:GetPivot()` the script looks for `workspace.RobotDisplay:FindFirstChild(D.id)`. For robots with `"event"` in `robots.json`, pass `info["event"] = True` and the robot's `name`, and find or make the model like this:

```lua
if D.event then
    local S = game:GetService("ServerStorage")
    local folder = S:FindFirstChild("EventRobots") or Instance.new("Folder")
    folder.Name, folder.Parent = "EventRobots", S
    model = folder:FindFirstChild(D.id)
    if not model then
        model = Instance.new("Model")
        model.Name = D.id
        workspace.RobotDisplay:FindFirstChildWhichIsA("Model").NameTag:Clone().Parent = model
        model:SetAttribute("RobotId", D.id)
        model.Parent = folder
    end
    for _, label in model.NameTag:GetChildren() do
        if label:IsA("TextLabel") and label.Position.Y.Scale < 0.25 then label.Text = D.name end
    end
end
```

- [ ] **Step 2: Movement of an event robot.** Its `RobotId` is `thunderam:laser`, its movement is called `thunderam`. In `RobotMotion`, `design`, and in `RobotRoam`, where `Moves` is searched:

```lua
Moves:FindFirstChild((string.match(id, "^[^:]+"))) -- "thunderam:laser" moves like "thunderam"
```

(in `RobotRoam`, `id` is `model:GetAttribute("RobotId")`.)

- [ ] **Step 3:** Run `tools/build_robots.py thunderam frostusk glimmerbat goldoink meteordillo titanling`. Expected: 6 times `ok`. Check with `execute_luau` that `ServerStorage.EventRobots` has 6 models and `Moves` the 6 names.

### Task 4: Connect everything in `Main`

**Files:** Modify `src/server/Main.server.luau`.

**Interfaces:**
- Consumes: `Session:grab(player, rarity, trait)`, `Session:plug(..., eventRoll)`, `Session:traitAt`, `Session:teamTraitAt`, `Session:bonus`, `Events`, `Traits`.
- Produces for the clients: attribute `Trait` on cores and robots; on `ReplicatedStorage.Game` the attributes `EventId`, `EventEnds`, `NextId`, `NextStarts` (server time in seconds).

- [ ] **Step 1: Load the event robots.** After the loop over `RobotDisplay`:

```lua
-- Event robots exist in every rarity, as tall as an average robot of it
local eventRobots = {}
local function heightOf(model)
	local _, size = model:GetBoundingBox()
	return size.Y
end
for _, model in ServerStorage.EventRobots:GetChildren() do
	eventRobots[model.Name] = true
	for rarity, ids in robotsByRarity do
		local total = 0
		for _, id in ids do
			total += heightOf(robotModels[id])
		end
		local copy = model:Clone()
		local times = total / #ids / heightOf(model)
		copy:ScaleTo(copy:GetScale() * times)
		copy.NameTag.StudsOffsetWorldSpace *= times
		copy:SetAttribute("Scale", model:GetAttribute("Scale") * times)
		copy:SetAttribute("RobotId", model.Name .. ":" .. rarity)
		copy:SetAttribute("Rarity", rarity)
		local _, size = copy:GetBoundingBox()
		copy:SetAttribute("Radius", (size.X + size.Z) / 4)
		local from, to = labels(robotModels[ids[1]]).rarity, labels(copy).rarity
		to.Text, to.TextColor3 = from.Text, from.TextColor3
		robotModels[model.Name .. ":" .. rarity] = copy
	end
end
```

and `Session.new(Config, robotsByRarity, landIds, Traits, eventRobots)`.

- [ ] **Step 2: Cores on the road remember what they are.** `spawnCore` gets two more parameters; `onRoad` is new:

```lua
local onRoad = {} -- core -> { biome, spot, rarity, trait, extra }

-- Without a spot and rarity, it makes a new random core.
-- trait: what an event did to it. extra: a meteor, which disappears after the event.
function spawnCore(biome, spot, rarity, trait, extra)
```

In it, after the clone and before `PivotTo`:

```lua
	local info = Traits.get(Config, trait)
	local name = labels(core).name.Text
	if info then
		name = info.name .. " " .. name
		labels(core).name.Text = name
		core:ScaleTo(core:GetScale() * info.size)
		core:SetAttribute("Trait", trait)
	end
```

`addPrompt(handle, "CorePrompt", name, "Grab", 0.4, 12)`; `session:grab(player, rarity, trait)`; `taken[player] = { biome = biome, spot = spot, rarity = rarity, trait = trait, extra = extra }`; `holdCore(player, rarity, trait)`. Before `core:Destroy()` add `onRoad[core] = nil`, and at the end `onRoad[core] = { biome = biome, spot = spot, rarity = rarity, trait = trait, extra = extra }`.

`holdCore(player, rarity, trait)`, after the clone:

```lua
	local info = Traits.get(Config, trait)
	if info then
		core:ScaleTo(core:GetScale() * math.min(info.size, 1.25)) -- the player must see where they run
		core:SetAttribute("Trait", trait)
	end
```

- [ ] **Step 3: Losing and plugging in.** The last line of `loseCore` becomes:

```lua
		local info = Traits.get(Config, from.trait)
		local keeps = info ~= nil and events:running() == info.event
		if keeps or not from.extra then
			spawnCore(from.biome, from.spot, from.rarity, if keeps then from.trait else nil, from.extra)
		end
```

with `local events` declared next to `local spawnCore`. In `plugIn`: pass `random:NextNumber()` a second time for the event robot, and replace the `task.delay` line:

```lua
	if not taken[player].extra then
		task.delay(Config.CoreRespawnSeconds, spawnCore, taken[player].biome)
	end
```

- [ ] **Step 4: Robots show their trait and real income.** `showRobot` gets a last parameter `trait`. The robot is also made again if its trait changed:

```lua
	if robot and (robot:GetAttribute("RobotId") ~= robotId or robot:GetAttribute("Trait") ~= trait) then
```

After `robot:SetAttribute("Level", level)`:

```lua
	robot:SetAttribute("Trait", trait)
	local info = Traits.get(Config, trait)
	labels(robot).name.Text = (if info then info.name .. " " else "") .. nameOf(robotId)
```

In `renderLand` use `local trait = session:traitAt(landId, slot)`, `income * session:bonus(trait)` and pass the trait; for the team `session:teamTraitAt(landId, spot)`. In `askWhichRobot` multiply the income by `session:bonus(session:traitAt(landId, slot))` and put the trait's name before the robot's name.

- [ ] **Step 5: Run the events.** After the first cores are made:

```lua
-- Events

local function setEvent(event, after)
	Shared:SetAttribute("EventId", event and event.id)
	Shared:SetAttribute("EventEnds", event and event.ends)
	Shared:SetAttribute("NextId", after.id)
	Shared:SetAttribute("NextStarts", after.starts)
end

-- Tier 4 is rare, so everyone hears about it
local function announce(biome, trait)
	local info = Traits.get(Config, trait)
	if info.tier == 4 then
		notify:FireAllClients("A " .. info.name .. " core landed in the " .. biome .. "!")
	end
end

events = Events.new(Config, EventClock, Traits, {
	cores = function()
		local list = {}
		for core, info in onRoad do
			if not info.trait then
				table.insert(list, core)
			end
		end
		return list
	end,
	biomeOf = function(core)
		return onRoad[core].biome
	end,
	change = function(core, trait)
		local info = onRoad[core]
		onRoad[core] = nil
		core:Destroy()
		spawnCore(info.biome, info.spot, info.rarity, trait)
		announce(info.biome, trait)
	end,
	drop = function(biome, trait)
		local rarity = Session.pickCore(Config, biome, random:NextNumber(), Config.Events.MeteorRarer)
		spawnCore(biome, nil, rarity, trait, true)
		announce(biome, trait)
	end,
	finish = function()
		for core, info in table.clone(onRoad) do
			if info.trait then
				onRoad[core] = nil
				core:Destroy()
				if not info.extra then
					spawnCore(info.biome, info.spot, info.rarity)
				end
			end
		end
	end,
	show = setEvent,
}, function()
	return random:NextNumber()
end)
```

In the loop at the end of the file, before `session:tick()`:

```lua
	local wanted = RunService:IsStudio() and workspace:GetAttribute("TryEvent")
	if wanted then
		workspace:SetAttribute("TryEvent", nil)
		events:force(wanted, os.time())
	end
	local ok, problem = pcall(events.step, events, os.time())
	if not ok then
		warn("Events: " .. tostring(problem)) -- the game goes on without events
	end
```

- [ ] **Step 6:** Run the tests, then `tools/studio.py sync`. Start Play, set `workspace.TryEvent = "storm"` on the server. Expected: about 18 cores with a `Trait`, all normal again after 3 minutes, no errors in the console.

### Task 5: Show the looks

**Files:** Modify `src/client/CoreEffects.client.luau`.

- [ ] **Step 1: Colours, light and particles.** In `build`, after `local look = ...`: `local trait = TraitLooks.get(core:GetAttribute("Trait"))`. Give every `BasePart` of the core whose name doesn't end in `_Glow` the colour `trait.body`. Loop over `trait.particles` after those of the rarity, with the same code (move the loop body into a local function `addParticles(spec)`). `trait.arcs` adds to `look.arcs`. `trait.beam` replaces `look.beam`, in the colour `trait.color`.

- [ ] **Step 2: Shapes round the core.** Above `build`:

```lua
-- Shapes that belong to the effect. They are made on this device only.
local function shape(kind, color, size, glow, clear)
	local part = Instance.new("Part")
	part.Anchored, part.CanCollide, part.CanTouch, part.CanQuery, part.CastShadow = true, false, false, false, false
	part.Color, part.Transparency = Color3.fromHex(color), clear or 0
	part.Material = if glow then Enum.Material.Neon else Enum.Material.SmoothPlastic
	if kind == "Ball" then
		part.Shape = Enum.PartType.Ball
	elseif kind == "Coin" then
		part.Shape = Enum.PartType.Cylinder
	end
	part.Size = if kind == "Coin" then Vector3.new(size * 0.15, size, size) else Vector3.one * size
	return part
end

-- Returns a function that moves everything. at: middle of the core. ground: the road below it.
local function extras(look, height, folder)
	local steps = {}
	if look.orbit then
		local o, parts = look.orbit, {}
		for i = 1, o.n do
			parts[i] = shape(o.shape, o.color, o.size * height * (0.85 + 0.3 * (i * 0.618 % 1)), o.glow, o.clear)
			parts[i].Parent = folder
		end
		table.insert(steps, function(t, at)
			-- pulse: slowly out, then slams back
			local u = if o.pulse then t / o.pulse % 1 else 1
			local far = if o.pulse then (if u < 0.8 then 0.35 + 0.65 * math.sin(u / 0.8 * math.pi / 2) else 1 - 0.65 * ((u - 0.8) / 0.2) ^ 2) else 1
			for i, part in parts do
				local angle = (t * o.turn + i / o.n) * 2 * math.pi
				local up = height * (o.up + 0.12 * math.sin(t * 1.7 + i * 2))
				part.CFrame = CFrame.new(at) * CFrame.Angles(0, angle, 0) * CFrame.new(o.radius * height * far, up, 0) * CFrame.Angles(0, if o.shape == "Coin" then t * 4 else 0, 0)
			end
		end)
	end
	if look.spikes then
		local s, parts = look.spikes, {}
		for i = 1, s.n do
			parts[i] = shape("Block", look.color, 1, false, 0.2)
			parts[i].Parent = folder
		end
		table.insert(steps, function(t, _, ground)
			local u = t / s.every % 1
			local grown = math.clamp(math.min(u / 0.12, (1 - u) / 0.2), 0, 1)
			for i, part in parts do
				local tall = height * s.height * (0.6 + 0.4 * (i * 0.618 % 1))
				part.Size = Vector3.new(tall * 0.22, tall, tall * 0.22)
				part.CFrame = CFrame.new(ground) * CFrame.Angles(0, i / s.n * 2 * math.pi, 0) * CFrame.new(s.radius * height, tall * (grown - 0.55), 0) * CFrame.Angles(0, 0, -0.35)
			end
		end)
	end
	if look.wave then
		local w = look.wave
		local ring = shape("Coin", look.color, 1, true, 1)
		ring.Parent = folder
		table.insert(steps, function(t, _, ground)
			local u = t / w.every % 1
			local wide = math.max(0.1, w.radius * 2 * math.min(u / 0.6, 1))
			ring.Size = Vector3.new(0.12, wide, wide)
			ring.Transparency = if u < 0.6 then 0.55 + 0.45 * u / 0.6 else 1
			ring.CFrame = CFrame.new(ground + Vector3.yAxis * 0.15) * CFrame.Angles(0, 0, math.pi / 2)
		end)
	end
	if look.strike then
		local bolt = shape("Block", "fffbd0", 1, true, 1)
		bolt.Parent = folder
		table.insert(steps, function(t, at)
			bolt.Transparency = if t % look.strike.every < 0.18 then 0 else 1
			bolt.Size = Vector3.new(0.7, 90, 0.7)
			bolt.CFrame = CFrame.new(at + Vector3.yAxis * 45) * CFrame.Angles(0.04, 0, -0.04)
		end)
	end
	if look.shell then
		local ball = shape("Ball", look.shell.color, 1, false, look.shell.clear)
		ball.Parent = folder
		table.insert(steps, function(t, at)
			-- Closes round the core, then bursts
			local u = t / look.shell.every % 1
			local size = if u < 0.85 then 1.15 * math.min(u / 0.2, 1) else 1.15 + (u - 0.85) * 5
			ball.Size = Vector3.one * math.max(0.05, height * size)
			ball.Transparency = if u < 0.85 then look.shell.clear else look.shell.clear + (1 - look.shell.clear) * (u - 0.85) / 0.15
			ball.CFrame = CFrame.new(at)
		end)
	end
	return function(...)
		for _, step in steps do
			step(...)
		end
	end
end
```

In `build`, for a core with a trait that is not carried: make a `Folder` named `TraitShapes`, parent it to `workspace.CurrentCamera`, and keep it as `state.folder` and `state.move = extras(trait, size.Y, folder)`. Robots and carried cores get no shapes. When the tag is removed, destroy `state.folder`.

- [ ] **Step 3: Movement.** In the loop, for a core with a trait, replace the two lines for brightness and `PivotTo`:

```lua
		state.light.Brightness = 1.3 * TraitLooks.light(state.trait, t)
		if not state.carried then
			local place = state.home * TraitLooks.motion(state.trait, t)
			core:ScaleTo(state.size * TraitLooks.scale(state.trait, t))
			core:PivotTo(place)
			state.move(t, place.Position, state.home.Position - Vector3.yAxis * 2)
		end
```

`state.size = core:GetScale()` is kept in `build`. `core:ScaleTo` only runs when `scale` is not 1. When the core is too far away, parent `state.folder` to nil.

- [ ] **Step 4: Robots with a trait.** Robots are tagged `Robot`. For each one with a `Trait`, add at most the particles of its tier at a third of the rate, a light of range 12 in the trait's colour, and the body colour on its parts that are neither neon nor darker than 0.15. They only run within 90 studs.

- [ ] **Step 5: Look at all 24.** In Play, on the server, put one core of every trait in 6 rows of 4 on the Forest road (a loop over `spawnCore("Forest", spot, "laser", trait)` from the command line is not possible, so set `workspace.TryLooks = true`, which `Main` reads only in Studio). Take one picture per event with `screen_capture`, hold the camera still for a few seconds first. Show the user the pictures and ask.

### Task 6: Weather and the line on screen

**Files:** Create `src/client/EventView.client.luau`. Modify `tools/studio.py` (`FILES`, like `Hud`).

- [ ] **Step 1: Write `EventView.client.luau`**

```lua
-- Shows the event: weather, and a line with its name and time. Only for looks.
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Game")
local SOON = 30 -- seconds before an event when its line stands out

local NAMES = { storm = "Thunderstorm", freeze = "Deep Freeze", dark = "Power Cut", gold = "Gold Rush", meteor = "Meteor Shower", titan = "Titan Attack" }
local SPARKLE, SMOKE = "rbxasset://textures/particles/sparkles_main.dds", "rbxasset://textures/particles/smoke_main.dds"

-- What changes in the sky. tint colours the whole picture a little.
local SKIES = {
	storm = { ClockTime = 17, Brightness = 1.2, tint = Color3.fromRGB(200, 210, 235), fall = { texture = SPARKLE, color = "a9c4e8", rate = 260, speed = 85, size = 0.35, streak = true } },
	freeze = { ClockTime = 9, Brightness = 2.2, tint = Color3.fromRGB(225, 242, 255), fall = { texture = SMOKE, color = "ffffff", rate = 120, speed = 9, size = 0.45 } },
	dark = { ClockTime = 0, Brightness = 0.4, tint = Color3.fromRGB(205, 200, 255) },
	gold = { ClockTime = 17.4, Brightness = 2.4, tint = Color3.fromRGB(255, 236, 190), fall = { texture = SPARKLE, color = "ffd54a", rate = 40, speed = 12, size = 0.5 } },
	meteor = { ClockTime = 18.2, Brightness = 1.4, tint = Color3.fromRGB(255, 205, 185), fall = { texture = SPARKLE, color = "ff8a24", rate = 40, speed = 30, size = 0.6 } },
}

local normal = { ClockTime = Lighting.ClockTime, Brightness = Lighting.Brightness }
local tint = Instance.new("ColorCorrectionEffect")
tint.Parent = Lighting

-- Rain and snow fall from a plate that follows the camera
local plate = Instance.new("Part")
plate.Name, plate.Size, plate.Transparency = "Weather", Vector3.new(110, 1, 110), 1
plate.Anchored, plate.CanCollide, plate.CanTouch, plate.CanQuery = true, false, false, false
plate.Parent = workspace.CurrentCamera
local falling

local function setSky(id)
	local sky = SKIES[id] or normal
	TweenService:Create(Lighting, TweenInfo.new(4), { ClockTime = sky.ClockTime, Brightness = sky.Brightness }):Play()
	TweenService:Create(tint, TweenInfo.new(4), { TintColor = sky.tint or Color3.new(1, 1, 1) }):Play()
	if falling then
		falling.Enabled = false
		game:GetService("Debris"):AddItem(falling, 5)
		falling = nil
	end
	local fall = sky.fall
	if fall then
		falling = Instance.new("ParticleEmitter")
		falling.Texture, falling.Color = fall.texture, ColorSequence.new(Color3.fromHex(fall.color))
		falling.Rate, falling.Speed, falling.Size = fall.rate, NumberRange.new(fall.speed), NumberSequence.new(fall.size)
		falling.Lifetime = NumberRange.new(60 / fall.speed)
		falling.EmissionDirection, falling.LightInfluence = Enum.NormalId.Bottom, 0.3
		if fall.streak then
			falling.Orientation = Enum.ParticleOrientation.VelocityParallel
			falling.Squash = NumberSequence.new(3)
		end
		falling.Parent = plate
	end
end

local gui = Instance.new("ScreenGui")
gui.Name, gui.ResetOnSpawn = "EventLine", false
local line = Instance.new("TextLabel")
line.AnchorPoint, line.Position, line.Size = Vector2.new(0.5, 0), UDim2.new(0.5, 0, 0, 122), UDim2.new(0.7, 0, 0, 22)
line.BackgroundTransparency, line.Font, line.TextScaled = 1, Enum.Font.GothamBold, true
line.TextStrokeTransparency = 0.2
line.Parent = gui
gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")

local function clock(seconds)
	seconds = math.max(0, math.ceil(seconds))
	return string.format("%d:%02d", seconds // 60, seconds % 60)
end

local shown
local function update()
	local now = workspace:GetServerTimeNow()
	local id, after = Shared:GetAttribute("EventId"), Shared:GetAttribute("NextId")
	-- The Titan Attack is shown from part 3 on
	if id == "titan" then
		id = nil
	end
	if id ~= shown then
		shown = id
		setSky(id)
	end
	if id then
		line.Text = NAMES[id] .. ", " .. clock(Shared:GetAttribute("EventEnds") - now) .. " left"
		line.TextColor3 = Color3.fromRGB(255, 226, 92)
	elseif after and after ~= "titan" then
		local left = Shared:GetAttribute("NextStarts") - now
		line.Text = "Next: " .. NAMES[after] .. " in " .. clock(left)
		line.TextColor3 = if left <= SOON then Color3.fromRGB(255, 226, 92) else Color3.fromRGB(210, 215, 225)
	else
		line.Text = ""
	end
end

RunService.RenderStepped:Connect(function()
	plate.CFrame = CFrame.new(workspace.CurrentCamera.CFrame.Position + Vector3.yAxis * 30)
end)
while true do
	update()
	task.wait(0.25)
end
```

- [ ] **Step 2:** `sync`, then try every event with `TryEvent`. Check the console and take a picture of each sky. Check that the sky is normal again afterwards, and the line in the Device Simulator on a phone.

### Task 7: Play it

- [ ] **Step 1:** In one playtest with the console checked: grab an event core and plug it in (name, look, income and level price right); let the event end while carrying one (it keeps its trait); get caught during an event (the core goes back with its trait) and after it (normal); lose a meteor core after the event (gone); put an event robot in the team and back; stop and start Play (traits are still there).
- [ ] **Step 2:** Measure the frame rate with 18 event cores of tier 4 and with 12 event robots on a land. Below 45 on the Mac: halve `orbit.n` and the particle rates.
- [ ] **Step 3:** Run `python3 tools/economy.py` with the new prices in `Config`, and compare with the table in `gameplay.md`.
- [ ] **Step 4:** Update `HANDOFF.md` and `gameplay.md` (events: in game). Tell the other chats Studio is free, and ask the user to save.

## Not in this part

The Titan fight, Titan cores and the Titan's line on screen: part 3. Until then nothing happens at :00.
