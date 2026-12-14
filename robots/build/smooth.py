"""Smooth animals: one skin sculpted from soft shapes, locks of fur on top, and bones that bend it.

A Beast is a list of soft shapes (balls and limbs), each belonging to a part of the movement. skin() melts them
together into one surface. fur() lays locks on it. Roblox: a skinned MeshPart, at most 20,000 triangles and 4 bones
for each point (create.roblox.com/docs/art/modeling/specifications)."""
from math import cos, pi, radians, sin

import bpy
import numpy as np
import openvdb
from mathutils import Euler, Matrix, Vector as V
from mathutils.bvhtree import BVHTree

from parts import lin


class Beast:
    def __init__(self, cell=.07):
        self.shapes, self.cell = [], cell

    def ball(self, part, c, r, rot=(0, 0, 0), k=.16, cut=False):
        self.shapes.append(("ball", part, np.array(c, float), np.array(r, float), np.array(Euler([radians(a) for a in rot]).to_matrix()), k, cut)); return self

    def limb(self, part, a, b, ra, rb, k=.14, flat=1.0):
        """From a to b, ra thick at a and rb at b. flat: how wide it is compared with how deep."""
        self.shapes.append(("limb", part, np.array(a, float), np.array(b, float), (ra, rb, flat, np.eye(3)), k, False)); return self

    def turn(self, first, T, part=lambda n: n):
        """Moves all shapes from number `first` on."""
        R, at = np.array(T.to_3x3()), np.array(T.translation)
        for i in range(first, len(self.shapes)):
            kind, n, a, b, c, k, cut = self.shapes[i]
            self.shapes[i] = (kind, part(n), R @ a + at, b, R @ c, k, cut) if kind == "ball" else (kind, part(n), R @ a + at, R @ b + at, (*c[:3], R @ c[3]), k, cut)
        return self

    def both(self, kind, part, *a, **k):
        """The same on the left and the right. part may have {} for the side."""
        for s in (-1, 1):
            m = lambda p: (p[0] * s, p[1], p[2])
            if kind == "ball":
                c, r, *rest = a; rot = rest[0] if rest else k.get("rot", (0, 0, 0)); self.ball(part.format(s), m(c), r, (rot[0], rot[1] * s, rot[2] * s), **{x: y for x, y in k.items() if x != "rot"})
            else: self.limb(part.format(s), m(a[0]), m(a[1]), *a[2:], **k)
        return self

    @staticmethod
    def far(shape, P):
        """How far points are from a shape (below 0: inside)."""
        if shape[0] == "ball":
            _, _, c, r, R, _, _ = shape; q = (P - c) @ R; a = np.linalg.norm(q / r, axis=-1); b = np.linalg.norm(q / (r * r), axis=-1)
            return a * (a - 1) / np.maximum(b, 1e-6)
        _, _, a, b, (ra, rb, flat, R), _, _ = shape; d = b - a; t = np.clip(((P - a) @ d) / (d @ d), 0, 1); w = P - (a + t[..., None] * d)
        if flat != 1: w = (w @ R) * np.array((1 / flat, 1, 1))
        return np.linalg.norm(w, axis=-1) - (ra + (rb - ra) * t)

    def melt(self, P):
        """How far points are from all shapes melted together."""
        D = np.full(P.shape[:-1], 9.0, np.float32)
        for s in self.shapes:
            d = self.far(s, P).astype(np.float32); k, cut = s[-2], s[-1]
            if cut: h = np.clip(.5 - .5 * (D + d) / k, 0, 1); D = D * (1 - h) - d * h + k * h * (1 - h)
            else: h = np.clip(.5 + .5 * (D - d) / k, 0, 1); D = D * (1 - h) + d * h - k * h * (1 - h)  # melts them together
        return D

    def grid(self, room=.3):
        ball = [s for s in self.shapes if s[0] == "ball"]; limb = [s for s in self.shapes if s[0] == "limb"]; big = lambda s: max(s[4][:2]) * max(1, s[4][2])
        lo = np.min([s[2] - np.max(s[3]) for s in ball] + [np.minimum(s[2], s[3]) - big(s) for s in limb], axis=0) - room
        hi = np.max([s[2] + np.max(s[3]) for s in ball] + [np.maximum(s[2], s[3]) + big(s) for s in limb], axis=0) + room
        n = np.ceil((hi - lo) / self.cell).astype(int); ax = [lo[i] + np.arange(n[i]) * self.cell for i in range(3)]
        return lo, np.stack(np.meshgrid(*ax, indexing="ij"), -1).astype(np.float32)

    def skin(self, triangles):
        lo, P = self.grid(); self.object = surface(self.melt(P), lo, self.cell, triangles); return self.object

    def weights(self, P, soft=.1, names=None):
        """For every point the 4 parts that move it most."""
        parts = names or sorted({s[1] for s in self.shapes if not s[-1]}); W = np.full((len(P), len(parts)), 9.0)
        for s in self.shapes:
            if not s[-1]: i = parts.index(s[1]); W[:, i] = np.minimum(W[:, i], self.far(s, P))
        W = np.exp(-(W - W.min(1, keepdims=True)) / soft); order = np.argsort(-W, 1)[:, 4:]; np.put_along_axis(W, order, 0, 1); W[W < .02] = 0
        return parts, W / W.sum(1, keepdims=True)


