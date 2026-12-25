"""Crystal Golem: hunched indigo rock brute with cyan and magenta crystals."""
import math
import random

from mathutils import Vector as V

import geo
import head as headmod
import rig

C, M = "cyan", "magenta"


def specs():
    rock = dict(a=0x55419e, b=0x272260, grain=0.38, crack=0.95, edge=0.85, edge_col=0xa993f2,
                crack_col=0x0a0420, low_col=0x2e0c46, low_z=19, strata=0.45, speckle=0.4,
                speckle_col=0x8c78d8, ao=0.8, top=0.28)
    plate = dict(rock, a=0x6650b4, b=0x3a3088, edge_col=0xc2adff)
    crystal = dict(grain=0.18, edge=0.9, edge_col=0xffffff, ao=0.25, top=0.3, crack=0.45,
                   crack_size=0.45, strata=0.0)
    return {
        "rock": rock,
        "plate": plate,
        "cyan": dict(crystal, a=0x5ef4ff, b=0x0a86c8, crack_col=0x07507e, glow=1.15),
        "magenta": dict(crystal, a=0xff62e6, b=0x8f10b0, crack_col=0x4a0668, glow=1.15),
        "eye": dict(a=0x8affff, b=0x10e0ff, grain=0.0, ao=0.0, top=0.0, glow=2.0),
        "core": dict(a=0x6afcff, b=0x0096ff, grain=0.6, ao=0.0, top=0.0, crack=0.9, detail=0.6,
                     crack_col=0xd8ffff, edge_col=0xd8ffff, crack_size=0.3, glow=1.7),
        "dark": dict(a=0x0c041c, b=0x030108, grain=0.3, ao=0.5, top=0.0),
    }


