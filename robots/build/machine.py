"""Living machines: smooth bodies of curved armour plates over a dark, bending inside, with light in the seams.

A Machine is a Beast (smooth.py) whose surface is cut into plates. A plate is a piece of the body's own surface,
a bit thicker, so that it always follows the shape. Plates don't bend: each one hangs on one bone."""
from math import cos, pi, sin

import bpy
import numpy as np
from mathutils import Vector as V

from smooth import Beast, bind, paint, surface


def hard(a, b, k=.04):
    """Both at once, with a round edge of size k."""
    h = np.clip(.5 - .5 * (b - a) / k, 0, 1); return b * (1 - h) + a * h + k * h * (1 - h)


class Area(Beast):
    """A place on the body, made with ball() and limb(); limit() cuts it off at a flat plane."""

    def __init__(self):
        super().__init__(); self.planes, self.press = [], None

    def through(self, at, way, much=.12):
        """Goes deep into the body along a way, so a flat drawing always reaches the curved surface."""
        self.press = (np.array(at, float), np.array(V(way).normalized(), float), much); return self

    def limit(self, at, way):
        self.planes.append((np.array(at, float), np.array(V(way).normalized(), float))); return self

    def at(self, P):
        Q = P
        if self.press: a, n, much = self.press; Q = P - ((P - a) @ n)[..., None].astype(np.float32) * n.astype(np.float32) * (1 - much)
        D = self.melt(Q) if self.shapes else np.full(P.shape[:-1], -9.0, np.float32)
        for a, n in self.planes: D = np.maximum(D, ((P - a) @ n).astype(np.float32))
        return D


