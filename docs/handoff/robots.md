# Robots: sculpting, giants, aura, eyes, sizes, movements

Moved out of `HANDOFF.md` on 2026-12-14. START HERE in `HANDOFF.md` wins when something here says something else.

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
  - **New aura (asked by the user: "realistic and smooth", instead of the hexagon scales), waits for the choice.** Page
    `robots/preview-aura/index.html`, made by `robots/build/aura_preview.py` (one process: four at once ran out of memory).
    Hard rule from the user: one with the body, nothing sticks out (flames refused, "fire from inside" liked).
    How: a picture of where the skin shines (`Sculpture.auras` in `sculpt.py`) becomes `EmissiveMaskContent` of the SurfaceAppearance,
    and a script changes `EmissiveStrength` and `EmissiveTint` for each body part: the wave from tail to head. Tried in Studio: it shows,
    and a LocalScript may change it in Play. The light is multiplied by the colour picture, so paint the lines bright there too.
    The rim (5) would be a second mesh close over the body.
    After the choice: upload Reactosaur again with the mask (ask first), replace the scales in `RobotLooks`, `Scales`, `ScaleSpots`,
    `tests/aura.spec.luau` (the gameplay chat handed them over), keep the colours and the 4 second wave. Robots without a texture
    keep the scales until they are sculpted. Event robots from tier 2 have no texture: they only show the event's own aura.
    Delete the page, `aura_preview.py` and the designs that were not chosen.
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
  had round eyes got a fitting one in `eyes.py`. After an export: `export_mutation.py`, `export_scales.py` (tell the
  hatching chat if a robot gets fewer than 25 scales), `build_event_display.py`; keep the part names `body` and `head`.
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

- **Aura and sizes (2026-12-13, in the place, played):** the user chose **dragon scales** "for now", bigger than in the
  preview: flat glowing scales on the skin of every Laser, Fusion and Starcore robot, with a wave of light from tail to head.
  Refused: flames and everything else that sticks out; an aura must be one with the model. The user's words on sizes:
  make the rarer robots bigger. The agreed sizes (longest side) are in `Config.RobotLengths`.
  - `src/shared/Scales.luau` (colours, speed, how many), `ScaleSpots.luau` (where; made by
    `python3 robots/build/export_scales.py`, no Blender, no upload; **run it again when a robot changes or is added**, a
    test checks it), `RobotLooks.client.luau`: `addScales` is the only place that fastens a scale to a robot.
  - The shape is `ReplicatedStorage.AuraScale`, made in Studio by `tools/build_scale.py`.
  - Sizes: `Main` scales the copies when the server starts (`Sizes.luau`). RobotDisplay and EventRobotDisplay keep the old sizes.
  - Event robots have their event look and, if they are rare, scales with a wave in the event's colour. Robots with and
    without an event each have their own limit of 10 nearest (5 on a phone).
  - Measured with 441 scales: no difference in computing time per frame. Not checked: a phone, 6 full lands.
  - **The aura is being redesigned by the robots chat** (asked by the user on 2026-12-14, "realistic and smooth"): about 5 moving
    designs first. It owns all aura files now. The hard rule stays: nothing sticks out of or floats around the body. The user did
    like "fire from inside".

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
