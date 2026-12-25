"""Blight Hydra: a wide, low swamp beast with five horned heads, torn hide and glowing acid sacs."""
import math
import random

from mathutils import Matrix, Vector as V

import geo
import rig
import shade
from frost_guardian import lerp, sheet

HEIGHT = 80


def specs():
    hide = dict(a=0x2d1e3e, b=0x100a18, grain=0.4, crack=0.85, crack_col=0x07030c, crack_size=0.26, rim=0.12, edge=0.85,
                edge_col=0x7a5e9c, strata=0.25, speckle=0.35, speckle_col=0x6f8f2e, ao=0.9, top=0.3,
                low_col=0x18240e, low_z=13, low_mix=0.75)
    sac = dict(a=0xc4ff48, b=0x56d412, grain=0.35, ao=0.0, top=0.0, crack=0.7, detail=0.8, crack_col=0x2f8a08,
               edge_col=0xe6ff90, crack_size=0.3, glow=1.5)
    return {
        "hide": hide,
        "scute": dict(hide, a=0x211830, b=0x0c0812, edge=0.5, edge_col=0x84709e, speckle=0.15, crack=0.5),
        "bone": dict(a=0xb5ac82, b=0x6b6248, grain=0.35, crack=0.9, crack_col=0x171008, crack_size=0.5, rim=0.0, edge=0.8,
                     edge_col=0xf4eec6, speckle=0.4, speckle_col=0x56602a, strata=0.2, ao=0.9, top=0.25, detail=0.8),
        "horn": dict(a=0x5a4c50, b=0x1c1420, grain=0.3, crack=0.5, crack_col=0x0a060c, edge=0.9, edge_col=0xe8dfae,
                     strata=0.5, ao=0.7, top=0.3, detail=0.8),
        "tooth": dict(a=0xe9e8b4, b=0xa3a564, grain=0.25, edge=0.5, edge_col=0xffffff, ao=0.6, top=0.2),
        "flesh": dict(a=0x6b2458, b=0x2e0c2a, grain=0.5, crack=0.8, crack_col=0x14030f, rim=0.1, edge=0.5, edge_col=0xb85a9c,
                      ao=0.8, top=0.2),
        "lip": dict(a=0x3d1a3c, b=0x170a1a, grain=0.4, edge=0.35, edge_col=0x9a5a94, ao=0.7, top=0.1),
        "rag": dict(hide, a=0x33213f, b=0x150d1c, strata=0.5, edge_col=0x7f6a94),
        "sac": sac,
        "eye": dict(a=0xfbff9a, b=0xe4ff3a, grain=0.0, ao=0.0, top=0.0, glow=3.0),
        "dark": dict(a=0x12060f, b=0x050206, grain=0.3, ao=0.5, top=0.0),
    }


class Tube:
    """A bent limb: a cubic curve with a radius, and a frame that turns with it. Angle 0 is the side
    that faces the front (the throat), 90 its left, 180 the back."""

    def __init__(self, p, radii, front=(0, -1, 0), steps=60):
        p = [V(q) for q in p]
        self.radii = radii
        self.rows = []
        last, f = None, V(front)
        for i in range(steps + 1):
            t = i / steps
            c = (p[0] * (1 - t) ** 3 + p[1] * 3 * t * (1 - t) ** 2 + p[2] * 3 * t * t * (1 - t) + p[3] * t ** 3)
            d = ((p[1] - p[0]) * (1 - t) ** 2 + (p[2] - p[1]) * 2 * t * (1 - t) + (p[3] - p[2]) * t * t).normalized()
            if last is not None:
                f = last.rotation_difference(d) @ f
            f = (f - d * f.dot(d)).normalized()
            last = d
            self.rows.append((c, d, f, f.cross(d)))
        if self.rows[0][3].x < 0:
            self.rows = [(c, d, f, -s) for c, d, f, s in self.rows]

    def frame(self, t):
        return self.rows[max(0, min(len(self.rows) - 1, round(t * (len(self.rows) - 1))))]

    def radius(self, t):
        x = max(0.0, min(1.0, t)) * (len(self.radii) - 1)
        i = min(len(self.radii) - 2, int(x))
        return lerp(self.radii[i], self.radii[i + 1], x - i)

    def out(self, t, deg):
        _, _, f, s = self.frame(t)
        a = math.radians(deg)
        return f * math.cos(a) + s * math.sin(a)

    def at(self, t, deg, k=1.0):
        return self.frame(t)[0] + self.out(t, deg) * self.radius(t) * k

    def skin(self, piece, t0, t1, count, kind, n=10, seed=0, rough=0.09):
        """The hide from t0 to t1 with rounded ends, so that a joint inside it can bend."""
        rng = random.Random(seed)
        rings = []

        def ring(t, k, push=0.0):
            c, d, f, s = self.frame(t)
            return [c + d * push + (f * math.cos(2 * math.pi * i / n) + s * math.sin(2 * math.pi * i / n))
                    * self.radius(t) * k * (1 + rng.uniform(-rough, rough)) for i in range(n)]

        rings.append(ring(t0, 0.55, -self.radius(t0) * 0.75))
        for j in range(count + 1):
            # folds: every other ring is drawn in
            rings.append(ring(lerp(t0, t1, j / count), 1.05 if j % 2 else 0.93))
        rings.append(ring(t1, 0.55, self.radius(t1) * 0.75))
        return geo.loft(piece, rings, kind)


