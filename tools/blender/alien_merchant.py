"""Alien merchant: lean, sly trader in a high-collared coat, offering a gem."""
import math

from mathutils import Vector as V

import geo
import rig


def specs():
    d = 0.16
    skin = dict(a=0x9a55d8, b=0x6a2fae, grain=0.28, crack=0.0, speckle=0.95, speckle_col=0x2c0c58, strata=0.3,
                edge=0.55, edge_col=0xd9a6ff, ao=0.7, top=0.22, detail=d)
    coat = dict(a=0x2e3660, b=0x121526, grain=0.45, crack=0.35, crack_col=0x05060c, crack_size=0.3,
                edge=0.95, edge_col=0x98a8e8, ao=0.75, top=0.3, strata=0.65, speckle=0.6, speckle_col=0x6070b0, detail=d, low_col=0x301848,
                low_z=2.2)
    return {
        "skin": skin,
        "hand": dict(skin, a=0x743bb8, b=0x45187e),
        "coat": coat,
        "lining": dict(coat, a=0x5b2670, b=0x34123f, low_col=None, edge_col=0xb272c8),
        "leather": dict(a=0x6e452f, b=0x3c2318, grain=0.45, crack=0.7, crack_col=0x160b06, crack_size=0.18,
                        edge=0.9, edge_col=0xd8a878, ao=0.7, top=0.25, detail=d),
        "metal": dict(a=0x8b90a8, b=0x4a4e66, grain=0.3, crack=0.3, edge=0.9, edge_col=0xffffff, ao=0.6,
                      top=0.4, strata=0.2, detail=d),
        "tooth": dict(a=0xf4ead8, b=0xc0b098, grain=0.15, ao=0.4, top=0.1, detail=d),
        "trim": dict(a=0x6ffcff, b=0x10c8ee, grain=0.2, ao=0.0, top=0.0, detail=d, glow=1.5),
        "eye": dict(a=0xfaff7a, b=0xc8f000, grain=0.0, ao=0.0, top=0.0, detail=d, glow=1.5),
        "dark": dict(a=0x170726, b=0x0a0312, grain=0.3, ao=0.3, top=0.0, detail=d),
    }


def slab(piece, outline, thick, kind):
    """Thin flat shard: outline points pushed +-thick along their plane normal."""
    pts = [V(p) for p in outline]
    n = (pts[1] - pts[0]).cross(pts[-1] - pts[0]).normalized()
    geo.hull(piece, [p + n * thick for p in pts] + [p - n * thick for p in pts], kind)


def strip(piece, pts, r, kind="trim", n=4):
    geo.tube(piece, pts, [r] * len(pts), n, kind, tip=False)


