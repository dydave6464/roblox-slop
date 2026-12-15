# Gameplay

The record of what this game is. Update it whenever a decision changes. The order of
the work and who may build what: `docs/roadmap.md`.

**In one line:** steal Power Cores from the robots that protect them, run home, power them up
into robots, then use your robots to earn money or to fight for you.

Marks: **[in game]** works now. **[approved]** decided, not built yet. **[numbers to
test]** the idea is approved, the numbers are a first version and may change.

## The loop

1. Walk down the road. Cores lie at the side, each with the robot that is inside standing beside it.
2. Take a core: that robot, its **model**, chases you.
3. Get home and place the core on the ground of your land. It counts down and hatches: the robot is yours.
4. It walks around on your land and earns money.
5. Buy speed, spaces and levels, go further for rarer robots.

## Decided

### Robots and rarities
- The robot inside a core is chosen by chance when the core appears, and players see it.
- **[approved]** 56 robots in 10 rarities. 50 robots in 7 rarities are in the game.
- **[in game]** The rarer the robot, the bigger, counted by its longest side.
- **[approved]** Robots keep their full size everywhere. Robots from event cores are bigger, see the tiers of event cores.

| Rarity | Robots now | Robots in the end | Longest side, studs | Income per second | |
|---|---|---|---|---|---|
| Scrap | 10 | 10 | 9 to 11 | 1 | in game |
| Wind-Up | 9 | 9 | 12 to 14 | 10 | in game |
| Battery | 9 | 9 | 15 to 17 | 100 | in game |
| Turbo | 7 | 7 | 18 to 20 | 1K | in game |
| Laser | 6 | 6 | 21 to 23 | 10K | in game |
| Fusion | 5 | 5 | 25 to 28 | 120K | in game |
| Starcore | 4 | 4 | 30 to 34 | 2.5M | in game |
| Galaxy | 0 | 2 | 36 to 39 | 60M | approved |
| Black Hole | 0 | 2 | 42 to 45 | 2B | approved |
| Infinity | 0 | 2 | 48 to 50 | 80B | approved |

- **Aura of rare robots [in game]** (chosen by the user on 2026-12-14, instead of the dragon scales): a soft edge of light round
  the whole body, with a calm wave from tail to head every 4 seconds. Laser pink-red, Fusion purple, Starcore gold, and stronger
  when rarer. An aura never sticks out: it must be one with the robot. Rare robots from an event have both: the look of the
  event, and an edge whose wave has the event's colour.
- **Movement [approved]:** robots move by type instead of floating: walk, crawl, roll,
  slither, hop, fly, swim or spin. Shown on the live page first, then the game.
- **Roaming [in game]:** robots walk around the land in their own way and earn money. Next
  to their owner they stop and show "Level up". Players walk through them.
- **Spaces [in game, numbers to test]:** a new plot has room for **1 robot**, and it can grow to 12 (asked by the user on 2026-12-14).
  Sold at the **wooden sign outside the plot**, beside the entrance, never while holding a core. Spaces 2 to 12 cost $25, $150, $500,
  $2.5K, $5K, $75K, $1M, $5M, $75M, $300M and $3B. A hatching core takes a space too. On a full plot the player
  chooses which robot a new one replaces; they hear "Your plot is full!" when they grab the core. Every robot takes 1 space, giants too.
- **Core effects [in game]:** each core has its own movement. Scrap, Wind-Up, Battery and Turbo cores don't glow: their bright
  parts are plain plastic in the same colour, with no particles (decided by the user on 2026-12-14). Laser and higher may shine
  (bright parts stay Neon), with no light or pillar. Event cores keep their glow at every rarity. A carried core shows less.

### Worlds and biomes
- **[road and scenery in game, cores only in World 1]** 40 biomes of 300 studs on one straight road, in 8 worlds of 5. **No gates:** everybody
  can walk everywhere. How far they go is their own risk, because the models get faster.
- Water and lava are decoration only.

World 1 **[in game, numbers to test]**. 2 cores per biome at a time, at random places on both sides of
the road. Each biome has its own 5 robots. First chance picks the rarity, then one of its robots.

