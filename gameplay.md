# Gameplay

The record of what this game is. Update it whenever a decision changes. The order of
the work and who may build what: `docs/roadmap.md`.

**In one line:** steal Power Cores from giant guards, run them home, power them up
into robots, then use your robots to earn money or to fight for you.

Marks: **[in game]** works now. **[approved]** decided, not built yet. **[numbers to
test]** the idea is approved, the numbers are a first version and may change.

## The loop

1. Walk down the road into a biome and grab a Power Core.
2. The guard wakes. Your team fights it while you run.
3. Plug the core into a dock at home: it becomes a random robot.
4. Choose for each robot: **earn** on a dock, or **fight** in the team.
5. Buy speed, build a stronger team, go to a further biome.
6. **[approved]** Beat the last guard of a world to open the gate to the next world.

## Decided

### Robots and rarities
- Plugging in a core gives a random robot of that core's rarity. The core never
  shows which robot is inside.
- **[approved]** 56 robots in 10 rarities. 24 robots in 7 rarities are in the game.
- **[approved]** The rarer the robot, the bigger. The heights above 20 studs are for the
  new rarities; the first 7 rarities keep their size.

| Rarity | Robots now | Robots in the end | Tallest, studs | Income per second | Team power | |
|---|---|---|---|---|---|---|
| Scrap | 6 | 10 | 11 | 1 | 5 | in game |
| Wind-Up | 5 | 9 | 14 | 3 | 12 | in game |
| Battery | 4 | 9 | 13 | 10 | 30 | in game |
| Turbo | 3 | 7 | 14 | 30 | 75 | in game |
| Laser | 2 | 6 | 17 | 100 | 200 | in game |
| Fusion | 2 | 5 | 19 | 400 | 600 | in game |
| Starcore | 2 | 4 | 20 | 2,000 | 2,000 | in game |
| Galaxy | 0 | 2 | 26 | 10,000 | 6,000 | approved |
| Black Hole | 0 | 2 | 33 | 50,000 | 20,000 | approved |
| Infinity | 0 | 2 | 40 | 250,000 | 60,000 | approved |

- **Movement [approved]:** robots move by type instead of floating: walk, crawl, roll,
  slither, hop, fly, swim or spin. Shown on the live page first, then the game.
- **Roaming [approved, not built]** (`docs/superpowers/specs/2026-12-13-roaming-design.md`)**:** robots walk, swim or slither around the land
  instead of standing on docks, and the docks go away. A land starts with space for 5
  earning robots; players buy more, up to about 12 **[numbers to test]**. On a full land
  the player chooses which robot a new one replaces.
- **Core effects [in game]:** each core has its own light, particles and movement in its
  glow colour, bigger for rarer cores. A carried core shows less and has no beam.

### Worlds, biomes and guards
- **[approved]** 30 biomes in 6 worlds of 5. Each world is its own straight road, as long
  as today's: 5 biomes of 300 studs, thin scenery strips with a wall behind them.
- **[approved]** Players choose a world at a gate in the base. A world opens after beating
  the last guard of the world before it, which needs a strong enough team.
- Water and lava are decoration only.

World 1, Wild **[in game]**. Top speed 46.

| Biome | Cores | Guard power | Guard speed | Guard height |
|---|---|---|---|---|
| Forest | Scrap, Wind-Up | 10 | 18 | 30 |
| Lake | Wind-Up, Battery | 40 | 22 | 32 |
| Desert | Battery, Turbo | 120 | 28 | 34 |
| Snow | Turbo, Laser | 400 | 36 | 37 |
| Volcano | Laser, Fusion, 1% Starcore | 1,500 | 44 | 40 |

Worlds 2 to 6 **[numbers to test]**. All guards of a world have the same speed. The last
column is the chance of the rarer core, biome by biome.

