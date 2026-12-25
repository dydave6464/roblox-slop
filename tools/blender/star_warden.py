"""Star Warden: a legless guard of night-blue and white-gold plates, floating round a caged star, with
a broken halo, six hanging swords and a mask of many eyes."""
import math
import random

import bmesh
from mathutils import Matrix, Vector as V

import geo
import rig
import shade
from frost_guardian import cuff, lerp, limb, shell

HEIGHT = 90
STAR = V((0, -3.6, 53.0))
HEAD = V((0, -7.2, 75.0))
HALO = V((0, 5.0, 77.0))

# the trunk: z, y of the centre, half width, half depth
TRUNK = ((34.0, 2.2, 2.6, 2.2), (39.0, 1.8, 4.3, 3.5), (45.0, 0.8, 7.4, 5.7), (52.0, 0.0, 10.8, 7.4), (58.0, -0.4, 12.6, 7.6),
         (63.0, 0.0, 10.8, 6.4), (66.5, 0.0, 5.2, 4.2))


def specs():
    night = dict(a=0x2b4094, b=0x0f1942, grain=0.3, crack=0.75, crack_col=0x04060f, crack_size=0.2, rim=0.08, edge=0.9,
                 edge_col=0x8fa6e0, strata=0.2, speckle=0.3, speckle_col=0xb8c8f4, ao=0.9, top=0.3)
    ivory = dict(a=0xf2e9d6, b=0xb7a98e, grain=0.25, crack=0.9, crack_col=0x2c2418, crack_size=0.24, rim=0.0, edge=0.5,
                 edge_col=0xffffff, strata=0.15, ao=0.85, top=0.25, low_col=0x7c7a90, low_z=50, low_mix=0.5)
    return {
        "night": night,
        "void": dict(night, a=0x141b3c, b=0x070a1a, edge=0.5, speckle=0.2),
        "ivory": ivory,
        "gold": dict(a=0xd9a243, b=0x7a4f1c, grain=0.35, crack=0.6, crack_col=0x1c1006, crack_size=0.3, rim=0.0, edge=0.95,
                     edge_col=0xffe9a8, ao=0.85, top=0.3, detail=0.8),
        # nearly one colour each, for Roblox shows Neon as exactly one
        "star": dict(a=0xffe9b0, b=0xffdf98, grain=0.05, ao=0.0, top=0.0, glow=1.7),
        "cold": dict(a=0xaee2ff, b=0x9ad8ff, grain=0.05, ao=0.0, top=0.0, glow=1.6),
    }


def trunk(deg, z, off=0.0):
    z = max(TRUNK[0][0], min(TRUNK[-1][0], z))
    for a, b in zip(TRUNK, TRUNK[1:]):
        if z <= b[0]:
            t = (z - a[0]) / (b[0] - a[0])
            cy, rx, ry = (lerp(a[i], b[i], t) for i in (1, 2, 3))
            break
    r = math.radians(deg)
    return V((math.sin(r) * (rx + off), cy - math.cos(r) * (ry + off), z))


def tilted(center, tilt=0.0, roll=0.0, yaw=0.0):
    """Two axes of a circle: upright and facing the front, then tilted back, rolled and turned."""
    m = (Matrix.Rotation(math.radians(yaw), 3, "Z") @ Matrix.Rotation(math.radians(tilt), 3, "X")
         @ Matrix.Rotation(math.radians(roll), 3, "Y"))
    return V(center), m @ V((1, 0, 0)), m @ V((0, 0, 1))


def hoop(piece, frame, R, wide, deep, a0, a1, kind, n=None, torn=0.0, seed=0):
    """A flat bar bent into an arc from a0 to a1 degrees (0 is its right, 90 its top); torn ends."""
    rng = random.Random(seed)
    c, x, z = frame
    y = x.cross(z).normalized()
    whole = abs(a1 - a0) >= 360
    n = n or max(3, int(abs(a1 - a0) / 15))
    rings = []
    for i in range(n if whole else n + 1):
        a = math.radians(lerp(a0, a1, i / n))
        o = x * math.cos(a) + z * math.sin(a)
        w = wide * (1 if whole or 0 < i < n else 1 - torn * rng.uniform(0.3, 0.9))
        along = (z * math.cos(a) - x * math.sin(a)) * (0 if whole or 0 < i < n else torn * R * 0.05 * (-1 if i == 0 else 1))
        p = c + o * R
        rings.append([p + o * w + along, p + y * deep, p - o * w - along * 0.6, p - y * deep])
    if not whole:
        return geo.loft(piece, rings, kind)
    verts = [q for r in rings for q in r]
    faces = [[i * 4 + k, i * 4 + (k + 1) % 4, ((i + 1) % n) * 4 + (k + 1) % 4, ((i + 1) % n) * 4 + k] for i in range(n) for k in range(4)]
    return solid(piece, verts, faces, kind)


def solid(piece, verts, faces, kind):
    bm = bmesh.new()
    bv = [bm.verts.new(p) for p in verts]
    for f in faces:
        bm.faces.new([bv[i] for i in f])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    v, f = geo.bm_data(bm)
    bm.free()
    return piece.add(v, f, kind)