class Machine(Beast):
    def __init__(self, cell=.05, gap=.07):
        super().__init__(cell); self.plates, self.marks, self.gap = [], [], gap

    def plate(self, look, area, out=.07, light=None, slope=None, part=None, both=True):
        """look: a material and a colour function. light: the material of the seam round it.
        slope: (from, to, extra): gets thicker along that way, so plates seem to lie over each other."""
        self.plates.append((look, area, out, light, slope, part, both)); return self

    def mark(self, look, area, out=.09, both=True, eye=None):
        """Something painted or shining on top of the plates. eye: the way it looks (right side), for a light that blinks."""
        self.marks.append((look, area, out, both, eye)); return self

    def build(self, inside, triangles, rigid=False):
        """inside: the look of the body under the plates. triangles: inside, plates and marks together.
        rigid: the inside in one piece for each part, with round joints, instead of one skin that bends."""
        lo, P = self.grid(); D = self.melt(P); mirror = P * np.array((1, 1, 1)); mirror[..., 0] = np.abs(mirror[..., 0]); made = []; taken = np.full(D.shape, 9.0, np.float32); cell = self.cell; top = np.full(D.shape, 0.0, np.float32); share = triangles / (1.6 + len(self.plates) * .2)

        def seen(q, limit):  # below the surface of the body nobody sees a plate
            return self.melt(q.astype(np.float32)) < limit
        fields = []
        for look, area, out, light, slope, part, both in self.plates:
            M = area.at(mirror if both else P); M = np.maximum(M, self.gap - taken); taken = np.minimum(taken, M); high = np.full(D.shape, out, np.float32)
            if slope: a, b, more = slope; a, b = np.array(a, float), np.array(b, float); d = b - a; high = high + np.clip(((P - a) @ d) / (d @ d), 0, 1).astype(np.float32) * more
            fields.append((look, M, high, light, part)); top = np.where(M < 0, high, top)
        size = np.array([max(1, np.count_nonzero((M < 0) & (np.abs(D) < cell))) for _, M, *_ in fields] or [1], float); size = size ** .8 / (size ** .8).sum()
        for (look, M, high, light, part), q in zip(fields, size):
            F = hard(hard(D - high, M, .05), -(D + .13), .03)
            if not (F < 0).any(): print("EMPTY plate", self.plates[[id(x[1]) for x in fields].index(id(M))][1].shapes[0][2:4]); continue
            o = surface(F, lo, cell, max(60, triangles * .8 * q), "plate", 3, lambda v: seen(v, -.085)); made.append((o, look, part, True))
            if light:
                G = hard(hard(D - .035, np.abs(M - self.gap * .5) - self.gap * .72, .02), -(D + .13), .02)
                if (G < 0).any(): o = surface(G, lo, cell, max(300, triangles * .2 * q), "seam", 3, lambda v: seen(v, -.085)); made.append((o, light, part, True))
        for look, area, out, both, eye in self.marks:
            M = area.at(mirror if both else P); F = hard(hard(D - np.maximum(top, 0) - (out - .07), M, .02), -(D - np.maximum(top, 0) + .09), .02)
            if (F < 0).any(): made.append((surface(F, lo, cell, 1100 if rigid else 2600, "mark", 2, lambda v: seen(v, .0)), look, ("eye", eye) if eye else None, True))
            else: print("EMPTY mark")
        if not rigid:
            o = surface(D, lo, cell, triangles * .22, "inside"); made.append((o, inside, None, False)); self.made = made; return made
        still = [a for _, a, _, _, _, part, both in self.plates if part is None]; parts = sorted({s[1] for s in self.shapes if not s[-1]}); every = [s for s in self.shapes if not s[-1]]

        def hidden(q, n):
            """Under a plate, and far from where this part meets another one."""
            m = q.copy(); m[:, 0] = np.abs(m[:, 0]); deep = np.min([a.at(m if b else q) for a, b in ((x[1], x[6]) for x in self.plates if x[5] is None)], axis=0) if still else np.full(len(q), 9.0); near = [self.far(s, q) for s in every if s[1] != n]; return (deep < -.16) & ((np.min(near, axis=0) if near else 9.0) > .22)
        for n in parts:
            one = Beast(cell); one.shapes = [s for s in self.shapes if s[1] == n or s[-1]]; big = np.count_nonzero(np.abs(one.melt(P)) < cell); o = surface(one.melt(P) + .012, lo, cell, max(90, triangles * .22 * big / max(1, np.count_nonzero(np.abs(D) < cell))), "inside", 2, lambda v, n=n: hidden(v.astype(np.float32), n)); made.append((o, inside, n, None))
        self.made = made; return made

    def pour(self, r, inside, triangles):
        """Puts the machine in a Robot (parts.py) as shapes, so movement, checks and export work as for every robot."""
        r.living = True
        for o, look, part, stiff in self.build(inside, triangles, True):
            Q = np.array([v.co for v in o.data.vertices]); faces = [tuple(f.vertices) for f in o.data.polygons]; eye = part[1] if isinstance(part, tuple) else None
            if stiff is None: add(r, look, Q, faces, part); bpy.data.objects.remove(o, do_unlink=True); continue
            names, W = self.weights(Q.astype(np.float32), .02); label = islands(len(Q), o.data.edges) if not eye else (Q[:, 0] > 0).astype(int)  # an eye of several bars blinks as one
            for k in np.unique(label):
                on = np.nonzero(label == k)[0]; side = 1 if Q[on][:, 0].mean() > 0 else -1; n = part.format(side) if part and not eye else names[int(np.argmax(W[on].sum(0)))]; new = {int(v): i for i, v in enumerate(on)}; f = [tuple(new[v] for v in q) for q in faces if q[0] in new]
                if not f: continue
                if eye:
                    way = V((eye[0] * side, eye[1], eye[2])).normalized(); tag = f"blink{len(getattr(r, 'blinks', []))}"; r.blinks = getattr(r, "blinks", []); at = V(Q[on].mean(0)); r.blinks.append((tag, at, way.cross(V((0, 0, 1))).normalized(), way * .14, None, n)); n = tag
                add(r, look, Q[on], f, n)
            bpy.data.objects.remove(o, do_unlink=True)

    def rig(self, rig, names, spare=0):
        """Fastens everything to the bones: plates to one bone each, the inside bends."""
        for o, (mat, colour), part, stiff in self.made:
            o.data.materials.append(mat); Q = np.array([v.co for v in o.data.vertices])
            if colour: N = [v.normal.copy() for v in o.data.vertices]; paint(o, lambda i: colour(Q[i], N[i]))
            parts, W = self.weights(Q.astype(np.float32), .1 if not stiff else .02)
            if stiff:  # every loose piece as a whole
                up = list(range(len(Q)))

                def root(i):
                    while up[i] != i: up[i] = up[up[i]]; i = up[i]
                    return i
                for e in o.data.edges: a, b = root(e.vertices[0]), root(e.vertices[1]); up[a] = b
                r = np.array([root(i) for i in range(len(Q))])
                for k in np.unique(r):
                    on = r == k; j = int(np.argmax(W[on].sum(0))); W[on] = 0; W[on, parts.index(part.format(1 if Q[on][:, 0].mean() > 0 else -1)) if part else j] = 1  # {}: the side it is on
            bind(o, rig, parts, W)
        return [m[0] for m in self.made]


