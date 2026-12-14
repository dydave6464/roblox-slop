"""Sculpted robots: bodies with bones, muscles and lapped armour, and a painted metal texture.

A Solid is one closed body (a trunk, a leg, a head), made from lofts: lines with a changing width, height and depth.
Its details (lapped plates, grooves, rivets, scales) are sculpted on a very fine mesh. That mesh is thinned out for the
game, and its detail goes into two pictures: colour (with dirt in the corners and bare metal on the edges) and normal.
Every moving part is one mesh with that texture, plus its lights. Nothing bends, as for all robots."""
from math import cos, pi, radians, sin

import bpy
import numpy as np
from mathutils import Vector as V, noise

from machine import add, tube
from parts import lin
from smooth import surface

FAR = 9.0


def smooth(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1); return t * t * (3 - 2 * t)


def least(a, b, k):
    h = np.clip(.5 + .5 * (a - b) / k, 0, 1); return a * (1 - h) + b * h - k * h * (1 - h)


def most(a, b, k): return -least(-a, -b, k)


def flow(rows, part=4):
    """Rows of numbers, with flowing steps in between."""
    p = np.array(rows, float); p = np.vstack([2 * p[0] - p[1], p, 2 * p[-1] - p[-2]]); out = []
    for j in range(len(p) - 3):
        a, b, c, d = p[j:j + 4]
        for i in range(part): t = i / part; out.append(.5 * ((2 * b) + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t * t + (3 * b - a - 3 * c + d) * t ** 3))
    return np.array(out + [p[-2]])


class Loft:
    """rows: (x, y, z, half width, up, down). up and down are seen across the line, side is the width.
    square: 2 is an ellipse, more is boxier."""

    def __init__(self, rows, k=.15, square=2.0, side=(1, 0, 0), part=4, cut=False):
        r = flow(rows, part); r[:, 3:] = np.maximum(r[:, 3:], .012); self.p, self.q, self.k, self.n, self.cut = r[:, :3], r[:, 3:], k, square, cut; self.side = np.array(side, float); d = np.linalg.norm(np.diff(self.p, axis=0), axis=1); self.s = np.concatenate([[0], np.cumsum(d)]); big = self.q.max(1)[:, None]; self.lo, self.hi = (self.p - big).min(0), (self.p + big).max(0)

    def at(self, P, more=False):
        best = np.full(P.shape[:-1], 1e9, np.float32); out = np.full(P.shape[:-1], FAR, np.float32); S = np.zeros_like(out); A = np.zeros_like(out); last = len(self.p) - 2
        for i in range(last + 1):
            a, b = self.p[i], self.p[i + 1]; d = b - a; l = np.linalg.norm(d); d = d / l; w = P - a; raw = w @ d; t = np.clip(raw, 0, l); over = np.where(t != raw, raw - t, 0); c = w - t[..., None] * d; far = np.einsum("...i,...i", c, c); on = far < best
            if not on.any(): continue
            x = self.side - d * (self.side @ d); x = x / np.linalg.norm(x); u = np.cross(x, d); u = u if u[2] > 0 or (abs(u[2]) < 1e-6 and u[1] > 0) else -u; f = t / l; q = self.q[i] + (self.q[i + 1] - self.q[i]) * f[..., None]; cx, cu = c @ x, c @ u; h = np.where(cu > 0, q[..., 1], q[..., 2])
            rho = ((np.abs(cx) / q[..., 0]) ** self.n + (np.abs(cu) / h) ** self.n) ** (1 / self.n); cap = np.abs(over) / np.minimum(q.min(-1), .6); cap = cap if i in (0, last) else cap * .0 + np.abs(over) / q.min(-1); rho = np.sqrt(rho ** 2 + cap ** 2); far_ = np.sqrt(far); d_ = np.where(rho > 1e-4, far_ * (1 - 1 / np.maximum(rho, 1e-4)), -q.min(-1)); d_ = np.maximum(d_, -q.min(-1))
            best = np.where(on, far, best); out = np.where(on, d_, out); S = np.where(on, self.s[i] + t, S); A = np.where(on, np.arctan2(np.abs(cx), cu), A)
        return (out, S, A) if more else out


