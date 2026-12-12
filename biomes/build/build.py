"""blender -b --factory-startup --python biomes/build/build.py -- [biome ids]

Builds a preview of each whole biome: models/<id>.glb and renders/<id>.png."""
import importlib.util
import json
import math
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
props = load("biome_props", ROOT / "biomes/build/props.py")
rb.STATUS = ROOT / "status/biomes.json"
COLORS = {"primary": "#888888", "secondary": "#666666", "glow": "#ffffff"}


def make(prop):
    """Returns (root object, offset that undoes finish()'s centring, triangles)."""
    r = rb.Robot(COLORS)
    getattr(props, prop)(r)
    lo, hi = r.bounds()
    root, tris, _ = r.finish(prop, hi.z - lo.z, 1e9)
    return root, ((lo.x + hi.x) / 2, (lo.y + hi.y) / 2, lo.z), tris


def main():
    want = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    layout = json.loads((ROOT / "biomes/layout.json").read_text())
    bad = 0
    for b in json.loads((ROOT / "biomes/biomes.json").read_text()):
        i = b["id"]
        if want and i not in want:
            continue
        rb.mark(i, "building")
        try:
            bpy.ops.wm.read_factory_settings(use_empty=True)
            cam = rb.studio()
            bpy.context.scene.render.resolution_x, bpy.context.scene.render.resolution_y = 1200, 800
            cam.data.clip_end = 8000
            col = bpy.context.scene.collection
            scene = bpy.data.objects.new(i, None)
            col.objects.link(scene)
            # Ground. The preview is centred on the biome, and +Y runs away from home.
            g = rb.Robot(COLORS)
            g.box(b["road"], (0, 0, -.5), (80, 300, 1), bev=0)
            for s in (-1, 1):
                g.box(b["ground"], (s * 54.5, 0, -.65), (29, 300, .7), bev=0)
            if i == "volcano":
                g.box(b["ground"], (0, 172.5, -.65), (138, 45, .7), bev=0)
            for w in layout[i]["walls"]:
                g.box(b["wall"], (w["x"], w["y"] - 150, w["height"] / 2 - 1), (w["across"], w["along"], w["height"]), bev=0)
                g.box(b["wall_top"], (w["x"], w["y"] - 150, w["height"] - .4), (w["across"] + 1, w["along"], 1.2), bev=0)
            lo, hi = g.bounds()
            root, total, _ = g.finish("ground", hi.z - lo.z, 1e9)
            root.rotation_euler.z = math.pi  # finish() turned it round
            root.location = ((lo.x + hi.x) / 2, (lo.y + hi.y) / 2, lo.z)
            root.parent = scene
            made = {}
            for p in layout[i]["pieces"]:
                if p["prop"] not in made:
                    made[p["prop"]] = make(p["prop"])
                src, off, tris = made[p["prop"]]
                total += tris
                spin = bpy.data.objects.new(p["prop"], None)
                col.objects.link(spin)
                flat = p["prop"].endswith("_road") or abs(p["x"]) < 40
                spin.location = (p["x"], p["y"] - 150, 0 if flat else -.3)
                spin.rotation_euler.z = math.radians(p["turn"])
                spin.scale = (p["scale"],) * 3
                spin.parent = scene
                for c in src.children:
                    o = bpy.data.objects.new(c.name, c.data)
                    col.objects.link(o)
                    o.parent = spin
                    o.rotation_euler.z = math.pi
                    o.location = off
            for src, _, _ in made.values():
                for o in (*src.children, src):
                    bpy.data.objects.remove(o, do_unlink=True)
            bpy.context.view_layer.update()
            everything = [o for o in bpy.data.objects if o.type == "MESH"]
            scene_proxy = type("Root", (), {"children": everything})
            tmp = ROOT / f"biomes/renders/.{i}.png"
            rb.shoot(cam, scene_proxy, tmp, (.55, -1, .62), 1.5)
            os.replace(tmp, ROOT / f"biomes/renders/{i}.png")
            bpy.ops.object.select_all(action="DESELECT")
            for o in bpy.data.objects:
                if o.type in ("MESH", "EMPTY"):
                    o.select_set(True)
            tmp = ROOT / f"biomes/models/.{i}.glb"
            bpy.ops.export_scene.gltf(filepath=str(tmp), export_format="GLB", use_selection=True, export_yup=True)
            os.replace(tmp, ROOT / f"biomes/models/{i}.glb")
            rb.mark(i, "done", total)
            print("OK", i, "pieces", len(layout[i]["pieces"]), "tris", total, "props", {k: v[2] for k, v in made.items()})
        except Exception as e:
            bad += 1
            traceback.print_exc()
            rb.mark(i, "failed", 0, str(e)[:200])
    print("FAILED", bad)


if __name__ == "__main__":
    main()
