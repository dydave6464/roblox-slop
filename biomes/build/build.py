"""blender -b --factory-startup --python biomes/build/build.py -- [biome ids]   (VIEWS_ONLY=1: only the pictures from the road)
One at a time: two runs together both write status/biomes.json.

Builds a preview of each whole biome: models/<id>.glb and renders/<id>.png."""
import importlib.util
import json
import math
import os
import pathlib
import random
import sys
import traceback

import bpy
from mathutils import Vector as V

ROOT = pathlib.Path(__file__).resolve().parents[2]


def load(name, path):
    spec = importlib.util.spec_from_file_location(name, path)
    m = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(m)
    return m


rb = load("robot_build", ROOT / "robots/build/build.py")
sys.path.insert(0, str(ROOT / "biomes/build"))
props = load("biome_props", ROOT / "biomes/build/props_beyond.py")  # has the props of the other files too
rb.STATUS = ROOT / "status/biomes.json"
shapes = load("wall_shapes", ROOT / "biomes/build/wall_shapes.py")
COLORS = {"primary": "#888888", "secondary": "#666666", "glow": "#ffffff"}


def make(prop):
    """Returns (root object, offset that undoes finish()'s centring, triangles)."""
    r = rb.Robot(COLORS)
    getattr(props, prop)(r)
    lo, hi = r.bounds()
    root, tris, _ = r.finish(prop, hi.z - lo.z, 1e9)
    return root, ((lo.x + hi.x) / 2, (lo.y + hi.y) / 2, lo.z), tris


def make_shape(name):
    """A piece of natural wall or ground, like make()."""
    r = rb.Robot(COLORS)
    shapes.build(r, name)
    lo, hi = r.bounds()
    root, tris, _ = r.finish(name, hi.z - lo.z, 1e9)
    return root, ((lo.x + hi.x) / 2, (lo.y + hi.y) / 2, lo.z), tris


def natural(i, layout, scene):
    """The natural walls and ground in the colours of the biome, and puffs where Roblox will have smoke."""
    col, made, mats, rnd, total = bpy.context.scene.collection, {}, {}, random.Random(i), 0

    def mat(color, clear=0):
        if (color, clear) not in mats:
            m = mats[color, clear] = bpy.data.materials.new(f"nature{len(mats)}")
            m.use_nodes = True
            b = m.node_tree.nodes["Principled BSDF"]
            rgb = (*rb.lin(color.lstrip("*")), 1)
            b.inputs["Base Color"].default_value, b.inputs["Roughness"].default_value = rgb, .85
            if color.startswith("*"):
                b.inputs["Emission Color"].default_value, b.inputs["Emission Strength"].default_value = rgb, .8
            if clear:
                b.inputs["Alpha"].default_value = 1 - clear
                m.surface_render_method = "BLENDED"
        return mats[color, clear]

    for p in layout["nature"]:
        if p["prop"] not in made:
            made[p["prop"]] = make_shape(p["prop"])
        src, off, tris = made[p["prop"]]
        total += tris
        spin = bpy.data.objects.new(p["prop"], None)
        col.objects.link(spin)
        spin.location, spin.rotation_euler.z, spin.parent = (p["x"], p["y"] - 150, -.3), math.radians(p["turn"]), scene
        spin.scale = p.get("stretch", (1, 1, 1))
        for c in src.children:
            o = bpy.data.objects.new(c.name, c.data)
            col.objects.link(o)
            o.parent, o.rotation_euler.z, o.location = spin, math.pi, off
            o.material_slots[0].link = "OBJECT"
            o.material_slots[0].material = mat(layout["tints"][p["tint"]][c.data.materials[0].name.split("_")[-1].split(".")[0]])
    for src, _, _ in made.values():
        for o in (*src.children, src):
            bpy.data.objects.remove(o, do_unlink=True)
    for x in layout["lights"]:
        l = bpy.data.lights.new("Glow", "POINT")
        l.color, l.energy, l.use_shadow, l.shadow_soft_size = rb.lin(x["color"]), 900 * x["strength"], False, 2
        o = bpy.data.objects.new("Glow", l)
        o.location = (x["at"][0] * .93, x["at"][1] - 150, x["at"][2])
        col.objects.link(o)
    bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=2, radius=1)
    ball = bpy.context.object.data
    bpy.data.objects.remove(bpy.context.object, do_unlink=True)
    ball.materials.append(None)
    for f in ball.polygons:
        f.use_smooth = True
    puffs = []
    for s in layout["smoke"]:
        for _ in range(round(s["rate"] * 5)):
            q, up = rnd.uniform(1.6, 3), rnd.random()
            o = bpy.data.objects.new("puff", ball)
            col.objects.link(o)
            o.location = (s["at"][0] + rnd.uniform(-.5, .5) * s["size"][0], s["at"][1] - 150 + rnd.uniform(-.5, .5) * s["size"][1], s["at"][2] + up * 8)
            o.scale = (q, q, q * .7)
            o.material_slots[0].link = "OBJECT"
            o.material_slots[0].material = mat("*" + s["color"], round(.9 + up * .05, 2))
            puffs.append(o)
    return puffs, total


