"""Ember (common): small round bat wings of charred skin. Three fingers; the free edge is burnt away like paper and still glows,
cracks of coal run from the bones into the skin."""
import math

from mathutils import Vector

from dragon_parts import SCORCHED, Sheet, aim_all, between, body_skin, finger, fingers, horn
from kit import lerp, smooth

V = Vector


def burnt(w, n, bulge, deep=0.12):
    """Edge like burnt paper: round as a whole, with uneven bites."""
    bites = [w.rng.uniform(0, deep) * (1.6 if i % 3 == 1 else 0.6) for i in range(n + 1)]
    bites[0] = bites[-1] = 0

    def reach(u):
        x = u * n
        i = min(int(x), n - 1)
        return 0.93 + bulge * math.sin(math.pi * u) - lerp(bites[i], bites[i + 1], x - i)
    return reach


def char(u, t):
    """Warm in the middle of the skin, black along the bones and at the burnt edge."""
    bone = 0.35 + 0.65 * smooth(math.sin(math.pi * u) * 1.5)
    edge = 1 - 0.75 * smooth((t - 0.62) / 0.3)
    c = max(0.2, (0.45 + 0.55 * smooth(t * 1.8)) * bone * edge)
    return c, c * 0.95, c * 0.92


def build(w):
    root, elbow, wrist, end = V((0.42, -0.15, 0.15)), V((1.25, -0.6, 0.35)), V((1.95, -0.95, 1.75)), V((2.15, -1.0, 1.9))
    w.arm(root, elbow, wrist, end)
    w.tube("second", [root, V((0.8, -0.42, 0.16)), elbow, V((1.6, -0.82, 1.0)), wrist, end], [0.17, 0.15, 0.17, 0.13, 0.17, 0.08], 7, steps=9,
           shade=[0.6, 0.9, 0.95], weights=w.follow("arm"))
    finger(w, "f1", [wrist, V((3.3, -1.25, 2.75)), V((4.6, -1.45, 2.5)), V((5.25, -1.5, 1.45))], "hand", 0.13, 0.045, claw=0.5, spurs=[(0.36, 0.3), (0.68, 0.26)], tint=SCORCHED)
    finger(w, "f2", [wrist, V((3.0, -1.45, 1.35)), V((4.0, -1.75, 0.35)), V((4.35, -1.75, -0.85))], "hand", 0.115, 0.04, claw=0.45, tint=SCORCHED)
    finger(w, "f3", [wrist, V((2.25, -1.35, 0.6)), V((2.6, -1.6, -0.6)), V((2.35, -1.45, -1.75))], "hand", 0.11, 0.04, claw=0.42, tint=SCORCHED)
    w.bone("thumb", wrist, wrist + V((-0.1, 0.1, 0.8)), "hand", "arm", stiffness=0.9, delay=0.1)
    horn(w, "metal", wrist + V((0, 0, 0.05)), [V((-0.16, 0.05, 0.4)), V((0.06, 0.12, 0.85))], 0.12, "thumb", tint=SCORCHED)
    horn(w, "second", elbow + V((0, 0, -0.05)), [V((0.2, -0.3, -0.12)), V((0.1, -0.62, -0.05))], 0.12, "arm1", 5, 3)
    w.chain("side", [root, V((0.42, -0.35, -0.55)), V((0.6, -0.5, -1.3))], None, "skin", stiffness=(0.9, 0.6), delay=(0.05, 0.2))

    sheets = []
    for one, two, n, bulge in (("f1", "f2", 10, 0.12), ("f2", "f3", 9, 0.12)):
        sheets.append((Sheet(w, between(w, one, two, burnt(w, n, bulge), sag=0.22, folds=1, deep=0.05), n, 5), n))
    n = 8
    sheets.append((Sheet(w, body_skin(w, "f3", [wrist, V((1.6, -0.82, 1.0)), elbow, root], [root, V((0.42, -0.35, -0.55)), V((0.6, -0.5, -1.3))], "side",
                                      burnt(w, n, 0.02), sag=0.16, folds=1, deep=0.05), n, 5), n))
    sheets[0][0].hole(5, 2, 2, 2)
    sheets[1][0].hole(5, 3, 1, 2)
    for k, (s, n) in enumerate(sheets):
        s.draw("body", char)
        s.hem("light", [w.rng.uniform(0.16, 0.34) for _ in range(n + 1)], [w.rng.uniform(0.75, 1) for _ in range(n + 1)], inner=0.14)
        cracks = ([(0.02, 0.4), (0.2, 0.5), (0.3, 0.44), (0.42, 0.62), (0.4, 0.8)], [(0.98, 0.45), (0.82, 0.56), (0.72, 0.5), (0.62, 0.7)],
                  [(0.5, 0.18), (0.46, 0.3), (0.55, 0.38), (0.52, 0.52), (0.66, 0.72), (0.62, 0.92)])
        for c in cracks:
            s.strip("light", c, [0.02, 0.09, 0.05, 0.0], [(0.6, 0.45, 0.4), 1.0, (0.7, 0.5, 0.4)])
    sheets[0][0].ring("light", 5, 2, 2, 2, 0.13)
    sheets[1][0].ring("light", 5, 3, 1, 2, 0.11)

    w.point("Tip", (5.25, -1.5, 1.45))
    w.point("Edge", (4.0, -1.7, -0.6))
    w.point("Aura", (0, -0.5, 0.4))
    poses(w)


def poses(w):
    w.poses["up"] = aim_all(w, {}, [("arm1", 42, 25), ("arm2", 78, 12), ("hand", 60, 10), ("f1_1", 62, 14), ("f2_1", 26, 20), ("f3_1", -22, 24)])
    w.poses["down"] = aim_all(w, {}, [("arm1", -8, 22), ("arm2", 22, 8), ("hand", 0, 4), ("f1_1", -4, 6), ("f2_1", -44, 8), ("f3_1", -84, 12)])
    w.poses["settle"] = aim_all(w, {}, [("arm1", 30, 40), ("arm2", 74, 14), ("hand", 10, 20), ("f1_1", -28, 24), ("f2_1", -50, 24), ("f3_1", -74, 26)])
    w.poses["fold"] = aim_all(w, {}, [("arm1", 40, 40), ("arm2", 86, 10), ("hand", -40, 16)] + fingers({"f1": (-64, -82, -98), "f2": (-70, -84, -95), "f3": (-76, -86, -92)}))