| Biome | Rarities | Robots |
|---|---|---|
| Forest | Scrap 70%, Wind-Up 30% | Rollalog, Snipsnap, Kettlebop; Pendulowl, Snailspring |
| Lake | Wind-Up 65%, Battery 35% | Paddlewick, Tickadile, Springhopper; Jellywatt, Eelectra |
| Swamp | Battery 65%, Turbo 35% | Voltoad, Wattapillar, Chargehog; Moltmole, Stingjet |
| Jungle | Turbo 70%, Laser 30% | Cheetorque, Rotorhawk; Lazerpent, Beamantis, Prowlaser |
| Coral Reef | Laser 81.2%, Fusion 18%, Starcore 0.8% | Photonray, Prismoth; Krakenium, Reactosaur; Cosmowhale |

- A core nobody takes changes after about 60 seconds, never with a player within 60 studs. A new one
  comes 10 seconds after a core is placed on a land, or after 60 more seconds if its player waits at home.
- The other 25 robots are free for later biomes. 25 more biomes with 5 each need 125 robots.

Worlds 2 to 6 **[approved order; rarities, robots and numbers still to decide]**

| World | Biomes |
|---|---|
| 2 Desert and Machines | Desert, Canyon, Junkyard, Power Plant, Neon City |
| 3 Strange Places | Race Track, Clockwork Town, Candy Land, Mushroom Grove, Haunted Woods |
| 4 Lost Places | Pirate Cove, Ancient Ruins, Toxic Wasteland, Snow, Frozen Deep |
| 5 Legends | Crystal Cave, Sky Islands, Volcano, Underworld, Dragon Peak |
| 6 Space | Moon, Red Planet, Asteroid Belt, Nebula, Edge of Time |
| 7 Broken Dimensions | Mirror World, Upside-Down City, World Tree, Storm Realm, Shadow Realm |
| 8 The Beginning of Everything | Titan Graveyard, Temple of the Gods, Heart of the Sun, Event Horizon, The First Core |

Worlds 7 and 8 **[scenery in game since 2026-12-13]**. The First Core is the
end of the road.

**Natural side walls; the further, the better** (asked by the user on 2026-12-13, who refused neon lines on built
walls): 24 to 30 studs high, of rock, sandstone, stone pillars, boulders, roots or cloud. Only the **stuff in
them** glows: lava, water, crystals, moss, mushrooms or ore. **Nothing glows in
worlds 1 and 2**; world 3 has the first bits, world 4 also light and smoke, and in world 8 it is in 9 of 10 pieces
of wall. Cores of Scrap to Turbo still don't glow.

### Models
The **model** is the robot beside a core. It protects the core and is exactly what the player wins.
**[in game, numbers to test]**

| | Scrap | Wind-Up | Battery | Turbo | Laser | Fusion | Starcore |
|---|---|---|---|---|---|---|---|
| Speed | 25 | 30 | 39 | 51 | 64 | 79 | 96 |
| Upgrades to outrun it | 0 | 0 | 3 | 6 | 9 | 12 | 15 |

- It starts 0.6 seconds after the grab, catches from 5 studs and runs at least 95% as fast as the player.
- **Caught:** the player stays where they are. The core and the same model are back in their place.
  The same happens if they die or leave with it.

### Sleeping guards, surprise cores, day and night
**Nests, sleeping guards, egg sizes and looks, day, night and the wall: [in game since 2026-12-14, numbers to test]. Mutated eggs: [approved, not built].**
Replaces Models above: the guard is not what the player wins, and it no longer stands beside every core.

- **The rarest robot of the biome sleeps beside every core** (chosen by the user), to show how good it can get. World 1:
  Pendulowl or Snailspring in the Forest, Jellywatt or Eelectra in the Lake, Moltmole or Stingjet in the Swamp, one of the 3 Laser
  robots in the Jungle, Cosmowhale in the Coral Reef.
- **What is inside is a surprise** until it hatches. The core's shape and colour show its rarity. The chances stay the same.
- **Asleep until somebody steals:** it breathes slowly and Z's rise above its head (asked for by the user on 2026-12-14). Then it wakes, gets up and chases the thief.
- **Not every thief gets chased** (decided by the user on 2026-12-14): the guard chases one thief at a time, the first one. Somebody who
  steals an egg while the awake guard is anywhere in its biome becomes the new target, and the old thief gets away. Once the guard has left its
  biome, others steal free. So friends can lure it away for each other; a player alone is always chased. **[numbers to test]**
