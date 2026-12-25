"""Frozen (rare): a wing that froze in the middle of a beat. Long dark feathers lie level in the wind; clear ice has closed round their
ends, and from every feather the melt water hangs down as icicles, straight as rain."""
from mathutils import Vector

from crystal_parts import gem, rings, spike
from frost_parts import icicle, start, swing
from kit import BACK, arc, key, lerp, way

V = Vector


def prism(w, slot, stations, wide, thick, weights, shade, flat=0.5, **light):
    """Ice that has grown along a feather: a long six-sided bar with straight facets; a width of 0 ends in a point."""
    loops = []
    for (t, p, x, y, z), k in zip(stations, wide):
        if k < 0.02:
            loops.append([p])
            continue
        h = thick * min(1, k * 3)
        loops.append([p - x * k, p - x * k * flat + z * h, p + x * k * flat * 0.7 + z * h, p + x * k, p + x * k * flat - z * h * 0.8, p - x * k * flat * 0.7 - z * h * 0.8])
    rings(w, slot, loops, shade, weights, **light)


def build(w):
    start(w, "crystal")
    root, elbow, wrist, end = V((0.4, -0.25, 0.1)), V((1.3, -0.8, 1.2)), V((2.2, -1.1, 3.1)), V((3.3, -1.25, 4.1))
    w.arm(root, elbow, wrist, end)
    arm = w.follow("arm")
    base = [end, V((2.75, -1.2, 3.65)), wrist, V((1.75, -1.0, 2.15)), elbow, V((0.8, -0.5, 0.45))]
    flight = dict(angle=[24, 14, 4, -7, -19, -36], length=[5.6, 5.5, 4.6, 3.8, 2.9, 1.9], back=[12, 13, 14, 15, 15, 16], bend=[(16, -22), (20, -30), (22, -34), (22, -34), (18, -30), (12, -20)], curl=[8, 10, 12, 12, 10, 8])
    groups = w.row_bones([(0.0, "f1", 2, "hand"), (0.2, "f2", 2, "hand"), (0.4, "f3", 2, "hand"), (0.6, "f4", 2, "arm2"), (0.8, "f5", 2, "arm2"), (1.0, "f6", 1, "arm1")], base, **flight)
    n = 6
    drips = []
    for i in range(n):
        u = i / (n - 1)
        p, d = key(base, u) + BACK * 0.03 * i, way(key(flight["angle"], u), key(flight["back"], u))
        long, bend, curl = key(flight["length"], u), key(flight["bend"], u), key(flight["curl"], u)
        name = groups[i][1]
        wide = [0.74, 0.8, 0.76, 0.7, 0.6, 0.48][i]
        # the feather itself: dark, light barbs at its end, a quill of light
        w.feather("second", p, d, long * 0.95, wide * 0.86, bend=bend, curl=curl, roll=8, steps=7, tip=0.5, point=1.1, thick=0.2, droop=0.03, notches=[(0.42, "trail", 0.55), (0.6, "lead", 0.5), (0.74, "trail", 0.55)],
                  shade=[0.75, 0.9, 1.0], weights=name,
                  inlays=[dict(slot="light", start=0.06, end=0.93, width=0.17, rise=0.03)])
        # clear ice round its outer two thirds, thinner than the quill, so that the dark feather breaks the surface
        at = [0.34, 0.42, 0.62, 0.82, 1.0]
        st = arc(p, d, BACK, long * 1.16, bend, curl, 0, 8, at)
        prism(w, "glass", st, [wide * k for k in (0.22, 0.7, 0.84, 0.66, 0.0)], 0.06, name, [0.85, 0.95, 1.0, 1.0, 1.0], low=0.75, jitter=0.12)
        # white ice on the windward edge; it runs out into the point
        edge = [(t, q - x * wide * k, x, y, z) for (t, q, x, y, z), k in zip(arc(p, d, BACK, long * 1.2, bend, curl, 0, 8, [0.12, 0.3, 0.5, 0.7, 0.86, 1.0]), (0.3, 0.52, 0.66, 0.6, 0.3, 0.0))]
        prism(w, "body", edge, [0.03, 0.1, 0.13, 0.16, 0.17, 0.0], 0.15, name, [0.6, 0.85, 1.0, 1.0, 1.0, 1.0], low=0.6, jitter=0.15)
        for t, size, away in ((0.56, 0.8, -26), (0.76, 1.0, -22), (0.8, 0.8, 24)):
            q = arc(p, d, BACK, long * 1.1, bend, curl, 0, 8, [t])[0]
            side = 1 if away > 0 else -1
            spike(w, "body", q[1] + q[2] * side * wide * 0.4, (q[3] + q[2] * side * 0.42).normalized(), long * 0.2 * size, wide * 0.3 * size, name, 4, 0.3, shade=(0.7, 1.0), low=0.6, jitter=0.2)
        # icicles along the trailing edge
        count = [6, 6, 5, 5, 4, 3][i]
        for k in range(count):
            t = lerp(0.26, 0.96, (k + 0.4 * w.rng.random()) / count)
            q = arc(p, d, BACK, long, bend, curl, 0, 8, [t])[0]
            top = q[1] + q[2] * wide * 0.42 + q[4] * 0.1
            size = [1.1, 1.9, 0.8, 2.3, 1.0, 1.5][(k + i) % 6] * lerp(1.0, 0.75, u) * (0.7 + 0.5 * t)
            icicle(w, "body", top, size, 0.16 + 0.09 * size, name, 4, shade=((0.6, 0.78, 0.95), 1.0), low=0.62, jitter=0.12)
            drips.append(top)
    # ---- coverts: two rows of short frozen feathers over the roots
    for row, (count, size, lift, slot, wide) in enumerate(((10, [2.9, 2.9, 2.4, 1.9, 1.3], 0.2, "second", 0.56), (11, [1.75, 1.75, 1.5, 1.2, 0.9], 0.34, "body", 0.42))):
        for i in range(count):
            u = (i + 0.3) / count
            gem(w, slot, key(base, u) + BACK * lift, way(key(flight["angle"], u) - 4, 14), key(size, u) * (1.1 if i % 2 else 0.9), wide, w.mix(arm, w.between(groups, u), 0.4 if row == 0 else 0.15),
                profile=(0.5, 1.0, 0.6, 0.0), at=(0.0, 0.3, 0.7, 1.0), thick=0.18, slant=0.1, bend=(14, -30), shade=((0.35, 0.45, 0.65), (0.75, 0.85, 1.0), 1.0), low=0.5)
    # ---- the arm under a crust of ice; a crest of ice blown back by the wind
    line = [root, elbow, V((2.0, -0.98, 1.95)), wrist, end]
    w.tube("second", line, [0.2, 0.24, 0.24, 0.22, 0.12], 6, steps=7, shade=[0.4, 0.55, 0.7], weights=arm, crease=10)
    for i in range(13):
        u = 0.1 + 0.86 * i / 12
        size = 0.7 + 1.1 * (1 - abs(u - 0.72) / 0.72)
        spike(w, "body" if i % 3 else "second", key(line, u) + V((0, -0.04, 0.05)), way(lerp(62, 34, u) + 8 * w.rng.uniform(-1, 1), 18), size * (1.0 if i % 2 else 0.7), 0.2 + 0.13 * size, arm, 5, 0.4,
              shade=((0.5, 0.62, 0.8), 1.0), low=0.45, jitter=0.2)
    for i, (u, size) in enumerate(((0.16, 0.8), (0.27, 1.2), (0.36, 0.7), (0.47, 0.95))):
        icicle(w, "body", key(line, u) + V((0, -0.12, -0.12)), size, 0.24, arm, 5, shade=((0.5, 0.7, 0.9), 1.0))
    tip = arc(base[0], way(16, 12), BACK, 5.9, (16, -22), 8, 0, 8, [1.0])[0][1]
    w.point("Tip", tip)
    w.point("Aura", (0, -0.6, 0.8))
    w.point("Drip", max(drips, key=lambda q: q.x))
    w.poses["up"] = w.flap(1, arm=(18, 8, 6), lag=5, bend=4)
    w.poses["down"] = w.flap(-1, arm=(26, 10, 6), lag=5, bend=4)
    fold = w.poses["fold"] = {}
    settle = w.poses["settle"] = {}
    # like a door: the icicles keep pointing to the ground
    swing(w, fold, [("arm1", 42, 70), ("arm2", 60, 74), ("hand", 36, 78), *((f"f{i + 1}_1", (14, 4, -6, -17, -28, -44)[i], 80 - 2 * i) for i in range(6))])
    swing(w, settle, [("arm1", 26, 44), ("arm2", 48, 50), ("hand", 20, 56), *((f"f{i + 1}_1", (6, -3, -11, -20, -30, -44)[i], 58 - 2 * i) for i in range(6))])
