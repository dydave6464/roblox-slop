"""Lava Titan: tall upright basalt giant with swept horns and molten cracks."""
import math
import random

from mathutils import Vector as V

import geo
import head as headmod
import rig


def specs():
    rock = dict(a=0x342c36, b=0x17131d, grain=0.55, crack=0.9, crack_col=0xff5a10, edge=0.75,
                edge_col=0x8d7688, strata=0.35, speckle=0.45, speckle_col=0x6a5560,
                low_col=0x4a1206, low_z=17, ao=0.75, top=0.3, crack_size=0.15)
    return {
        "rock": rock,
        "plate": dict(rock, a=0x463a44, b=0x221b28, edge_col=0xb094a0, crack=0.55),
        "horn": dict(a=0x6b5560, b=0x2a2028, grain=0.3, crack=0.5, crack_col=0x0c0608, edge=0.8,
                     edge_col=0xf0d0b0, strata=0.55, ao=0.6, top=0.3, detail=0.8, low_col=0x1a0c0c, low_z=20),
        "tooth": dict(a=0xf2dcc0, b=0xb08a70, grain=0.25, edge=0.5, edge_col=0xffffff, ao=0.55, top=0.2),
        "lava": dict(a=0xffa318, b=0xff3b00, grain=0.55, ao=0.0, top=0.0, crack=0.7, detail=0.7,
                     crack_col=0xffe070, edge_col=0xffe070, crack_size=0.35, glow=2.1),
        "eye": dict(a=0xffe86a, b=0xffc400, grain=0.0, ao=0.0, top=0.0, glow=3.2),
        "core": dict(a=0xffc22a, b=0xff4a00, grain=0.6, ao=0.0, top=0.0, crack=0.9, detail=0.6,
                     crack_col=0xfff2a0, edge_col=0xfff2a0, crack_size=0.3, glow=3.2),
        "dark": dict(a=0x1c0704, b=0x0a0203, grain=0.3, ao=0.4, top=0.0),
    }