def on_hoop(frame, R, deg):
    c, x, z = frame
    a = math.radians(deg)
    o = x * math.cos(a) + z * math.sin(a)
    return c + o * R, o


def star4(piece, c, out, up, R, r, thick, kind, stretch=1.0):
    """The four-pointed star that all the star wings carry."""
    c, out = V(c), V(out).normalized()
    up = (V(up) - out * V(up).dot(out)).normalized()
    side = out.cross(up)
    ring = []
    for i in range(8):
        a = math.pi / 4 * i
        q = r if i % 2 else (R * stretch if i in (0, 4) else R)
        ring.append(c + up * math.cos(a) * q + side * math.sin(a) * q)
    verts = ring + [c + out * thick, c - out * thick]
    return solid(piece, verts, [[i, (i + 1) % 8, k] for i in range(8) for k in (8, 9)], kind)


def dart(piece, base, tip, radius, kind, n=4, bend=(0, 0, 0), seg=2, seed=0, flat=1.0):
    base, tip = V(base), V(tip)
    return geo.spike(piece, base, base.lerp(tip, 0.5) + V(bend), tip, radius, kind, n=n, seg=seg, seed=seed, flat=flat)


def planet(piece, c, r, tilt, ring=True):
    v, f = geo.icosphere(c, r, 1 if r < 1.3 else 2)
    piece.add(v, f, "night")
    if ring:
        hoop(piece, tilted(c, 90 + tilt, 0, tilt), r * 1.7, r * 0.22, r * 0.16, 0, 360, "gold", n=12)
        dart(piece, V(c) - V((0, 0, r * 1.6)), V(c) + V((0, 0, r * 2.0)), r * 0.2, "gold", seg=1)


