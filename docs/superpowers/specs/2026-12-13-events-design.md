# Events: design

Status: approved by the user on 2026-12-13, with one change: balance the upgrade prices for the
money events bring in (the part "Money"; the user agreed with the result). The user then asked
for unique event robots and for 4 tiers of event cores, and approved both. Where the rest of this file names one trait per event, such as Charged, that is tier 2.
Nothing is built. All numbers are first versions to test.

## Goal

Something special happens every 10 minutes, so players stay longer and come back.

## Decided with the user

- First version: 5 small events and 1 big event. Weekend and holiday events come later.
- An event gives some cores a special look, called a **trait**. The robot from that core
  keeps the trait forever and earns more. It gets **no extra fighting power**, so guard and
  world numbers stay valid.

## The clock

| | Starts | Lasts |
|---|---|---|
| Small event | every 10 minutes, :00 too | 1 minute (3 at first, changed by the user) |

- The 5 events take turns: all come once in a round of 50 minutes, in a shuffled order. The last
  one of a round is never the first one of the next.
- The order follows from the time (UTC), so every server has the same event and nothing
  needs saving.
- A server that starts during a small event joins it for the time left.

## Small events

Changed by the user on 2026-12-13: an event has its own place, which players must find. This
replaces the first idea, where events changed normal cores all over the road.

1. The place is a random spot in a random biome, never twice in a row in the same one. Everyone
   reads "Thunderstorm in the Snow! Find its cores before they open."
2. The first event cores are there at once, but **locked for 10 seconds**. A plain countdown
   hangs above them. Grabbing too early only says how long it still takes.
3. Then they are open for 1 minute. Event cores appear within 26 studs of that spot and nowhere
   else, with the rarities of that biome. Taking one wakes that biome's guard, like every core.
4. At the end the cores left there disappear.

**An event shows only on its cores** (decided by the user): no glowing wall, no circle on the
ground around them, no weather. The first version had a wall and weather. The weather still
exists, switched off: `WEATHER` in `EventView`.

| Event | Cores | Weather, switched off |
|---|---|---|
| Thunderstorm, Deep Freeze, Power Cut | 1 every 10 seconds | Rain; snow; night |
| Gold Rush | 3 at the opening, 3 after 30 seconds | Golden light |
| Meteor Shower | 1 every 10 seconds, double weight for every rarity except the biome's first | Red sky |

- At most 4 cores lie there, on both sides of a 120-stud stretch; a Gold Rush brings 3 at a time. Normal cores stay where they are.
- **Only event cores glow** (decided by the user): normal cores have no light and no pillar.
  Switch: `CoreEffects.NormalGlow`.
- The place stays out of the last 80 studs before the guard.
- A core somebody carries keeps its trait when the event ends. A lost event core goes back while
  its event runs, and otherwise disappears.
- No event changes the guards (decided by the user on 2026-12-13).
- The admin panel starts each event, at a random place and with the same 10 seconds.

## Titan Attack: dropped

The user dropped the Titan on 2026-12-13. This part is only kept as a record; don't build it.

1. At :00 a 60-stud Titan appears at the far end of the Forest. In 60 seconds it walks to
   60 studs before the home line and stops there. Players and robots can walk through it.
2. A player joins by coming within 100 studs, with a land, at least 1 team robot, and no
   core in their hands. Joining is open for the first 2 minutes. Their team appears beside
   the Titan; their team spots at home are empty meanwhile.
3. Each player who joins adds 90 health. Their team takes away 1 health per second while
   the player is within 100 studs. So strong and new players count the same, and the fight
   takes about 90 seconds with 1 player or with 6.
4. Every 12 seconds the Titan stomps. A red circle shows the place for 2 seconds. Anyone
   still inside is not hurt, but their team stops fighting for 5 seconds.
5. Leaving the game, grabbing a core, or staying away for 15 seconds ends a player's part
   and takes their unfinished health away too. One player can't spoil it for the others.
6. **Titan beaten:** everyone still taking part gets a **Titan core** (x3) in their hands,
   without a chase. Its rarity is that of their strongest team robot, at most Fusion.
7. **Time is up:** the Titan walks away. Nobody loses anything.

- While taking part, a player can't change their team, level up or buy spaces.
- Dying with a Titan core loses it, so nobody is forced to replace a good robot.
- A server that starts after the joining time skips the Titan that hour.

## Money

Measured with `tools/economy.py`: 40 simulated players of 20 hours in World 1, with arenas.

| Change | Why |
|---|---|
| Level-up price is multiplied by the trait (Golden Scrap level 2: $750, not $300) | A level of an event robot also earns more, so it pays itself back in the same time as now |
| Space prices stay $250K, $1M, $5M for the last 3 | First raised, then put back: with arenas events bring in much less |
| Speed prices of worlds 2 to 6 are 3 times higher | 12 earning robots instead of 5 (x2.4), and event robots on a land (about x1.15) |

