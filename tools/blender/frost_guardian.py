"""Frost Guardian: gaunt, hunched knight of ice in old armour, antlered, one arm grown into a blade."""
import math
import random

import bmesh
from mathutils import Vector as V

import geo
import rig

HEIGHT = 70
SHOULDER = V((10.4, -3.0, 47.0))
HEAD = V((0, -12.0, 49.4))
HEAD_SCALE = 1.12

# the body under the armour, from the hips to the neck: z, y of the centre, half width, half depth
BODY = ((27.5, 2.2, 4.2, 3.2), (31.0, 2.8, 3.0, 2.5), (34.5, 2.4, 3.3, 2.8), (38.5, 0.8, 5.8, 4.4),
        (42.5, -1.4, 8.0, 5.6), (46.0, -3.0, 8.6, 5.6), (49.0, -4.2, 6.6, 4.4), (51.5, -5.6, 3.0, 2.6))


def specs():
    steel = dict(a=0x3d4d68, b=0x26334b, grain=0.24, crack=0.8, crack_col=0x0a0f1a, crack_size=0.2, rim=0.04, edge=1.0,
                 edge_col=0xd4ecff, strata=0.3, speckle=0.3, speckle_col=0x9dbcd8, ao=0.9, top=0.35, detail=1.2,
                 frost=0.75, frost_col=0xd6eeff)
    ice = dict(a=0xa9dcf8, b=0x3f8fd0, grain=0.22, crack=0.7, crack_col=0x1c5c9c, crack_size=0.24, edge=0.95,
               edge_col=0xffffff, ao=0.5, top=0.25, strata=0.0)
    return {
        "body": dict(rim=0.2, a=0x27508a, b=0x0e1f45, grain=0.45, crack=0.8, crack_col=0x7fd8ff, edge=0.8,
                     edge_col=0x8cc4f0, strata=0.2, ao=0.85, top=0.25, detail=0.8),
        "steel": steel,
        "dull": dict(steel, a=0x27324a, b=0x1a2438, frost=0.55),
        "bronze": dict(steel, a=0x94713f, b=0x6a5230, edge_col=0xf2dcae, frost=0.4),
        "ice": ice,
        "blade": dict(ice, a=0x5fb4ea, b=0x1f5fae, crack=0.9, crack_col=0xd8f6ff, detail=1.4),
        "edge": dict(ice, a=0xc6eafc, b=0x86c6f0, crack=0.4, detail=1.2),
        "cloak": dict(ice, a=0x5a99d2, b=0x3a70b0, crack_col=0x16386e, crack=0.6, rim=0.05, edge=0.9, ao=0.9, low_col=0xb4e2fb, low_z=30, low_mix=0.8,
                      grain=0.12),
        "antler": dict(ice, a=0xd2ecfa, b=0x6c9cc4, crack_col=0x2f5d88, strata=0.25),
        "tooth": dict(ice, a=0xe8f8ff, b=0x9fd2f0, crack=0.0),
        "light": dict(a=0x9ff4ff, b=0x36c4ff, grain=0.4, ao=0.0, top=0.0, crack=0.6, detail=0.7,
                      crack_col=0xf0ffff, edge_col=0xf0ffff, crack_size=0.35, glow=1.9),
        "eye": dict(a=0xd8ffff, b=0x86f0ff, grain=0.0, ao=0.0, top=0.0, glow=3.0),
        "dark": dict(a=0x0a1226, b=0x03060f, grain=0.3, ao=0.5, top=0.0),
    }


def lerp(a, b, t):
    return a + (b - a) * t


def body(z):
    rows = BODY
    z = max(rows[0][0], min(rows[-1][0], z))
    for a, b in zip(rows, rows[1:]):
        if z <= b[0]:
            t = (z - a[0]) / (b[0] - a[0])
            return [lerp(a[i], b[i], t) for i in (1, 2, 3)]


def skin(deg, z, off=0.0):
    """On the body's surface: 0 degrees is the front, 90 its left."""
    cy, rx, ry = body(z)
    a = math.radians(deg)
    return V((math.sin(a) * (rx + off), cy - math.cos(a) * (ry + off), z))


def shell(piece, fn, nu, nv, thick, kind, inside, trim=None):
    """Armour plate: the curved sheet fn(u, v) (both 0..1) with a thickness toward `inside`;
    `trim` is the kind of its last row."""
    down = [j / nv for j in range(nv + 1)]
    if trim and nv > 1:
        down = [0.88 * j / (nv - 1) for j in range(nv)] + [1.0]
    grid = [[V(fn(i / nu, v)) for i in range(nu + 1)] for v in down]
    inside = V(inside)
    verts, faces = [], []
    for j in range(nv + 1):
        for i in range(nu + 1):
            du = grid[j][min(i + 1, nu)] - grid[j][max(i - 1, 0)]
            dv = grid[min(j + 1, nv)][i] - grid[max(j - 1, 0)][i]
            n = du.cross(dv).normalized()
            if n.dot(grid[j][i] - inside) < 0:
                n = -n
            verts += [grid[j][i], grid[j][i] - n * thick]

    def at(i, j, k):
        return (j * (nu + 1) + i) * 2 + k

    for j in range(nv):
        for i in range(nu):
            faces.append([at(i, j, 0), at(i + 1, j, 0), at(i + 1, j + 1, 0), at(i, j + 1, 0)])
            faces.append([at(i, j, 1), at(i, j + 1, 1), at(i + 1, j + 1, 1), at(i + 1, j, 1)])
    for i in range(nu):
        faces.append([at(i, 0, 0), at(i, 0, 1), at(i + 1, 0, 1), at(i + 1, 0, 0)])
        faces.append([at(i, nv, 0), at(i + 1, nv, 0), at(i + 1, nv, 1), at(i, nv, 1)])
    for j in range(nv):
        faces.append([at(0, j, 0), at(0, j + 1, 0), at(0, j + 1, 1), at(0, j, 1)])
        faces.append([at(nu, j, 0), at(nu, j, 1), at(nu, j + 1, 1), at(nu, j + 1, 0)])
    bm = bmesh.new()
    bv = [bm.verts.new(p) for p in verts]
    for f in faces:
        bm.faces.new([bv[i] for i in f])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    v, f = geo.bm_data(bm)
    bm.free()
    piece.add(v, f, kind)
    if trim:
        first = len(piece.kinds) - len(f) + 2 * nu * (nv - 1)
        piece.kinds[first:first + 2 * nu] = [trim] * (2 * nu)
    return piece


