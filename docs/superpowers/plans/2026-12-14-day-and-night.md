# Day and Night (step 2) Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 5 minutes of day, 5 minutes of night. At night the road is closed by a white wall with a countdown, and everybody on it goes home.

**Architecture:** `DayClock` (shared, only maths) says from the time whether it is day or night, so every server and every screen agrees. The server
(`Main`) refuses grabs at night and sends players home. Each player's own device (`NightView`) shows the light, the wall and the countdown.

**Tech stack:** Luau, Roblox Studio, `tools/studio.py` (tests and sync), Python for the money.

**Spec:** `docs/superpowers/specs/2026-12-14-nests-and-night-design.md`, "Day and night". Step 3 (mutated eggs) is **not** in this plan.

**Status:** started on 2026-12-14, after the user's yes to step 2. Branch `night`, made from `nests`, in the folder `.worktrees/nests`.
Tasks 1 to 4 done, played alone (task 5). Changed while playing, so the files win over the code below: `AT_WALL` is 1 instead of 3 (leaning against the wall
sent players home), the night is 1 minute and the day 9 (the user, after seeing it), a lighter and less blue night, and 5 pixels per stud on the wall (bigger numbers).

## Global constraints

- One round is 10 minutes, the same on every server. The day starts 2 minutes before every event, so an event always falls in the day.
- 30 seconds before night: "Night is coming!" At nightfall everybody past the start of the road is moved to their own land. Who carries an egg there loses it.
- The wall is plain white, without glow, with large dark numbers. It sinks into the ground in the morning.
- Lands, levels, the sign and hatching work at night as by day. The server checks every grab.
- Messages are a few words. No uploads. Saves don't change. No change to `Session.luau`, `Store.luau` or `Hud.client.luau`.
- `src/shared/MutationSpots.luau` is changed by another chat: leave it alone and never commit it. No commits without the user's yes.

## Measured in the place (2026-12-14)

- Home is at z 540 and higher (`HOME_Z`), the road goes down from there. The side walls of the Forest stand at x = -64 and 64 (5 thick), so the entrance is
  much wider than the 80 studs of the road: the wall must be 138 wide.
- On the right, between z 450 and 540, there is no side wall: the robot display stands there until the game is published. A player can walk around the
  wall there. So the server sends home whoever is on the road at night, and not who looks at a display (further than 69 studs from the middle).

---

### Task 1: The clock

**Files:** create `src/shared/DayClock.luau`, `tests/dayclock.spec.luau`; change `src/shared/Config.luau`, `tools/studio.py`.

**Produces:**
- `DayClock.at(config, now) -> { night: boolean, starts: number, ends: number }`
- `DayClock.shift(config, now, night: boolean, left: number) -> number`: seconds to add to `now`, so that so many seconds of the day or night are left
- `DayClock.sky(config, now, hour) -> (hour, dark)`: the hour on the clock of `Lighting` (0 to 24) and how dark it is (0 to 1); `hour`: that of the day
- `DayClock.wall(config, now) -> number`: how far the wall is up (0 to 1)
- `DayClock.leaves(at: Vector3, homeZ, carrying: boolean) -> boolean`: must this player go home at night?
- `DayClock.HalfWidth = 69`

- [x] **Step 1: the numbers.** In `Config.luau`, directly above `-- Events. All times in seconds.`:

```lua
	-- Day and night, in seconds. Together as long as Events.Every, so an event always falls in the day (DayClock).
	-- They decide how fast players get rich: run tools/economy.py after a change.
	Day = {
		DaySeconds = 300,
		NightSeconds = 300,
		BeforeEvent = 120, -- the day starts this long before an event
		WarnSeconds = 30, -- "Night is coming!"
	},

```

- [x] **Step 2: the tests.** `tests/dayclock.spec.luau`:

