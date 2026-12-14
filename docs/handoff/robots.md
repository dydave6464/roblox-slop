# Robots: sculpting, giants, aura, eyes, sizes, movements

Moved out of `HANDOFF.md` on 2026-12-14. START HERE in `HANDOFF.md` wins when something here says something else.

## CONTINUE HERE (2026-12-14)

**This section wins when something below says something else.** Older sections still say "waits for the choice" or name preview
pages that are gone.

**The job (asked by the user):** every robot gets the new look: sculpted by hand from anatomy, with a painted texture, clearly a robot
(armour plates, bolts, cables), fierce, eyes that fit and blink, never circles. The user refused shapes "pasted together"
and the living machines (`remake.py`): **never upload the 53 remade robots or the 23 other giants in that look.**

| Robot | State |
|---|---|
| Reactosaur (Fusion) | Sculpted, uploaded, in the place and played |
| Rollalog (Scrap), Lunawolf (Galaxy) | Sculpted and liked by the user, who said yes to these 2 uploads (2026-12-14). Not exported or uploaded yet |
| Kettlebop, Cheetorque | In the place in the older living look; still to sculpt |
| **Next: Starcore**: Novawyrm, Astrolarch, Cosmowhale, Supernovix | Not started |
| The 47 other robots in `robots.json`, and 23 giants (Eternadragon stands in `GiantDisplay` in the older look) | Not started. Rarest first, in groups. 76 to go in all |

The user's yes for uploads covers Reactosaur, Rollalog and Lunawolf. All others are shown moving in the browser first. The second upload they allowed, for the aura, wasn't needed and wasn't used.

**How to make the next ones:**
1. Read `reactosaur` and `lunawolf` in `robots/build/designs_sculpt.py` as examples, and the docstrings in `sculpt.py`. Look at the old
   design in `designs.py` and its movement in `motion.py`: **keep the part names and joints** (also needed for event growths and
   the planned sleeping poses). Movements that find parts by place need `remake.by_name`, as Rollalog does.
2. Look at it: `blender -b --factory-startup --python robots/build/sculpt_look.py -- OUT id` (head, front, back, side, texture), film it with
   `sculpt_preview.py -- film OUT id`. One or two Blender processes: four ran the Mac out of memory. Building takes 1 to 3 minutes.
3. Less metal and lighter dark colours than Reactosaur: dark metal turns nearly black in Roblox.
4. Show the group moving, old beside new, in the browser. Say how many uploads it is. **Wait for the yes.**
5. Add the name to `SCULPTED` at the end of `designs.py` (giants: see `export_roblox.py`, they come from `designs_giants.py`). Export; check that
   every `Skin` mesh has tangents and the .glb has 3 pictures. Upload with `tools/upload_models.py ... --again`, then
   `tools/build_robots.py <ids>`, `robots/build/export_mutation.py`, sync, tests, `tools/build_event_display.py`, one Play.
   The aura comes by itself. Delete the page.

**Open:** Kettlebop's and Cheetorque's turn; 15 giants not approved yet (show them sculpted); putting the giants in the game (rarities
Galaxy, Black Hole, Infinity: income, hatching time, sizes, biomes, room beside a core, prices; its own plan); 26 more new robots were
proposed and never designed. **Not tested:** a phone, the frame rate with many textured robots or auras.

## 50 new robots, rarer = bigger (2026-12-13, designs only, nothing in the game or uploaded)

**Decided by the user:** twice as many robots, the new ones rarer. Old robots are resized too, so every
rarity is bigger than the one before. Longest side in studs: Scrap 9-11, Wind-Up 12-14, Battery 15-17,
Turbo 18-20, Laser 21-23, Fusion 25-28, Starcore 30-34, Galaxy 36-39, Black Hole 42-45, Infinity 48-50.
Worlds 2 to 6 wait for these robots; no filling with repeated robots, no x2 income per world.

**Proposed, not approved:** 3 Turbo, 6 Laser, 8 Fusion, 9 Starcore, 9 Galaxy, 8 Black Hole, 7 Infinity.
Income 60M / 2B / 80B (since the big money; was 10,000 / 50,000 / 250,000) and model speeds 159 / 183 / 210 for the last three, nothing above 210.

- **The furry wolf** (`smooth.py`, `wolf.py`) was the trial before that. Its fur comes back as strands of light on
  the moon wolf. Delete `wolf.py` when that robot is done; `designs_living.py` still uses its `tube()`.