def limb(piece, rows, kind, n=8, seed=0, rough=0.06):
    """Tube through rows of (point, half width, half depth)."""
    rng = random.Random(seed)
    rings = []
    for i, (p, rx, ry) in enumerate(rows):
        d = V(rows[min(i + 1, len(rows) - 1)][0]) - V(rows[max(i - 1, 0)][0])
        rings.append(geo.ring(p, rx, ry, n, d if d.z > 0 else -d, math.pi / n,
                              [1 + rng.uniform(-rough, rough) for _ in range(n)]))
    return geo.loft(piece, rings, kind)


def cuff(piece, a, b, ra, rb, kind, start=-180, stop=180, flare=0.0, nu=8, nv=2, thick=0.45, point=0.0, front=0,
         crest=0.16, bulge=0.0, trim=None):
    """A plate around a limb from a to b, with a crest along the angle `front`, where `point` draws
    the far edge out into a tip."""
    a, b = V(a), V(b)
    d = (b - a).normalized()
    x = V((1, 0, 0))
    x = (x - d * x.dot(d)).normalized()
    y = d.cross(x).normalized()
    if y.y < 0:
        y = -y

    def fn(u, v):
        t = math.radians(lerp(start, stop, u))
        c = max(0.0, math.cos(t - math.radians(front)))
        r = (lerp(ra, rb, v) + flare * v ** 3 + bulge * math.sin(math.pi * v)) * (1 + crest * c ** 8)
        return a.lerp(b, v) + d * point * c ** 3 * v * v + x * math.sin(t) * r - y * math.cos(t) * r

    if stop - start >= 360:
        rings = [[fn(i / nu, j / nv) for i in range(nu)] for j in range(nv + 1)]
        return geo.loft(piece, rings, kind)
    return shell(piece, fn, nu, nv, thick, kind, (a + b) / 2, trim)


def icicle(piece, base, tip, radius, kind="ice", n=5, bend=(0, 0, 0), seed=0, seg=2):
    base, tip = V(base), V(tip)
    return geo.spike(piece, base, base.lerp(tip, 0.5) + V(bend), tip, radius, kind, n=n, seg=seg, seed=seed)


def sheet(piece, path, widths, thick, out, kind, seed=0):
    """A hanging blade of ice: a diamond section along the path that ends in a tip."""
    rng = random.Random(seed)
    path = [V(p) for p in path]
    out = V(out).normalized()
    rings = []
    for i, p in enumerate(path[:-1]):
        d = (path[i + 1] - path[max(i - 1, 0)]).normalized()
        side = d.cross(out).normalized()
        n = side.cross(d).normalized()
        if n.dot(out) < 0:
            n = -n
        w = widths[i] / 2
        ridge = side * w * rng.uniform(-0.3, 0.3)
        rings.append([p - side * w * rng.uniform(0.85, 1.12), p + ridge + n * thick,
                      p + side * w * rng.uniform(0.85, 1.12), p + ridge - n * thick * 0.6])
    rings.append([path[-1]])
    return geo.loft(piece, rings, kind)


