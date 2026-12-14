# Living machines: one smooth style for all robots

Chosen by the user on 2026-12-13, after seeing Kettlebop, Cheetorque and Eternadragon: "i like it lets follow that
for all". Reason: robots made of balls and blocks look rough. They must be smooth, but still clearly robots.

## The style

- One flowing body, like an animal. Curved armour plates cut from that body's own surface, with thin gaps.
- A dark inside that shows at the joints and in the gaps. Light in some of the seams.
- Eyes of light on black glass: a shape that fits the robot, never a circle, and they blink.
- Small machine details: exhausts, vents, engines, cables. Fur only for a few (the moon wolf), as strands of light.
- The rarer, the richer (proposal, shown to the user):

| Rarity | Material |
|---|---|
| Scrap | stained copper and iron |
| Wind-Up | brass and painted tin, a key |
| Battery | shiny plastic with light |
| Turbo | racing paint and carbon |
| Laser | black armour, sharp light |
| Fusion | heavy armour, a glowing core |
| Starcore | dark metal, stars and gold |
| Galaxy, Black Hole, Infinity | star fur; burning rings; pearl and rainbow light |

Names, animals, rarities, sizes and eyes stay as approved. So do the 24 giants as ideas.

## How it is built

- `robots/build/machine.py`: a `Machine` melts soft shapes into one surface and cuts plates from it. `pour()` puts the
  result in a normal `Robot`, so movement, `check_motion.py` and `export_roblox.py` work as before.
- Plates don't bend. Each one belongs to one part, so the game needs **no bones and no new scripts**: `RobotMotion`,
  blinking, dragon scales and event looks stay.
- One colour for each mesh, as now. Parts `head` and `body` must exist; the body must be the biggest part.
- Shapes in `designs_living.py`, movements in `motion_living.py`. A robot moves from the old files to these when it is
  done; its old design is deleted after its upload.

## Limits for each robot

| | Now | New |
|---|---|---|
| Triangles | 5,000 | about 11,000 (common), 17,000 (middle), 31,000 (giant); measured on the first three |
| Meshes | 12 to 49 | 23, 69 and 86 on the first three; aim for at most 60 |

These are guesses until the test in the game: 12 robots on one land, on this Mac and on a phone. If it is too slow:
fewer triangles first, then fewer colours.

## Order

1. **Test with three** (3 uploads, after the user's yes): Kettlebop, Cheetorque, and Eternadragon only as a display.
   Check looks, walking, blinking, scales, event looks, frame rate, a phone.
2. Old robots and new giants, one rarity at a time, shown to the user before each upload: Infinity, Black Hole, Galaxy,
   then Starcore down to Scrap. 79 robots in total, so about 76 more uploads.
3. After each upload: `export_scales.py`, `export_mutation.py`, `build_event_display.py`, sync, tests, one Play.
4. The giants also need: rarities and income in `Config`, `RobotLengths`, `HatchSeconds`, room beside a core, prices
   (`tools/economy.py`). That is its own plan.

Old saves stay valid: ids don't change.
