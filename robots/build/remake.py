"""Turns a design made of separate shapes into a living machine (machine.py), keeping its parts and movement.

remake(design) runs the design, but catches its soft shapes (balls, limbs, boxes, thick plates) before they become
meshes. They are melted into one smooth body, which is cut into plates where the colour or the moving part changes
and along long bodies. Light, eyes, teeth and spikes go through as they were, only rounder."""
from math import cos, pi, radians, sin

import sys

import bpy
import numpy as np
from mathutils import Euler, Vector as V

from machine import add, hard, islands
from smooth import surface

FAR = 9.0


class Soft:
    """One soft shape: how far points are from it, and the box it lies in."""

    def __init__(self, colour, part, lo, hi, far, k, size):
        self.colour, self.part, self.lo, self.hi, self.far, self.k, self.size = colour, part, np.array(lo, float), np.array(hi, float), far, k, size

    def turn(self, T):
        """Moves the shape, for designs that turn what they drew."""
        R, at, old = np.array(T.to_3x3()), np.array(T.translation), self.far; box_ = np.array([[x, y, z] for x in (self.lo[0], self.hi[0]) for y in (self.lo[1], self.hi[1]) for z in (self.lo[2], self.hi[2])]) @ R.T + at; self.lo, self.hi = box_.min(0), box_.max(0); self.far = lambda P: old((P - at) @ R)


def ball(c, r, rot, half):
    c, r, R = np.array(c, float), np.maximum(np.array(r, float), .02), np.array(Euler([radians(a) for a in rot]).to_matrix())

    def far(P):
        q = (P - c) @ R; a = np.linalg.norm(q / r, axis=-1); b = np.linalg.norm(q / (r * r), axis=-1); d = a * (a - 1) / np.maximum(b, 1e-6)
        return np.maximum(d, -half * q[..., 2]) if half else d
    return c - r.max(), c + r.max(), far


def limb(pts, rs, flat_ends=False):
    """Through points, as thick as rs. flat_ends: cut off like a cylinder, with a round edge."""
    pts = [np.array(p, float) for p in pts]; top = max(rs)

    def far(P):
        out = None
        for a, b, ra, rb in zip(pts, pts[1:], rs, rs[1:]):
            d = b - a; n = max(d @ d, 1e-9); t = np.clip(((P - a) @ d) / n, 0, 1); e = np.linalg.norm(P - (a + t[..., None] * d), axis=-1) - (ra + (rb - ra) * t); out = e if out is None else np.minimum(out, e)
        if flat_ends:
            for a, d in ((pts[0], pts[0] - pts[1]), (pts[-1], pts[-1] - pts[-2])): out = hard(out, (P - a) @ (d / np.linalg.norm(d)), .08)
        return out
    return np.min(pts, 0) - top, np.max(pts, 0) + top, far


def box(c, s, rot, taper):
    c, h, R = np.array(c, float), np.array(s, float) / 2, np.array(Euler([radians(a) for a in rot]).to_matrix()); e = min(.22, h.min() * .55); big = np.linalg.norm(h) * max(1, taper)

    def far(P):
        q = (P - c) @ R; w = 1 + (taper - 1) * np.clip(q[..., 2] / h[2] * .5 + .5, 0, 1) if taper != 1 else 1
        d = np.abs(q) - (h * np.stack([np.broadcast_to(w, q.shape[:-1]), np.broadcast_to(w, q.shape[:-1]), np.ones(q.shape[:-1])], -1) - e); return np.linalg.norm(np.maximum(d, 0), axis=-1) + np.minimum(d.max(-1), 0) - e
    return c - big, c + big, far


def plate(pts, th):
    """A flat piece with corners, made thicker in the middle and round at its edge."""
    p = np.array([list(q) for q in pts], float); c = p.mean(0); n = np.cross(p[1] - p[0], p[2] - p[0]); n = n / max(np.linalg.norm(n), 1e-9); th = max(th, .12); sides = []
    for a, b in zip(p, np.roll(p, -1, 0)):
        o = np.cross(b - a, n); o = o / max(np.linalg.norm(o), 1e-9); sides.append((a, o if o @ (a - c) > 0 else -o))

    def far(P):
        d = np.abs((P - c) @ n) - th * .6
        for a, o in sides: d = hard(d, (P - a) @ o, .14)
        return d
    return p.min(0) - th, p.max(0) + th, far