def make_trunk(ch):
    torso = ch.part("Torso", (0, 1.8, 40))
    # spine and the dark inside of the back
    limb(torso, [((0, 3.6, 35), 1.5, 1.5), ((0, 4.4, 45), 2.0, 1.8), ((0, 5.0, 54), 2.3, 1.8), ((0, 4.0, 62), 2.4, 2.2), ((0, 1.6, 66), 2.0, 2.0)], "gold", n=8, seed=3)
    # neck: dark, ringed and guarded by blades that point at the jaw
    limb(torso, [((0, 1.8, 63.5), 3.2, 2.8), ((0, -0.6, 67.5), 2.3, 2.3), ((0, -2.8, 70.5), 2.0, 2.1), ((0, -4.8, 74.0), 2.2, 2.2)], "void", n=8, seed=3)
    for p, R in (((0, -0.4, 67.2), 2.9), ((0, -1.9, 69.3), 2.7), ((0, -3.3, 71.3), 2.6)):
        hoop(torso, tilted(p, 90 - 34), R, 0.45, 0.6, 0, 360, "gold", n=10)
    for side in (1, -1):
        for x, y, z, tx, ty, tz, kind in ((3.0, -4.6, 64.6, 2.3, -7.4, 70.6, "gold"), (5.2, -3.4, 64.4, 4.6, -5.6, 72.6, "night")):
            dart(torso, (side * x, y, z), (side * tx, ty, tz), 1.35, kind, bend=(side * 1.0, 0.4, 0), flat=0.45, seed=3)
    shell(torso, lambda u, v: trunk(lerp(74, 286, u), lerp(41.5, 64, v), -0.9), 10, 5, 0.5, "void", (0, -2, 53))
    for side in (1, -1):
        # back: two ivory halves with a dark seam, night-blue flanks that stop short of the star
        shell(torso, lambda u, v, s=side: trunk(s * lerp(174, 122, u), lerp(65, 43 + 5 * u, v), 0.9 + 0.7 * (1 - u)), 4, 4, 0.7, "ivory",
              (0, -1, 54), "gold")
        shell(torso, lambda u, v, s=side: trunk(s * lerp(132, 58 + 8 * math.sin(v * 9), u), lerp(57.5, 44 + 2.5 * u, v), 0.4 + 0.6 * v), 4, 3, 0.7,
              "night", (0, 0, 52), "gold")
        # breast plates over the star, cut to a point toward the middle
        shell(torso, lambda u, v, s=side: trunk(s * lerp(9, 104, u), lerp(65.4, 62.2 - 6.6 * math.sin(math.pi / 2 * min(1, u * 1.5)) + 0.8 * u, v),
                                                0.8 + 1.5 * v * (1 - u * 0.6)), 6, 3, 0.8, "ivory", (0, -1, 58), "gold")
        # a second plate of night over it, and one on each shoulder blade
        shell(torso, lambda u, v, s=side: trunk(s * lerp(36, 112, u), lerp(65.6, 63.6 - 4.4 * math.sin(math.pi * min(1, u * 0.95 + 0.05)), v), 2.0 + 1.3 * v), 5, 2, 0.6,
              "night", (0, -1, 58), "gold")
        shell(torso, lambda u, v, s=side: trunk(s * lerp(168, 118, u), lerp(65.6, 53.0 + 7.5 * u ** 1.5, v), 1.9 + 1.0 * v * (1 - u * 0.5)), 4, 3, 0.6,
              "night", (0, -1, 58), "gold")
        # ribs of gold that reach round the cage
        for k, z in enumerate((55.2, 51.2, 47.4)):
            b = trunk(side * 66, z, 0.6)
            dart(torso, b + V((0, 1.2, 0)), (side * (4.4 + 0.7 * k), STAR.y - 10.2 + 0.9 * k, z - 2.6), 0.95, "gold", n=5,
                 bend=(side * 3.2, -2.8, 0.8), seg=3, seed=k)
    # fins down the back, over the seam of light
    for k in range(6):
        b = trunk(180, 63.0 - 3.7 * k, 0.6)
        dart(torso, b, b + V((0, 5.4 - 0.5 * k, 3.6 - 0.2 * k)), 1.25 - 0.08 * k, "ivory" if k % 2 else "gold", bend=(0, 0.6, -0.9), flat=0.5, seed=k)
    # collar: tall broken blades round the neck
    for i, (deg, ln) in enumerate(((52, 5.0), (84, 7.6), (116, 9.4), (148, 6.4), (-52, 4.4), (-84, 8.4), (-116, 6.0), (-148, 9.0))):
        b, o = trunk(deg, 64.5, 0.6), trunk(deg, 64.5, 2.0) - trunk(deg, 64.5, 0.0)
        dart(torso, b, b + o.normalized() * ln * 0.45 + V((0, 0, ln)), 1.7, "ivory" if i % 2 else "night", bend=(0, 0, -0.6), flat=0.4, seed=i)
    # belly: narrowing lames, open at the front seam
    for k in range(3):
        z = 45.5 - 3.3 * k
        for side in (1, -1):
            shell(torso, lambda u, v, z=z, k=k, s=side: trunk(s * lerp(6, 170, u), z - 3.4 * v - 1.6 * v * (1 - u) ** 3, 0.8 + 0.7 * v), 5, 3, 0.5,
                  ("night", "ivory", "night")[k], (0, 1.5, z), "gold")
    # torn skirt of long plates: this is where a man would have legs
    for i, (deg, ln, w, kind) in enumerate(((22, 21, 19, "ivory"), (64, 16, 23, "night"), (108, 23, 24, "ivory"), (156, 17, 24, "night"),
                                            (-24, 14, 19, "night"), (-66, 23, 23, "ivory"), (-112, 15, 24, "night"), (-160, 22, 23, "ivory"))):
        def leaf(u, v, deg=deg, ln=ln, w=w):
            half = w * (1 - 0.86 * v ** 1.7) * (0.72 + 0.6 * v * (1 - v) * 2)
            a = deg + half * (2 * u - 1)
            r = 0.9 + 9.6 * math.sin(v * 1.5) + 0.7 * (1 - abs(2 * u - 1))
            return trunk(a, 38.6, r) + V((0, 0, -ln * v))
        shell(torso, leaf, 2, 4, 0.55, kind, (0, 1.8, 30), "gold")
    star4(torso, (0, -3.6, 39.6), (0, -1, 0), (0, 0, 1), 2.6, 0.9, 0.9, "gold", 1.5)

    # the cage: hoops of an old orrery round the star
    for i, (tilt, roll, yaw, R) in enumerate(((0, 0, 0, 8.8), (0, 0, 62, 8.4), (0, 0, -58, 8.4), (90, 0, 0, 8.7))):
        f = tilted(STAR, tilt, roll, yaw)
        hoop(torso, f, R, 0.48, 0.48, 0, 360, "gold", n=16)
    core = ch.part("Core", STAR, "Torso")  # its own joint: it can turn in its cage
    v, f = geo.icosphere(STAR, 3.5, 1)
    core.add(v, f, "star")
    rng = random.Random(5)
    for i, d in enumerate(((0, -0.2, 1), (0, 0.2, -1), (1, -0.3, 0), (-1, -0.3, 0), (0.6, -0.7, 0.6), (-0.6, -0.7, 0.6), (0.6, -0.7, -0.6),
                           (-0.6, -0.7, -0.6), (0, -1, 0), (0.7, 0.6, 0.4), (-0.7, 0.6, -0.4))):
        d = V(d).normalized()
        dart(core, STAR, STAR + d * (8.4 if i < 4 else rng.uniform(5.4, 6.6)), 1.9 if i < 4 else 1.5, "star", seg=1, seed=i)
    light = ch.glow("Torso_Light", "Torso")
    # light in the seams: down the belly and between the halves of the back
    geo.loft(light, [[trunk(0, z, 0.35) + V((x * w, y, 0)) for x, y in ((-1, 0), (0, -0.6), (1, 0), (0, 0.6))]
                     for z, w in ((46.6, 0.2), (44, 0.75), (41, 0.45), (38.6, 0.6), (35.6, 0.1))], "star")
    geo.loft(light, [[trunk(180, z, 1.0) + V((x * w, y, 0)) for x, y in ((-1, 0), (0, -0.5), (1, 0), (0, 0.5))]
                     for z, w in ((64, 0.15), (59, 0.6), (53, 0.4), (48, 0.6), (43, 0.1))], "star")


