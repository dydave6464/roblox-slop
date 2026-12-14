# Gameplay: hatching, money, sign, screen, the robot beside a core, core effects, levels

Moved out of `HANDOFF.md` on 2026-12-14. START HERE in `HANDOFF.md` wins when something here says something else.

## Nests and sleeping guards (2026-12-14, in the place, played, committed on the branch `nests`, not merged)

Step 1 of "nests and night". **The code is only in the worktree `.worktrees/nests` (branch `nests`) and in the place.** The main
folder still has the old scripts: never sync from there before the merge, and build new work on the worktree's files. It replaces
"Models" below: there is no robot beside every core any more, and `Chase.luau` is deleted.

**Words:** the **guard** is the sleeping robot of a nest; an **egg** is a core lying in a nest, not a new model.

- **Nest:** in World 1 every biome has 1 sleeping guard (one of its rarest robots) with 5 eggs around it. Rules of the chase: `src/server/Guard.luau`.
- **Chase:** a theft wakes the guard. Caught: the egg goes back. Home: "Safe!". Then it runs back and sleeps. It chases one thief at a
  time and switches to a new thief while it is still in its biome.
- **Egg sizes:** small, medium, large by chance; a larger one more often holds a rarer robot and is 5 or 10% slower to carry
  (`Config.Eggs`, `src/shared/Eggs.luau`).
- **Looks of the eggs** (decided by the user): the 7 cores by the spawn, each in 3 looks in its own colours: the core itself and 2
  biome shapes (`Config.EggShapes`, `Eggs.look`, attribute `Shape`). No upload. The user refused a plain egg and a painted egg. The look stays
  the same while carried, on the land and in the save (`hatching` has `size` and `look`; old saves work).
- **Core glow** (decided by the user on 2026-12-14): Scrap, Wind-Up, Battery and Turbo cores don't glow. Their bright parts are plain
  plastic in the same colour, with no particles, everywhere. Laser and higher may shine (bright parts stay Neon), with no light or pillar.
  Event cores keep their glow. In the branch nests and in the place. Seen in Play: eggs on the road, a carried Scrap egg,
  the row by the spawn. Not seen: on a land, streaming. The short burst of sparks at hatching stays.
- **Asleep** (asked by the user): the chest breathes, the eyes are dark and Z's rise above the head. `SleepPoses.luau` (made by
  `tools/sleep/build.py`), `Motion.luau`, `RobotMotion.client`. All 10 poses are approved.
- **What is inside is a surprise:** the prompt and the label on the land name only the rarity.
- **Event cores** keep their look; each has its own sleeping guard.
- **Played with one player, no errors:** all 5 nests, caught, home, placing, the save, guard speed 0, a Thunderstorm. 219 tests pass. A
  reviewer found 2 small visual problems, both fixed and checked (aura on a breathing guard, sleep left on a guard that streams out).
- **Not checked:** two players at one nest, a phone, the real frame rate (Studio ran at 15 in the background; about 8 ms of work a
  frame), leaving and coming back in play, guard speed 2, the cutscene with the new eggs.
- **Next:** the user said yes on 2026-12-14. File > Save to Roblox (only the user), then merge; tell the shops chat, whose trail shop builds on it.
  Then step 2, day and night. Publish only when that is in: nests alone make players rich too fast. Details: `docs/handoff/night.md`.

## Wooden sign, big money, biome names (2026-12-14, in the place, played)

- **Wooden sign** (asked by the user): outside each plot, beside the entrance (`buildSign` in `Main`, spot X 46, Z -107 on the land):
  "Robots 1/1, Upgrade $25". Only the owner can buy, not while carrying a core. Plots start with **1** space, up to 12. The house
  card and the `BuySpace` remote are gone. Grabbing a core with a full plot says "Your plot is full!".
- **Big money** (asked by the user, like Steal an Egg and Steal a Brainrot): Scrap $1 to Starcore $2.5M a second, all prices raised
  along, same pace (`python3 tools/economy.py`: 12 spaces in 2.07 hours, was 1.92). World 1 reaches billions and later trillions;
  Qa comes with worlds 4 to 6. Planned incomes: Galaxy 60M, Black Hole 2B, Infinity 80B; a new rarity needs at least 10 times the
  one before. Numbers: `gameplay.md`, "Big money". The 15 speed upgrades for worlds 2 to 6 go up to $1Qa.