- **Egg size is a hint of luck** (approved on 2026-12-14): a bigger egg more often holds a rarer robot of its biome. The total chances stay the same.
- **A robot from a mutated egg earns a random bonus for ever, from x1.1 to at most x3** (decided by the user on 2026-12-14): low ones often,
  above x2.5 in 6% of the eggs, x1.72 on average. Prices stay as they are (measured). **[numbers to test]**
- **5 eggs beside every sleeping guard** (chosen by the user on 2026-12-14). Each egg is small, medium or large by chance, every time again:
  all 5 can be small, some medium between small ones, or one large. No fixed mix.
- **The eggs stand still:** no animation. An "egg" is each of the 7 cores by the spawn in 3 looks, in the colours of that core: the core itself and 2 of the biome shapes that are in the game. No painted egg (refused twice), no upload. Every look can lie in every biome; it is only for looks. Scrap: acorn, mushroom jar. Wind-Up: snail shell, acorn. Battery: mushroom jar, totem. Turbo: snail shell, totem. Laser: clam, mushroom jar. Fusion: clam, acorn. Starcore: totem, snail shell (decided by the user on 2026-12-14). Event cores keep the shape of their biome. Only mutated eggs move, so players notice them.
- **9 minutes of day, 1 minute of night** (the user changed it from 5 and 5 on 2026-12-14, after seeing it). At night all players go back to the lobby, and the
  entrance to the road is closed by the gate: **a plain white wall with a countdown** (chosen by the user).
  The day starts 2 minutes before every event, so an event is never at night. An egg that isn't home at nightfall goes back to its nest; one that is
  home can still be placed. Placing, hatching, levels and the wooden sign work at night. Numbers: `Config.Day`.
- **Every night some cores mutate, at random places on the map, not in every biome** (decided by the user on 2026-12-14).
  This is separate from events and has its own look. **All 5 designs are used in turn** (chosen by the user): Moonstruck,
  Constellation, Night eyes, Night bloom, Nightmare.

- **1 guard with 5 eggs per biome, all guards of a biome at one constant speed, and a bigger egg is a little heavier** (decided by the
  user on 2026-12-14): players feel the difference but never walk.
- **3 eggs mutate per night,** in 3 biomes nobody is told; they can be taken when the wall opens. Who carries an egg at nightfall is warned
  30 seconds before and goes home without it.
- **All numbers:** `docs/superpowers/specs/2026-12-14-nests-and-night-design.md`.

### Hatching [in game, numbers to test]
A core needs time to become a robot: the rarer, the longer (approved by the user on 2026-12-13).

| Scrap | Wind-Up | Battery | Turbo | Laser | Fusion | Starcore | Galaxy | Black Hole | Infinity |
|---|---|---|---|---|---|---|---|---|---|
| 5 s | 15 s | 45 s | 2 min | 5 min | 15 min | 45 min | 1.5 h | 3 h | 6 h |

- The player places the core anywhere on their own land. It can't be moved after that. The time stands above it.
- All cores hatch at the same time. A hatching core earns nothing, can't be levelled up and can't be stolen.
- **The time goes on while the player is offline.** Robots still earn nothing then.
- Event cores take as long as their rarity. A replaced robot leaves at once.
- **Into the sky [in game]** (chosen by the user on 2026-12-13 from 5 designs): Laser, Fusion and Starcore, and every
  event core of tier 3 or 4, wait as "Ready!" until their owner opens them. They earn from that moment. Then a
  cutscene of 5 to 9 seconds: night falls, the core rises, shakes and grows from small to biggest while the
  odds climb ("1 in 2" to "1 in 125"), shrinks to a dot and explodes, and the robot lands. It can be skipped. Other
  players see the core, not the cutscene. The odds are the real ones. Common cores burst and show their odds.
- Prices stayed the same: a level still pays itself back in the same time, and higher prices would slow the start twice.

### Stealing from players [approved, not built]
Everyone has the same free Wrench. A hit makes a carrier drop the core for 10 seconds, anyone can grab
it, and its model chases whoever holds it. **Robots on a land can never be stolen.** No fighting at
home. Players with fewer than 3 robots can't hit or be hit. 3 seconds of protection after a hit.