After 5 hours a player earns $16,800 per second alone and $14,300 on a busy server (no events:
$14,600). Measure again with the runs redesign. The very best robot, a level 5 Midas Starcore,
earns $24,000 per second.

## Looks

The trait is added on top of the normal core. The glowing part keeps its rarity colour and
the name tag still shows the rarity, with the trait in front: "Golden Laser Core".

| Trait | Core | Robot |
|---|---|---|
| Charged | Blue sparks, small bolts | Sparks now and then |
| Frozen | Pale blue tint, cold mist | Pale blue tint, light mist |
| Neon | Nearly black body, strong glow | The same |
| Golden | Shiny gold body, coins circling it | Gold body, a few sparkles |
| Molten | Dark rock body, embers | Dark body, a few embers |
| Titan | Dark metal body, red glow ring | Dark metal body, red sparks |

- These looks are made with colours, lights and particles, so nothing is uploaded for them.
- Robots show less than cores, because up to 12 stand on one land. Far away, particles stop.
- Lightning and lights never flash more than 3 times a second.
- The Titan is made of simple shapes, like the guards. A real model comes with theirs.

## Tiers

Every event core has a tier from 1 to 4, next to its normal rarity. A higher tier is rarer,
bigger, moves better and earns more.

| | Tier 1 | Tier 2 | Tier 3 | Tier 4 |
|---|---|---|---|---|
| Chance | 60% | 25% | 12% | 3% |
| Core size | normal | x1.25 | x1.6 | x2 |
| Event robot inside | 10% | 25% | 50% | always |
| Thunderstorm | Static x1.5 | Charged x2 | Thunder x3 | **Tempest x5** |
| Deep Freeze | Frosty x1.25 | Frozen x1.5 | Glacier x2 | **Absolute Zero x3** |
| Power Cut | Dim x1.25 | Neon x1.5 | Ultraviolet x2 | **Eclipse x3** |
| Gold Rush | Gilded x2 | Golden x2.5 | Treasure x3.5 | **Midas x6** |
| Meteor Shower | Ember x1.5 | Molten x2 | Volcanic x3 | **Cataclysm x5** |
| Titan Attack | Iron x2.5 | Titan x3 | Colossus x4 | **Titan King x6** |

### Movement and effects per tier

Each tier keeps the effects of the one before and adds to them.

| Event | Tier 1 | Tier 2 | Tier 3 | Tier 4 |
|---|---|---|---|---|
| Thunderstorm | Trembles, a few sparks | Jumps with a spark every 2 seconds | Small bolts run round it, own little storm cloud above | Floats high inside a spinning storm; lightning strikes it every 4 seconds and sends a ring over the road |
| Deep Freeze | Turns slowly, cold mist | Stops, shivers, turns on | Ice spikes grow out of the ground and sink back | Hangs still in a slow blizzard; everything freezes for a moment, then the ice bursts and closes again |
| Power Cut | Light goes out and on | Turns in quick quarter steps | Leaves glowing copies of itself behind | A black ball with a burning ring that swallows the light around it, then a wave of neon runs out |
| Gold Rush | Slow shine | Spins like a tossed coin and bounces | Coins circle it and rain down | Spins high above a fountain of coins; the ground round it turns gold in waves |
| Meteor Shower | Glows and smokes | Rocks and swells | Cracks open, lava drips, rocks circle it | Breaks into floating pieces round a burning heart, then slams together with a shock wave |
| Titan Attack | One slow beat | Beats like a heart | The ground shakes with each beat, red rings | Floats between two giant ghost fists that clench on each beat, with a pillar of red light |

- Event cores drop their rarity's movement. Normal cores keep theirs, so event cores stand
  out from far away. Tiers 3 and 4 also have a pillar of light in the event's colour.
- When a tier 4 core appears, the whole server reads it: "A Midas core landed in the Desert!"
- The name tag shows tier and rarity: "Midas Laser Core".
- A carried core keeps its light and particles but not the movement, and is never shown bigger
  than x1.25, so the player can see where they run.
- **Only cores grow.** A robot keeps the size of its rarity, because guards must stay 50%
  taller than robots and 12 robots must fit on a land. A robot of tier 3 or 4 shows its tier
  with stronger effects instead.
- Each player's Titan core gets its own tier.
- Phones show fewer particles. Ground effects only show nearby.
- In the code every tier is its own trait, for example `gold4`, so it is saved as one word.

## Event robots

Each event has one robot that can't be found any other way.

