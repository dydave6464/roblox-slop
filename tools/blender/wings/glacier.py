"""Glacier (legendary): a wing like the front of a glacier. Walls of ice stand side by side and lean outward, white with snow at their
broken tops and almost black-blue below. Every great wall has split along its length, and deep in the crevasse there is light."""
import math

from mathutils import Vector

from crystal_parts import rings, spike
from frost_parts import icicle, start, swing
from kit import BACK, key, lerp, square, way

V = Vector
SNOW, HIGH, MID, DEEP, NIGHT = (1.0, 1.0, 1.0), (0.66, 0.84, 1.0), (0.32, 0.58, 0.88), (0.12, 0.32, 0.64), (0.06, 0.16, 0.4)


def tone(t):
    """Colour by height in the wall: 0 foot, 1 snow."""
    return tuple(max(0, min(1, c)) for c in key([NIGHT, NIGHT, DEEP, DEEP, MID, HIGH], t))


def slab(w, at, plan, deep, bone, high, snow=False):
    """A broken piece with a worn edge and an uneven face. plan: [(across, height), ...] in studs; high: height of the snow."""
    n = len(plan)
    mx, my = sum(p[0] for p in plan) / n, sum(p[1] for p in plan) / n
    foot, peak = min(p[1] for p in plan), max(p[1] for p in plan)

    def loop(c, less, rough):
        r = []
        for a, b in plan:
            v = V((mx - a, my - b, 0))
            v = v.normalized() * min(less, v.length * 0.45)
            thin = lerp(1.0, 0.16, ((b - foot) / (peak - foot)) ** 1.3) if snow else lerp(1.0, 0.7, b / high)  # to an edge at the top
            r.append(at(a + v.x, b + v.y, c * thin * (1 + rough * w.rng.uniform(-1, 1))))
        return r
    colours = [SNOW if snow else tone(b / high) for a, b in plan]
    dull = [tuple(0.8 * q for q in c) for c in colours]
    light = dict(low=0.74, jitter=0.08) if snow else dict(low=0.42, jitter=0.2)
    rings(w, "body", [loop(-deep * 0.5, 0.26, 0.3), loop(-deep * 0.24, 0, 0.3), loop(deep * 0.2, 0, 0.3), loop(deep * 0.5, 0.3, 0.45)], [dull, dull, colours, colours], bone, **light)


def wall(w, foot, top, wide, deep, one, two, flip):
    """Two halves with a crevasse between them; it opens towards the top, and a sheet of light stands in its depth."""
    axis = V(top) - V(foot)
    long = axis.length
    x, y, z = square(axis, V((-0.15, -1, 0.1)))

    def at(a, b, c=0.0):
        return V(foot) + x * a * flip + y * b + z * c
    r = w.rng.uniform
    h = wide / 2
    zig = [(0.02 * h, 0.1), (0.3 * h, 0.24), (-0.22 * h, 0.37), (0.26 * h, 0.5), (-0.12 * h, 0.63), (0.2 * h, 0.76)]

    def gap(t):
        return 0.05 + 0.2 * max(0, t - 0.1) * h
    # the higher half with the pinnacle
    left = [(-0.1 * h, 0.0), (-0.62 * h, 0.12), (-h * r(0.95, 1.05), 0.34), (-h * r(0.9, 1.0), 0.6), (-h * 1.08, 0.8), (-h * 0.7, 0.83), (-h * 0.46, 0.94), (-0.16 * h, 0.84)]
    left += [(a - gap(t), t) for a, t in reversed(zig)]
    slab(w, at, [(a, t * long) for a, t in left], deep, one, long)
    # the lower one, broken off
    right = [(a + gap(t), t) for a, t in zig] + [(0.42 * h, 0.85), (0.66 * h, 0.76), (0.9 * h, 0.78), (h * r(1.0, 1.1), 0.58), (h * r(0.9, 1.0), 0.34), (0.5 * h, 0.14)]
    slab(w, at, [(a, t * long) for a, t in right], deep * 0.9, two, long)
    # snow lies on both, with a ragged lower edge, and hangs over a little
    cap = [(-h * 1.12, 0.79), (-h * 0.76, 0.875), (-h * 0.5, 1.05), (-0.1 * h, 0.9), (0.2 * h - gap(0.76) + 0.03, 0.765), (0.0, 0.7), (-0.2 * h, 0.77), (-0.42 * h, 0.7), (-0.62 * h, 0.76), (-0.86 * h, 0.67)]
    slab(w, at, [(a, t * long) for a, t in cap], deep * 1.3, one, long, True)
    cap = [(0.18 * h + gap(0.76), 0.77), (0.42 * h, 0.93), (0.68 * h, 0.8), (0.98 * h, 0.85), (1.1 * h, 0.7), (0.86 * h, 0.64), (0.66 * h, 0.72), (0.46 * h, 0.66)]
    slab(w, at, [(a, t * long) for a, t in cap], deep * 1.2, two, long, True)
    core = [(a - gap(t) - 0.12 * h, t * long) for a, t in zig] + [(a + gap(t) + 0.12 * h, t * long) for a, t in reversed(zig)]
    glow = [lerp(1.0, 0.85, t) for _, t in zig]
    rings(w, "light", [[at(a, b, c) for a, b in core] for c in (-deep * 0.16, deep * 0.12)], [glow + glow[::-1]] * 2, one, low=0.95)
    return at