def main():
    ch = rig.Character("lava_titan", 56, 1024)
    rng = random.Random(9)

    def veins(owner, bvh_piece, paths, width=0.55, seed=0):
        lava = ch.glow(owner + "_Lava", owner)
        bvh = bvh_piece.bvh()
        for i, path in enumerate(paths):
            geo.vein(lava, bvh, path, width, "lava", seed=seed + i, step=1.4)

    torso = ch.part("Torso", (0, 1, 26))
    geo.rock(torso, [((0, 1, 24.5), 5.0, (0, 0.5, 29), 4.5),
                     ((0, 0.5, 29), 4.5, (0, 0.2, 35), 6.2),
                     ((-4.6, -0.6, 38.5), 6.0, (4.6, -0.6, 38.5), 6.0),
                     ((-7.2, 1.2, 42), 4.6, (7.2, 1.2, 42), 4.6),
                     ((0, 3.2, 39), 6.0),
                     ((0, 1, 43), 4.2, (0, -1.8, 47), 3.0)],
             "rock", 2700, voxel=0.55, cell=3.9, seed=111, groove=0.28)
    bvh = torso.bvh()
    for side in (1, -1):
        geo.plate(torso, bvh, (side * 6.4, -9, 41.6), (side * 3, 1, 39), 6.8, 5.0, 1.4, "plate", seed=2 + side)
        geo.plate(torso, bvh, (side * 7.4, -7, 34.6), (side * 3, 1, 36), 4.2, 5.0, 1.1, "plate", seed=5 + side)
        for i, z in enumerate((30.4, 27.2)):
            geo.plate(torso, bvh, (side * 2.3, -8, z), (side * 0.6, 1, z + 0.6), 3.8, 2.7, 0.9, "plate",
                      seed=8 + side + i * 4)
        geo.plate(torso, bvh, (side * 7, 9, 37), (side * 2, 1, 37), 6.5, 8.0, 1.2, "plate", seed=17 + side)
        geo.plate(torso, bvh, (side * 7, 0, 23.5), (side * 1, 0.5, 26), 3.8, 5.6, 1.0, "plate", seed=19 + side,
                  point=2.4)
    geo.plate(torso, bvh, (0, -8, 23.0), (0, 1, 26), 4.4, 5.8, 1.1, "plate", seed=23, point=-2.6)

    # volcano chest: a ring of rising basalt teeth around a molten crater
    cz = 36.0
    front = bvh.ray_cast(V((0, -40, cz)), V((0, 1, 0)))[0].y
    for i in range(9):
        a = 2 * math.pi * (i + 0.5) / 9
        dx, dz = math.cos(a), math.sin(a)
        r = rng.uniform(4.4, 4.9)
        out = rng.uniform(3.2, 4.6) * (0.75 if math.sin(a) > 0.6 else 1.0)
        geo.hull(torso, [((dx - dz * 0.42) * r * 1.45, front + 1.2, cz + (dz + dx * 0.42) * r * 1.35),
                         ((dx + dz * 0.42) * r * 1.45, front + 1.2, cz + (dz - dx * 0.42) * r * 1.35),
                         ((dx - dz * 0.3) * r * 0.75, front + 0.6, cz + (dz + dx * 0.3) * r * 0.75),
                         ((dx + dz * 0.3) * r * 0.75, front + 0.6, cz + (dz - dx * 0.3) * r * 0.75),
                         (dx * r * 0.8, front - out, cz + dz * r * 0.8),
                         (dx * r * 1.6, front + 3.0, cz + dz * r * 1.45)], "horn" if i % 2 else "plate")
    core = ch.glow("Core", "Torso")
    geo.hull(core, [(math.cos(i * math.pi / 5) * 4.0 * (1 if i % 2 else 0.85), front + dy,
                     cz + math.sin(i * math.pi / 5) * 4.0 * (1 if i % 2 else 0.85))
                    for i in range(10) for dy in (-0.3, 2.0)]
             + [(0.3, front - 1.6, cz - 0.2)], "core")

    veins("Torso", torso, [
        [(3.6, -12, cz + 1.5), (7, -9, 42), (6, -7, 45), (9, -3, 46)],
        [(-3.6, -12, cz + 1.0), (-7.5, -9, 39), (-10, -5, 41), (-10.5, -2, 44)],
        [(2.0, -12, cz - 3.4), (1.2, -9, 31.5), (-0.4, -8, 28.6), (0.6, -7, 26)],
        [(-2.4, -12, cz - 3.0), (-4.6, -8, 32.5), (-4.0, -6, 29), (-5.4, -3, 27)],
        [(0.2, -12, cz + 3.6), (-1.0, -9, 43.5), (0.8, -6, 45.5)],
        [(3.4, -11, cz - 2.0), (6.6, -7, 32.5), (6, -4, 30)],
        [(1.0, -12, cz - 3.6), (3.0, -10, 29.6), (2.2, -8, 26.5)],
        [(-4.6, -11, cz + 1.8), (-6, -10, 43), (-4, -8, 44.6)],
        [(0.5, 12, 44), (-1.8, 12, 38), (0.6, 12, 33), (-1.0, 10, 28)],
        [(-1.8, 12, 38), (-7, 10, 36), (-9, 6, 40)],
        [(0.6, 12, 33), (5.6, 10, 34), (8, 6, 31)],
    ], width=0.8, seed=200)

    # spine spikes
    for i, (z, ln, r) in enumerate(((45.5, 7.5, 1.9), (41.5, 9.5, 2.3), (37.0, 8.5, 2.0), (32.5, 6.5, 1.6),
                                    (28.5, 4.5, 1.2))):
        y = bvh.ray_cast(V((0, 40, z)), V((0, -1, 0)))[0].y - 1.0
        geo.spike(torso, (0, y, z), (0, y + ln * 0.75, z + ln * 0.2), (0, y + ln * 0.9, z + ln * 0.8), r,
                  "horn", n=5, seg=3, seed=i)
        for side in (1, -1):
            yy = bvh.ray_cast(V((side * 4, 40, z - 1)), V((0, -1, 0)))
            if yy[0] is not None:
                geo.spike(torso, (side * 4, yy[0].y - 0.8, z - 1), (side * 5.5, yy[0].y + ln * 0.3, z - 0.6),
                          (side * 6.5, yy[0].y + ln * 0.42, z + ln * 0.3), r * 0.6, "horn", n=4, seg=2)

    # head, jaw, horns
    P = headmod.make(ch, (0, -5.2, 50.0), 1.32, "rock", "plate", "tooth", "dark",
                     teeth_parts=("Head", "Jaw"), neck=(0, 3.0, -1.6))
    head, jaw = ch.pieces["Head"], ch.pieces["Jaw"]
    for side in (1, -1):
        horn = [P(side * 2.6, -0.4, 2.2), P(side * 7.4, 1.6, 1.8), P(side * 10.4, 2.2, 4.6),
                P(side * 11.0, 0.6, 8.2), P(side * 9.0, -3.0, 10.6)]
        geo.tube(head, horn, [2.7, 2.45, 1.95, 1.2, 0.1], 6, "horn", tip=True, seed=5 + side)
        for k, (p, r) in enumerate(((horn[1], 2.75), (horn[2], 2.2))):
            d = (horn[k + 2] - horn[k]).normalized()
            geo.tube(head, [p - d * 0.45, p + d * 0.45], [r, r * 0.96], 6, "plate", tip=False)
        geo.spike(head, P(side * 3.2, -1.0, 0.2), P(side * 5.6, -1.8, -0.2), P(side * 6.4, -3.8, 1.2), 0.9,
                  "horn", n=5)
        geo.spike(head, P(side * 1.6, -2.0, 3.3), P(side * 2.2, -2.4, 4.9), P(side * 2.0, -1.4, 6.0), 0.65,
                  "horn", n=4)
        geo.spike(jaw, P(side * 3.4, -0.8, -5.0), P(side * 4.6, -1.2, -6.6), P(side * 4.4, -2.6, -7.6), 0.8,
                  "horn", n=4)
    geo.spike(jaw, P(0, -4.4, -5.9), P(0, -5.2, -7.6), P(0, -4.4, -9.0), 1.0, "horn", n=5)

    def hull_on(owner, pts):
        geo.hull(ch.glow(owner + "_Lava", owner), [P(*p) for p in pts], "lava")

    # molten throat and tongue
    hull_on("Head", [(x, y, z) for y in (-1.75, -1.3) for x, z in ((-1.7, -1.9), (1.7, -1.9), (-2.1, -2.9),
                                                             (1.9, -3.0), (-0.8, -4.3), (0.9, -3.9))])
    hull_on("Jaw", [(-2.3, -4.1, -5.0), (2.3, -4.1, -5.0), (-2.5, 0.2, -4.1), (2.5, 0.2, -4.1),
                    (0, -3.2, -4.55), (0, -4.3, -5.3), (-2.3, -4.1, -5.4), (2.3, -4.1, -5.4)])

    # arms
    for side, name in ((1, "Left"), (-1, "Right")):
        shoulder = (side * 10.6, 0.6, 42)
        arm = ch.part(name + "Arm", shoulder, "Torso")
        geo.rock(arm, [(shoulder, 4.2, (side * 13.2, 0.4, 42.6), 5.0),
                       ((side * 12.6, 0.4, 41), 4.4, (side * 16.8, 0.2, 31), 3.1),
                       ((side * 16.8, 0.2, 30.4), 3.3)],
                 "rock", 520, voxel=0.45, cell=2.9, seed=120 + side)
        b = arm.bvh()
        o = (side * 12.5, 0.4, 40)
        # layered shoulder slabs
        big = 1.12 if side > 0 else 1.0
        for k, (lift, spread, w) in enumerate(((0.0, 0.0, 9.6), (1.9, -0.8, 7.2))):
            x0, z0 = side * (11.6 + spread), 46.0 + lift
            x1, z1 = side * (19.0 + spread - k), 43.0 + lift
            geo.hull(arm, [(x0, -w * 0.5, z0 - 1.0), (x0, w * 0.55, z0 - 0.6), (x0, -w * 0.3, z0 + 1.2),
                           (x0, w * 0.35, z0 + 1.4), (x1 * 1.0, -w * 0.42, z1 - 1.2), (x1, w * 0.5, z1 - 0.8),
                           (x1 + side * 0.8, 0, z1 + 0.4), ((x0 + x1) / 2, -w * 0.62, z0 - 1.6),
                           ((x0 + x1) / 2, 0, z0 + 1.5), ((x0 + x1) / 2, w * 0.62, z0 - 1.2)], "plate")
        for k, (bx, by, bz, ln, r, tx) in enumerate(((17.5, -1.0, 45.5, 8.5, 1.8, 0.75),
                                                     (14.5, 2.0, 47.5, 7.0, 1.5, 0.45),
                                                     (17.0, 3.6, 44.5, 5.5, 1.2, 0.8))):
            base = V((side * bx, by, bz))
            tip = base + V((side * tx, 0.25, 0.85)).normalized() * ln * big
            mid = base + V((side * 1.0, 0.1, 0.25)).normalized() * ln * 0.6 * big
            geo.spike(arm, base, mid, tip, r * big, "horn", n=5, seg=3, seed=k)
        geo.spike(arm, (side * 16.4, 1.4, 33), (side * 18.8, 4.2, 32), (side * 19.4, 5.8, 35.4), 1.3, "horn", n=4)
        veins(name + "Arm", arm, [
            [(side * 13, -7, 41), (side * 15.5, -5, 37), (side * 16, -4, 33), (side * 17.5, -3, 31)],
            [(side * 15.5, -5, 37), (side * 19, -2, 36)],
            [(side * 14, 6, 40), (side * 17, 4, 35), (side * 17.5, 3, 31)],
        ], width=0.68, seed=220 + side)

        elbow = (side * 16.8, 0.2, 30.4)
        fore = ch.part(name + "Forearm", elbow, name + "Arm")
        geo.rock(fore, [(elbow, 3.4),
                        ((side * 17.0, 0, 29), 3.2, (side * 18.8, -1.8, 21), 4.8),
                        ((side * 18.8, -1.8, 21), 4.3, (side * 18.9, -2.6, 17), 3.1),
                        ((side * 18.9, -2.6, 17), 3.0, (side * 19.0, -3.2, 14.2), 3.7)],
                 "rock", 740, voxel=0.42, cell=2.8, seed=130 + side)
        b = fore.bvh()
        o = (side * 18.4, -1.6, 21.5)
        geo.plate(fore, b, (side * 25, -2, 22.5), o, 5.2, 8.0, 1.3, "plate", seed=41 + side, point=2.0)
        geo.plate(fore, b, (side * 19, -9, 22), o, 4.6, 6.6, 1.0, "plate", seed=43 + side)
        geo.plate(fore, b, (side * 19, 7, 23), o, 4.6, 6.6, 1.0, "plate", seed=45 + side)
        for k, (x, y, z) in enumerate(((21.0, 0.6, 25.5), (21.8, -1.0, 21.8))):
            geo.spike(fore, (side * x, y, z), (side * (x + 3), y + 1, z + 0.6), (side * (x + 3.6), y + 1.6, z + 4.4),
                      1.25 - k * 0.2, "horn", n=4)
        # hooked claws
        for k in range(3):
            x = 16.9 + k * 2.15
            y = -4.6 - (0.6 if k == 1 else 0)
            geo.spike(fore, (side * x, y, 14.0), (side * (x + 0.2), y - 3.6, 11.0),
                      (side * x, y - 0.6, 6.6 + abs(k - 1) * 0.7), 1.05, "horn", n=5, seg=4)
        geo.spike(fore, (side * 16.6, -2.4, 15.4), (side * 13.4, -4.6, 13.2), (side * 14.8, -5.2, 9.4), 0.95,
                  "horn", n=5, seg=3)
        veins(name + "Forearm", fore, [
            [(side * 17.5, -6, 29), (side * 19.5, -7, 24), (side * 18, -7, 20), (side * 19, -7, 16),
             (side * 19, -8, 14.5)],
            [(side * 19.5, -7, 24), (side * 23, -3, 22), (side * 22.5, -1, 18)],
            [(side * 17, 4, 28), (side * 20, 3, 22), (side * 19, 1, 16)],
        ], width=0.68, seed=240 + side)

    # legs
    for side, name in ((1, "Left"), (-1, "Right")):
        hip = (side * 4.4, 1.2, 25)
        leg = ch.part(name + "Leg", hip, "Torso")
        geo.rock(leg, [(hip, 4.3),
                       (hip, 4.5, (side * 7.4, -1.8, 14.4), 3.4),
                       ((side * 7.4, -1.8, 14.4), 3.3, (side * 8.2, 1.8, 5.4), 2.6),
                       ((side * 8.2, 1.8, 5.4), 2.6, (side * 8.4, 0.2, 2.6), 3.0),
                       ((side * 8.4, 0.8, 2.2), 2.4, (side * 9.0, -3.8, 1.5), 1.9)],
                 "rock", 640, voxel=0.45, cell=2.8, seed=140 + side)
        b = leg.bvh()
        geo.plate(leg, b, (side * 6.4, -9, 20), (side * 5.6, 0, 20), 4.6, 7.0, 1.2, "plate", seed=51 + side,
                  point=1.6)
        geo.plate(leg, b, (side * 14, 0, 19), (side * 6, 0, 19), 4.4, 6.0, 1.0, "plate", seed=53 + side)
        geo.plate(leg, b, (side * 8, -9, 8.6), (side * 7.8, 0.5, 8.6), 3.8, 7.0, 1.2, "plate", seed=55 + side,
                  point=2.4)
        geo.spike(leg, (side * 7.2, -3.4, 14.8), (side * 7.8, -6.8, 15.4), (side * 8.2, -7.4, 19.4), 1.6, "horn", n=5)
        geo.spike(leg, (side * 8.3, 3.2, 6.0), (side * 8.8, 6.6, 5.6), (side * 9.0, 7.4, 8.8), 1.0, "horn", n=4)
        for k in range(3):
            x = side * (7.2 + k * 1.8)
            geo.spike(leg, (x, -4.6, 1.5), (x + side * 0.4 * k, -7.4, 1.8), (x + side * 0.6 * k, -8.2, 0.0),
                      0.85, "horn", n=4, seg=2)
        veins(name + "Leg", leg, [
            [(side * 4.6, -6, 24), (side * 7.4, -6, 19), (side * 6.4, -6, 15), (side * 8, -6, 11),
             (side * 8, -5, 6)],
            [(side * 7.4, -6, 19), (side * 11, -2, 17), (side * 10, -1, 13)],
        ], width=0.65, seed=260 + side)

    glow = []
    for name, p in ch.pieces.items():
        if name.endswith("_Lava"):
            glow += getattr(p, "glow", [])
    cp = ch.pieces["Core"]
    ch.spills = [(glow, 2.0, 0xff5208, 0.95), ([cp.verts[i] for f in cp.faces for i in f], 4.5, 0xff6a10, 0.85)]
    rig.build(ch, specs())
