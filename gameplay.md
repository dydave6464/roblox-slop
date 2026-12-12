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
3. Plug the core into the charging machine at home: it becomes a random robot.
4. Choose for each robot: **earn** by walking around at home, or **fight** in the team.
5. Buy speed, build a stronger team, go to a further biome.
6. **[approved]** Beat the last guard of a world to open the gate to the next world.

## Decided

### Robots and rarities
- Plugging in a core gives a random robot of that core's rarity. The core never
  shows which robot is inside.
- **[approved]** 56 robots in 10 rarities. 37 robots in 7 rarities are in the game.
- **[approved]** The rarer the robot, the bigger. The heights above 20 studs are for the
  new rarities; the first 7 rarities keep their size.
- **[approved]** Robots keep their full size everywhere: roaming at home, in the team and in fights.

| Rarity | Robots now | Robots in the end | Tallest, studs | Income per second | Team power | |
|---|---|---|---|---|---|---|
| Scrap | 10 | 10 | 11 | 1 | 5 | in game |
| Wind-Up | 9 | 9 | 14 | 3 | 12 | in game |
| Battery | 9 | 9 | 13 | 10 | 30 | in game |
| Turbo | 3 | 7 | 14 | 30 | 75 | in game |
| Laser | 2 | 6 | 17 | 100 | 200 | in game |
| Fusion | 2 | 5 | 19 | 400 | 600 | in game |
| Starcore | 2 | 4 | 20 | 2,000 | 2,000 | in game |
| Galaxy | 0 | 2 | 26 | 10,000 | 6,000 | approved |
| Black Hole | 0 | 2 | 33 | 50,000 | 20,000 | approved |
| Infinity | 0 | 2 | 40 | 250,000 | 60,000 | approved |

- **Movement [approved]:** robots move by type instead of floating: walk, crawl, roll,
  slither, hop, fly, swim or spin. Shown on the live page first, then the game.
- **Roaming [in game]:** robots walk around the land in their own way and earn money. Next
  to their owner they stop and show "Add to team" and "Level up". Players walk through them.
- **Spaces [in game, numbers to test]:** 5 at the start, up to 12. Spaces 6 to 12 cost $500,
  $2.5K, $10K, $50K, $250K, $1M and $5M, at the charging machine. On a full land the player
  chooses which robot a new one replaces. Every robot takes 1 space, giants too.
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
| Forest | Scrap, Wind-Up | 10 | 30 | 30 |
| Lake | Wind-Up, Battery | 40 | 36 | 32 |
| Desert | Battery, Turbo | 120 | 42 | 34 |
| Snow | Turbo, Laser | 400 | 48 | 37 |
| Volcano | Laser, Fusion, 1% Starcore | 1,500 | 54 | 40 |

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
- In worlds 2 to 6 about three quarters of the first biome is safe for anyone who just
  arrived (it was all of it before guards woke at once; check again when building them). The deepest cores
  of the last biome can't be reached by speed alone, not even at top speed: they need a
  team. Checked with the same maths as `Chase.luau`.
- **Guard speeds of World 1 [numbers to test] (2026-12-13):** 30 / 36 / 42 / 48 / 54, and
  never slower than 95% of the player's own speed, so a guard stays close behind a fast
  player but doesn't catch one who keeps running. The user tests them with the admin panel
  and then decides. Without a team: a new player gets home from the nearest half of the
  Forest; the nearest core needs speed 22 in the Lake, 30 in the Desert, 38 in the Snow and
  46 in the Volcano. The deepest Volcano cores need a team.
- **Cores move:** a core nobody takes for about 90 seconds makes room for a new one, with a
  new rarity, somewhere else in its biome. Never while a player is within 60 studs. Without
  this, cores that are too deep pile up and players get stuck: in the simulation without teams
  income stopped at about $1,500 a second.
- **Measured** (`tools/economy.py`, no teams, with moving cores): slower at first (top speed after
  0.27 hours, was 0.20; $5,000 a second after 1.05 hours, was 0.74), the same from about 5
  hours on. Teams make it faster. No price changed yet: wait for the final speeds. The guard
  speeds and speed prices of worlds 2 to 6 were worked out with the old chase and need a
  new calculation then.

- One guard sleeps at the far end of each biome. It wakes as soon as a player walks 2 studs
  with a core (or after 2.5 seconds of standing still) and charges at that player until
  they reach home.
- Guards are at least 50% taller than the tallest robot **found in their own world**.
  Real robot models (`guards/`): asleep until a core is grabbed, then red eyes.
- **Getting caught:** the player stays where they are, and the core goes back to
  where it was found. The same happens if they die while carrying it.

### Team and fights
- Each land has 3 team spots (red pads) in a row at the back. Hold a button on a walking
  robot to add it to the team, or on a team robot to send it back. A full team swaps out
  its weakest robot. **Team robots earn nothing.**
- The guard charges first. After 20 studs, or sooner when it is close to the player, the
  team jumps between them. A fight takes 2 seconds at most, and the player keeps running.
- Team power at least the guard's: the guard is knocked out, so a safe walk home.
  Weaker: it holds the guard back for a part of the 2 seconds, at least half a second,
  then the guard breaks through and the chase goes on.
- Robots are never lost or broken. The team can't change while carrying a core.

### Robot levels [in game]
- 5 levels. Each one adds 25% of the first income and power, so level 5 is twice level 1.
- Hold the second button next to a robot (R on a keyboard). Stars on the name tag show the level.
- The price is 5, 10, 20 and 40 minutes of the robot's first income. Scrap: $300 to
  $2,400. Starcore: $600K to $4.8M.
