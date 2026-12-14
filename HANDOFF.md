# Handoff

Where the project stands, for picking up work in a new or compacted chat. Keep it
current: update it whenever something is decided, finished or left half done.
This file is public, so no personal details. Rules of the game: `gameplay.md`.

**Keep this page short: every new chat reads it.** Details go in the topic file, not here.

| Working on | Also read |
|---|---|
| Robots, giants, sculpting, aura, movements | `docs/handoff/robots.md` |
| Events, event cores and event robots | `docs/handoff/events.md` |
| Biomes, the land, the bright look | `docs/handoff/biomes.md` |
| Hatching, money, screen, sign, the robot beside a core | `docs/handoff/gameplay.md` |
| Sleeping guards, day and night | `docs/handoff/night.md` |
| Anything in Studio: sync, tests, uploads, playing, admin panel, Git | `docs/handoff/studio.md` |
| Looking up something old (big guards, team fights) | `docs/handoff/archive.md` |

_Last updated: 2026-12-14_

<!-- overview: start -->
## START HERE: all chats on one page (2026-12-14)

This page wins when a topic file says something else. "Not saved yet" in the topic files is from
before: Studio uses Team Create, which keeps the place online. The user should still use File > Save to Roblox.

### Questions waiting for the user

| # | Question | Proposed |
|---|---|---|
| 1 | **Events:** are they to be worth more? Since the big money they only give +7 to 20% (target 35 to 60%) | Yes: rarer cores 5 times as often in events, and every event bonus doubled (x2 becomes x3, Midas x6 becomes x11): +48 to 56% |
| 2 | **Rare robots:** which new aura, realistic and smooth, instead of the hexagon scales? | Page `robots/preview-aura/index.html`, 5 moving designs. Proposed: 1, light between the plates |
| 3 | **Night:** 6 questions, all in `docs/handoff/night.md`: the looks, how many cores mutate, how long the night is, when mutated cores can be taken, what happens to a carried core, how fast the guard runs. Page: https://claude.ai/artifact/49r2EBkPk5TqFPrCoupxGT | Window egg, Moonstruck, Robot mouth; 3 cores; 1 minute of night; after the gate opens; home without it; by rarity |
| 4 | **Giants:** 15 of the 24 are not approved yet. They will be sculpted first | Show them sculpted |
| 5 | **Name of the game** | Rob a Bot (check again that it is free) |
| 6 | **The bright look:** right, less bright, or other studs? | - |
| 7 | **Fence:** nicer colours when a plot is upgraded, as in Steal an Egg? | - |
| 8 | **Rare cores say "Ready!"** and wait until the owner opens them. This is in the game, but was never confirmed | Keep it |
| 9 | **Delete unused things?** See the list below | Yes, after the commit |

### Where each chat stands

Titles of the chats: Events = "Game event ideas and egg design", Robots = "Game robot designs rarity scaling", Gameplay = "Egg hatching
countdown by rarity", Biomes = "Roblox robot walking area layout".

| Chat | In the place | Half done | Next |
|---|---|---|---|
| **Events** (cores chat) | 5 events, one every 10 minutes; 4 tiers; event cores; event robots bigger, with crown, growths and aura; event skins on sculpted robots; Titan removed | Nothing | Question 1, then `Config.Traits` (bonuses), `MeteorRarer` for every event, `tools/economy.py`, tests, `gameplay.md` |
| **Robots** | 50 old robots with new eyes; sculpted Reactosaur as a test | Sculpting all robots by hand (`robots/build/sculpt.py`, `designs_sculpt.py`); new aura | Question 2, then put the aura in (`docs/handoff/robots.md`, New aura); Rollalog and Lunawolf, then about 75 others in groups, shown before each upload |
| **Gameplay** | Hatching with cutscene, white-card screen, big money, wooden sign, biome names, robot sizes, dragon scales (will be replaced) | Nothing. The aura, and its files (`Scales`, `ScaleSpots`, `export_scales.py`, `build_scale.py`, `tests/aura.spec.luau`), moved to the robots chat | After question 1: check all prices. With the new robots: sizes and aura on a full land |
| **Biomes** | Robots walking on the land, 40 biomes in 8 worlds, natural walls, the land with a low fence, the bright look | Nothing | Worlds 2 to 8 are scenery only. Each biome there needs `Config.Biomes`, 5 robots in `Config.BiomeRobots` and a colour in `Places.luau`; waits for the new robots. Never rename a biome: saved cores remember the name. Run `build_look.py` after `build_biomes.py` or `build_lands.py` |
| **Night** (title "Blender render batch size") | Nothing | Sleeping guards, surprise cores, day and night: the looks page `preview/night/`; rules in `gameplay.md` | Question 3, then spec, money, plan, build. Check with events: they start every 10 minutes, and today the robot beside an event core shows what is inside, which is no longer a surprise then |

### Never tested by anybody

A real phone, tablet or gamepad; two players at once (also at someone else's sign, or watching a cutscene); several full lands;
converting a real old save to the big money; a tier 3 or 4 event robot hatching
and walking on a land.

### Unused, delete only after the user's yes

In the place: `ServerStorage.OldChargingStation`, `ServerStorage.GuardModels`, `ServerStorage.OldBiomes` (if still there). In the folder: `plots/`,
`guards/`, `tools/build_guards.py`, `map/road.blend1`, and the pictures `biomes/renders/*-road.png`, `*-landmark.png`, `overview-1` to `4.png`.

**Not in Git on purpose:** the pictures above, the preview pages (`preview/`, `robots/preview-aura/`), and `blender/blender for roblox.blend`
and `map/road.blend` (they contain a local folder path, and the repository is public). Never use `git add -A`.

### Before publishing

Take the robot, core and event displays by the spawn away (Main copies the robots from `workspace.RobotDisplay`: move them to hidden
storage first), set the maximum players of a server to 6, and check the name.

### How to go on in a new chat

1. Read this page, `CLAUDE.md`, `gameplay.md` and only the topic file you need (table at the top).
2. If other chats are still open, agree with them before using Studio or Blender.
3. Run `~/.local/share/uv/tools/blender-mcp/bin/python -I tools/studio.py test` (needs Studio in Edit mode): 199 tests passed last.
4. Ask the user question 1, unless they already answered it.
<!-- overview: end -->