def thorn(piece, base, d, length, radius, lean=(0, 0, 0), kind="horn", n=4, seed=0):
    base, d = V(base), V(d).normalized()
    tip = base + d * length + V(lean) * length
    return geo.spike(piece, base - d * radius * 0.6, base + d * length * 0.55, tip, radius, kind, n=n, seg=2 if length > 4 else 1, seed=seed)


def blister(ch, glow, hide, pos, out, r, seed=0, flaps=4, flat=0.8):
    """A sac of acid swelling out of the hide, which is torn open around it."""
    rng = random.Random(seed)
    pos, out = V(pos), V(out).normalized()
    v, f = geo.icosphere((0, 0, 0), r, 2 if r > 2.1 else 1)
    _, a, b = geo.frame(out)
    turn = rng.uniform(0, math.pi)
    a, b = a * math.cos(turn) + b * math.sin(turn), b * math.cos(turn) - a * math.sin(turn)
    long = rng.uniform(0.1, 0.5)
    geo_v = []
    for p in v:
        h = p.dot(out)
        q = p - out * h * (1 - flat)
        # longer than broad, sagging and lumpy: a sac, not a ball
        q = q + a * q.dot(a) * long + b * q.dot(b) * (0.12 - long * 0.5) - V((0, 0, 1)) * max(0.0, h) * 0.18
        geo_v.append(pos + q * rng.uniform(0.84, 1.12))
    glow.add(geo_v, f, "sac")
    for i in range(flaps):
        t = 2 * math.pi * (i + rng.uniform(-0.25, 0.25)) / flaps
        e = a * math.cos(t) + b * math.sin(t)
        g = b * math.cos(t) - a * math.sin(t)
        w = r * rng.uniform(0.45, 0.65)
        lip = pos + e * r * rng.uniform(0.72, 0.9) + out * r * rng.uniform(0.45, 0.7)
        geo.hull(hide, [pos + e * r * 1.55 + g * w - out * r * 0.45, pos + e * r * 1.55 - g * w - out * r * 0.45,
                        pos + e * r * 0.9 - out * r * 0.35, pos + e * r * 1.25 + out * r * 0.3, lip], "lip")