```lua
return function(Config, DayClock, EventClock)
	local HOUR = 3600 * 490000 -- the start of some hour, and of an event
	local HOME = 540
	local function near(a, b)
		return math.abs(a - b) < 0.01
	end
	return {
		{ "5 minutes of day, then 5 minutes of night", function()
			local nights = 0
			for now = HOUR, HOUR + 599 do
				nights += if DayClock.at(Config, now).night then 1 else 0
			end
			assert(nights == 300, nights)
		end },
		{ "day and night change at the exact second", function()
			assert(DayClock.at(Config, HOUR + 179.9).night == false)
			assert(DayClock.at(Config, HOUR + 180).night == true)
			assert(DayClock.at(Config, HOUR + 479.9).night == true)
			assert(DayClock.at(Config, HOUR + 480).night == false)
		end },
		{ "it says when the day or night started and ends", function()
			local day, night = DayClock.at(Config, HOUR), DayClock.at(Config, HOUR + 200)
			assert(day.starts == HOUR - 120 and day.ends == HOUR + 180)
			assert(night.starts == HOUR + 180 and night.ends == HOUR + 480)
		end },
		{ "a round is as long as the time between two events", function()
			assert(Config.Day.DaySeconds + Config.Day.NightSeconds == Config.Events.Every)
		end },
		{ "an event is always in the day, with its countdown", function()
			for now = HOUR, HOUR + 6000 do
				local event, after = EventClock.at(Config, now)
				if event or after.starts - now <= Config.Events.WarnSeconds then
					assert(not DayClock.at(Config, now).night, "an event at night, second " .. now - HOUR)
				end
			end
		end },
		{ "an admin can choose how much is left of the day or the night", function()
			for _, now in { HOUR, HOUR + 100.5, HOUR + 333, HOUR + 590 } do
				for _, night in { true, false } do
					for _, left in { 10, 35, 299 } do
						local there = now + DayClock.shift(Config, now, night, left)
						local phase = DayClock.at(Config, there)
						assert(phase.night == night and near(phase.ends - there, left), tostring(night) .. " " .. left)
					end
				end
			end
		end },
		{ "the light changes calmly, and never jumps at the border", function()
			local last = select(2, DayClock.sky(Config, HOUR, 13.6))
			for tenth = 1, 6000 do
				local hour, dark = DayClock.sky(Config, HOUR + tenth / 10, 13.6)
				assert(hour >= 0 and hour < 24 and dark >= 0 and dark <= 1)
				assert(math.abs(dark - last) < 0.1, "a jump at " .. tenth / 10)
				last = dark
			end
		end },
		{ "it is fully dark at night and the normal hour by day", function()
			local hour, dark = DayClock.sky(Config, HOUR + 300, 13.6)
			assert(near(hour, 0) and dark == 1)
			hour, dark = DayClock.sky(Config, HOUR, 13.6)
			assert(near(hour, 13.6) and dark == 0)
		end },
		{ "the wall is up all night, and gone by day", function()
			assert(DayClock.wall(Config, HOUR) == 0)
			assert(DayClock.wall(Config, HOUR + 180) == 0, "it starts under the ground")
			assert(DayClock.wall(Config, HOUR + 182) == 1 and DayClock.wall(Config, HOUR + 479.9) == 1)
			local sinking = DayClock.wall(Config, HOUR + 481)
			assert(sinking > 0 and sinking < 1, "it sinks in the morning")
			assert(DayClock.wall(Config, HOUR + 490) == 0)
		end },
		{ "at night nobody stays on the road", function()
			assert(DayClock.leaves(Vector3.new(0, 4, HOME - 1), HOME, false))
			assert(DayClock.leaves(Vector3.new(-60, 4, -800), HOME, false))
			assert(DayClock.leaves(Vector3.new(0, 4, HOME + 1), HOME, false), "where the wall comes up")
			assert(not DayClock.leaves(Vector3.new(0, 4, HOME + 30), HOME, false), "by the spawn")
			assert(not DayClock.leaves(Vector3.new(180, 4, 500), HOME, false), "looking at the robot display")
		end },
		{ "an egg that isn't home yet is lost, also beside the road", function()
			assert(DayClock.leaves(Vector3.new(180, 4, 500), HOME, true))
			assert(not DayClock.leaves(Vector3.new(0, 4, HOME + 30), HOME, true), "home is home")
		end },
	}
end
```

- [x] **Step 3: `tools/studio.py`.** In `FILES`: `"src/shared/DayClock.luau"` (ReplicatedStorage, `Game`, `DayClock`, `ModuleScript`) and
  `"src/client/NightView.client.luau"` (`StarterPlayerScripts`, `None`, `NightView`, `LocalScript`). In the list of `test_code`:
  `("DayClock", "src/shared/DayClock.luau"), ("DayClockSpec", "tests/dayclock.spec.luau")`. Run `DayClockSpec(Config, DayClock, EventClock)` with the same
  block as the other specs.