def surface(D, lo, cell, triangles, name="skin", rounds=3, drop=None):
    """The smooth surface where D is 0. drop(points): True for points nobody can see."""
    g = openvdb.FloatGrid(background=3.0); g.copyFromArray(np.clip(D, -3, 3)); pts, tri, quads = g.convertToPolygons(isovalue=0.0, adaptivity=0.0)
    if len(pts) == 0: raise ValueError(f"{name} is empty")
    P = lo + np.asarray(pts) * cell; faces = [tuple(int(i) for i in f)[::-1] for f in quads] + [tuple(int(i) for i in f)[::-1] for f in tri]
    me = bpy.data.meshes.new(name); me.from_pydata([tuple(p) for p in P], [], faces); me.update(); o = bpy.data.objects.new(name, me); bpy.context.scene.collection.objects.link(o)
    top = max(me.vertices, key=lambda v: v.co.z)
    if top.normal.z < 0: me.flip_normals()
    s = o.modifiers.new("s", "SMOOTH"); s.factor, s.iterations = .5, rounds; left = len(faces)
    if drop is not None:
        import bmesh
        dg = bpy.context.evaluated_depsgraph_get(); new = bpy.data.meshes.new_from_object(o.evaluated_get(dg)); o.modifiers.clear(); o.data = new; b = bmesh.new(); b.from_mesh(new); b.verts.ensure_lookup_table(); gone = drop(np.array([v.co for v in b.verts])); bmesh.ops.delete(b, geom=[b.verts[i] for i in np.nonzero(gone)[0]], context="VERTS"); b.to_mesh(new); b.free(); left = len(new.polygons)
    if left * 2 > triangles: m = o.modifiers.new("d", "DECIMATE"); m.ratio = triangles / (2 * left)
    dg = bpy.context.evaluated_depsgraph_get(); new = bpy.data.meshes.new_from_object(o.evaluated_get(dg)); o.modifiers.clear(); o.data = new; new.shade_smooth(); return o


class Fur:
    """Locks: long thin leaves that bend with the way the fur lies."""

    def __init__(self, seed=3):
        self.v, self.f, self.n, self.t, self.root, self.kind, self.r = [], [], [], [], [], [], np.random.default_rng(seed)

    def lock(self, at, normal, flow, long, wide, lift=.35, fall=.25, kind=0, steps=5, curl=0):
        """at: root on the skin. flow: the way it lies. lift: how far it stands off. fall: how much it hangs."""
        at, n, d = V(at), V(normal).normalized(), V(flow); d = (d - n * d.dot(n)); d = d.normalized() if d.length > 1e-4 else V((0, -1, 0)); side = d.cross(n).normalized(); p = at - n * wide * .35; way = (d + n * lift).normalized(); base = len(self.v)
        for i in range(steps + 1):
            t = i / steps; w = wide * (.75 + .5 * t) if t < .35 else wide * .925 * (1 - ((t - .35) / .65) ** 1.5); w = max(w, 0)
            up = side.cross(way).normalized() * -1; up = up if up.dot(n) > 0 else -up; s = side
            for k, (a, b) in enumerate(((-1, 0), (0, .42), (1, 0))):
                self.v.append(p + s * a * w + up * b * w); self.n.append((n * (1.15 - .45 * t) + s * a * .35 + up * .25).normalized()); self.t.append(t); self.root.append(at); self.kind.append(kind)
            p = p + way * long / steps; way = (way + V((0, 0, -fall / steps * 2)) + side * curl / steps - n * lift * .12).normalized()
        for i in range(steps):
            for k in range(2):
                a = base + i * 3 + k; b = a + 3
                if i == steps - 1: self.f.append((a, a + 1, b))
                else: self.f.append((a, a + 1, b + 1, b))

    def bunch(self, at, normal, flow, long, wide, lift=.35, fall=.25, strands=3, curl=0):
        """A bunch of fur: one root that splits into thin pointed strands of different lengths."""
        at, n, d = V(at), V(normal).normalized(), V(flow); d = d - n * d.dot(n); d = d.normalized() if d.length > 1e-4 else V((0, -1, 0)); side = d.cross(n).normalized(); base = len(self.v); r = self.r
        start = at - n * wide * .3 - d * long * .06; way = (d + n * lift).normalized()

        def put(p, t, a):
            self.v.append(p); self.n.append((n * (1.1 - .35 * t) + side * a * .45 + way * .15).normalized()); self.t.append(t); self.root.append(at); self.kind.append(0); return len(self.v) - 1
        edge = lambda q, t: q / strands * 2 - 1
        rows = []
        for t, w in ((0, .62), (.34, 1.0)):
            c = start + way * long * t - V((0, 0, fall * t * t * long)); rows.append([put(c + side * edge(q, t) * wide * w + n * wide * .42 * (1 - edge(q, t) ** 2), t, edge(q, t)) for q in range(strands + 1)])
        for q in range(strands): self.f.append((rows[0][q], rows[0][q + 1], rows[1][q + 1], rows[1][q]))
        for q in range(strands):
            mid = (edge(q, 0) + edge(q + 1, 0)) / 2; l = r.uniform(.72, 1.12) * (1 - .18 * abs(mid)); spread = mid * .28 + r.normal(0, .09); bend = curl + r.normal(0, .12); last = (rows[1][q], rows[1][q + 1])
            for t, w in ((.62, .30), (.86, .15)):
                k = t * l; c = start + way * long * k - V((0, 0, fall * k * k * long)) + side * (mid * wide * (1 + .25 * t) + spread * long * (t - .34) + bend * long * (t - .34) ** 2) + n * wide * .4 * (1 - mid * mid) * (1 - t * .6)
                new = (put(c - side * wide * w / strands * 2.6, t, mid - .3), put(c + side * wide * w / strands * 2.6, t, mid + .3)); self.f.append((last[0], last[1], new[1], new[0])); last = new
            k = l; tip = put(start + way * long * k - V((0, 0, fall * k * k * long)) + side * (mid * wide * 1.25 + spread * long * .66 + bend * long * .44), 1, mid); self.f.append((last[0], last[1], tip))

    def mesh(self, name="fur"):
        me = bpy.data.meshes.new(name); me.from_pydata([tuple(v) for v in self.v], [], self.f); me.update(); me.shade_smooth(); me.normals_split_custom_set_from_vertices([tuple(n) for n in self.n]); o = bpy.data.objects.new(name, me); bpy.context.scene.collection.objects.link(o); return o