def make_torso(ch):
    rng = random.Random(4)
    torso = ch.part("Torso", (0, 1.2, 28.5))
    limb(torso, [((0, cy, z), rx, ry) for z, cy, rx, ry in BODY], "body", n=12, seed=2)
    limb(torso, [((0, -4.0, 49.4), 3.1, 2.8), ((0, -7.4, 50.0), 2.4, 2.3), ((0, -11.0, 50.4), 2.0, 2.0)], "body", n=8)

    # breastplate: two halves torn apart over the heart
    gaps = {1: (1.0, 2.6, 4.0, 3.2, 2.3, 0.4), -1: (0.8, 2.2, 3.5, 4.2, 1.8, 0.4)}
    for side in (1, -1):
        def chest(u, v, side=side):
            z = lerp(36.4 + 2.4 * u, 49.0 - 1.5 * u, v)
            i = min(4, int(v * 5))
            gap = lerp(gaps[side][i], gaps[side][i + 1], v * 5 - i)
            _, rx, _ = body(z)
            deg = lerp(math.degrees(math.asin(min(0.9, gap / rx))), 84, u)
            keel = 1.5 * math.exp(-(deg / 34) ** 2) * math.sin(math.pi * min(1, v * 0.8 + 0.25))
            return skin(side * deg, z, 0.75 + keel)
        shell(torso, chest, 5, 5, 0.6, "steel", (0, -1, 43), "bronze")
        # bronze edge along the neck and a rib plate under it
        shell(torso, lambda u, v, s=side: skin(s * lerp(6, 88, u), lerp(49.5 - 1.6 * u, 48.2 - 1.6 * u, v), 1.5 - 0.3 * v),
              5, 1, 0.7, "bronze", (0, -1, 43))
        shell(torso, lambda u, v, s=side: skin(s * lerp(24, 100, u), lerp(40.2, 35.6 + 1.6 * u, v), 0.3 + 0.5 * v),
              4, 2, 0.5, "dull", (0, 0, 38))
        # backplate
        shell(torso, lambda u, v, s=side: skin(s * lerp(180, 96, u), lerp(49.0, 36.0 + 2 * u, v), 0.7 + 0.5 * (1 - u)),
              4, 3, 0.5, "steel", (0, -1, 43))

    # the frozen heart behind bent ribs of steel
    front = skin(0, 42.0).y
    geo.hull(torso, [(x, front + y, z) for x, z in ((0, 36.8), (3.4, 39.8), (3.9, 43.0), (2.2, 46.8), (-1.9, 46.8),
                                                    (-3.9, 43.6), (-3.3, 39.8)) for y in (-0.35, 1.8)], "dark")
    core = ch.glow("Core", "Torso")
    geo.crystal(core, (0.1, front + 0.4, 44.6), (0.05, -0.3, -1), 7.0, 2.5, "light", sides=6, seed=3)
    geo.crystal(core, (-0.9, front + 0.3, 42.4), (-0.45, -0.4, 1), 4.2, 1.6, "light", sides=5, seed=5)
    geo.crystal(core, (1.0, front + 0.3, 42.4), (0.55, -0.4, 1), 3.5, 1.5, "light", sides=5, seed=8)
    for side in (1, -1):
        for k, z in enumerate((44.6, 42.2, 39.8)):
            z += 0.5 * side
            deg = math.degrees(math.asin(5.2 / (body(z)[1] + 0.6)))
            geo.spike(torso, skin(side * deg, z + 0.4, 0.3), (side * 3.6, front - 3.8, z + 0.6),
                      (side * 1.3, front - 3.0 + 0.3 * k, z - 0.7), 0.6, "dull", n=4, seg=3, seed=k)

    # skirt of lames, belt, and a torn tabard of ice
    for k in range(2):
        z = 32.6 - k * 1.9
        shell(torso, lambda u, v, z=z, k=k: skin(lerp(-130, 130, u), max(27.5, z - 2.6 * v), 0.5 + 0.5 * k + 1.1 * v)
              - V((0, 0, 1.5 * v * max(0, math.cos(math.radians(lerp(-130, 130, u)))) ** 4)),
              8, 1, 0.45, "steel" if k % 2 == 0 else "dull", (0, 2.4, z))
    cuff(torso, (0, 2.2, 29.4), (0, 2.2, 27.8), 5.4, 5.7, "bronze", nu=10, nv=1, crest=0)
    geo.hull(torso, [(0, -4.2, 31.6), (1.8, -3.7, 29.2), (-1.8, -3.7, 29.2), (0, -4.6, 25.4), (0, -5.4, 28.8),
                     (1.0, -2.0, 29.0), (-1.0, -2.0, 29.0)], "bronze")
    for i, (x, w, tip) in enumerate(((0, 3.4, 13.0), (-2.2, 2.6, 17.6), (2.3, 2.7, 15.8))):
        y = -2.6 + 0.4 * abs(x)
        sheet(torso, [(x * 0.7, y, 28.6), (x, y - 0.9, 24), (x * 1.1, y - 0.8, 19.5), (x * 1.1, y - 0.2, tip)],
              [w * 0.9, w, w * 0.7], 0.55, (x * 0.1, -1, 0), "cloak", seed=30 + i)

    # frost spines down the back
    for i, (z, ln) in enumerate(((50.0, 7.5), (46.5, 8.0), (42.0, 6.4), (37.5, 4.6))):
        b = skin(180, z, -0.6)
        icicle(torso, b, b + V((rng.uniform(-0.6, 0.6), ln * 0.85, ln * 0.62)), 1.15, bend=(0, 0.5, -0.4), seed=i)

    light = ch.glow("Torso_Ice", "Torso")
    bvh = _of(torso, "body").bvh()
    for i, path in enumerate(([(0.2, -9, 38.0), (-0.5, -6, 35.4), (0.7, -5, 33.4), (0.2, -5, 31.4)],
                              [(0.2, -9, 37.6), (2.0, -6, 35.6), (2.6, -3, 33.4), (2.4, -2, 31.6)],
                              [(0.0, -9, 37.6), (-2.0, -6, 36.0), (-2.2, -3, 34.2), (-3.2, 0, 32.4)])):
        geo.vein(light, bvh, path, 0.42, "light", seed=60 + i, step=1.2, wander=0.25)


def _of(piece, kind):
    """Only the faces of one kind, as a piece."""
    out = geo.Piece()
    out.verts = piece.verts
    out.faces = [f for f, k in zip(piece.faces, piece.kinds) if k == kind]
    out.kinds = [kind] * len(out.faces)
    return out


