"""Fire (rare): feathers that are burning up. Charred quills with a glowing core, wide gaps, and every feather ends in its own
tongue of flame that licks upward; flames stand on the arm like on a burning branch."""
from mathutils import Vector

from bird_parts import down_on, stand
from kit import key, lerp, smooth, way

V = Vector
CHAR = [(0.2, 0.17, 0.17), (0.42, 0.32, 0.3), (0.85, 0.75, 0.7), 1.0]


def lick(q):
    return 0.2 + 0.8 * smooth(q * 2.2)


def build(w):
    root, elbow, wrist, end = V((0.4, -0.15, 0.0)), V((1.75, -0.75, 0.15)), V((2.7, -1.05, 1.9)), V((3.95, -1.25, 2.25))
    w.arm(root, elbow, wrist, end)
    arm = w.follow("arm")

    # ---- charred feathers, long and short in turn; the ends turn up
    base = [end, V((3.35, -1.17, 2.15)), wrist, V((2.25, -0.95, 1.1)), elbow, V((0.8, -0.36, 0.05))]
    flight = dict(base=base, angle=[22, -6, -34, -54, -68, -82], length=[4.9, 5.3, 4.7, 3.8, 3.1, 2.3], back=[16, 15, 13, 12, 12, 14],
                  bend=[(-24, -136), (-6, -170), (4, -180), (10, -176), (14, -164), (12, -134)], curl=[16, 18, 18, 18, 16, 14])
    groups = w.row_bones([(0.0, "f1", 3, "hand"), (0.18, "f2", 3, "hand"), (0.36, "f3", 3, "hand"), (0.52, "f4", 3, "arm2"),
                          (0.68, "f5", 3, "arm2"), (0.84, "f6", 2, "arm1"), (1.0, "f7", 2, "arm1")], **flight)
    sizes = (1.0, 0.76, 0.96, 0.68, 1.04, 0.8, 0.94, 0.7, 1.0, 0.74, 0.95, 0.78, 0.9)

    def burning(i, u, v):
        v["length"] *= sizes[i]
        if i < 6:
            v["steps"] = 8
        return v
    tips = w.row(13, "second", width=[0.6, 0.72, 0.76, 0.72, 0.64, 0.54], groups=groups, roll=12, stack=0.014, steps=7, tip=0.3, point=1.25, lead=0.4,
                 shade=CHAR, each=burning,
                 inlays=[dict(slot="body", start=0.42, end=1.05, width=0.86, steps=4, point=2.0, grow=lick, shade=[(0.7, 0.45, 0.4), 1.0, 1.0]),
                         dict(slot="light", start=0.1, end=1.09, width=0.4, steps=5, point=2.4, rise=0.03, grow=lambda q: 0.22 + 0.78 * smooth((q - 0.45) / 0.35),
                              shade=[(0.75, 0.35, 0.2), (0.9, 0.5, 0.3), (1.0, 0.8, 0.6), 1.0])], **flight)
    # loose tongues between them, thinner and more curled
    tongue = dict(flight, bend=[(30, -250), (44, -280), (54, -280), (58, -260), (54, -230), (40, -200)])

    def loose(i, u, v):
        v["length"] *= (0.98, 0.8, 1.06, 0.86)[i % 4]
        if i % 3 == 1:  # the hottest ones: orange at the foot, yellow only at the end
            v.update(slot="light", shade=[(0.6, 0.2, 0.05), (0.95, 0.38, 0.14), (1.0, 0.62, 0.35), 1.0], width=v["width"] * 0.8)
        return v
    w.row(11, "body", width=[0.32, 0.36, 0.38, 0.36, 0.32, 0.28], groups=groups, roll=12, stack=0.014, lift=-0.06, steps=5, tip=0.6, point=1.4, root=0.1,
          first=0.04, last=0.96, shade=[(0.3, 0.16, 0.14), (0.6, 0.36, 0.3), 1.0, 1.0], each=loose, **tongue)

    # ---- charred coverts with ember edges
    def cover(share):
        return lambda u: w.mix(arm, w.between(groups, u), lambda t: share * (0.35 + 0.65 * t))
    angle = [20, -9, -38, -58, -72, -86]
    w.row(11, "second", base, angle, [2.0, 2.1, 1.95, 1.7, 1.45, 1.1], [0.6, 0.68, 0.7, 0.66, 0.58, 0.48], weights_at=cover(0.6), lift=0.11,
          back=[14, 13, 11, 9, 9, 10], roll=12, bend=(24, -90), curl=16, steps=4, tip=0.4, point=1.4, shade=[(0.25, 0.2, 0.2), (0.45, 0.36, 0.34), (0.7, 0.55, 0.5)],
          inlays=[dict(slot="body", start=0.5, end=1.05, width=0.6, steps=2, point=1.7, grow=lick, shade=[(0.6, 0.35, 0.3), 1.0])], jitter=2)
    w.row(13, "second", base, angle, [1.1, 1.15, 1.1, 1.0, 0.9, 0.75], [0.46, 0.52, 0.54, 0.5, 0.46, 0.4], weights_at=cover(0.3), lift=0.22,
          back=[10, 9, 7, 5, 5, 5], roll=10, bend=(10, -50), curl=18, steps=3, tip=0.4, point=1.5, shade=[(0.22, 0.18, 0.18), (0.62, 0.48, 0.44)], jitter=4)

    # ---- the arm: a burnt branch; flames of every size stand on it
    bones = [root, root.lerp(elbow, 0.5) + V((0, 0, -0.08)), elbow, V((2.2, -0.95, 1.1)), wrist, end]
    w.tube("second", bones, [0.16, 0.19, 0.2, 0.18, 0.17, 0.05], 6, steps=7, shade=[0.4, 0.6, 0.7], weights=arm)
    for i in range(9):
        u = 0.14 + i * 0.081
        size = (0.8, 1.4, 1.0, 1.9, 1.2, 2.5, 1.4, 2.2, 1.3)[i]
        w.feather("body" if i % 2 else "second", key(bones, u) + V((0, -0.1, 0.06)), way(key([84, 92, 84, 48], i / 8) + (0, 9, -9)[i % 3], 18), size, 0.32 + 0.06 * size, bend=(50, -130) if i % 2 else (-40, 90),
                  curl=8, steps=5, tip=0.35, point=1.3, shade=[(0.4, 0.25, 0.22), (0.85, 0.7, 0.65), 1.0], weights=arm if i < 5 else "arm2", roll=8,
                  inlays=[dict(slot="light", start=0.25, end=1.05, width=0.42, steps=3, point=1.7, shade=[(0.85, 0.45, 0.28), 1.0])])
    down_on(w, bones, 11, ("second",), [0.5, 0.62, 0.7, 0.75, 0.85], [0.32, 0.36, 0.38, 0.36, 0.3], [-80, -64, -44, -20, 24], 0.24, point=1.5, shade=[(0.25, 0.2, 0.2), (0.62, 0.48, 0.44)])
    # front side
    w.row(9, "second", [b + V((-0.06, 0, 0.12)) for b in base], [19, -10, -40, -60, -74, -88], [1.9, 2.0, 1.8, 1.6, 1.4, 1.0], [0.66, 0.74, 0.76, 0.7, 0.62, 0.5],
          weights_at=cover(0.35), lift=-0.2, back=[15, 13, 10, 9, 9, 10], roll=-10, curl=12, steps=2, tip=0.4, point=1.4, under=1.0,
          shade=[(0.4, 0.3, 0.3), (0.8, 0.65, 0.6), 1.0], jitter=3)

    w.point("Tip", tips[2][-1][1])
    w.point("Aura", (0, -0.6, 0.9))
    w.poses["up"], w.poses["down"] = w.flap(1, arm=(17, 9, 8)), w.flap(-1, arm=(42, 14, 8))
    stand(w, "settle", {"arm1": (10, 28), "arm2": (72, 14), "hand": (-50, 26)}, [-94, -92, -90, -90, -92], [45, 16])
    stand(w, "fold", {"arm1": (42, 30), "arm2": (84, 16), "hand": (-56, 24)}, [-78, -84, -88], [16, 10])
