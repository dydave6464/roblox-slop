"""Starter (common): the wings of a small hawk that has seen a few fights. Short and broad, five free finger feathers,
barred grey feathers; one finger is broken off, one has grown again in clear blue."""
from mathutils import Vector

from bird_parts import down_on, stand
from kit import smooth, way

V = Vector


def build(w):
    root, elbow, wrist, end = V((0.35, -0.15, 0.05)), V((1.25, -0.55, 0.2)), V((1.75, -0.75, 1.6)), V((2.45, -0.88, 1.85))
    w.arm(root, elbow, wrist, end)
    arm = w.follow("arm")

    # ---- five fingers and the closed rest of the hand; u = 0 the outermost
    base = [end, V((2.12, -0.83, 1.75)), wrist, V((1.5, -0.66, 1.0)), elbow, V((0.55, -0.27, 0.1))]
    flight = dict(base=base, angle=[50, 8, -32, -58, -72, -84], length=[2.6, 3.0, 2.2, 1.75, 1.6, 1.35], back=[16, 14, 12, 10, 10, 12],
                  bend=[(20, -74), (22, -70), (20, -48), (14, -36), (12, -28), (8, -20)], curl=[20, 18, 16, 14, 12, 10])
    groups = w.row_bones([(0.0, "f1", 2, "hand"), (0.1, "f2", 2, "hand"), (0.2, "f3", 2, "hand"), (0.32, "f4", 2, "hand"),
                          (0.5, "f5", 2, "arm2"), (0.7, "f6", 2, "arm2"), (1.0, "f7", 2, "arm1")], **flight)
    bars = [0.3, 0.6, 0.36, 1.0, 0.42, 1.0, 1.0]
    grown = dict(slot="light", start=0.68, end=1.03, width=0.86, steps=2, point=2.2, grow=lambda q: smooth(q * 2 + 0.2), shade=[0.42, 0.85])  # pale blue-grey ends

    def flying(i, u, v):
        if i < 5:  # fingers: broad at the root, then cut narrow
            v.update(profile=[0.4, 0.85, 1.0, 0.95, 0.6, 0.52, 0.42, 0.0], steps=7, shade=[0.4, 0.8, 0.95, 0.45, 1.0, 0.5, 1.0, 1.0],
                     inlays=[dict(grown, start=0.72, width=0.5, steps=2)])
            v["length"] *= (0.95, 1.0, 1.02, 0.98, 0.94)[i]
        if i == 3:  # new
            v["slot"], v["shade"] = "light", [0.35, 0.6, 0.8, 0.95]
            v["inlays"] = ()
        if i == 1:  # broken
            v["length"] *= 0.72
            v.update(profile=[0.4, 0.85, 1.0, 1.0, 0.85, 0.72], steps=6, inlays=(), notches=[(0.72, "lead", 0.55), (0.86, "trail", 0.5)], shade=[0.4, 0.8, 0.5, 1.0, 0.5, 0.35])
        return v
    tips = w.row(14, "body", width=[0.5, 0.56, 0.58, 0.58, 0.54, 0.48], groups=groups, roll=12, stack=0.012, steps=6, tip=0.62, point=2.0,
                 shade=bars, inlays=[grown], each=flying, **flight)

    # ---- coverts
    def cover(share):
        return lambda u: w.mix(arm, w.between(groups, u), lambda t: share * (0.35 + 0.65 * t))
    angle = [54, 22, -16, -54, -74, -88]
    w.row(13, "second", base, angle, [1.35, 1.5, 1.45, 1.3, 1.15, 0.9], [0.46, 0.52, 0.54, 0.54, 0.5, 0.42], weights_at=cover(0.85), lift=0.12,
          back=[16, 14, 12, 10, 10, 12], roll=12, bend=(8, -24), curl=[20, 18, 16, 16, 16, 14], steps=4, tip=0.55, point=1.9, shade=[0.3, 0.7, 0.5, 1.0],
          inlays=[dict(grown, start=0.74, width=0.7, shade=[0.36, 0.62])])
    w.row(14, "body", base, angle, [0.8, 0.86, 0.84, 0.78, 0.7, 0.6], [0.36, 0.4, 0.42, 0.42, 0.38, 0.32], weights_at=cover(0.55), lift=0.22,
          back=[15, 13, 11, 9, 9, 11], roll=10, curl=18, steps=3, tip=0.5, point=1.8, shade=[0.3, 0.62, 1.0], jitter=3)
    bones = [root, elbow, V((1.4, -0.68, 0.95)), wrist, end]
    w.tube("second", bones, [0.12, 0.14, 0.14, 0.13, 0.03], 6, steps=6, shade=[0.6, 0.9, 1.0], weights=arm)
    down_on(w, bones, 17, ("second", "body"), [0.42, 0.5, 0.55, 0.62, 0.7], [0.26, 0.3, 0.3, 0.3, 0.26], [-78, -66, -46, -14, 28], 0.27, shade=[0.45, 1.0])
    for i in range(3):  # alula
        w.feather("body", wrist + V((-0.05 + 0.1 * i, -0.2 - 0.03 * i, 0.08)), way(66 - 13 * i, 14), 0.95 - 0.13 * i, 0.24, bend=(10, -30), curl=8, steps=3, tip=0.5,
                  shade=[0.6, 1.0], weights=arm)
    w.row(11, "second", [b + V((-0.04, 0, 0.08)) for b in base], [50, 18, -22, -54, -76, -90], [1.5, 1.6, 1.5, 1.35, 1.2, 0.9], [0.46, 0.5, 0.52, 0.52, 0.48, 0.42],
          weights_at=cover(0.35), lift=-0.14, back=[15, 12, 9, 7, 7, 8], roll=-8, curl=10, steps=3, tip=0.5, under=1.0, shade=[0.6, 1.0])

    w.point("Tip", tips[2][-1][1])
    w.point("Aura", (0, -0.5, 0.7))
    w.poses["up"], w.poses["down"] = w.flap(1, arm=(24, 10, 6)), w.flap(-1, arm=(42, 16, 10))
    stand(w, "settle", {"arm1": (8, 28), "arm2": (68, 14), "hand": (-52, 26)}, [-66, -70, -76, -82, -88], [40, 14])
    stand(w, "fold", {"arm1": (40, 30), "arm2": (84, 16), "hand": (-58, 24)}, [-78, -84, -88], [16, 10])
