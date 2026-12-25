"""Pathfinder (legendary): long slim wings of white and gold, like those of an albatross. A compass star turns on the wrist,
two guide feathers trail from it."""
from mathutils import Vector

from bird_parts import down_on, stand, star
from kit import key, smooth, way

V = Vector


def build(w):
    root, elbow, wrist, end = V((0.4, -0.15, 0.05)), V((1.7, -0.85, 1.35)), V((4.0, -1.3, 3.55)), V((6.2, -1.55, 3.85))
    w.arm(root, elbow, wrist, end)
    arm = w.follow("arm")

    # ---- flight feathers: long blades on the hand, short ones on the arm
    base = [end, V((5.2, -1.45, 3.78)), wrist, V((2.85, -1.1, 2.5)), elbow, V((0.85, -0.4, 0.45))]
    flight = dict(base=base, angle=[10, -10, -34, -60, -70, -80], length=[5.2, 4.9, 3.9, 2.7, 2.4, 2.0], back=[14, 14, 12, 10, 10, 12],
                  bend=[(-10, 58), (-8, 60), (0, 46), (12, -6), (12, -20), (8, -16)], curl=[20, 20, 18, 16, 14, 12])
    groups = w.row_bones([(0.0, "f1", 3, "hand"), (0.13, "f2", 3, "hand"), (0.27, "f3", 3, "hand"), (0.42, "f4", 2, "hand"),
                          (0.6, "f5", 2, "arm2"), (0.8, "f6", 2, "arm2"), (1.0, "f7", 2, "arm1")], **flight)
    white = [(0.4, 0.42, 0.5), (0.68, 0.7, 0.78), (0.9, 0.9, 0.92), 0.95]
    tips = w.row(18, "body", width=[0.6, 0.72, 0.74, 0.64, 0.58, 0.52], groups=groups, roll=12, stack=0.012, steps=5, tip=0.5, point=1.5, lead=0.32, shade=white,
                 inlays=[dict(slot="second", start=0.62, end=1.02, width=0.7, steps=3, point=1.8, grow=lambda q: smooth(q * 1.8 + 0.05), shade=[(0.8, 0.75, 0.7), 1.0]),
                         dict(start=0.4, end=0.97, width=0.13, steps=3, point=2.0, rise=0.035, shade=[(0.8, 0.65, 0.5), 1.0])], **flight)

    # ---- coverts: gold, white, gold
    def cover(share):
        return lambda u: w.mix(arm, w.between(groups, u), lambda t: share * (0.35 + 0.65 * t))
    angle = [9, -12, -38, -64, -74, -84]
    w.row(17, "second", base, angle, [2.6, 2.5, 2.1, 1.55, 1.4, 1.1], [0.52, 0.6, 0.62, 0.56, 0.5, 0.44], weights_at=cover(0.65), lift=0.13, back=[14, 14, 12, 10, 10, 11], roll=12,
          bend=(4, 20), curl=20, steps=4, tip=0.5, point=1.6, shade=[(0.4, 0.32, 0.3), 0.75, 1.0])
    w.row(18, "body", base, angle, [1.5, 1.5, 1.3, 1.05, 0.95, 0.8], [0.44, 0.5, 0.52, 0.48, 0.44, 0.38], weights_at=cover(0.35), lift=0.25, back=[13, 12, 10, 8, 8, 9], roll=12,
          curl=20, steps=3, tip=0.45, point=1.6, shade=[(0.42, 0.44, 0.52), (0.78, 0.79, 0.84), 0.95], jitter=1)
    bones = [root, elbow, V((2.8, -1.1, 2.55)), wrist, end]
    w.tube("body", bones, [0.17, 0.19, 0.18, 0.18, 0.04], 6, steps=8, shade=[(0.6, 0.64, 0.74), 0.9], weights=arm)
    down_on(w, bones, 24, ("body",), [0.55, 0.66, 0.72, 0.8, 0.95, 1.1], [0.32, 0.36, 0.38, 0.38, 0.34, 0.28], [-76, -66, -58, -44, -8, 8], 0.3, point=1.6,
            shade=[(0.5, 0.52, 0.6), 0.95])
    w.row(14, "body", [b + V((-0.06, 0, 0.12)) for b in base], [8, -14, -42, -66, -76, -86], [2.4, 2.4, 2.0, 1.6, 1.4, 1.1], [0.56, 0.64, 0.66, 0.6, 0.54, 0.46], weights_at=cover(0.4),
          lift=-0.18, back=[13, 12, 9, 8, 8, 9], roll=-10, curl=12, steps=3, tip=0.45, point=1.6, under=1.0, shade=[(0.6, 0.64, 0.74), 0.95])

    for i in range(8):  # they lie back along the front edge
        t = i / 7
        w.feather("second" if i % 3 == 2 else "body", key(bones, 0.14 + 0.5 * t) + V((-0.04, -0.12, 0.08)), way(key([56, 58, 52, 30], t), 16), key([0.8, 1.2, 1.5, 1.3], t), 0.34,
                  bend=(-10, 50), curl=8, steps=4, tip=0.4, point=1.4, roll=8, shade=[(0.6, 0.62, 0.7), 0.95], weights=arm)

    # ---- guide feathers from the wrist, each ends in a needle
    for i, pts in enumerate((
            [V((4.1, -1.65, 3.4)), V((4.5, -2.3, 1.9)), V((5.3, -3.1, 0.6)), V((6.5, -3.9, -0.3)), V((7.9, -4.6, -0.7)), V((9.3, -5.1, -0.6))],
            [V((3.9, -1.65, 3.3)), V((3.9, -2.2, 1.7)), V((4.2, -2.9, 0.2)), V((4.9, -3.7, -1.0)), V((5.9, -4.4, -1.7)), V((7.0, -5.0, -1.8))])):
        name = f"g{i + 1}"
        w.chain(name, [key(pts, k / 4) for k in range(5)], "arm2", "ribbon", stiffness=(0.5, 0.15), delay=(0.35, 0.6))
        up = V((0, -1, 0.6))
        w.feather("body", None, None, 0, 0.74, normal=up, path=pts, steps=14, lead=0.5, sweep=0.35, droop=0.05, shade=white, weights=name,
                  profile=[0.3, 0.44, 0.46, 0.42, 0.38, 0.36, 0.4, 0.62, 1.0, 0.62, 0.0],
                  inlays=[dict(slot="second", start=0.03, end=0.8, width=0.14, lead=0.5, steps=9, shade=[0.8, 1.0]),
                          dict(slot="second", start=0.68, end=1.03, width=0.74, lead=0.5, steps=5, point=1.5, rise=0.03, grow=lambda q: smooth(q * 2.4 + 0.02)),
                          dict(slot="light", start=0.74, end=0.96, width=0.26, lead=0.5, steps=3, point=1.5, rise=0.055, grow=lambda q: smooth(q * 2.4 + 0.05))])

    # ---- the compass
    middle = wrist + V((0.0, -0.62, -0.02))
    w.bone("compass", middle, middle + V((0, -0.5, 0)), "arm2", "engine", V((0, 0, 1)), 1.0, 0.1)
    w.lathe("second", [(-0.1, 0.5), (0.0, 0.66), (0.08, 0.64), (0.1, 0.56), (0.04, 0.52)], middle, V((0, -1, 0)), 16, [0.5, 0.8, 1.0, 1.0, 0.3], "arm2")
    star(w, "second", middle + V((0, -0.06, 0)), V((0, -1, 0)), V((0.7, 0, 0.7)), [0.78] * 4, 0.24, 0.14, "compass", 1.0, 0.62)
    star(w, "light", middle + V((0, -0.1, 0)), V((0, -1, 0)), V((0, 0, 1)), [1.5, 1.02, 1.02, 1.02], 0.17, 0.2, "compass", 1.0, 0.62)
    w.notes["compass"] = "turn the bone compass about its Y; its Z is the long needle (up at rest)"

    w.point("Tip", tips[0][-1][1])
    w.point("Compass", middle + V((0, -0.2, 0)))
    w.point("Aura", (0, -0.6, 1.3))
    w.poses["up"], w.poses["down"] = w.flap(1, arm=(20, 10, 8)), w.flap(-1, arm=(44, 14, 8))
    for g, first in (("g1", -4), ("g2", 4)):  # in flight a part of this counts at every height of the arm: small, or they fly above the wing
        for bone, turn in zip(w.chains[g], ((-4, 0, first), (-3, 0, 0), (-3, 0, -2), (-3, 0, -4))):
            w.poses["down"][bone] = turn
    low = {"g1": [(-78, 30), (-70, 38), (-52, 46), (-24, 44)], "g2": [(-92, 34), (-88, 42), (-76, 50), (-46, 50)]}
    stand(w, "settle", {"arm1": (20, 28), "arm2": (66, 14), "hand": (-34, 22)}, [-66, -70, -76, -82, -88], [36, 14], trail=low)
    stand(w, "fold", {"arm1": (44, 30), "arm2": (84, 16), "hand": (-60, 24)}, [-78, -84, -88], [16, 10], trail=low)