class Catch:
    """Stands in for a Robot while a design draws itself."""

    def __init__(self, r, small=.1, parts=None):
        self.__dict__.update(r=r, soft=[], small=small, eyes=[], count=None)
        if parts:  # the part of every shape in the order in which they are drawn: for designs without names for their parts
            from parts import Robot
            count = Robot.__new__(Robot); count.__dict__.update(c=r.c, bm={}, tag=None, shapes=[]); level = [0]; self.__dict__["count"] = count

            def named(name, tool):
                def draw(*a, **k):
                    if level[0]: return tool(*a, **k)
                    level[0] = 1; keep = self.r.tag; at = len(count.shapes); getattr(count, name)(*a, **k)
                    if at < len(parts) and not str(keep or "").startswith("blink"): self.r.tag = parts[at]
                    try: return tool(*a, **k)
                    finally: self.r.tag, level[0] = keep, 0
                return draw
            for name in ("ball", "cyl", "tube", "box", "slab", "ring", "gem", "star", "eye", "_sweep"): self.__dict__[name] = named(name, getattr(self, name))

    def __getattr__(self, n): return getattr(self.r, n)

    def __setattr__(self, n, v):
        if n in ("ball", "cyl", "tube", "box", "slab", "ring", "gem", "star", "eye"): self.__dict__[n] = v  # a design may swap a tool for a lighter one: not in the Robot, or they would call each other forever
        else: setattr(self.r, n, v)

    def _free(self, m):
        """Light, and the pieces of an eye, stay as they are."""
        t = self.r.tag or ""; f = sys._getframe(2)
        for _ in range(3):  # the plate and brow of an eye stay sharp, and the light must find its plate
            if f and f.f_code.co_filename.endswith("eyes.py") and f.f_code.co_name in ("slit", "draw_eye", "visor", "ribbon", "<listcomp>"): return True
            f = f.f_back if f else None
        return m == "g" or str(m).startswith("*") or m == "w" or t.startswith("blink")

    def _keep(self, m, got, k, size): lo, hi, far = got; self.soft.append(Soft(self.r.c.get(m, m), self.r.tag, lo, hi, far, k, size))

    def ball(self, m, c, r, rot=(0, 0, 0), n=14, k=8, half=0):
        q = tuple(r) if isinstance(r, (tuple, list, V)) else (r, r, r)
        if self._free(m) or max(q) < self.small * 1.6: return self.r.ball(m, c, r, rot, max(10, n), max(7, k), half)
        self._keep(m, ball(c, q, rot, half), min(.3, .34 * sorted(q)[1] + .04), sorted(q)[1])

    def cyl(self, m, a, b, r, r2=None, n=14):
        r2 = r if r2 is None else r2
        if self._free(m) or r2 < 1e-3 or max(r, r2) < self.small: return self.r.cyl(m, a, b, r, r2, max(8, n))
        short = (V(b) - V(a)).length < max(r, r2) * 2.4 or r == r2 >= .9; self._keep(m, limb((a, b), (r, r2), short), .07 if short else min(.22, .4 * min(r, r2) + .03), max(r, r2))

    def tube(self, m, pts, r, n=8):
        rs = list(r) if isinstance(r, (list, tuple)) else [r] * len(pts)
        if self._free(m) or max(rs) < self.small or min(rs) < 1e-3: return self._flow(m, pts, rs, max(n, 8))
        fine = self._line(pts, rs); self._keep(m, limb(*fine), min(.25, .35 * max(rs) + .03), max(rs))

    def _line(self, pts, rs, part=3):
        """The same line, but flowing."""
        p = [V(q) for q in pts]
        if len(p) < 3: return p, rs
        q = [p[0] * 2 - p[1]] + p + [p[-1] * 2 - p[-2]]; out, ro = [], []
        for j in range(len(p) - 1):
            a, b, c, d = q[j:j + 4]
            for i in range(part): t = i / part; out.append(.5 * ((2 * b) + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t * t + (3 * b - a - 3 * c + d) * t ** 3)); ro.append(rs[j] + (rs[j + 1] - rs[j]) * t)
        return out + [p[-1]], ro + [rs[-1]]

    def _flow(self, m, pts, rs, n): pts, rs = self._line(pts, rs) if max(rs) > .05 else (pts, rs); self.r.tube(m, pts, rs, n)

    def box(self, m, c, s, rot=(0, 0, 0), bev=None, taper=1):
        if self._free(m) or sorted(s)[0] < self.small * .9 or sorted(s)[1] < self.small * 2.5: return self.r.box(m, c, s, rot, bev, taper)
        self._keep(m, box(c, s, rot, taper), min(.12, .2 * min(s) + .02), min(s) / 2)

    def slab(self, m, pts, th):
        if self._free(m) or (self.r.tag or "") == "eyes": return self.r.slab(m, pts, th)
        p = [V(q) for q in pts]; size = max((a - b).length for a in p for b in p)
        if size < self.small * 5 or th < .13: return self.r.slab(m, pts, th)
        self._keep(m, plate(p, th), .04, th)

    def ring(self, m, c, R, r, ax=(0, 0, 1), n=20, k=6, arc=360, u=None): self.r.ring(m, c, R, r, ax, max(n, 24 if R > .5 else 14), max(5, k if k < 7 else 6), arc, u)

    def star(self, *a, **k): self.r.star(*a, **k)

    def gem(self, *a, **k): self.r.gem(*a, **k)

    def key(self, *a, **k): type(self.r).key(self, *a, **k)  # with these tools, or its shapes would not be counted

    def eye_done(self, shapes, blinks): self.eyes.append((self.r.shapes[shapes:], range(blinks, len(getattr(self.r, "blinks", [])))))

    def eye(self, *a, **k): self.r.eye(*a, **k)


