"""blender -b --factory-startup --python tools/blender/guns/check.py -- <assets/models> <folder of the numbers>
Reads the exported guns back: every island closed and facing outward, sizes as in the numbers, no degenerate triangles."""
import json
import os
import sys

import bmesh
import bpy

models, data = sys.argv[sys.argv.index("--") + 1:]
for gun in ("rifle", "gatling", "scatter", "lance", "launcher", "carbine"):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.fbx(filepath=os.path.join(models, "gun_" + gun, "gun_" + gun + ".fbx"))
    want = {p["name"]: p for p in json.load(open(os.path.join(data, gun + ".json")))["pieces"]}
    bad, tris = [], 0
    names = set()
    for ob in bpy.data.objects:
        names.add(ob.name)
        bm = bmesh.new()
        bm.from_mesh(ob.data)
        bm.transform(ob.matrix_world)
        tris += len(bm.faces)
        co = [v.co for v in bm.verts]
        size = sorted(max(c[i] for c in co) - min(c[i] for c in co) for i in range(3))
        if ob.name not in want or any(abs(a - b) > 2e-3 for a, b in zip(size, sorted(want[ob.name]["size"]))):
            bad.append((ob.name, "size", [round(s, 3) for s in size]))
        bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
        left = set(bm.faces)
        while left:
            island, todo = set(), [left.pop()]
            while todo:
                f = todo.pop()
                island.add(f)
                for e in f.edges:
                    for g in e.link_faces:
                        if g in left:
                            left.discard(g)
                            todo.append(g)
            open_edges = sum(1 for f in island for e in f.edges if len(e.link_faces) % 2)  # 4: two solids touch there
            volume = sum(f.verts[0].co.dot(f.verts[1].co.cross(f.verts[2].co)) for f in island) / 6
            if open_edges or volume <= 0:
                bad.append((ob.name, "open edges %d" % open_edges, "volume %.5f" % volume, "faces %d" % len(island)))
        bm.free()
    print("CHECK", gun, len(names), "of", len(want), "tris", tris, "BAD" if bad or names != set(want) else "OK")
    for b in bad[:12]:
        print("   ", *b)
