"""Magma (legendary): flight feathers of split basalt. Long six-sided blades of very different lengths, broken off at a slant, fan out from wrist
and arm; a torn vein of lava runs from the shoulder to the wrist and glows in the gaps between the blades, wider when the wing beats.
Lava froze in drips below, splinters float off the ends."""
import math

from mathutils import Vector

from dragon_parts import Sheet, aim_all, basalt, blend, drip, thorn
from kit import BACK, arc, key, lerp, square, way

V = Vector
ROOT, ELBOW, WRIST, END = V((0.42, -0.2, 0.15)), V((1.9, -1.0, 0.75)), V((3.05, -1.45, 3.5)), V((4.2, -1.6, 4.25))
# place on the arm (0 end of the hand .. 1 shoulder), angle, length, width, parent
BLADES = [(0.0, 44, 6.0, 0.8, "hand"), (0.07, 28, 6.4, 0.95, "hand"), (0.15, 13, 4.7, 0.9, "hand"), (0.23, -1, 5.8, 0.98, "hand"), (0.31, -15, 4.1, 0.88, "hand"),
          (0.4, -28, 5.2, 0.98, "arm2"), (0.49, -41, 3.7, 0.88, "arm2"), (0.59, -53, 4.4, 0.95, "arm2"), (0.7, -65, 3.0, 0.85, "arm1"), (0.82, -76, 3.3, 0.82, "arm1"),
          (0.94, -86, 2.2, 0.7, "arm1")]

COAL, ASH = "second", "body"  # near black, and dark ash (tinted towards grey)
SNAPPED = {0: 0.58, 3: 0.5, 5: 0.67}  # blade: where it broke