- **Sculpted robots with real texture: chosen by the user for all robots (2026-12-14).** It replaces the living machines,
  which still looked like "squares and circles pasted together" and had no texture. `robots/build/sculpt.py`: each body is
  sculpted from lofts with muscles, plates, bolts and scales on a fine mesh, thinned out, its detail baked into 1024
  pictures (colour; roughness and metal; normal). One mesh per moving part, lights apart. By hand in
  `designs_sculpt.py`: Reactosaur, Rollalog, Lunawolf. Films: `sculpt_preview.py`. Finished ones go in `SCULPTED` at the
  end of `designs.py`; Rollalog's movement also needs `remake.by_name`. Export, upload and `build_robots.py` carry the pictures.
  **Reactosaur is uploaded, in the place and played, not saved to Roblox yet:** moves, blinks, no errors, 194 tests pass; 24 of
  them take 25 extra draw calls (24 old Krakeniums 73), 19,000 triangles each. Not checked: a phone, real frame rate.
  - Event looks: the texture hides the event's skin. Tried: tinting it looks muddy, **removing the SurfaceAppearance looks
    good** (gold, ice, lava). Done by the events chat in
    `src/shared/Skins.luau` (from tier 2 the texture comes off, tier 1 keeps it; 199 tests pass). Crown and growths sit well.
  - **New aura: chosen by the user (2026-12-14): a soft edge of light. In the place and played, no upload needed.** It replaces
    the hexagon scales on every Laser, Fusion and Starcore robot, sculpted or not, also from events. How: `addAura` in
    `RobotLooks.client` copies every bigger mesh of the robot, 0.05 studs larger, in the material ForceField, which only shines
    at the edges. **A Transparency below 0 makes it stronger and wider** (calm -0.65, top -4.2; at -20 it covers everything); Roblox's docs
    don't mention this, so look at it again after a Studio update. `src/shared/Aura.luau` has the colours, strength and the wave
    (4 seconds, tail to head), tests in `tests/aura.spec.luau`. A copy has the attribute `Of` (its mesh) and `RobotMotion` moves it
    along. Only the 10 nearest robots, 5 on touch. Rare old robots are no longer darkened. Gone: `Scales`, `ScaleSpots`,
    `export_scales.py`, `build_scale.py`, `AuraScale`, `Skins.darken`, and the page with the 5 designs. 200 tests pass.
    Not checked: a phone, the frame rate (the copies double the triangles of those 10 robots).
    For later: light out of the texture also works (`EmissiveMaskContent`; a LocalScript may change `EmissiveStrength`).
  - Dark metal gets nearly black in Roblox: use less metal and lighter darks in the next ones.
  - **Next:** Rollalog and Lunawolf, then about 75 others by hand in groups; show each group, then upload after a yes.
    Keep the part names, also for the planned sleeping poses. The pages of the 53 and 24 living machines are deleted;
    their designs stay as a model for the sculpting. Never upload those.
- **Living machines for ALL robots (chosen by the user, 2026-12-13):** smooth bodies of curved armour plates with
  light in the seams. Spec `docs/superpowers/specs/2026-12-13-living-machines-design.md`. Kettlebop, Cheetorque and
  Eternadragon are done in `designs_living.py` and `motion_living.py`, pass the checks and export in today's format
  (no bones, no script changes). **Uploaded and seen in Play (2026-12-13):** they move and blink, no errors, 176 tests pass.
  Kettlebop and Cheetorque replaced the old ones; Eternadragon only stands in `workspace.GiantDisplay`
  (`tools/build_giant_display.py`), because Main doesn't know its rarity. **Not saved to Roblox yet.** Not checked: a
  phone, the frame rate (Studio holds itself at 15 in the background). To fix with the next upload: small
  see-through slits at Kettlebop's spout; colours look brighter in Roblox than in Blender, so make them darker.
  **The user said to do all other robots the same way;** show each group before uploading it.
  `robots/build/remake.py` does it by itself: it runs an old design, melts its soft shapes into one body and cuts
  plates and seams; eyes, teeth, spikes, parts and movement stay. All 24 giants use it (end of
  `designs_giants.py`), about 20,000 triangles each, about 25 seconds to build. Films:
  `robots/preview-giants/index.html`, to show the user. **The page is shown to the user; wait for their choice before
  uploading** (24 uploads; Eternadragon is done). An eye now always hangs on the part it was drawn with.
  Old robots: `remake(design, triangles, movement=...)` and `by_name(movement)` also handle designs that find
  their parts by place. **All 53 work and are filmed:** `robots/preview-remade/index.html`, shown to the user;
  wait for their yes before uploading (53 uploads). The 24 giants were built again with
  the repaired `remake.py` (2026-12-14): same look as on their page. Upload the 4 Starcore robots first and test the
  speed with many robots before the rest. 9,500 to 21,800 triangles each. Still to do after the yes:
  register `remake` and `by_name` in `designs.py` and `motion.py` (triangles by rarity: scrap 8000, wind-up 9000,
  battery 9500, turbo 11000, laser 12000, fusion 13500, starcore 15000, event 10000), then export. Then delete the
  preview folder. Eyes that drown in the thicker body now come forward (`lift`). 13 robots that still
  had round eyes got a fitting one in `eyes.py`. After an export: `export_mutation.py`, `build_event_display.py`; keep the part names `body` and `head`.