def make_cloak(ch):
    """Three layers of hanging ice, on a joint of their own at the nape."""
    rng = random.Random(12)
    cloak = ch.part("Cloak", (0, 1.5, 49.0), "Torso")

    def hang(deg, tip, width, layer, seed):
        a = math.radians(deg)
        x, y = math.sin(a), -math.cos(a)
        top = skin(deg, 48.6, 0.6 + 0.35 * layer)
        pts = [top, V((x * (10.6 + layer * 0.5), 0.4 + y * (7.2 + layer * 0.5), 43.0)),
               V((x * 13.0, 1.8 + y * (9.0 + layer * 0.4), 32.0)), V((x * 15.6, 2.8 + y * 10.8, 20.0)),
               V((x * 18.0, 3.4 + y * 12.6, 8.0))]
        path = [p for p in pts[:4] if p.z > tip + 3]
        a0, b0 = path[-1], pts[min(len(path), 4)]
        t = min(1.0, (a0.z - tip) / max(0.1, a0.z - b0.z))
        end = a0.lerp(b0, t)
        path.append(V((end.x + rng.uniform(-0.6, 0.6), end.y, tip)))
        widths = [width * w for w in (0.7, 1.0, 1.15, 0.9)]
        sheet(cloak, path, widths, 1.25, (x, y, 0), "cloak", seed)

    for i in range(9):
        hang(108 + i * 18, (13.5, 7.5, 10.5, 5.0, 8.6, 4.6, 11.5, 7.0, 15.0)[i], 5.6, 0, 100 + i)
    for i in range(8):
        hang(114 + i * 18.8, (25, 20, 27, 18.5, 23, 19.5, 26, 21)[i], 5.2, 1, 120 + i)
    for i in range(9):
        hang(102 + i * 19.5, (37, 33.5, 36, 31.5, 35, 32, 36.5, 33, 38)[i], 4.8, 2.2, 140 + i)
    # a collar of shards standing up behind the head
    for i, (x, ln, r) in enumerate(((0.4, 8.5, 1.3), (2.8, 7.4, 1.2), (-2.6, 7.0, 1.25), (5.2, 5.8, 1.05), (-5.0, 6.4, 1.1),
                                    (7.2, 4.0, 0.9), (-7.0, 4.4, 0.9))):
        geo.crystal(cloak, (x, 0.2 - abs(x) * 0.25, 48.2), (x * 0.11, 0.55, 1), ln, r, "cloak", seed=160 + i)


