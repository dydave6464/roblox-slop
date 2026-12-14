# Models: the robot beside a core protects it

Status: approved by the user on 2026-12-13, built and played the same day.

**Changed by the user while building, and why the numbers below differ:**
- Only **2 cores per biome** at a time, each in its own half of the biome. Event cores: at most 4, Gold Rush 3.
- **Each biome has its own 5 robots** (`Config.BiomeRobots`), and chance decides which 2 stand there. So
  25 robots are in World 1; the other 25 wait for later biomes.
- Cores change after about 60 seconds. Chances in biomes 3 and 4 are as before (35% and 30% for the
  rarer one); biome 5 is Laser 81.2, Fusion 18, Starcore 0.8. **Space prices stay** at $250K, $1M, $5M:
  `tools/economy.py` showed that the planned dearer ones were too slow. Result: $20,600 a second after 5
  hours alone, $21,800 on a busy server, all 12 spaces after about 7 hours.
- Normal cores no longer move away for an event.

The text below is the design as first approved. It replaces
`2026-12-13-runs-design.md` (5 cores next to a big guard). Speeds and money are simulated, not played.

**Model** (the user's word): the robot standing beside a core. It shows what is inside and protects it.

## Decided with the user

- Cores lie at random places along both sides of the road, each with its model beside it.
- The model is exactly the robot the player gets, from the existing robots.
- Take a core and only its model chases you. Get home and the robot is yours.
- The 5 big guards and the fights between robots go away.
- A much faster start: 30, +3 per upgrade, 75 after 15 upgrades. Same prices (built by the biomes chat).
- No gates between biomes or worlds. How far somebody goes is their own risk.
- Players can steal a carried core from each other with the Wrench. That is the next design.
- No Titan Attack.

## On the road

- 6 cores per biome, 3 on each side: 28 to 33 studs from the middle, at least 40 studs apart on
  the same side, anywhere along the biome. The middle of the road stays free to run.
- The model stands on the far side of its core, so the way home is open. Full size, resting,
  looking at the road. Its tag shows name, rarity and income. The core has no tag of its own.
- The robot is chosen when the core appears. Event cores too: their model has the event's `Trait`.
- A core nobody takes for about 90 seconds makes room for a new one, never with a player within 60 studs.
- A new core comes 10 seconds after the old one is plugged in, or 60 seconds after its player got home.
- Event cores lie the same way: at most 8, on both sides of a stretch of 120 studs. Normal cores that
  lie there move elsewhere in the biome.

## The chase

| Rarity | Model speed | Upgrades needed |
|---|---|---|
| Scrap | 25 | 0 |
| Wind-Up | 30 | 0 |
| Battery | 39 | 3 |
| Turbo | 48 | 6 |
| Laser | 57 | 9 |
| Fusion | 66 | 12 |
| Starcore | 75 | 15 |

- It starts 0.6 seconds after the grab and runs at the player until they are home.
- Never slower than 95% of the player's speed, so a fast player still feels it.
- It catches from 5 studs. Then the core and its model are back in their place, the same robot.
  The same happens if the player dies or leaves.
- With the speed in the table the player always gets home. One upgrade less only works for the cores
  nearest to home in a biome; two less never does, except in the Forest, where nothing is faster than the start.
- Later: Galaxy 99, Black Hole 108, Infinity 117, for top speeds 102, 111 and 120.

## What goes away

Big guards, team, power, fights: the red team spots, "Add to team", the Power number on screen, the
admin panel's team and guard buttons (guard speed becomes model speed). `GuardModels` stays in
`ServerStorage`, unused, so nothing uploaded is lost.

**Saves:** robots of a saved team move to the land with their level and event bonus. Without a free
space the player gets extra ones for free, also above 12. Money, upgrades and spaces stay.

## Money

| | Was | New |
|---|---|---|
| Biome 3 | Battery 65, Turbo 35 | 75, 25 |
| Biome 4 | Turbo 70, Laser 30 | 85, 15 |
| Biome 5 | Laser 75, Fusion 24, Starcore 1 | 94.8, 5, 0.2 |
| Spaces 10, 11, 12 | $250K, $1M, $5M | $500K, $3M, $15M |

A rough simulation of one player who never rests, with events, without stealing:

| | Alone | Busy server |
|---|---|---|
| Income per second after 1 hour | $8,700 | $9,800 |
| After 5 hours | $20,000 | $27,100 |
| All 12 spaces | 1.9 h | 1.9 h |

- With today's chances it would be about $14,000 after 1 hour.
- Speed and level prices stay. Spaces come faster than before (4.5 h), although the last 3 cost
  three times as much. Measure with `tools/economy.py` after building.
- Worlds 2 to 6 in `gameplay.md` were made for guards with power. Their core chances need a new
  calculation before World 2 is built.

## How it works

| Part | Change |
|---|---|
| `Config` | `ModelSpeeds` and chase numbers replace everything named Guard, Power, Team, Meet and Fight |
| `Chase` | Only runs and catches; speed by rarity. It takes the target in every step, so the Wrench can change it |
| `CoreSlots` | 6 equal places per biome instead of 5 fixed kinds |
| `Session` | `chooseRobot`; a carried core knows its robot; no team and power; old teams move to the land |
| `Main` | Roadside places, the model beside each core (`onRoad[core].model`), chasing with it |
| `RobotMotion` | Moves a chasing model smoothly between the server's updates |
| `GuardMotion`, team parts of `Hud`, `RobotMenu`, `AdminPanel` | Removed |

## Tests

Automated: safe at the needed speed for each rarity and from the far end of its biome, caught with two
upgrades less; the player gets exactly the model's robot, also with event cores; refill and give back;
old saves with a team, with and without free spaces; income unchanged.

Played: a new player's first Scrap and Wind-Up; Battery too slow and fast enough; a Fusion at 66; being
caught; an event; a full land; an old save with a team; frame rate on the whole road; screenshots.
Not possible here: two real players and a phone.

## Order

1. After the biomes chat has built the new World 1 and handed over `src/` and Studio.
2. This design. Then the user plays it.
3. The events chat: event looks of models, new core shapes, :00 event, Titan code removed.
4. The Wrench.