def make_head(ch, name, jaw_name, glow_name, eyes_name, origin, yaw, pitch, s, style, gape):
    """Crocodile-long skull. Without a jaw joint of its own the jaw is part of the head."""
    big = s > 1.5
    bare = "bone" if style in ("king", "ram") else "scute"  # the hide is gone from these two
    m = Matrix.Translation(V(origin)) @ Matrix.Rotation(math.radians(yaw), 4, "Z") @ Matrix.Rotation(math.radians(pitch), 4, "X")
    rng = random.Random(len(name) + int(s * 100))

    def P(x, y, z):
        return m @ (V((x, y, z)) * s)

    hinge = V((0, 0.4, -1.1))
    turn = Matrix.Rotation(math.radians(gape), 4, "X")

    def J(x, y, z):
        q = turn @ (V((x, y, z)) - hinge) + hinge
        return P(*q)

    head = ch.pieces[name]
    if jaw_name:
        jaw = ch.part(jaw_name, P(*hinge), name)
    else:
        jaw = head
    glow, eyes = ch.pieces[glow_name], ch.pieces[eyes_name]

    def H(piece, pts, kind, side=1, f=P):
        geo.hull(piece, [f(x * side, y, z) for x, y, z in pts], kind)

    def section(y, w, top, low, f=P):
        return [f(x * w, y, lerp(low, top, h)) for x, h in ((0, 1.0), (0.55, 0.9), (1.0, 0.5), (0.8, 0.05), (0, 0),
                                                           (-0.8, 0.05), (-1.0, 0.5), (-0.55, 0.9))]

    # upper skull: broad behind the eyes, pinched, then a blunt snout with a hooked beak
    geo.loft(head, [section(3.4, 1.5, 1.0, -1.4), section(1.6, 2.6, 2.1, -1.8), section(-0.8, 2.8, 2.3, -1.2),
                    section(-3.2, 2.0, 1.6, -0.9), section(-5.6, 1.45, 0.95, -0.8), section(-7.6, 1.6, 1.1, -0.9),
                    section(-9.0, 1.0, 0.5, -1.3)], "hide")
    H(head, [(0.5, -8.4, 0.6), (-0.5, -8.4, 0.6), (0, -9.4, 0.1), (0, -9.7, -1.9), (0.5, -8.7, -0.9), (-0.5, -8.7, -0.9)], "horn")
    H(head, [(x, y, z) for x in (-1.5, 1.5) for y, z in ((-1.0, -1.1), (-7.4, -0.85), (-7.4, -1.15), (-1.0, -1.6))], "dark")
    for side in (1, -1):
        # brow blade, eye slit under it, cheek
        H(head, [(0.5, -4.8, 1.0), (0.4, -4.4, 1.7), (1.9, -3.4, 1.35), (1.6, -2.8, 2.3), (3.4, -0.6, 1.9), (3.0, 0.0, 2.9),
                 (4.3, 2.4, 3.6), (0.7, -1.2, 2.4), (2.4, -0.6, 1.2)], bare, side)
        H(eyes, [(1.35, -3.9, 0.75), (2.0, -3.2, 1.25), (2.95, -1.2, 1.7), (2.7, -2.0, 0.75), (1.0, -3.4, 0.7), (1.4, -1.6, 1.3)],
          "eye", side)
        H(head, [(2.2, -2.6, 0.5), (3.1, -0.8, 0.6), (3.2, 1.6, 0.2), (2.6, 1.4, -2.2), (2.9, -0.4, -1.7), (2.0, -2.4, -0.9),
                 (1.8, 0.4, -0.5)], bare, side)
        if big:  # nostril ridge
            H(head, [(0.5, -8.2, 0.9), (1.4, -7.8, 0.8), (1.0, -6.6, 1.5), (0.4, -5.8, 1.1), (1.5, -6.8, 0.6)], "scute", side)
        # teeth: long and uneven, some missing
        for i, (y, x, ln, r) in enumerate(((-8.5, 0.75, 1.5, 0.28), (-7.7, 1.35, 2.7, 0.42), (-6.6, 1.4, 1.3, 0.28), (-5.5, 1.35, 1.9, 0.33),
                                           (-4.4, 1.55, 1.2, 0.27), (-3.2, 1.8, 1.7, 0.32))):
            if not big and i in (2, 4):
                continue
            ln *= rng.uniform(0.8, 1.15)
            geo.spike(head, P(side * x, y, -0.7), P(side * x * 1.08, y - 0.1, -0.9 - ln * 0.5),
                      P(side * x * 0.98, y + 0.25, -0.9 - ln), r * s, "tooth", n=4, seg=2 if big else 1, seed=i)

    # jaw
    def low(y, w, top, depth):
        return section(y, w, top, top - depth, J)
    geo.loft(jaw, [low(1.4, 2.0, -0.9, 1.2), low(-0.8, 2.3, -1.1, 1.7), low(-3.6, 1.6, -1.2, 1.3), low(-6.4, 1.25, -1.2, 1.1),
                   low(-8.4, 0.9, -1.0, 1.2)], "hide")
    H(jaw, [(x, y, z) for x in (-1.0, 1.0) for y, z in ((-1.0, -0.95), (-7.6, -1.0), (-7.6, -1.4), (-1.0, -1.6))], "flesh", 1, J)
    for side in (1, -1):
        for i, (y, x, ln, r) in enumerate(((-8.3, 0.55, 2.2, 0.36), (-7.2, 1.0, 1.2, 0.27), (-5.9, 1.1, 1.6, 0.3), (-4.6, 1.3, 1.0, 0.25),
                                           (-3.3, 1.5, 1.3, 0.27))):
            if not big and i in (1, 3):
                continue
            ln *= rng.uniform(0.8, 1.15)
            geo.spike(jaw, J(side * x, y, -1.4), J(side * x * 1.12, y - 0.1, -1.1 + ln * 0.5), J(side * x * 1.02, y + 0.2, -1.1 + ln),
                      r * s, "tooth", n=4, seg=2 if big else 1, seed=i)
        for i, (y, ln) in enumerate(((-7.0, 1.7), (-3.4, 2.6))):
            geo.spike(jaw, J(side * 0.7, y, -2.0), J(side * 1.1, y + 0.3, -2.2 - ln * 0.5), J(side * 1.2, y + 1.4, -2.2 - ln), 0.4 * s,
                      "horn", n=4, seg=2 if big else 1, seed=i)
        # sinews across the corner of the mouth
        if not jaw_name:
            for y, w in ((-1.6, 0.3), (-2.6, 0.18)):
                a, b = P(side * 2.0, y, -0.9), J(side * 1.8, y, -1.5)
                geo.tube(head, [a, a.lerp(b, 0.5) - (P(side, 0, 0) - P(0, 0, 0)) * 0.3, b], [w * s, w * s * 0.5, w * s], 4, "flesh", tip=False)
    # acid in the throat and dripping from the jaw
    H(glow, [(-1.2, -0.6, -1.3), (1.2, -0.6, -1.3), (-1.1, -0.9, -2.6), (1.1, -0.9, -2.6), (0, -1.9, -1.9), (0, 0.6, -2.0)], "sac")
    for i, (x, y, ln) in enumerate(((0.75, -7.9, 2.3), (-0.9, -6.2, 1.5))):
        a = J(x, y, -1.9)
        geo.spike(glow, a, a - V((0, 0, ln * 0.5 * s)), a - V((0, 0, ln * s)), 0.24 * s, "sac", n=3, seg=1, seed=i)

    # horns by character
    def horn(pts, radii, side, k=1.0, seed=0):
        geo.tube(head, [P(side * x * k, y * k, z * k) for x, y, z in pts], [r * s for r in radii], 6 if big else 5, "horn", tip=True, jitter=0.08, seed=seed)

    for side in (1, -1):
        if style == "king":
            horn([(1.7, 0.6, 1.6), (3.6, 2.4, 4.0), (5.0, 2.8, 6.6), (4.6, 1.2, 9.4)], [1.05, 0.9, 0.6, 0], side, seed=side)
            horn([(2.3, 1.4, 0.8), (5.0, 3.4, 1.8), (6.9, 3.2, 3.8), (7.2, 1.6, 5.8)], [0.8, 0.66, 0.42, 0], side, seed=3 + side)
            horn([(0.9, -1.6, 1.9), (1.4, -1.4, 3.6), (1.3, -2.2, 5.0)], [0.5, 0.36, 0], side, seed=5)
        elif style == "bull":
            horn([(2.0, 0.6, 1.4), (4.8, 1.4, 2.2), (6.4, -0.6, 3.0), (6.0, -3.8, 4.4)], [0.95, 0.85, 0.6, 0], side, seed=side)
        elif style == "ram":
            horn([(1.7, 0.6, 1.6), (3.4, 2.8, 3.6), (4.6, 5.4, 4.2), (5.2, 7.6, 3.4)], [0.9, 0.75, 0.5, 0], side, 1.0 if side > 0 else 0.8, seed=side)
        else:
            horn([(1.8, 0.8, 1.6), (3.0, 2.2, 3.8), (3.0, 3.4, 6.2)], [0.7, 0.5, 0], side, seed=side)
            horn([(2.4, 1.0, 0.0), (4.6, 2.4, 0.4), (6.0, 3.8, 1.6)], [0.6, 0.42, 0], side, seed=2 + side)
    if style in ("ram", "thorn"):
        horn([(0, -6.8, 1.0), (0, -7.4, 2.6), (0, -6.4, 4.6)], [0.6, 0.42, 0], 1, seed=9)
    for i, (y, z, ln) in enumerate(((-0.6, 2.1, 1.7), (1.0, 2.0, 2.4), (2.6, 1.4, 2.6))):
        thorn(head, P(0, y, z), P(0, 0.75, 1) - P(0, 0, 0), ln * s, 0.42 * s, seed=i)