class Ball:
    def __init__(self, c, r, rot=(0, 0, 0), k=.15, cut=False):
        from mathutils import Euler
        self.c, self.r, self.k, self.cut = np.array(c, float), np.array(r if isinstance(r, (tuple, list)) else (r, r, r), float), k, cut; self.R = np.array(Euler([radians(a) for a in rot]).to_matrix()); self.lo, self.hi = self.c - self.r.max(), self.c + self.r.max()

    def at(self, P):
        q = (P - self.c) @ self.R; a = np.linalg.norm(q / self.r, axis=-1); b = np.linalg.norm(q / self.r ** 2, axis=-1); return a * (a - 1) / np.maximum(b, 1e-6)


class Disc:
    """A round plate or hole."""

    def __init__(self, a, b, r, k=.05, cut=False):
        self.a, self.b, self.rr, self.k, self.cut = np.array(a, float), np.array(b, float), r, k, cut; self.lo, self.hi = np.minimum(self.a, self.b) - r, np.maximum(self.a, self.b) + r

    def at(self, P):
        d = self.b - self.a; l = np.linalg.norm(d); d = d / l; w = P - self.a; t = w @ d; e = np.linalg.norm(w - t[..., None] * d, axis=-1) - self.rr; return most(e, np.maximum(-t, t - l), .03)


class Poly:
    """A plate with straight edges, drawn from the side (axes y, z), the front (x, z) or above (x, y)."""

    def __init__(self, pts, axes=(1, 2), only=None):
        self.p, self.axes, self.only = np.array(pts, float), axes, only; self.mid = self.p.mean(0)

    def at(self, P):
        q = P[..., list(self.axes)]; d = np.full(q.shape[:-1], 1e9, np.float32); inside = np.zeros(q.shape[:-1], bool)
        for a, b in zip(self.p, np.roll(self.p, -1, 0)):
            e = b - a; w = q - a; t = np.clip((w @ e) / (e @ e), 0, 1); d = np.minimum(d, np.linalg.norm(w - t[..., None] * e, axis=-1)); hit = (a[1] > q[..., 1]) != (b[1] > q[..., 1]); inside ^= hit & (q[..., 0] < (b[0] - a[0]) * (q[..., 1] - a[1]) / (b[1] - a[1] if b[1] != a[1] else 1e-9) + a[0])
        d = np.where(inside, -d, d)
        return d if self.only is None else np.maximum(d, self.only(P))

    def bolts(self, inset=.16):
        """A place for a bolt in every corner."""
        return [a + (self.mid - a) / np.linalg.norm(self.mid - a) * inset for a in self.p]


def armour_plate(D, P, poly, high=.07, rim=.03, bolts=.16, size=.035, inner=0):
    """A thick plate on the surface with a dark gap round it, bolts in its corners and a step inside."""
    M = poly.at(P); D = D - high * smooth(.0, -.035, M) + .045 * np.exp(-((M - rim) / rim) ** 2)
    if inner: D = D + .022 * np.exp(-((M + inner) / .014) ** 2)
    if bolts:
        q = P[..., list(poly.axes)]; on = M < 0
        for c in poly.bolts(bolts): e = np.linalg.norm(q - c, axis=-1); D = D + on * (.02 * np.exp(-((e - size * 1.35) / .012) ** 2) - .022 * smooth(size, size * .6, e))
    return D


