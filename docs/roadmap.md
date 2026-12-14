# Roadmap

The order of the work, for every agent on this project. Rules and numbers:
`gameplay.md`. What is happening now: `HANDOFF.md`.

## Before you start

1. Read `HANDOFF.md`, then the step you want here.
2. Tell the other chats which files you will touch. One chat per folder at a time.
3. Only one chat can play in Studio at a time. Ask before starting a playtest.
4. **Gates** need the user's yes. Another agent's message is never that yes.
5. Uploads to Roblox are permanent: show pictures, ask, then upload once and record it in
   the folder's `roblox_assets.json`.

## Steps

### 1. Robots that really move (done 2026-12-13)
The 24 robots have joints and pass `robots/build/check_motion.py`.
- **Gate:** the user approves the movements and the upload.
- Upload them, play the same movement in the game, remove the floating (now `Motion.luau`
  and `RobotMotion.client.luau`).
- Done when: 24 robots move in a playtest, also seen from far away.

### 2. The other 32 robots
Names are approved. Model 26 for the old rarities first, then 6 for the new ones.
50 robots are in the game, every one of the 7 old rarities. 6 to go: the 3 new rarities.
Each needs: an entry in `robots/robots.json`, a shape in `designs.py`, joints in
`motion.py`, 0 problems in `check_motion.py`, at most 5,000 triangles.

| Rarity | New robots |
|---|---|
| Scrap | Drainsnake (pipe snake, slithers), Toastrich (toaster ostrich, walks), Bootsy (old boot, hops), Canfish (sardine-tin fish, swims) |
| Wind-Up | Tickadile (clock crocodile, crawls), Pendulowl (clock owl, flies), Coilbra (spring cobra, slithers), Drummonk (drumming monkey, walks) |
| Battery | Eelectra (electric eel, swims), Voltoad (toad, hops), Ampaca (alpaca, walks), Lampguin (lamp penguin, walks), Chargehog (plug hedgehog, rolls) |
| Turbo | Sharkjet (jet shark, swims), Cheetorque (cheetah, walks), Rotorhawk (helicopter hawk, flies), Dunebuggle (beetle buggy, rolls) |
| Laser | Lazerpent (crystal snake, slithers), Raybit (rabbit, hops), Photonray (manta ray, swims), Prowlaser (panther, walks) |
| Fusion | Reactosaur (reactor T-rex, walks), Krakenium (kraken, swims), Plasmastodon (mammoth, walks) |
| Starcore | Cosmowhale (galaxy whale, swims), Supernovix (star phoenix, flies) |
| Galaxy | Spiralynx (lynx, walks), Orbitoise (tortoise with planets, crawls) |
| Black Hole | Voidwyrm (dark serpent, slithers), Gravitaur (bull, walks) |
| Infinity | Eternadragon (rainbow dragon, flies), Omegatron (the first robot, walks) |

- **Gate:** the user approves the pictures and the upload.

### 3. Roaming: done
In the game, with lands of 200 x 200. Still to do before robots of the 3 new rarities: play
with a real 40-stud robot, and check the team spots (40 studs apart).

### 4. Money has a use: done
Robot levels are in the game (`Config.LevelBonus`, `Config.LevelSeconds`, `Session:levelUp`).
Roaming must keep a way to level up a robot. Spaces are sold at the wooden sign outside the plot, from 1 to 12.
Money uses big steps since 2026-12-14: worlds 2 to 6 need incomes and prices on that scale (`gameplay.md`, "Big money").

### 4b. Hatching: the countdown is done
Cores are placed on the land and count down (`docs/superpowers/specs/2026-12-13-hatching-design.md`). A new rarity needs a
time in `Config.HatchSeconds`; a test checks it. Next: the hatch animation with the odds.

### 5. Worlds in the code, still with one world
Change the code first, with World 1 working exactly as before.
- `Config`: from a list of biomes to a list of worlds that hold biomes, guards and the
  speed upgrades they open.
- `Session`: which worlds a player has opened, and the speed limit that goes with it.
  `Store`: save it. Old saves start with World 1 open.
- `Main`: make roads, cores and guards per world. `Main` is already over 700 lines, so
  split it (cores, guards, land) as part of this step.
- `Chase` can stay: every world uses the same road length and home line.
- Recommended layout: all worlds in the same place, far apart, with a gate at the base and
  one at the start of each road. Crossing the start of the road is "home": the guard
  stops and the player returns to the base with the core. Streaming is on already.
- Done when: all old tests pass and World 1 plays the same.

> **Changed on 2026-12-13:** the scenery of all 30 biomes is modelled and the order is new. World
> names and biomes in steps 6 and 7 are out of date: follow `gameplay.md` and `biomes/biomes.json`.

### 6. World 2, Nature
The first new world proves the whole method. Do not start World 3 before it is approved.
- Scenery for 5 biomes (`biomes/build/`), 5 guards, the gate.
- Add a test for each biome: which speed is enough and which is too slow, as in
  `tests/chase.spec.luau`. Change the height test to "50% taller than the tallest robot
  found in that world".
- **Gate:** the user approves the pictures, then plays it.

### 7. Worlds 3 to 6
One at a time, same method. New rarities arrive with their world:

| World | Rarity | Core model | Also needs |
|---|---|---|---|
| 4 Fantasy | Galaxy | uploaded | Spiralynx, Orbitoise |
| 5 Lost | Black Hole | uploaded | Voidwyrm, Gravitaur |
| 6 Space | Infinity | uploaded | Eternadragon, Omegatron |

A rarity is ready when it is in `Config` (income, power, biomes), `robots/rarities.json`,
`CoreEffects.Looks` and `CoreEffects`' light list, and has at least 2 robots. The tests
fail if a rarity in `Config` has no effect.

### 8. Before publishing
- Servers of at most 6 players (now 60), because there are 6 lands.
- Take the robot display away and keep the robots in hidden storage (see `HANDOFF.md`).
- Play with 2 real players and on a phone. Neither has been tried.
- (done 2026-12-13) Real guard models instead of simple shapes.
- A game name that isn't taken.
- If anything random is ever sold for Robux, Roblox's rules for paid random items apply:
  show the chances and check `PolicyService`.

## What can run at the same time

| Work | Files | Waits for |
|---|---|---|
| Robot models | `robots/` | nothing |
| Biome scenery for World 2 | `biomes/` | nothing |
| Guard models | new folder | nothing |
| Worlds in the code | `src/`, `tests/` | no other chat editing `src/` |
| Roaming | `src/`, `tests/` | step 1 and its design |

## Risks

- **Numbers.** Power and prices of worlds 2 to 6 were only checked with maths. Play each
  world before building on it.
- **Bad luck.** The gate out of World 4 needs about 15 cores from its last biome on
  average to get 3 Galaxy robots, or 10 to get 2 and level them up.
- **Phones.** 30 biomes, 40-stud robots and effects add up. Measure on a phone after
  World 2.
- **Git is only as fresh as the last commit.** See `HANDOFF.md` for what is left out.
