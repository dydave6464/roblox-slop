"""blender -b --factory-startup --python robots/build/export_mutation.py

What robots/build/mutation.py designs, for the game:
- cores/roblox/grow-<event>.glb and .json: 3 kinds of growth (g0, g1, g2) and the crown,
  each standing on (0, 0, 0), 1 stud big.
- src/shared/MutationSpots.luau: where they sit on every robot. Run again when a robot changes or
  is added; that needs no upload. Sizes are in studs of the robot's design (its "Scale" is 1)."""
import json
import pathlib
import sys

import bpy
from mathutils import Vector as V

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
import mutation as mu
from export_roblox import TO_ROBLOX, write_shapes

OUT = mu.ROOT / "cores/roblox"  # tools/build_cores.py puts them in CoreModels


def shapes(event):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    root = bpy.data.objects.new(f"grow-{event}", None); bpy.context.scene.collection.objects.link(root); meshes = {}
    for k in range(4):
        g = mu.Robot({"primary": "#ffffff", "secondary": "#ffffff", "glow": "#ffffff"}); name = f"g{k}" if k < 3 else "crown"
        if k < 3: mu.grow(g, event, V((0, 0, 0)), mu.Z, 1, k)
        else: mu.headpiece(g, event, V((0, 0, 0)), 1)
        for i, (col, bm) in enumerate(g.bm.items()):
            if not bm.verts: continue
            mu.bmesh.ops.recalc_face_normals(bm, faces=bm.faces); g._object(f"{name}_{i}", bm, g._material(f"{name}_{i}", col), root)
            o = bpy.data.objects[f"{name}_{i}"]; ps = [TO_ROBLOX @ v.co for v in o.data.vertices]; lo, hi = [min(p[a] for p in ps) for a in range(3)], [max(p[a] for p in ps) for a in range(3)]
            meshes[o.name] = {"part": name, "center": [round((a + b) / 2, 4) for a, b in zip(lo, hi)], "size": [round(b - a, 4) for a, b in zip(lo, hi)], "color": col.lstrip("*#"), "glow": col.startswith("*")}
            print("MESH", event, o.name, sum(len(f.verts) - 2 for f in bm.faces), "triangles")
    write_shapes(OUT / f"grow-{event}.glb", root); (OUT / f"grow-{event}.json").write_text(json.dumps({"meshes": meshes}, separators=(",", ":")) + "\n")


def spots(info):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    r = mu.Robot(info["colors"]); getattr(mu.designs, info["id"])(r); m = getattr(mu.motion, info["id"])(r)
    root, _, _ = r.finish(info["id"], 4.2, limit=5.6, motion=m); bpy.context.view_layer.update()
    for o in root.children_recursive: o.animation_data_clear()
    bpy.context.view_layer.update(); points, body = mu.robot_points(root)
    made = json.loads((mu.ROOT / f"robots/roblox/{info['id']}.json").read_text())["meshes"].values()
    unit = max(x["center"][1] + x["size"][1] / 2 for x in made) / max((o.matrix_world @ v.co).z for o in root.children_recursive if o.type == "MESH" for v in o.data.vertices)
    turn = TO_ROBLOX.to_3x3(); f = lambda v, k=1: ", ".join(f"{x * k:.3f}" for x in turn @ v); q = lambda l: "{ " + ", ".join("{ " + f(p, unit) + ", " + f(n.normalized()) + " }" for p, n in l) + " }"
    j, mid, w = mu.crown_spot(points, body)
    return f"\t{info['id']} = {{\n\t\tbody = \"{body['part']}\", head = \"{j['part']}\", unit = {unit:.4f}, grow = {unit * mu.body_size(points[body]):.4f}, crown = {{ {f(mid, unit)}, {w * unit:.3f} }},\n\t\tfew = {q(mu.growth_spots(points, body, 6, 0))},\n\t\tmany = {q(mu.growth_spots(points, body, 15, 1))},\n\t}},\n"


def main():
    for event in mu.SHOWN: shapes(event)
    text = "-- Where things grow on a robot after an event. Made by robots/build/export_mutation.py: don't edit.\n-- few: tiers 1 and 2, many: tiers 3 and 4 (with room for a crown). Every spot is a place and the way it points.\nreturn {\n"
    for id in sorted(mu.ROSTER):
        text += spots(mu.ROSTER[id]); print("SPOTS", id)
    (mu.ROOT / "src/shared/MutationSpots.luau").write_text(text + "}\n")


main()