def make_head(ch):
    s = HEAD_SCALE

    def P(x, y, z):
        return HEAD + V((x, y, z)) * s

    def H(piece, pts, kind, side=1):
        geo.hull(piece, [P(x * side, y, z) for x, y, z in pts], kind)

    def both(pts):
        return pts + [(-x, y, z) for x, y, z in pts if x]

    head = ch.part("Head", P(0, 2.6, -0.4), "Torso")
    jaw = ch.part("Jaw", P(0, 0.4, -1.6), "Head")
    eyes = ch.glow("Eyes", "Head")
    H(head, both([(2.5, -2.3, 2.5), (3.0, 0.4, 2.2), (2.2, 3.0, 1.8), (1.4, -1.2, 4.1), (1.2, 1.8, 4.1),
                  (0, -3.0, 3.0), (0, 0.2, 4.8), (0, 3.5, 1.8), (2.9, -0.8, 0.4), (2.7, 2.4, -1.2),
                  (1.7, 3.3, -1.6), (0, 3.6, -0.8)]), "steel")
    H(head, both([(2.4, -2.4, 2.0), (2.2, -2.5, -0.6), (1.6, -2.7, -2.2), (2.3, 1.2, -2.4), (2.4, 1.2, 1.8),
                  (1.4, -2.9, -0.2)]), "dark")
    for side in (1, -1):
        # brow: low at the nose, sweeping up past the temple into a point
        H(head, [(0.0, -4.5, 0.55), (0.0, -4.1, 2.1), (1.7, -4.2, 1.45), (1.6, -3.5, 2.8), (3.3, -2.6, 2.5),
                 (3.2, -2.1, 3.5), (3.9, 0.4, 3.8), (3.2, 0.2, 2.6), (0.1, -2.4, 1.2), (2.8, -1.4, 2.3)], "steel", side)
        # cheek guard, drawn down into a fang beside the mouth
        H(head, [(1.15, -4.0, -1.1), (2.75, -3.1, 0.2), (3.3, -1.0, 1.0), (3.4, 1.2, 0.8), (3.2, 1.2, -1.6),
                 (2.9, -1.6, -2.3), (1.7, -3.7, -2.0), (2.2, -3.0, -4.4), (1.3, -3.2, -0.9), (2.5, -1.8, -2.6)],
          "dull", side)
        H(eyes, [(0.45, -4.05, -0.35), (1.6, -4.05, 0.85), (3.1, -2.95, 1.75), (2.2, -3.75, 0.0),
                 (0.5, -2.6, 0.05), (1.5, -2.6, 0.75), (2.9, -2.0, 1.7), (2.0, -2.6, 0.1)], "eye", side)
    H(head, both([(0, -4.9, 0.4), (0.55, -4.0, -0.2), (0, -5.2, -1.7), (0.5, -4.2, 1.9), (0, -4.7, 2.6),
                  (0, -3.0, -0.6), (0, -3.0, 2.0)]), "bronze")
    H(head, both([(1.6, -3.7, -1.3), (1.5, -3.5, -2.2), (0, -4.2, -1.4), (0, -4.0, -2.1), (1.6, -1.6, -1.4),
                  (1.5, -1.6, -2.2)]), "dull")

    H(jaw, both([(1.7, -3.5, -4.0), (1.2, -3.9, -5.4), (0, -4.5, -5.0), (0, -4.0, -3.9), (2.4, -1.6, -4.0),
                 (2.2, -1.4, -5.4), (1.4, -0.4, -5.3)]), "dull")
    for side in (1, -1):
        H(jaw, [(2.5, 0.8, -1.2), (1.9, 0.8, -1.4), (2.6, 0.6, -3.4), (2.4, -2.2, -4.0), (1.7, -2.2, -4.0),
                (2.3, -2.0, -5.2), (1.7, 0.4, -4.4)], "dull", side)
    H(jaw, both([(1.7, -2.9, -4.05), (1.8, 0.6, -3.2), (1.6, -2.8, -4.8), (1.6, 0.4, -4.4)]), "dark")
    for side in (1, -1):
        for x, ln, r in ((0.4, 0.9, 0.26), (1.05, 1.35, 0.32)):
            icicle(head, P(side * x, -3.75, -1.9), P(side * x, -3.95, -2.1 - ln), r * s, "tooth", n=4)
            icicle(jaw, P(side * (x + 0.25), -3.55, -4.3), P(side * (x + 0.3), -3.7, -3.95 + ln * 0.8), r * s, "tooth", n=4)
    # beard of icicles
    for i, (x, y, ln, r) in enumerate(((0, -4.0, 4.4, 0.62), (0.75, -3.8, 3.2, 0.55), (-0.8, -3.8, 3.6, 0.55),
                                       (1.45, -3.1, 2.6, 0.5), (-1.45, -3.1, 2.2, 0.5), (1.9, -2.0, 1.8, 0.45),
                                       (-1.9, -2.0, 2.0, 0.45))):
        icicle(jaw, P(x, y, -4.7), P(x * 1.15, y - 0.35, -4.9 - ln), r * s, "ice", n=5, bend=(0, -0.35, 0), seed=i)

    # crown: a bronze band with icicles standing on it
    shell(head, lambda u, v: P(math.sin(math.radians(lerp(-165, 165, u))) * (3.1 - 0.35 * v),
                               0.2 - math.cos(math.radians(lerp(-165, 165, u))) * (3.75 - 0.5 * v),
                               2.75 + 1.0 * v), 10, 1, 0.5, "bronze", P(0, 0.2, 3))
    for i, (deg, ln) in enumerate(((0, 4.6), (30, 3.0), (-30, 3.3), (62, 2.3), (-62, 2.0), (128, 2.6), (-128, 2.4),
                                   (180, 3.4))):
        a = math.radians(deg)
        b = V((math.sin(a) * 2.6, 0.2 - math.cos(a) * 3.1, 3.2))
        tip = b + V((math.sin(a) * 0.5, -math.cos(a) * 0.6, 1)).normalized() * ln
        icicle(head, P(*b), P(*tip), 0.62 * s, "ice", n=5, seed=20 + i)

    # antlers
    for side in (1, -1):
        k = 1.0 if side > 0 else 0.94
        beam = [(2.2, 0.9, 3.0), (5.6, 3.0, 4.4), (9.6, 3.8, 6.8), (12.4, 2.8, 10.4), (13.0, 0.6, 14.4), (11.2, -2.0, 18.2)]
        beam = [(x * k, y, 3.0 + (z - 3.0) * k) for x, y, z in beam]
        geo.tube(head, [P(side * x, y, z) for x, y, z in beam], [1.6, 1.45, 1.3, 1.05, 0.7, 0], 6, "antler",
                 tip=True, jitter=0.1, seed=6 + side)
        for i, (at, d, ln, r) in enumerate(((0, (0.6, -1.0, 0.75), 6.0, 0.85), (1, (0.0, -0.4, 1.0), 7.6, 0.9),
                                            (2, (1.0, -0.2, 0.4), 5.6, 0.8), (3, (1.0, 0.2, 0.7), 5.0, 0.7),
                                            (2, (-0.3, -0.3, 1.0), 7.0, 0.75), (4, (0.7, 0.5, 1.0), 3.4, 0.45),
                                            (3, (-0.6, 0.2, 1.0), 4.4, 0.55))):
            b = V(beam[at]).lerp(V(beam[at + 1]), 0.35)
            d = V(d).normalized()
            tip = b + d * ln * k
            mid = b.lerp(tip, 0.55) + V((0.35, 0.1, -0.45))
            geo.spike(head, P(side * b.x, b.y, b.z), P(side * mid.x, mid.y, mid.z), P(side * tip.x, tip.y, tip.z),
                      r * s, "antler", n=5, seg=3, seed=i)
        # icicles under the beams
        for i, (at, ln) in enumerate(((0.6, 1.7), (1.5, 2.3), (2.3, 1.6))):
            j = int(at)
            b = V(beam[j]).lerp(V(beam[j + 1]), at - j)
            icicle(head, P(side * b.x, b.y, b.z - 0.5), P(side * b.x, b.y, b.z - 0.9 - ln), 0.36, "ice", n=4, seed=i)


