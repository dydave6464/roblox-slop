"""Rift Leviathan: a dragon-serpent of space coiled round the Star Arena. Its neck hunches over the rim, the
claws hold the edge, the tail comes up over the other side.

The origin is the centre of the arena's floor (radius 100, z = 0); the head is on the +Y side and looks to -Y.
rig.build puts the lowest point (-20) at 0, so in the finished model the floor is at 20.
"""
import math
import random

from mathutils import Matrix, Vector as V

import geo
import rig
import shade
from frost_guardian import lerp, limb
from star_warden import dart

X = V((1, 0, 0))
LOW, HIGH = -20.0, 90.0  # of the whole model, counted from the arena's floor


def specs():
    armour = dict(a=0x2f1b5c, b=0x140a2c, grain=0.3, crack=1.0, crack_col=0xf49cff, crack_size=0.17, crack_width=1.5, rim=0.7, rim_col=0x7a1fc4, edge=0.9,
                  edge_col=0x9474e0, strata=0.2, speckle=0.12, speckle_col=0x8f6fe0, ao=0.95, top=0.35, detail=2.2)
    return {
        "armour": armour,
        "edge": dict(armour, a=0x8468c4, b=0x4c3488, crack=0.5, crack_col=0x140a26, edge_col=0xe2d4ff, rim=0.0, detail=1.6),
        "hide": dict(armour, a=0x1a1030, b=0x08040f, crack=0.8, edge=0.4, speckle=0.15),
        "belly": dict(armour, a=0x5a4a78, b=0x2b1f45, crack=0.7, crack_col=0x0c0618, rim=0.0, edge_col=0xc9b8ec, strata=0.5),
        "horn": dict(armour, a=0xd9cde6, b=0xb09ec6, crack=0.7, crack_col=0x2a1a44, crack_width=1.0, rim=0.0, edge_col=0xffffff, strata=0.35, speckle=0.0, detail=1.3),
        "root": dict(armour, a=0x5b4488, b=0x3a2862, crack=0.7, crack_col=0x150a28, crack_width=1.0, rim=0.0, edge_col=0xc9b4f0, strata=0.5, speckle=0.0, detail=1.3),
        "tooth": dict(armour, a=0xf4ecf6, b=0xc0aed0, crack=0.4, crack_col=0x4a3466, rim=0.0, edge_col=0xffffff, strata=0.2, speckle=0.0, detail=0.8),
        "void": dict(a=0x0b0616, b=0x030108, grain=0.3, ao=0.5, top=0.0),
        # one colour each, for Roblox shows Neon so
        "rift": dict(a=0xce5cff, b=0xc850ff, grain=0.05, ao=0.0, top=0.0, glow=1.7),
        "core": dict(a=0xff78eb, b=0xff6ae6, grain=0.05, ao=0.0, top=0.0, glow=1.8),
        "eye": dict(a=0xffd6fa, b=0xffcef8, grain=0.0, ao=0.0, top=0.0, glow=2.2),
        "hole": dict(a=0x963cff, b=0x8a30f4, grain=0.05, ao=0.0, top=0.0, glow=1.0),
    }


class Spine:
    """A smooth line through points with a thickness, walked by distance. `back` gives the side of the spines."""

    def __init__(self, rows, back):
        pts, rad = [V(p) for p, _ in rows], [r for _, r in rows]
        self.p, self.r, self.d, self.back = [], [], [0.0], back
        n = 24
        for i in range(len(pts) - 1):
            a, b, c, e = pts[max(i - 1, 0)], pts[i], pts[i + 1], pts[min(i + 2, len(pts) - 1)]
            for k in range(n + (i == len(pts) - 2)):
                t = k / n
                self.p.append(0.5 * (2 * b + (c - a) * t + (2 * a - 5 * b + 4 * c - e) * t * t + (3 * b - a - 3 * c + e) * t ** 3))
                self.r.append(lerp(rad[i], rad[i + 1], t))
        for a, b in zip(self.p, self.p[1:]):
            self.d.append(self.d[-1] + (b - a).length)
        self.length = self.d[-1]

    def at(self, d):
        """point, direction, back, its left when it looks along the direction, thickness"""
        d = max(0.0, min(self.length, d))
        i = next((k for k in range(1, len(self.d)) if self.d[k] >= d), len(self.d) - 1)
        t = (d - self.d[i - 1]) / (self.d[i] - self.d[i - 1])
        p, r = self.p[i - 1].lerp(self.p[i], t), lerp(self.r[i - 1], self.r[i], t)
        a, b = self.p[max(0, i - 3)], self.p[min(len(self.p) - 1, i + 2)]
        along = (b - a).normalized()
        up = V(self.back(p, along))
        up = (up - along * up.dot(along)).normalized()
        return p, along, up, up.cross(along), r

    def on(self, d, deg, k=1.0, off=0.0):
        """On the hide: 0 degrees is the ridge of the back, 180 the belly."""
        p, _, up, side, r = self.at(d)
        a = math.radians(deg)
        return p + (up * math.cos(a) + side * math.sin(a)) * (r * k + off)


