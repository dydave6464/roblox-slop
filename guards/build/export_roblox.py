"""blender -b --factory-startup --python guards/build/export_roblox.py -- [guard ids]

Writes guards/roblox/<id>.glb (the shapes, standing still), <id>.json (chasing) and
<id>-sleep.json (sleeping), as robots/build/export_roblox.py does for the robots.
"eyes" lists the meshes that are red when the guard is awake."""
import importlib.util
import json
import pathlib
import sys

import bpy

HERE = pathlib.Path(__file__).resolve().parent
spec = importlib.util.spec_from_file_location("guard_build", HERE / "build.py")
guards = importlib.util.module_from_spec(spec)
spec.loader.exec_module(guards)  # also makes robots/build importable
import export_roblox as robots  # noqa: E402


def main():
    want = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    out = HERE.parent / "roblox"
    out.mkdir(exist_ok=True)
    for guard in json.loads((HERE.parent / "guards.json").read_text()):
        if want and guard["id"] not in want:
            continue
        made = {}
        for state in guards.motion.STATES:
            bpy.ops.wm.read_factory_settings(use_empty=True)
            r, m = guards.make(guard, state)
            root, _, _ = r.finish(guard["id"], guard["height_studs"] / 2, limit=99, motion=m)
            made[state] = robots.pack(r, m, root)
            if state == "chase":
                robots.write_shapes(out / f"{guard['id']}.glb", root)
        chase, sleep = made["chase"], made["sleep"]
        places = lambda d: {n: (x["part"], x["center"], x["size"]) for n, x in d["meshes"].items()}
        if places(chase) != places(sleep) or chase["pivots"] != sleep["pivots"]:
            raise ValueError(f"{guard['id']} is built differently asleep")
        chase["eyes"] = [n for n, x in chase["meshes"].items() if "#" + x["color"] == guards.AWAKE.lstrip("*")]
        robots.write(out / f"{guard['id']}.json", chase)
        robots.write(out / f"{guard['id']}-sleep.json", sleep)
        print("EYES", chase["eyes"])


if __name__ == "__main__":
    main()