def build(w):
    w.arm(ROOT, ELBOW, WRIST, END)
    rng, arm = w.rng, w.follow("arm")
    line = [END, V((3.65, -1.55, 3.98)), WRIST, V((2.6, -1.3, 2.2)), ELBOW, V((1.15, -0.65, 0.4)), ROOT]

    # ---- the long blades: two columns that split from each other, lava in the split; three are snapped and hang on their glowing core
    lines = []
    for i, (u, angle, long, wide, parent) in enumerate(BLADES):
        base = key(line, u) + BACK * (0.03 * i - 0.05)
        d = way(angle, 14 - 0.5 * i)
        form = dict(bend=lerp(-14, 10, i / 10), curl=8, roll=14)
        curve = [s[1] for s in arc(base, d, BACK, long, ts=[k / 12 for k in range(13)], **form)]
        name = f"f{i + 1}"
        w.chain(name, [curve[0], curve[5], curve[12]], parent, "plate", stiffness=(0.9, 0.75), delay=(0.12 + 0.005 * i, 0.22 + 0.006 * i))
        lines.append((name, curve))
        x, _, z = square(d, BACK)
        look = ASH if i in (1, 3, 6, 9) else COAL
        tone = rng.uniform(0.85, 1.0)
        if i in SNAPPED:
            q = SNAPPED[i]
            m = round(q * 12)
            go = (curve[m] - curve[m - 1]).normalized()
            basalt(w, look, base - d * 0.25, d, long * q + 0.25, wide, 0.3, name, rng, tip=0.24, tone=tone, stump=True, **form)
            start = curve[m] - go * 0.3 + x * 0.09 * wide
            turned = go * math.cos(0.1) + x * math.sin(0.1)
            basalt(w, look, start, turned, long * (1 - q) + 0.28, wide * 0.94, 0.27, name, rng, bend=form["bend"] * 0.4, curl=4, roll=14, tip=0.45, tone=tone, root=0.95, small=True,
                   shade=(0.8, 0.9, 1.0))
            basalt(w, "light", curve[m] - go * 0.6 + x * 0.04, go, 1.0, wide * 0.6, 0.2, name, rng, roll=14, tip=0.3, stump=True, small=True, shade=(1.0, 1.0, 1.0))
            split = [curve[m] - go * g - x * wide * e + BACK * 0.27 for g, e in ((0.45, 0.2), (0.85, 0.05), (1.15, 0.16), (1.7, 0.06))]  # a crack runs back from the break
            w.ribbon("light", split, [0.2, 0.12, 0.09, 0.0], steps=3, thick=0.12, droop=0.1, weights=name, shade=[1.0, (0.95, 0.8, 0.7), (0.5, 0.25, 0.2)])
        else:
            basalt(w, look, base - d * 0.25, d, long, wide, 0.3, name, rng, tip=rng.uniform(0.2, 0.3), tone=tone, notch=rng.uniform(0.4, 0.56) if i % 2 else None, **form)
        share = rng.uniform(0.5, 0.74)
        basalt(w, COAL if i in (1, 3, 6, 9) else ASH, base + x * wide * 0.72 - z * 0.05, d, long * share, wide * 0.5, 0.24, name, rng, form["bend"] + 5, 6, 14, small=True,
               tip=0.3, point=1 if i % 3 else -1, tone=rng.uniform(0.7, 0.9))
        if i in (2, 8, 10):
            continue
        n = 5
        seam = [key(curve, share * 0.94 * k / n) + x * wide * (0.53 + 0.05 * (-1) ** k * (k > 1)) + z * 0.03 for k in range(n + 1)]
        w.ribbon("light", seam, [0.2, 0.26 if i % 2 else 0.17, 0.2, 0.15, 0.0], steps=n, thick=0.12, droop=0.1, weights=name, shade=[1.0, 1.0, (0.9, 0.7, 0.6), (0.5, 0.25, 0.2)])

    # ---- lava skin under the roots of the blades: shows when they part
    for (a, pa), (b, pb) in zip(lines, lines[1:]):
        fa, fb = w.follow(a), w.follow(b)

        def place(u, t, pa=pa, pb=pb):
            q = 0.04 + t * (0.46 - 0.24 * math.sin(math.pi * u))
            return key(pa, q).lerp(key(pb, q), u) - BACK * 0.1

        def weights(u, t, fa=fa, fb=fb, pa=pa, pb=pb):
            q = 0.04 + t * 0.46
            return blend((fa(key(pa, q), q), 1 - u), (fb(key(pb, q), q), u))
        Sheet(w, (place, weights), 2, 2, thick=0.05).draw("light", lambda u, t: (lerp(0.9, 0.3, t), lerp(0.6, 0.12, t), lerp(0.5, 0.1, t)), under=0.5)

    # ---- shards over the roots: one row of large ones, one of small ones, and a row on the front
    for n, long, lift, wide, first in ((9, 2.3, 0.26, 0.8, 0.02), (8, 1.25, 0.42, 0.7, 0.05), (7, 2.3, -0.3, 1.0, 0.04)):
        for i in range(n):
            u = first + (0.95 - first) * i / (n - 1)
            angle = key([48, 22, -6, -34, -58, -80], u)
            size = long * (1.0, 0.62, 0.84)[i % 3] * lerp(1.1, 0.75, u)
            d = way(angle + rng.uniform(-7, 7), 10)
            basalt(w, ASH if (i + n // 2) % 2 else COAL, key(line, u) + BACK * (lift + 0.012 * i) - d * 0.12, d, size, wide * lerp(1.1, 0.85, u), 0.22, arm, rng, 0, 14 if lift > 0 else 8, 12,
                   tip=0.5, point=-1 if i % 3 else 1, tone=rng.uniform(0.75, 1.0), small=True)

    # ---- the arm: split stone, and below it the torn vein of lava from the shoulder to the wrist
    for a, b, wide, bone in ((1.0, 0.8, 0.6, "arm1"), (0.84, 0.62, 0.62, "arm1"), (0.68, 0.5, 0.62, "arm2"), (0.53, 0.3, 0.6, "arm2"), (0.36, 0.1, 0.52, "hand"), (0.16, -0.0, 0.36, "hand")):
        p, q = key(line, a), key(line, b)
        d = (q - p).normalized()
        basalt(w, "second", p + BACK * 0.28 - square(d, BACK)[0] * 0.16, d, (q - p).length * 1.35, wide, 0.6, bone, rng, tip=0.35, tone=0.95, root=0.7, small=True)
    vein, n = [], 15
    for k in range(n + 1):
        u = lerp(0.97, 0.16, k / n)
        side = square(key(line, u - 0.02) - key(line, u + 0.02), BACK)[0]
        vein.append(key(line, u) + side * (0.2 + 0.09 * (-1) ** k) + BACK * 0.62)
    w.ribbon("light", vein, lambda t: (0.3 if round(t * n) % 2 else 0.14) * min(1, 8 * t, 5 * (1 - t) + 0.05), steps=n, thick=0.16, droop=0.25, weights=arm)
    for k, long in ((3, 0.9), (6, 1.3), (8, 0.8), (11, 1.2), (13, 0.9)):  # branches that run down between the shards
        d = way(key([48, 22, -6, -34, -58, -80], lerp(0.97, 0.16, k / n)), 4)
        x = square(d, BACK)[0]
        w.ribbon("light", [vein[k], vein[k] + d * long * 0.4 + x * 0.08 - BACK * 0.03, vein[k] + d * long * 0.65 - x * 0.05 - BACK * 0.06, vein[k] + d * long - BACK * 0.14],
                 [0.2, 0.15, 0.1, 0.0], steps=3, thick=0.12, droop=0.2, weights=arm, shade=[1.0, 0.9, (0.7, 0.4, 0.3)])
    # ---- horns
    thorn(w, "second", WRIST + V((0, -0.1, 0.05)), [V((-0.45, 0, 0.95)), V((-0.42, 0.15, 1.9)), V((0.1, 0.3, 2.9))], 0.42, "hand", rng)
    thorn(w, "second", key(line, 0.18) + V((0, -0.1, 0.1)), [V((-0.05, 0, 0.6)), V((0.25, 0.05, 1.3))], 0.27, "hand", rng)
    thorn(w, "second", key(line, 0.5) + V((-0.1, -0.1, 0.1)), [V((-0.5, 0, 0.35)), V((-0.7, 0.05, 0.95))], 0.25, "arm2", rng)

    # ---- frozen drops below, splinters that float off the ends
    for i, q, long in ((4, 0.62, 0.8), (6, 0.66, 1.0), (8, 0.7, 0.75), (9, 0.55, 0.6)):
        drip(w, "light", key(lines[i][1], q) + BACK * 0.02, long, 0.12, lines[i][0] + "_2")
    for j, (i, off, long) in enumerate(((1, -0.08, 0.7), (3, 0.0, 0.8), (6, 0.05, 0.7))):
        curve = lines[i][1]
        go = (curve[-1] - curve[-2]).normalized()
        p = curve[-1] + go * off - square(go, BACK)[0] * 0.1
        name = w.bone(f"loose{j + 1}", p, p + go * long, f"f{i + 1}_2", "plate", stiffness=0.4, delay=0.35)
        basalt(w, ASH if j else COAL, p, way(math.degrees(math.atan2(go.z, go.x)) + (12, -14, 10)[j], 5), long, 0.42, 0.22, name, rng, roll=30, tip=0.5, root=0.25, small=True, shade=(0.8, 0.9, 1.0))
    w.point("Tip", lines[1][1][-1])
    w.point("Edge", lines[5][1][-1])
    w.point("Joint", WRIST + BACK * 0.5)
    w.point("Aura", (0, -0.6, 0.6))
    poses(w)


def poses(w):
    def laid(arm, first, last, back, ease=1.0):
        return aim_all(w, {}, arm + [(f"f{i + 1}_1", lerp(first, last, (i / 10) ** ease), back) for i in range(11)])
    w.poses["up"] = laid([("arm1", 46, 28), ("arm2", 82, 14), ("hand", 62, 10)], 78, -84, 16)
    w.poses["down"] = laid([("arm1", 2, 24), ("arm2", 28, 8), ("hand", 8, 4)], 18, -100, 6)
    w.poses["settle"] = laid([("arm1", 34, 40), ("arm2", 80, 14), ("hand", 10, 20)], -65, -91, 22)
    w.poses["fold"] = laid([("arm1", 40, 44), ("arm2", 84, 8), ("hand", -20, 16)], -66, -88, 18)