def make_neck(ch, low, top, path, radii, split, head, sacs, seed, parent="Torso", s=1.0):
    """The lower part on `low`, the rest on `top`, which has its joint at `split`."""
    tube = Tube(path, radii)
    a = ch.part(low, path[0], parent)
    ga = ch.glow(low + "_Sacs", low)
    b = ch.part(top, tube.frame(split)[0], low)
    gb = ch.glow(top + "_Sacs", top)
    sides = 10 if s > 1.2 else 8
    tube.skin(a, 0.0, split, 5, "hide", sides, seed)
    tube.skin(b, split, 0.98, 5, "hide", sides, seed + 1)
    rng = random.Random(seed)
    # thorned plates down the back
    count = 9 if s > 1.2 else 7
    for i in range(count):
        t = 0.15 + 0.79 * i / (count - 1)
        piece = a if t < split - 0.03 else b
        r = tube.radius(t)
        _, d, _, _ = tube.frame(t)
        up = tube.out(t, 180)
        c = tube.at(t, 180, 0.8)
        side = tube.out(t, 90)
        geo.hull(piece, [c - d * r * 0.8 + side * r * 0.75, c - d * r * 0.8 - side * r * 0.75, c + d * r * 0.7 + side * r * 0.5,
                         c + d * r * 0.7 - side * r * 0.5, c + up * r * 0.5, c + up * r * 0.45 - d * r * 0.7,
                         c - up * r * 0.4], "scute")
        thorn(piece, c + up * r * 0.35, up - d * 0.5, r * rng.uniform(1.0, 1.7), r * 0.26, seed=i)
        if i % 2:
            for q in (125, -125):
                thorn(piece, tube.at(t, q, 0.9), tube.out(t, q) - d * 0.4, r * rng.uniform(0.5, 0.9), r * 0.2, n=4, seed=i)
    for i, (t, deg, r) in enumerate(sacs):
        lower = t < split
        blister(ch, ga if lower else gb, a if lower else b, tube.at(t, deg, 0.95), tube.out(t, deg), r * s, seed=seed * 7 + i)
    # the acid shows through cracks that run from sac to sac
    for piece, glow, mine in ((a, ga, [q for q in sacs if q[0] < split]), (b, gb, [q for q in sacs if q[0] >= split])):
        hide = geo.Piece()
        hide.verts, hide.faces = piece.verts, [f for f, k in zip(piece.faces, piece.kinds) if k == "hide"]
        near = [q for q in mine if abs(q[1]) < 60]
        if len(near) > 1:
            geo.vein(glow, hide.bvh(), [tube.at(t, deg) for t, deg, _ in near], 0.34 * s, "sac", step=2.6 * s, wander=0.5 * s, seed=seed)
    # torn strips of hide hanging from the throat
    for i, t in enumerate((0.3, 0.62, 0.82)):
        deg = rng.uniform(-50, 50)
        c = tube.at(t, deg, 0.9)
        o = tube.out(t, deg)
        ln = s * rng.uniform(3.5, 6)
        sheet(a if t < split else b, [c, c + o * 0.8 - V((0, 0, ln * 0.4)), c + o * 0.6 - V((0, 0, ln))], [1.7 * s, 1.3 * s], 0.25, o, "rag",
              seed=seed + i)
    return tube


