# Roaming robots: design

Status: built and played in Studio on 2026-12-13. Plan for part 1: `docs/superpowers/plans/2026-12-13-roaming-rules.md`.

## Goal

Robots walk freely around their owner's land instead of standing on docks, so a land
feels alive and can hold more robots.

## Decided with the user

- Four of the five docks go away. Robots roam.
- A land starts with 5 spaces for earning robots. Players buy more, up to 12.
- Plugging in a core when the land is full: the player chooses which robot to replace.
- The 3 red team spots stay. Team robots stand there, fight, and earn nothing.

- Added later the same day: every robot takes 1 space and keeps its full size, giants too.
  Lands grow from 120 x 120 to **200 x 200**. The team spots stand 40 studs apart. The
  machine stands near the entrance instead of at the back. A robot that finds no free spot
  may walk through the others. Where the text below says otherwise, this counts.

## What the player sees

### Charging machine
- The back dock (dock 5) stays and becomes the one charging machine. Its model is
  already in the place, so nothing new is uploaded for it.
- Carrying a core, hold the button to plug it in. The new robot appears at the machine
  and walks out.
- Not carrying a core, the machine offers the next space: "Buy space 6, $500". At 12
  spaces this button is gone.

### Choosing a robot to replace
- If every space is taken, plugging in opens a list: each earning robot's name, rarity,
  level and income, lowest income first.
- Picking one asks once more: "Replace Kettlebop? You lose level 3." The old robot is
  gone and the new one takes its space at level 1.
- Cancel, or walking away from the machine, closes the list. The player keeps the core.
- The new robot is only revealed after the choice, as now.
- Team robots are not in the list.

### Robots
- A robot walks to a free spot, rests 2 to 6 seconds, then picks another spot. It uses
  its own movement (walk, roll, hop, slither and so on).
- It stays inside the walls and keeps clear of the machine, the batteries, the gate, the
  team spots and other robots.
- Robots never block or push players: players can walk through them.
- When the owner comes within 14 studs, the nearest robot stops, faces them and shows
  "Add to team" and "Level up". Only one robot at a time shows buttons, so a crowd is
  not confusing. No buttons while carrying a core, as now.
- Adding to a full team swaps out the weakest team robot, as now. The swapped robot
  starts roaming.
- Sending a team robot back needs a free space. If there is none: "Your station is full."

## Numbers to test

| Space | 6 | 7 | 8 | 9 | 10 | 11 | 12 |
|---|---|---|---|---|---|---|---|
| Price | $500 | $2,500 | $10,000 | $50,000 | $250,000 | $1,000,000 | $5,000,000 |

12 is an estimate. It is tested with the 12 biggest robots before it is final.

## How it works

| Part | Change |
|---|---|
| `Config` | `Docks = 5` becomes `StartSpaces = 5`. New `SpacePrices` with 7 prices. The maximum is the two added up |
| `Session` | Each player has a number of spaces. New: `spacesOf`, `spacePrice`, `buySpace`. `plug` uses a free space, or the one chosen to be replaced. `toDock` looks through the player's own spaces |
| `Roam` (new, shared) | Only maths: picks spots and moves one robot a step. Knows nothing about the map, so it can be tested alone |
| `RobotRoam` (new, client) | Runs `Roam` for nearby lands and moves the models. Replaces `RobotIdle` for robots on a land |
| `RobotMenu` (new, client) | The buttons on the nearest robot and the list for replacing |
| `Main` | One machine instead of 5 docks. `renderLand` changes only the robots that changed, so the others don't jump back |
| `place_station.luau` | Builds only dock 5 |

- **Who decides what:** the server decides which robots a player has. Each device decides
  where they walk. Two players can therefore see the same robot in different places. This
  keeps the server light, and nothing in the game depends on the place.
- **Requests from the player** (level up, add to team, replace, buy space) go through one
  remote event with the action, the space number and, for a replacement or level up, the
  robot and level the player saw. The server checks that the player is on their own land
  (at the machine for plugging in and buying), that the robot still matches, and the
  price. If anything doesn't match, nothing happens.
- **Robots that get stuck:** after 3 seconds without progress, a robot picks another spot.
  If there is no free spot, it rests and tries again.
- **Far away:** robots on lands more than 250 studs from the camera stand still.

## Saves

- The saved robots keep their format: the dock number simply becomes the space number.
- New saved value: `spaces`. A save without it has 5. A value outside 5 to 12 is brought
  back inside, but never below the highest space that holds a robot.
- Players lose no robots, levels or money.

## Tests

Automated:
- Buying spaces: enough money, too little money, the maximum, price order.
- Plugging in with a free space, with a full land and a choice, and full without a choice
  (the core is kept).
- A team robot goes back to space 6 or higher, and stays when the land is full.
- Saves: an old save loads with everything, `spaces` survives a save, wrong values.
- `Roam`: 12 of the widest robots for 10 simulated minutes: all stay inside, none enter
  the machine or team spots, none is stuck for good.

In a Studio playtest, with the console checked:
- The whole loop: plug in, level up, add to team, send back, buy a space, replace, cancel.
- 12 of the biggest robots at once: does it look crowded, what is the frame rate?
- The phone layout in the Device Simulator. A real phone and 2 players are tested before
  publishing (roadmap step 8).

## Order

1. The user approves the movements, then the upload (roadmap step 1). Roaming waits for it.
2. Rules and saves in `Session`, with tests.
3. `Roam` with tests, then the robots walk.
4. Machine, buttons and list.
5. Crowd test, then the final maximum and prices.

## Not included

Selling robots, storage for extra robots, following the owner, stealing robots.

## To check while building

- Whether the floor of the station model shows cables or marks leading to the four removed
  docks. If so, show the user a picture and decide.
- The widest robots of the three new rarities don't exist yet. Test with stand-in shapes
  of their planned size, up to 40 studs tall.