class Solid:
    """shapes are for the right side when both is True; the left is the same. parts: name -> region(P, info) below 0."""

    def __init__(self, parts, cell=.03, both=True, mirror=False):
        self.parts, self.cell, self.both, self.mirror, self.shapes, self.details, self.lights, self.extra, self.late = parts, cell, both, mirror, [], [], [], [], []

    def put(self, *shapes): self.shapes += shapes; return shapes[0]

    def detail(self, fn):
        """fn(P, D, info) gives a new D: plates, grooves."""
        self.details.append(fn); return fn

    def points(self, lo, n, at=None): return np.stack(np.meshgrid(*((lo[i] + np.arange(n[i]) * self.cell).astype(np.float32) for i in range(3)), indexing="ij"), -1)

    def melt(self, P):
        """Distance and the (length, angle) on the first loft."""
        Q = P.copy()
        if self.both: Q[..., 0] = np.abs(Q[..., 0])
        D, info = None, None
        for s in self.shapes:
            if D is None: D, *info = s.at(Q, True); continue
            if s.cut: D = most(D, -s.at(Q), s.k)
            else: D = least(D, s.at(Q), s.k)
        return D.astype(np.float32), info, Q

    def grid(self):
        add_ = [s for s in self.shapes + self.late if not s.cut]; lo = np.min([s.lo for s in add_], 0) - .2; hi = np.max([s.hi for s in add_], 0) + .2
        if self.both: lo[0] = -hi[0]
        n = np.ceil((hi - lo) / self.cell).astype(int) + 1; return lo, n


def read(D, lo, cell, Q, out=FAR):
    q = (Q - lo) / cell; top = np.array(D.shape) - 1.001; inside = ((q >= 0) & (q <= top)).all(-1); q = np.clip(q, 0, top); i = q.astype(int); f = q - i; v = 0
    for a in (0, 1):
        for b in (0, 1):
            for c in (0, 1): v = v + D[i[:, 0] + a, i[:, 1] + b, i[:, 2] + c] * (f[:, 0] if a else 1 - f[:, 0]) * (f[:, 1] if b else 1 - f[:, 1]) * (f[:, 2] if c else 1 - f[:, 2])
    return np.where(inside, v, out)


def hexes(*c): return np.array([lin(x) for x in c], np.float32)


def grain(Q, size, seed=0):
    """Soft noise from -1 to 1 at points: some waves over each other."""
    r = np.random.default_rng(seed); v = np.zeros(len(Q), np.float32); amp = 0
    for o in range(3):
        for _ in range(5): d = r.normal(size=3); d /= np.linalg.norm(d); f = 2 * pi / size * 2 ** o * r.uniform(.7, 1.3); v += np.sin(Q @ d * f + r.uniform(0, 7) + 1.7 * np.sin(Q @ np.roll(d, 1) * f * .6)) * .5 ** o
        amp += .5 ** o
    return np.clip(v / (amp * 2.2), -1, 1)


def scratches(Q, N, seed=0, count=60, long=.5):
    """1 on thin lines scattered over the surface."""
    r = np.random.default_rng(seed); out = np.zeros(len(Q), np.float32)
    for i in r.integers(0, len(Q), count):
        n = N[i]; d = r.normal(size=3); d -= n * (d @ n); d /= np.linalg.norm(d); w = Q - Q[i]; t = w @ d; e = np.linalg.norm(w - t[:, None] * d, axis=1); l = long * r.uniform(.3, 1); out = np.maximum(out, (np.abs(t) < l) * np.clip(1 - e / (.012 + .012 * (1 - np.abs(t) / l)), 0, 1) * r.uniform(.4, 1))
    return out


