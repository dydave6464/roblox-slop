"""Supernova (evolution of Starlight): the star has gone off. A shock wave stands round each wing root, a torn ring that turns; the silver
frame has been blown to pieces, and long rays of splinters fly out through the gaps."""
from star_parts import *

CORE = V((2.85, -1.5, 1.35))
AXIS = way(24, 27)  # along the wing: the wave runs outward


def build(w):
    start(w, "floating")
    root = V((0.45, -0.3, 0.1))
    w.arm(root, V((1.3, -0.8, 0.55)), V((2.0, -1.1, 0.95)), CORE)
    r = w.rng
    # ---- what is left of the star
    w.bone("core", CORE, CORE + AXIS * 0.6, "hand", "plate", stiffness=0.9, delay=0.05)
    globe(w, "light", CORE, 0.36, "core", 8, 4, shade=(0.9, 1.0))
    for a, long in ((90, 1.35), (-90, 1.35), (0, 1.35), (180, 1.35), (45, 0.8), (135, 0.8), (-45, 0.8), (-135, 0.8)):
        shard(w, "light", CORE + way(a) * 0.1, way(a), long, 0.2, "core", thick=0.7, waist=0.12, shade=(1.0, 1.0))
    # ---- the shock wave: turns about its bone
    w.bone("ring", CORE, CORE + AXIS * 0.8, "hand", "engine", stiffness=1.0, delay=0.05)
    first = CORE - AXIS * 0.3
    band(w, "light", first, AXIS, 1.95, 0.22, 0.1, "ring", 32, shade=1.0, side=1.0)
    for a, b, r_, far in ((15, 165, 1.35, 0.95), (200, 300, 1.5, 1.05), (60, 130, 1.75, 0.6), (250, 345, 1.12, 1.35)):  # torn pieces of the next waves
        band(w, "light", CORE + AXIS * far, AXIS, r_, 0.1, 0.07, "ring", 10, a, b, shade=[0.75, 1.0, 0.75], side=1.0)
    x, y, z = square((0, 0, 1), AXIS)
    n = 36
    for k in range(n):
        q = 2 * math.pi * k / n
        d, t = y * math.cos(q) + x * math.sin(q), x * math.cos(q) - y * math.sin(q)
        big = 0.6 + 0.6 * math.sin(2.5 * q + 0.4) ** 4 + r.uniform(-0.12, 0.16)
        shard(w, "second" if k % 3 else "body", first + d * 2.0 - t * 0.2 - z * 0.12 * (k % 2), d + t * 0.4 + z * (1.1 if k % 2 else 0.5), 1.6 * big, 0.56, "ring", d, 0.35, 0.3, shade=((1.0, 0.75, 0.8), (0.75, 0.5, 0.75)) if k % 3 else (0.7, 1.0))
        if k % 2:
            shard(w, "light", first + d * 2.0 + z * 0.05, d + t * 0.3 + z * 0.6, 1.1 * big, 0.3, "ring", d, 0.4, 0.3, shade=(1.0, 0.9))
    # ---- rays: angle, from, length, width
    rays = [(33, 2.5, 6.8, 0.95), (11, 2.6, 6.0, 0.85), (54, 2.6, 5.0, 0.8), (-11, 2.6, 5.0, 0.8), (76, 2.7, 3.6, 0.62), (-34, 2.6, 3.9, 0.7), (-60, 2.6, 2.9, 0.55)]
    tips = []
    for i, (a, foot, long, wide) in enumerate(rays):
        d = way(a, 9)
        o = CORE + d * foot
        side = way(a + 90)
        names = w.chain(f"f{i + 1}", [o, o + d * long * 0.45, o + d * long * 0.9], "hand", "plate", stiffness=(0.6, 0.4), delay=(0.08 + 0.02 * i, 0.2 + 0.02 * i))
        shard(w, "light", CORE + d * 0.3, d, long + foot - 0.3, wide * 0.27, f"f{i + 1}", thick=0.9, waist=0.4, shade=(1.0, 0.95))
        for k, (t, long_, off, size, slot) in enumerate(((0.02, 0.44, 0.17, 1.0, "body"), (0.08, 0.36, -0.2, 0.85, "second"), (0.42, 0.34, 0.15, 0.7, "body"), (0.4, 0.27, -0.16, 0.6, "second"), (0.74, 0.24, 0.09, 0.42, "body"))):
            t, off, size = t + r.uniform(-0.05, 0.06), off * r.uniform(0.8, 1.4), size * r.uniform(0.8, 1.25)
            shard(w, slot, o + d * long * t + side * off * wide * 1.4, way(a + (7 if off > 0 else -7) + r.uniform(-4, 4), 9 + r.uniform(-8, 8)), long * long_, wide * size * 0.62, names[0 if t < 0.4 else 1], thick=0.4, waist=0.35, lean=0.3,
                  shade=(0.6, 1.0) if slot == "body" else ((0.7, 0.5, 0.6), 1.0))
        tips.append(o + d * long)
    # ---- pieces of the silver frame, each with its star
    for i, (a, far, size, turn) in enumerate(((43, 6.6, 0.8, 20), (21, 5.4, 0.62, -30), (0, 5.4, 0.62, 40), (-22, 4.6, 0.42, -20), (65, 4.6, 0.46, -35), (-47, 3.9, 0.36, 30))):
        p = CORE + way(a, 14) * far
        name = w.bone(f"bit{i + 1}", p, p + way(a, 14) * 0.6, "hand", "plate", stiffness=0.3, delay=0.28)
        star(w, "body", p, BACK, way(90 + turn), [size, size * 0.6, size * 1.2, size * 0.6], size * 0.2, 0.09, name)
        star(w, "light", p + BACK * 0.05, BACK, way(90 + turn), [size * 0.5] * 4, size * 0.1, 0.1, name)
        for s, long in ((150, 2.3), (215, 1.7)):
            shard(w, "body", p + way(a + s) * 0.12, way(a + s, 6), long, 0.17, name, thick=0.9, waist=0.1, shade=(1.0, 0.8))
    w.tube("body", [root, V((1.3, -0.8, 0.55)), CORE], [0.1, 0.08, 0.05], 4, steps=3, shade=0.8, weights="arm")
    w.point("Tip", tips[0])
    w.point("Aura", (0, -0.6, 0.6))
    w.point("Core", CORE)
    w.notes["ring"] = "turn the bone ring about its Y (the shock wave), about 12 s a turn, faster in flight"
    w.poses["up"], w.poses["down"] = w.flap(1, arm=(16, 6, 6), lag=6, bend=6), w.flap(-1, arm=(26, 10, 6), lag=6, bend=6)
    for pose, back, drop in (("settle", 62, 0), ("fold", 72, 14)):
        p = w.poses[pose] = {}
        w.aim(p, "arm1", way(30, 40))
        for i, (a, *_) in enumerate(rays):
            w.aim(p, f"f{i + 1}_1", way(a - drop * (a > 0), back - abs(a) * 0.2), flat(back - 20))
        for i in range(6):
            p[f"bit{i + 1}"] = (0, 20 * (-1) ** i, 0, 0.0, -2.0 + 0.2 * i, 1.6)
