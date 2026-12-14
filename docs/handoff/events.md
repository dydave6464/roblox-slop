# Events: events, event cores, event robots and what they earn

Moved out of `HANDOFF.md` on 2026-12-14. START HERE in `HANDOFF.md` wins when something here says something else.

## Event looks on sculpted, textured robots (2026-12-14, in the place, played with Reactosaur)

`src/shared/Skins.luau` (moved out of `RobotLooks.client`) takes the texture off every part an event recolours: from tier 2 the
whole body, at tier 1 only trim that is its own mesh. Textures of rare robots without an event are not darkened: the user is
deciding whether sculpted robots keep the dragon scales. `tests/skins.spec.luau` checks it, 199 tests pass.

## Events are worth too little since the big money (2026-12-14, waits for the user's answer, nothing changed)

`tools/economy.py`, income after 5 hours compared with no events, alone / busy server (target +35 to 60%):
now +7% / +20%. Every event brings the rarer cores of its biome 5 times as often: +27% / +25%. Twice the bonus of every tier
(x2 becomes x3, x6 becomes x11): +23% / +37%. **Both together: +48% / +56%, proposed.** The spaces are reached equally fast.

## Older notes

- Several worlds and the events: the arena would appear in any biome of any world, also closed
  ones. Suggested by the events chat: one arena in every world with players in it. `Events:new`
  builds the list of biomes in one place.

- **Events** are in the place and played. An event shows only on its cores. Spec:
  `docs/superpowers/specs/2026-12-13-events-design.md`.
  - Files: `Events` (rules), `EventClock`, `Traits`, `TraitLooks` (looks as data), `EventView` (the
    line on screen), the effects in `CoreEffects.client`. `Main` connects them.
  - Not checked: two players, a phone, an event robot from a core
    in play, the frame rate.
  - **An event on the full hour too, and the Titan is out** (2026-12-13, in the place, played): the 5
    events take turns, one every 10 minutes (`EventClock.luau`). Code, tests, trait and Titanling are
    removed; its upload 101172813012683 stays on Roblox, unused. A Power Cut started by the clock was
    right to the second.
- **Content for every biome** (idea and looks approved by the user): cores get the shape of their
  biome, rarity is the colour and the glowing part, an event adds its own moving piece with 4
  tiers. World 1 is modelled (`cores/build/biome_shapes.py`, `event_pieces.py`; look at
  deleted page) and **uploaded on 2026-12-13**: 5 shapes and 5 event pieces, ids in
  `cores/roblox/assets.json`, never upload them again. Files: `cores/build/export_roblox.py`.
  - **In the place since 2026-12-13** (the user still has to save): `ReplicatedStorage.CoreModels`
    (`tools/build_cores.py`), and `CoreEffects.client` shows them: every core in Forest, Lake,
    Swamp, Jungle and Coral Reef gets the shape of its biome, every event core its event piece. In
    other biomes the rarity's own model stays. Played: all 20 looks, a real event, grabbing and
    carrying, no errors. Not played: a phone, 8 tier 4 cores together.
  - **Display of all 20 event cores** left of the spawn: `workspace.EventCoreDisplay`
    (`tools/build_event_display.py`), with "See all event cores" in the admin panel. The old "Show
    all looks" button is gone; `adminWorld.looks` in `Main` can go too.
  - **How an event changes a robot: Overgrown + Giant, with Aura** (user, 2026-12-13; table in
    `gameplay.md`). **In the place and played** (all 50 robots at tier 4, a real Thunderstorm with a
    chase, 10 tier 4 robots together: 50 frames a second). The user still has to save. Shapes:
    `robots/build/mutation.py`. Growths and crowns: `grow-*` in `cores/roblox/`. Where they sit:
    `src/shared/MutationSpots.luau`, made by `robots/build/export_mutation.py` (run again for new or
    changed robots, no upload needed). Game: `Traits.growth`, `copyRobot` in Main,
    `RobotLooks.client` (full look for the nearest 10 robots, 5 on touch screens), and
    `RobotMotion.client` moves the folder "Mutation". Not tested: a phone, two players, plugging in a
    tier 3 or 4 robot and seeing it walk on a land (a saved tier 2 one is bigger as it should be).
  - `EventRobotDisplay` was rebuilt at the new robot sizes (`Config.RobotLengths`). Run
    `tools/build_event_display.py` again whenever robots or sizes change.
  - **Thunderstorm pieces with flowing lightning:** uploaded and in the place (the new `event-storm`
    replaces 135229461155117). All comparison pages of cores and robots are deleted.
  - Events last 1 minute (user, 2026-12-13), a Gold Rush brings its second cores after 30 seconds.
  - No new robots for these biomes: the user doesn't want them now.
  - A tier 4 piece has up to 116 meshes and 11,600 triangles: check the frame rate, also on a phone.
- **No Titan** (user, 2026-12-13): dropped, not replaced. Don't build it.
- **Events never change guards. Only event cores glow.** Both decided by the user.
- **6 event robots:** uploaded (ids in `robots/roblox/assets.json`, never upload them again) and in
  `ServerStorage.EventRobots`. `tools/build_robots.py` puts them there.
