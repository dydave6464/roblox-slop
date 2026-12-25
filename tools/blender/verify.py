"""Blender -b --python tools/blender/verify.py -- <character> [...]

Re-imports each FBX into an empty scene with the file's own axes kept (identity
conversion), so the coordinates checked are the ones Roblox reads.
"""
import json
import os
import sys

sys.dont_write_bytecode = True

import bmesh
import bpy
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
LIMITS = {"crystal_golem": (42, 10000), "lava_titan": (56, 12000), "alien_merchant": (7, 4000),
          "frost_guardian": (70, 12000), "blight_hydra": (80, 15000), "star_warden": (90, 15000),
          "rift_leviathan": (110, 15600), "star_heart": (40, 6000)}


def components(ob):
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    bm.transform(ob.matrix_world)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
    seen, out = set(), []
    for f in bm.faces:
        if f in seen:
            continue
        stack, faces = [f], []
        seen.add(f)
        while stack:
            g = stack.pop()
            faces.append(g)
            for e in g.edges:
                for h in e.link_faces:
                    if h not in seen:
                        seen.add(h)
                        stack.append(h)
        verts = list({v for g in faces for v in g.verts})
        index = {v: i for i, v in enumerate(verts)}
        closed = all(len(e.link_faces) == 2 for g in faces for e in g.edges)
        volume = 0.0
        for g in faces:
            a, b, c = (v.co for v in g.verts[:3])
            volume += a.dot(b.cross(c)) / 6
        out.append(([v.co.copy() for v in verts], [[index[v] for v in g.verts] for g in faces], closed, volume))
    loose = sum(1 for v in bm.verts if not v.link_faces)
    bm.free()
    return out, loose


def floating(parts, gap):
    """Components not touching (directly or through others) the biggest mass."""
    trees = [BVHTree.FromPolygons(v, f) for _, v, f in parts]
    boxes = [(np.min(v, 0) - gap, np.max(v, 0) + gap) for _, v, f in parts]
    group = list(range(len(parts)))

    def find(i):
        while group[i] != i:
            group[i] = group[group[i]]
            i = group[i]
        return i

    for i in range(len(parts)):
        for j in range(i + 1, len(parts)):
            if find(i) == find(j) or np.any(boxes[i][0] > boxes[j][1]) or np.any(boxes[j][0] > boxes[i][1]):
                continue
            touch = bool(trees[i].overlap(trees[j]))
            if not touch:
                for a, b in ((i, j), (j, i)):
                    for p in parts[a][1]:
                        if trees[b].find_nearest(p, gap)[0] is not None:
                            touch = True
                            break
                    if touch:
                        break
            if touch:
                group[find(i)] = find(j)
    sizes = {}
    for i in range(len(parts)):
        sizes[find(i)] = sizes.get(find(i), 0) + len(parts[i][2])
    main = max(sizes, key=sizes.get)
    return [(parts[i][0], [round(c, 2) for c in np.mean(parts[i][1], 0)]) for i in range(len(parts))
            if find(i) != main]


def uv_overlap(objects, size):
    """Share of covered texels that two different triangles both claim."""
    count = np.zeros((size, size), dtype=np.int32)
    for o in objects:
        uv = o.data.uv_layers.active.data
        for poly in o.data.polygons:
            p = np.array([tuple(uv[i].uv) for i in poly.loop_indices]) * size
            for k in range(1, len(p) - 1):
                a, b, c = p[0], p[k], p[k + 1]
                area = (b[0] - a[0]) * (c[1] - a[1]) - (b[1] - a[1]) * (c[0] - a[0])
                if abs(area) < 1e-6:
                    continue
                lo = np.floor(np.min((a, b, c), 0)).astype(int).clip(0, size - 1)
                hi = np.ceil(np.max((a, b, c), 0)).astype(int).clip(0, size - 1)
                x, y = np.meshgrid(np.arange(lo[0], hi[0] + 1) + 0.5, np.arange(lo[1], hi[1] + 1) + 0.5)
                inside = np.ones(x.shape, bool)
                sign = 1 if area > 0 else -1
                for s, e in ((a, b), (b, c), (c, a)):
                    length = np.hypot(*(e - s))
                    d = sign * ((e[0] - s[0]) * (y - s[1]) - (e[1] - s[1]) * (x - s[0])) / max(length, 1e-9)
                    inside &= d > 0.35  # ignore shared edges
                count[y[inside].astype(int), x[inside].astype(int)] += 1
    return float((count > 1).sum()) / max(1, (count > 0).sum()), float((count > 0).mean())