- [x] **Step 4:** run the tests; the new ones must fail, the 220 old ones pass:
  `~/.local/share/uv/tools/blender-mcp/bin/python -I tools/studio.py test`
- [x] **Step 5: `src/shared/DayClock.luau`:**

```lua
-- Day or night. It only depends on the time, so every server and every screen agrees. Only maths.
local DayClock = {}

DayClock.HalfWidth = 69 -- studs from the middle of the road to the outside of its side walls

local FADE = 4 -- seconds for the light
local RISE, SINK = 1, 3 -- seconds for the wall
local AT_WALL = 3 -- studs: who stands this close in front of it would be inside it

local function smooth(u)
	u = math.clamp(u, 0, 1)
	return u * u * (3 - 2 * u)
end

-- Seconds since the last day started, and how long a day and a night take together
local function since(config, now)
	local length = config.Day.DaySeconds + config.Day.NightSeconds
	return (now + config.Day.BeforeEvent) % length, length
end

-- This day or night: { night, starts, ends }
function DayClock.at(config, now)
	local into, length = since(config, now)
	local day = config.Day.DaySeconds
	local starts = now - into
	if into < day then
		return { night = false, starts = starts, ends = starts + day }
	end
	return { night = true, starts = starts + day, ends = starts + length }
end

-- For testing: how many seconds to add to now, so that so many are left of the day or the night
function DayClock.shift(config, now, night, left)
	local into, length = since(config, now)
	return ((if night then length else config.Day.DaySeconds) - left - into) % length
end

-- The light. hour: what the clock of Lighting says by day. Returns the hour to show, and how dark it is (0 to 1).
-- In the evening the sun goes on to midnight, in the morning from midnight to the hour of the day.
function DayClock.sky(config, now, hour)
	local phase = DayClock.at(config, now)
	local u = smooth((now - phase.starts) / FADE)
	if phase.night then
		return (hour + (24 - hour) * u) % 24, u
	end
	return hour * u, 1 - u
end

-- How far the wall is up: 0 is under the ground, 1 is closed
function DayClock.wall(config, now)
	local phase = DayClock.at(config, now)
	local into = now - phase.starts
	return if phase.night then smooth(into / RISE) else 1 - smooth(into / SINK)
end

-- Must a player who is here go home at night? homeZ: where the road starts.
function DayClock.leaves(at, homeZ, carrying)
	if carrying and at.Z < homeZ then
		return true
	end
	return at.Z < homeZ + AT_WALL and math.abs(at.X) <= DayClock.HalfWidth
end

return DayClock
```

  A player at home with an egg who stands in front of the wall is moved to their land **with** the egg (Task 2).
- [x] **Step 6:** run the tests again: all pass.

### Task 2: The server

**Files:** change `src/server/Main.server.luau`. **Uses:** everything of Task 1. **Produces:** the attribute `DayShift` (number or nil) on `ReplicatedStorage.Game`,
and the admin actions `day(which)` with `"day"`, `"dusk"`, `"night"`, `"dawn"` or `"real"`.

- [x] **Step 1:** `local DayClock = require(Shared:WaitForChild("DayClock"))` under `EventClock`.
- [x] **Step 2:** directly above `-- Nests: the guard that sleeps beside the eggs`:

```lua
-- Day and night. NightView shows the light, the wall and the countdown on every player's own device.

local function dayTime()
	return workspace:GetServerTimeNow() + (Shared:GetAttribute("DayShift") or 0) -- the shift is from the admin panel
end

local function isNight()
	return DayClock.at(Config, dayTime()).night
end

```

- [x] **Step 3:** in `prompt.Triggered` of `spawnCore`, after the check of `gone`, `humanoid` and `isNear`:

```lua
		if isNight() then
			return -- the road is closed
		end
```

- [x] **Step 4:** in `adminWorld.go`, after `if not target or not player.Character then return nil end`:

```lua
	if place ~= "Home" and isNight() then
		return "The road is closed"
	end
```

  and under `adminWorld.event`:

