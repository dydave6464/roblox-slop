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

**Only the chat under "Asked by" asks the question.** Other chats leave it alone, unless the user brings it up.

| # | Asked by | Question | Proposed |
|---|---|---|---|
| 1 | Events | **Events:** are they to be worth more? Since the big money they only give +7 to 20% (target 35 to 60%) | Yes: rarer cores 5 times as often in events, and every event bonus doubled (x2 becomes x3, Midas x6 becomes x11): +48 to 56% |
| 4 | Robots | **Giants:** 15 of the 24 are not approved yet. They will be sculpted first | Show them sculpted |
| 5 | Nobody, until the user wants to publish | **Name of the game** | Rob a Bot (check again that it is free) |
| 6 | Biomes | **The bright look:** right, less bright, or other studs? | - |
| 7 | Biomes | **Fence:** nicer colours when a plot is upgraded, as in Steal an Egg? | - |
| 8 | Gameplay | **Rare cores say "Ready!"** and wait until the owner opens them. This is in the game, but was never confirmed | Keep it |
| 9 | Nobody, until the user wants to clean up | **Delete unused things?** See the list below. The 54 pictures were never in Git, so that is permanent | Yes |
| 11 | Nobody, until the user asks for a commit | **Set the GitHub no-reply address** as Git's email for this project? It is now a personal one, so every commit must set it by hand | Yes |

### Where each chat stands

Titles of the chats: Events = "Game event ideas and egg design", Robots = "Game robot designs rarity scaling", Gameplay = "Egg hatching
countdown by rarity", Biomes = "Roblox robot walking area layout".

| Chat | In the place | Half done | Next |
|---|---|---|---|
| **Events** (cores chat) | 5 events, one every 10 minutes; 4 tiers; event cores; event robots bigger, with crown, growths and aura; event skins on sculpted robots; Titan removed | Nothing | Question 1, then `Config.Traits` (bonuses), `MeteorRarer` for every event, `tools/economy.py`, tests, `gameplay.md` |
| **Robots** | 50 old robots with new eyes; sculpted Reactosaur; new aura (soft edge of light) on all rare robots | Sculpting all robots by hand (`robots/build/sculpt.py`, `designs_sculpt.py`); Rollalog and Lunawolf are sculpted; the user said yes to these 2 uploads (2026-12-14) | **Start at "CONTINUE HERE" in `docs/handoff/robots.md`:** sculpt the 4 Starcore robots, show them, upload after a yes; then the other 72 in groups |
| **Gameplay** | Hatching with cutscene, white-card screen, big money, wooden sign, biome names, robot sizes | Nothing. The aura moved to the robots chat | After question 1: check all prices. With the new robots: sizes and aura on a full land |
| **Biomes** | Robots walking on the land, 40 biomes in 8 worlds, natural walls, the land with a low fence, the bright look | Nothing | Worlds 2 to 8 are scenery only. Each biome there needs `Config.Biomes`, 5 robots in `Config.BiomeRobots` and a colour in `Places.luau`; waits for the new robots. Never rename a biome: saved cores remember the name. Run `build_look.py` after `build_biomes.py` or `build_lands.py` |
| **Night** (titles "Blender render batch size", then "Open items from handoff file") | Nothing | Design of nests, sleeping guards, day and night, and mutations is approved; the plan for step 1 is written | **Start at "CONTINUE HERE" in `docs/handoff/night.md`:** build step 1 with `docs/superpowers/plans/2026-12-14-nests.md`. It changes `Main`, `Config`, `Session` and `CoreEffects` |

### Never tested by anybody

A real phone, tablet or gamepad; two players at once (also at someone else's sign, or watching a cutscene); several full lands;
converting a real old save to the big money; a tier 3 or 4 event robot hatching
and walking on a land.

### Unused, delete only after the user's yes

In the place: `ServerStorage.OldChargingStation`, `ServerStorage.GuardModels`, `ServerStorage.OldBiomes` (if still there). In the folder: `plots/`,
`guards/`, `tools/build_guards.py`, `map/road.blend1`, and the pictures `biomes/renders/*-road.png`, `*-landmark.png`, `overview-1` to `4.png`.

**Not in Git on purpose:** the pictures above, the preview page (`preview/`), and `blender/blender for roblox.blend`
and `map/road.blend` (they contain a local folder path, and the repository is public). Never use `git add -A`.

### Before publishing

Take the robot, core and event displays by the spawn away (Main copies the robots from `workspace.RobotDisplay`: move them to hidden
storage first), set the maximum players of a server to 6, and check the name.

### How to go on in a new chat

1. Read this page, `CLAUDE.md`, `gameplay.md` and only the topic file you need (table at the top).
2. If other chats are still open, agree with them before using Studio or Blender.
3. Run `~/.local/share/uv/tools/blender-mcp/bin/python -I tools/studio.py test` (needs Studio in Edit mode): 200 tests passed last.
4. Do what the user asks in this chat. Ask only the open questions of your own topic ("Asked by" in the table), never another chat's.
<!-- overview: end -->
