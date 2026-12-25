"""Solar (rare): a golden half sun. The arm lies on a ring behind the back; straight feathers and waved flames stand on it in turn,
like the rays of an old sun sign. Both wings together are one sun."""
import math

from mathutils import Vector

from bird_parts import stand
from kit import BACK, smooth, way

V = Vector
SUN = V((0, 0, 0.75))  # middle of the ring, behind the head


def spot(angle, radius, back):
    return SUN + V((math.cos(math.radians(angle)) * radius, -back, math.sin(math.radians(angle)) * radius))


def build(w):
    w.arm(V((0.4, -0.2, -0.1)), spot(-24, 1.9, 0.6), spot(14, 2.15, 0.75), spot(50, 2.15, 0.8))
    arm = w.follow("arm")

    # ---- rays: u = 0 the highest
    angles = [68, 48, 26, 1, -26, -52, -78]
    base = [spot(a, r, b) for a, r, b in zip(angles, (1.85, 1.9, 1.95, 1.9, 1.8, 1.65, 1.5), (0.75, 0.78, 0.78, 0.75, 0.68, 0.6, 0.5))]
    flight = dict(base=base, angle=[70, 50, 28, 1, -32, -60, -84], length=[4.4, 6.9, 7.9, 6.7, 4.7, 3.2, 2.2], back=[14, 14, 13, 13, 13, 13, 13], curl=[10, 12, 14, 14, 12, 10, 8],
                  bend=[8, 2, -8, -22, -34, -36, -26])
    groups = w.row_bones([(0.0, "f1", 2, "hand"), (0.15, "f2", 3, "hand"), (0.32, "f3", 3, "hand"), (0.48, "f4", 3, "arm2"),
                          (0.64, "f5", 3, "arm2"), (0.82, "f6", 2, "arm1"), (1.0, "f7", 2, "arm1")], **flight)

    def lance(i, u, v):
        v["profile"] = [0.42, 0.54, 0.7, 0.9, 1.0, 0.84, 0.5, 0.0]
        v["notches"] = [((0.5, 0.6, 0.46)[i % 3], ("trail", "lead")[i % 2], 0.42)]
        return v
    rays = w.row(9, "body", width=[0.74, 0.94, 1.06, 1.0, 0.86, 0.7, 0.54], groups=groups, stack=0.012, steps=7, lead=0.5, sweep=0.15,
                 shade=[(0.4, 0.26, 0.2), (0.6, 0.46, 0.36), (0.9, 0.86, 0.8), 1.0], each=lance,
                 inlays=[dict(start=0.2, end=0.97, width=0.42, lead=0.5, steps=6, point=2.6, sweep=0.1, shade=[(0.8, 0.45, 0.25), (1.0, 0.8, 0.55), 1.0],
                              grow=lambda q: 0.2 + 0.8 * smooth((q - 0.4) / 0.4))], **flight)

    def waved(i, u, v):  # flames between the rays: an S from points
        d, long = way(v["angle"], v["back"]), v["length"] * 0.8
        side = way(v["angle"] - 90, 0)
        v["path"] = [v["base"] + d * (long * k / 6) + side * (0.24 * math.sin(k / 6 * math.pi * 2.6) * min(1, k / 2) + math.radians(v["bend"]) / 2 * long * (k / 6) ** 2) + BACK * (0.1 * (k / 6) ** 2 * long) for k in range(7)]
        v["profile"] = [0.6, 0.85, 1.0, 0.95, 0.85, 0.66, 0.42, 0.0]
        return v
    w.row(8, "second", width=[0.6, 0.7, 0.76, 0.7, 0.6, 0.5, 0.42], groups=groups, stack=0.012, lift=-0.07, steps=9, lead=0.5, sweep=0.1, first=0.0625, last=0.9375,
          shade=[(0.35, 0.28, 0.28), 0.6, 1.0, 1.0], each=waved,
          inlays=[dict(slot="body", start=0.5, end=1.03, width=0.5, lead=0.5, steps=4, point=1.6, sweep=0.1, shade=[(0.8, 0.5, 0.4), 1.0])], **flight)

    # ---- two rows of gold scales on the ring, round and close
    def cover(share):
        return lambda u: w.mix(arm, w.between(groups, u), lambda t: share * (0.35 + 0.65 * t))
    w.row(15, "second", base, flight["angle"], [1.7, 2.3, 2.6, 2.3, 1.8, 1.4, 1.0], [0.56, 0.68, 0.74, 0.7, 0.6, 0.5, 0.42], weights_at=cover(0.6), lift=0.1, back=11, lead=0.5,
          curl=12, steps=4, tip=0.5, point=1.8, shade=[(0.35, 0.28, 0.28), 0.8, 1.0],
          inlays=[dict(slot="body", start=0.45, end=1.02, width=0.66, steps=3, point=2.2, lead=0.5, shade=[(0.7, 0.55, 0.45), 1.0])])
    w.row(16, "body", base, flight["angle"], [0.95, 1.2, 1.35, 1.2, 1.0, 0.8, 0.65], [0.46, 0.56, 0.62, 0.58, 0.5, 0.42, 0.36], weights_at=cover(0.3), lift=0.2, back=8, lead=0.5,
          curl=14, steps=3, tip=0.45, point=2.0, shade=[(0.36, 0.24, 0.18), (0.8, 0.68, 0.58), 1.0])

    # ---- the ring stays on the back: gold with a light inner edge
    n = 14
    ring = [spot(a, 1.7, 1.12) for a in (91.5 - 183 * k / n for k in range(n + 1))]  # a little over the middle, so that no seam shows
    w.tube("body", ring, 0.17, 6, steps=n, flat=0.8, shade=0.95, weights="root")
    inner = [SUN + V((p.x * 0.9, p.y + 0.02, (p.z - SUN.z) * 0.9)) for p in ring]
    w.tube("light", inner, 0.06, 4, steps=n, shade=1.0, weights="root")
    for k in range(9):  # its own small rays, so that it is a whole sun when the wings go down
        a = 80 - 20 * k
        w.feather("body" if k % 2 else "second", spot(a, 1.72, 1.1), way(a, 8), 1.05 if k % 2 else 0.8, 0.44 if k % 2 else 0.36, lead=0.5, sweep=0.0, steps=2, tip=0.3, point=1.2, root=0.9,
                  shade=[(0.6, 0.45, 0.35), 1.0], weights="root")
    bones = [V((0.35, -0.2, -0.1)), V((1.0, -0.5, -0.2)), spot(-24, 1.9, 0.6), spot(14, 2.15, 0.75), spot(50, 2.15, 0.8)]
    w.tube("body", bones, [0.12, 0.13, 0.15, 0.12, 0.04], 6, steps=7, shade=[0.5, 0.75, 0.8], weights=arm)
    w.row(10, "body", base, flight["angle"], [1.4, 2.0, 2.3, 2.0, 1.6, 1.2, 0.9], [0.6, 0.76, 0.84, 0.78, 0.66, 0.54, 0.46], weights_at=cover(0.4), last=0.88, lift=-0.2, back=13, lead=0.5,
          curl=10, steps=3, tip=0.45, point=1.8, under=1.0, shade=[(0.6, 0.45, 0.4), 1.0])

    w.point("Tip", rays[2][-1][1])
    w.point("Aura", SUN + V((0, -0.9, 0)))
    w.poses["up"], w.poses["down"] = w.flap(1, arm=(9, 5, 4), lag=5), w.flap(-1, arm=(34, 14, 8))
    stand(w, "settle", {"arm1": (28, 30), "arm2": (84, 16), "hand": (62, 20)}, [-56, -62, -65, -66, -72, -79, -86], [24, 28, 35, 46, 42, 26, 14])
    stand(w, "fold", {"arm1": (36, 30), "arm2": (86, 16), "hand": (66, 20)}, [-70, -76, -84, -88], [46, 50, 36, 10])