def make_arms(ch):
    for side, name in ((1, "Left"), (-1, "Right")):
        S = V((SHOULDER.x * side, SHOULDER.y, SHOULDER.z))
        elbow = V((side * 15.6, 0.6, 34.6))
        wrist = V((side * 17.4, -5.0, 24.0))
        arm = ch.part(name + "Arm", S, "Torso")
        limb(arm, [(S + V((-side * 2.4, 0, 0.6)), 2.6, 2.6), (S + V((side * 1.2, 0, -0.6)), 3.1, 3.0),
                   (S.lerp(elbow, 0.5), 2.5, 2.5), (S.lerp(elbow, 0.85), 1.9, 2.0), (elbow, 2.1, 2.1),
                   (elbow + V((side * 0.2, -0.4, -1.4)), 1.5, 1.5)], "body", n=8, seed=20 + side)
        cuff(arm, S.lerp(elbow, 0.36), S.lerp(elbow, 0.82), 2.7, 2.3, "dull", -130, 130, flare=0.6, point=2.0,
             nv=3, front=side * 90, trim="bronze")

        # shoulder: three lames, each drawn out into a point and lifting away from the arm
        for k, (p0, p1, r, reach) in enumerate(((50, 104, 0.80, 1.8), (22, 76, 0.93, 3.0), (-42, 52, 1.06, 5.4))):
            def lame(u, v, p0=p0, p1=p1, r=r, reach=reach):
                phi = lerp(-90, 90, u)
                c = math.cos(math.radians(phi))
                psi = math.radians(lerp(p0, p1, v))
                q = r + 0.10 * v ** 2
                tip = reach * c ** 5 * v ** 2
                wide = 0.5 + 0.5 * c if psi > 0 else 1.0
                return S + V((side * (0.4 + math.sin(psi) * 6.0 * q * wide + tip),
                              math.sin(math.radians(phi)) * 5.6 * q * (0.55 + 0.45 * math.sin(math.pi * (0.25 + 0.6 * v))),
                              math.cos(psi) * (0.35 + 0.65 * c) * 5.2 * q - 0.3 - 1.4 * (1 - c) + tip * 0.7))
            shell(arm, lame, 10, 4, 0.55, "steel" if k != 1 else "dull", S, "bronze" if k == 2 else None)
        if side > 0:
            for k, (y, ln) in enumerate(((-1.4, 5.0), (1.8, 6.2))):
                b = S + V((3.2, y, 4.6))
                icicle(arm, b, b + V((2.2, y * 0.3, ln)), 1.1, "antler", bend=(0.8, 0, -0.3), seed=k)
            for i, (y, ln) in enumerate(((-3.6, 2.6), (-1.2, 3.6), (1.4, 3.0), (3.6, 2.2))):
                b = S + V((7.6 - abs(y) * 0.5, y, 2.6 - abs(y) * 0.3))
                icicle(arm, b, b + V((0.5, 0, -ln)), 0.5, seed=i)
        else:
            for i, (d, ln, r) in enumerate((((-0.9, 0.35, 0.75), 8.4, 1.6), ((-0.35, 0.6, 1), 6.2, 1.3),
                                            ((-1, -0.35, 0.35), 5.6, 1.2), ((-1, 0.9, 0.1), 5.0, 1.0),
                                            ((-0.75, -0.7, 0.8), 4.2, 0.9))):
                geo.crystal(arm, S + V((-2.4, 0.4, 2.2)) + V(d) * 1.4, d, ln, r, "ice", seed=40 + i)

        fore = ch.part(name + "Forearm", elbow, name + "Arm")
        limb(fore, [(elbow + V((0, 0.2, 0.8)), 1.7, 1.7), (elbow, 2.1, 2.1), (elbow.lerp(wrist, 0.3), 2.3, 2.4),
                    (elbow.lerp(wrist, 0.8), 1.6, 1.7), (wrist, 1.5, 1.6)], "body", n=8, seed=24 + side)
        # elbow cop with a spike behind
        geo.hull(fore, [elbow + V((side * x, y, z)) for x, y, z in ((2.6, -1.6, 1.8), (2.9, 1.0, 2.2), (2.9, 0.6, -2.0),
                                                                   (2.4, -1.8, -1.4), (0.4, 2.9, 1.8), (0.6, 2.9, -1.8),
                                                                   (3.6, 0.2, 0.2), (1.8, 3.4, 0.2), (0.5, 0.5, 0))], "bronze")
        icicle(fore, elbow + V((side * 1.6, 2.4, 0.3)), elbow + V((side * 3.4, 7.2, 2.2)), 1.0, "ice", bend=(0, 0.3, -0.7))
        cuff(fore, wrist.lerp(elbow, 0.12), wrist.lerp(elbow, 0.74), 1.9, 2.3, "steel", -150, 150, flare=1.1,
             nv=3, bulge=0.5, point=2.6, front=side * 70, trim="bronze")
        for i, (t, ln) in enumerate(((0.66, 2.0), (0.48, 2.8), (0.3, 2.0))):
            b = wrist.lerp(elbow, t) + V((side * 0.4, 2.2, 0))
            icicle(fore, b, b + V((side * 0.3, 0.9, -ln - 0.6)), 0.42, seed=i)
        if side > 0:
            make_hand(fore, wrist)
        else:
            make_blade(ch, fore, wrist, elbow)


def make_hand(fore, wrist):
    cuff(fore, wrist + V((0, 0, 1.6)), wrist + V((0.1, -0.5, -1.2)), 1.7, 2.6, "dull", nu=8, nv=1)
    palm = wrist + V((0.2, -0.8, -2.4))
    geo.hull(fore, [palm + V(p) for p in ((-2.0, -1.0, 1.4), (2.0, -1.0, 1.4), (2.0, 1.0, 1.4), (-2.0, 1.0, 1.4),
                                         (-2.2, -1.3, -1.4), (2.3, -1.3, -1.4), (2.2, 0.7, -1.6), (-2.1, 0.7, -1.6),
                                         (0, -1.8, 0.2))], "steel")
    for k in range(4):
        x = -1.8 + k * 1.25
        a = palm + V((x, -0.5, -1.2))
        b = a + V((0.25 * (k - 1.5), -1.5, -2.2 + 0.2 * abs(k - 1.5)))
        geo.tube(fore, [a, b], [0.72, 0.62], 5, "dull", tip=False, seed=k)
        c = b + V((0.15 * (k - 1.5), 0.6, -5.4 + 0.8 * abs(k - 1.4)))
        geo.spike(fore, b + V((0, 0.1, 0.4)), b.lerp(c, 0.45) + V((0, -1.1, 0)), c, 0.66, "ice", n=5, seg=3, seed=k)
    a = palm + V((-1.9, -0.8, 0.2))
    b = a + V((-1.7, -1.4, -1.5))
    geo.tube(fore, [a, b], [0.75, 0.62], 5, "dull", tip=False)
    geo.spike(fore, b + V((0.1, 0.1, 0.3)), b + V((-0.5, -1.0, -1.6)), b + V((0.5, -0.6, -4.0)), 0.62, "ice", n=5)


