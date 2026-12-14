# Hatching: a core needs time to become a robot

Status: hatch times and rules approved by the user on 2026-12-13, with one change: the core goes
on the ground, not into the charging machine. Built, tested and played in Studio on 2026-12-13.

## Goal

A core that was brought home stands on the player's land and counts down. The rarer the robot, the
longer it takes. So a rare core is something to look forward to, and everyone can see it.

## Hatch times

| Scrap | Wind-Up | Battery | Turbo | Laser | Fusion | Starcore | Galaxy | Black Hole | Infinity |
|---|---|---|---|---|---|---|---|---|---|
| 5 s | 15 s | 45 s | 2 min | 5 min | 15 min | 45 min | 1.5 h | 3 h | 6 h |

The last three are not in the game yet; their times go in with the rarity. Event cores take as long as their
rarity, whatever their tier.

## Placing a core

- Carrying a core, anywhere on their own land, the player sees the button "Place core" (hold 0.4
  seconds; keyboard, touch and gamepad). The core goes on the ground about 7 studs in front of them.
- If that spot is outside the land, or touches the machine, the batteries, the gate or another
  core, the server takes the nearest free spot.
- **The charging machine no longer takes cores.** It stays on the land and only sells spaces.
- A placed core can't be picked up or moved again.
- Full land: the same button opens the list of robots to replace. It says how long the new one takes to
  hatch. The old robot leaves immediately. A core that is still hatching can be replaced too, and the list
  shows its time left. Walking off the land closes the list.

## While it hatches

- The core keeps the shape of the biome it came from and the look of its event. Normal cores don't glow.
- Above it: the robot's name, its rarity and the time left ("4:32", or "1:05:10" from an hour).
- In the last 10 seconds it shakes harder and harder. Then it bursts open in its own colour, and the robot
  walks away from that spot. For Scrap the whole 5 seconds are shaking.
- All cores hatch at the same time. Each takes one space, earns nothing and can't be levelled up.
- Nobody can steal it. Players walk through it; robots walk around it.
- The owner gets a message when one hatches: "Rollalog hatched!"

## Offline, and old saves

- The time goes on while the player is offline or waits for a free land. What finished meanwhile is a robot when they
  come back, and one message says how many hatched. Robots still earn nothing offline.
- The save keeps, per space, the moment it hatches (`os.time`), its place on the land and its biome.
- Robots in old saves have no such moment: they are already hatched.
- A wrong or damaged moment never lasts longer than the full time of that rarity. A wrong place becomes a free spot.

## Parts

| File | Change |
|---|---|
| `src/shared/Config.luau` | `HatchSeconds` per rarity |
| `src/shared/Hatch.luau` (new) | The time as text, and the shaking. Only maths, so it can be tested |
| `src/server/Session.luau` | `plug` also takes the time, place and biome; `hatchAt`, `isHatching`, `hatchDue(now)`; no income and no levels while hatching; saving and loading. The time is always passed in, so it can be tested |
| `src/shared/Roam.luau` | `Roam.free(land, cores, wanted, radius)`: the nearest free spot |
| `src/server/Main.server.luau` | Placing, showing the core, hatching once a second, the messages; the machine loses its core button |
| `src/client/Hatching.client.luau` (new) | The "Place core" button, the time above each core, the shaking and the burst |
| `src/client/RobotRoam.client.luau` | Robots walk around hatching cores |
| `src/client/RobotMenu.client.luau` | The list: hatch time, time left, closing at the edge of the land |
| `src/client/Hud.client.luau` | The hint: "Carry the core to your land and place it on the ground" |
| `src/server/Admin.luau`, `AdminPanel.client.luau` | "Hatch now". Summoned robots are hatched at once |
| `tools/studio.py` | The new file |
| `tools/economy.py` | Hatching, and a sensible player (see below) |

The server decides everything: the place, the time and what hatches. Devices only show it.

## Money

Simulated in World 1 with a player who never rests and is always online. Income per second:

| | Now | With hatching |
|---|---|---|
| After 1 hour | $10,700 | $5,700 |
| After 2 hours | $17,000 | $11,800 |
| After 5 hours | $28,400 | $23,900 |
| After 10 hours | $41,700 | $40,100 |
| After 20 hours | $48,400 | $47,700 |
| All 12 spaces after | 1.5 hours | 1.9 hours |

- **No price changes.** Speed and spaces are reached later, which is the point of hatching. A level still pays
  itself back in the same time, because it can only be bought after hatching. Higher prices would slow the
  start twice; lower ones would undo the hatching.
- Shorter times (Laser 3, Fusion 10, Starcore 30 minutes) gave $7,400 after 1 hour. Longer ones (Laser 15 minutes,
  Fusion 1 hour, Starcore 3 hours) gave $12,000 after 5 hours and were refused as too slow.
- **The simulated player gets smarter.** Until now it bought levels for its weakest robot and then replaced it, so
  `gameplay.md` says 10 hours for all spaces. Both columns above use a player who doesn't. The tables
  in `gameplay.md` must be measured again. The prices of worlds 2 to 6 were based on the old ones: check
  them by hand and tell the user what comes out, without changing them in this work.

## The rest of the game

- **Biomes, events, chases, guards:** no change. The chase ends at home as before, and the next core on the road comes
  10 seconds after the old one is placed.
- **New rarity:** also needs a hatch time from now on. A test checks that every rarity in `Config.Income` has one.
- **Uploads:** none. Everything uses models that are already in the game.
- **Not in this work:** paying Robux to hatch faster, hatching boosts.

## Tests

Rules (`tests/hatch.spec.luau`): times rise with rarity; no income or levels before the moment, both from
it on; several at once; replacing a hatching core; saving and loading halfway; finished while offline; old saves; damaged
saves; placing only on the player's own land; the nearest free spot, also with 11 cores there.

In Studio: place cores in the middle, at the edge and next to the machine; watch a Scrap and a Turbo hatch; leave and come
back during a countdown; a full land with cancel and replace; a tier 4 event core; the phone
simulator; 12 cores at once with the frame rate; no errors in the console.

Then update `gameplay.md`, `docs/roadmap.md` and `HANDOFF.md`, and tell the other chats.