- **Old saves** are converted once (`Session:_money`, `economy = 2`, `Config.OldIncome`): the money grows as much as the income of
  the player's own robots. Saves without `spaces` keep 5.
- **Biome name** (asked by the user): `BiomeName.client` and `src/shared/Places.luau`. Walking into a biome shows its name and its
  cores for 3 seconds, not while carrying a core. A new biome needs a colour in `Places.Colors`; a test checks it.
- Rule tests use fixed old numbers (`FIXED` in `tools/studio.py`); `tests/money.spec.luau` checks the real ones. 194 tests pass.
- **Missed at first:** the effect of the big money on events was not checked; they are worth too little now (section above).
- Played: buying, the full plot, grab to hatch with the cutscene (light comes back), an old save, a simulated iPhone, no errors.
  **Not checked:** a second player at someone else's sign, a real phone, the conversion of a real save (only a made-up one).

## New screen (UI) (2026-12-13, in the place, played)

**Asked by the user:** less text, no percentages (above all the line during events), a proper layout and icons to click.
**Chosen: white cards**, with free icons from the Creator Store instead of our own drawings ("put in the game for now").

- `src/shared/Ui.luau`: the look (cards, colours, icons, size on a phone). **New screens use this too.** `Hud`: money, speed,
  hatching cores, "Run home!" with red edges, one short message at a time. `EventView`: the event at the top.
  `Hatching`: "Place core". `RobotMenu`: the list on a full land. Icons, ids and makers: `ui/icons.json`.
- Spaces are sold at the wooden sign, not on the screen (see above).
- **Messages and instructions are plain text with a dark edge, not cards** (asked by the user after seeing it): `Ui.plain`.
  `notify:FireClient(player, text)`: keep texts to a few words. Player attributes `Chased` and `Cores` (a JSON list).
- The weather code and the odds line are gone. If luck or cores are ever sold for Robux, the odds must be shown.
- Played on a computer and a simulated iPhone 17 Pro: buying, the lists, the chase, placing. 181 tests pass.
- **Not checked:** a real phone, a tablet, upright, a gamepad. The admin panel and the buttons on robots and cores still have the old look.
- Testing: `user_mouse_input` clicks 58 pixels too low by coordinates; use `instance_path`.

## Hatching (2026-12-13, scripts in the place, played)

**Decided by the user:** a core is placed on the ground of the land (the charging machine is gone) and counts down; rarer takes longer; the time goes on offline. Times in `Config.HatchSeconds`.

- Files: `src/shared/Hatch.luau`, `src/client/Hatching.client.luau`, `Session:plug/hatchDue`, `Roam.free`, `placeCore` in
  `Main`, `tests/hatch.spec.luau`. 163 tests pass. Saves have a new part `hatching`; old saves work.
- Played: placing, hatching, 12 cores at once with 9 from events (39 frames a second, 41 without), a core that finished
  while away, the list on a full land. Admin panel: "Hatch now" and "Hatch in 10 s".
- **Not checked:** a phone, two players, the real data store after leaving halfway (loading was tested with a made-up save).
- `tools/economy.py` has a smarter player now, so its older numbers can't be compared with the new ones.
- **Cutscene "Into the sky"** (chosen by the user, in the place, played with Cosmowhale and Midas Goldoink, Skip tested):
  `src/client/HatchShow.client.luau`, the times and sizes in `Hatch.show`, steps in `Config.HatchSteps`, real odds in
  `Session:oddsOf`. "Ready!" until the owner opens it was suggested by the chat; the user didn't object but didn't
  confirm it either. No sounds. Not checked: a second player watching, a phone.

## Models: the robot beside a core protects it (2026-12-13, REPLACED by nests, see the top)

Spec: `docs/superpowers/specs/2026-12-13-models-design.md` (its top says what the user changed). Nothing
is committed. It replaced the big guards, the 5 cores next to them and the team fights.

**Words:** the **model** is the robot standing beside a core. It shows what is inside and chases whoever
takes the core. The user sometimes says "guard" for it.