- **24 giants designed, none uploaded.** The first 9 are approved by the user (2026-12-13). The other 15 wait for their choice (Galaxy: Lunawolf, Gorillaxy, Cometaw, Meteorhino, Galagriff, Ursanova; Black Hole: Singolem, Abyssangler, Cerbervoid, Eclipsatops, Nullipede; Infinity: Aeonsphinx, Foreversaur, Infinishogun, Starviathan; files `designs_giants_more.py` and `motion_giants_more.py`). All under 5,000 triangles, 0 movement problems, at most 24 studs wide where players run: `robots/preview-giants/index.html`. Shapes
  `robots/build/designs_giants.py`, movements `motion_giants.py`, pictures `giants_preview.py`. Suggested
  biomes: Spiralynx Snow, Galaxolotl Frozen Deep, Orbitoise Ancient Ruins, Umbrachnid Underworld,
  Gravitaur Volcano, Voidwyrm Dragon Peak, Infinicorn Nebula, Eternadragon Edge of Time, Omegatron Moon.
- **Asked by the user after the first version:** every giant fierce (instead of dropping the lynx, the
  tortoise and the unicorn), and the feet of all robots reviewed. Second version is on the same page: all 9
  under 5,000 triangles and 0 problems in the movement check. Cats, bulls and horses now use `beast()` and
  `stride()`: legs with a wrist or hock that fold when lifted. Use these for new four-legged robots.
- **Legs of old robots repaired, in the place:** `leg()` in `motion.py` let the knee jump to the other side
  in the middle of a step: Cheetorque, Prowlaser, Plasmastodon, Ampaca, Thunderam. Prowlaser and
  Plasmastodon also stepped in the wrong order. `check_motion.py` now finds both (FLIP, ORDER).
- **On the road:** at most 24 studs wide where players run (measured: 24.3). Higher up some are wider, the
  dragon's wings 44.6. Giants stand lengthwise behind their core, centre at x 29. `makeModel` in `Main`
  turns every model to the road and only knows `Radius`, so this is new there.
- Each new rarity also needs a hatching time in `Config.HatchSeconds` (planned by the hatching chat: Galaxy 5400,
  Black Hole 10800, Infinity 21600; a test checks it).
- 100 robots for 150 places: some live in several biomes, so the test "one biome only" has to change.
- **Robot eyes, in the place (2026-12-13), not saved to Roblox yet:** every robot its own fitting eye, never a
  circle, and they blink. 39 old robots uploaded again and approved; ids in `robots/roblox/assets.json`, the
  old ones under `before`. `robots/build/eyes.py` has the 21 kinds; the giants have angry slits. The light of an
  eye is its own part (`blink0`, `blink1`) that sinks into the dark plate: `blinks` in the exported json,
  `Motion.blink`, `RobotMotion`. Seen in Play: all blink 2 or 3 times in 9 seconds, no errors, 147 tests pass,
  event looks don't cover them. Frame rate not measured: Studio held itself at 15 in the background, with
  the movement script on and off. The other 16 old robots keep their old eyes and don't blink.
- **Uploading a robot again:** export, `tools/upload_models.py robots <user id> <ids> --again`, `build_robots.py`,
  `export_mutation.py`, `build_event_display.py`, sync.
- Every new robot has a part called `head`; the event looks need it.
- Still to test: 12 giants on one land, two in one biome, a phone. Then the money, once, for everything.

## Aura and sizes (2026-12-13)

- **Sizes (2026-12-13, in the place, played).** The old aura (dragon scales) is replaced, see "New aura" above. The user's rule
  for auras stays: one with the model, nothing sticks out, no flames.
  - Sizes: `Main` scales the copies when the server starts (`Sizes.luau`). RobotDisplay and EventRobotDisplay keep the old sizes.

## Robot movements

Reviewed on 2026-12-13 after the user saw parts sliding apart. Legs are now joined
to the body at the hip, bend at the knee and keep their feet on the ground
(`Moves.leg` in `robots/build/motion.py`). After any change to a robot, run
`blender -b --factory-startup --python robots/build/check_motion.py -- [ids]`. It
must report 0 problems: no joints sliding apart, no parts cutting through each
other, nothing below the ground.

The file must hold **one** clip with every part in it; the live page plays only one.
Until 2026-12-13 each part had its own clip, so on the page only one part moved.
`build.py` now fails when that happens. Always check movements on the live page itself,
not only in Blender.

## Older notes

- **50 robots are in the game** with their movements: every robot of the 7 old rarities.
  Checked in Studio: all walk the right way on a land, 60 frames a second on this Mac.
  6 to go, the giants of the 3 new rarities, which can only be found from World 4.

- **Movements:** no floating. Each robot moves by its type. New looks are shown on the live page
  first and only uploaded after a yes.

**Robots that really move (2026-12-13):** the 24 robots are uploaded with moving parts
(`robots/roblox/assets.json`; never upload these again) and built into the place. The
floating is gone. Checked in Studio: all 24 move on display at 60 frames a second, on docks,
in the team and in a fight; a resting robot stands still; plugging in and replacing still
work. 106 tests pass. Not checked: phones, two players.
