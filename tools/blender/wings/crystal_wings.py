"""Crystal (rare): feathers broken out of a crystal vein. Steep steps like a comb: every blade much shorter than the one above it,
chisel tips that are clear at the end, two rows of short stones over the roots and a crown of grown crystals on the arm."""
from mathutils import Vector

from crystal_parts import gem, install, spike
from kit import BACK, key, lerp, way

V = Vector


def build(w):
    install(w)
    root, elbow, wrist, end = V((0.4, -0.2, 0.05)), V((1.25, -0.7, 0.75)), V((1.95, -0.95, 2.3)), V((2.75, -1.05, 3.0))
    w.arm(root, elbow, wrist, end)
    arm = w.follow("arm")

    # ---- the comb: big blades with a gap between them, u = 0 the highest
    base = [end, V((2.4, -1.02, 2.72)), wrist, V((1.65, -0.85, 1.6)), elbow, V((0.65, -0.35, 0.25))]
    angle = [54, 33, 11, -16, -46, -78]
    steps = [4.7, 6.0, 5.2, 3.7, 4.75, 3.9, 2.9, 3.7, 3.0, 2.2, 2.75, 2.0]
    n = len(steps)
    groups = []
    for i, long in enumerate(steps):
        u = i / (n - 1)
        p = key(base, u) + BACK * 0.02 * i
        d = way(key(angle, u), 14 + 5 * u)
        wide = key([0.84, 0.9, 0.82, 0.7, 0.58], u) * (0.8, 1.05, 0.92)[i % 3]
        seam = (0.7, 0.74, 0.66)[i % 3]
        parent = "hand" if u < 0.35 else ("arm2" if u < 0.8 else "arm1")
        name = f"f{i + 1}"
        w.chain(name, [p, p + d * long * 0.5, p + d * long], parent, "plate", stiffness=(0.9, 0.75), delay=(0.12 + 0.012 * i, 0.18 + 0.012 * i))
        groups.append((u, name))
        shape = dict(base=p, direction=d, length=long, width=wide, weights=name, profile=(0.4, 0.78, 1.0, 0.92, 0.0), at=(0.0, 0.2, 0.55, 0.82, 1.0), thick=0.24, slant=0.3,
                     bend=(4, 10), roll=10)
        gem(w, "body", part=(0.0, seam), skew=0.9, shade=(0.35, 0.85, 1.0), low=0.42, **shape)
        gem(w, "glass", part=(seam, 1.0), skew=0.9, shade=(0.9, 1.0, 1.0), low=0.8, **shape)
        core = dict(shape, width=wide * 0.42, slant=0.3 / 0.42, profile=(0.5, 1.0, 1.0, 0.85, 0.0), length=long * 0.93, thick=0.14)
        gem(w, "light", part=(seam - 0.1, 1.0), shade=(0.75, 1.0), low=0.6, **core)  # a clear end with a glowing vein in it
        spike(w, "second", p + d * long * 0.06 + BACK * 0.12, d, long * 0.52, wide * 0.42, name, 4, 0.6, 0.6, 0.6, shade=(0.35, 0.85), low=0.5)

    for i in range(n - 1):  # a second comb behind the first closes the gaps
        u = (i + 0.5) / (n - 1)
        p, d = key(base, u) - BACK * 0.1, way(key(angle, u), 13 + 5 * u)
        gem(w, "second", p, d, 0.68 * (steps[i] + steps[i + 1]) / 2, 0.62, w.between(groups, u), profile=(0.5, 1.0, 0.0), at=(0.0, 0.75, 1.0), thick=0.14, slant=0.3,
            shade=(0.35, 0.75, 1.0), low=0.45)
    # ---- stones over the roots
    for row, (count, size, lift, slot, wide) in enumerate(((9, [1.9, 1.75, 1.45, 1.15, 0.9], 0.24, "second", 0.6), (10, [1.05, 1.0, 0.9, 0.8, 0.65], 0.4, "body", 0.46))):
        for i in range(count):
            u = (i + 0.25) / count
            p = key(base, u) + BACK * lift
            d = way(key(angle, u) + 4 * w.rng.uniform(-1, 1), 14 - 4 * row)
            long = key(size, u) * (1.12 if i % 2 else 0.88)
            follow = w.mix(arm, w.between(groups, u), 0.45 if row == 0 else 0.15)
            gem(w, slot, p, d, long, wide * key([1.0, 1.05, 0.95, 0.8], u), follow, profile=(0.55, 1.0, 0.0), at=(0.0, 0.62, 1.0), thick=0.22, slant=0.2,
                shade=(0.4, 0.95, 1.0), low=0.45)
    # ---- the arm: a vein of dark stone and a crown of crystals along it
    bones = [root, elbow, V((1.6, -0.86, 1.5)), wrist, end]
    w.tube("second", bones, [0.2, 0.24, 0.24, 0.24, 0.1], 5, steps=5, shade=[0.35, 0.5, 0.6], weights=arm, crease=10)
    for i, (u, a, back, long, wide) in enumerate(((0.12, 104, 16, 0.75, 0.32), (0.24, 86, 22, 1.2, 0.4), (0.36, 98, 8, 0.9, 0.34), (0.46, 78, 20, 1.75, 0.48), (0.55, 96, 6, 1.1, 0.36),
                                                 (0.63, 82, 16, 3.0, 0.64), (0.7, 96, 4, 1.7, 0.46), (0.76, 68, 22, 2.0, 0.5), (0.86, 78, 8, 1.7, 0.42), (0.96, 62, 18, 1.5, 0.36))):
        spike(w, "body" if i % 3 else "second", key(bones, u) + V((0, -0.05, 0)) - way(a, back) * 0.15, way(a, back), long, wide, arm, 6 if long > 1.2 else 5, 0.72,
              shade=(0.4, 1.0), low=0.45)
    # ---- a cluster on the shoulder blade
    for i, (x, z, a, back, long, wide) in enumerate(((0.4, 0.15, 70, 46, 0.85, 0.42), (0.5, 0.0, 10, 60, 0.8, 0.42), (0.35, -0.2, -68, 42, 1.15, 0.42), (0.2, 0.0, -100, 26, 0.9, 0.3), (0.55, -0.1, -36, 34, 1.0, 0.34))):
        spike(w, "second" if i % 2 else "body", V((x, -0.14, z)), way(a, back), long, wide, "arm1", 6, shade=(0.35, 1.0), low=0.45)
    tip = key(base, 1 / (n - 1)) + way(key(angle, 1 / (n - 1)), 15) * steps[1]
    w.point("Tip", tip)
    w.point("Aura", (0, -0.6, 0.8))
    w.poses["up"] = w.flap(1, arm=(15, 7, 5), lag=4, bend=4)
    w.poses["down"] = w.flap(-1, arm=(40, 14, 8), lag=4, bend=4)
    fold = w.poses["fold"] = {}
    for b, a, k in (("arm1", 40, 34), ("arm2", 84, 18), ("hand", 20, 40)):
        w.aim(fold, b, way(a, k), V((0.5, -1, 0)))
    for i in range(n):
        w.aim(fold, f"f{i + 1}_1", way(-58 - 3.2 * i, 30 - 2 * i), V((0.6, -1, 0)))
    settle = w.poses["settle"] = {}
    for b, a, k in (("arm1", 22, 40), ("arm2", 62, 30), ("hand", -16, 44)):
        w.aim(settle, b, way(a, k), V((0.45, -1, 0.1)))
    for i in range(n):
        w.aim(settle, f"f{i + 1}_1", way(lerp(-56, -90, i / (n - 1)), 52 - 2.4 * i), V((0.45, -1, 0.1)))
