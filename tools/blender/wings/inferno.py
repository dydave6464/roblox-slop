"""Inferno (rare): tall dragon wings. Wrist high above the head with a great thumb claw, four long bony fingers with claws, deep arches
between them; fire shines through the skin, so bones and veins stand dark in front of it."""
import math

from mathutils import Vector

from dragon_parts import SCORCHED, Sheet, aim_all, between, body_skin, finger, fingers, horn
from kit import key, lerp, smooth

V = Vector


def arch(deep, at=0.5):
    def reach(u):
        x = u ** (math.log(0.5) / math.log(at))
        return 0.97 - deep * math.sin(math.pi * x) ** 0.8
    return reach


def hide(u, t):
    c = lerp(0.35, 0.8, smooth(math.sin(math.pi * u) * 1.3)) * lerp(0.75, 1.0, t)
    return c, c * 0.95, c * 0.95


def fire(u, t):
    """Light through the skin: brightest low in the middle of a panel, gone at the bones and at the border, darker in the folds."""
    c = smooth(math.sin(math.pi * u) * 1.05) ** 1.4 * smooth(t / 0.7) * smooth((1 - t) / 0.45) * (0.88 + 0.12 * math.cos(math.pi * u * 8))
    return lerp(0.24, 1.0, c), lerp(0.22, 1.0, c), lerp(0.4, 1.0, c)


def build(w):
    root, elbow, wrist, end = V((0.42, -0.15, 0.15)), V((1.7, -0.85, 0.75)), V((2.35, -1.35, 3.9)), V((2.55, -1.4, 4.15))
    w.arm(root, elbow, wrist, end)
    bones = [root, V((1.0, -0.6, 0.3)), elbow, V((2.15, -1.15, 2.2)), wrist, end]
    w.tube("second", bones, [0.24, 0.23, 0.27, 0.2, 0.27, 0.12], 8, steps=11, shade=[0.55, 0.85, 1.0], weights=w.follow("arm"))
    look = dict(thick=0.19, thin=0.055, tint=SCORCHED)
    finger(w, "f1", [wrist, V((3.7, -1.65, 5.6)), V((5.6, -1.95, 6.0)), V((7.0, -2.0, 4.9))], "hand", claw=0.8, spurs=[(0.33, 0.5), (0.66, 0.42)], **look)
    finger(w, "f2", [wrist, V((4.2, -2.0, 4.2)), V((6.1, -2.4, 3.2)), V((7.0, -2.4, 1.3))], "hand", claw=0.75, spurs=[(0.33, 0.35)], **look)
    finger(w, "f3", [wrist, V((3.8, -2.0, 2.6)), V((5.0, -2.4, 0.8)), V((5.1, -2.3, -1.0))], "hand", claw=0.7, spurs=[(0.33, 0.3)], **look)
    finger(w, "f4", [wrist, V((2.95, -1.8, 2.0)), V((3.3, -2.1, -0.2)), V((2.9, -1.8, -2.0))], "hand", claw=0.65, **look)
    w.bone("thumb", wrist, wrist + V((-0.2, 0.3, 1.5)), "hand", "arm", stiffness=0.9, delay=0.1)
    horn(w, "metal", wrist + V((-0.02, 0, 0.0)), [V((-0.42, 0.15, 0.7)), V((-0.35, 0.4, 1.35)), V((0.1, 0.65, 1.8))], 0.24, "thumb", 6, 5, tint=SCORCHED)
    side = [root, V((0.42, -0.4, -0.8)), V((0.75, -0.6, -1.9))]
    w.chain("side", side, None, "skin", stiffness=(0.9, 0.6), delay=(0.05, 0.2))

    n = 8
    sheets = [Sheet(w, between(w, one, two, arch(deep), sag=0.32, folds=2, deep=0.06), n, 7)
              for one, two, deep in (("f1", "f2", 0.3), ("f2", "f3", 0.32), ("f3", "f4", 0.3))]
    sheets.append(Sheet(w, body_skin(w, "f4", [wrist, V((2.15, -1.15, 2.2)), elbow, root], side, "side", lambda u: 1 - 0.3 * math.sin(math.pi * u) ** 0.8,
                                     sag=0.25, folds=2), n, 7))
    for s in sheets:
        s.draw("body", hide)
        s.window("light", fire, 0, n, 0, 7)
        for path in ([(0.5, 0.06), (0.45, 0.28), (0.53, 0.52), (0.47, 0.72), (0.52, 0.95)], [(0.46, 0.3), (0.32, 0.46), (0.3, 0.64), (0.2, 0.84)],
                     [(0.52, 0.48), (0.66, 0.6), (0.68, 0.76), (0.8, 0.9)], [(0.31, 0.6), (0.38, 0.8)], [(0.49, 0.68), (0.6, 0.86)]):
            s.strip("second", path, [0.12, 0.09, 0.0], 0.55, rise=0.045)
        s.hem("light", 0.22, 0.85, inner=0.3)
    for t, long in ((0.3, 0.35), (0.5, 0.5), (0.72, 0.4)):  # thorns on the forearm
        horn(w, "second", key(bones, t) + V((-0.12, 0, 0.05)), [V((-0.35, -0.05, 0.2)) * long * 2, V((-0.5, -0.05, 0.55)) * long * 2], 0.11, "arm", 4, 2)

    w.point("Tip", (7.0, -2.0, 4.9))
    w.point("Edge", (5.6, -2.3, 0.6))
    w.point("Aura", (0, -0.6, 0.8))
    poses(w)


def poses(w):
    w.poses["up"] = aim_all(w, {}, [("arm1", 46, 28), ("arm2", 88, 14), ("hand", 70, 10), ("f1_1", 74, 14), ("f2_1", 44, 20), ("f3_1", 8, 24), ("f4_1", -34, 26)])
    w.poses["down"] = aim_all(w, {}, [("arm1", -2, 24), ("arm2", 26, 8), ("hand", 10, 4), ("f1_1", 14, 6), ("f2_1", -18, 8), ("f3_1", -48, 10), ("f4_1", -78, 12)])
    w.poses["settle"] = aim_all(w, {}, [("arm1", 26, 40), ("arm2", 74, 12), ("hand", 10, 20), ("f1_1", -26, 30), ("f2_1", -44, 28), ("f3_1", -60, 24), ("f4_1", -78, 22)])
    w.poses["fold"] = aim_all(w, {}, [("arm1", 34, 44), ("arm2", 86, 8), ("hand", -40, 16)] + fingers({"f1": (-62, -82, -98), "f2": (-67, -83, -95), "f3": (-72, -84, -92), "f4": (-77, -86, -90)}))
