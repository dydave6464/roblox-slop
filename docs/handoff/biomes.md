# Biomes and land: the 40 biomes, the land and its fence, the bright look, robots walking on the land

Moved out of `HANDOFF.md` on 2026-12-14. START HERE in `HANDOFF.md` wins when something here says something else.

## 40 biomes with natural walls (2026-12-13, in the place, played)

**Decided by the user:** worlds 7 and 8 as scenery, 40 biomes in total; side walls 24 to 30 studs high. **Refused:**
neon lines on built walls. Wanted: a natural look where only the stuff in the walls glows (lava, crystals, moss), and
**only deeper in: "earlier level is basic to see no glows"**. So nothing glows in the scenery of worlds 1 and 2, the first
bits in world 3, light and thin smoke from world 4, then more every world. World Tree took the place of Hologram Grid.

- All uploaded (ids in `biomes/roblox_assets.json`, never again): 40 biomes, `walls` (shared by all), `giants` (new
  faces for the giants of Titan Graveyard and Ancient Ruins).
- Files: `biomes/build/props_beyond.py`, `wall_shapes.py`, `nature.py` (which wall, how much glow), `layout.py`. After a
  change: run `layout.py`, then `tools/build_biomes.py` (10 minutes for all), then `tools/build_look.py` (studs). New shapes need a new upload.
- Players are stopped by invisible boxes (`Walls` in each biome), the rocks are only to look at.
- Played: the whole road at speed 210 in 57 seconds, 60 frames a second in all biomes, no errors. Studio drops to
  15 when its window isn't in front: bring it to the front before measuring.
- **Not checked:** a phone, two players, smoke near cores in worlds 4 and up (no cores there yet).
- The place uses Team Create, so Studio keeps it saved online by itself ("no unsaved changes"); the list of versions doesn't show that.

## Brighter look (2026-12-14, in the place, played)

**Asked and approved by the user:** "redesign the texture of the land, brighter, with Roblox assets if possible, like other games".
Steal an Egg and Grow a Garden use the classic stud texture on bright green, strong light and a blue sky with clouds.

- `tools/build_look.py` sets everything: light, air, colours, clouds, and studs on the 136 parts players walk on. **Run it again after
  `build_biomes.py` or `build_lands.py`**: new ground has no studs. Values are in that file.
- Studs: free store asset 6927295857; the picture inside it is **6927295847**, and only that number works in a `Texture`.
- Colours of pale roads (Candy Land, Sky Islands, Mirror World, Snow, Coral Reef, Moon, Temple of the Gods) are stronger in
  `biomes/biomes.json`. The ground at home is green instead of grey.
- `HatchShow.client.luau` now also dims Ambient, OutdoorAmbient and the Clouds at night and puts them back. Seen in Play
  with a real core too (hatching chat).
- Played: 60 frames a second in 7 places from home to The First Core with Studio in front. Not checked: a phone.
- Before: Brightness 3, Ambient and OutdoorAmbient 70, both Environment scales 1, ClockTime 14.5; Atmosphere 0.3 / 0.25 /
  199 / 106,112,125; no ColorCorrection, no Clouds.

## The land: a simple pen (2026-12-13, in the place, played)

**Chosen by the user:** "simple barn for now just like how steal an egg makes it". In that game a plot is a bright green square
with a fence of posts, two rails and an X, without a building. Ours is the same idea in steel, with two small robots as posts of
the entrance. **Refused:** another shape than the square, furnished homes ("homey"), metal barns with a building.

- `tools/build_lands.py` makes the look from normal parts (294 per land, nothing uploaded). Safe to run again. `Floor` keeps
  its place, saved cores depend on it. The fence is 5 studs high, and so are the invisible `Wall` parts that
  stop players (`map/land_layout.json`): **the user wants players to jump over it.**
- `Roam.Machine` is gone and `Roam.Land.blocks` is empty. Put big things on the land in there. 181 tests pass.
- Played: 9 robots walk inside the fence, walking into the fence stops you, one jump gets you over it (at speed 30 and 96), the entrance is open, 60 frames a second, no errors.
  Not checked: a phone, two players.
- The old charging station is in `ServerStorage.OldChargingStation`; `plots/` has its models. Both are unused.
- Asked the user, no answer yet: nicer fence colours when the plot is upgraded, as in Steal an Egg.
- After `tools/build_lands.py` run `tools/build_look.py`: it puts the studs back on the grass.

## Older notes

- **Biomes, land and look** (biomes chat): everything the user asked is in the place, see "40 biomes", "The land" and "Brighter look".
  Still open for the user: nicer fence colours when the plot is upgraded (asked twice, not answered); whether
  the new look is too bright or the studs should be another size (no answer yet). **No gates:** players can walk into every biome, "its
  up to them to take the risk". The guards in `guards/` are never used again.

- **Biomes:** thin sides with a wall. Water and lava are decoration.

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
