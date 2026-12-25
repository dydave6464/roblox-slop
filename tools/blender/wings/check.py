"""blender -b --factory-startup --python tools/blender/wings/check.py -- <assets/models> <folder of the numbers> <wing...>
Reads exported wings back with the file's own axes (the ones Roblox reads): places and turns of bones, sizes, triangles,
closed shapes facing outward, at most 4 weights a corner that sum to 1, painted shade, no paths or names of people in the file."""
import json
import os
import re
import sys

import bmesh
import bpy
from mathutils import Matrix

models, data, *wings = sys.argv[sys.argv.index("--") + 1:]


def readable(raw):
    """The file without its compressed lists of numbers, in which chance writes things like a@b.c."""
    kept, last = [], 0
    for m in re.finditer(rb"[bcdfil](....)\x01\0\0\0(....)(?=x[\x01\x5e\x9c\xda])", raw, re.S):
        if m.start() >= last:
            kept.append(raw[last:m.end()])
            last = m.end() + int.from_bytes(m.group(2), "little")
    return b"\0".join(kept + [raw[last:]])


def islands(bm):
    left = set(bm.faces)
    while left:
        island, todo = [], [left.pop()]
        while todo:
            f = todo.pop()
            island.append(f)
            for e in f.edges:
                for g in e.link_faces:
                    if g in left:
                        left.discard(g)
                        todo.append(g)
        yield island


def check(wing):
    path = os.path.join(models, "wing_" + wing, "wing_" + wing + ".fbx")
    want = json.load(open(os.path.join(data, wing + ".json")))
    raw = open(path, "rb").read()
    bad = ["text in the file: " + m.group().decode(errors="replace")[:80]
           for m in re.finditer(rb"/Users/[^\x00]*|/home/[^\x00]*|[A-Za-z]:\\\\[^\x00]*|\.blend[^\x00]*|[\w.]+@[\w.]+\.\w+", readable(raw))]
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.fbx(filepath=path, use_manual_orientation=True, axis_forward="Y", axis_up="Z")
    meshes = {o.name: o for o in bpy.data.objects if o.type == "MESH"}
    rigs = [o for o in bpy.data.objects if o.type == "ARMATURE"]
    if len(rigs) != 1:
        return ["armatures %d" % len(rigs)]
    rig = rigs[0]
    for o in [rig, *meshes.values()]:
        if any(abs(o.matrix_world[i][j] - (i == j)) > 1e-4 for i in range(4) for j in range(4)):
            bad.append("%s is moved, turned or scaled" % o.name)
    # bones: rest places as in the numbers, the left mirrored
    if len(rig.data.bones) != 2 * len(want["bones"]) + 1:
        bad.append("bones %d" % len(rig.data.bones))
    flip = Matrix.Diagonal((-1, 1, 1))
    for b in want["bones"]:
        c = b["cframe"]
        turn = Matrix((c[3:6], c[6:9], c[9:12]))
        for side in "RL":
            bone = rig.data.bones.get(f"{b['name']}_{side}")
            if bone is None:
                bad.append(f"no bone {b['name']}_{side}")
                continue
            place = [c[0] * (1 if side == "R" else -1), c[1], c[2]]
            t = turn if side == "R" else flip @ turn @ flip
            m = bone.matrix_local
            parent = "root" if b["parent"] == "root" else f"{b['parent']}_{side}"
            if max(abs(m[i][3] - place[i]) for i in range(3)) > 2e-3 or max(abs(m[i][j] - t[i][j]) for i in range(3) for j in range(3)) > 2e-3:
                bad.append("place of " + bone.name)
            if bone.parent is None or bone.parent.name != parent:
                bad.append("parent of " + bone.name)
    # meshes
    total, lo, hi, most = 0, [9e9] * 3, [-9e9] * 3, 0
    if set(meshes) != set(want["meshes"]):
        bad.append("meshes %s" % sorted(set(meshes) ^ set(want["meshes"])))
    for name, o in meshes.items():
        side, mesh = name[-1], o.data
        tris = sum(len(p.vertices) - 2 for p in mesh.polygons)
        total += tris
        if tris != want["meshes"].get(name):
            bad.append("%s has %d triangles" % (name, tris))
        groups = [g.name for g in o.vertex_groups]
        for v in mesh.vertices:
            w = [g for g in v.groups if g.weight > 1e-4]
            most = max(most, len(w))
            if not w or len(w) > 4 or abs(sum(g.weight for g in w) - 1) > 0.01:
                bad.append("weights in " + name)
                break
            if any(groups[g.group] != "root" and groups[g.group][-1] != side for g in w):
                bad.append("weights of the other side in " + name)
                break
            if (v.co.x < -0.3) if side == "R" else (v.co.x > 0.3):
                bad.append(name + " crosses the middle")
                break
            for i in range(3):
                lo[i], hi[i] = min(lo[i], v.co[i]), max(hi[i], v.co[i])
        if not mesh.color_attributes:
            bad.append("no shade on " + name)
        else:
            tones = [tuple(c.color_srgb)[:3] for c in mesh.color_attributes[0].data]
            if max(max(t) for t in tones) > 1.001 or max(max(t) for t in tones) - min(min(t) for t in tones) < 0.03:
                bad.append("shade of " + name)
        bm = bmesh.new()
        bm.from_mesh(mesh)
        # corners were split by nothing: every shape is still one closed solid
        loose, inward = 0, 0
        for island in islands(bm):
            loose += any(len(e.link_faces) != 2 for f in island for e in f.edges)
            middle = island[0].verts[0].co
            inward += sum((f.verts[0].co - middle).dot((f.verts[1].co - middle).cross(f.verts[2].co - middle)) for f in island) <= 0
        flat = sum(1 for f in bm.faces if f.calc_area() < 1e-7)
        normals = sum(1 for p in mesh.polygons for i in p.loop_indices if mesh.corner_normals[i].vector.dot(p.normal) < 0.05 and p.area > 1e-5)
        bm.free()
        for text, n in (("open shapes", loose), ("inward shapes", inward), ("empty triangles", flat), ("corner normals against the face", normals)):
            if n:
                bad.append("%d %s in %s" % (n, text, name))
    if max(abs(hi[i] - want["size"][i]) for i in range(3)) > 2e-3 or max(abs(lo[i] - want["low"][i]) for i in (1, 2)) > 2e-3 or abs(lo[0] + hi[0]) > 2e-3:
        bad.append("size %s %s" % ([round(v, 2) for v in lo], [round(v, 2) for v in hi]))
    print("CHECK", wing, "BAD" if bad else "OK", "triangles", total, "meshes", len(meshes), "bones", len(rig.data.bones), "weights a corner", most,
          "span", round(hi[0], 2), "height", round(lo[1], 2), round(hi[1], 2), "depth", round(lo[2], 2), round(hi[2], 2), "kB", len(raw) // 1024)
    return bad


for wing in wings:
    for text in check(wing)[:20]:
        print("   ", text)