class Sculpture:
    """All solids of a robot. paint(solid, Q, N, info) gives (colour index, how metal) for points."""

    def __init__(self, r, triangles=12000, size=1024):
        self.r, self.triangles, self.size, self.solids, self.paints = r, triangles, size, [], []

    def solid(self, parts, paint, **k): s = Solid(parts, **k); self.solids.append(s); self.paints.append(paint); return s

    def build(self):
        r, made = self.r, []; fields = []; r.bone = []
        for s in self.solids:
            lo, n = s.grid(); P = s.points(lo, n); D, info, Q = s.melt(P); plain = D.copy()
            for fn in s.details: D = fn(Q, D, info).astype(np.float32)
            for x in s.late: D = (most(D, -x.at(Q), x.k) if x.cut else least(D, x.at(Q), x.k)).astype(np.float32)  # on top of the plates
            fields.append((s, lo, D, P, Q, info, plain))

        def total(X, skip=None):
            v = np.full(len(X), FAR, np.float32)
            for s, lo, D, *_ in fields:
                for m in ((1, -1) if s.mirror else (1,)): v = np.minimum(v, read(D, lo, s.cell, X * (m, 1, 1)))
            return v
        high = []
        for (s, lo, D, P, Q, info, plain), paint in zip(fields, self.paints):
            for name, region in s.parts.items():
                F = D if region is None else most(D, region(Q, info).astype(np.float32), .05); o = surface(F, lo, s.cell, 10 ** 9, name, 1); self.shade(o, s, paint, total, D, lo); high.append((name, s, o))
            for name, colour, fn, eye in s.lights: r.lights.append((name, colour, surface(fn(Q, D, info, plain).astype(np.float32), lo, s.cell, 500, "light", 1), eye, s.mirror))
        area = [sum(f.area for f in o.data.polygons) for *_, o in high]; low = []
        for (name, s, o), a in zip(high, area):
            me = o.data.copy(); l = bpy.data.objects.new(name + "_low", me); bpy.context.scene.collection.objects.link(l); m = l.modifiers.new("d", "DECIMATE"); weight = sum(b * (2 if t[1].mirror else 1) for t, b in zip(high, area)); m.ratio = min(1, self.triangles * a / weight / (2 * len(me.polygons))); dg = bpy.context.evaluated_depsgraph_get(); new = bpy.data.meshes.new_from_object(l.evaluated_get(dg)); l.modifiers.clear(); l.data = new
            while new.color_attributes: new.color_attributes.remove(new.color_attributes[0])
            if s.both:  # the left side is the right side again: twice as sharp
                import bmesh
                b = bmesh.new(); b.from_mesh(new); bmesh.ops.bisect_plane(b, geom=[*b.verts, *b.edges, *b.faces], plane_co=(0, 0, 0), plane_no=(1, 0, 0), dist=1e-4, clear_inner=True)
                for v in b.verts: v.co.x = 0 if abs(v.co.x) < 2e-4 else v.co.x
                b.to_mesh(new); b.free()
            new.shade_smooth(); low.append(l)
        for (name, s, o), l in zip(high, low):  # teeth and claws are the same in both
            for part, (v, f), colour in s.extra:
                if part == name and (not s.both or sum(p[0] for p in v) > 0): r.bone.append((name, s, v, f, colour))
        r.bones = list(dict.fromkeys(b[4] for b in r.bone)); self.bake(high, low); self.swatch(); r.living = True
        for (name, s, o), l in zip(high, low):
            me = l.data; uv = me.uv_layers[0].data
            self.pour(name, me, uv, s)
            bpy.data.objects.remove(o, do_unlink=True); bpy.data.objects.remove(l, do_unlink=True)

    def pour(self, part, me, uv, s):
        from parts import Shape
        bm = self.r._bm("@skin"); layer = bm.loops.layers.uv.get("UV") or bm.loops.layers.uv.new("UV"); middle = {}
        for side in (1, -1) if s.mirror or s.both else (1,):
            vs = [middle[i] if i in middle else bm.verts.new((v.co.x * side, v.co.y, v.co.z)) for i, v in enumerate(me.vertices)]
            if s.both and side > 0: middle = {i: q for i, (q, v) in enumerate(zip(vs, me.vertices)) if v.co.x == 0}
            self.r.shapes.append(Shape("@skin", vs, part.format(side)))
            for p in me.polygons:
                loops = list(p.loop_indices); loops = loops if side > 0 else loops[::-1]
                try: f = bm.faces.new([vs[me.loops[i].vertex_index] for i in loops])
                except ValueError: continue
                for c, i in zip(f.loops, loops): c[layer].uv = uv[i].uv
        for name, t, v, f, colour in self.r.bone:  # teeth and claws share one small spot of the texture
            if name != part or t is not s: continue
            n = len(v); k = self.r.bones.index(colour); size = self.size
            for side in (1, -1) if s.mirror or s.both else (1,):
                vs = [bm.verts.new((p[0] * side, p[1], p[2])) for p in v]; self.r.shapes.append(Shape("@skin", vs, part.format(side)))
                for q in f:
                    q = q if side > 0 else q[::-1]; face = bm.faces.new([vs[i] for i in q])
                    for c, i in zip(face.loops, q): c[layer].uv = ((5 + 8 * k) / size, (3 + 26 * i / n) / size)

    def shade(self, o, s, paint, total, D, lo):
        """Colour of every point: paint, bare metal on edges, dirt in corners, scratches and spots."""
        me = o.data; n = len(me.vertices); X = np.empty(n * 3, np.float32); me.vertices.foreach_get("co", X); X = X.reshape(-1, 3); N = np.empty(n * 3, np.float32); me.vertices.foreach_get("normal", N); N = N.reshape(-1, 3)
        Q = X.copy()
        if s.both: Q[:, 0] = np.abs(Q[:, 0])
        _, info, _ = s.melt(X[None]); info = [i[0] for i in info]; colour, metal, bump = paint(Q, N, info); colour, metal = np.array(colour, np.float32), np.array(metal, np.float32)
        ao = np.ones(n, np.float32)
        for d, w in ((.06, .5), (.15, .45), (.4, .4), (.9, .3)): ao -= w * np.clip(1 - total(X + N * d) / d, 0, 1)
        ao = np.clip(ao, .12, 1); bend = read(D, lo, s.cell, X - N * .07) / -.07; edge = smooth(.04, .3, 1 - bend) * smooth(.75, .95, ao)
        worn = np.clip(edge * (.75 + .6 * grain(X, .5, 2)), 0, 1) + .55 * scratches(X, N, 5) * (metal < .9); worn = np.clip(worn, 0, 1)[:, None]; bare = np.clip(colour * 1.6 + .16, 0, .8)
        colour = colour * (1 + .16 * grain(X, 1.5, 1) + .10 * grain(X, .22, 3))[:, None]; colour = colour * (1 - worn) + bare * worn; dirt = (1 - ao) ** 1.0; streak = smooth(.1, .8, grain(X * (3, 3, .5), .8, 7)) * .22; shade = np.clip(1 - .85 * dirt - streak * (np.abs(N[:, 2]) < .7), .1, 1)
        low, top = X[:, 2].min(), X[:, 2].max(); colour = colour * shade[:, None] * (.86 + .2 * np.clip(N[:, 2] * .5 + .5, 0, 1))[:, None]
        rough = np.clip(.5 - .2 * worn[:, 0] + .3 * dirt + .1 * grain(X, .3, 9) - .1 * metal, .15, .95); metal = np.clip(metal * .8 + .45 * worn[:, 0] - .4 * dirt, 0, 1)
        for name, c in (("Col", colour), ("Mat", np.stack([rough * 0 + 1, rough, metal], 1))): me.color_attributes.new(name, "FLOAT_COLOR", "POINT").data.foreach_set("color", np.concatenate([np.clip(c, 0, 1), np.ones((n, 1))], 1).astype(np.float32).ravel())
        for k, fn in getattr(self, "auras", {}).items():  # light that comes out of the skin itself: a picture of where it shines
            near = np.clip(1 - read(D, lo, s.cell, X + N * .09) / .09, 0, 1); wide = np.clip(1 - read(D, lo, s.cell, X + N * .2) / .2, 0, 1); g = np.clip(fn(X, Q, N, near, wide), 0, 1); me.color_attributes.new("aura-" + k, "FLOAT_COLOR", "POINT").data.foreach_set("color", np.stack([g, g, g, g * 0 + 1], 1).astype(np.float32).ravel())
        if bump is not None: me.vertices.foreach_set("co", (X + N * np.array(bump, np.float32)[:, None]).ravel()); me.update()

    def swatch(self):
        """The small spot for teeth and claws, in the corner that the rest leaves free."""
        for kind, im in self.r.pictures.items():
            px = np.empty(self.size * self.size * 4, np.float32); im.pixels.foreach_get(px); px = px.reshape(self.size, self.size, 4)
            for k, colour in enumerate(self.r.bones):
                for y in range(32): t = y / 31; c = tuple(int(colour[i:i + 2], 16) / 255 * (.62 + .4 * smooth(0, .7, t)) for i in (1, 3, 5)) if kind == "colour" else (1, .35, 0) if kind == "matter" else (.5, .5, 1) if kind == "normal" else (0, 0, 0); px[y, 8 * k:8 * k + 10, :3] = c
            im.pixels.foreach_set(px.ravel()); im.update(); im.pack()

    def bake(self, high, low):
        sc = bpy.context.scene; engine = sc.render.engine; sc.render.engine = "CYCLES"; sc.cycles.samples = 1; sc.cycles.use_denoising = False
        for o in bpy.context.selected_objects: o.select_set(False)
        for l in low: l.select_set(True)
        bpy.context.view_layer.objects.active = low[0]
        for l in low: l.data.uv_layers.new(name="UV")
        bpy.ops.object.mode_set(mode="EDIT"); bpy.ops.mesh.select_all(action="SELECT"); bpy.ops.uv.smart_project(angle_limit=radians(62), island_margin=.004, area_weight=.3); bpy.ops.uv.average_islands_scale(); bpy.ops.uv.pack_islands(margin=.003, rotate=True); bpy.ops.object.mode_set(mode="OBJECT")
        for l in low:  # leaves the lowest strip free for the teeth
            for q in l.data.uv_layers[0].data: q.uv.y = .035 + q.uv.y * .965
        hidden = [o for o in sc.objects if o.type == "MESH" and o not in low and o not in [h[2] for h in high]]; was = [o.hide_render for o in hidden]
        for o in hidden: o.hide_render = True
        self.r.pictures = {}
        for kind in ("colour", "matter", "normal", *("aura-" + k for k in getattr(self, "auras", {}))):
            im = bpy.data.images.new(kind, self.size, self.size, alpha=False, float_buffer=False); im.colorspace_settings.name = "sRGB" if kind == "colour" else "Non-Color"; self.r.pictures[kind] = im; first = True
            for (name, s, o), l in zip(high, low):
                for x, node_for in ((o, False), (l, True)):
                    m = bpy.data.materials.new("bake"); m.use_nodes = True; nt = m.node_tree; x.data.materials.clear(); x.data.materials.append(m)
                    if node_for: t = nt.nodes.new("ShaderNodeTexImage"); t.image = im; nt.nodes.active = t; t.select = True
                    elif kind != "normal": a = nt.nodes.new("ShaderNodeVertexColor"); a.layer_name = {"colour": "Col", "matter": "Mat"}.get(kind, kind); e = nt.nodes.new("ShaderNodeEmission"); nt.links.new(a.outputs[0], e.inputs[0]); nt.links.new(e.outputs[0], nt.nodes["Material Output"].inputs[0])
                for q in bpy.context.selected_objects: q.select_set(False)
                o.select_set(True); l.select_set(True); bpy.context.view_layer.objects.active = l
                bpy.ops.object.bake(type="NORMAL" if kind == "normal" else "EMIT", use_selected_to_active=True, cage_extrusion=.07, max_ray_distance=.2, margin=6, use_clear=first); first = False
            im.pack()
        for o, w in zip(hidden, was): o.hide_render = w
        sc.render.engine = engine