def main():
    ch = rig.Character("crystal_golem", 42, 1024)
    rng = random.Random(3)

    torso = ch.part("Torso", (0, 1, 15))
    geo.rock(torso, [((0, 1.5, 13.5), 4.2, (0, 0.5, 18), 4.6),
                     ((-3.5, -0.8, 23.5), 6.3, (3.5, -0.8, 23.5), 6.3),
                     ((0, 1, 17), 4.5, (0, 1, 25), 7.0),
                     ((-7.5, 2, 29), 5.2, (7.5, 2, 29), 5.2),
                     ((0, 4.8, 29), 7.6),
                     ((0, 3.5, 21), 5.6),
                     ((0, -1, 29), 5.0, (0, -5.6, 31.2), 3.6)],
             "rock", 2500, voxel=0.5, cell=5.0, seed=11)
    bvh = torso.bvh()
    core_o = (0, 1, 22)
    # ragged pectoral and belly plates
    for side in (1, -1):
        geo.plate(torso, bvh, (side * 6.0, -9, 25.0), (side * 2, 1, 23), 6.6, 5.6, 1.5, "plate", seed=2 + side)
        geo.plate(torso, bvh, (side * 7.0, -8, 18.8), (side * 2, 1, 20), 3.8, 3.8, 1.2, "plate", seed=5 + side)
        geo.plate(torso, bvh, (side * 2.1, -8, 14.6), (side * 0.3, 1, 17), 3.5, 2.4, 0.9, "plate", seed=8 + side)
        geo.plate(torso, bvh, (side * 2.0, -7, 12.4), (side * 0.3, 1, 15), 3.6, 2.2, 0.9, "plate", seed=14 + side)
        geo.plate(torso, bvh, (side * 7.5, 8, 24), (side * 2, 1, 23), 6.5, 7.0, 1.3, "plate", seed=21 + side)
        geo.plate(torso, bvh, (side * 6.5, 2, 37), (side * 2, 1, 25), 6.0, 7.0, 1.4, "plate", seed=24 + side,
                  up=(0, 1, 0))
        geo.plate(torso, bvh, (side * 9, -5, 17), (side * 1, 0, 19), 3.5, 5.0, 1.0, "plate", seed=27 + side)

    # cracked chest with the glowing core
    core = ch.glow("Core", "Torso")
    cz = 19.6
    front = torso.bvh().ray_cast(V((0, -30, cz)), V((0, 1, 0)))[0].y
    geo.hull(torso, [(math.cos(i * math.pi / 5) * 4.6, front + dy, cz + math.sin(i * math.pi / 5) * 4.4 + (0.8 if i % 2 else -0.6))
                     for i in range(10) for dy in (-0.25, 2.0)], "dark")
    for dx, dz, ln, r in ((0, 0, 4.6, 2.5), (-2.1, 1.3, 3.8, 1.1), (1.9, -1.7, 4.0, 1.2), (2.2, 1.7, 3.4, 0.9),
                          (-1.7, -2.0, 3.4, 0.9), (0.2, 2.7, 2.8, 0.8)):
        geo.crystal(core, (dx, front + 0.3, cz + dz), (dx * 0.33, -1, dz * 0.33), ln, r, "core", sides=7,
                    seed=4 + int(ln * 10))
    for i, ang in enumerate((12, 62, 118, 168, 218, 270, 322)):
        a = math.radians(ang)
        dx, dz = math.cos(a), math.sin(a)
        r = rng.uniform(3.4, 3.9)
        geo.hull(torso, [(dx * 2.7, front - 0.5, cz + dz * 2.7),
                         ((dx - dz * 0.36) * r, front - 0.2, cz + (dz + dx * 0.36) * r),
                         ((dx + dz * 0.36) * r, front - 0.2, cz + (dz - dx * 0.36) * r),
                         (dx * r * 1.65, front + 0.8, cz + dz * r * 1.55),
                         (dx * r * 0.98, front - 2.2 - rng.random() * 0.8, cz + dz * r * 0.98),
                         (dx * r, front + 2.5, cz + dz * r)], "plate")
        if i % 2 == 0:
            geo.vein(core, torso.bvh(), [(dx * 4.8, front - 1, cz + dz * 4.8),
                                         (dx * 8.5 + rng.uniform(-1, 1), front, cz + dz * 7.5)],
                     0.45, "core", seed=40 + i)

    # crown and back ridge
    tc = ch.glow("Torso_Crystals", "Torso")
    big = [((3.6, 4.5, 32), (0.3, 0.35, 1), 13.5, 2.3, (C, M)),
           ((-3.0, 5.5, 31), (-0.22, 0.55, 1), 11.0, 2.0, (M, C)),
           ((-8.0, 3.5, 32), (-0.75, 0.25, 1), 8.5, 1.6, (C, M)),
           ((8.5, 3.0, 32), (0.85, 0.3, 0.9), 7.5, 1.4, (M, C)),
           ((0.3, 8.5, 29), (0.05, 1, 0.75), 8.0, 1.7, (C, M))]
    for i, (b, d, ln, r, k) in enumerate(big):
        geo.cluster(tc, b, d, ln, r, k, 4, seed=50 + i)
    for i, (b, d, ln, r, k) in enumerate((((0, 8.5, 24), (0, 1, 0.45), 5.5, 1.3, (M, C)),
                                          ((0.4, 6.5, 19.5), (0.1, 1, 0.25), 4.0, 1.0, (C, M)),
                                          ((-4.8, 6.5, 24), (-0.5, 1, 0.3), 3.5, 0.9, (M, C)))):
        geo.cluster(tc, b, d, ln, r, k, 3, seed=70 + i)
    geo.cluster(tc, (-6.0, -3.8, 27.8), (-0.45, -1, 0.5), 2.6, 0.7, (M, C), 3, seed=77)

    # head and jaw
    P = headmod.make(ch, (0, -8.6, 31.0), 1.1, "rock", "plate", C, "dark",
                     teeth_parts=("Head_Crystals", "Jaw_Crystals"), neck=(0, 3.4, -1.2))
    hc = ch.pieces["Head_Crystals"]
    for i, (b, d, ln, r, k) in enumerate((((1.9, -0.5, 3.0), (0.55, 0.25, 1), 3.8, 0.75, M),
                                          ((-1.8, -0.2, 3.0), (-0.5, 0.35, 1), 3.0, 0.7, C),
                                          ((0.1, 1.6, 3.0), (0, 0.6, 1), 3.4, 0.8, C),
                                          ((-3.2, 1.0, 1.4), (-1, 0.4, 0.45), 2.0, 0.5, M))):
        geo.crystal(hc, P(*b), d, ln, r, k, seed=90 + i)

    # arms
    for side, name in ((1, "Left"), (-1, "Right")):
        big_side = side > 0
        arm = ch.part(name + "Arm", (side * 9.8, 0.5, 29), "Torso")
        geo.rock(arm, [((side * 9.8, 0.5, 29), 4.2, (side * 12.6, 0.3, 30.5), 5.4 if big_side else 5.0),
                       ((side * 11.5, 0.3, 28), 3.8, (side * 14.6, 0, 20), 3.0),
                       ((side * 14.6, 0, 19.6), 3.2)],
                 "rock", 520, voxel=0.45, cell=4.2, seed=20 + side)
        b = arm.bvh()
        o = (side * 12, 0.3, 28)
        geo.plate(arm, b, (side * 15, -1, 37), o, 7.0, 6.0, 1.4, "plate", seed=31 + side, up=(0, 1, 0))
        geo.plate(arm, b, (side * 20, 0, 30), o, 5.5, 5.5, 1.2, "plate", seed=33 + side)
        geo.plate(arm, b, (side * 13, -8, 30), o, 5.5, 4.5, 1.1, "plate", seed=35 + side)
        ac = ch.glow(name + "Arm_Crystals", name + "Arm")
        if big_side:
            geo.cluster(ac, (13.5, 1.0, 33.5), (0.7, 0.15, 1), 8.0, 1.6, (C, M), 4, seed=60)
        else:
            geo.cluster(ac, (-13.0, 1.5, 33.0), (-0.85, 0.3, 0.8), 6.0, 1.3, (M, C), 3, seed=61)

        elbow = (side * 14.6, 0, 19.6)
        fore = ch.part(name + "Forearm", elbow, name + "Arm")
        s = 1.08 if big_side else 1.0
        fwd = lambda p: (p[0], p[1] - 2.4 * max(0.0, min(1.0, (19.6 - p[2]) / 9.0)), p[2])
        geo.rock(fore, [(elbow, 3.3),
                        ((side * 14.9, -0.3, 18), 3.0, (side * 16.2, -2.0, 11.5), 4.9 * s),
                        ((side * 16.2, -2.0, 11.5), 4.4 * s, (side * 16.3, -3.2, 7.4), 3.9 * s)],
                 "rock", 780, voxel=0.45, cell=4.2, seed=30 + side)
        b = fore.bvh()
        o = (side * 16, -1.8, 11.5)
        geo.plate(fore, b, (side * 24, -2, 12.5), o, 6.0, 7.5, 1.4, "plate", seed=41 + side)
        geo.plate(fore, b, (side * 17, -10, 13), o, 5.0, 6.0, 1.2, "plate", seed=43 + side)
        geo.plate(fore, b, (side * 17, 7, 14), o, 5.0, 6.5, 1.1, "plate", seed=45 + side)
        for k in range(3):
            x = side * (13.9 + k * 2.3)
            geo.plate(fore, b, (x, -10, 7.6), (x, -2, 8.6), 2.3, 2.4, 1.0, "plate", seed=47 + k + side)
        fc = ch.glow(name + "Forearm_Crystals", name + "Forearm")
        # claws: three in front, one thumb
        for k in range(3):
            x = side * (13.9 + k * 2.35)
            geo.spike(fc, (x, -5.0, 7.0), (x + side * 0.3, -9.2, 5.4), (x + side * 0.1, -8.0, 0.9),
                      1.15 * s, (C, M, C)[k], n=5, seg=3)
        geo.spike(fc, (side * 13.6, -2.8, 8.0), (side * 10.8, -5.0, 6.0), (side * 11.6, -6.0, 2.6),
                  0.95, M, n=5, seg=3)
        geo.cluster(fc, (side * 19.0, -0.5, 13.5), (side * 1, 0.25, 0.65), 5.6 if big_side else 4.2,
                    1.2, (M, C) if big_side else (C, M), 3, seed=63 + side)
        geo.crystal(fc, (side * 16.5, 1.0, 16.0), (side * 0.35, 1, 0.5), 4.5, 0.9, C, seed=66 + side)

        for piece in (fore, fc):
            piece.verts = [V(fwd(p)) for p in piece.verts]

    # legs
    for side, name in ((1, "Left"), (-1, "Right")):
        hip = (side * 4.4, 1.2, 14)
        leg = ch.part(name + "Leg", hip, "Torso")
        geo.rock(leg, [(hip, 3.6, (side * 6.8, -1.2, 8.4), 3.0),
                       ((side * 6.8, -1.2, 8.4), 2.9, (side * 7.4, 1.0, 3.6), 3.0),
                       ((side * 7.4, 1.6, 2.4), 2.6, (side * 8.0, -3.4, 1.7), 2.1)],
                 "rock", 560, voxel=0.4, cell=3.6, seed=40 + side)
        b = leg.bvh()
        geo.plate(leg, b, (side * 7.2, -9, 9.4), (side * 6.6, 0, 8.6), 4.6, 5.0, 1.4, "plate",
                  seed=51 + side, point=1.2)
        geo.plate(leg, b, (side * 14, 0, 11), (side * 5.5, 0, 11), 4.5, 5.5, 1.1, "plate", seed=53 + side)
        geo.plate(leg, b, (side * 8, -7, 4.2), (side * 7.6, 0, 1.8), 4.4, 3.0, 1.0, "plate", seed=55 + side)
        lc = ch.glow(name + "Leg_Crystals", name + "Leg")
        for k in range(3):
            x = side * (6.5 + k * 1.6)
            geo.spike(lc, (x, -4.2, 1.6), (x + side * 0.3 * k, -6.6, 1.7), (x + side * 0.5 * k, -7.2, 0.0),
                      0.75, (C, M, C)[k], n=4, seg=2)
        geo.crystal(lc, (side * 7.6, -2.8, 9.6), (side * 0.45, -0.8, 1), 3.0 if side > 0 else 2.2, 0.65,
                    M if side > 0 else C, seed=80 + side)

    for side, name in ((1, "Left"), (-1, "Right")):
        arm, fore = ch.pieces[name + "Arm"], ch.pieces[name + "Forearm"]
        geo.spike(arm, (side * 14, 2, 33), (side * 18, 3.5, 34.5), (side * 20, 4.5, 38), 2.0, "plate", n=5)
        geo.spike(arm, (side * 15, -1.5, 31.5), (side * 19.5, -2.5, 31.5), (side * 21, -3.5, 34), 1.5, "plate", n=4)
        geo.spike(arm, (side * 14.6, 1, 21), (side * 17, 5, 20), (side * 17.5, 7, 23.5), 1.7, "plate", n=4)
        geo.spike(fore, (side * 18, 0.5, 11.5), (side * 21, 2.5, 12), (side * 22, 3.5, 15.5), 1.6, "plate", n=4)

    def pts(kind):
        out = []
        for name, p in ch.pieces.items():
            for f, k in zip(p.faces, p.kinds):
                if k == kind and ("Crystals" in name or name == "Core"):
                    out.append(sum((p.verts[i] for i in f), V()) / len(f))
        return out

    ch.spills = [(pts(C), 1.7, 0x22d8ff, 0.75), (pts(M), 1.7, 0xf032e0, 0.75),
                 (pts("core"), 1.0, 0x50e8ff, 0.45)]
    rig.build(ch, specs())