def window(shapes, lo, n, cell, room=.45):
    """The part of the grid round some shapes. Big grids are kept once; everything else only looks at its window."""
    a = np.clip(np.floor((np.min([s.lo for s in shapes], 0) - room - lo) / cell).astype(int), 0, n - 2); b = np.clip(np.ceil((np.max([s.hi for s in shapes], 0) + room - lo) / cell).astype(int) + 1, a + 2, n); return a, b


def melt(shapes, lo, n, cell, a=None, b=None):
    """The shapes melted together, in a window of the grid; far away it is just far."""
    a, b = (np.zeros(3, int), n) if a is None else (a, b); D = np.full(b - a, FAR, np.float32)
    for s in shapes:
        u, v = window([s], lo, n, cell); u, v = np.maximum(u, a), np.minimum(v, b)
        if (v <= u).any(): continue
        P = np.stack(np.meshgrid(*((lo[i] + np.arange(u[i], v[i]) * cell).astype(np.float32) for i in range(3)), indexing="ij"), -1); d = np.minimum(s.far(P), FAR).astype(np.float32); w = tuple(slice(u[i] - a[i], v[i] - a[i]) for i in range(3)); e = D[w]; h = np.clip(.5 + .5 * (e - d) / s.k, 0, 1).astype(np.float32); D[w] = e * (1 - h) + d * h - s.k * h * (1 - h)
    return D


def sample(D, lo, cell, Q):
    """The value of a grid at points."""
    q = (Q - lo) / cell; i = np.clip(np.floor(q).astype(int), 0, np.array(D.shape) - 2); f = np.clip(q - i, 0, 1); out = 0
    for dx in (0, 1):
        for dy in (0, 1):
            for dz in (0, 1): out = out + D[i[:, 0] + dx, i[:, 1] + dy, i[:, 2] + dz] * (f[:, 0] if dx else 1 - f[:, 0]) * (f[:, 1] if dy else 1 - f[:, 1]) * (f[:, 2] if dz else 1 - f[:, 2])
    return out


def lift(r, eyes, D, lo, cell):
    """Melted shapes are a bit thicker than the old ones: eyes that would drown come forward, with their light."""
    for shapes, blinks in eyes:
        if not blinks: continue
        d = sum((r.blinks[b][3].normalized() for b in blinks), V()).normalized(); Q = np.array([v.co for s in shapes if str(s.tag).startswith("blink") for v in s.verts]); step = np.array(d) * .02
        for i in range(60):
            q = sample(D, lo, cell, np.clip(Q + step * i, lo, lo + (np.array(D.shape) - 1.001) * cell))
            if q.mean() > .1 and q.min() > .02: break
        for s in shapes:
            for v in s.verts: v.co += d * .02 * i
        for b in blinks: name, at, *rest = r.blinks[b]; r.blinks[b] = (name, at + d * .02 * i, *rest)


def parts_of(design, movement, c):
    """Which part every shape of a design belongs to, in the order in which they are drawn."""
    from parts import Robot
    r = Robot.__new__(Robot); r.__dict__.update(c=dict(c), bm={}, tag=None, shapes=[]); design(r); n = len(r.shapes); m = movement(r); m.assign(r.shapes); out = [s.part for s in r.shapes[:n]]  # a movement may draw bolts of its own, later
    for b in r.bm.values(): b.free()
    return out


def by_name(movement):
    """The same movement for a remade robot: every part is made of the shapes with its name."""
    def make(r):
        own = lambda n, pick: lambda p: p.tag == n or (p.tag is None and pick(p))  # without a name: drawn by the movement itself
        m = movement(r); m.parts = {n: (own(n, pick) if pick and not n.startswith("blink") else pick, *rest) for n, (pick, *rest) in m.parts.items()}; return m
    return make


