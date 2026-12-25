# Wings in Blender: how to make one
One file per wing, `tools/blender/wings/<wing>.py`, with `build(w)`; copy `phoenix.py` (feathers, plumes) or `mechanical.py` (plates, joints).
`PAIR = 14000` at the top only for mythical and exclusive wings (else 9,000 triangles for both sides). `<wing>` is also the palette name in `guns/kit.py`.

    blender -b --factory-startup --python tools/blender/wings/build.py -- <wing> <out folder> <palette> [behind,quarter,side,poses]
    tools/blender/wings/export.sh <folder for the numbers> assets/models <wing>
    blender -b --factory-startup --python tools/blender/wings/check.py -- assets/models <folder of the numbers> <wing>

More views: `backquarter, top, close, black` (outline) and `behind@Tip:1.2` (1.2 studs round a point). A `FAULT` line means: no export possible.

## Axes
- Model the RIGHT wing only: +X right, +Z up, character looks along +Y, the player's camera is at -Y. Roblox = (x, z, -y). 1 unit = 1 stud.
- Origin: on the back between the shoulder blades. Floor at z = -3.35, head from 0.7 to 1.85, shoulder 1 to 2 studs out.
- `way(angle, back)`: 0 outward, 90 up, -90 down; `back` degrees towards the player's camera.
- Bone axes: Y along the bone, Z out of the back, X to the trailing edge. Angles (x, y, z) = `CFrame.Angles`: z + raises, x + bends back, y twists; left wing (x, -y, -z).

## Order of work
1. `w.arm(root, elbow, wrist, end)`: an S, the wrist high, 1 to 1.6 studs behind the back.
2. Bones: `w.row_bones(...)` for feathers, `w.chain(name, points, parent, kind)` for fingers and ribbons, `w.bone` for one plate.
   At most 34 a side. Kinds: arm, feather, skin, ribbon, plate, engine, piston. stiffness 1 = stiff, delay = seconds behind the SHOULDER (tip 0.3).
3. Shapes. Every shape takes a slot (`body`, `second`, `metal`, `light` = neon, `glass`) and `weights`.
4. `w.point("Tip", ...)` and `w.point("Aura", ...)`, `w.poses["up" | "down" | "fold" | "settle"]` (`w.flap(amount)`, `w.aim(pose, bone, way(...), normal)`, parents first).
   `settle` = standing and walking: about 60 % open, lowered, tips above the floor, at most 70 % of the span wide. The build prints how it does.
   `w.style` (bird, robot, dragon, crystal, insect, floating, cloth) says how it moves; set by the name of the wing, see `STYLES`.
5. Look, change, look: behind, quarter, `black`, then `poses`.

## Shapes
| Call | For |
|---|---|
| `feather(slot, base, direction, length, width, bend, curl, notches, shade, inlays, path)` | one feather; `path=points` makes a plume |
| `row(n, slot, base, angle, length, width, groups or weights or weights_at, lift, stack, roll, each, ...)` | a row; `lift` + is nearer to the player |
| `ribbon`, `skin(slot, chain1, chain2, across, down, sag, scallop, tears)` | cloth and light; bat and dragon skin |
| `tube`, `plate(slot, outline, origin, along, ...)`, `lathe(slot, profile, origin, axis, ...)` | arm, horn, hose; armour; round parts |
| `crystal(slot, base, direction, length, width, sides)`, `piston(name, bone1, p1, bone2, p2)` | crystals; two bones that look at each other |

- A LIST is a set of keys over the row or length (`length=[7, 8, 5]`); a PAIR `bend=(40, -110)` is an S curve (first and last strength).
- A covert row needs about the same `back` and `curl` as the row under it, else it sinks into it; move it with `lift` (0.12, 0.24, 0.34).
- bend + goes to the trailing edge, curl + to the player.
- `inlays`: thinner shapes inside a feather that show on both sides (neon core, glowing tip). On an inlay raise `rise`: 0.014, 0.03, 0.055 ...
- `weights`: bone name, chain name, `"root"` (does not move), `w.follow(chain)`, `w.mix(a, b, share)`, `w.between(groups, u)`. At most 4 bones a point.

## Both sides visible
Roblox draws only front faces. Every shape here is a closed thin solid (a feather: leading edge, ridge, trailing edge, underside; 8 triangles a step),
so no doubled faces and no DoubleSided are needed. `add` refuses open shapes. Count both sides: 6 steps = about 44 triangles.

## Colour
Vertex colours multiply the slot's colour in the game: 1 = full colour, never above. Dark at the quill and under the next layer, light at the tip.
Use greys or slight tints (a strong tint spoils the mutation colours). Neon as rim, core or gap, 10 to 15 % of what one sees.

## Budget that worked (one side, phoenix)
19 flight feathers, 16 flame tongues behind them, coverts 17 + 18 + 19, 15 on the front, 8 licks on the edge, 2 plumes = 6,848. A common wing has 4,500:
about 12 + 12 + 14 feathers, fewer `steps` (coverts 3, flight 5) and inlays only on the long ones.

## Movement
`motion.py` = plain functions of time for Luau: `pose(data, clip, t, side)` reads a `State` (walk, fly, steps, turn, ...) `delay` seconds late for each bone and mixes shares of your poses
with a few degrees of the style (one function each; numbers in `FLIGHT`, gestures in `OWN`). Aim pistons last. Good poses = good movement.
`blender ... --python tools/blender/wings/preview.py -- <wing> <folder> [idle,walk,fly] [gesture=stretch] [frames=0,20]` makes `<wing>-idle.gif` ...; aura stand-ins: `AURAS`.
A pose may have 6 numbers: 3 angles + 3 studs along the bone's own axes (floating pieces). Check: head free, nothing through legs, floor or other wing.

## Example
```python
from mathutils import Vector as V
from kit import way

def build(w):
    root, elbow, wrist, end = V((0.4, -0.15, 0)), V((1.1, -0.5, 0.5)), V((1.8, -0.7, 1.7)), V((2.6, -0.8, 2.0))
    w.arm(root, elbow, wrist, end)
    flight = dict(base=[end, wrist, elbow, V((0.8, -0.35, 0.2))], angle=[35, -20, -60, -80], length=[2.8, 2.7, 2.0, 1.5],
                  back=12, bend=(25, -60), curl=15)
    groups = w.row_bones([(0, "f1", 2, "hand"), (0.3, "f2", 2, "hand"), (0.65, "f3", 2, "arm2"), (1, "f4", 2, "arm1")], **flight)
    tips = w.row(12, "body", width=[0.5, 0.55, 0.5, 0.4], groups=groups, roll=12, stack=0.01, shade=[0.45, 0.8, 1.0], **flight)
    w.row(12, "second", flight["base"], flight["angle"], [1.3, 1.2, 0.9, 0.7], 0.42, weights=w.follow("arm"), lift=0.12, back=12, curl=18, roll=12, steps=4)
    w.tube("second", [root, elbow, wrist, end], [0.14, 0.15, 0.12, 0.04], 6, steps=6, weights=w.follow("arm"))
    w.point("Tip", tips[1][-1][1])
    w.point("Aura", (0, -0.5, 0.6))
    w.poses["up"], w.poses["down"] = w.flap(1), w.flap(-1, arm=(40, 14, 8))
    w.poses["fold"] = fold = {}
    for bone, angle in (("arm1", 48), ("arm2", 82), ("hand", -52), ("f1_1", -78), ("f2_1", -80), ("f3_1", -82), ("f4_1", -84)):
        w.aim(fold, bone, way(angle, 20), V((0.6, -1, 0)))
```
