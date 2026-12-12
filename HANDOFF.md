# Handoff

Where the project stands, for picking up work in a new or compacted chat. Keep it
current: update it whenever something is decided, finished or left half done.
This file is public, so no personal details. Rules of the game: `gameplay.md`.

_Last updated: 2026-12-13_

## Waiting for the user

- Pick a game name. "Steal a Robot" is taken.
- Say which of the suggestions in `gameplay.md` to build.
- Save in Studio with **File > Save to Roblox** (not Publish).

- The order of the work and the list of 32 new robots are in `docs/roadmap.md`.
- **Cores Galaxy, Black Hole, Infinity:** uploaded on 2026-12-13, ids in
  `cores/roblox_assets.json`. Don't upload them again. Not in the place, `Config` or
  `rarities.json` yet: they have no robots until World 4.
- **50 robots are in the game** with their movements: every robot of the 7 old rarities.
  Checked in Studio: all walk the right way on a land, 60 frames a second on this Mac.
  6 to go, the giants of the 3 new rarities, which can only be found from World 4.
- **Before publishing:** take the robot display by the spawn away. The game copies the
  robots from `workspace.RobotDisplay`, so first move them to hidden storage and change
  `Main`, `tools/build_robots.py` and the admin panel's list.
- **Worlds:** the user approved 6 worlds of 5 biomes with gates. Nothing is built.
  Numbers are in `gameplay.md`.
- The user saved the place with the bigger lands and roaming on 2026-12-13.
- **Prices:** the speed prices of worlds 2 to 6 now assume 12 earning robots and events.
  Work them out again if the maximum of 12 changes.

- **Events:** the user approved the ideas on 2026-12-13: 5 small events (every 10 minutes)
  and an hourly Titan Attack; robots from event cores keep their look and extra income.
  Design approved: `docs/superpowers/specs/2026-12-13-events-design.md` (not committed).
  Approved too: 4 tiers of event cores.
  **Part 1 is done** (`docs/superpowers/plans/2026-12-13-events-rules.md`): `EventClock`,
  `Traits`, `Titan`, and traits in `Session`, `Config` and `Chase`. 144 tests pass in Studio.
  `Main` doesn't use it yet, so nothing of it shows in the game. Part 2 (events
  on the road, looks, countdown) is planned, not started:
  `docs/superpowers/plans/2026-12-13-events-road.md`. Then part 3, the Titan fight.
- **Events never change guards** (decided by the user).
- `tools/economy.py` has its own copy of the chase rule. Change it together with `Chase`, then
  check the money again.
- **6 event robots** are approved and uploaded (ids in `robots/roblox/assets.json`, never
  upload them again): Thunderam, Frostusk, Glimmerbat, Goldoink, Meteordillo, Titanling. Not
  in the place yet. Shapes: `robots/build/designs_events.py`, movements: `motion_events.py`.
- **Prices with events:** decided on 2026-12-13, see "Money and events" in `gameplay.md`.
  `Config.SpacePrices` still has the old last 3 prices: change them, `tests/spaces.spec.luau`
  and the roaming spec when events are built. `tools/economy.py` compares the game with and
  without events (World 1 only; it knows no teams).
- **Found by the simulation:** a new core only appears after one is plugged in. Once nobody
  wants the cores on the road, it stays the same. Events help a little. Not decided.

## Working in the game

**Admin panel (2026-12-13):** the Admin button or the P key. Only the owner of the game, or
anyone in Studio; the server checks every request. Your speed, money, spaces, robots at any
level on the land or in the team, a core, guard speed, teleport, start over. The numbers are
changed in `src/server/Admin.luau` (tested), the world in `adminWorld` in `Main`. **To add a
button:** a function in `adminWorld` that returns the message, and a `section()` with
`buttons()` in `src/client/AdminPanel.client.luau`. It changes the real save of the owner.

**Waiting for the user:** which guard speed is right, tried at the starting speed 16. They
had found the guards slow at their own speed of 40. See "Guard speeds of World 1" in
`gameplay.md`.

**Guards attack at once (2026-12-13, asked by the user):** they wake when a player walks 2
studs with a core, charge, and the team steps in the way (`MeetStuds`, `FightSeconds` in
`Config`). Faster too; the numbers and why are in `gameplay.md`. Checked in Studio: a win in
the Desert, a weak team in the Forest and the Snow. Events no longer change guards.