def remake(design, triangles=15000, cell=None, gap=.06, seam="g", bands=.85, small=.1, movement=None):
    """design: the old way to draw it. seam: the light in the main gaps (None: dark). bands: how long the plates of a long body are."""
    def make(r):
        c = Catch(r, small, parts_of(design, movement, r.c) if movement else None); design(c); soft = c.soft; r.living = True
        if c.count: assert len(c.count.shapes) == len(parts_of(design, movement, r.c)), "shapes and parts do not match"
        if not soft: return
        lo, hi = np.min([s.lo for s in soft], 0) - .35, np.max([s.hi for s in soft], 0) + .35; step = cell or max(.045, (np.prod(hi - lo) / 4e6) ** (1 / 3)); n = np.ceil((hi - lo) / step).astype(int) + 1
        dark = r.c["d"]; parts = list(dict.fromkeys(s.part for s in soft)); D = melt(soft, lo, n, step); lift(r, c.eyes, D, lo, step); group = {}
        for s in soft: group.setdefault((s.part, s.colour), []).append(s)
        cut = lambda a, b: tuple(slice(a[i], b[i]) for i in range(3)); near, first, second = {}, np.full(n, FAR, np.float32), np.full(n, FAR, np.float32)
        for g, q in group.items():
            a, b = window(q, lo, n, step); d = melt(q, lo, n, step, a, b); w = cut(a, b); near[g] = (a, b, d); f, e = first[w], second[w]; second[w] = np.where(d < f, f, np.minimum(e, d)); first[w] = np.minimum(f, d)
        area, jobs, edge = {}, [], np.full(n, FAR, np.float32)
        for (part, colour), (a, b, d) in near.items():
            w = cut(a, b); mine = d <= first[w] + 1e-4; skin = np.abs(D[w]) < step; area[part, colour] = np.count_nonzero(skin & mine)
            if area[part, colour] < 12: continue
            M = (d - np.where(mine, second[w], first[w])) * .5; slope = np.sqrt(sum(g * g for g in np.gradient(np.clip(M, -.6, .6), step))); M = M / np.clip(slope, .12, 1) + gap * .5; flat = colour == dark  # the place where this colour is the nearest; divided by its slope, so that every gap is as wide
            if not flat and bands and part in (None, "body"):
                ys = np.nonzero((skin & (M < 0)).any((0, 2)))[0]; long = (ys[-1] - ys[0]) * step if len(ys) else 0
                if long > bands * 2.2: y = (np.arange(a[1], b[1]) * step)[None, :, None]; z = (np.arange(a[2], b[2]) * step)[None, None, :]; m = max(2, round(long / bands)); t = long / m; q = ((y - .28 * z - (a[1] + ys[0]) * step) / t).astype(np.float32); M = np.maximum(M, gap * .5 - np.abs(q - np.round(q)) * t)
            M = M.astype(np.float32); jobs.append((part, colour, a, b, M, flat))
            if not flat: edge[w] = np.minimum(edge[w], M)
        total = max(1, sum(area.values())); hid = lambda limit: (lambda q: sample(D, lo, step, q) < limit)
        for part, colour, a, b, M, flat in jobs:
            e = D[cut(a, b)]; F = hard(hard(e - (.0 if flat else .055), M - (gap if flat else 0), .05), -(e + .13), .03).astype(np.float32)
            if (F < 0).any(): put(r, surface(F, lo + a * step, step, max(60, triangles * .72 * area[part, colour] / total), "plate", 3, hid(-.085)), colour, part)
        for part in parts:  # the dark inside, round at the joints
            mine = [s for s in soft if s.part == part]; a, b = window(mine, lo, n, step); own = melt(mine, lo, n, step, a, b); on = np.count_nonzero(np.abs(own) < step); rest = melt([s for s in soft if s.part != part], lo, n, step, a, b); at = lo + a * step
            put(r, surface(own + .02, at, step, max(80, triangles * .2 * on / total), "inside", 2, lambda q: (sample(edge, lo, step, q) < -.2) & (sample(rest, at, step, q) > .25)), dark, part)
        main = [s for s in soft if s.colour in (r.c["p"], r.c["s"]) and s.part in (None, "body")] if seam else []
        if main:
            a, b = window(main, lo, n, step); w = cut(a, b); own = melt(main, lo, n, step, a, b); rest = melt([s for s in soft if s not in main], lo, n, step, a, b); F = hard(hard(hard(D[w] - .03, np.abs(edge[w] - gap * .35) - gap * .5, .015), own - rest, .02), -(D[w] + .1), .02).astype(np.float32)
            if (F < 0).any(): put(r, surface(F, lo + a * step, step, triangles * .14, "seam", 2, hid(-.07)), seam, main[0].part)
    make.raw = design  # for check_motion.py: joints are the same, and plates are open behind
    return make


def put(r, o, colour, part):
    if len(o.data.polygons): add(r, colour, [v.co.copy() for v in o.data.vertices], [tuple(f.vertices) for f in o.data.polygons], part)
    bpy.data.objects.remove(o, do_unlink=True)