| World | Biomes | Guard power | Guard speed | Guard height | Cores, and chance of the rarer one |
|---|---|---|---|---|---|
| 2 Nature | Jungle, Swamp, Canyon, Mushroom Grove, Coral Reef | 2,000 / 2,500 / 3,000 / 3,500 / 4,000 | 58 | 40 | Laser + Fusion 30%, 50%; then Fusion + Starcore 3%, 5%, 8% |
| 3 Machine | Junkyard, Clockwork Town, Power Plant, Race Track, Neon City | 4,500 / 5,000 / 5,300 / 5,600 / 6,000 | 66 | 40 | Fusion + Starcore 12%, 16%, 20%, 25%, 30% |
| 4 Fantasy | Candy Land, Crystal Cave, Haunted Woods, Sky Islands, Dragon Peak | 7,000 / 9,000 / 11,000 / 14,000 / 18,000 | 74 | 42 | Starcore + Galaxy 3%, 5%, 8%, 12%, 20% |
| 5 Lost | Pirate Cove, Ancient Ruins, Frozen Deep, Toxic Wasteland, Underworld | 22,000 / 28,000 / 36,000 / 47,000 / 60,000 | 82 | 50 | Galaxy + Black Hole 3%, 5%, 8%, 12%, 20% |
| 6 Space | Moon, Red Planet, Nebula, Asteroid Belt, Edge of Time | 72,000 / 90,000 / 115,000 / 145,000 / 180,000 | 90 | 60 | Black Hole + Infinity 2%, 3%, 5%, 8%, 10% |

Why these numbers:
- The last guard of worlds 3 to 6 is exactly as strong as 3 level 1 robots of the best
  rarity found there. 2 robots at level 3 are enough too. That team is the key to the next world.
- In worlds 2 to 6 the first biome is safe for anyone who just arrived. The deepest cores
  of the last biome can't be reached by speed alone, not even at top speed: they need a
  team. Checked with the same maths as `Chase.luau`.
- World 1 is different: at top speed 46 every guard can be outrun without a team.

- One guard sleeps at the far end of each biome. It wakes 2.5 seconds after a
  core is grabbed and chases that player until they reach home.
- Guards are at least 50% taller than the tallest robot **found in their own world**.
  Simple shapes for now.
- **Getting caught:** the player stays where they are, and the core goes back to
  where it was found. The same happens if they die while carrying it.

### Team and fights
- Each land has 3 team spots (red pads). Hold a button on a docked robot to add it
  to the team, or on a team robot to send it back. A full team swaps out its
  weakest robot. **Team robots earn nothing.**
- A fight takes 3 seconds at most, and the player keeps running.
- Team power at least the guard's: the guard is knocked out, so a safe walk home.
  Weaker: it holds the guard back for a part of the 3 seconds, then the chase starts.
- Robots are never lost or broken. The team can't change while carrying a core.

### Robot levels [in game]
- 5 levels. Each one adds 25% of the first income and power, so level 5 is twice level 1.
- Hold the second button at a dock (R on a keyboard). Stars on the name tag show the level.
- The price is 5, 10, 20 and 40 minutes of the robot's first income. Scrap: $300 to
  $2,400. Starcore: $600K to $4.8M.
- A robot keeps its level in the team and in the save. Replacing a robot loses its level,
  and the button says so.

### Land and base
- 6 lands of 120 x 120 studs, 3 on each side of an 80-stud walkway, open towards
  it (`docs/base-layout.svg`). Design: Charging Station (`plots/`).
- 5 docks each. Plugging into a full dock replaces the robot there; the button
  says so and must be held longer.
- Players start in an open area between the lands and the road.

### Money, speed and saving
- **Speed shop:** start at 16, +2 per upgrade, 15 upgrades, top speed 46, $25 to
  $18,000 ($47,639 for all of them). Dying does not lose speed.
- **More speed [numbers to test]:** each new world adds 3 upgrades of +2. About 5 to 13
  minutes of income each in worlds 3 to 6, with 5 docks full of that world's best robots.

| World | Top speed | Prices |
|---|---|---|
| 2 | 52 | 500K, 1M, 2M |
| 3 | 58 | 3M, 5M, 8M |
| 4 | 64 | 15M, 25M, 40M |
| 5 | 70 | 75M, 125M, 200M |
| 6 | 76 | 375M, 625M, 1B |

- **Saving:** money, speed, docked robots and the team are kept. A carried core is
  not. Testing in Studio uses separate saves from the real game.

## Suggested, not approved yet

Best first.

1. **Combine:** three of the same robot become one shiny, stronger one. Gives duplicates
   a use, which matters more with 56 robots.
2. **Robot Index:** a collection book with a reward for each full rarity.
3. **Promise against bad luck:** after many cores without the rarest one, the next is
   certain. A Starcore in the Volcano takes 100 cores on average.
4. **Offline earnings:** docks earn a little while the player is away.

## Still to decide

- **Game name.** "Steal a Robot" is already used by several Roblox games, and one of
  them has nearly the same idea (grab robot parts from a boss and run them home).
- Whether players can steal robots from each other