def make_body(ch):
    rng = random.Random(21)
    torso = ch.part("Torso", (0, 9, 15))
    geo.rock(torso, [((0, -4, 14.5), 10.0, (0, 8, 14.0), 10.5), ((-9, -3, 14.5), 7.5, (9, -3, 14.5), 7.5),
                     ((-8, 9, 13.5), 7.0, (8, 9, 13.5), 7.0), ((0, 1, 20), 7.5), ((0, 14, 12.5), 7.5, (0, 19, 11), 5.5),
                     # roots of the necks
                     ((0, -3, 20), 6.6, (0, -1, 26), 5.4), ((7, -5, 18), 5.6, (9.5, -4, 23.5), 4.4),
                     ((-7, -5, 18), 5.6, (-9.8, -4.5, 23), 4.2), ((12, -3, 15), 5.2, (17.5, -2, 18), 3.8),
                     ((-12, -3, 15), 5.2, (-17.5, -3, 17.6), 4.0)],
             "hide", 1500, voxel=0.75, cell=4.2, flatten=0.6, groove=0.25, rough=0.25, seed=31, layer=1.3)
    bvh = torso.bvh()
    # plates and thorns over the back
    for side in (1, -1):
        for i, (x, y, z, w) in enumerate(((8, 6, 30, 7), (13, 1, 26, 6), (12, 12, 26, 6), (5, 14, 28, 6))):
            geo.plate(torso, bvh, (side * x, y, z), (side * x * 0.5, y * 0.8, 13), w, w, 1.3, "scute", seed=40 + i + side, up=(0, -1, 0))
            c, n = geo.surface(bvh, (side * x, y, z), (side * x * 0.5, y * 0.8, 13))
            thorn(torso, c, n + V((side * 0.3, 0.7, 0.3)), rng.uniform(4.5, 7.5), 1.1, seed=i)
    for i, y in enumerate((5, 9.5, 14, 18)):
        c, n = geo.surface(bvh, (0, y, 40), (0, y, 12))
        thorn(torso, c, (0, 0.7, 1), (9, 8, 6.5, 5)[i], 1.5, seed=50 + i)
    # the swollen belly under the necks, burst open, ribs hooked over it
    core = ch.glow("Core", "Torso")
    front = bvh.ray_cast(V((0, -60, 12.5)), V((0, 1, 0)))[0].y
    for i, (x, z, r) in enumerate(((-0.8, 11.6, 3.6), (-5.2, 9.6, 2.1), (4.0, 9.0, 2.6), (3.4, 14.4, 2.2), (-3.4, 15.4, 1.7), (0.4, 17.4, 1.3), (6.6, 12.0, 1.4))):
        geo_v, geo_f = geo.icosphere((x, front + 0.1 + abs(x) * 0.22, z), r, 2 if r > 2.4 else 1, (1, 0.7, 0.95))
        core.add([p + V((rng.uniform(-1, 1), rng.uniform(-1, 1), rng.uniform(-1, 1))) * r * 0.05 for p in geo_v], geo_f, "sac")
    geo.hull(torso, [(math.cos(a) * 8.2 * k, front + y, 12.0 + math.sin(a) * 7.0 * k) for a in [2 * math.pi * i / 9 for i in range(9)]
                     for y, k in ((0.7, 0.9), (4.0, 1.0))], "flesh")
    for side in (1, -1):
        for i, z in enumerate((16.6, 13.2, 9.8, 6.8)):
            b, _ = geo.surface(bvh, (side * 9.5, -30, z + 0.6), (side * 7.0, 0, z))
            geo.spike(torso, b + V((0, 1.0, 0)), (side * 6.6, front - 3.6, z + 0.6), (side * (1.4 + 0.5 * i), front - 3.0, z - 1.4), 1.05,
                      "horn", n=5, seg=3, seed=i)
        for i, z in enumerate((17.5, 12.0, 7.5)):
            b, _ = geo.surface(bvh, (side * 8.4, -30, z), (side * 6, 0, z))
            geo.hull(torso, [b + V((side * x, y, q)) for x, y, q in ((1.6, 1.2, 2.0), (1.6, 1.2, -2.0), (0, -0.9, 1.4), (0, -0.9, -1.6),
                                                                   (-2.4, -1.9, 0.4), (0.4, 1.8, 0))], "flesh")
    # a collar of thorns and torn hide between the necks
    for i, (x, y, z, ln) in enumerate(((4.6, -13, 26, 4.6), (-4.8, -13, 25, 5.2), (13.5, -12, 22, 4.2), (-13.5, -12, 21, 4.6),
                                       (0.4, -16, 22, 3.6), (8.6, -15, 20, 3.4), (-9.0, -15, 19, 3.2))):
        c, n = geo.surface(bvh, (x * 1.3, y * 1.6, z * 1.1), (x * 0.6, 0, 13))
        thorn(torso, c, n + V((0, -0.2, 0.5)), ln, 0.8, seed=80 + i)
        if i < 5:
            _, e, g = geo.frame(n)
            geo.hull(torso, [c + e * 2.4, c - e * 2.0 + g, c + g * 1.6, c - g * 2.2, c + n * 0.7 + e * 0.8, c + n * 0.6 - g * 0.8, c - n], "flesh")
    sacs = ch.glow("Torso_Sacs", "Torso")
    for i, (x, y, z, r) in enumerate(((15, -7, 21, 1.8), (-16, -6, 14, 2.1), (17, 6, 18, 2.2), (-15, 8, 21, 2.4),
                                      (-18, 3, 18, 1.5), (7, 17, 19, 2.0), (-8, 18, 15, 1.8))):
        c, n = geo.surface(bvh, (x * 2, y * 1.4, z * 1.1), (x * 0.4, y * 0.6, 13))
        blister(ch, sacs, torso, c - n * r * 0.2, n, r, seed=60 + i)
    # rags of hide along the flanks, almost to the mud
    for side in (1, -1):
        for i in range(7):
            y = -8 + i * 3.7
            c, n = geo.surface(bvh, (side * 30, y, 13), (side * 4, y * 0.7, 13))
            c -= n * 0.5
            ln = (6, 9.5, 7, 10, 8, 9.5, 6)[i]
            o = V((side, 0, 0))
            sheet(torso, [c + V((0, 0, 1.5)), c + o * 1.8 - V((0, 0, ln * 0.45)), c + o * 1.6 - V((0, rng.uniform(-1, 1), ln))], [3.6, 3.0],
                  0.4, o, "rag", seed=70 + i)