def tower(w, foot, top, wide, deep, bone, slot="body", shift=0.0):
    """A narrow wall in one piece: five uneven sides, a point like a broken tooth."""
    axis = V(top) - V(foot)
    long = axis.length
    x, y, z = square(axis, V((-0.15, -1, 0.1)))
    turn = w.rng.uniform(0, 1)
    corners = [(math.cos(a) * wide / 2, math.sin(a) * deep / 2) for a in (turn + 2 * math.pi * (k + 0.25 * w.rng.uniform(-1, 1)) / 5 for k in range(5))]
    side = w.rng.choice((-1, 1))

    def loop(h, r, slant):
        return [V(foot) + y * (h * long + slant * side * a) + x * a * r + z * c * r for a, c in corners]
    hs = (0.14, 0.42, 0.72, 0.87)
    rings(w, slot, [[V(foot)], *(loop(h, r, q) for h, r, q in zip(hs, (0.72, 1.0, 0.95, 0.62), (0, 0, 0.3, 0.8))), [V(top) + x * side * wide * 0.2]],
          [tone(0) if slot == "body" else 0.45, *((tone(h + shift) if slot == "body" else lerp(0.5, 1.0, h)) for h in hs), tone(1 + shift) if slot == "body" else 1.0], bone, low=0.42, jitter=0.18)


def build(w):
    start(w, "crystal")
    root, elbow, wrist, end = V((0.45, -0.35, 0.1)), V((1.9, -0.95, 0.9)), V((4.2, -1.35, 2.2)), V((6.8, -1.6, 3.9))
    w.arm(root, elbow, wrist, end)
    arm = w.follow("arm")
    under = [V((8.9, -1.9, 3.7)), V((7.0, -1.8, 1.3)), V((4.9, -1.6, -0.5)), V((2.9, -1.2, -1.5)), V((1.1, -0.7, -1.2))]
    above = [V((10.6, -2.5, 7.9)), V((9.2, -2.4, 9.3)), V((6.8, -2.2, 8.0)), V((4.4, -1.8, 5.3)), V((1.85, -1.1, 2.4))]
    # ---- six great walls
    walls = []
    for i in range(6):
        u = i / 5
        f, t = key(under, u), key(above, u)
        parent = "hand" if u < 0.45 else ("arm2" if u < 0.75 else "arm1")
        one = w.bone(f"f{i + 1}", f, t, parent, "plate", stiffness=0.92, delay=0.1 + 0.025 * i)
        two = w.bone(f"top{i + 1}", f.lerp(t, 0.12), t, one, "plate", stiffness=0.85, delay=0.16 + 0.025 * i)
        wall(w, f, t, [1.9, 2.3, 2.3, 2.1, 1.6, 1.1][i], [0.9, 1.05, 1.1, 1.05, 0.9, 0.7][i], one, two, -1 if i % 2 else 1)
        walls.append((one, two, f, t))
    # ---- narrow towers between them (dark, behind) and in front of their feet
    for row, (count, share, lift, wide, slot) in enumerate(((5, 0.8, -0.42, 1.0, "second"), (6, 0.36, 0.5, 0.8, "body"))):
        for i in range(count):
            u = (i + 0.5) / count * (1.0 if row == 0 else 0.96)
            f, t = key(under, u), key(above, u)
            f = f.lerp(t, (0.06, -0.03)[row]) + BACK * lift
            t = f + (t - f) * share * (1.2 if i % 2 else 0.8) + BACK * lift * 0.3
            near = walls[min(5, round(u * 5))][0]
            tower(w, f, t, wide * key([1.0, 1.05, 0.95, 0.75], u), wide * 0.7, near, slot, -0.05 if row else 0)
    # ---- icicles under the foot
    for i in range(11):
        u = (i + 0.5) / 11
        f, t = key(under, u), key(above, u)
        icicle(w, "body", f.lerp(t, 0.13) + BACK * w.rng.uniform(-0.3, 0.4), [1.3, 2.1, 0.9, 1.7][i % 4] * lerp(1.0, 0.7, u), 0.34, walls[min(5, round(u * 5))][0], 5, shade=(DEEP, HIGH), low=0.5)
    # ---- the arm: broken blocks of ice frozen onto it
    line = [root, elbow, wrist, end]
    w.tube("second", line, [0.26, 0.4, 0.42, 0.3], 6, steps=7, shade=[0.5, 0.6, 0.7], weights=arm, crease=10)
    for i in range(9):
        u = 0.04 + 0.62 * i / 8
        spike(w, "body" if i % 2 else "second", key(line, u) + V((0, -0.2, 0.0)), way(60 + 40 * w.rng.uniform(-1, 1), 40), 0.9 + 0.5 * u, 0.55, arm, 5, 0.5, shade=(DEEP, HIGH), low=0.45)
    w.point("Tip", walls[0][3])
    w.point("Aura", (0, -0.6, 1.0))
    w.point("Deep", walls[2][2].lerp(walls[2][3], 0.55))
    w.poses["up"] = w.flap(1, arm=(12, 6, 5), lag=3, bend=3)
    for i in range(6):  # the crevasses open with the wings
        w.poses["up"][f"top{i + 1}"] = (0, 0, 3.5 if i % 2 else -3.5)
    w.poses["down"] = w.flap(-1, arm=(28, 10, 7), lag=3, bend=3)
    fold, settle = {}, {}
    w.poses["fold"], w.poses["settle"] = fold, settle
    swing(w, fold, [("arm1", 26, 60), ("arm2", 24, 66), ("hand", 26, 72)])
    swing(w, settle, [("arm1", 18, 44), ("arm2", 14, 50), ("hand", 14, 58)])