**The 5 guards (2026-12-13):** Timberjaw, Bulkhead, Sphinxor, Rhinoberg and Cinderlord
replace the blocks. Checked in Studio: all 5 asleep, a won fight in the Forest (wakes,
fights, falls over), a lost one in the Snow (chases at 36 studs a second, catches, sleeps
again). 109 tests pass. Not checked: Lake, Desert and Volcano awake, phones, two players.

**Roaming and bigger lands**, built and played in Studio on 2026-12-13: 6 lands of 200 x
200, one charging machine near the gate, team spots in a row at the back, robots that walk
around, level up and add to team on the robot next to you, buying space 6, sending a robot
back, a new robot from the machine, the list on a full station (cancel and replace), and
all of it kept after a restart. 108 tests pass. 72 of the biggest robots in 6 lands: 50
frames a second on the Mac (59 without them).
- Spec: `docs/superpowers/specs/2026-12-13-roaming-design.md`. Robots keep their full size
  and take 1 space each, giants too. A robot without a step for 10 seconds walks through
  the others (`Roam.luau`).
- Lands: `map/land_layout.json` and `tools/build_lands.py` (safe to run again). Land 1 and 4
  are now nearest to the road. `plots/roblox/place_station.luau` and `docs/base-layout.svg`
  show the old 120 x 120 land.
- Walking happens on each player's device (`RobotRoam`), so players can see a robot in
  different places. Buttons and the list: `RobotMenu`. The server checks every request.
- Not checked: the list on a phone or with a controller, two players, a real 40-stud robot,
  and walking away from the machine while the list is open.
- Screenshots don't show the button bubbles (ProximityPrompts), even when they are there.

**Robots that really move (2026-12-13):** the 24 robots are uploaded with moving parts
(`robots/roblox/assets.json`; never upload these again) and built into the place. The
floating is gone. Checked in Studio: all 24 move on display at 60 frames a second, on docks,
in the team and in a fight; a resting robot stands still; plugging in and replacing still
work. 106 tests pass. Not checked: phones, two players.

Cores, random robots, income, speed shop, saving, guards, 5 biomes with
walls, team spots, team fights, guards 30 to 40 studs tall.

Checked by playing in Studio on 2026-12-13: adding to the team, winning in the
Forest, losing in the Snow (guard held, then caught), plugging in and replacing,
the "docks are full" message, the side wall, team saved across a restart.
64 tests pass.

**Power Core effects** (`src/shared/CoreEffects.luau` has the settings,
`src/client/CoreEffects.client.luau` shows them): each rarity has its own light,
particles and movement. They work on every model tagged "Core". Checked in Studio: all
7 on display, on the road, carried, and sent back after being caught. 88 tests pass now.
Not checked: carrying a Laser core or Starcore by hand (the beam goes off, only in
tests), phones.

**Robot levels:** checked in Studio: an old save, levelling up, joining the team and
going back, a restart. Not checked by hand: the "you need more money" message and the
warning when replacing a levelled robot.

**Not checked:** two players, a phone, walking all the way to the Volcano, moving a
team robot back to a free dock by hand (only in tests).

## Next steps

1. Bigger lands, then roaming (the roaming chat does this). Roaming moves a robot by setting
   its `Home` attribute, and `Moving` = false makes it rest.
2. (done) The 5 real guard robots.
3. Before publishing: set the maximum players of a server to 6 (now 60).

## Robot movements

Reviewed on 2026-12-13 after the user saw parts sliding apart. Legs are now joined
to the body at the hip, bend at the knee and keep their feet on the ground
(`Moves.leg` in `robots/build/motion.py`). After any change to a robot, run
`blender -b --factory-startup --python robots/build/check_motion.py -- [ids]`. It
must report 0 problems: no joints sliding apart, no parts cutting through each
other, nothing below the ground.

The file must hold **one** clip with every part in it; the live page plays only one.
Until 2026-12-13 each part had its own clip, so on the page only one part moved.
`build.py` now fails when that happens. Always check movements on the live page itself,
not only in Blender.

## How things work

- **Scripts:** `src/` is the source. `tools/studio.py sync` copies it into the open
  place, `tools/studio.py test` runs `tests/`. Run both with
  `~/.local/share/uv/tools/blender-mcp/bin/python -I`.
- **Biomes:** `biomes/build/layout.py`, then `biomes/build/build.py` (pictures) and
  `biomes/build/export_roblox.py` (files for Roblox). `tools/build_biomes.py` builds
  them in the open place and is safe to run again.