def make_limb(ch, up, low, joint, knee, foot, side, r, toes, seed):
    """A crooked reptile leg, knee high and wide; `low` is the part below the knee, or None."""
    joint, knee, foot = V(joint), V(knee), V(foot)
    a = ch.part(up, joint, "Torso")
    b = ch.part(low, knee, up) if low else a
    thigh = Tube((joint, joint.lerp(knee, 0.35) + V((0, 0, 2)), joint.lerp(knee, 0.7) + V((0, 0, 2.4)), knee), (r * 1.25, r * 1.2, r * 0.95, r * 0.8))
    shin = Tube((knee, knee.lerp(foot, 0.3) + V((side * 1.6, 0, 0)), knee.lerp(foot, 0.7) + V((side * 0.6, 0.6, 0)), foot + V((0, 0, 1.6))),
                (r * 0.85, r * 0.9, r * 0.65, r * 0.7))
    thigh.skin(a, 0, 1, 5, "hide", seed=seed)
    shin.skin(b, 0, 1, 5, "hide", seed=seed + 1)
    geo.hull(b, [knee + V((side * x, y, z)) * r for x, y, z in ((0.9, -0.7, 0.4), (0.9, 0.7, 0.4), (1.1, 0, -0.9), (0.2, -0.9, 0.7),
                                                               (0.2, 0.9, 0.7), (0.5, 0, 1.15), (-0.3, 0, 0.6), (0.3, 0, -0.4))], "scute")
    thorn(b, knee + V((side * 0.7, 0.2, 0.6)) * r, (side * 0.8, 0.5, 0.9), r * 1.9, r * 0.36, seed=seed)
    thorn(b, shin.at(0.45, 180, 0.9) + V((side * 0.3, 0, 0)), (side * 0.6, 0.9, 0.3), r * 1.2, r * 0.27, seed=seed + 1)
    for t, deg, w in ((0.35, 150, 1.0), (0.62, 165, 0.85)):
        for tube, piece in ((thigh, a), (shin, b)):
            c, o, d, q = tube.at(t, deg, 0.85), tube.out(t, deg), tube.frame(t)[1], tube.out(t, deg + 90)
            geo.hull(piece, [c - d * r * w * 0.8, c + d * r * w * 0.9, c + q * r * w * 0.75, c - q * r * w * 0.75, c + o * r * 0.42 + d * r * 0.35,
                             c + o * r * 0.35 - d * r * 0.4, c - o * r * 0.2], "scute")
            if w == 1.0:
                thorn(piece, c + o * r * 0.25, o + d * 0.5, r * 1.1, r * 0.24, seed=seed)
    # hide torn from the shin, and rags of it on the thigh
    c, o, d, q = shin.at(0.35, 0, 0.8), shin.out(0.35, 0), shin.frame(0.35)[1], shin.out(0.35, 90)
    geo.hull(b, [c - d * r * 0.9, c + d * r * 1.6, c + q * r * 0.3 - d * r * 0.4, c - q * r * 0.45 + d * r * 0.2, c + o * r * 0.3 + d * r * 0.5, c + o * r * 0.3 - d * r * 0.2,
                 c - o * r * 0.3], "flesh")
    for i, t in enumerate((0.3, 0.55, 0.8)):
        c = thigh.frame(t)[0] - V((0, 0, thigh.radius(t) * 0.8))
        ln = r * (1.5, 2.1, 1.3)[i]
        sheet(a, [c, c - V((0, 0, ln * 0.5)), c - V((side * -0.4, 0.5, ln))], [r * 0.8, r * 0.6], 0.3, (0, -1, 0), "rag", seed=seed + i)
    # broad foot with hooked claws
    geo.hull(b, [foot + V((side * x, y, z)) * r for x, y, z in ((-0.9, 0.8, 0), (1.0, 0.8, 0), (-1.2, -1.0, 0), (1.4, -1.0, 0), (-0.6, 0.6, 0.9),
                                                               (0.7, 0.6, 0.9), (-0.7, -0.7, 0.75), (0.9, -0.7, 0.75), (0, -1.4, 0.35))], "hide")
    for i in range(toes):
        t = (i / (toes - 1) - 0.5) * 2
        c = foot + V((side * t * r * 1.05 + side * 0.1 * r, -r * (1.05 - 0.25 * t * t), r * 0.3))
        d = V((side * t * 0.75, -1, 0)).normalized()
        k = c + d * r * 0.9
        geo.tube(b, [c - d * r * 0.3, c + d * r * 0.45 + V((0, 0, r * 0.18)), k], [r * 0.4, r * 0.38, r * 0.3], 5, "scute", tip=False, seed=i)
        geo.spike(b, k - d * r * 0.25, k + d * r * 0.55 + V((0, 0, r * 0.25)), V(((k + d * r * 1.15).x, (k + d * r * 1.15).y, 0.02)), r * 0.3, "horn",
                  n=5, seg=3, seed=i)


