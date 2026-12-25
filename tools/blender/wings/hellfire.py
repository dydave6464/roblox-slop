"""Hellfire (rare): demon wings. A long arm reaches out, everything else hangs from it: scythe fingers that point down and forward, skin torn
into rags that burn at the edge, broken chains on the finger ends, two horns over each wrist."""
import math

from mathutils import Vector

from dragon_parts import SCORCHED, Sheet, aim_all, between, body_skin, chain, finger, fingers, horn
from kit import lerp, smooth

V = Vector


def torn(points):
    """Edge of rags: keys [(u, reach), ...] between them."""
    def reach(u):
        for (a, x), (b, y) in zip(points, points[1:]):
            if u <= b + 1e-9:
                return lerp(x, y, (u - a) / (b - a))
        return points[-1][1]
    return reach


def hide(u, t):
    c = lerp(0.4, 0.95, smooth(math.sin(math.pi * u) * 1.4)) * lerp(0.6, 1.0, smooth(t * 1.5)) * (1 - 0.6 * smooth((t - 0.75) / 0.25))
    return c, c * 0.9, c * 0.9


def build(w):
    root, elbow, wrist, end = V((0.42, -0.15, 0.2)), V((2.1, -1.0, 1.1)), V((4.7, -1.5, 3.7)), V((5.0, -1.45, 3.75))
    w.arm(root, elbow, wrist, end)
    bones = [root, V((1.2, -0.65, 0.45)), elbow, V((3.4, -1.35, 2.5)), wrist, end]
    w.tube("second", bones, [0.22, 0.2, 0.25, 0.19, 0.27, 0.14], 7, steps=11, shade=[0.55, 0.9, 1.0], weights=w.follow("arm"))
    look = dict(thick=0.19, thin=0.05, slot="second", hook=(0.25, -0.5), tint=SCORCHED)
    finger(w, "f1", [wrist, V((7.3, -1.3, 4.1)), V((8.15, -0.8, 1.6)), V((7.6, 0.0, -1.0))], "hand", claw=1.1, spurs=[(0.22, 0.4), (0.4, 0.55), (0.62, 0.4)], **look)
    finger(w, "f2", [wrist, V((5.7, -1.5, 2.3)), V((6.15, -1.15, 0.0)), V((5.7, -0.5, -1.7))], "hand", claw=0.95, spurs=[(0.36, 0.4)], **look)
    finger(w, "f3", [wrist, V((4.55, -1.75, 1.6)), V((4.3, -1.55, -0.6)), V((3.6, -1.0, -1.85))], "hand", claw=0.85, **look)
    w.bone("horns", wrist, wrist + V((0.2, 0.0, 1.6)), "hand", "arm", stiffness=0.95, delay=0.1)
    horn(w, "metal", wrist + V((0.0, 0, 0.05)), [V((-0.75, 0.0, 0.6)), V((-1.05, 0.15, 1.6)), V((-0.5, 0.35, 2.5))], 0.26, "horns", 6, 6)
    horn(w, "metal", wrist + V((0.25, 0, 0.05)), [V((0.35, 0.0, 0.7)), V((0.95, 0.15, 1.25)), V((1.85, 0.3, 1.45))], 0.2, "horns", 6, 5)
    side = [root, V((0.42, -0.4, -0.7)), V((0.7, -0.6, -1.5))]
    w.chain("side", side, None, "skin", stiffness=(0.9, 0.6), delay=(0.05, 0.2))

    us = [0, 0.1, 0.2, 0.29, 0.4, 0.5, 0.61, 0.72, 0.85, 1]
    edges = ([0.92, 0.5, 0.88, 0.42, 0.7, 1.08, 0.46, 0.86, 0.45, 0.9], [0.92, 0.46, 0.74, 1.1, 0.5, 0.92, 0.42, 0.8, 0.48, 0.92],
             [0.95, 0.5, 0.82, 1.2, 0.55, 1.02, 0.48, 0.9, 0.52, 0.95])
    sheets = [Sheet(w, between(w, one, two, torn(list(zip(us, e))), sag=0.25, folds=2, deep=0.07), us, 6)
              for one, two, e in (("f1", "f2", edges[0]), ("f2", "f3", edges[1]))]
    sheets.append(Sheet(w, body_skin(w, "f3", [wrist, V((3.4, -1.35, 2.5)), elbow, root], side, "side", torn(list(zip(us, edges[2]))), sag=0.25, folds=2, deep=0.07), us, 6))
    for s, i, j in zip(sheets, (5, 3, 6), (2, 2, 2)):
        s.hole(i, j, 2, 1, 0.14)
    for s, i, j in zip(sheets, (5, 3, 6), (2, 2, 2)):
        s.draw("body", hide, crease=30)
        s.hem("light", 0.26, [0.9, 1.0, 0.85, 1.0], inner=0.25)
        s.ring("light", i, j, 2, 1, 0.08)
        for path in ([(0.45, 0.05), (0.42, 0.3), (0.47, 0.6), (0.44, 0.85)], [(0.8, 0.12), (0.76, 0.4), (0.82, 0.75)]):
            s.strip("second", path, [0.09, 0.07, 0.0], 0.7, rise=0.03)
    ends = [w.bones[f"f{i}_3"]["tail"] for i in (1, 2, 3)]
    for i, (p, count, name) in enumerate(zip(ends, (4, 3, 3), ("k1", "k2", "k3"))):
        p = p + V((-0.05, 0.0, 0.25))
        chain(w, name, [p, p + V((0.12, -0.12, -0.24 * count)), p + V((0.05, -0.2, -0.48 * count))], count, f"f{i + 1}_3", long=0.66, wide=0.42, wire=0.065, shade=SCORCHED, hot="light")

    w.point("Tip", (8.2, -0.5, 1.0))
    w.point("Edge", (6.2, -1.0, -0.6))
    w.point("Aura", (0, -0.6, 0.6))
    poses(w)


def poses(w):
    w.poses["up"] = aim_all(w, {}, [("arm1", 50, 28), ("arm2", 66, 14), ("hand", 40, 6), ("f1_1", 34, 0), ("f2_1", -14, 6), ("f3_1", -52, 14)])
    w.poses["down"] = aim_all(w, {}, [("arm1", 4, 24), ("arm2", 14, 8), ("hand", -20, -4), ("f1_1", -30, -10), ("f2_1", -66, -4), ("f3_1", -94, 6)])
    w.poses["settle"] = aim_all(w, {}, [("arm1", 34, 40), ("arm2", 62, 12), ("hand", -20, 6), ("f1_1", -40, 6), ("f2_1", -66, 12), ("f3_1", -86, 18)])
    w.poses["fold"] = aim_all(w, {}, [("arm1", 44, 44), ("arm2", 82, 8), ("hand", -50, 10)] + fingers({"f1": (-60, -82, -100), "f2": (-68, -84, -95), "f3": (-76, -87, -92)}, (28, 24, 12)))
    for pose in ("up", "down", "settle", "fold"):  # chains hang down, whatever the fingers do
        aim_all(w, w.poses[pose], [(f"k{i}_{j}", -86, 60 if pose == "fold" else 6) for i in (1, 2, 3) for j in (1, 2)])
