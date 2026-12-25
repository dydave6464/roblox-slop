"""Low-poly mesh builders shared by the character generators.

Blender space: 1 unit = 1 stud, +Z up, the character faces -Y, its left is +X.
"""
import math
import random

import bmesh
import bpy
from mathutils import Matrix, Vector, noise
from mathutils.bvhtree import BVHTree

V = Vector


def mirror(p, side):
    return V((p[0] * side, p[1], p[2]))


class Piece:
    """A bag of faces that all share one material kind."""

    def __init__(self):
        self.verts = []
        self.faces = []
        self.kinds = []

    def add(self, verts, faces, kind):
        n = len(self.verts)
        self.verts.extend(V(v) for v in verts)
        self.faces.extend([i + n for i in f] for f in faces)
        self.kinds.extend([kind] * len(faces))
        return self

    def bvh(self):
        return BVHTree.FromPolygons(self.verts, self.faces)

    def tris(self):
        return sum(len(f) - 2 for f in self.faces)


def bm_data(bm):
    bm.verts.ensure_lookup_table()
    bm.verts.index_update()
    return ([v.co.copy() for v in bm.verts],
            [[v.index for v in f.verts] for f in bm.faces])


def hull_data(points):
    bm = bmesh.new()
    verts = [bm.verts.new(p) for p in points]
    res = bmesh.ops.convex_hull(bm, input=verts)
    junk = [v for v in res.get("geom_interior", []) if isinstance(v, bmesh.types.BMVert)]
    junk += [v for v in res.get("geom_unused", []) if isinstance(v, bmesh.types.BMVert)]
    bmesh.ops.delete(bm, geom=list({v for v in junk if v.is_valid}), context="VERTS")
    loose = [v for v in bm.verts if not v.link_faces]
    bmesh.ops.delete(bm, geom=loose, context="VERTS")
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    out = bm_data(bm)
    bm.free()
    return out


def hull(piece, points, kind):
    v, f = hull_data([V(p) for p in points])
    return piece.add(v, f, kind)


def frame(d):
    d = V(d).normalized()
    ref = V((0, 0, 1)) if abs(d.z) < 0.9 else V((0, 1, 0))
    a = d.cross(ref).normalized()
    return d, a, d.cross(a).normalized()


def loft(piece, rings, kind, cap_start=True, cap_end=True):
    """rings: list of lists of points (same count). One point ring = tip."""
    verts, faces, idx = [], [], []
    for ring in rings:
        idx.append(list(range(len(verts), len(verts) + len(ring))))
        verts.extend(V(p) for p in ring)
    for a, b in zip(idx, idx[1:]):
        if len(a) == 1:
            n = len(b)
            faces += [[a[0], b[(i + 1) % n], b[i]] for i in range(n)]
        elif len(b) == 1:
            n = len(a)
            faces += [[a[i], a[(i + 1) % n], b[0]] for i in range(n)]
        else:
            n = len(a)
            faces += [[a[i], a[(i + 1) % n], b[(i + 1) % n], b[i]] for i in range(n)]
    if cap_start and len(idx[0]) > 2:
        faces.append(list(reversed(idx[0])))
    if cap_end and len(idx[-1]) > 2:
        faces.append(list(idx[-1]))
    bm = bmesh.new()
    bv = [bm.verts.new(p) for p in verts]
    for f in faces:
        bm.faces.new([bv[i] for i in f])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    v, f = bm_data(bm)
    bm.free()
    return piece.add(v, f, kind)


def ring(center, rx, ry, n, axis=(0, 0, 1), phase=0.0, scales=None):
    d = V(axis).normalized()
    if abs(d.z) > 0.6:
        a = V((1, 0, 0))
        a = (a - d * a.dot(d)).normalized()
        b = d.cross(a).normalized()
    else:
        _, a, b = frame(d)
    out = []
    for i in range(n):
        t = phase + 2 * math.pi * i / n
        s = scales[i] if scales else 1.0
        out.append(V(center) + a * (math.cos(t) * rx * s) + b * (math.sin(t) * ry * s))
    return out


