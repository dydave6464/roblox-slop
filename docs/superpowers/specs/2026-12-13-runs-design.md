# Runs: 5 cores next to each guard

Status: design approved by the user on 2026-12-13. The code is written
and tested, but not in the place and not played.

**Changed while building:**
- Only event cores glow (decided by the user later). So no beam and no ring of light: the big core
  stands on a pedestal, the medium one on a low plate. The minis differ in shade.
- The big core comes back after **180 seconds**, not 120, because event arenas bring in more money
  than the first simulation knew. See "Money". The user still has to agree.

## Goal

Cores lie next to the guard that protects them, so every run is a real theft and the speed
you bought decides how far you can go.

## Decided with the user

- All cores of a biome lie near its guard. None near the entrance.
- The long walk stays, and the chase ends at home. Too slow for a biome means caught.
- A guard ignores everyone who does not steal one of its own cores.
- 5 cores per guard: 1 big, 1 medium, 3 mini, each with its own design or glow.
- No biome gates, neither to end a chase nor to travel. World gates are a separate idea.
- New players get no free robot.
- Slower guards, so that a new player can win in the Forest.

## The 5 cores

| Core | Number | Rarity | Size | Look, on top of the rarity's own | Back after |
|---|---|---|---|---|---|
| Mini | 3 | The biome's first | x0.7 | Each a different shade of its glow colour | 10 s |
| Medium | 1 | Today's chances of the biome | x1 | A low plate | 30 s |
| Big | 1 | The biome's second; Volcano: Fusion, 3% Starcore | x1.5 | Pedestal | 180 s |

- Fixed places, measured from the guard (studs across the road, studs towards home): big (0, 40),
  medium (32, 44), minis (-32, 44), (-16, 52), (16, 52).
- Cores stay in place. The rule that moves them after 90 seconds goes away.
- **Caught, died or left:** the core goes back to its own place, with the same rarity.
- **The time until a new one** starts when the core is plugged in, or 60 seconds after the
  player got home if they keep holding it. So nobody can block the big core by standing around.
  If that core is lost later and its place is full again, it disappears.
- A carried core is never bigger than x1.25, so players can see where they run.
- A core made with the admin panel has no place: it is not replaced.
- The size says nothing about the robot inside: robots keep the size of their rarity.

## Guards

| Biome | Speed now | New speed | Player speed needed without a team | Upgrades, total cost |
|---|---|---|---|---|
| Forest | 30 | 17 | 16 | 0, $0 |
| Lake | 36 | 22 | 22 | 3, $129 |
| Desert | 42 | 28 | 28 | 6, $649 |
| Snow | 48 | 36 | 36 | 10, $4,539 |
| Volcano | 54 | 44 | 44 | 14, $29,639 |

- One upgrade too few means caught, from each of the 5 places.
- In the Forest, a new player gets home with the guard 26 to 40 studs behind them
  (simulated from all 5 places; it starts 40 to 55 studs away).
- Unchanged: waking after 2 studs or 2.5 seconds, 95% of the player's speed at least
  (`GuardKeepsUp`), guard power, team fights, and one chaser per thief.

## Events

Event cores appear in an arena, so they never change the 5 cores. An arena must stay out of the
last 80 studs before the guard. Event cores keep their own rules for size and refill.

## Money

`tools/economy.py`, one player in World 1 who never rests, no team, with events and arenas.

| | Before | 120 s | **180 s** |
|---|---|---|---|
| All 12 spaces | 5.5 h | 4.1 h | **4.5 h** |
| Income per second after 5 hours | $16,800 | $28,600 | **$23,400** |
| Income per second after 20 hours | $41,100 | $48,500 | **$48,600** |

- The goal approved with the events was 4.5 hours and $23,600. 180 seconds meets it, so **all
  prices stay**. On a busy server: 4.3 hours and $25,400.
- Dearer spaces ($300K, $1.5M, $7.5M) change little: 4.7 hours and $23,100.
- Not measured: teams (faster) and several players who want the same big core (slower).
- **Worlds 2 to 6:** 58 to 90 was for cores spread over the road. New speeds: the first biome
  equals the top speed a player arrives with, then +2, +4, +6 and +6.

| World | Guard speeds |
|---|---|
| 2 | 46 / 48 / 50 / 52 / 52 |
| 3 | 52 / 54 / 56 / 58 / 58 |
| 4 | 58 / 60 / 62 / 64 / 64 |
| 5 | 64 / 66 / 68 / 70 / 70 |
| 6 | 70 / 72 / 74 / 76 / 76 |

  Their speed and space prices stay: they follow from 5 to 13 minutes of income of a full land,
  and that income doesn't change. Guard power stays too, so a team is still the key to the next
  world. Measure again when a world is built.

## How it works

| Part | Change |
|---|---|
| `Config` | New guard speeds. `CoreSlots` (kind, place, size, seconds) and `BigStarcore` replace `CoresPerBiome`, `CoreRespawnSeconds` and `CoreStaySeconds` |
| `CoreSlots` (new, server) | Only the rules: which place is full, which rarity comes next, when it refills. No map, so it can be tested alone |
| `Main` | Puts cores on the places `CoreSlots` names and reports grabbed, lost, home and plugged in |
| `CoreEffects` and its client script | Shades for the minis. `Main` builds the pedestal and the plate |
| `tools/economy.py` | Reads the slots and new speeds. The events chat first fixes its crash and adds the arenas |

`Main` keeps `spawnCore(biome, spot, rarity, trait)` and `onRoad`, because events use them. Event
cores are the ones with a trait: no place, no refill.

The server decides everything. Saves don't change, so nobody loses money, robots or upgrades.

## Tests

Automated:
- For each biome and each of the 5 places: safe at the needed speed, caught with one upgrade less.
- `CoreSlots`: the right rarity per kind, refill times, a lost core goes back, 60 seconds at
  home, a late lost core disappears when its place is full, 3% Starcore.
- A strong team still wins, a weak one still only holds the guard back.

In a Studio playtest with the console checked:
- A new player at speed 16 steals a mini and the big core in the Forest and gets home.
- Lake at speed 20 (caught) and 22 (home). Volcano at 44.
- Walking past the Forest guard to the Lake without a core: nothing happens.
- The big core comes back after 3 minutes. An event runs at the same time.

Not possible here: two real players and a phone. Test them before publishing.

## Order

1. Rules, tests and prices.
2. The cores on the road and their looks.
3. Play the Forest, then let the user play it and change numbers where needed.
4. Check the other four biomes and the events.

The rules are the same for every biome, so all five change at once. Keeping the old cores in
four of them would mean two systems. The Forest is still the one to get right first.
`Config`, `Main` and Studio are shared with the events chat: agree on turns first.

## Not included

Biome gates, travel, scenery, worlds 2 to 6, new core models.
