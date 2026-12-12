"""blender -b --factory-startup --python plots/build/build.py -- [plot ids]"""
import importlib.util
import json
import math
import os
import pathlib
import sys
import traceback

import bpy
from mathutils import Matrix, Vector as V

ROOT = pathlib.Path(__file__).resolve().parents[2]


def load(name, path):
    spec = importlib.util.spec_from_file_location(name, path)
    m = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(m)
    return m


robot_build = load("robot_build", ROOT / "robots/build/build.py")
from parts import Robot
plots = load("plot_designs", ROOT / "plots/build/designs.py")
robot_build.STATUS = ROOT / "status/plots.json"

COLORS = {
    "charging-station": ("#39424f", "#5b6778", "#39e6ff"),
    "robot-workshop": ("#9aa3ad", "#3f6fa3", "#4ade80"),
    "scrapyard-fort": ("#8f7a5f", "#c07a3a", "#ffb347"),
    "space-hangar": ("#b9c3d0", "#4a5a78", "#5ce1ff"),
    "neon-showroom": ("#20233a", "#3a3f63", "#35e0ff"),
}
# slot top height per design, so sample robots stand on the docks
TOP = {"charging-station": 1.2, "robot-workshop": .9, "scrapyard-fort": 1.05, "space-hangar": 1.0, "neon-showroom": 3}
SAMPLE = ["kettlebop", "cuckoolegs", "plowbert", "yetiblade", "novawyrm"]


def add_robot(root, rid, x, y, z):
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=str(ROOT / f"robots/models/{rid}.glb"))
    bpy.context.view_layer.update()
    new = [o for o in bpy.data.objects if o not in before]
    for o in new:
        if o.type == "MESH":
            o.data.transform(Matrix.Translation((x, y, z)) @ o.matrix_world)
            o.parent = None
            o.matrix_world = Matrix.Identity(4)
            o.parent = root
    for o in new:
        if o.type != "MESH":
            bpy.data.objects.remove(o, do_unlink=True)


def main():
    want = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    bpy.ops.wm.read_factory_settings(use_empty=True)
    cam, bad = robot_build.studio(), 0
    bpy.context.scene.render.resolution_x, bpy.context.scene.render.resolution_y = 1200, 800
    cam.data.clip_end = 5000
    for p in json.loads((ROOT / "plots/plots.json").read_text()):
        i = p["id"]
        if want and i not in want:
            continue
        robot_build.mark(i, "building")
        try:
            c = COLORS[i]
            r = Robot({"primary": c[0], "secondary": c[1], "glow": c[2]})
            getattr(plots, i.replace("-", "_"))(r)
            plots.person(r, 6, 34)
            lo, hi = r.bounds()
            assert max(-lo.x, hi.x, -lo.y, hi.y) <= 61, f"outside the plot: {lo} {hi}"
            shift = V(((lo.x + hi.x) / 2, (lo.y + hi.y) / 2, lo.z))
            root, tris, size = r.finish(i, hi.z - lo.z, 1e9)
            for (x, y), rid in zip(plots.SLOTS, SAMPLE):
                add_robot(root, rid, -(x - shift.x), -(y - shift.y), TOP[i] - shift.z)
            bpy.context.view_layer.update()
            tmp = ROOT / f"plots/renders/.{i}.png"
            robot_build.shoot(cam, root, tmp, (.5, -1, .72), 1.5)
            os.replace(tmp, ROOT / f"plots/renders/{i}.png")
            bpy.ops.object.select_all(action="DESELECT")
            for o in (root, *root.children):
                o.select_set(True)
            tmp = ROOT / f"plots/models/.{i}.glb"
            bpy.ops.export_scene.gltf(filepath=str(tmp), export_format="GLB", use_selection=True, export_yup=True)
            os.replace(tmp, ROOT / f"plots/models/{i}.glb")
            robot_build.mark(i, "done", tris, "Robots and figure are only there to show the size")
            print("OK", i, "tris", tris, "size", [round(v, 1) for v in size])
            for o in (*root.children, root):
                bpy.data.objects.remove(o, do_unlink=True)
        except Exception as e:
            bad += 1
            traceback.print_exc()
            robot_build.mark(i, "failed", 0, str(e)[:200])
    print("FAILED", bad)


if __name__ == "__main__":
    main()