### Big money [in game, numbers to test]
Asked by the user on 2026-12-14: bigger numbers, like the well-known games, up to T and Qa. Steal an Egg goes from $1 to $40B a
second for one pet, and a rarer one often earns 5 to 10 times more. Steal a Brainrot: $1 to $1B a second, prices up to $1T.

- Each rarity earns at least 10 times the one before (it was 3 to 5). World 1 reaches billions and, after many hours, trillions.
  **Quadrillions (Qa) come with Galaxy, Black Hole and Infinity**, in worlds 4 to 6.
- Every price follows from that: as many seconds of income as before. So upgrading takes about as long as it did.
- **Old saves:** their money is multiplied by what their own robots earn more now, once. Robots, spaces and speed stay.
- Names of numbers: K, M, B, T, Qa, Qi, Sx, Sp, Oc, No, Dc.

### Balance of World 1
`tools/economy.py`, one player who never rests, nobody steals, with hatching, 5 eggs per nest, the night and starting with 1 space.
Measured on 2026-12-14 with a night of 1 minute, 40 runs each (median for times, mean for income; small differences are chance). A player never starts a trip that
is not over before night; hatching, buying and levels go on at night.

| | No events | With events, playing alone | With events, busy server | Playing alone, **no night** |
|---|---|---|---|---|
| 5 spaces after | 3 minutes | 3 minutes | 3 minutes | 3 minutes |
| 8 spaces after | 0.23 hours | 0.24 hours | 0.24 hours | 0.22 hours |
| All 12 spaces after | 1.7 hours | 1.8 hours | 1.8 hours | 1.8 hours |
| Income per second after 1 hour | $2.2M | $1.9M | $1.9M | $1.9M |
| After 2 hours | $11.1M | $9.9M | $12.4M | $12.9M |
| After 5 hours | $41.8M | $46.5M | $43.3M | $46.3M |
| After 10 hours | $57.4M | $59.0M | $59.4M | $58.4M |
| After 20 hours | $57.5M | $60.5M | $62.3M | $60.3M |
| $50M per second after | 5.8 hours | 5.0 hours | 5.4 hours | 5.2 hours |

**What the night does:** almost nothing to the money. A night of 5 minutes, as first designed, slowed the middle of the game: $27.6M after 5 hours instead
of $46.5M, and $50M a second after 8.8 hours instead of 5.0. The user chose 1 minute on 2026-12-14. So the 5 eggs per nest now count in full: before nests a
player had about $24M after 5 hours.

**Prices stay as they are for now** (checked 2026-12-14):
- **Robot levels** cost seconds of the robot's own income, so they pay themselves back as fast as before.
- **Spaces** have fixed prices. All 12 take 1.8 hours, the same as before the nests.
- **Speed up to upgrade 15** is bought in the same time as the spaces. The later upgrades belong to worlds 2 to 6, which have no cores yet.
- **Planned prices of worlds 2 to 6** assume the income at the end of World 1, and that stays about $60M.
- What changed is the way there: from 2 to 10 hours players are richer, about twice as rich after 5. To slow that down, change how often Starcore and Fusion come, not the prices.
- **Events** hardly show in this table now: the differences are as small as chance. Their bonuses are a separate decision.
- Not measured: teams at one nest, mutated eggs, worlds 2 to 6 (the script plays World 1 only), and players who sleep through the night.

Before the new money it was 1.9 hours for all spaces. The big cause of income is how often Starcore and Fusion come; change their
chance first. Fewer cores per biome make players slower. Real players are slower than this.

### Robot levels [in game]
- 5 levels. Each one adds 25% of the first income, so level 5 is twice level 1.
- Hold the second button next to a robot (R on a keyboard). Stars on the name tag show the level.
- The price is 5, 10, 20 and 40 minutes of the robot's first income. Scrap: $300 to
  $2,400. Starcore: $750M to $6B.
- A robot keeps its level in the save. Replacing a robot loses its level,
  and the button says so.

### Land and base
- 6 lands of 200 x 200 studs, 3 on each side of an 80-stud walkway, open towards it
  Look **[in game]**: a green square with a simple steel fence that players can jump over, and two small robots as gate posts (`tools/build_lands.py`).
- Players start in an open area between the lands and the road.