```lua
-- Makes it day or night on this server, until "real" or until the server stops. Events keep their own time.
function adminWorld.day(_player, which)
	local chosen = ({ day = { false, Config.Day.DaySeconds - 1 }, dusk = { false, Config.Day.WarnSeconds + 5 }, night = { true, Config.Day.NightSeconds - 1 }, dawn = { true, 10 } })[which]
	if which ~= "real" and not chosen then
		return nil
	end
	Shared:SetAttribute("DayShift", chosen and DayClock.shift(Config, workspace:GetServerTimeNow(), chosen[1], chosen[2]) or nil)
	return if chosen then (if chosen[1] then "Night" else "Day") else "Real time"
end
```

  `which` comes from the player: `type(which) ~= "string"` returns nil first.
- [x] **Step 5:** in `welcome`, the last message of a player with a land: `if isNight() then "The road opens soon" else "Grab a core on the road!"`.
- [x] **Step 6:** directly above `-- Events` / `local function clockText`:

```lua
-- Nightfall: everybody on the road goes to their own land. An egg that isn't home yet goes back to its nest.
local function sendHome(player)
	local character = player.Character
	local root, humanoid = character and character.PrimaryPart, character and character:FindFirstChildOfClass("Humanoid")
	if not root or not humanoid or humanoid.Health <= 0 or not session.players[player] then
		return
	end
	local carrying = session:carrying(player) ~= nil
	if not DayClock.leaves(root.Position, HOME_Z, carrying) then
		return
	end
	local lost = carrying and root.Position.Z < HOME_Z
	if lost then
		loseCore(player)
		publish(player)
	end
	local landId = session:landOf(player)
	local place = if landId then frames[landId] * CFrame.new(0, 5, -85) else workspace.SpawnLocation.CFrame + Vector3.yAxis * 5
	task.spawn(pcall, player.RequestStreamAroundAsync, player, place.Position)
	character:PivotTo(place)
	root.AssemblyLinearVelocity = Vector3.zero
	notify:FireClient(player, if lost then "Too late! The egg is gone" else "The road is closed")
end

local wasNight, warned
local function watchDay()
	local now = dayTime()
	local phase = DayClock.at(Config, now)
	if wasNight ~= nil and phase.night ~= wasNight then
		notify:FireAllClients(if phase.night then "It's night!" else "The road is open!")
	end
	wasNight = phase.night
	local soon = not phase.night and phase.ends - now <= Config.Day.WarnSeconds
	if soon and not warned then
		notify:FireAllClients("Night is coming!")
	end
	warned = soon
	if phase.night then
		for _, player in Players:GetPlayers() do
			sendHome(player)
		end
	end
end
task.spawn(function()
	while task.wait(0.25) do
		local ok, problem = pcall(watchDay)
		if not ok then
			warn("Day and night: " .. tostring(problem))
		end
	end
end)

```

### Task 3: The screen

**Files:** create `src/client/NightView.client.luau`; change `src/client/HatchShow.client.luau`, `src/client/AdminPanel.client.luau`.

- [x] **Step 1: `NightView.client.luau`:**