| Event | Robot | Idea | Moves |
|---|---|---|---|
| Thunderstorm | **Thunderam** | A ram with a storm cloud for wool and coils for horns, with sparks jumping between them | Walks, and butts the air |
| Deep Freeze | **Frostusk** | A round walrus of ice blocks with two long icicle tusks | Crawls on its belly and slides |
| Power Cut | **Glimmerbat** | A black bat drawn in neon lines, with big lamp eyes | Flies |
| Gold Rush | **Goldoink** | A golden piggy bank with a coin slot, and coins that jump out | Walks with a bounce |
| Meteor Shower | **Meteordillo** | An armadillo with a shell of cracked lava rock | Curls up and rolls |
| Titan Attack | **Titanling** | A small Titan: huge fists, tiny legs and one red eye | Walks on its fists |

- The tier decides the chance of the event robot: 10%, 25%, 50% or always, about 1 in 5 in
  total. Otherwise it is a normal robot of that rarity, with the event look. A Titan core
  gives Titanling at every tier.
- The event robot has the rarity of the core it came from. So there is a Scrap Thunderam and a
  Starcore Thunderam: same shape, but bigger and stronger. Its height is that of an average
  robot of its rarity.
- It earns and fights like any robot of that rarity with that event's bonus.
- Its name tag shows "Thunderam", its rarity and "Thunderstorm only".
- The chance is shown to players during the event.
- Made like the other robots: an entry in `robots/robots.json`, a shape in `designs.py`,
  joints in `motion.py`, 0 problems in `check_motion.py`, at most 5,000 triangles.
- **Gate:** the user approves pictures and movements, then the upload of these 6 models.
- In the code the robot is saved with its rarity, for example `thunderam:laser`. `Session`
  then needs no new kind of save.
- **Money check:** no price changes. Only the shape is new; rarity, bonus and number of cores
  stay the same, so the results under "Money" still hold. Power does not change either.

## On screen

A line under the messages: "Gold Rush, 2:14 left", or "Next: Deep Freeze in 4:05". 30
seconds before the start it stands out. During the Titan Attack it also shows its health.

## How it works

| Part | Job |
|---|---|
| `Config.Events`, `Config.Traits`, `Config.Titan` | All numbers above |
| `EventClock` (new, shared) | Only maths: a time goes in, the running and the next event come out |
| `Titan` (new, server) | Only maths: who takes part, health, stomps, result |
| `Events` (new, server) | Starts and ends events, picks the cores, runs the Titan |
| `TraitLooks` (new, shared) and its client script | Settings, and the effects on every core and robot with a `Trait` |
| `EventView` (new, client) | Sky, rain, snow, lightning, meteors and the line on screen |
| `Session` | Remembers the trait of a carried core, each earning robot and each team robot |
| `Main` | Gives `Events` a few functions for cores on the road. It is already over 700 lines, so event code stays out |

- The server decides everything. It publishes the running event and its end time, and
  devices only show it. Clients can't start events or ask for a trait.
- The trait multiplies income after the level, and the level-up price by the same number.
- If starting an event fails, the error is logged and the game continues without it.
- **In Studio only**, an event can be started by hand for testing.

## Saves

Two new values: `dockTraits` and `teamTraits`, like the saved levels. A missing or unknown
trait means a normal robot. Old saves lose nothing.

## Tests

Automated:
- Clock: start and end to the second, each event once an hour, no repeat across the hour,
  the same answer for the same time.
- Traits: income with levels, power unchanged, level price times the trait, moving to the team and
  back, swapping, replacing, saving and loading, old and wrong saves.
- Titan: 1 and 6 players, joining too late, leaving, staying away, grabbing a core, stomps,
  time running out, the rarity of the reward.
- Every trait in `Config` has a look and a movement, and no light flashes more than 3 times a
  second.
- Event robots: the chance, the right rarity, saving and loading, income and power the same as
  a normal robot with that trait, never from a normal core.

In a Studio playtest, with the console checked: each event from start to end, carrying an
event core while the event ends, a lost meteor core, the whole Titan fight, and the line on
screen in the Device Simulator. Two players and a real phone are tested before publishing.

## Order

1. Clock, traits in `Session`, saves.
2. Small events with their looks, core movements and the line on screen.
3. Titan Attack.
4. Event robots. The models can be made at the same time as 1 to 3, because they use other
   files. Until a model is in the game, its event gives only normal robots.

Roaming is also changing `Session`, `Config` and `Main`. Agree with that chat who goes first.

## To check while building

- Whether the body of core and robot models can be recoloured, or whether the colours are in
  a texture. If so, use a thin effect around the model instead and show the user a picture.
- In World 1, the best possible robot is a level 5 Midas Starcore with $24,000 per second,
  more than a level 5 Galaxy without an event ($20,000). It is very rare: 3% of golden cores,
  and a Starcore too. Look at this again before World 4.

## Not included

Weekend and holiday events, buying events with Robux, traits that stack, rankings.
