"""Phoenix (mythical): the great fire bird. One sweep of flight feathers with flame tongues between them, three rows of coverts,
licks of flame on the leading edge, two long tail plumes with eyes a side."""
from mathutils import Vector

from kit import key, lerp, smooth, way

PAIR = 14000
V = Vector


def flame(q):
    return 0.12 + 0.88 * smooth((q - 0.3) / 0.45)


def build(w):
    root, elbow, wrist, end = V((0.4, -0.15, 0.05)), V((2.2, -1.0, 1.05)), V((3.9, -1.35, 3.7)), V((6.0, -1.6, 4.5))
    w.arm(root, elbow, wrist, end)

    # ---- flight feathers: u = 0 the outermost, 1 at the shoulder
    base = [end, V((5.0, -1.5, 4.25)), wrist, V((3.05, -1.2, 2.4)), elbow, V((0.95, -0.42, 0.3))]
    flight = dict(base=base, angle=[40, 14, -14, -45, -63, -78], length=[7.1, 7.7, 7.1, 5.8, 4.5, 3.4], back=[15, 14, 12, 10, 10, 12],
                  bend=[(40, -110), (44, -112), (46, -108), (44, -100), (36, -84), (22, -56)], curl=[18, 18, 18, 18, 16, 14])
    groups = w.row_bones([(0.0, "f1", 3, "hand"), (0.14, "f2", 3, "hand"), (0.28, "f3", 3, "hand"), (0.42, "f4", 3, "arm2"),
                          (0.56, "f5", 3, "arm2"), (0.7, "f6", 2, "arm2"), (0.85, "f7", 2, "arm1"), (1.0, "f8", 2, "arm1")], **flight)

    def uneven(i, u, v):
        v["length"] *= (1.0, 0.93)[i % 2]
        if i == 0:
            v["notches"] = ()  # the outermost edge stays one clean line
        return v
    quills = w.row(19, "body", width=[0.86, 1.0, 1.08, 1.05, 0.95, 0.8], groups=groups, roll=12, stack=0.012, steps=6, tip=0.36, point=1.35, lead=0.34,
          shade=[(0.4, 0.3, 0.3), (0.62, 0.5, 0.48), (0.95, 0.85, 0.8), 1.0], notches=[(0.74, "trail", 0.6)], each=uneven,
          inlays=[dict(slot="light", start=0.3, end=1.04, width=0.36, point=1.8, shade=[(0.8, 0.5, 0.36), (0.95, 0.75, 0.6), 1.0], grow=flame)],
          **flight)
    tongues = dict(flight, bend=[(52, -150), (56, -150), (56, -140), (54, -130), (44, -110), (30, -80)], length=[k * 1.02 for k in flight["length"]])
    w.row(16, "light", width=[0.42, 0.46, 0.48, 0.44, 0.4, 0.34], groups=groups, roll=12, stack=0.012, lift=-0.05, steps=5, tip=0.7, point=1.3,
          root=0.1, first=0.028, last=0.972, shade=[(0.4, 0.2, 0.2), (0.6, 0.3, 0.2), (0.85, 0.5, 0.36), 1.0], **tongues)

    # ---- coverts, each row nearer to the player and softer than the arm
    arm = w.follow("arm")

    def cover(share):
        return lambda u: w.mix(arm, w.between(groups, u), lambda t: share * t)
    angle = [41, 12, -18, -48, -66, -82]
    w.row(17, "second", base, angle, [3.5, 3.6, 3.4, 2.9, 2.4, 1.9], [0.9, 1.0, 1.0, 0.92, 0.82, 0.66], weights_at=cover(0.7), lift=0.12,
          back=[13, 11, 9, 7, 6, 8], roll=12, bend=(26, -70), curl=14, steps=5, tip=0.4, point=1.4, shade=[(0.5, 0.45, 0.45), 0.8, 1.0], each=uneven,
          inlays=[dict(slot="body", start=0.4, end=1.03, width=0.62, point=1.8, grow=flame, shade=[(0.75, 0.5, 0.5), 1.0])])
    w.row(18, "body", base, angle, [2.05, 2.1, 1.95, 1.7, 1.45, 1.2], [0.74, 0.8, 0.8, 0.74, 0.68, 0.56], weights_at=cover(0.4), lift=0.24, back=[10, 8, 6, 4, 4, 4], roll=12,
          bend=(18, -46), curl=16, steps=4, tip=0.4, point=1.4, shade=[(0.5, 0.36, 0.34), (0.8, 0.7, 0.66), 1.0], jitter=1,
          inlays=[dict(slot="light", start=0.55, end=1.03, width=0.3, steps=2, point=1.6, shade=[(0.9, 0.6, 0.45), 1.0])])
    w.row(19, "second", base, angle, [1.1, 1.15, 1.05, 1.0, 0.9, 0.8], [0.58, 0.6, 0.6, 0.58, 0.52, 0.46], weights=arm, lift=0.34, back=[8, 6, 4, 2, 2, 2], roll=10,
          curl=20, steps=3, tip=0.4, shade=[0.55, 1.0], jitter=2)
    # the arm itself, and licks of flame that run back over its edge
    bones = [root, root.lerp(elbow, 0.5) + V((0, 0, -0.05)), elbow, V((2.95, -1.2, 2.4)), wrist, end]
    w.tube("second", bones, [0.18, 0.2, 0.2, 0.19, 0.18, 0.05], 6, steps=7, shade=[0.55, 0.8, 1.0], weights=arm)
    for i in range(8):
        u = 0.18 + i * 0.096
        size = key([0.8, 1.3, 1.9, 1.7], i / 7)
        w.feather("body" if i % 2 else "second", key(bones, u) + V((0, -0.12, 0.12)), way(key([68, 66, 62, 46], i / 7), 14), size, 0.42, bend=(30, -70), curl=8,
                  steps=5, tip=0.35, point=1.4, shade=[0.6, 0.9, 1.0], weights=arm, roll=8,
                  inlays=[dict(slot="light", start=0.35, end=1.04, width=0.4, steps=3, point=1.6, shade=[(0.9, 0.55, 0.4), 1.0])])

    # a tuft over the shoulder and the roots of the plumes
    for i, (x, z, a, long) in enumerate(((0.62, 0.2, -48, 1.0), (0.24, -0.38, -100, 1.5), (0.5, -0.22, -84, 1.6), (0.3, 0.12, -74, 1.35))):
        w.feather("second" if i % 2 else "body", V((x, -0.28 - 0.04 * i, z)), way(a, 24), long, 0.5, curl=-14, steps=3, tip=0.4, point=1.5, shade=[0.55, 1.0], weights="arm1")
    # three alula feathers at the wrist
    for i in range(3):
        w.feather("body", wrist + V((-0.1 + 0.3 * i, -0.38 + 0.05 * i, 0.05)), way(34 - 13 * i, 20), 1.75 - 0.2 * i, 0.4, bend=(20, -60), curl=10, steps=4, tip=0.4, roll=8,
                  shade=[0.6, 1.0], weights=arm, inlays=[dict(start=0.4, end=1.04, width=0.4, steps=3, point=1.6, shade=[(0.9, 0.55, 0.4), 1.0])])
    # small feathers on the front side, seen by everybody who meets the player
    w.row(15, "second", [b + V((-0.08, 0, 0.16)) for b in base], [36, 6, -26, -48, -70, -86], [1.9, 2.0, 1.8, 1.6, 1.4, 1.1], [0.72, 0.8, 0.8, 0.72, 0.62, 0.55], weights_at=cover(0.35), lift=-0.27,
          back=[14, 12, 9, 7, 7, 8], roll=-10, curl=12, steps=3, tip=0.4, point=1.4, under=1.0, shade=[0.6, 1.0], jitter=2)

    # ---- tail plumes: one long feather each, frayed, with an eye before the flaming end
    for i, pts in enumerate((
            [V((0.45, -0.2, -0.5)), V((0.6, -1.1, -1.75)), V((1.5, -2.1, -2.45)), V((3.0, -3.1, -2.55)), V((4.7, -4.0, -2.35)), V((6.2, -4.7, -1.8)), V((7.4, -5.1, -0.7))],
            [V((0.2, -0.2, -0.6)), V((0.2, -1.4, -1.85)), V((0.5, -2.8, -2.55)), V((1.1, -4.4, -2.7)), V((1.9, -5.9, -2.65)), V((2.7, -7.2, -2.3)), V((3.3, -8.1, -1.4))])):
        name = f"r{i + 1}"
        w.chain(name, [key(pts, k / 5) for k in range(6)], None, "ribbon", stiffness=(0.5, 0.15), delay=(0.35, 0.65))
        up = V((0, -1, 1.1))

        def ring(q):
            return smooth(q * 2.2 + 0.08)
        w.feather("body", None, None, 0, 1.25, normal=up, path=pts, steps=13, lead=0.5, profile=[0.1, 0.2, 0.3, 0.26, 0.3, 0.62, 1.0, 0.5, 0.0], sweep=0.5,
                  droop=0.03, notches=[(t, s, 0.6) for t, s in ((0.27, "trail"), (0.35, "lead"), (0.44, "trail"), (0.52, "lead"))],
                  shade=[(0.34, 0.2, 0.2), (0.7, 0.55, 0.55), 0.95, 1.0], weights=name,
                  inlays=[dict(start=0.05, end=0.66, width=0.06, shade=[(0.8, 0.5, 0.4), 1.0], lead=0.5),
                          dict(start=0.58, end=1.03, width=0.7, point=1.5, lead=0.5, sweep=0.5, rise=0.03, grow=ring, shade=[(0.85, 0.5, 0.36), 1.0, 1.0]),
                          dict(slot="second", start=0.645, end=0.89, width=0.46, steps=5, point=2.2, lead=0.5, sweep=0.5, rise=0.055, grow=ring, shade=[1.0, 0.8]),
                          dict(start=0.7, end=0.83, width=0.24, steps=4, point=2.2, lead=0.5, sweep=0.5, rise=0.08, grow=ring)])
        for k, (a, b, off) in enumerate(((0.12, 0.6, 0.3), (0.3, 0.8, -0.34))):  # flames that run beside it
            side = [key(pts, a + (b - a) * q / 4) + V((0.1 * off, 0, -off)) * smooth(q / 3) * 1.5 for q in range(5)]
            w.feather("light" if k else "second", None, None, 0, 0.26, normal=up, path=side, steps=5, lead=0.5, profile=[0.1, 0.9, 0.8, 0.5, 0.0],
                      shade=[(0.6, 0.3, 0.25), (0.9, 0.6, 0.45), 1.0], weights=name)
    w.point("Tip", quills[2][-1][1])
    w.point("Aura", (0, -0.6, 1.2))

    w.poses["up"] = w.flap(1, arm=(20, 8, 6))
    w.poses["down"] = down = w.flap(-1, arm=(48, 14, 8))
    for i in range(5):  # the plumes hang below the wings instead of before them
        w.aim(down, f"r1_{i + 1}", way((-72, -70, -66, -58, -46)[i], (30, 34, 36, 36, 30)[i]))
    for i in range(5):
        w.aim(down, f"r2_{i + 1}", way((-86, -86, -84, -78, -66)[i], (34, 40, 44, 44, 36)[i]))
    settle = w.poses["settle"] = {}  # standing: a cloak of feathers, wrists beside the head, tips above the floor
    for b, a, k in (("arm1", -20, 32), ("arm2", 80, 20), ("hand", -34, 44)):
        w.aim(settle, b, way(a, k), V((0.25, -1, 0)))
    for i, (a, k) in enumerate(((-57, 47), (-62, 48), (-67, 49), (-73, 48), (-78, 46), (-82, 47), (-86, 47), (-90, 45))):
        w.aim(settle, f"f{i + 1}_1", way(a, k), V((0.35, -1, 0.2)))
    fold = {}
    for b, a, k in (("arm1", 48, 30), ("arm2", 82, 22), ("hand", -52, 24)):
        w.aim(fold, b, way(a, k), V((0.5, -1, 0)))
    for i in range(8):
        w.aim(fold, f"f{i + 1}_1", way(-78 - i * 0.8, 18 - i), V((0.7, -1, 0)))
    w.poses["fold"] = fold