def check(name):
    height, budget = LIMITS[name]
    folder = os.path.join(ROOT, "assets/models", name)
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.fbx(filepath=os.path.join(folder, name + ".fbx"), use_manual_orientation=True,
                             axis_forward="Y", axis_up="Z")
    bpy.context.view_layer.update()
    objs = {o.name: o for o in bpy.data.objects if o.type == "MESH"}
    info = json.load(open(os.path.join(folder, name + ".json")))
    bad = []
    pts = np.array([tuple(o.matrix_world @ v.co) for o in objs.values() for v in o.data.vertices])
    lo, hi = pts.min(0), pts.max(0)
    scale = height / (hi[1] - lo[1])
    if abs(lo[1]) > 0.02 * height or abs((hi[1] - lo[1]) - height) > 0.01 * height:
        bad.append("height/floor %s %s (file unit factor %.3f)" % (lo[1], hi[1], scale))
    tris = {n: sum(len(p.vertices) - 2 for p in o.data.polygons) for n, o in objs.items()}
    if sum(tris.values()) > budget or max(tris.values()) >= 9000:
        bad.append("triangles")
    if set(objs) != set(info["joints"]):
        bad.append("names %s" % sorted(set(objs) ^ set(info["joints"])))

    def centre(n):
        o = objs[n]
        return np.mean([tuple(o.matrix_world @ v.co) for v in o.data.vertices], 0)

    if "Eyes" in objs:  # not a crystal
        if not centre("Eyes")[2] < centre("Torso")[2] - 0.02 * height:
            bad.append("facing: eyes are not toward -Z")
        if not (centre("LeftArm")[0] < 0 < centre("RightArm")[0]):
            bad.append("left/right swapped")
    for n, o in objs.items():
        want = Vector(info["joints"][n]["roblox"])
        if (o.matrix_world.translation - want).length > 0.01 * height:
            bad.append("origin of %s: %s != %s" % (n, tuple(o.matrix_world.translation), tuple(want)))
        if any(abs(a) > 1e-4 for a in o.matrix_world.to_euler()) or any(abs(s - 1) > 1e-4 for s in o.scale):
            bad.append("untransformed %s" % n)
        mat = o.data.materials[0] if o.data.materials else None
        images = [x.image for x in mat.node_tree.nodes if x.type == "TEX_IMAGE" and x.image] if mat else []
        if not images or images[0].size[0] not in (512, 1024):
            bad.append("texture missing on %s" % n)
        if not o.data.uv_layers:
            bad.append("no UV on %s" % n)

    parts, open_parts, inverted, loose = [], 0, [], 0
    for n, o in objs.items():
        comps, l = components(o)
        loose += l
        for verts, faces, closed, volume in comps:
            parts.append((n, verts, faces))
            open_parts += not closed
            if closed and volume < 0:
                inverted.append((n, [round(float(c), 2) for c in np.mean(verts, 0)]))
    if loose:
        bad.append("loose vertices %d" % loose)
    if inverted:
        bad.append("inward-facing shells %s" % inverted)
    drift = floating(parts, 0.006 * height)
    size = 512 if name == "alien_merchant" else 1024
    over, used = uv_overlap(objs.values(), size)
    if over > 0.002:
        bad.append("uv overlap %.4f" % over)
    print("OK " + name if not bad else "FAIL " + name, bad)
    print("OK   height %.3f width %.1f depth %.1f tris %d max mesh %d objects %d" %
          (hi[1] - lo[1], hi[0] - lo[0], hi[2] - lo[2], sum(tris.values()), max(tris.values()), len(objs)))
    print("OK   uv overlap %.5f atlas use %.2f open shells %d shells %d" % (over, used, open_parts, len(parts)))
    print("OK   floating (object, centre):", drift[:20], len(drift))
    print("OK   objects:", ", ".join(sorted(objs)))


for n in sys.argv[sys.argv.index("--") + 1:]:
    check(n)