- **Robots:** shapes in `robots/build/designs.py`, moving parts and movements in
  `robots/build/motion.py`. Rebuild:
  `blender -b --factory-startup --python robots/build/build.py -- [ids]`.
- **Robots in the game:** after a change to a robot, run `robots/build/export_roblox.py -- <ids>`,
  upload `robots/roblox/<id>.glb` once (permanent, so ask first), then
  `tools/build_robots.py <ids>`. A change to the movement only needs the export and
  `build_robots.py`, not an upload. `src/client/RobotMotion.client.luau` plays it, using
  `src/shared/Motion.luau`.
- **Guards:** `guards/guards.json`, shapes in `guards/build/designs.py`, movements in
  `guards/build/motion.py`. Each has two: chasing (`<id>.glb`, red eyes) and sleeping
  (`<id>-sleep.glb`, dark eyes). Rebuild: `blender -b --factory-startup --python
  guards/build/build.py -- [ids]`; `--check` only looks for parts that clash. It still lists
  14 small ones at necks, knees and shoulders, which were looked at and don't show. In the
  All 5 are uploaded (`guards/roblox/assets.json`; never again) and in the game. After a
  change to a movement: `guards/build/export_roblox.py`, then `tools/build_guards.py`, which
  fills `ServerStorage.GuardModels`. The server moves only the invisible root of a guard and
  sets its `State`; `src/client/GuardMotion.client.luau` moves the parts.
- **Uploads** are permanent. Every `roblox_assets.json` lists what is already
  uploaded; never upload those again.
- **Live page:** `python3 -B dashboard/serve.py`.
- **Auto-compact:** `.claude/settings.local.json` compacts at about 85% full. Just
  before that, `tools/handoff_stamp.py` adds the list of changed files below.

## Good to know

- Roblox only shows buttons that are on screen. Automated tests must point the
  camera at a core or dock first, or the key press does nothing.
- Models from `insert_asset` are packages that undo edits: copy the parts into plain
  models instead.
- Screenshots right after moving the camera miss lights and particles. Hold the camera
  still for a few seconds first.
- The Studio-only test save keeps growing with each playtest. The user has not said
  whether to reset it.
- **Git:** the first version is on `main`; work goes on feature branches. The repository
  is public, so commit with the GitHub no-reply address, not the private email. Still not
  committed: the two `.blend` files (they contain a local folder path).

<!-- automatic: written just before compacting -->

## Files changed in the 6 hours before 2026-12-13 02:08

- `tools/handoff_stamp.py` (02:08)
- `src/client/Hud.client.luau` (02:06)
- `src/server/Main.server.luau` (02:06)
- `src/server/Session.luau` (02:06)
- `src/server/Chase.luau` (02:06)
- `src/client/RobotIdle.client.luau` (02:06)
- `src/shared/Idle.luau` (02:06)
- `src/shared/Config.luau` (02:06)
- `tools/studio.py` (02:05)
- `tests/team.spec.luau` (02:05)
- `status/tasks.json` (02:05)
- `tools/build_biomes.py` (02:04)
- `biomes/roblox_assets.json` (02:03)
- `biomes/roblox/pieces.json` (02:02)
- `biomes/roblox/volcano.glb` (02:02)
- `biomes/roblox/snow.glb` (02:02)
- `biomes/roblox/desert.glb` (02:02)
- `biomes/roblox/lake.glb` (02:02)
- `biomes/roblox/forest.glb` (02:02)
- `biomes/build/export_roblox.py` (02:02)
- `status/biomes.json` (02:01)
- `biomes/models/volcano.glb` (02:01)
- `biomes/renders/volcano.png` (02:01)
- `biomes/models/snow.glb` (02:01)
- `biomes/renders/snow.png` (02:01)
- `biomes/models/desert.glb` (02:01)
- `biomes/renders/desert.png` (02:01)
- `biomes/models/lake.glb` (02:01)
- `biomes/renders/lake.png` (02:01)
- `biomes/models/forest.glb` (02:01)
- `biomes/renders/forest.png` (02:01)
- `biomes/layout.json` (02:01)
- `biomes/build/build.py` (02:01)
- `biomes/build/layout.py` (02:01)
- `biomes/build/props.py` (02:01)
- `biomes/biomes.json` (02:01)
- `tests/idle.spec.luau` (02:00)
- `dashboard/style.css` (01:55)
- `dashboard/app.js` (01:54)
- `dashboard/index.html` (01:54)