def skin_material(name, pictures):
    m = bpy.data.materials.new(name); m.use_nodes = True; nt = m.node_tree; b = nt.nodes["Principled BSDF"]; T = {}
    for k, im in pictures.items(): t = nt.nodes.new("ShaderNodeTexImage"); t.image = im; T[k] = t
    nt.links.new(T["colour"].outputs[0], b.inputs["Base Color"]); s = nt.nodes.new("ShaderNodeSeparateColor"); nt.links.new(T["matter"].outputs[0], s.inputs[0]); nt.links.new(s.outputs[1], b.inputs["Roughness"]); nt.links.new(s.outputs[2], b.inputs["Metallic"])  # green and blue: as a .glb wants them
    n = nt.nodes.new("ShaderNodeNormalMap"); nt.links.new(T["normal"].outputs[0], n.inputs["Color"]); nt.links.new(n.outputs[0], b.inputs["Normal"]); return m


def claw(a, b, thick, hook=(0, 0, -.1), n=10, steps=6):
    a, b, hook = V(a), V(b), V(hook); pts = [a.lerp(b, i / steps) - hook * 4 * (i / steps) * (1 - i / steps) for i in range(steps + 1)]; return tube(pts, [thick * (1 - (i / steps) ** 1.7) + .004 for i in range(steps + 1)], n)