- 2 cores per biome at random places along the sides, changing after about 60 seconds. Each biome has
  its own 5 robots (`Config.BiomeRobots`); chance decides which come. Event cores: at most 4.
- Model speeds by rarity: 25 / 30 / 39 / 51 / 64 / 79 / 96.
- **Speed (asked by the user, played 2026-12-13):** `Config.Speeds`, 30 to 210 in 30 upgrades, each step
  bigger than the one before. Above 210 players slide past the cores.
- Robots of old teams walk on the land, with free spaces if needed. No power, no Titan, no gates.
- **Played, no errors:** Scrap and Wind-Up at 30 home; Battery at 33 caught, the same robot back, at 39
  home; Laser at 57 home; the player always got the robot that stood there; an event core locked for 10
  seconds, then Thunderam from it; an old save with a team; 60 frames a second.
- **Not checked:** Fusion and Starcore by hand, a phone, two players.
- `ServerStorage.GuardModels` and `guards/` are unused now. `tools/build_guards.py` isn't needed.
- Worlds 2 to 6 need for each biome: an entry in `Config.Biomes` and 5 robots in `Config.BiomeRobots`. A
  test checks this. 25 robots are free, enough for 5 biomes; 25 more biomes need 125.

**Worlds 2 to 6: wait for the new robots** (decided by the user on 2026-12-13). The 25 biomes stay scenery
until the 50 new robots of the robots chat are ready. Don't build the stopgap with reused robots.
- Then each biome needs rarities in `Config.Biomes` and 5 robots in `Config.BiomeRobots`. With 100 robots
  in total some still come back in several biomes.
- Model speeds planned: Galaxy 159, Black Hole 183, Infinity 210, from worlds 4, 5 and 6.
- The money is worked out then. Idea from before: robots from later worlds earn more (x2 per world).
  Not together with the full income of Galaxy and higher.
- Giants (proposed: up to 50 studs long, 24 wide) stand lengthwise behind their core, centre at x 29;
  `makeModel` in `Main` can't do that yet.
- Until then upgrades 16 to 30 ($50K to $3B) have only World 1 to pay for them: in the simulation a player
  who buys them all earns $15,400 a second after 5 hours instead of about $22,000.

## Older notes

- **Pick a game name.** "Steal a Robot" and "Steal a Core" are taken. Suggested: Rob a Bot
  (favourite), Core Heist, Bot Heist, Grab a Core, Bot Burglars. They didn't show up in Roblox's
  own search, but that search hides small games and the web searches were mostly blocked, so
  check again before publishing. Search without an account:
  `https://apis.roblox.com/search-api/omni-search?searchQuery=<name>&pageType=all&sessionId=1`.
- **Fighting between players:** decided on 2026-12-13, only cores carried on the road can be stolen,
  never robots. Rules in `gameplay.md`. Next: write the spec, after the runs are played.

- The order of the work and the list of 32 new robots are in `docs/roadmap.md`.
- **Cores Galaxy, Black Hole, Infinity:** uploaded on 2026-12-13, ids in
  `cores/roblox_assets.json`. Don't upload them again. Not in the place, `Config` or
  `rarities.json` yet: they have no robots until World 4.

- **Prices:** the speed prices of worlds 2 to 6 now assume 12 earning robots and events.
  Work them out again if the maximum of 12 changes.

- **The robot beside a core** (user, 2026-12-13): exactly the robot the player gets from it, from
  the robots that exist. So it must be chosen when the core appears.

- `tools/economy.py` has its own copy of the chase rule and the arenas. Change it together with
  `Chase` or `Events`, then check the money again. It doesn't know `GuardKeepsUp`.

**Power Core effects** (`src/shared/CoreEffects.luau` has the settings,
`src/client/CoreEffects.client.luau` shows them): each rarity has its own movement and glow setting (`shines`; see the 2026-12-14 decision).
They work on every model tagged "Core". Checked in Studio: all
7 on display, on the road, carried, and sent back after being caught. 88 tests pass now.
Not checked: carrying a Laser core or Starcore by hand (the beam goes off, only in
tests), phones.

**Robot levels:** checked in Studio: an old save, levelling up, joining the team and
going back, a restart. Not checked by hand: the "you need more money" message and the
warning when replacing a levelled robot.
