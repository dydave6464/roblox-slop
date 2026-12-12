"""blender -b --factory-startup --python cores/build/build.py -- [core ids]"""
import importlib.util
import json
import os
import pathlib
import sys
import traceback

import bpy

ROOT = pathlib.Path(__file__).resolve().parents[2]


def load(name, path):
    spec = importlib.util.spec_from_file_location(name, path)
    m = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(m)
    return m


rb = load("robot_build", ROOT / "robots/build/build.py")
designs = load("core_designs", ROOT / "cores/build/designs.py")
rb.STATUS = ROOT / "status/cores.json"


def main():
    want = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    bpy.ops.wm.read_factory_settings(use_empty=True)
    cam, bad = rb.studio(), 0
    for c in json.loads((ROOT / "cores/cores.json").read_text()):
        i = c["id"]
        if want and i not in want:
            continue
        rb.mark(i, "building")
        try:
            r = rb.Robot(c["colors"])
            getattr(designs, i.replace("-", "_"))(r)
            root, tris, size = r.finish(i, c["height_studs"])
            bpy.context.view_layer.update()
            tmp = ROOT / f"cores/renders/.{i}.png"
            rb.shoot(cam, root, tmp, (.45, -1, .4))
            os.replace(tmp, ROOT / f"cores/renders/{i}.png")
            bpy.ops.object.select_all(action="DESELECT")
            for o in (root, *root.children):
                o.select_set(True)
            tmp = ROOT / f"cores/models/.{i}.glb"
            bpy.ops.export_scene.gltf(filepath=str(tmp), export_format="GLB", use_selection=True, export_yup=True)
            os.replace(tmp, ROOT / f"cores/models/{i}.glb")
            rb.mark(i, "done", tris)
            print("OK", i, "tris", tris, "size", [round(v, 1) for v in size])
            for o in (*root.children, root):
                bpy.data.objects.remove(o, do_unlink=True)
        except Exception as e:
            bad += 1
            traceback.print_exc()
            rb.mark(i, "failed", 0, str(e)[:200])
    print("FAILED", bad)


if __name__ == "__main__":
    main()
