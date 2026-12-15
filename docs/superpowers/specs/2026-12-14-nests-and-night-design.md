# Nests, sleeping guards, day and night

Status: **approved by the user** on 2026-12-14, with one change: not every thief gets chased. Nothing is built.
Plan for step 1: `docs/superpowers/plans/2026-12-14-nests.md`.

## What the user decided

- One sleeping guard with 5 eggs in every biome. The guard is the rarest robot of that biome.
- Eggs stand still. They are each of the 7 cores by the spawn in 3 looks, in the colours of that core: the core itself and 2 of the biome shapes that are in the game. No painted egg (refused twice), no upload. Every look can lie in every biome; it is only for looks. Scrap: acorn, mushroom jar. Wind-Up: snail shell, acorn. Battery: mushroom jar, totem. Turbo: snail shell, totem. Laser: clam, mushroom jar. Fusion: clam, acorn. Starcore: totem, snail shell. Each is small, medium or large by chance, without a fixed mix.
- What is inside stays a surprise until it hatches.
- All guards in a biome run at one constant speed. A bigger egg is heavier: players feel a small difference, never a walk.
- 9 minutes of day, 1 minute of night (changed by the user on 2026-12-14 after step 2 was built; it was 5 and 5). At night everybody is in the lobby, behind a plain white wall with a countdown.
- 3 eggs mutate every night, in 3 random biomes that are not announced. Players race for them when the wall opens.
- The 5 mutation looks take turns: Moonstruck, Constellation, Night eyes, Night bloom, Nightmare. Only these eggs are animated.
- Who carries an egg at nightfall gets a warning 30 seconds before, and goes home without it.

## Two changes to what was suggested before

1. **Size is a hint of luck, not a fixed rarity** (approved). "Small is Scrap to Battery, medium is Turbo and Laser" would make every egg in the
   Forest and Lake small and every egg in the Jungle medium. That is not the mix the user asked for. Instead every biome mixes all 3 sizes, and a
   bigger egg holds the rarer robots of its biome more often. The total chances of every rarity stay exactly as they are.
2. **Not every thief gets chased** (decided by the user, instead of a second guard). There is one guard, and it chases one thief at a time:
   - Asleep: it wakes and chases whoever steals first.
   - Awake and still **anywhere in its own biome**, when a new thief takes an egg: it lets the old thief go and chases the new one.
   - Awake, but it has left its biome: the new thief gets off free.
   - Nobody left to chase: it runs back to the nest at the speed it last had, and goes to sleep. Back in its biome it
     notices new thieves again, also before it reaches the nest.

   So friends can work together, but only by luring the guard out of the whole biome. A player without speed upgrades is caught before that in the
   Swamp, the Jungle and the Coral Reef. A fast friend can do it, and then a beginner can bring home a rare egg. Alone, a player is always
   chased, so prices and the money table stay right.

## Eggs

| | Small | Medium | Large |
|---|---|---|---|
| Chance | 75% | 20% | 5% |
| Height, studs | 4 | 5.5 | 7 |
| Speed while carrying | 100% | 95% | 90% |
| Forest: Scrap / Wind-Up | 83 / 17 | 38 / 62 | 0 / 100 |
| Lake: Wind-Up / Battery | 80 / 20 | 25 / 75 | 0 / 100 |
| Swamp: Battery / Turbo | 80 / 20 | 25 / 75 | 0 / 100 |
| Jungle: Turbo / Laser | 83 / 17 | 38 / 62 | 0 / 100 |
| Coral Reef: Laser / Fusion / Starcore | 90.8 / 9.1 / 0.1 | 65.5 / 34.1 / 0.4 | 0 / 87 / 13 |

- The colour of the egg shows its exact rarity, as cores do now. No light, particles or movement.
- The 5 eggs lie in a half circle in front of the guard, on the side of the road. The nest stays in one place per biome.
- A stolen egg comes back 10 seconds after it was placed on a land. An egg nobody takes is replaced after 60 seconds. Both as now.
- Eggs of events lie where the event is, as now, each with its own sleeping guard of that biome instead of the robot that is inside.
  They keep their event look, size and tiers, and weigh as much as a medium egg.

## Guards

| | Forest | Lake | Swamp | Jungle | Coral Reef |
|---|---|---|---|---|---|
| Guard, one of | Pendulowl, Snailspring | Jellywatt, Eelectra | Moltmole, Stingjet | Lazerpent, Beamantis, Prowlaser | Cosmowhale |
| Speed | 26 | 36 | 47 | 61 | 80 |
| Speed upgrades to outrun it: small, medium, large egg | 0, 0, 0 | 2, 3, 4 | 5, 6, 7 | 9, 9, 10 | 12, 13, 14 |