def make_trail(ch):
    """Below the waist: loose vertebrae round a torn stream of starlight."""
    trail = ch.part("Trail", (0, 1.8, 37), "Torso")
    light = ch.glow("Trail_Light", "Trail")
    path = [V((0, 2.0, 38)), V((0.6, 3.2, 31)), V((-0.6, 5.0, 24)), V((1.0, 6.6, 17)), V((0.0, 7.0, 10.5))]
    for i, (p, r) in enumerate(zip(path[1:], (3.0, 2.5, 2.0, 1.5))):
        geo.hull(trail, [p + V((x * r, y * r, z * r)) for x, y, z in ((1, 0, 0.5), (-1, 0, 0.5), (0, 1.1, 0.6), (0, -1.0, 0.5), (0.7, 0.7, -0.5),
                                                                     (-0.7, 0.7, -0.5), (0.6, -0.7, -0.6), (-0.6, -0.7, -0.6), (0, 0, 0.9), (0, 0, -1.0))],
                 "gold" if i % 2 else "night")
        for side in (1, -1):
            dart(trail, p + V((side * r * 0.6, 0.2, 0)), p + V((side * r * 2.5, 1.4, -r * 1.1)), r * 0.45, "ivory", bend=(0, 0, 0.8), flat=0.5, seed=i)
    rng = random.Random(8)
    for i in range(13):
        a = 2 * math.pi * i / 13
        top = V((math.cos(a) * 2.4, 2.2 + math.sin(a) * 2.0, 38.5))
        if i % 3 == 0:  # the strands in the middle reach the ground
            low = (0.0, 5.0, 2.5, 6.5, 1.5)[i // 3]
            c1 = V((math.cos(a + 0.8) * 5, 4 + math.sin(a + 0.8) * 5, 25))
            c2 = V((math.cos(a + 1.8) * 4, 8 + math.sin(a + 1.8) * 4, 11))
            tip = V((math.cos(a + 2.6) * 2.5, 9.0 + math.sin(a + 2.6) * 2.5, low))
            r = [0.8, 1.5, 1.6, 1.2, 0.7, 0.35, 0]
        else:  # the outer ones are torn and flick away from it
            low = 7 + rng.uniform(0, 11)
            R = rng.uniform(11, 15)
            c1 = V((math.cos(a + 0.5) * 9, 3 + math.sin(a + 0.5) * 8, 27))
            c2 = V((math.cos(a + 1.1) * 7.5, 6 + math.sin(a + 1.1) * 7, low + 1))
            tip = V((math.cos(a + 1.5) * R, 7 + math.sin(a + 1.5) * R * 0.9, low + 1.5))
            r = [0.7, 1.2, 1.5, 1.3, 0.8, 0.4, 0]
        path = [top * (1 - t) ** 3 + c1 * 3 * t * (1 - t) ** 2 + c2 * 3 * t * t * (1 - t) + tip * t ** 3 for t in (k / 6 for k in range(7))]
        geo.tube(light, path, r, 4, "star", tip=True, flat=0.4, seed=i)
    # shards of the plates that were torn off, still sinking with the light
    for i in range(12):
        a = 2.4 * i + 0.5
        z = 30 - 2.1 * i
        c = V((math.cos(a) * (9.6 - 0.45 * i), 5.0 + math.sin(a) * (8.6 - 0.45 * i), z))
        o = V((math.cos(a), math.sin(a), 0.25))
        t = V((-math.sin(a), math.cos(a), 0))
        q = 1.7 - 0.08 * i
        geo.hull(trail, [c + t * x * q + V((0, 0, y * q)) + o * w for x, y, w in ((-0.9, 1.0, 0), (0.7, 1.5, 0), (1.0, 0.1, 0), (0.1, -2.4, 0.2), (-0.7, -0.6, 0),
                                                                               (0, 0.3, 0.6), (0.1, 0.4, -0.5))], ("night", "ivory", "gold")[i % 3])


def make_orbit(ch):
    """A broken orbit tilted round the trail, with what is left of its planets."""
    c = V((0, 3.6, 23.5))
    orbit = ch.part("Orbit", c, "Torso")
    f = tilted(c, 90 - 24, 0, 0)
    f = (f[0], (f[1] + V((0, 0, 0.3))).normalized(), f[2])
    f = (f[0], f[1], (f[2] - f[1] * f[2].dot(f[1])).normalized())
    hoop(orbit, f, 21.0, 1.25, 0.65, -66, 118, "gold", torn=0.8, seed=1)
    hoop(orbit, f, 21.0, 1.25, 0.65, 141, 232, "gold", torn=0.8, seed=2)
    hoop(orbit, f, 17.6, 0.7, 0.4, 170, 352, "night", torn=0.8, seed=3)
    y = f[1].cross(f[2]).normalized()
    for i, deg in enumerate(range(-60, 232, 18)):
        if 114 < deg < 145:
            continue
        p, o = on_hoop(f, 21.0, deg)
        dart(orbit, p + o * 0.6, p + o * (4.6 if i % 3 == 0 else 2.6), 0.55, "ivory" if i % 3 == 0 else "gold", seg=1, seed=i)
    for deg, r in ((-38, 2.9), (72, 2.0), (196, 3.4)):
        planet(orbit, on_hoop(f, 21.0, deg)[0], r, 20)
    p, o = on_hoop(f, 22.0, 129)
    geo.hull(orbit, [p + o * a + y * b + V((0, 0, c)) for a, b, c in ((1.2, 0, 0.6), (-1.1, 0.3, 0.8), (0.3, 0.6, -1.3), (0.2, -0.6, 0.9), (-0.7, -0.5, -0.5))],
             "gold")


def make_halo(ch):
    """Two broken rings behind the head: a sun that has gone out on one side."""
    halo = ch.part("Halo", HALO, "Torso")
    f = tilted(HALO)
    hoop(halo, f, 17.8, 1.55, 0.7, -18, 48, "gold", torn=0.9, seed=1)
    hoop(halo, f, 17.8, 1.55, 0.7, 76, 252, "gold", torn=0.9, seed=2)
    for i, (deg, ln, r) in enumerate(((-12, 3.0, 0.8), (4, 6.0, 1.0), (20, 3.6, 0.8), (38, 5.4, 0.95), (84, 4.4, 0.9), (98, 3.0, 0.8), (112, 6.6, 1.05),
                                      (130, 3.6, 0.8), (146, 7.6, 1.1), (164, 3.4, 0.8), (182, 6.4, 1.05), (200, 3.0, 0.8), (218, 5.0, 0.9), (240, 3.2, 0.8))):
        p, o = on_hoop(f, 18.6, deg)
        dart(halo, p, p + o * ln * 1.15, r * 1.15, "ivory" if i % 2 else "gold", seg=1, flat=0.6, seed=i)
    # a loose piece of the ring drifting off through the gap
    p, o = on_hoop(f, 20.8, 62)
    t = V((-o.z, 0, o.x))
    geo.hull(halo, [p + t * a + o * b + V((0, c, 0)) for a, b, c in ((2.2, 0.9, 0), (1.7, -0.9, 0), (-1.9, 1.2, 0), (-2.3, -0.7, 0), (0, 0.2, 0.7), (0, 0.2, -0.7))],
             "gold")
    ring = ch.part("Halo2", HALO + V((0, 1.6, 0)), "Torso")
    g = tilted(HALO + V((0, 1.6, 0)))
    hoop(ring, g, 13.2, 0.75, 0.4, 100, 385, "night", torn=0.7, seed=4)
    for deg in range(110, 380, 30):
        p, o = on_hoop(g, 13.2, deg)
        geo.hull(ring, [p + o * a + V((0, b, 0)) + V((-o.z, 0, o.x)) * c for a, b, c in ((1.5, 0, 0), (-1.5, 0, 0), (0, 0.6, 0.45), (0, -0.6, 0.45), (0, 0.6, -0.45),
                                                                                       (0, -0.6, -0.45))], "gold")
    glow = ch.glow("Halo_Light", "Halo")
    hoop(glow, f, 15.8, 0.4, 0.22, 80, 246, "cold", torn=0.9, seed=5)
    hoop(glow, f, 15.8, 0.4, 0.22, -14, 44, "cold", torn=0.9, seed=6)


def make_head(ch):
    s = 1.5

    def P(x, y, z):
        return HEAD + V((x, y, z)) * s

    def H(piece, pts, kind, side=1):
        geo.hull(piece, [P(x * side, y, z) for x, y, z in pts], kind)

    def both(pts):
        return pts + [(-x, y, z) for x, y, z in pts if x]

    head = ch.part("Head", P(0, 3.4, -2.4), "Torso")
    jaw = ch.part("Jaw", P(0, 0.2, -2.0), "Head")
    eyes = ch.glow("Eyes", "Head")
    inner = ch.glow("Head_Light", "Head")
    # dark helm behind the mask
    H(head, both([(2.6, -0.8, 3.0), (3.0, 1.4, 1.6), (2.2, 3.2, 2.4), (1.4, 0.6, 5.2), (0, 1.4, 5.8), (0, 3.8, 2.6), (2.6, 0.4, -2.0), (1.8, 2.8, -2.2),
                  (1.4, -1.2, 4.8), (0, 3.4, -2.0)]), "night")
    # mask: two ivory halves meeting in a keel, drawn down to the cheeks
    for side in (1, -1):
        H(head, [(0.12, -3.6, 5.6), (0.12, -4.2, 2.6), (0.12, -4.4, -0.6), (1.9, -2.6, 5.0), (3.2, -1.6, 2.8), (3.3, -1.2, 0.2), (2.5, -2.4, -3.7),
                  (1.0, -3.7, -1.2), (2.0, -1.0, 3.6), (2.6, -0.6, -1.6), (0.12, -2.6, 1.0)], "ivory", side)
        # brow wing in gold
        H(head, [(0.2, -4.6, 2.5), (0.2, -4.4, 3.4), (2.0, -3.5, 3.5), (3.5, -1.8, 4.4), (4.8, 0.4, 6.4), (3.6, -1.2, 3.6), (2.0, -3.2, 2.7)], "gold", side)
        # three slanted eyes a side, the lower the smaller
        for x, y, z, w, h in ((1.8, -3.55, 1.7, 1.45, 0.52), (1.75, -3.4, 0.25, 1.1, 0.38), (1.5, -3.25, -0.95, 0.75, 0.28)):
            q = [(x - w, y - 0.75, z - h * 1.4), (x - w * 0.1, y - 0.62, z - h * 0.9), (x + w, y + 0.55, z + h * 1.6), (x, y - 0.42, z + h * 0.8)]
            H(eyes, q + [(a * 0.96, b + 1.0, c) for a, b, c in q], "cold", side)
            H(head, [(x + (a - x) * 1.35, b + 0.5 + 0.1 * k, z + (c - z) * 1.9 + 0.1) for k in (0, 6) for a, b, c in q], "void", side)
        # cheek blades
        H(head, [(2.9, -1.7, 1.2), (3.5, -0.6, 1.0), (3.6, -0.4, -1.4), (3.4, -1.6, -4.6), (2.5, -2.0, -2.2), (2.7, -0.4, -1.2)], "gold", side)
    H(head, both([(0.35, -4.5, 1.2), (0, -5.0, 0.6), (0, -4.9, -1.5), (0.3, -4.3, -1.2), (0, -4.6, 2.6), (0, -3.6, 0)]), "gold")
    # the eye in the forehead stands upright
    H(eyes, both([(0, -4.75, 5.0), (0.42, -4.4, 4.1), (0, -4.9, 3.3), (0, -3.4, 4.1)]), "cold")
    # chin: opens on light and teeth of gold
    H(jaw, both([(1.45, -2.9, -2.3), (0, -4.0, -2.1), (0, -4.3, -6.0), (0.75, -3.5, -4.6), (1.9, -1.4, -2.4), (1.2, -1.4, -4.2), (0, -2.0, -4.6)]), "ivory")
    H(jaw, both([(0.35, -4.2, -3.0), (0, -4.6, -4.0), (0, -4.6, -6.8), (0, -3.6, -5.0)]), "gold")
    H(inner, both([(1.4, -2.7, -1.3), (1.2, -2.6, -2.6), (0, -3.3, -1.3), (0, -3.2, -2.7), (1.2, -0.8, -1.6), (1.0, -0.8, -2.8)]), "star")
    for side in (1, -1):
        for x, ln in ((0.38, 1.3), (0.95, 1.9), (1.5, 2.6)):
            dart(head, P(side * x, -3.85 + x * 0.55, -1.1), P(side * x * 0.96, -4.0 + x * 0.55, -1.1 - ln), 0.32 * s, "ivory", seg=1)
    # crown of swept blades; the one on its right is broken off
    for i, (x, ln, back, r) in enumerate(((0, 8.2, 2.0, 0.95), (1.3, 6.8, 2.6, 0.85), (-1.3, 6.4, 2.6, 0.85), (2.4, 5.6, 3.4, 0.75), (-2.4, 2.6, 1.8, 0.8))):
        b = V((x, 0.4, 4.4 - abs(x) * 0.5))
        dart(head, P(*b), P(x * 2.1, back + 0.4, b.z + ln), r * s, "ivory" if i % 2 else "gold", bend=(0, -0.8, 0.4), flat=0.5, seed=i)


def make_arms(ch):
    for side, name in ((1, "Left"), (-1, "Right")):
        S = V((side * 14.6, 0.4, 61.0))
        E = V((side * 24.6, 2.0, 49.4))
        W = V((side * 29.4, -10.4, 40.0))
        arm = ch.part(name + "Arm", S, "Torso")
        limb(arm, [(S + V((-side * 4.6, 0, 0.6)), 2.6, 2.6), (S, 3.5, 3.5), (S.lerp(E, 0.45), 2.5, 2.5), (E, 2.1, 2.1)], "void", n=8, seed=side + 3)
        cuff(arm, S.lerp(E, 0.38), S.lerp(E, 0.92), 3.3, 2.9, "ivory", -140, 140, nu=7, nv=3, flare=0.9, point=2.4, front=side * 90, bulge=0.4, trim="gold")
        # shoulder: three swept plates like the upper edge of a wing, one over the other
        for k, (p0, p1, r, reach, up) in enumerate(((44, 104, 0.98, 2.2, 0.1), (16, 78, 1.18, 5.0, 0.5), (-46, 52, 1.36, 9.5, 1.15))):
            def lame(u, v, p0=p0, p1=p1, r=r, reach=reach, up=up):
                phi = lerp(-88, 88, u)
                c = math.cos(math.radians(phi))
                psi = math.radians(lerp(p0, p1, v))
                q = r + 0.08 * v ** 2
                tip = reach * c ** 5 * v ** 2
                wide = 0.45 + 0.55 * c if psi > 0 else 1.0
                return S + V((side * (math.sin(psi) * 5.8 * q * wide + tip), math.sin(math.radians(phi)) * 5.2 * q * (0.6 + 0.4 * math.sin(math.pi * (0.2 + 0.65 * v))),
                              math.cos(psi) * (0.35 + 0.65 * c) * 5.4 * q - 1.6 * (1 - c) + tip * up))
            shell(arm, lame, 8, 3, 0.55, ("night", "ivory", "night")[k], S, "gold")
        # its sign on the shoulder, set in gold
        spark = ch.glow(name + "Arm_Light", name + "Arm")
        at, out = S + V((side * 3.2, -6.9, 2.4)), (side * 0.35, -1, 0.1)
        star4(arm, at, out, (0, 0, 1), 4.0, 1.3, 1.0, "gold", 1.4)
        star4(spark, at - V((-side * 0.25, 0.75, 0)), out, (0, 0, 1), 2.7, 0.7, 0.9, "cold", 1.4)

        fore = ch.part(name + "Forearm", E, name + "Arm")
        light = ch.glow(name + "Forearm_Light", name + "Forearm")
        limb(fore, [(E, 2.2, 2.2), (E.lerp(W, 0.35), 2.5, 2.5), (W, 1.6, 1.6)], "void", n=8, seed=side + 7)
        v, f = geo.icosphere(E, 2.9, 1)
        fore.add(v, f, "gold")
        dart(fore, E + V((side * 0.6, 1.0, 0)), E + V((side * 4.6, 7.6, 4.8)), 1.35, "gold", bend=(0, 0, -0.8), seed=2)
        cuff(fore, E.lerp(W, 0.92), E.lerp(W, 0.2), 2.5, 3.2, "night", -150, 150, nu=8, nv=3, flare=1.2, bulge=0.6, point=2.4, front=side * 80, trim="gold")
        # a crescent of blades along the outside of the forearm
        d = (W - E).normalized()
        o = V((side, 0.5, 0.3))
        o = (o - d * o.dot(d)).normalized()
        for k, (t, ln) in enumerate(((0.35, 6.0), (0.6, 7.4), (0.85, 5.6))):
            b = E.lerp(W, t) + o * 2.4
            dart(fore, b, b + o * ln * 0.75 - d * ln * 0.75, 1.2, "ivory", bend=o * 0.9, flat=0.45, seed=k)
        make_hand(fore, light, W, d, side)

        # the lower arms keep the cage shut
        G = V((side * 9.8, -2.2, 48.0))
        K = V((side * 15.6, -7.4, 40.8))
        T = V((side * 7.6, -14.6, 44.4))
        guard = ch.part(name + "Guard", G, "Torso")
        limb(guard, [(G + V((-side * 1.6, 1, 0.4)), 1.5, 1.5), (G, 1.7, 1.7), (G.lerp(K, 0.6), 1.2, 1.2), (K, 1.3, 1.3)], "void", n=7, seed=9)
        limb(guard, [(K, 1.3, 1.3), (K.lerp(T, 0.4), 1.35, 1.35), (T, 0.9, 0.9)], "void", n=7, seed=10)
        v, f = geo.icosphere(K, 1.7, 1)
        guard.add(v, f, "gold")
        dart(guard, K, K + V((side * 3.6, 1.2, -3.0)), 0.85, "gold", seed=1)
        cuff(guard, G.lerp(K, 0.1), G.lerp(K, 0.75), 2.3, 1.9, "night", nu=8, nv=2, flare=0.4, front=side * 90, start=-150, stop=150)
        cuff(guard, T.lerp(K, 0.12), T.lerp(K, 0.8), 1.4, 1.9, "ivory", nu=8, nv=2, flare=0.6, front=0, start=-150, stop=150, trim="gold")
        for k in range(4):
            a = T + V((0, 0, 1.2 - 0.8 * k))
            dart(guard, a, a + V((-side * (4.6 - 0.4 * abs(k - 1)), 1.8, 2.4 - 1.9 * k)), 0.55, "ivory", n=4, bend=(-side * 0.6, -1.6, 0), seg=3, seed=k)


def make_hand(fore, light, W, d, side):
    """Long and thin, with talons of light under the last joints."""
    x = V((side * 0.35, 0.94, 0)).normalized()
    x = (x - d * x.dot(d)).normalized()
    n = d.cross(x).normalized()
    if n.x * side > 0:
        n = -n  # the palm looks inward
    d, x, n = d * 1.3, x * 1.3, n * 1.3  # the size of the hand
    geo.hull(fore, [W + d * a + x * b + n * c for a, b, c in ((-0.6, -1.2, 0.6), (-0.6, 1.2, 0.6), (-0.6, -1.2, -0.7), (-0.6, 1.2, -0.7), (3.0, -2.0, 0.6),
                                                            (3.0, 2.0, 0.6), (3.0, -2.0, -0.8), (3.0, 2.0, -0.8), (1.4, 0, -1.3))], "ivory")
    for k in range(4):
        q = -1.75 + 1.17 * k
        a = W + d * 2.8 + x * q
        b = a + d * (3.4 - 0.3 * abs(k - 1.5)) + x * q * 0.35 - n * 0.6
        c = b + d * (2.4) + x * q * 0.15 + n * 0.9
        geo.tube(fore, [a, b], [0.94, 0.72], 5, "night", tip=False, seed=k)
        geo.tube(fore, [b - d * 0.3, c], [0.86, 0.66], 5, "gold", tip=False, seed=k)
        dart(light, c - d * 0.4, c + d * 3.8 + n * 2.0, 0.66, "cold", bend=-n * 0.4, seed=k)
    a = W + d * 1.0 - x * 1.8 + n * 0.4
    b = a - x * 1.6 + d * 2.0 + n * 1.0
    geo.tube(fore, [a, b], [0.98, 0.72], 5, "night", tip=False)
    dart(light, b - d * 0.3, b + d * 3.2 + n * 1.2 - x * 0.4, 0.66, "cold")


SWORDS = ((132, 45.0, 92.0, 36.0, 7.0), (98, 46.5, 79.5, 29.0, 8.0), (50, 49.0, 50.0, 25.0, 3.0))


def make_swords(ch):
    """Six swords circle it in the air, point down: angle from the front, radius and z of the grip, length, outward lean."""
    for k, (deg, R, z, L, lean) in enumerate(SWORDS):
        for side in (1, -1):
            name = "Sword%d" % (k * 2 + (1 if side > 0 else 2))
            around, a = math.radians(deg), math.radians(lean)
            o = V((side * math.sin(around), -math.cos(around), 0))
            grip = o * R + V((0, 2.0, z - (0 if side > 0 else 2.4)))
            d = (o * math.sin(a) - V((0, 0, math.cos(a)))).normalized()
            yaw = math.radians(side * (180 - 0.45 * (180 - deg) if deg > 120 else 0.4 * deg))
            n = V((math.sin(yaw), -math.cos(yaw), 0))
            n = (n - d * n.dot(d)).normalized()
            w = d.cross(n).normalized()
            c = grip + d * L * 0.42
            sword, edge = ch.part(name, c, "Torso"), None
            edge = ch.glow(name + "_Light", name)
            W = L * 0.092

            def ring(t, half, thick, shift=0.0):
                p = grip + d * L * t + w * shift
                return [p - w * half, p + n * thick, p + w * half, p - n * thick]

            shape = ((0.06, 0.55), (0.14, 0.95), (0.3, 0.72), (0.55, 1.0), (0.78, 0.8))
            geo.loft(sword, [ring(t, W * q, W * 0.3) for t, q in shape] + [[grip + d * L * 0.985]], "night")
            geo.loft(edge, [ring(t, W * q + 0.42, W * 0.12) for t, q in shape] + [[grip + d * (L + 0.9)]], "cold")
            geo.loft(sword, [ring(t, W * q, W * 0.42) for t, q in ((0.02, 0.24), (0.3, 0.2), (0.6, 0.16))] + [[grip + d * L * 0.86]], "gold")
            # guard: a broken crescent, grip and star
            for s2 in (1, -1):
                dart(sword, grip + d * L * 0.03, grip + d * L * (0.11 if s2 > 0 else 0.07) + w * s2 * W * (2.1 if s2 > 0 else 1.6), W * 0.42, "gold",
                     bend=-d * W * 0.55, flat=0.6, seed=k)
            geo.tube(sword, [grip + d * L * 0.03, grip - d * L * 0.12], [W * 0.26, W * 0.2], 6, "ivory", tip=False)
            star4(sword, grip - d * L * 0.155, n, d, W * 0.95, W * 0.3, W * 0.4, "gold", 1.4)


def main():
    ch = rig.Character("star_warden", HEIGHT, 1024)
    ch.small_glow = True
    shade.BAKE_MARGIN = 1
    make_trunk(ch)
    make_trail(ch)
    make_orbit(ch)
    make_halo(ch)
    make_head(ch)
    make_arms(ch)
    make_swords(ch)

    def pts(names):
        return [sum((p.verts[i] for i in f), V()) / len(f) for n, p in ch.pieces.items() if n in names for f in p.faces]

    ch.spills = [(pts(("Core",)), 5.5, 0xffd27a, 0.75), (pts(("Trail_Light", "Torso_Light", "Head_Light")), 2.2, 0xffcf78, 0.6),
                 (pts(("Eyes",)), 0.45, 0x7fc8ff, 0.5),
                 (pts([n for n in ch.pieces if n.startswith("Sword") and n.endswith("_Light")] + ["Halo_Light", "LeftArm_Light", "RightArm_Light"]), 0.9, 0x5fa8ff, 0.4)]
    rig.build(ch, specs())
