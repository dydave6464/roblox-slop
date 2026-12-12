# Events: design

Status: approved by the user on 2026-12-13, with one change: balance the upgrade prices for the
money events bring in (the part "Money"; the user agreed with the result). The user then asked
for a core movement per event and for unique event robots: the parts "Core movement" and
"Event robots" wait for a yes.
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
| Small event | :10, :20, :30, :40, :50 | 3 minutes |
| Titan Attack | :00 | 5 minutes |

- Every small event comes exactly once an hour, in a shuffled order. The last one of an
  hour is never the first one of the next.
- The order follows from the time (UTC), so every server has the same event and nothing
  needs saving.
- A server that starts during a small event joins it for the time left.

## Small events

| Event | Trait | Robot earns | New event cores | Also |
|---|---|---|---|---|
| Thunderstorm | Charged | x2 | Lightning changes 1 random core every 10 seconds | Rain, dark clouds |
| Deep Freeze | Frozen | x1.5 | 1 random core every 10 seconds | Snow, guards run 20% slower |
| Power Cut | Neon | x1.5 | 1 random core every 10 seconds | Night, guards wake after 5 seconds instead of 2.5 |
| Gold Rush | Golden | x2.5 | 1 core in each biome at the start, and again after 90 seconds | Golden light |
| Meteor Shower | Molten | x2 | 1 **extra** core falls every 10 seconds, biome after biome | Red sky, double weight for every rarity except the biome's first |

- Only normal cores lying on the road are changed. If none is left, that turn is skipped.
- When the event ends, cores on the road become normal again and leftover meteor cores
  disappear. A core somebody is carrying keeps its trait.
- A lost event core goes back to its place with its trait while the event runs. After the
  event it goes back as a normal core, and a meteor core disappears.
- A plugged-in meteor core is not replaced by a new core. All other cores are, as now.
- Slower guards and later waking are fixed at the moment of the grab, so a chase never
  changes halfway.

## Titan Attack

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

Measured with `tools/economy.py`: 40 simulated players of 20 hours in World 1.

| Change | Why |
|---|---|
| Level-up price is multiplied by the trait (Golden Scrap level 2: $750, not $300) | A level of an event robot also earns more, so it pays itself back in the same time as now |
| The last 3 spaces cost $300K, $1.5M, $7.5M (were $250K, $1M, $5M) | Events speed up this part of the game most |
| World 1 speed prices stay | All 15 upgrades are bought before events matter |
| Speed prices of worlds 2 to 6 are 3 times higher | 12 earning robots instead of 5 (x2.4), and event robots on a land (about x1.25) |

The new space prices go into `Config` together with the events, not before.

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

### Core movement

An event core stops moving like its rarity and moves like its event. Normal cores keep their
own movement, so event cores stand out from far away.

| Trait | Movement |
|---|---|
| Charged | Trembles, then jumps up with a spark every 2 seconds |
| Frozen | Turns very slowly, stops, shivers, and turns on |
| Neon | Turns in quick quarter steps; its light goes out and on again with each step |
| Golden | Spins fast like a tossed coin, bounces twice and spins again |
| Molten | Rocks heavily from side to side and swells as if about to burst |
| Titan | Beats like a heart: two thumps, then a rest |

A carried core keeps its light and particles but not the movement, as now.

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

- A core from a small event gives its event robot 1 time in 5. Otherwise it gives a normal
  robot of that rarity, with the event look. A Titan core **always** gives Titanling.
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
| `Chase` | Accepts a slower speed and a later wake-up for one chase |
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
- Chase: slower and later guards, and unchanged without an event.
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
- In World 1, a level 5 Starcore with the Titan trait isn't possible, because of the Fusion
  limit. A level 5 Golden Starcore earns $10,000, as much as a level 1 Galaxy. Look at this
  again before World 4.
- Worlds 2 to 6 promise that their deepest cores need a team. Check that with slower and
  later guards when World 2 is built.

## Not included

Weekend and holiday events, buying events with Robux, traits that stack, rankings.