def make_tail(ch):
    path = ((0, 16, 12), (-2, 33, 6), (16, 46, 5), (31, 36, 9))
    tube = Tube(path, (6.4, 5.6, 4.6, 3.6, 2.8, 2.2), front=(0, 0, -1))
    split = 0.52
    a = ch.part("Tail", path[0], "Torso")
    b = ch.part("TailTip", tube.frame(split)[0], "Tail")
    ga = ch.glow("Tail_Sacs", "Tail")
    tube.skin(a, 0, split, 6, "hide", seed=80)
    tube.skin(b, split, 1, 7, "hide", seed=81)
    for i in range(10):
        t = 0.06 + 0.86 * i / 9
        piece = a if t < split - 0.03 else b
        r = tube.radius(t)
        d = tube.frame(t)[1]
        thorn(piece, tube.at(t, 180, 0.85), tube.out(t, 180) + d * 0.5, r * 1.25, r * 0.36, seed=i)
        if i % 2:
            for q in (110, -110):
                thorn(piece, tube.at(t, q, 0.85), tube.out(t, q) + d * 0.4, r * 0.8, r * 0.26, n=4, seed=i)
    # a mace of bone at the end
    end, d, f, s = tube.frame(1.0)
    v, fc = geo.icosphere(end + d * 1.4, 3.7, 2, (1, 1, 0.9))
    b.add(v, fc, "scute")
    for i, (x, y, z) in enumerate(((0, 0, 1), (1, 0, 0.2), (-1, 0, 0.2), (0, 1, 0.3), (0, -1, 0.3), (0.7, 0.7, 0.9), (-0.7, 0.7, 0.9), (0.7, -0.7, 0.9),
                                   (-0.7, -0.7, 0.9))):
        o = (s * x + d * y * 1.0 + V((0, 0, 1)) * z).normalized()
        thorn(b, end + d * 1.4 + o * 3.0, o, 4.6 if i in (0, 3) else 3.6, 1.0, seed=i)
    for i, (t, deg, r) in enumerate(((0.16, 95, 2.0), (0.3, -100, 1.8), (0.42, 90, 1.5))):
        blister(ch, ga, a, tube.at(t, deg, 0.86), tube.out(t, deg), r, seed=90 + i)