def finish_lights(r):
    """Lights are parts of the bright colour; eyes are parts of their own, so that they can blink."""
    for part, colour, o, eye, mirror in r.lights:
        v, f = [p.co.copy() for p in o.data.vertices], [tuple(p.vertices) for p in o.data.polygons]
        for x in (1, -1) if mirror else (1,):
            w = [V((p.x * x, p.y, p.z)) for p in v]; g = f if x > 0 else [q[::-1] for q in f]
            if eye is None: add(r, colour, w, g, part.format(x)); continue
            for side in (1, -1):
                on = [i for i, p in enumerate(w) if p.x * side > 0]; new = {i: k for k, i in enumerate(on)}; way = V((eye[0] * side, eye[1], eye[2])).normalized(); r.blinks = getattr(r, "blinks", []); tag = f"blink{len(r.blinks)}"; at = sum((w[i] for i in on), V()) / len(on); r.blinks.append((tag, at, way.cross(V((0, 0, 1))).normalized(), way * .16, None, part)); add(r, colour, [w[i] for i in on], [tuple(new[i] for i in q) for q in g if q[0] in new], tag)
        bpy.data.objects.remove(o, do_unlink=True)


def scales(Q, size, depth):
    """Small plates like skin: how far every point stands out."""
    out = np.empty(len(Q), np.float32)
    for i, p in enumerate(Q / size): d = noise.voronoi(p.tolist())[0]; out[i] = d[1] - d[0]
    return (smooth(0, .22, out) - 1) * depth