def scatter(o, gap, seed=1, keep=lambda p, n: 1.0):
    """Points spread evenly over a skin. keep(p, n): 0 to 1, how much fur there is there; also sets the distance."""
    me = o.data; me.calc_loop_triangles(); T = np.array([t.vertices for t in me.loop_triangles]); P = np.array([v.co for v in me.vertices]); N = np.array([v.normal for v in me.vertices]); a, b, c = P[T[:, 0]], P[T[:, 1]], P[T[:, 2]]
    area = np.linalg.norm(np.cross(b - a, c - a), axis=1) / 2; r = np.random.default_rng(seed); n = int(area.sum() / gap ** 2 * 9); i = r.choice(len(T), n, p=area / area.sum()); u, v = r.random(n), r.random(n); f = u + v > 1; u[f], v[f] = 1 - u[f], 1 - v[f]
    q = a[i] + (b - a)[i] * u[:, None] + (c - a)[i] * v[:, None]; m = N[T[i, 0]] * (1 - u - v)[:, None] + N[T[i, 1]] * u[:, None] + N[T[i, 2]] * v[:, None]; out, cells = [], {}
    for p, nn in zip(q, m):
        k = keep(p, nn)
        if k <= 0: continue
        g = gap / k ** .5; key = tuple((p / gap).astype(int)); near = False
        for dx in (-1, 0, 1):
            for dy in (-1, 0, 1):
                for dz in (-1, 0, 1):
                    for e in cells.get((key[0] + dx, key[1] + dy, key[2] + dz), ()):
                        if np.linalg.norm(p - e) < min(g, gap * 1.0) * .8: near = True
        if not near: cells.setdefault(key, []).append(p); out.append((V(p), V(nn).normalized()))
    return out


def paint(o, colour):
    """colour(i): (r, g, b) in 0 to 1 for every point."""
    a = o.data.color_attributes.new("Col", "FLOAT_COLOR", "POINT")
    a.data.foreach_set("color", np.array([(*colour(i), 1) for i in range(len(o.data.vertices))], np.float32).ravel())


def mix(a, b, t):
    t = max(0, min(1, t)); return tuple(x + (y - x) * t for x, y in zip(a, b))


def bind(o, rig, parts, W):
    for j, n in enumerate(parts):
        g = o.vertex_groups.new(name=n)
        for i in np.nonzero(W[:, j])[0]: g.add([int(i)], float(W[i, j]), "REPLACE")
    m = o.modifiers.new("rig", "ARMATURE"); m.object = rig; o.parent = rig


def skeleton(m, names):
    """One bone for every part of a movement, all at rest in the design."""
    a = bpy.data.armatures.new("rig"); rig = bpy.data.objects.new("rig", a); bpy.context.scene.collection.objects.link(rig); bpy.context.view_layer.objects.active = rig; bpy.ops.object.mode_set(mode="EDIT")
    for n in names:
        b = a.edit_bones.new(n); p = m.parts[n][2]; b.head = p; b.tail = p + V((0, 0, .3))
    bpy.ops.object.mode_set(mode="OBJECT"); return rig


def pose(rig, m, t):
    for b in rig.pose.bones: b.matrix = m.world(b.name, t) @ rig.data.bones[b.name].matrix_local
