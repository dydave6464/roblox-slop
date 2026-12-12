# Handoff

Where the project stands, for picking up work in a new or compacted chat. Keep it
current: update it whenever something is decided, finished or left half done.
This file is public, so no personal details. Rules of the game: `gameplay.md`.

_Last updated: 2026-12-13_

## Open question: redesign of the runs (not decided, nothing built)

On 2026-12-13 the user said: cores near the entrance make no sense, all cores should be near
the guard, and 1 per biome is enough for now. They also asked for an honest critique of the
whole layout.

**Why it can't just be moved:** a new player has speed 16, no team, and Timberjaw runs at 30.
With the only core next to the guard they are caught in about 2 seconds (worked out, not
played), every time, so they never get a first robot.

**Critique given:** the walk is too long (the Volcano is up to 1,500 studs from home, over 90
seconds each way at speed 16); the guards you walk past do nothing; 1 core for 6 players means
waiting; after the team wins, the walk home is empty; the guard stands on the border of two
biomes instead of protecting something. Good and to keep: the straight road, the themes,
earning or fighting with each robot, and the team stepping in front of the guard.

**Proposal:** safe gate, open run, core on a pedestal, guard asleep right behind it.
- 1 core per biome. Every player can take their own, as every thief already has their own guard.
- The chase ends at the biome's gate, not at home. Reaching it with the core takes you home.
- The gate also takes you back to biomes you have already beaten.
- New players start with 1 Scrap robot in the team, and Timberjaw is weak enough for it. Today
  he has power 10 and a Scrap robot 5, so his power or the start must change.
- A run takes roughly 15 to 30 seconds in every biome. Build the Forest first, let the user
  play it, then decide about the other four.

**Asked, no answer yet:** build it in the Forest first; or the same without gates, still
running all the way home; or something else. **Don't build before the user answers.**

**If yes:** redo guard speeds and powers, prices, `tools/economy.py` and worlds 2 to 6, because
cores come much faster. Events that change or drop several cores on the road (storm, gold,
meteor) need a new design; the events chat knows.

## Waiting for the user

- **Pick a game name.** "Steal a Robot" and "Steal a Core" are taken. Suggested: Rob a Bot
  (favourite), Core Heist, Bot Heist, Grab a Core, Bot Burglars. They didn't show up in Roblox's
  own search, but that search hides small games and the web searches were mostly blocked, so
  check again before publishing. Search without an account:
  `https://apis.roblox.com/search-api/omni-search?searchQuery=<name>&pageType=all&sessionId=1`.
- **Which guard speed is right?** The user tries x 0.75, Normal and x 1.25 in the admin panel at
  the starting speed 16. Then make it the real speed and check the prices again.
- **Save in Studio** with **File > Save to Roblox** (not Publish), after every change to the
  place. The events chat is waiting for the next save before it syncs and plays part 2.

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
  on the road, looks, weather, countdown, event robots, buttons in the admin panel) is written in
  `src/` and 166 tests pass, but it is **not synced to the place and not played yet**:
  `docs/superpowers/plans/2026-12-13-events-road.md`. Order: the user saves,
  `tools/build_robots.py` with the 6 event robots, `tools/studio.py sync`, then play. Then part 3, the Titan fight.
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
- **Solved for now:** the road no longer stays the same once nobody wants its cores, because
  cores move after about 90 seconds (see "Cores move").

## Decisions of the user, and why

All from 2026-12-13.
- **Movements:** no floating. Each robot moves by its type. New looks are shown on the live page
  first and only uploaded after a yes.
- **Team:** 3 spots, team robots fight and don't earn. A fight must be short (2 seconds at most)
  and the player keeps running.
- **Guards:** at least 50% bigger than the tallest robot. They attack the moment a player walks
  off with a core; the team steps in between. "Much faster" was asked at speed 40; at the
  starting speed it still has to be tried.
- **Biomes:** thin sides with a wall. Water and lava are decoration.
- **One Studio window only.** The chats take turns (see `CLAUDE.md`).
- **Admin panel** for testing, only for the owner.
- **Saving the project to Git** was asked in another chat, which commits for everyone. It uses
  the GitHub no-reply address.

## Working in the game

**Admin panel (2026-12-13):** the Admin button or the P key. Only the owner of the game, or
anyone in Studio; the server checks every request. Your speed, money, spaces, robots at any
level on the land or in the team, a core, guard speed, teleport, start over. The numbers are
changed in `src/server/Admin.luau` (tested), the world in `adminWorld` in `Main`. **To add a
button:** a function in `adminWorld` that returns the message, and a `section()` with
`buttons()` in `src/client/AdminPanel.client.luau`. It changes the real save of the owner.

**Guards attack at once (2026-12-13, asked by the user):** they wake when a player walks 2
studs with a core, charge, and the team steps in the way (`MeetStuds`, `FightSeconds` in
`Config`). Even the weakest team holds a guard for half a second (`FightLeast`). Speeds now:
30 / 36 / 42 / 48 / 54, and never slower than 95% of the player's own speed (`GuardKeepsUp`).
Checked in Studio: a win in the Desert, a weak team in the Forest and the Snow, and an escape
at speed 16 from the near part of the Forest with guards twice as fast.

**Cores move (2026-12-13):** a core nobody takes for about 90 seconds (`CoreStaySeconds`) makes
room for a new one elsewhere in its biome, never while a player is within 60 studs. Without it,
fast guards leave the road full of cores nobody can reach, and players stay poor: $1,500 a
second instead of $14,400 after 5 hours in the simulation. Checked: after 2 minutes none of the
30 cores was in its old place.

**The 5 guards (2026-12-13):** Timberjaw, Bulkhead, Sphinxor, Rhinoberg and Cinderlord
replace the blocks. Checked in Studio: all 5 asleep, a won fight in the Forest (wakes,
fights, falls over), a lost one in the Snow (chases at 36 studs a second, catches, sleeps
again). The speeds were raised later, see above. Not checked: Lake, Desert and Volcano awake, phones, two players.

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

1. The user's answer about the redesign (top of this file). It changes what comes after it.
2. Events part 2: save, build, sync and play (the events chat has the next turn in Studio).
   It asked the others not to sync or commit its files until then.
3. The final guard speeds, then prices and worlds 2 to 6.
4. Before publishing: set the maximum players of a server to 6 (now 60).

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
  14 small ones at necks, knees and shoulders, which were looked at and don't show.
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
- Roaming and the movements share a robot: the attribute `Home` (a CFrame: feet, looking at -Z)
  says where it stands, `Moving` = false makes it rest. Don't `PivotTo` a robot on the client.
- Playing the Studio test as a new player: Admin panel, "Start over". Automated playtests change
  the user's Studio save, so put their robots and money back afterwards.
- Every movement must be in the robot's one clip, and loading `robots/build/motion.py` under
  another name breaks it, because `motion_events.py` imports it as `motion`.
- In zsh, `$IDS` is passed as one word. Use `xargs` or an array for lists of ids.
- Screenshots right after moving the camera miss lights and particles. Hold the camera
  still for a few seconds first.
- The Studio-only test save was set back to speed 16 on the user's request. It can be reset in
  the admin panel.
- **Git:** the first version is on `main`; work goes on feature branches. The repository
  is public, so commit with the GitHub no-reply address, not the private email. Still not
  committed: the two `.blend` files (they contain a local folder path).