def sheet(piece, fn, nu, nv, thick, kind, inside, trim=None):
    """An armour plate that lies on the hide: outer side and rims only, for nobody sees the inner side."""
    rows = [j / nv for j in range(nv + 1)]
    if trim:
        rows = [0.86 * j / (nv - 1) for j in range(nv)] + [1.0]
    grid = [[V(fn(i / nu, v)) for i in range(nu + 1)] for v in rows]
    inside = V(inside)
    flip = (grid[0][nu // 2 + 1] - grid[0][nu // 2]).cross(grid[1][nu // 2] - grid[0][nu // 2]).dot(grid[0][nu // 2] - inside) < 0
    verts = [p for row in grid for p in row]
    under = {}

    def low(j, i):
        if (j, i) not in under:
            p = grid[j][i]
            under[j, i] = len(verts)
            verts.append(p + (inside - p).normalized() * thick)
        return under[j, i]

    def at(j, i):
        return j * (nu + 1) + i

    faces, kinds = [], []
    for j in range(nv):
        for i in range(nu):
            faces.append([at(j, i), at(j, i + 1), at(j + 1, i + 1), at(j + 1, i)])
            kinds.append(trim if trim and j == nv - 1 else kind)
    for i in range(nu):
        faces.append([at(nv, i), at(nv, i + 1), low(nv, i + 1), low(nv, i)])
    for j in range(nv):
        faces.append([at(j, nu), low(j, nu), low(j + 1, nu), at(j + 1, nu)][::-1])
        faces.append([at(j, 0), at(j + 1, 0), low(j + 1, 0), low(j, 0)][::-1])
    kinds += [trim or kind] * (len(faces) - len(kinds))
    if flip:
        faces = [f[::-1] for f in faces]
    n = len(piece.kinds)
    piece.add(verts, faces, kind)
    piece.kinds[n:] = kinds
    return piece


def scute(piece, sp, d, length, way, half, kind, flare=0.16, nu=10, nv=3, mid=0.0, lift=1.0, teeth=0.16, keel=0.1, trim="edge", thick=1.0):
    """One bent plate over the spine. way: 1 when its free edge points along the line, -1 against it."""
    def fn(u, v):
        tooth = math.cos(u * nu * math.pi)
        a = (2 * u - 1) * half
        k = lift + flare * v ** 1.6 + 0.045 * tooth * v + keel * math.exp(-(a / 16) ** 2)
        return sp.on(d + way * length * v * (1 + teeth * tooth), mid + a, k)
    c = sp.at(d + way * length * 0.4)[0]
    return sheet(piece, fn, nu, nv, thick, kind, c, trim)


def tube(piece, sp, d0, d1, kind, n=9, step=11.0, k=0.95, seed=0):
    rng = random.Random(seed)
    m = max(2, round(abs(d1 - d0) / step))
    rings = [[sp.on(lerp(d0, d1, i / m), 360 * j / n, k * rng.uniform(0.96, 1.04)) for j in range(n)] for i in range(m + 1)]
    first = [p.lerp(sp.at(d0)[0], 0.45) for p in rings[0]]
    last = [p.lerp(sp.at(d1)[0], 0.45) for p in rings[-1]]
    e = (sp.at(d1)[0] - sp.at(d0)[0]).normalized() * sp.at(d1)[4] * 0.45
    return geo.loft(piece, [[p - e for p in first]] + rings + [[p + e for p in last]], kind)


def crack(piece, sp, d0, d1, deg, width, kind="rift", step=7.0, wander=9.0, k=1.0, seed=0):
    """A jagged seam of light along the flank."""
    rng = random.Random(seed)
    m = max(3, round(abs(d1 - d0) / step))
    rings = []
    for i in range(m + 1):
        d, a = lerp(d0, d1, i / m), deg + rng.uniform(-wander, wander)
        w = width * (0.15 if i in (0, m) else rng.uniform(0.55, 1.25))
        p, _, _, _, r = sp.at(d)
        g = math.degrees(w / r)
        rings.append([sp.on(d, a - g, k), sp.on(d, a, k, 0.9), sp.on(d, a + g, k), sp.on(d, a, k, -1.6)])
    return geo.loft(piece, rings, kind)


def blade(piece, base, out, back, height, chord, thick, kind, sweep=0.5, seg=3, lean=(0, 0, 0)):
    """A flat curved blade: grows along `out`, bends toward `back`, its edge lies along `back`."""
    base, out, back = V(base), V(out).normalized(), V(back)
    back = (back - out * back.dot(out)).normalized()
    side = out.cross(back)
    rings = []
    for i in range(seg):
        t = i / seg
        c = base + out * height * t + back * height * sweep * t * t + V(lean) * t * t
        w = chord * (1 - t) ** 0.75 * (1.0 if i else 0.85)
        rings.append([c - back * w * 0.5, c + side * thick * (1 - t * 0.8), c + back * w * 0.5, c - side * thick * (1 - t * 0.8)])
    rings.append([base + out * height + back * height * sweep + V(lean)])
    n = len(piece.kinds)
    geo.loft(piece, rings, kind)
    if kind == "horn":  # dark at the root
        piece.kinds[n:n + 4] = ["root"] * 4
    return piece


def horn(piece, pts, radius, kind="horn", n=6, seg=7, ridge=0.13, seed=0):
    """A long curved horn with growth rings."""
    pts = [V(p) for p in pts]
    way = []
    for i in range(seg + 1):
        t = i / seg
        a, b, c, d = pts
        way.append(a * (1 - t) ** 3 + b * 3 * t * (1 - t) ** 2 + c * 3 * t * t * (1 - t) + d * t ** 3)
    radii = [radius * (1 - i / seg) ** 0.85 * (1 + (ridge if i % 2 else -ridge)) for i in range(seg + 1)]
    first = len(piece.kinds)
    geo.tube(piece, way, radii, n, kind, tip=True, jitter=0.05, seed=seed)
    dark = n * max(1, round(seg * 0.4))
    piece.kinds[first:first + dark] = ["root"] * dark
    return piece


def neck_back(p, along):
    return along.cross(X)


def coil_back(p, along):
    """The ridge of the coil looks up and a little outward."""
    return V((p.x, p.y, 0)).normalized() * 0.45 + V((0, 0, 1))


def tail_back(p, along):
    return along.cross(-X)


NECK = Spine((((0, 138, -12), 18.5), ((0, 128, 24), 18.5), ((0, 138, 44), 16), ((0, 126, 62), 13.5), ((0, 104, 62), 10.8)), neck_back)
COIL = Spine((((-10, 142, -4), 13), ((-46, 136, -4.5), 13), ((-86, 90, -5), 13), ((-119, 22, -5), 12.6), ((-118, -34, -5), 12.2),
              ((-74, -97, -4), 11.8), ((-28, -119, -6), 11), ((-3, -118, -7), 10.5)), coil_back)
TAIL = Spine((((0, -110, -14), 10), ((0, -112, -6), 10.5), ((0, -124, 20), 9.5), ((0, -122, 46), 8.2), ((0, -108, 68), 6.8), ((0, -84, 78), 5.2),
              ((0, -62, 72), 3.6)), tail_back)


def on_spine(sp, point):
    """How far along the line the point lies."""
    point = V(point)
    return sp.d[min(range(len(sp.p)), key=lambda i: (sp.p[i] - point).length)]


def make_neck(ch):
    joints = [("Torso", (0, 124, 6)), ("Neck1", (0, 128, 24)), ("Neck2", (0, 138, 44)), ("Neck3", (0, 126, 62))]
    starts = [0.0] + [on_spine(NECK, p) for _, p in joints[1:]] + [NECK.length]
    parent = None
    for k, (name, at) in enumerate(joints):
        part = ch.part(name, at, parent)
        parent = name
        tube(part, NECK, starts[k] - (4 if k else 0), starts[k + 1] + (4 if k < 3 else 1), "hide", n=10, step=9, seed=k + 2)
    seams = ch.glow("Neck_Rift", "Neck2")
    for s in (1, -1):
        crack(seams, NECK, starts[2] - 1, starts[3] + 1, s * 122, 1.7, step=5, seed=s)
        crack(seams, NECK, starts[2] + 3, starts[3] - 3, s * 146, 1.0, step=5, seed=s + 5, wander=6)
    # rows of plates on the back whose free edges point down to the chest, narrower ones on the throat
    rng = random.Random(4)
    count = 12
    step = (NECK.length - 12) / (count - 1)
    for i in range(count):
        d = 11 + step * i
        k = max(j for j in range(4) if d - step * 0.6 >= starts[j])
        part = ch.pieces[joints[k][0]]
        scute(part, NECK, d, step * 1.5, -1, 112, "armour", flare=0.2)
        if d > 36:
            scute(part, NECK, d, step * 1.3, -1, 50, "belly", flare=0.1, nu=6, nv=2, mid=180, lift=0.98, teeth=0.1, keel=0.05)
        # the ridge: a tall blade, then a low one; highest on the hump
        p, along, up, side, r = NECK.at(d - step * 0.35)
        hump = math.exp(-((d - starts[3] + 6) / 30) ** 2)
        tall = lerp(9, 21, hump) * (1.0 if i % 2 else 0.68) * rng.uniform(0.93, 1.07)
        blade(part, p + up * r * 0.95, up, -along, tall, r * lerp(0.72, 0.95, hump), 1.4, "armour" if i % 3 == 2 else "horn", sweep=0.6)
        for s in (1, -1):
            q = NECK.on(d - step * 0.5, s * 60, 1.12)
            blade(part, q, q - p, -along, 5 + tall * 0.4, r * 0.42, 1.0, "horn", sweep=0.75, seg=2)


def make_chest(ch):
    """The front of the chest is torn open: the rift burns behind bent ribs."""
    torso = ch.pieces["Torso"]
    c = V((0, 112, 14))
    core = ch.part("Core", c, "Torso")
    seams = ch.glow("Torso_Rift", "Torso")
    rng = random.Random(3)
    geo.crystal(core, c + V((0, 4, -12)), (0, -0.2, 1), 27, 6.2, "core", sides=5, seed=2)
    for i in range(7):
        a = 2 * math.pi * i / 7 + 0.3
        geo.crystal(core, c + V((0, 6, -1)), (math.cos(a), -0.5, math.sin(a)), rng.uniform(12, 17), 3.3, "core", sides=4, seed=i)
    for s in (1, -1):
        for k, z in enumerate((25, 16, 7, -2)):
            # ribs: from the flank round the wound, the tips do not meet
            dart(torso, (s * 18, 122, z + 3), (s * (2.4 + 1.8 * (k % 2)), 102.5, z - 3), 2.6, "horn", n=5, bend=(s * 6.0, -7.0, 3.0), seg=4, seed=k)
        for k in range(3):
            a = V((s * 12, 111.5, 22 - 11 * k))
            way = [a, a + V((s * 5, 3, 3)), a + V((s * 8, 8, 1)), a + V((s * 11, 14, 5))]
            geo.tube(seams, way, [1.2, 1.0, 0.8, 0], 4, "rift", tip=True, flat=0.6, jitter=0.2, seed=k)
        # shoulder: two big plates over the root of the arm
        S = V((s * 25, 122, 8))
        for r, reach in ((14, 7), (17, 14)):
            def lame(u, v, r=r, reach=reach, S=S, s=s):
                phi = math.radians(lerp(-100, 100, u))
                psi = math.radians(lerp(-35, 72 - 14 * (r > 15), v))
                c_ = max(0.0, math.cos(phi))
                tip = reach * c_ ** 5 * v * v
                return S + V((s * (math.sin(psi) * r * (0.5 + 0.5 * c_) + tip), math.sin(phi) * r * (0.7 + 0.3 * math.sin(math.pi * (0.2 + 0.6 * v))),
                              math.cos(psi) * r * (0.4 + 0.6 * c_) + tip * 0.75))
            sheet(torso, lame, 8, 3, 1.1, "armour", S, "edge")
        blade(torso, S + V((s * 5, 4, 14)), (s * 0.55, 0.35, 1), (s * 0.4, 1, 0), 21, 9, 1.5, "horn", sweep=0.45)


def make_hole(ch):
    """The torn hole it comes out of: broken arms of light that turn round the chest."""
    c = V((0, 137, -9))
    hole = ch.part("Rift", V((0, 132, 4)), "Torso")
    tilt = Matrix.Rotation(math.radians(15), 3, "X")
    rng = random.Random(12)
    for k in range(9):
        a0, turn = 2 * math.pi * k / 9, rng.uniform(1.0, 1.5)
        r0, r1 = rng.uniform(20, 24), rng.uniform(36, 45)
        inner, outer = [], []
        m = 5
        for i in range(m + 1):
            t = i / m
            a, q = a0 + turn * t, lerp(r0, r1, t ** 0.8)
            w = 8.0 * (1 - t) ** 0.8 * rng.uniform(0.7, 1.2) + 0.15
            for row, rr in ((inner, q - w), (outer, q + w * 0.6)):
                row.append(c + tilt @ V((math.cos(a) * rr, math.sin(a) * rr, 0)))
        n = tilt @ V((0, 0, 0.35))
        geo.loft(hole, [[i + n, o + n, o - n, i - n] for i, o in zip(inner, outer)], "hole")
    disc = [V((math.cos(2 * math.pi * i / 14), math.sin(2 * math.pi * i / 14), 0)) * rng.uniform(25, 30) for i in range(14)]
    geo.loft(hole, [[c + tilt @ (q + V((0, 0, h))) for q in disc] for h in (0.5, -0.5)], "hole")


def plated(ch, sp, parts, end, half, seg, spines, seed, belly=False):
    """Rows of plates and a ridge of blades along the line. parts: (piece, from, to, rows)."""
    rng = random.Random(seed)
    i = 0
    for piece, d0, d1, rows in parts:
        step = (d1 - d0) / rows
        for k in range(rows):
            d = d0 + step * (k + 0.08)
            scute(piece, sp, d, step * 1.4, 1, half, "armour", flare=0.17, nu=8, nv=seg)
            p, along, up, _, r = sp.at(d + step * 0.4)
            blade(piece, p + up * r * 0.95, up, along, r * spines * (1.0 if i % 2 else 0.62) * rng.uniform(0.92, 1.1), r * 0.8, r * 0.08 + 0.3,
                  "horn" if i % 3 else "armour", sweep=0.55, seg=seg)
            if belly:
                scute(piece, sp, d, step * 1.28, 1, 54, "belly", flare=0.08, nu=6, nv=2, mid=180, lift=0.98, teeth=0.1, keel=0.05)
            i += 1


def make_coil(ch):
    first, second = V((-84, 92, -5)), V((-119, -10, -5))
    one, two = ch.part("Coil1", first, "Torso"), ch.part("Coil2", second, "Torso")
    seams = ch.part("Coil_Rift", first, "Torso")
    mid = on_spine(COIL, (-120, 6, -3))
    tube(one, COIL, 0, mid + 3, "hide", n=9, step=16, seed=1)
    tube(two, COIL, mid - 3, COIL.length, "hide", n=9, step=16, seed=2)
    plated(ch, COIL, ((one, 2, mid, 9), (two, mid, COIL.length - 3, 10)), None, 106, 2, 1.0, 9)
    for s in (1, -1):
        for k in range(6):
            d = lerp(24, COIL.length - 40, k / 5) + (9 if s > 0 else 0)
            crack(seams, COIL, d, d + 30, s * 112, 1.8, step=7.5, seed=k * 2 + s)


def make_tail(ch):
    at = ((0, -112, -6), (0, -124, 20), (0, -122, 46), (0, -108, 68), (0, -84, 78))
    starts = [on_spine(TAIL, p) for p in at] + [TAIL.length]
    parent = "Torso"
    rows = []
    for k, p in enumerate(at):
        name = "Tail%d" % (k + 1)
        part = ch.part(name, p, parent)
        parent = name
        tube(part, TAIL, starts[k] - (4 if k else 8), starts[k + 1] + (4 if k < 4 else 0), "hide", n=8, step=8, seed=k)
        rows.append((part, starts[k], starts[k + 1], 3))
    plated(ch, TAIL, rows, None, 108, 3, 1.25, 5, belly=True)
    seams = ch.glow("Tail_Rift", "Tail3")
    for s in (1, -1):
        crack(seams, TAIL, starts[2] + 1, starts[3] - 0.5, s * 117, 1.3, step=5, seed=s + 3)
        crack(seams, TAIL, starts[2] + 5, starts[3] - 6, s * 40, 0.9, step=5, seed=s + 8, k=1.2)
    # the end: a torn scythe between barbs
    tip = ch.pieces["Tail5"]
    p, along, up, side, r = TAIL.at(TAIL.length)
    blade(tip, p - along * 4, along + up * 0.15, -up, 27, 10, 1.6, "horn", sweep=0.45, seg=5)
    blade(tip, p - along * 6, up + along * 0.7, along, 15, 7, 1.2, "armour", sweep=0.5)
    for s in (1, -1):
        blade(tip, p - along * 3, along * 0.8 + side * s, along, 17, 7, 1.3, "horn", sweep=0.5)
        blade(tip, p - along * 9, along * 0.2 + side * s + up * 0.2, along, 11, 5.5, 1.0, "armour", sweep=0.7, seg=2)


def make_arms(ch):
    for s, name in ((1, "Left"), (-1, "Right")):
        S, E, W = V((s * 27, 118, 12)), V((s * 63, 125, 30)), V((s * 50, 99.5, 8))
        arm = ch.part(name + "Arm", S, "Torso")
        limb(arm, [(S - V((s * 9, -4, 4)), 9.5, 9.5), (S, 10, 10), (S.lerp(E, 0.45), 8.6, 9), (S.lerp(E, 0.8), 6.6, 7), (E, 6.2, 6.2)], "hide", n=8, seed=3)
        up = V((-s * 0.55, 0.0, 1))
        line = Spine(((S, 10.4), (S.lerp(E, 0.5), 9.2), (E, 7.4)), lambda p, a, up=up: up)
        for i in range(3):
            scute(arm, line, 9 + 10.5 * i, 15, 1, 108, "armour", flare=0.2, nu=8, nv=3)
            p, along, u_, side, r = line.at(13 + 10.5 * i)
            blade(arm, p + u_ * r * 0.95, u_, along, 8 + 2.4 * i, 7, 1.1, "horn", sweep=0.6, seg=2)

        fore = ch.part(name + "Forearm", E, name + "Arm")
        v, f = geo.icosphere(E, 7.2, 1)
        fore.add(v, f, "hide")
        line = Spine(((E, 7.6), (E.lerp(W, 0.35), 8.4), (W, 6.2)), lambda p, a, s=s: V((s, 0.55, 0.65)))
        tube(fore, line, 0, line.length + 1, "hide", n=8, seed=5)
        for i in range(3):
            scute(fore, line, 2 + 10 * i, 14.5, 1, 116, "armour", flare=0.18, nu=8, nv=3)
        # elbow: a scythe that stands high over the rim
        blade(fore, E + V((s * 2, 3, 3)), (s * 0.55, 0.5, 1), (s * 0.6, 0.9, -0.2), 30, 12, 1.8, "horn", sweep=0.35, seg=4)
        blade(fore, E + V((s * 5, 5, -2)), (s * 1, 0.7, 0.35), (0.3 * s, 1, -0.4), 17, 8, 1.4, "horn", sweep=0.5)
        make_claw(fore, s, W)


def make_claw(claw, s, W):
    """Four fingers and a thumb over the edge of the floor, the points driven into it."""
    into = V((-s * 0.4, -0.92, 0)).normalized()  # over the rim, toward the players
    side = V((0, 0, 1)).cross(into)
    P = W + into * 7 - V((0, 0, 2.5))
    geo.hull(claw, [W + side * a + into * b + V((0, 0, c)) for a, b, c in ((-6, -3, 4), (6, -3, 4), (-6, -2, -6), (6, -2, -6), (-11, 9, 2), (11, 9, 2), (-11, 9, -8), (11, 9, -8),
                                                                        (-6, 8, 5), (6, 8, 5), (0, 13, 3), (0, 12, -8))], "hide")
    # back of the hand
    def back(u, v):
        a = lerp(-1, 1, u)
        return W + into * (-5 + 18 * v * (1 - 0.18 * a * a)) + side * a * lerp(7.5, 13, v) + V((0, 0, 6.5 - 4.5 * a * a + 1.6 * v * math.cos(u * 6 * math.pi)))
    sheet(claw, back, 6, 3, 1.0, "armour", W + into * 4 - V((0, 0, 4)), "edge")
    for k in range(4):
        q = k - 1.5
        root = P + side * q * 5.6 + V((0, 0, 1.5 - 0.5 * abs(q)))
        out = (into + side * q * 0.24).normalized()
        long = 1.0 - 0.09 * abs(q)
        knuckle = root + out * 9 * long + V((0, 0, 5.8))
        last = knuckle + out * 7.5 * long - V((0, 0, 4.6))
        point = last + out * 5.0 * long
        point.z = -1.2
        geo.tube(claw, [root, knuckle, last], [4.0, 3.5, 3.1], 6, "hide", tip=False, seed=k)
        # a plate on each joint, then the talon
        for a, b, r in ((root, knuckle, 4.5), (knuckle, last, 4.0)):
            line = Spine(((a, r), (a.lerp(b, 0.5), r * 0.97), (b, r * 0.88)), lambda p, al: V((0, 0, 1)) + al * 0.01)
            scute(claw, line, line.length * 0.05, line.length * 0.98, 1, 98, "armour", flare=0.22, nu=6, nv=2, thick=0.6)
        blade(claw, knuckle + V((0, 0, 2.5)), (0, 0, 1), -out, 6.5, 4.0, 0.8, "horn", sweep=0.6, seg=2)
        mid = last.lerp(point, 0.35) + out * 4.5 + V((0, 0, 2.0))
        geo.spike(claw, last - out * 1.5 + V((0, 0, 0.5)), mid, point, 3.4, "horn", n=5, seg=4, seed=k)
    root = W - side * s * -9 + into * 1 - V((0, 0, 2))
    knuckle = root + side * s * 9 + into * 5 + V((0, 0, 2))
    geo.tube(claw, [root, knuckle], [3.6, 3.0], 6, "hide", tip=False)
    end = knuckle + into * 11 + side * s * 3
    end.z = -1.0
    geo.spike(claw, knuckle - side * s, knuckle + into * 7 + side * s * 5, end, 3.2, "horn", n=5, seg=4, seed=8)


def make_head(ch):
    size = 1.46
    joint = NECK.at(NECK.length)[0]
    M = Matrix.Translation(joint) @ Matrix.Rotation(math.radians(18), 4, "X") @ Matrix.Scale(size, 4)

    def P(x, y, z):
        return M @ V((x, y, z))

    def turned(m, pts, side=1):
        return [m @ V((x * side, y, z)) for x, y, z in pts]

    def both(pts):
        return pts + [(-x, y, z) for x, y, z in pts if x]

    def H(piece, pts, kind, side=1):
        geo.hull(piece, turned(M, pts, side), kind)

    head = ch.part("Head", joint, "Neck3")
    eyes = ch.glow("Eyes", "Head")
    inner = ch.glow("Head_Rift", "Head")
    H(head, both([(4.6, 6, 3), (5.4, 6, -2.5), (7.4, -1, 3.5), (7, -3, -2.5), (4.8, 2, 7), (3, -4, 7.8), (0, 5, 7.6), (0, -6, 8.2), (0, 6, -3)]), "hide")
    # upper jaw: a long armoured wedge, hollow at the cheeks, hooked at the end
    H(head, both([(5.8, -4, 5.4), (6.2, -4, -1.2), (4.3, -14, 4.2), (5.0, -14, -1.4), (3.0, -22, 2.4), (3.9, -23, -1.4), (1.7, -28.4, 0.4), (2.1, -28.4, -2.2),
                  (0, -30, -2.6), (0, -30, -0.4), (0, -14, 5.4), (0, -23, 3.2)]), "armour")
    blade(head, P(0, -22.5, 3.6), M.to_3x3() @ V((0, -0.35, 1)), M.to_3x3() @ V((0, 1, 0)), 7.0 * size, 4.6 * size, 0.9 * size, "horn", sweep=0.45)
    R3 = M.to_3x3().normalized()
    # the bridge of the snout: plates like roof tiles, each over the next, and a beak over the front teeth
    for y, z, w in ((-24.5, 2.7, 1.9), (-20.5, 3.6, 2.5), (-16, 4.6, 3.1), (-11, 5.9, 3.8)):
        H(head, both([(w, y + 2.4, z - 1.1), (w * 0.9, y - 3.0, z - 1.7), (0, y - 4.4, z - 0.6), (0, y + 3.4, z + 1.7), (w * 0.62, y + 2.8, z + 0.9), (0, y, z - 1.5)]), "armour")
    H(head, both([(2.0, -27.0, 1.4), (2.6, -26.5, -1.6), (0, -27.5, 2.2), (1.5, -31.0, -1.4), (0, -32.6, -2.2), (0, -31.8, -5.4), (0, -29.5, -2.6)]), "edge")
    for side in (1, -1):
        # lips: a rim of armour the teeth grow from
        H(head, [(5.4, -5, -0.4), (6.5, -5, -1.2), (6.2, -5, -2.6), (4.6, -14, -0.4), (5.6, -14, -1.0), (5.2, -14, -2.3), (3.4, -23, -0.6), (4.3, -23, -1.0),
                 (3.9, -23.4, -2.4), (2.0, -28.8, -1.2), (2.2, -28.4, -2.6)], "edge", side)
        # brow: a heavy blade over the eyes
        H(head, [(2.4, -5, 7.0), (7.6, -7, 5.2), (10.4, 1.5, 8.6), (8.4, 3, 6.0), (4, 1, 8.8), (5.8, -14.5, 3.9), (3.0, -14, 5.6), (7.4, -6, 4.3), (4.2, -9, 7.4)], "armour", side)
        for x, y, z, h in ((4.6, -11, 6.2, 4.2), (6.6, -7, 7.2, 5.6), (8.6, -2.5, 8.0, 7.0)):
            blade(head, P(side * x, y, z), R3 @ V((side * 0.55, 0.1, 1)), R3 @ V((0, 1, 0)), h * size * 0.8, 2.7 * size, 0.55 * size, "horn", sweep=0.7, seg=2)
        # nostril: a slit with a glimmer behind it
        H(head, [(2.9, -24.0, 1.9), (3.7, -24.6, 0.7), (2.0, -28.2, 1.0), (2.8, -28.0, 0.0), (1.4, -25.5, 0.8)], "void", side)
        H(inner, [(3.05, -25.0, 1.5), (3.35, -25.4, 0.8), (2.5, -27.4, 1.0), (2.75, -27.3, 0.45), (1.6, -26, 0.8)], "rift", side)
        # cheek and its backward blades
        H(head, [(6.4, -4, 1.0), (8.8, -1, 1.4), (9.2, 4, -2.5), (6.4, 4, -5.4), (6.2, -7, -2.6), (7.8, -6, -0.4), (6.6, 6, 0)], "armour", side)
        for y, z, h, u in ((3.5, 2.5, 13, 0.35), (4, -0.5, 16, 0.0), (3.5, -3.5, 11, -0.45)):
            blade(head, P(side * 7.6, y, z), R3 @ V((side * 1, 0.55, u)), R3 @ V((0, 1, 0.1)), h * size * 0.8, 4.2 * size, 0.8 * size, "horn", sweep=0.6)
        # four eyes, the front ones lower: slits in dark sockets
        for x, y, z, hl, hh in ((6.25, -9.8, 2.8, 2.9, 1.15), (7.9, -3.8, 3.3, 1.8, 0.7), (8.4, -0.2, 3.9, 1.05, 0.45), (5.15, -14.6, 1.2, 1.25, 0.45)):
            n = V((side * 0.86, -0.5, 0.08)).normalized()
            al = V((side * 0.3, 0.9, 0.42)).normalized()
            up = al.cross(n) * side
            if up.z < 0:
                up = -up
            c = V((side * x, y, z))
            ring = [c - al * hl, c - al * hl * 0.1 + up * hh * 0.75, c + al * hl, c - al * hl * 0.25 - up * hh]
            geo.hull(eyes, [M @ (q + n * 0.55) for q in ring] + [M @ (q - n * 1.6) for q in ring] + [M @ (c + n * 0.95)], "eye")
            geo.hull(head, [M @ (c + (q - c) * 1.45 + n * 0.2) for q in ring] + [M @ (c + (q - c) * 1.45 - n * 2.0) for q in ring], "void")
        # teeth: long and short in turn, two sabres in front
        for k in range(8):
            t = k / 7
            x, y = lerp(5.9, 3.9, t), lerp(-6, -23.5, t)
            ln = (4.6 if k % 2 else 2.9) + (1.0 if k in (3, 5) else 0)
            dart(head, P(side * x, y, -1.8), P(side * (x - 0.1), y - 0.7, -2.0 - ln), 0.95 * size, "tooth", n=4, seg=1, seed=k)
        dart(head, P(side * 2.4, -27.0, -1.8), P(side * 2.7, -27.4, -10.5), 1.25 * size, "tooth", n=5, seg=3, bend=R3 @ V((0, -1.8, 0)), seed=2)
        # horns: the great pair comes forward like a bull's, the second sweeps back, the third guards the jaw
        horn(head, [P(side * 5.6, 0.5, 6.4), P(side * 19, 6, 7), P(side * 26, -6, 12), P(side * 18.5, -21, 23)], 3.7 * size, seed=1)
        horn(head, [P(side * 3.8, 3, 7), P(side * 9, 13, 11), P(side * 15, 22, 5), P(side * 18, 33, 7)], 2.6 * size, seg=6, seed=2)
        horn(head, [P(side * 7.6, 2, -3.5), P(side * 15, 6, -7), P(side * 18, -4, -12), P(side * 14.5, -13, -13)], 1.8 * size, n=5, seg=5, seed=3)
    # light in the gullet and a seam between brow and snout
    H(inner, both([(4.4, -3, -1.0), (3.4, -13, -1.4), (4.4, -3, -2.9), (2.8, -13, -2.2), (0, -17, -1.7), (3.0, 1, -3.4)]), "rift")
    H(inner, both([(4.4, 1.5, -1.0), (4.0, -1.5, -1.0), (3.4, -1.0, -5.0), (3.8, 1.5, -5.2), (0, -2.6, -3.2)]), "rift")  # the gullet, seen when the jaw drops
    for side in (1, -1):
        H(inner, [(1.1, -12, 5.2), (1.9, -8, 7.2), (2.7, -11.5, 5.6), (1.7, -19, 3.6), (1.3, -14, 4.0), (2.2, -9, 5.0)], "rift", side)

    # the lower jaw: a throat, and two halves that part; modelled almost shut
    J = M @ Matrix.Translation(V((0, 1, -3.0))) @ Matrix.Rotation(math.radians(5), 4, "X")
    jaw = ch.part("Jaw", J @ V((0, 0, 0)), "Head")
    geo.hull(jaw, turned(J, both([(5.2, 2.5, 0.2), (5.8, 3, -3.2), (4.9, -11, -1.2), (4.4, -11, -3.0), (2.4, -18, -1.0), (0, -18, -2.4), (0, 3, -4.8), (0, -8, -3.8)])), "hide")
    # the tongue: forked, lying between the two halves
    for side in (1, -1):
        dart(jaw, J @ V((side * 0.9, 1, 0.2)), J @ V((side * 2.4, -21, 1.0)), 1.9 * size, "belly", n=5, seg=4, bend=R3 @ V((0, 0, 2.4)), flat=0.5, seed=side)
    for side, name in ((1, "LeftJaw"), (-1, "RightJaw")):
        m = J @ Matrix.Rotation(math.radians(side * 5), 4, "Z")
        half = ch.part(name, J @ V((side * 5.4, 0.5, -1)), "Jaw")
        geo.hull(half, turned(m, [(4.4, 3, 1.0), (7.0, 3, 0.8), (7.4, 2, -3.0), (4.8, 1, -3.8), (6.6, -10, 0.2), (4.2, -10, 0.0), (6.4, -10, -3.4), (4.4, -11, -3.4),
                                  (3.8, -23, 0.9), (1.8, -24, 0.6), (3.0, -24.5, -2.4)], side), "armour")
        geo.hull(half, turned(m, [(5.4, 0, 0.6), (7.4, 0, 0.4), (7.2, 0, -1.0), (5.4, -12, 0.8), (6.9, -11, 0.3), (6.6, -11, -1.0), (3.0, -24, 1.2), (4.3, -23, 0.6), (3.9, -23.5, -0.8)],
                              side), "edge")
        for k in range(6):
            t = k / 5
            x, y = lerp(6.0, 3.6, t), lerp(-4.5, -20.5, t)
            dart(half, m @ V((side * x, y, 0.3)), m @ V((side * (x - 0.3), y - 0.5, 3.4 + (1.7 if k % 2 else 0))), 0.9 * size, "tooth", n=4, seg=1, seed=k)
        # the hook at the end, outside the upper jaw, and spikes under the chin
        dart(half, m @ V((side * 3.2, -23, 0)), m @ V((side * 4.6, -27.5, 8.5)), 1.4 * size, "tooth", n=5, seg=3, bend=R3 @ V((side * 2.5, -2.5, 0)), seed=4)
        for y, h in ((-20, 8), (-12, 6.5), (-4, 5)):
            blade(half, m @ V((side * lerp(4.2, 6.2, (y + 20) / 16), y, -2.4)), R3 @ V((side * 0.35, -0.1, -1)), R3 @ V((0, 1, 0)), h * size * 0.75, 3.6 * size, 0.7 * size, "horn",
                  sweep=0.55, seg=2)


def main():
    ch = rig.Character("rift_leviathan", HIGH - LOW, 1024)
    ch.small_glow = True
    shade.BAKE_MARGIN = 1
    make_neck(ch)
    make_chest(ch)
    make_hole(ch)
    make_coil(ch)
    make_tail(ch)
    make_arms(ch)
    make_head(ch)
    zs = [v.z for p in ch.pieces.values() for v in p.verts]
    print("OK rift_leviathan from %.1f to %.1f" % (min(zs), max(zs)))
    # exactly as high and as deep as agreed, so that rig.build does not scale
    max((v for p in ch.pieces.values() for v in p.verts), key=lambda v: v.z).z = HIGH
    for piece in ch.pieces.values():
        for v in piece.verts:
            v.z = min(HIGH, max(LOW, v.z))
    # the head and the claws are seen from near by, the coil from far away
    ch.texel = {n: 1.7 if n in ("Head", "Jaw", "LeftJaw", "RightJaw") else 0.62 if n.startswith("Coil") else 1.15 if n.endswith("Forearm") else 1.0
                for n in ch.pieces}

    def pts(names):
        return [sum((p.verts[i] for i in f), V()) / len(f) for n, p in ch.pieces.items() if n in names for f in p.faces]

    ch.spills = [(pts(("Torso_Rift", "Neck_Rift", "Coil_Rift", "Tail_Rift")), 5.0, 0xb83cff, 0.6), (pts(("Core",)), 10, 0xff5cf0, 0.75),
                 (pts(("Head_Rift",)), 4.0, 0xc04cff, 0.7), (pts(("Eyes",)), 2.0, 0xff8cf6, 0.6)]
    rig.build(ch, specs())