def road_view(cam, path, last):
    """What a player sees, halfway up the biome."""
    cam.data.lens = 24
    cam.location = (0, -172, 24)
    cam.rotation_euler = (math.radians(86 if not last else 91), 0, 0)
    sc = bpy.context.scene
    sc.render.film_transparent = False
    sc.render.resolution_x, sc.render.resolution_y = 1200, 700
    sc.render.filepath = str(path)
    bpy.ops.render.render(write_still=True)
    sc.render.film_transparent = True


def landmark_view(cam, path, pieces):
    """The landmark of the biome, seen from the other side of the road."""
    big = next(p for p in pieces[1:] if abs(p["x"]) > 80 or abs(p["x"]) < 1)
    sc, s = bpy.context.scene, (1 if big["x"] > 0 else -1)
    cam.data.lens = 22
    cam.location = (-s * 30, big["y"] - 150 - 95, 12) if big["x"] else (0, big["y"] - 150 - 190, 10)
    aim = V((big["x"], big["y"] - 150, 62)) - cam.location
    cam.rotation_euler = aim.to_track_quat("-Z", "Y").to_euler()
    sc.render.film_transparent = False
    sc.render.resolution_x, sc.render.resolution_y = 1200, 700
    sc.render.filepath = str(path)
    bpy.ops.render.render(write_still=True)
    sc.render.film_transparent = True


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
            if layout[i].get("last"):
                g.box(b["ground"], (0, 172.5, -.65), (138, 45, .7), bev=0)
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
            puffs, more = natural(i, layout[i], scene)
            total += more
            bpy.context.view_layer.update()
            tmp = ROOT / f"biomes/renders/.{i}-road.png"
            road_view(cam, tmp, layout[i].get("last"))
            os.replace(tmp, ROOT / f"biomes/renders/{i}-road.png")
            if b["world"] >= 7:
                tmp = ROOT / f"biomes/renders/.{i}-landmark.png"
                landmark_view(cam, tmp, layout[i]["pieces"])
                os.replace(tmp, ROOT / f"biomes/renders/{i}-landmark.png")
            if os.environ.get("VIEWS_ONLY"):  # quick look, without the model and the picture from above
                rb.mark(i, "done", total)
                print("OK", i, "views")
                continue
            cam.data.lens = 70
            bpy.context.scene.render.resolution_x, bpy.context.scene.render.resolution_y = 1200, 800
            scene_proxy = type("Root", (), {"children_recursive": everything})
            tmp = ROOT / f"biomes/renders/.{i}.png"
            rb.shoot(cam, scene_proxy, tmp, (.55, -1, .62), 1.5)
            os.replace(tmp, ROOT / f"biomes/renders/{i}.png")
            for o in puffs:
                bpy.data.objects.remove(o, do_unlink=True)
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