- It sleeps: the chest swells and sinks slowly, the eyes are shut or dark, and white Z's rise above its head (asked for by the user on 2026-12-14). It wakes when an egg is taken, starts after 0.6 seconds and catches from 5 studs, as now.
- It also stays at 95% of the thief's speed **while carrying**, not of their normal speed. Otherwise a large egg could never be
  brought home from far away, however fast the player is.
- Caught, dead or gone: the egg is back in its place, and the guard runs back to its nest and sleeps again.
- 10 robots need a sleeping pose. First versions of 5 are in `preview/night/app.js` (`SLEEP`).

## Day and night

- One round is 10 minutes, the same on every server. **The day starts 2 minutes before every event**, so an event always falls in
  the day, and the race for the mutated eggs is over before it starts.
- 30 seconds before night: "Night is coming!" At nightfall, everybody past the start of the road is moved to their own land. Who
  carries an egg loses it.
- The wall is white, without glow, as wide as the road and too high to jump over, with large dark numbers. It sinks into the ground in the morning.
- At night the light goes down for everybody, like in the hatching cutscene. Lands, levels, the sign and hatching work as by day.
- The server checks every grab: at night nobody can take an egg.

## Night mutations

- At the start of the night 3 biomes are picked, and one egg in each nest mutates. It lies there until it is stolen or the day ends.
- The look of that night is the same for all 3. Next night comes the next look.
- **Its robot earns a random bonus for ever, never more than x3** (decided by the user on 2026-12-14; replaces the choice of x1.5, x1.7 or x2).
  From x1.1 to x3.0 in steps of 0.1: roll twice, each step as likely, and keep the lower. So x1.1 to x1.5 in 44% of the eggs, x1.6 to x2.0 in 31%,
  x2.1 to x2.5 in 19%, x2.6 to x3.0 in 6% (x3.0 itself 1 in 400); x1.72 on average. It starts at x1.1, so that a mutated egg is always worth more than a plain one.
  It is a surprise until the egg hatches. It is shown on its name tag (for example "Moonstruck"). The robot takes over the colours of
  the look, with the system that event robots use. It can't come together with an event.

## Money

**Out of date:** this was measured with a night of 5 minutes. With 1 minute the night takes back almost nothing. New numbers: `gameplay.md`, "Balance of World 1".

Measured with `tools/economy_nests.py`: one player who never rests, with events, 24 runs each. Income per second:

| | Now | 5 eggs, no night | With night | With night and mutations |
|---|---|---|---|---|
| All 12 spaces after | 1.83 h | 1.77 h | 1.97 h | 1.88 h |
| After 1 hour | $1.6M | $1.9M | $1.5M | $1.6M |
| After 5 hours | $24.2M | $49.1M | $28.6M | $33.7M |
| After 20 hours | $63.1M | $60.3M | $60.5M | $63.1M |

- 5 eggs alone would double the income after 5 hours. The night takes most of that back, so **prices stay as they are.**
- After 5 hours players are about 40% richer than now; early and late it is nearly the same. With 24 runs, small differences are chance.
- Not measured: several players at one nest (a lured guard makes a group richer faster than a player alone), and the proposed higher event bonuses. Run it again when those are decided.

## Parts of the code

| Part | Change |
|---|---|
| `Config.luau` | Nests, egg sizes, guard speed per biome, day and night, mutations |
| `DayClock.luau` (new, shared) | Day or night, time left, and the look of this night. Only depends on the time, like `EventClock` |
| `Eggs.luau` (new, shared) | Size and rarity of a new egg. Only maths |
| `CoreSlots.luau` | 5 places in one nest, and which eggs are mutated |
| `Guard.luau` (new, replaces `Chase.luau`) | One guard: asleep, chasing one thief, changing to another, going back. Speed from the biome and from the thief's speed while carrying |
| `Session.luau` | Grabbing at night, weight, the bonus of a mutation in the save |
| `Main.server.luau` | Builds nests and wall, wakes guards, sends players home |
| Clients | Light, countdown, sleeping poses, the 5 animated eggs |

Saves: a mutation is stored like an event trait, together with its own bonus (a number from 1.1 to 3.0). Old saves stay valid, nothing is converted.

## Tests

Rules get tests first: the chances per size add up to the biome's chances, guard speed and weight, whom the guard chases, day and night at the
borders, events always in the day, 3 mutations in 3 biomes, no grabbing at night, old saves. Then played in Studio: stealing every size,
two eggs stolen at the same nest (if a second player is possible), nightfall with and without an egg, the wall, joining at night.

## Order of building

1. Nests, plain eggs, weight and sleeping guards.
2. Day, night and the wall.
3. Night mutations.

Each step can be played by itself. Prices and income are checked again after step 3.

**Uploads, each shown to the user first:** the shapes of the 5 mutation looks. The eggs need none: they are the cores of now. Guards are already uploaded.

Not in this design: worlds 2 to 8 (they have no cores yet), sounds, a button in the admin panel beyond "day", "night" and "mutate".