### The look [in game]
Bright, like other popular Roblox games (asked by the user on 2026-12-14): the classic studs on the ground, strong light, clear colours, a
blue sky with white clouds. Every biome keeps its own colours. Made by `tools/build_look.py`.

### The screen [in game]
White cards with icons (chosen by the user on 2026-12-13). Left: money, buy speed, hatching cores (spaces are sold at the wooden sign). A card
fills with green while the player saves. Top: the event with its time, and its biome while it is on. Messages and
instructions are plain text with a dark edge, without a card. Walking into a biome shows its name and its cores
for 3 seconds, not while carrying a core. Little text, and
**no percentages on the screen**. If cores or luck are ever sold for Robux, their odds must be shown before buying.

### Money, speed and saving
- **Speed [in game, numbers to test]:** start at 30 studs a second, 30 upgrades, top speed 210. Each
  upgrade adds more than the one before: 3 at first, 9 at the end. The first 15 ($25 to $2M) reach
  96 and are enough for World 1. The other 15 cost $5M to $1Qa and belong to worlds 2 to 6, 3 per world:
  102, 108, 114 / 121, 128, 135 / 143, 151, 159 / 167, 175, 183 / 192, 201, 210.
- 210 is the limit on purpose: at 250 a player slides 32 studs after stopping, at 210 it is 22.
  The whole road of 9,000 studs takes 43 seconds then.

- **Saving:** money, speed, robots and spaces are kept. A carried core is
  not. Testing in Studio uses separate saves from the real game.

### Events [in game]
Details: `docs/superpowers/specs/2026-12-13-events-design.md`. **[numbers to test]**
- A small event every 10 minutes: Thunderstorm, Deep Freeze, Power Cut, Gold Rush or Meteor
  Shower, on the full hour too. All 5 take turns in a shuffled order, so each comes about every 50
  minutes and never twice in a row. There is no Titan (dropped by the user on 2026-12-13).
- An event happens at a random spot in a random biome. Everyone is told which biome and must
  find it. Its first cores lie there locked, with a 10-second countdown; then players can take
  them for 1 minute.
- **An event shows only on its cores:** no glowing wall and no weather (decided by the user).
- Robots from event cores keep their look forever and earn more. No extra power.
- **Only event cores have a light and a pillar.** Scrap to Turbo cores don't glow; Laser and higher may shine, with no light or pillar.
- No event changes the speed of the models.
- Each event has its own core movement and one robot that only comes from that event. It has
  the rarity of its core, so it earns and fights like other robots of that rarity.

| Event | Event robot | Cores |
|---|---|---|
| Thunderstorm | Thunderam (ram) | 1 every 10 seconds |
| Deep Freeze | Frostusk (walrus) | 1 every 10 seconds |
| Power Cut | Glimmerbat (bat) | 1 every 10 seconds |
| Gold Rush | Goldoink (piggy bank) | 3 at once, and 3 more after 30 seconds |
| Meteor Shower | Meteordillo (armadillo) | 1 every 10 seconds, better chance of the rarer ones |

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

- The better the tier, the better its animation.
- **How a robot changes [in game]:** Overgrown and Giant, with the Aura (glowing edge,
  mist, sparks; chosen by the user on 2026-12-13). It only changes the look, not income or speed.

| | Tier 1 | Tier 2 | Tier 3 | Tier 4 |
|---|---|---|---|---|
| Robot size | normal | x1.2 | x1.4 | x1.6 |
| Skin | some parts | whole body | whole body | whole body |
| Growths on its body | 3 | 6 | 10 | 15 |
| Crown or horns | no | no | yes | yes |

  - Never taller than 50 studs **[approved]**: the limit counts the height. With the new sizes a tier 4
    Starcore robot is up to 54 studs long, but not higher than 50. An Infinity robot would be 64 without it.

- Later: weekend and holiday events.

### Money and events [in game]
Prices follow the money events bring in. Measured with `tools/economy.py`. **[numbers to test]**
- **Levels:** the price is multiplied by the event income too. Level 2 of a Scrap robot costs
  $300, of a Golden one $750. A level pays itself back in the same time.
- **Spaces and speed:** no extra for events. Higher space prices made players slower than without events.

How much events bring in, and what the night does: the tables in "Balance of World 1".

So events are a small bonus, not a shortcut. Real players are slower than these times.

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