- A robot keeps its level in the team and in the save. Replacing a robot loses its level,
  and the button says so.

### Land and base
- 6 lands of 200 x 200 studs, 3 on each side of an 80-stud walkway, open towards it
  (`plots/renders/charging-home-top.png`). Design: Charging Station (`plots/`).
- One charging machine near the entrance turns cores into robots.
- Players start in an open area between the lands and the road.

### Money, speed and saving
- **Speed shop:** start at 16, +2 per upgrade, 15 upgrades, top speed 46, $25 to
  $18,000 ($47,639 for all of them). Dying does not lose speed.
- **More speed [numbers to test]:** each new world adds 3 upgrades of +2. About 5 to 13
  minutes of income each in worlds 3 to 6, with 12 spaces full of that world's best robots
  and the extra income from events.

| World | Top speed | Prices |
|---|---|---|
| 2 | 52 | 1.5M, 3M, 6M |
| 3 | 58 | 9M, 15M, 24M |
| 4 | 64 | 45M, 75M, 120M |
| 5 | 70 | 225M, 375M, 600M |
| 6 | 76 | 1.1B, 1.9B, 3B |

- **Saving:** money, speed, robots, spaces and the team are kept. A carried core is
  not. Testing in Studio uses separate saves from the real game.

### Events [approved, not built]
Details: `docs/superpowers/specs/2026-12-13-events-design.md`. **[numbers to test]**
- A small event every 10 minutes for 3 minutes: Thunderstorm, Deep Freeze, Power Cut, Gold
  Rush, Meteor Shower. Every hour a Titan Attack for 5 minutes.
- Robots from event cores keep their look forever and earn more. No extra power.

- Each event has its own core movement and one robot that only comes from that event. It has
  the rarity of its core, so it earns and fights like other robots of that rarity.

| Event | Event robot | Also |
|---|---|---|
| Thunderstorm | Thunderam (ram) | Lightning changes cores |
| Deep Freeze | Frostusk (walrus) | Snow falls everywhere |
| Power Cut | Glimmerbat (bat) | The sky goes dark |
| Gold Rush | Goldoink (piggy bank) | Only 2 golden cores per biome |
| Meteor Shower | Meteordillo (armadillo) | Extra cores, better chance of the rarer ones |
| Titan Attack | Titanling (small Titan), always | Rarity of your strongest team robot, at most Fusion |

**[approved]** No event changes the guards: their speed and waking stay the same.

**Tiers of event cores [approved]**, next to the normal rarity. The number is the income bonus.

| | Tier 1 | Tier 2 | Tier 3 | Tier 4 |
|---|---|---|---|---|
| Chance | 60% | 25% | 12% | 3% |
| Core size | normal | x1.25 | x1.6 | x2 |
| Event robot inside | 10% | 25% | 50% | always |
| Thunderstorm | Static x1.5 | Charged x2 | Thunder x3 | Tempest x5 |
| Deep Freeze | Frosty x1.25 | Frozen x1.5 | Glacier x2 | Absolute Zero x3 |
| Power Cut | Dim x1.25 | Neon x1.5 | Ultraviolet x2 | Eclipse x3 |
| Gold Rush | Gilded x2 | Golden x2.5 | Treasure x3.5 | Midas x6 |
| Meteor Shower | Ember x1.5 | Molten x2 | Volcanic x3 | Cataclysm x5 |
| Titan Attack | Iron x2.5 | Titan x3 | Colossus x4 | Titan King x6 |

- The better the tier, the better its animation. Only cores grow; robots keep their size.

- Later: weekend and holiday events.

### Money and events [approved, not built]
Prices follow the money events bring in. Measured with `tools/economy.py`. **[numbers to test]**
- **Levels:** the price is multiplied by the event income too. Level 2 of a Scrap robot costs
  $300, of a Golden one $750. A level pays itself back in the same time as now. The other
  side: an event robot meant for the team costs more to level up, for the same power.
- **Spaces:** $500, $2,500, $10K, $50K, $300K, $1.5M, $7.5M. The last 3 were $250K, $1M, $5M.
- **Speed, World 1:** unchanged. Everyone has bought it before events matter.
- **Speed, worlds 2 to 6:** 3 times the first plan, because a land now holds 12 earning robots
  instead of 5 (x2.4) and event robots add about 25%. The table above has the new prices.

World 1, a simulated player who never rests:

| | No events, old prices | Events and new prices, playing alone | The same, busy server |
|---|---|---|---|
| All 12 spaces after | 5.7 hours | 4.5 hours | 4.6 hours |
| Income per second after 5 hours | $15,200 | $23,600 | $22,500 |
| After 20 hours | $39,300 | $45,300 | $45,200 |

So events still make players faster, most of all in the middle of the game. That is meant:
it is the reward for joining in. Real players are slower than these times.

## Suggested, not approved yet

Best first.

1. **Combine:** three of the same robot become one shiny, stronger one. Gives duplicates
   a use, which matters more with 56 robots.
2. **Robot Index:** a collection book with a reward for each full rarity.
3. **Promise against bad luck:** after many cores without the rarest one, the next is
   certain. A Starcore in the Volcano takes 100 cores on average.
4. **Offline earnings:** robots earn a little while the player is away.

## Still to decide

- **Game name.** "Steal a Robot" is already used by several Roblox games, and one of
  them has nearly the same idea (grab robot parts from a boss and run them home).
- Whether players can steal robots from each other