def make_blade(ch, fore, wrist, elbow):
    """A cleaver of ice, longer than the arm it grew from; its edge looks forward and outward."""
    tip = V((-21.5, -12.5, 2.6))
    root = wrist.lerp(elbow, 0.2)
    d = (tip - root).normalized()
    turn = math.radians(32)
    w = V((-math.cos(turn), -math.sin(turn), 0))
    w = (w - d * w.dot(d)).normalized()
    n = d.cross(w).normalized()
    L = (tip - root).length
    # along the blade: edge (with how far its teeth point back), start of the bevel, back, half thickness
    rows = ((0.00, 1.8, 0.00, 0.9, -1.8, 1.7), (0.12, 2.8, 0.00, 1.4, -2.7, 1.9), (0.20, 8.2, -0.10, 2.2, -2.9, 1.7),
            (0.31, 5.4, 0.00, 2.4, -2.6, 1.5), (0.43, 7.4, -0.035, 2.5, -2.9, 1.4), (0.47, 5.2, 0.01, 2.4, -2.4, 1.3),
            (0.62, 7.0, -0.03, 2.4, -2.5, 1.2), (0.66, 5.0, 0.01, 2.2, -2.2, 1.1), (0.80, 5.8, -0.02, 1.8, -1.9, 0.9),
            (0.84, 4.1, 0.01, 1.5, -1.6, 0.8))

    def at(t, x, y):
        return root + d * (L * t) + w * x + n * y

    geo.loft(fore, [[at(t, m, h), at(t, b * 0.55, h * 0.9), at(t, b, 0), at(t, b * 0.55, -h * 0.9), at(t, m, -h)]
                    for t, f, lag, m, b, h in rows] + [[at(0.99, 0.6, 0)]], "blade")
    geo.loft(fore, [[at(t + lag, f, 0), at(t, m - 0.3, h * 0.98), at(t, m - 0.3, -h * 0.98)]
                    for t, f, lag, m, b, h in rows] + [[at(1.0, 1.2, 0)]], "edge")
    # barbs on the back of the blade and ice climbing the arm
    for i, (t, ln, r) in enumerate(((0.2, 5.0, 1.0), (0.4, 3.6, 0.8), (0.6, 2.6, 0.62))):
        b = at(t, -2.0, 0)
        geo.spike(fore, b, b - w * ln * 0.6 + d * 0.4, b - w * ln - d * ln * 0.8, r, "ice", n=5, seg=3, seed=i)
    for i, (t, x, y, ln, r) in enumerate(((0.05, 1.4, 1.0, 6.4, 1.0), (0.02, -1.0, 1.5, 5.0, 0.9),
                                          (0.04, 0.6, -1.6, 5.6, 0.95), (0.08, 2.4, -0.4, 4.6, 0.8),
                                          (0.06, -1.9, -0.6, 4.2, 0.8))):
        geo.crystal(fore, at(t, x, y), -d + (w * x + n * y) * 0.16, ln, r, "ice", seed=70 + i)
    # cold light in the fuller, on both faces
    light = ch.glow("RightForearm_Ice", "RightForearm")
    line = ((0.10, 0.2, 0.4), (0.21, 0.7, 0.95), (0.32, 0.1, 0.5), (0.44, 0.8, 0.9), (0.57, 0.1, 0.45), (0.69, 0.6, 0.6),
            (0.84, 0.0, 0.1))

    def depth(t):
        for a, b in zip(rows, rows[1:]):
            if t <= b[0]:
                return lerp(a[5], b[5], (t - a[0]) / (b[0] - a[0]))

    for s in (1, -1):
        for (t0, x0, h0), (t1, x1, h1) in zip(line, line[1:]):
            e0, e1 = depth(t0) * 0.95, depth(t1) * 0.95
            geo.hull(light, [at(t0, x0 - h0, s * (e0 - 0.3)), at(t0, x0 + h0, s * (e0 - 0.3)), at(t0, x0, s * (e0 + 0.22)),
                             at(t1, x1 - h1, s * (e1 - 0.3)), at(t1, x1 + h1, s * (e1 - 0.3)), at(t1, x1, s * (e1 + 0.22))],
                     "light")