# name of the two parts, curve of the neck, radii, where it bends, head: yaw, pitch, size, horns, gape
NECKS = (
    ("Neck", "NeckTop", ((0, -2, 23), (9, 14, 36), (-13, 11, 58), (0, -7, 62)), (6.6, 5.4, 4.5, 3.8, 3.2), 0.5, (0, 14, 1.72, "king", 30)),
    ("Neck1", "Head1", ((16, -2, 17), (28, 4, 20), (41, 0, 36), (33, -15, 34)), (4.1, 3.4, 2.9, 2.5, 2.2), 0.5, (-10, 12, 1.02, "thorn", 34)),
    ("Neck2", "Head2", ((9, -4, 21.5), (10, 9, 32), (28, 8, 52), (18, -10, 51)), (5.0, 4.2, 3.5, 2.9, 2.5), 0.5, (-6, 14, 1.3, "bull", 32)),
    ("Neck3", "Head3", ((-9, -4, 21.5), (-13, 8, 30), (-31, 5, 45), (-18, -13, 42)), (4.8, 4.0, 3.3, 2.8, 2.3), 0.5, (8, 16, 1.2, "ram", 26)),
    ("Neck4", "Head4", ((-16, -3, 16.5), (-31, 1, 24), (-41, -6, 27), (-34, -20, 18)), (4.2, 3.6, 3.0, 2.6, 2.4), 0.5, (12, 4, 1.1, "thorn", 38)),
)
SACS = ((0.13, 25, 1.2), (0.25, -18, 2.0), (0.33, 42, 0.9), (0.42, 10, 1.4), (0.57, -25, 1.7), (0.66, 30, 1.0), (0.74, -5, 1.2), (0.85, 20, 0.8),
        (0.4, -100, 1.4), (0.63, 100, 1.3))


def main():
    ch = rig.Character("blight_hydra", HEIGHT, 1024)
    ch.small_glow = True
    shade.BAKE_MARGIN = 1
    make_body(ch)
    for k, (low, top, path, radii, split, (yaw, pitch, s, style, gape)) in enumerate(NECKS):
        make_neck(ch, low, top, path, radii, split, None, SACS if s > 1.5 else SACS[:8], 100 + 10 * k, s=radii[2] / 3.0)
        end = V(path[3])
        if low == "Neck":
            d = (end - V(path[2])).normalized()
            ch.part("Head", end + d * 0.5, top)
            ch.glow("Eyes", "Head")
            ch.glow("Head_Sacs", "Head")
            make_head(ch, "Head", "Jaw", "Head_Sacs", "Eyes", end + d * 3.4, yaw, pitch, s, style, gape)
        else:
            d = (end - V(path[2])).normalized()
            make_head(ch, top, None, top + "_Sacs", top + "_Sacs", end + d * 2.0 * s, yaw, pitch, s, style, gape)
    for side, name in ((1, "Left"), (-1, "Right")):
        make_limb(ch, name + "Arm", name + "Forearm", (side * 11, -7, 12.5), (side * 24, -9, 15.5), (side * 28, -16, 0), side, 3.7, 4, 40 + side)
        make_limb(ch, name + "Leg", None, (side * 10, 11, 12.5), (side * 23, 9, 14.5), (side * 27, 11, 0), side, 3.9, 4, 50 + side)
    make_tail(ch)

    def pts(names):
        return [sum((p.verts[i] for i in f), V()) / len(f) for n, p in ch.pieces.items() if n in names
                for f, kind in zip(p.faces, p.kinds) if kind == "sac"]

    ch.spills = [(pts([n for n in ch.pieces if n.endswith("_Sacs")]), 2.0, 0x6fd018, 0.65), (pts(("Core",)), 3.0, 0x7ada1c, 0.7)]
    rig.build(ch, specs())