```lua
-- Day and night on this player's screen: the light, and the white wall with a countdown that closes the road at night.
-- The times are in DayClock. The server sends players home and refuses grabs by itself (Main), so nothing here decides the game.
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Game")
local Config = require(Shared:WaitForChild("Config"))
local DayClock = require(Shared:WaitForChild("DayClock"))
local Hatch = require(Shared:WaitForChild("Hatch"))
local Ui = require(Shared:WaitForChild("Ui"))
local player = Players.LocalPlayer

local NIGHT = { brightness = 1, ambient = Color3.fromRGB(95, 100, 130), outdoor = Color3.fromRGB(95, 105, 140) } -- dark, but players must see their robots
local HEIGHT, THICK = 30, 2 -- studs

-- The light of the day, as tools/build_look.py made it
local hour, brightness, ambient, outdoor = Lighting.ClockTime, Lighting.Brightness, Lighting.Ambient, Lighting.OutdoorAmbient
local clouds, cover

local base = workspace:WaitForChild("Road"):WaitForChild("Base")
local ground = base.Position + Vector3.new(0, base.Size.Y / 2, -base.Size.Z / 2) -- where the road starts

local wall = Ui.make("Part", nil, {
	Name = "NightWall", Size = Vector3.new(2 * DayClock.HalfWidth, HEIGHT, THICK), Color = Ui.White, Material = Enum.Material.SmoothPlastic,
	Anchored = true, CanCollide = false, CanTouch = false, TopSurface = Enum.SurfaceType.Smooth, BottomSurface = Enum.SurfaceType.Smooth,
})
local face = Ui.make("SurfaceGui", wall, { -- on the side of home
	Face = Enum.NormalId.Back, SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud, PixelsPerStud = 12, MaxDistance = 1000, LightInfluence = 1,
})
local numbers = Ui.make("TextLabel", face, {
	AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(0.5, 0.6), BackgroundTransparency = 1,
	Font = Ui.Font, TextScaled = true, TextColor3 = Ui.Ink, Text = "",
})

local shown -- how dark it was the last time
RunService.RenderStepped:Connect(function()
	local now = workspace:GetServerTimeNow() + (Shared:GetAttribute("DayShift") or 0)

	local up = DayClock.wall(Config, now)
	if up > 0 then
		wall.Position = ground + Vector3.yAxis * (HEIGHT / 2 - (HEIGHT + 1) * (1 - up))
		wall.CanCollide = up == 1 -- not while it moves: it would lift a player who stands on it
		local phase = DayClock.at(Config, now)
		local text = if phase.night then Hatch.clock(phase.ends - now) else "0:00"
		if numbers.Text ~= text then
			numbers.Text = text
		end
	end
	wall.Parent = if up > 0 then workspace else nil

	if player:GetAttribute("Cutscene") then
		shown = nil -- HatchShow has the light now, and puts back what it found
		return
	end
	local clock, dark = DayClock.sky(Config, now, hour)
	if dark == shown then
		return
	end
	shown = dark
	if not clouds then
		clouds = workspace.Terrain:FindFirstChildOfClass("Clouds")
		cover = clouds and clouds.Cover
	end
	Lighting.ClockTime, Lighting.Brightness = clock, brightness + (NIGHT.brightness - brightness) * dark
	Lighting.Ambient, Lighting.OutdoorAmbient = ambient:Lerp(NIGHT.ambient, dark), outdoor:Lerp(NIGHT.outdoor, dark)
	if clouds then
		clouds.Cover = cover * (1 - dark)
	end
end)
```

- [x] **Step 2: `HatchShow`.** At night the hour is 0. Its light goes from the hour to 24, so the sun would fly through a whole day. After
  `local first, clock, light = camera.CFrame, Lighting.ClockTime, Lighting.Brightness` add:

```lua
	if clock < 12 then
		clock += 24 -- it is night already (NightView): stay there, instead of going through a whole day
	end
```

  and in `stop`: `Lighting.ClockTime, Lighting.Brightness = clock % 24, light`. In the early morning (hour 0 to 12 for 2 seconds) this also goes the short way.
- [x] **Step 3: `AdminPanel`,** above `section("Start event")`:

```lua
section("Day and night")
buttons(3, { { "Day", "day", "day" }, { "Night in 35 s", "day", "dusk" }, { "Night", "day", "night" }, { "Day in 10 s", "day", "dawn" }, { "Real time", "day", "real" } })
```

### Task 4: The money

**Files:** change `tools/economy.py`, `gameplay.md`.

- [x] `play(..., night=True)`: reads `DaySeconds`, `NightSeconds` and `BeforeEvent` from `block("Day")`. A player doesn't start a trip that isn't over before night:
  with `clock = (t + BEFORE) % (DAY + NIGHT)`, skip an egg when `night and clock + trip > DAY`. Everything else goes on at night.
- [x] The table gets a column `no night` (`dict(events=True, night=False)`).
- [x] Run `python3 tools/economy.py`. Compare with the spec ("With night": 12 spaces after 1.97 h, $28.6M after 5 h, $60.5M after 20 h). Write the numbers in
  `gameplay.md`, and whether the prices still fit.
- [x] `tools/economy_nests.py` stays until step 3: it has the mutations.

### Task 5: Playing it

- [x] Sync, then Play in Studio with the admin buttons. Check: the warning; nightfall on the road with and without an egg, with the guard behind you, and at home with an
  egg; the wall from the spawn and from a land; not jumping over it; the countdown; hatching, the sign and levels at night; the cutscene at night; the wall
  sinking; stealing in the morning; joining at night; a simulated phone; the output without errors. Put the Studio save back.
- [x] A reviewer reads the whole change. Fix what is found.
- [x] Notes: `gameplay.md`, `docs/roadmap.md`, and in the main folder `HANDOFF.md` (row Night) and `docs/handoff/night.md`.