def tube(piece, pts, radii, n, kind, tip=True, flat=1.0, jitter=0.0, seed=0):
    """Tapered tube along a polyline; last point becomes a sharp tip."""
    rng = random.Random(seed)
    pts = [V(p) for p in pts]
    rings = []
    last = len(pts) - 1
    d0 = (pts[1] - pts[0]).normalized()
    _, a, b = frame(d0)
    prev = d0
    for i, p in enumerate(pts):
        d = (pts[min(i + 1, last)] - pts[max(i - 1, 0)]).normalized()
        q = prev.rotation_difference(d)
        a, b, prev = q @ a, q @ b, d
        if tip and i == last:
            rings.append([p])
            continue
        r = radii[i]
        rings.append([p + a * math.cos(2 * math.pi * k / n) * r * (1 + rng.uniform(-jitter, jitter))
                      + b * math.sin(2 * math.pi * k / n) * r * flat * (1 + rng.uniform(-jitter, jitter))
                      for k in range(n)])
    return loft(piece, rings, kind)


def bezier(p0, p1, p2, n):
    p0, p1, p2 = V(p0), V(p1), V(p2)
    return [p0 * (1 - t) ** 2 + p1 * 2 * t * (1 - t) + p2 * t * t for t in (i / n for i in range(n + 1))]


def spike(piece, base, mid, tip, radius, kind, n=5, seg=3, seed=0, flat=1.0):
    pts = bezier(base, mid, tip, seg)
    radii = [radius * (1 - i / seg) ** 0.8 for i in range(seg + 1)]
    return tube(piece, pts, radii, n, kind, tip=True, seed=seed, jitter=0.08, flat=flat)


def crystal(piece, base, direction, length, radius, kind, sides=5, seed=0):
    """Irregular pointed prism; `base` should sit inside the body."""
    rng = random.Random(seed + 911)
    d, a, b = frame(direction)
    base = V(base)
    ang = [2 * math.pi * (i + rng.uniform(-0.25, 0.25)) / sides for i in range(sides)]
    rad = [radius * rng.uniform(0.75, 1.2) for _ in range(sides)]

    def at(h, s):
        return [base + d * (h * (1 + rng.uniform(-0.04, 0.04))) + (a * math.cos(t) + b * math.sin(t)) * r * s
                for t, r in zip(ang, rad)]

    skew = (a * rng.uniform(-0.3, 0.3) + b * rng.uniform(-0.3, 0.3)) * radius
    return loft(piece, [at(0, 0.7), at(length * 0.62, 1.0), [base + d * length + skew]], kind)


def cluster(piece, base, direction, length, radius, kinds, count, seed, spread=0.55):
    rng = random.Random(seed)
    d, a, b = frame(direction)
    crystal(piece, base, d, length, radius, kinds[0], seed=seed)
    for i in range(count - 1):
        t = 2 * math.pi * i / max(1, count - 1) + rng.uniform(-0.4, 0.4)
        off = a * math.cos(t) + b * math.sin(t)
        crystal(piece, V(base) + off * radius * 0.9, d + off * spread * rng.uniform(0.6, 1.3),
                length * rng.uniform(0.35, 0.65), radius * rng.uniform(0.45, 0.65),
                kinds[(i + 1) % len(kinds)], seed=seed + i + 1)


def icosphere(c, r, sub=2, scale=(1, 1, 1)):
    bm = bmesh.new()
    bmesh.ops.create_icosphere(bm, subdivisions=sub, radius=1.0)
    for v in bm.verts:
        v.co = V((v.co.x * r * scale[0], v.co.y * r * scale[1], v.co.z * r * scale[2])) + V(c)
    out = bm_data(bm)
    bm.free()
    return out


