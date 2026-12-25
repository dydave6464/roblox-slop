"""Frost (common): what frost draws on a window. Three bare stems of ice with twigs at sixty degrees, like fern leaves, and a little
clear ice in the forks. One sees through it everywhere."""
import math

from mathutils import Quaternion, Vector

from crystal_parts import pane, spike
from frost_parts import bough, needle, start
from kit import BACK, key, lerp, way

V = Vector
NORMAL = V((-0.1, -1, 0.1))


def turned(d, angle, lift=0.0):
    d = Quaternion(NORMAL.normalized(), math.radians(angle)) @ d
    return (d + BACK * lift).normalized()


def fern(w, points, chain, twigs, reach, thick, film=0):
    """One leaf. reach: keys of the twig length along the stem, above and below it; twigs lean forward more and more and have smaller
    ones on both sides; film: so many forks from the root on hold a pane of clear ice."""
    follow = w.follow(chain)
    w.tube("second", points, [thick, thick * 0.86, thick * 0.6, 0.05], 5, NORMAL, 8, 0.85, [0.5, 0.75, 1.0], weights=follow, crease=10)
    w.tube("light", [p + BACK * thick * 0.72 for p in points[:-1]] + [points[-1] + BACK * 0.03], [thick * 0.36, thick * 0.36, thick * 0.24, 0.012], 3, NORMAL, 7, 0.7, weights=follow)
    end, d = bough(points, 1.0)
    last = max(follow(end).items(), key=lambda q: q[1])[0]
    needle(w, "body", end - d * 0.35, end + d * thick * 7.5, 0.2, last, 5, (0.8, 1.0), 0.4, low=0.68)
    forks = {1: [], -1: []}
    for i in range(twigs):
        f = i / (twigs - 1)
        u = lerp(0.1, 0.97, f ** 0.9)
        for side in (1, -1):  # 1 above, -1 below
            p, d = bough(points, min(1, u + (0.025 if side > 0 else 0)))
            long = key(reach[0 if side > 0 else 1], u) * w.rng.uniform(0.9, 1.1)
            out = turned(d, side * lerp(60, 34, f), w.rng.uniform(0.02, 0.16))
            bone = max(follow(p).items(), key=lambda q: q[1])[0]
            tip = p + out * long
            tone = lerp(0.55, 0.9, f)
            needle(w, "body", p, tip, 0.1 + 0.055 * long, bone, shade=((tone * 0.5, tone * 0.74, tone), 1.0), waist=0.12, jitter=0.12, low=0.66)
            forks[side].append((p, tip, bone))
            small = int(long / 0.36)
            room = 0.5 * 0.9 * d.cross(out).length * (points[-1] - points[0]).length / twigs / 0.8  # up to the next twig, or they make a net
            for k in range(1, small):
                v = 0.2 + 0.7 * k / small
                for s in (1, -1):
                    size = min(long * (0.42 * (1 - v) + 0.1), room) * w.rng.uniform(0.85, 1.15)
                    q = p.lerp(tip, v)
                    needle(w, "body", q, q + turned(out, s * lerp(56, 44, v), 0.1) * size, 0.045 + 0.08 * size, bone, 3, (0.85, 1.0), 0.16, low=0.78)
    for (p, tip, bone), (q, tip2, _) in list(zip(forks[-1], forks[-1][1:]))[:film]:
        pane(w, "glass", [p, p.lerp(tip, 0.62), (p.lerp(tip, 0.4) + q.lerp(tip2, 0.45)) / 2, q.lerp(tip2, 0.6), q], bone, 0.03, 0.0, 0.9, 0.7, low=0.7)


def build(w):
    start(w, "crystal")
    root, elbow, wrist, end = V((0.35, -0.2, 0.1)), V((1.2, -0.6, 0.75)), V((1.9, -0.85, 1.9)), V((2.5, -0.95, 2.6))
    w.arm(root, elbow, wrist, end)
    arm = w.follow("arm")
    stems = {
        "a": ([end, V((3.9, -1.25, 3.9)), V((5.0, -1.45, 4.6)), V((6.1, -1.55, 4.75))], "hand", 8, ([0.8, 1.3, 1.25, 0.95, 0.6], [1.1, 1.9, 1.9, 1.4, 0.7]), 0.16, 5),
        "b": ([wrist.lerp(elbow, 0.2), V((3.1, -1.2, 1.85)), V((4.5, -1.4, 1.75)), V((5.7, -1.5, 1.05))], "arm2", 7, ([0.5, 0.75, 0.8, 0.7, 0.5], [0.9, 1.5, 1.5, 1.1, 0.6]), 0.14, 4),
        "c": ([elbow, V((2.2, -0.95, 0.1)), V((3.05, -1.15, -0.6)), V((3.7, -1.25, -1.45))], "arm1", 6, ([0.4, 0.6, 0.65, 0.55, 0.4], [0.7, 1.0, 1.0, 0.8, 0.45]), 0.12, 3)}
    for n, (name, (points, parent, twigs, reach, thick, film)) in enumerate(stems.items()):
        w.chain(name, [points[0], key(points, 0.36), key(points, 0.68), points[-1]], parent, "plate", NORMAL, stiffness=(0.9, 0.6), delay=(0.1 + 0.04 * n, 0.24 + 0.04 * n))
        fern(w, points, name, twigs, reach, thick, film)
    w.tube("second", [root, elbow, wrist, end], [0.16, 0.17, 0.15, 0.12], 6, steps=6, shade=[0.45, 0.7, 0.9], weights=arm, crease=10)
    # the arm: grown over with small crystals, larger ones at the forks
    for i in range(26):
        u = (i + 0.5) / 26
        p, d = bough([root, elbow, wrist, end], u)
        for s in (1, -1):
            big = 1.0 + 0.8 * max(math.exp(-((u - c) / 0.07) ** 2) for c in (0.33, 0.6, 0.97))
            out = turned(d, s * w.rng.uniform(35, 65) + 14, w.rng.uniform(0.1, 0.7))
            if i % 2 or s > 0:
                spike(w, "body" if (i + s) % 3 else "second", p, out, w.rng.uniform(0.3, 0.5) * big, w.rng.uniform(0.13, 0.19) * big, arm, 4, 0.35, shade=((0.4, 0.55, 0.75), 1.0), low=0.5)
    w.point("Tip", stems["a"][0][-1])
    w.point("Aura", (0, -0.6, 0.6))
    w.poses["up"] = w.flap(1, arm=(16, 7, 5), lag=4, bend=4)
    w.poses["down"] = w.flap(-1, arm=(36, 12, 8), lag=4, bend=4)
    for pose, arms, legs in (("fold", ((40, 40), (80, 30), (30, 50)), ((-50, 58), (-62, 48), (-78, 36))), ("settle", ((26, 46), (56, 38), (10, 52)), ((-12, 57), (-34, 50), (-60, 42)))):
        p = w.poses[pose] = {}
        for bone, (a, b) in zip(("arm1", "arm2", "hand"), arms):
            w.aim(p, bone, way(a, b), V((0.5, -1, 0)))
        for name, (a, b) in zip("abc", legs):
            w.aim(p, name + "_1", way(a, b), V((0.5, -1, 0)))