def lock(at, way, out, long, wide, bend=.35, thick=.3, steps=5):
    """A lock of steel fur: a flat, curved blade. way: where it points. out: away from the body."""
    at, way, out = V(at), V(way).normalized(), V(out).normalized(); side = way.cross(out).normalized(); up = side.cross(way); v, f = [], []; p = at.copy(); d = way.copy(); n = 6
    for i in range(steps + 1):
        t = i / steps; w = wide * (.6 + .9 * t if t < .4 else .96 * (1 - ((t - .4) / .6) ** 1.6)) + .003; v += [p + side * cos(2 * pi * k / n) * w + up * sin(2 * pi * k / n) * w * thick for k in range(n)]; p = p + d * long / steps; d = (d + up * -bend / steps).normalized(); up = side.cross(d)
    for i in range(steps): f += [(i * n + k, i * n + (k + 1) % n, (i + 1) * n + (k + 1) % n, (i + 1) * n + k) for k in range(n)]
    return v, f


class Wheel:
    """A tyre with deep treads and a steel hub, turning round the X axis."""

    def __init__(self, c, R, wide, lugs=14):
        self.c, self.R, self.wide, self.lugs, self.k, self.cut = np.array(c, float), R, wide, lugs, .03, False; b = np.array((wide + .1, R + .1, R + .1)); self.lo, self.hi = self.c - b, self.c + b

    def at(self, P, more=False):
        w = P - self.c; x, q, t = w[..., 0], np.hypot(w[..., 1], w[..., 2]), np.arctan2(w[..., 2], w[..., 1]); a = np.abs(x); R, W = self.R, self.wide; wave = ((t / (2 * pi) * self.lugs + .28 * np.sign(x) * smooth(0, W, a)) % 1); lug = smooth(.12, .2, wave) * smooth(.62, .54, wave); tyre = most(most(q - (R - .07 * R) - .1 * R * lug, a - W, .12 * R), .52 * R - q, .05); hub = most(q - .56 * R, a - W * .72 + .25 * W * smooth(.16 * R, .5 * R, q), .03); cap = most(q - .17 * R, a - W * .95, .03)
        spokes = np.abs(((t / (2 * pi) * 5) % 1) - .5) * q * 2 * pi / 5; D = least(least(tyre, hub, .02), cap, .03); D = np.where((q < .5 * R) & (q > .22 * R), D + .09 * W / .25 * smooth(.07 * R, .12 * R, spokes), D); return (D, q / R, a / W) if more else D