def rock(piece, blobs, kind, tris, voxel=0.45, cell=3.0, flatten=0.85, groove=0.2, rough=0.14, seed=1, layer=1.7):
    """Sculpted rock mass.

    blobs: (p0, r0, p1, r1) tapered capsules or (p, r) balls. They are fused by
    voxel remeshing, cut into flat plates with grooves between them, then
    decimated to about `tris` triangles.
    """
    src = Piece()
    for blob in blobs:
        if len(blob) == 2:
            v, f = icosphere(blob[0], blob[1])
        else:
            v0, _ = icosphere(blob[0], blob[1])
            v1, _ = icosphere(blob[2], blob[3])
            v, f = hull_data(v0 + v1)
        src.add(v, f, kind)
    me = bpy.data.meshes.new("tmp")
    me.from_pydata(src.verts, [], src.faces)
    ob = bpy.data.objects.new("tmp", me)
    bpy.context.collection.objects.link(ob)
    mod = ob.modifiers.new("r", "REMESH")
    mod.mode = "VOXEL"
    mod.voxel_size = voxel
    dg = bpy.context.evaluated_depsgraph_get()
    me2 = bpy.data.meshes.new_from_object(ob.evaluated_get(dg))
    bm = bmesh.new()
    bm.from_mesh(me2)
    bpy.data.objects.remove(ob)
    bpy.data.meshes.remove(me)
    bpy.data.meshes.remove(me2)
    bm.normal_update()
    bm.verts.ensure_lookup_table()

    rng = random.Random(seed)
    order = list(range(len(bm.verts)))
    rng.shuffle(order)
    seeds = []
    # squash the cell metric vertically so the plates read as layered slabs
    stretch = V((1, 1, layer))
    for i in order:
        co = bm.verts[i].co * stretch
        if all((co - s).length > cell * 1.2 for s in seeds):
            seeds.append(co.copy())
    member = []
    sums = [[V(), V(), 0, rng.uniform(-0.25, 0.45)] for _ in seeds]
    edge = []
    for v in bm.verts:
        dist = sorted(((v.co * stretch - s).length, k) for k, s in enumerate(seeds))[:2]
        k = dist[0][1]
        member.append(k)
        edge.append(dist[1][0] - dist[0][0] if len(dist) > 1 else 99)
        sums[k][0] += v.co
        sums[k][1] += v.normal
        sums[k][2] += 1
    normals = [v.normal.copy() for v in bm.verts]
    for i, v in enumerate(bm.verts):
        c, n, count, lift = sums[member[i]]
        c = c / count
        n = n.normalized()
        d = (v.co - c).dot(n)
        v.co -= n * (d * flatten)
        v.co += normals[i] * lift * groove
        if edge[i] < voxel * 1.6:
            v.co -= normals[i] * groove
        v.co += normals[i] * noise.noise(v.co * 0.55 + V((seed, 0, 0))) * rough

    bmesh.ops.triangulate(bm, faces=bm.faces)
    have = len(bm.faces)
    me = bpy.data.meshes.new("tmp")
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new("tmp", me)
    bpy.context.collection.objects.link(ob)
    mod = ob.modifiers.new("d", "DECIMATE")
    mod.ratio = min(1.0, tris / have)
    mod.use_collapse_triangulate = True
    dg = bpy.context.evaluated_depsgraph_get()
    me2 = bpy.data.meshes.new_from_object(ob.evaluated_get(dg))
    bpy.data.objects.remove(ob)
    bpy.data.meshes.remove(me)
    verts = [v.co.copy() for v in me2.vertices]
    faces = [list(p.vertices) for p in me2.polygons]
    bpy.data.meshes.remove(me2)
    return piece.add(verts, faces, kind)


def surface(bvh, target, origin):
    """Point and normal where the ray origin -> target last leaves the mesh."""
    o, t = V(origin), V(target)
    d = (t - o).normalized()
    hit = None
    start = o
    for _ in range(30):
        loc, nor, _, _ = bvh.ray_cast(start, d)
        if loc is None:
            break
        hit = (loc, nor)
        start = loc + d * 0.01
    if hit is None:
        loc, nor, _, _ = bvh.find_nearest(t)
        hit = (loc, nor)
    return hit