def main():
    ch = rig.Character("alien_merchant", 7, 512)

    torso = ch.part("Torso", (0, 0.1, 2.9))
    tt = ch.glow("Torso_Trim", "Torso")
    # coat body, hunched forward
    rows = ((2.75, 0.10, 0.52, 0.38), (3.15, 0.08, 0.46, 0.34), (3.55, 0.04, 0.50, 0.36),
            (4.15, -0.10, 0.70, 0.45), (4.62, -0.24, 0.84, 0.44), (4.9, -0.32, 0.62, 0.36),
            (5.05, -0.40, 0.28, 0.24))
    geo.loft(torso, [geo.ring((0, y, z), rx, ry, 10, phase=math.pi / 10) for z, y, rx, ry in rows], "coat")
    # open coat: purple chest showing, lapels and their neon edges
    for s in (1, -1):
        slab(torso, [(s * 0.06, -0.50, 3.55), (s * 0.40, -0.56, 4.35), (s * 0.55, -0.66, 4.75),
                     (s * 0.22, -0.72, 4.85), (s * 0.06, -0.60, 4.3)], 0.045, "lining")
        strip(tt, [(s * 0.07, -0.57, 3.55), (s * 0.40, -0.63, 4.35), (s * 0.56, -0.72, 4.75)], 0.035)
        # coat tails: front flap, side and back panels
        front = [(s * 0.10, -0.34, 3.0), (s * 0.52, -0.24, 3.05), (s * 0.90, -0.38, 1.35),
                 (s * 0.68, -0.46, 0.95), (s * 0.34, -0.42, 1.55)]
        slab(torso, front, 0.04, "coat")
        strip(tt, [(s * 0.10, -0.40, 3.0), (s * 0.34, -0.48, 1.55), (s * 0.68, -0.52, 0.97),
                   (s * 0.90, -0.44, 1.35)], 0.028)
        slab(torso, [(s * 0.50, -0.26, 3.05), (s * 0.46, 0.36, 3.05), (s * 0.92, 0.50, 1.15),
                     (s * 1.00, 0.00, 1.45), (s * 0.90, -0.38, 1.3)], 0.04, "coat")
        slab(torso, [(s * 0.01, 0.46, 3.1), (s * 0.48, 0.36, 3.05), (s * 0.90, 0.52, 1.15),
                     (s * 0.42, 0.86, 0.75), (s * 0.05, 0.74, 1.5)], 0.04, "coat")
        # standing collar fins
        slab(torso, [(s * 0.16, -0.62, 4.85), (s * 0.60, -0.52, 4.95), (s * 1.02, -0.20, 6.05),
                     (s * 0.52, -0.02, 5.65)], 0.05, "coat")
        slab(torso, [(s * 0.18, -0.56, 4.95), (s * 0.50, -0.46, 5.02), (s * 0.82, -0.22, 5.75),
                     (s * 0.46, -0.10, 5.45)], 0.075, "lining")
        strip(tt, [(s * 0.62, -0.57, 4.95), (s * 1.04, -0.25, 6.08), (s * 0.52, -0.07, 5.67)], 0.032)
    slab(torso, [(0.55, 0.00, 5.67), (-0.55, 0.00, 5.67), (-0.45, -0.02, 4.8), (0.45, -0.02, 4.8)], 0.05, "coat")
    geo.hull(torso, [(x, y, z) for x, z in ((0, 4.95), (0.30, 4.8), (-0.30, 4.8), (0, 3.7))
                     for y in (-0.52, -0.62 if z > 4 else -0.5)], "skin")
    # belt, buckle, pouches, shoulder strap
    geo.loft(torso, [geo.ring((0, 0.08, z), 0.55, 0.43, 10, phase=math.pi / 10) for z in (3.02, 3.28)],
             "leather")
    geo.hull(torso, [(x, y, z) for x, z in ((0, 3.38), (0.19, 3.15), (0, 2.92), (-0.19, 3.15))
                     for y in (-0.30, -0.42)], "metal")
    geo.hull(tt, [(x, y, z) for x, z in ((0, 3.27), (0.09, 3.15), (0, 3.03), (-0.09, 3.15))
                  for y in (-0.40, -0.47)], "trim")
    for x, y, w, h in ((0.46, -0.34, 0.30, 0.42), (-0.50, -0.30, 0.38, 0.54), (-0.62, 0.12, 0.26, 0.38)):
        geo.hull(torso, [(x + sx * w * 0.5 * k, y + sy * 0.15, 3.1 - dz)
                         for sx in (-1, 1) for sy in (-1, 0.7) for dz, k in ((0, 0.85), (h * 0.75, 1.0),
                                                                             (h, 0.7))], "leather")
        geo.hull(torso, [(x + sx * w * 0.56, y - 0.17 - (0.03 if sy else 0), 3.12 - dz)
                         for sx in (-1, 1) for sy in (0, 1) for dz in (0, h * 0.34)]
                 + [(x, y - 0.2, 3.12 - h * 0.52)], "leather")
        geo.hull(tt, [(x + a, y - 0.215, 3.12 - h * 0.36 + b) for a in (-0.045, 0.045) for b in (-0.045, 0.045)]
                 + [(x, y - 0.26, 3.12 - h * 0.36)], "trim")
    geo.tube(torso, [(-0.66, -0.50, 4.7), (-0.05, -0.64, 4.05), (0.44, -0.40, 3.3)], [0.09] * 3, 4, "leather",
             tip=False, flat=0.45)
    for s in (1, -1):
        geo.hull(torso, [(s * 0.55, -0.62, 4.72), (s * 0.55, 0.08, 4.8), (s * 0.66, -0.3, 5.06),
                         (s * 1.08, -0.56, 4.68), (s * 1.08, 0.04, 4.72), (s * 1.45, -0.26, 5.02),
                         (s * 1.0, -0.26, 4.5)], "metal")
        strip(tt, [(s * 0.58, -0.64, 4.74), (s * 1.09, -0.59, 4.70), (s * 1.45, -0.28, 5.04)], 0.028)

    # head
    head = ch.part("Head", (0, -0.45, 5.0), "Torso")
    geo.tube(head, [(0, -0.36, 4.75), (0, -0.55, 5.15), (0, -0.68, 5.55)], [0.2, 0.15, 0.19], 7, "skin", tip=False)
    skull = ((5.18, -0.98, 0.07, 0.07), (5.35, -0.88, 0.19, 0.22), (5.62, -0.78, 0.29, 0.34),
             (5.90, -0.76, 0.46, 0.44), (6.22, -0.70, 0.45, 0.50), (6.62, -0.55, 0.37, 0.50),
             (6.98, -0.34, 0.24, 0.36), (7.22, -0.10, 0.07, 0.10))
    geo.loft(head, [geo.ring((0, y, z), rx, ry, 9, phase=-math.pi / 2) for z, y, rx, ry in skull], "skin")
    eyes = ch.glow("Eyes", "Head")
    for s in (1, -1):
        # slanted eyes under a heavy lid
        geo.hull(eyes, [(s * 0.07, -1.22, 5.82), (s * 0.22, -1.27, 5.99), (s * 0.49, -1.02, 6.15),
                        (s * 0.30, -1.19, 5.84), (s * 0.08, -1.05, 5.82), (s * 0.47, -0.88, 6.15),
                        (s * 0.24, -1.05, 6.0), (s * 0.3, -1.0, 5.84)], "eye")
        geo.hull(head, [(s * 0.02, -1.29, 5.94), (s * 0.05, -1.10, 6.12), (s * 0.24, -1.33, 6.03),
                        (s * 0.56, -0.98, 6.22), (s * 0.52, -0.82, 6.36), (s * 0.22, -1.05, 6.25)], "skin")
        geo.hull(head, [(s * 0.05, -1.14, 5.79), (s * 0.28, -1.20, 5.77), (s * 0.50, -0.96, 6.07),
                        (s * 0.38, -0.90, 5.68), (s * 0.18, -0.9, 5.7), (s * 0.48, -0.75, 6.0)], "skin")
        geo.hull(head, [(s * 0.01, -1.26, 5.80), (s * 0.05, -1.10, 6.0), (s * 0.02, -1.1, 6.05),
                        (s * 0.09, -1.14, 5.72)], "skin")
        # swept crest horns and cheek barbs
        geo.spike(head, (s * 0.30, -0.55, 6.55), (s * 0.66, -0.15, 6.85), (s * 0.62, 0.45, 7.05), 0.15, "hand", n=5)
        geo.spike(head, (s * 0.30, -0.55, 6.15), (s * 0.70, -0.25, 6.15), (s * 0.85, 0.20, 6.45), 0.11, "hand", n=4)
        geo.spike(head, (s * 0.24, -0.85, 5.55), (s * 0.44, -0.86, 5.42), (s * 0.46, -0.98, 5.12), 0.07, "hand", n=4)
    geo.tube(head, [(0, -1.24, 6.18), (0, -0.98, 6.75), (0, -0.55, 7.12), (0, -0.12, 7.24)],
             [0.05, 0.07, 0.08, 0.02], 4, "hand", tip=True)
    # crooked smirk with a fang
    geo.tube(head, [(-0.22, -1.02, 5.50), (-0.05, -1.13, 5.47), (0.11, -1.12, 5.49), (0.27, -1.00, 5.64)],
             [0.01, 0.045, 0.045, 0.008], 4, "dark", tip=True)
    geo.spike(head, (0.14, -1.11, 5.50), (0.15, -1.15, 5.43), (0.14, -1.14, 5.36), 0.035, "tooth", n=4, seg=2)
    geo.spike(head, (-0.12, -1.12, 5.48), (-0.12, -1.15, 5.44), (-0.12, -1.14, 5.40), 0.026, "tooth", n=4, seg=2)

    # arms: the right one offers a gem, the left one hooks a thumb toward the belt
    def arm(name, s, elbow, wrist):
        shoulder = V((s * 0.82, -0.28, 4.62))
        elbow, wrist = V(elbow), V(wrist)
        upper = ch.part(name + "Arm", shoulder, "Torso")
        geo.loft(upper, [[p] for p in (shoulder + V((0, 0, 0.27)),)]
                 + [geo.ring(shoulder.lerp(elbow, t), r, r, 8, axis=elbow - shoulder)
                    for t, r in ((0.0, 0.27), (0.45, 0.20), (1.0, 0.19))]
                 + [[elbow + (elbow - shoulder).normalized() * 0.16]], "coat")
        fore = ch.part(name + "Forearm", elbow, name + "Arm")
        d = (wrist - elbow).normalized()
        geo.loft(fore, [[elbow - d * 0.17]]
                 + [geo.ring(elbow.lerp(wrist, t), r, r, 8, axis=d)
                    for t, r in ((0.0, 0.18), (0.5, 0.17), (0.82, 0.25))], "coat")
        geo.tube(fore, [elbow.lerp(wrist, 0.6), wrist + d * 0.05], [0.11, 0.09], 6, "skin", tip=False)
        trim = ch.glow(name + "Forearm_Trim", name + "Forearm")
        strip(trim, geo.ring(elbow.lerp(wrist, 0.83), 0.255, 0.255, 8, axis=d)
              + [geo.ring(elbow.lerp(wrist, 0.83), 0.255, 0.255, 8, axis=d)[0]], 0.028)
        return fore, trim, wrist, d

    fore, trim, wrist, d = arm("Right", -1, (-1.25, -0.30, 3.62), (-1.12, -1.35, 3.62))
    palm = wrist + d * 0.22
    geo.hull(fore, [wrist + V((a, 0, b)) for a in (-0.09, 0.09) for b in (-0.06, 0.06)]
             + [palm + V((a, -0.06, b)) for a in (-0.21, 0.2) for b in (-0.07, 0.03)], "hand")
    for i, x in enumerate((-0.16, -0.055, 0.05, 0.16)):
        base = palm + V((x, -0.03, -0.02))
        out = V((x * 0.9, -0.42 - 0.05 * (1 < i < 3), -0.04))
        tip = base + V((x * 1.5, -0.52, 0.34 + 0.05 * i))
        geo.tube(fore, [base, base + out, base + out + V((x * 0.3, -0.17, 0.14)), tip],
                 [0.055, 0.047, 0.035, 0.0], 5, "hand", tip=True)
    geo.tube(fore, [wrist + V((0.08, -0.04, 0)), wrist + V((0.34, -0.22, 0.08)), wrist + V((0.40, -0.40, 0.30))],
             [0.065, 0.048, 0.0], 5, "hand", tip=True)
    geo.crystal(trim, palm + V((0, -0.22, -0.03)), (0.1, -0.1, 1), 0.62, 0.17, "trim", sides=5, seed=3)
    geo.crystal(trim, palm + V((0.09, -0.2, -0.03)), (0.6, -0.1, 1), 0.34, 0.09, "trim", sides=5, seed=8)

    fore, trim, wrist, d = arm("Left", 1, (1.42, -0.12, 3.62), (1.02, -0.66, 3.05))
    palm = wrist + d * 0.2
    geo.hull(fore, [wrist + V((a, b, 0)) for a in (-0.08, 0.08) for b in (-0.06, 0.06)]
             + [palm + V((a, b, -0.02)) for a in (-0.14, 0.14) for b in (-0.09, 0.05)], "hand")
    for i, x in enumerate((-0.11, -0.035, 0.045, 0.12)):
        base = palm + V((x, -0.03, 0))
        geo.tube(fore, [base, base + V((x * 0.4 - 0.08, -0.12, -0.24)), base + V((x * 0.6 - 0.2, -0.04, -0.46)),
                        base + V((x * 0.6 - 0.34, 0.06, -0.52 + 0.04 * i))],
                 [0.05, 0.042, 0.03, 0.0], 5, "hand", tip=True)
    geo.tube(fore, [wrist, wrist + V((-0.24, -0.1, -0.12)), wrist + V((-0.4, -0.06, -0.24))],
             [0.06, 0.044, 0.0], 5, "hand", tip=True)

    # legs with a backward hock and clawed boots
    for s, name in ((1, "Left"), (-1, "Right")):
        hip = V((s * 0.3, 0.1, 2.9))
        leg = ch.part(name + "Leg", hip, "Torso")
        geo.tube(leg, [hip + V((0, 0, 0.2)), hip, V((s * 0.46, -0.30, 1.78)), V((s * 0.50, 0.24, 0.82)),
                       V((s * 0.52, -0.02, 0.2))], [0.14, 0.27, 0.15, 0.11, 0.12], 7, "coat", tip=False)
        geo.tube(leg, [(s * 0.485, 0.11, 1.12), (s * 0.50, 0.23, 0.82), (s * 0.52, -0.02, 0.22)],
                 [0.19, 0.17, 0.2], 7, "leather", tip=False)
        geo.hull(leg, [(s * 0.52 + a, b, c) for a, b, c in (
            (-0.2, 0.18, 0.0), (0.2, 0.18, 0.0), (-0.24, -0.45, 0.0), (0.24, -0.45, 0.0), (0.0, -0.82, 0.0),
            (-0.17, 0.14, 0.34), (0.17, 0.14, 0.34), (-0.15, -0.3, 0.26), (0.15, -0.3, 0.26),
            (0.0, -0.7, 0.14))], "leather")
        geo.spike(leg, (s * 0.52, -0.66, 0.09), (s * 0.52, -0.94, 0.14), (s * 0.52, -1.04, 0.0), 0.085, "metal", n=4)
        t = ch.glow(name + "Leg_Trim", name + "Leg")
        strip(t, geo.ring((s * 0.492, 0.12, 1.1), 0.205, 0.205, 7) + [geo.ring((s * 0.492, 0.12, 1.1), 0.205, 0.205, 7)[0]],
              0.028)

    # lean in toward the customer
    def lean(p):
        return V((p[0], p[1] - 0.2 * max(0.0, p[2] - 2.9), p[2]))

    for n, piece in ch.pieces.items():
        if "Leg" not in n:
            piece.verts = [lean(p) for p in piece.verts]
    ch.joints = {n: j if "Leg" in n else lean(j) for n, j in ch.joints.items()}

    trims = [p.verts[i] for n, p in ch.pieces.items() if n.endswith("_Trim") for f in p.faces for i in f]
    ch.spills = [(trims, 0.22, 0x28e8ff, 0.55)]
    rig.build(ch, specs())