def tube(pts, rs, n=10):
    """A round, bent horn or tooth."""
    v, f = [], []; u = None
    for i, p in enumerate(pts):
        d = (pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]).normalized(); u = (u - d * u.dot(d)).normalized() if u else d.orthogonal().normalized(); w = d.cross(u)
        v += [p + (u * cos(2 * pi * k / n) + w * sin(2 * pi * k / n)) * max(rs[i], .002) for k in range(n)]
    for i in range(len(pts) - 1): f += [(i * n + k, i * n + (k + 1) % n, (i + 1) * n + (k + 1) % n, (i + 1) * n + k) for k in range(n)]
    return v, f + [tuple(range(n))[::-1], tuple(range((len(pts) - 1) * n, len(pts) * n))]


def islands(n, edges):
    """For every point the number of the loose piece it is in."""
    up = list(range(n))

    def root(i):
        while up[i] != i: up[i] = up[up[i]]; i = up[i]
        return i
    for e in edges: a, b = root(e.vertices[0]), root(e.vertices[1]); up[a] = b
    return np.array([root(i) for i in range(n)])


def add(r, colour, points, faces, part):
    """A finished piece as one shape of a Robot."""
    from parts import Shape
    bm = r._bm(colour); vs = [bm.verts.new(V(p)) for p in points]; r.shapes.append(Shape(colour, vs, part))
    for f in faces:
        if len(set(f)) > 2:
            try: bm.faces.new([vs[i] for i in f])
            except ValueError: pass  # the same face twice


def pour_piece(r, colour, part, o):
    """A piece made as an object (wolf.piece) into a Robot."""
    add(r, colour, [v.co.copy() for v in o.data.vertices], [tuple(f.vertices) for f in o.data.polygons], part); bpy.data.objects.remove(o, do_unlink=True)


def metal(name, colour=None, rough=.32, shine=.35, coat=.7, glow=0):
    """Painted metal. colour None: from the points."""
    m = bpy.data.materials.new(name); m.use_nodes = True; nt = m.node_tree; b = nt.nodes["Principled BSDF"]; b.inputs["Roughness"].default_value = rough; b.inputs["Metallic"].default_value = shine; b.inputs["Coat Weight"].default_value = coat; b.inputs["Coat Roughness"].default_value = .12
    if colour is None: a = nt.nodes.new("ShaderNodeVertexColor"); a.layer_name = "Col"; nt.links.new(a.outputs["Color"], b.inputs["Base Color"])
    else: b.inputs["Base Color"].default_value = (*colour, 1)
    if glow:
        b.inputs["Emission Strength"].default_value = glow
        if colour is None: nt.links.new(a.outputs["Color"], b.inputs["Emission Color"])
        else: b.inputs["Emission Color"].default_value = (*colour, 1)
    return m