def plate(piece, bvh, pos, origin, w, h, thick, kind, seed=0, up=(0, 0, 1), sides=6, point=0.0):
    """Irregular armour slab set into the surface seen from `origin` toward `pos`."""
    rng = random.Random(seed)
    loc, _ = surface(bvh, pos, origin)
    n = (V(pos) - V(origin)).normalized()
    u = V(up)
    u = (u - n * u.dot(n)).normalized()
    r = n.cross(u).normalized()
    pts = []
    for i in range(sides):
        t = 2 * math.pi * (i + rng.uniform(-0.2, 0.2)) / sides + math.pi / 2
        s = rng.uniform(0.8, 1.15)
        x, y = math.cos(t) * w / 2 * s, math.sin(t) * h / 2 * s
        if i == 0:
            y += point
        base = loc + r * x + u * y
        hit, _, _, _ = bvh.ray_cast(base + n * 6, -n, 14)
        depth = (hit - base).dot(n) if hit is not None else -thick
        depth = max(-thick * 2.5, min(thick, depth))
        pts.append(base + n * (depth - thick * 0.8))
        pts.append(loc + r * x * 0.95 + u * y * 0.95 + n * (thick * 0.55 + depth * 0.4))
        pts.append(loc + r * x * 0.6 + u * y * 0.6 + n * (thick + max(0, depth) * 0.6 + rng.uniform(-0.1, 0.25) * thick))
    return hull(piece, pts, kind)


def vein(piece, bvh, way, width, kind, step=1.1, wander=0.7, seed=0, lift=0.22):
    """Glowing crack ribbon hugging the surface along the waypoints."""
    rng = random.Random(seed)
    pts = []
    for a, b in zip(way, way[1:]):
        a, b = V(a), V(b)
        n = max(2, int((b - a).length / step))
        for i in range(n):
            p = a.lerp(b, i / n)
            if i:
                p += V((rng.uniform(-1, 1), rng.uniform(-1, 1), rng.uniform(-1, 1))) * wander
            pts.append(p)
    pts.append(V(way[-1]))
    snapped = []
    for p in pts:
        loc, nor, _, _ = bvh.find_nearest(p)
        snapped.append((loc, nor))
    verts, rows = [], []
    last = len(snapped) - 1
    for i, (loc, nor) in enumerate(snapped):
        d = snapped[min(i + 1, last)][0] - snapped[max(i - 1, 0)][0]
        side = d.cross(nor).normalized()
        w = width * (1 - 0.75 * (i / last) ** 2) * rng.uniform(0.7, 1.25)
        row = []
        for s, l in ((-w, -0.25), (0, lift), (w, -0.25)):
            q = loc + side * s
            near, nn, _, _ = bvh.find_nearest(q)
            row.append(len(verts))
            verts.append(near + nn * (l if s else lift))
        rows.append(row)
    faces = []
    for a, b in zip(rows, rows[1:]):
        faces.append([a[0], a[1], b[1], b[0]])
        faces.append([a[1], a[2], b[2], b[1]])
    bm = bmesh.new()
    bv = [bm.verts.new(p) for p in verts]
    for f in faces:
        try:
            bm.faces.new([bv[i] for i in f])
        except ValueError:
            pass
    bm.normal_update()
    out = sum((f.normal.dot(bvh.find_nearest(f.calc_center_median())[1]) for f in bm.faces), 0.0)
    if out < 0:
        bmesh.ops.reverse_faces(bm, faces=bm.faces)
    v, f = bm_data(bm)
    bm.free()
    piece.glow = getattr(piece, "glow", []) + [loc.copy() for loc, _ in snapped]
    return piece.add(v, f, kind)