def make_legs(ch):
    for side, name in ((1, "Left"), (-1, "Right")):
        step = -1.3 if side > 0 else 0.7
        hip = V((side * 3.8, 2.2, 28.0))
        knee = V((side * 7.8, -3.4 + step, 16.8))
        ankle = V((side * 9.4, 2.4 + step, 4.2))
        leg = ch.part(name + "Leg", hip, "Torso")
        limb(leg, [(hip + V((-side * 0.4, 0, 1.2)), 2.6, 2.8), (hip + V((side * 0.3, 0, -1.6)), 3.1, 3.3),
                   (hip.lerp(knee, 0.55), 2.5, 2.7), (knee + V((0, 0.4, 1.0)), 1.9, 2.0), (knee, 2.0, 2.1),
                   (knee.lerp(ankle, 0.35), 2.0, 2.4), (ankle + V((0, 0, 1)), 1.3, 1.5), (ankle, 1.3, 1.5)],
             "body", n=8, seed=30 + side)
        # tasset, thigh plate, greave
        cuff(leg, hip + V((side * 0.9, 0, 0.8)), hip.lerp(knee, 0.42) + V((side * 0.9, 0, 0)), 3.6, 4.6, "steel",
             side * 80 - 80, side * 80 + 80, flare=1.2, nu=6, point=3.4, front=side * 70, trim="bronze")
        geo.hull(leg, [hip + V((side * x, y, z)) for x, y, z in ((1.5, -1.6, 1.0), (1.5, 1.6, 1.0), (1.5, 0, -1.6), (4.9, -0.9, 0.4),
                                                                (4.9, 0.9, 0.4), (4.9, 0, -1.0), (5.5, 0, 0))], "bronze")
        for i, (x, y, ln) in enumerate(((4.6, -1.7, 2.4), (5.0, -0.6, 3.2), (4.3, 1.6, 2.2))):
            b = hip.lerp(knee, 0.42) + V((side * (0.9 + x * 0.93), y * 0.9, 1.3 - 0.25 * abs(y)))
            icicle(leg, b, b + V((side * 0.3, 0, -ln - 1.2)), 0.42, seed=i)
        cuff(leg, hip.lerp(knee, 0.34), hip.lerp(knee, 0.9), 2.9, 2.3, "dull", -100, 100, nu=6, bulge=0.3)
        cuff(leg, knee + V((0, 0.1, -1.4)), ankle + V((0, -0.2, 0.2)), 2.2, 1.2, "steel", -145, 145, flare=1.4, nu=8, nv=4,
             bulge=1.0, point=1.2, trim="bronze")
        geo.hull(leg, [knee + V((side * x, y, z)) for x, y, z in ((0, -3.6, 0.4), (2.4, -1.4, 0.8), (-2.2, -1.4, 0.8),
                                                                 (1.6, -2.0, 2.4), (-1.4, -2.0, 2.4), (0, -2.6, 3.4),
                                                                 (1.4, -2.0, -2.2), (-1.2, -2.0, -2.2), (0, -2.8, -2.8),
                                                                 (2.6, 1.0, 0), (-2.2, 0.8, 0))], "bronze")
        icicle(leg, knee + V((0, -2.6, 1.2)), knee + V((side * 0.6, -6.0, 4.6)), 0.95, "ice", bend=(0, -0.8, -0.6))
        # pointed iron shoe
        foot = V((ankle.x, ankle.y, 0))
        geo.hull(leg, [foot + V((side * x, y, z)) for x, y, z in ((-1.6, 1.8, 0), (1.7, 1.8, 0), (-1.3, 1.6, 3.6),
                                                                 (1.4, 1.6, 3.6), (-2.1, -2.6, 0), (2.4, -2.6, 0),
                                                                 (-1.3, -1.2, 4.0), (1.4, -1.2, 4.0), (0.1, 2.6, 1.2))], "dull")
        for k, (y0, y1, w, h) in enumerate(((-0.6, -4.2, 2.3, 3.2), (-2.6, -6.4, 2.1, 2.4), (-4.4, -9.0, 1.7, 1.6))):
            geo.hull(leg, [foot + V((side * x, y, z)) for x, y, z in ((-w, y0, 0), (w, y0, 0), (-w * 0.6, y0, h * 0.8),
                                                                     (w * 0.6, y0, h * 0.8), (0, y0 - 0.2, h),
                                                                     (-w * (0.9 if k < 2 else 0.35), lerp(y0, y1, 0.75), 0),
                                                                     (w * (0.9 if k < 2 else 0.35), lerp(y0, y1, 0.75), 0),
                                                                     (0, y1, 0), (0, y1 + 0.3, 0.35 + (2 - k) * 0.4))],
                     ("dull", "steel", "dull")[k])
        icicle(leg, foot + V((side * 1.2, 1.6, 3.0)), foot + V((side * 2.2, 5.0, 5.6)), 0.7, "ice", n=4)
        light = ch.glow(name + "Leg_Ice", name + "Leg")
        bvh = _of(leg, "body").bvh()
        geo.vein(light, bvh, [hip + V((-side * 4, -1.5, -4)), hip.lerp(knee, 0.6) + V((-side * 4, -1.0, 0)),
                              knee + V((-side * 3, 0, 2))], 0.36, "light", seed=80 + side, step=1.2, wander=0.4)


def main():
    ch = rig.Character("frost_guardian", HEIGHT, 1024)
    make_torso(ch)
    make_cloak(ch)
    make_head(ch)
    make_arms(ch)
    make_legs(ch)

    def pts(names):
        return [sum((p.verts[i] for i in f), V()) / len(f) for n, p in ch.pieces.items() if n in names for f in p.faces]

    ch.spills = [(pts(("Core",)), 4.2, 0x3fd0ff, 0.8), (pts(("Eyes",)), 1.3, 0x7feaff, 0.7),
                 (pts([n for n in ch.pieces if n.endswith("_Ice")]), 1.4, 0x3cc8ff, 0.6)]
    rig.build(ch, specs())
