"""blender -b --factory-startup --python guards/build/build.py -- [guard ids] [--check]

Builds every guard awake (models/<id>.glb, renders/<id>.png) and asleep (<id>-sleep).
--check only looks for parts that slide apart or cut through each other."""
import importlib.util
import json
import os
import pathlib
import sys
import traceback

import bpy

HERE = pathlib.Path(__file__).resolve().parent
GUARDS, ROBOTS = HERE.parent, HERE.parent.parent / "robots/build"


def load(name, path):
    spec = importlib.util.spec_from_file_location(name, path)
    m = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(m)
    return m


sys.path.insert(0, str(ROBOTS))
designs, motion = load("guard_designs", HERE / "designs.py"), load("guard_motion", HERE / "motion.py")
import build as robots  # noqa: E402
import check_motion  # noqa: E402
from parts import FPS, Robot  # noqa: E402

AWAKE, ASLEEP = "*#ff3527", "#4a1d1c"


def make(guard, state):
    r = Robot(guard["colors"])
    r.eyes = AWAKE if state == "chase" else ASLEEP
    getattr(designs, guard["id"])(r)
    return r, getattr(motion, guard["id"])(r, state)


def check(guard, state):
    """The robots' check, on a guard."""
    class Design:
        pass

    class Motion:
        pass

    def design(r):
        r.eyes = AWAKE
        getattr(designs, guard["id"])(r)
    setattr(Design, guard["id"], staticmethod(design))
    setattr(Motion, guard["id"], staticmethod(lambda r: getattr(motion, guard["id"])(r, state)))
    check_motion.designs, check_motion.motion = Design, Motion
    return check_motion.check(guard)


def build(guard, state, cam):
    name = guard["id"] + ("" if state == "chase" else "-sleep")
    r, moves = make(guard, state)
    # Half the size in the game, like the robots
    root, tris, size = r.finish(name, guard["height_studs"] / 2, limit=99, motion=moves)
    sc = bpy.context.scene
    sc.render.fps, sc.frame_start, sc.frame_end = FPS, 0, round(moves.secs * FPS)
    root["go"] = [x * size.z / r.height for x in moves.go]
    sc.frame_set(0)
    bpy.context.view_layer.update()
    tmp = GUARDS / "renders" / f".{name}.png"
    robots.shoot(cam, root, tmp)
    os.replace(tmp, GUARDS / "renders" / f"{name}.png")
    bpy.ops.object.select_all(action="DESELECT")
    for o in (root, *root.children_recursive):
        o.select_set(True)
    tmp = GUARDS / "models" / f".{name}.glb"
    bpy.ops.export_scene.gltf(filepath=str(tmp), export_format="GLB", use_selection=True, export_yup=True, export_extras=True, export_animations=True, export_animation_mode="SCENE", export_anim_scene_split_object=False, export_force_sampling=True, export_optimize_animation_size=False)
    robots.check_clip(tmp, moves)
    os.replace(tmp, GUARDS / "models" / f"{name}.glb")
    print(f"OK {name:17} tris={tris} parts={len(moves.parts)} size={size.x:.1f}x{size.y:.1f}x{size.z:.1f}")
    for o in (*root.children_recursive, root):
        bpy.data.objects.remove(o, do_unlink=True)


def main():
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    only, want = "--check" in args, [a for a in args if not a.startswith("--")]
    bpy.ops.wm.read_factory_settings(use_empty=True)
    cam, bad = None if only else robots.studio(), 0
    for guard in json.loads((GUARDS / "guards.json").read_text()):
        if want and guard["id"] not in want:
            continue
        for state in motion.STATES:
            try:
                problems = check(guard, state)
                for (kind, a, b), (size, t) in problems:
                    print(f"CHECK {guard['id']} {state}: {kind} {a} / {b} {size:.2f} at {t:.2f}")
                bad += len(problems)
                if not only:
                    build(guard, state, cam)
            except Exception:
                bad += 1
                traceback.print_exc()
    print("PROBLEMS", bad)


if __name__ == "__main__":
    main()
