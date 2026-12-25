"""Ancient Star (legendary craft): an old orrery. Two bronze rings turn inside each other round a small captive star, planets run on arms like
the hands of a clock, and between them stand curved blades of night-blue enamel."""
from star_parts import *

HUB = V((3.3, -1.45, 1.6))
AXES = V((0.42, -1, 0.42)).normalized(), V((-0.9, -0.6, 0.35)).normalized()


def build(w):
    start(w, "robot")
    root, elbow, wrist = V((0.45, -0.3, 0.1)), V((1.5, -0.95, 0.5)), V((2.4, -1.35, 1.0))
    w.arm(root, elbow, wrist, HUB)
    # ---- arm: a bronze bracket
    w.tube("body", [root, elbow, wrist, HUB], [0.2, 0.22, 0.17, 0.12], 6, steps=6, shade=(0.8), weights="arm")
    for p, b, s in ((elbow, "arm1", 0.34), (wrist, "arm2", 0.28)):
        w.lathe("body", [(-0.2, s * 0.8), (-0.14, s), (0.14, s), (0.2, s * 0.8)], p, BACK, 10, [0.7, 0.9, 1.0, 0.9], b)
        w.lathe("light", [(0.19, s * 0.45), (0.24, s * 0.4)], p, BACK, 8, 1.0, b)
    # ---- the captive star
    w.bone("star", HUB, HUB + BACK * 0.6, "hand", "engine", stiffness=1.0)
    globe(w, "light", HUB, 0.56, "star", 10, 5, shade=(0.8, 1.0))
    crust(w, "body", HUB, 0.7, 8, "star", 0.3, 0.8, 0.0, 2, shade=(0.6, 1.0))
    for k in range(8):
        a = 45 * k
        shard(w, "light", HUB + way(a) * 0.45, way(a), 0.6 if k % 2 else 0.95, 0.22, "star", thick=0.8, waist=0.2, shade=(1.0, 1.0))
    # ---- rings
    for i, (axis, radius, wide, n) in enumerate(((AXES[0], 2.45, 0.42, 32), (AXES[1], 1.8, 0.34, 26))):
        name = w.bone(f"ring{i + 1}", HUB, HUB + axis * 0.8, "hand", "engine", stiffness=1.0, delay=0.04)
        band(w, "body", HUB, axis, radius, wide, 0.2, name, n)
        band(w, "second", HUB, axis, radius + 0.02, wide * 0.5, 0.24, name, n)
        x, y, z = square((0, 0, 1), axis)
        for k in range(12):
            d = y * math.cos(math.pi * k / 6) + x * math.sin(math.pi * k / 6)
            rod(w, "body", HUB + d * (radius - 0.02), HUB + d * (radius + (0.34 if k % 3 == 0 else 0.2)), 0.05, name, 4)
        for k, (q, size) in enumerate(((40, 0.34), (205, 0.24)) if i == 0 else ((110, 0.26),)):
            d = y * math.cos(math.radians(q)) + x * math.sin(math.radians(q))
            globe(w, "second" if k == 0 else "body", HUB + d * radius, size, name, 8, 4)
    # ---- blades
    blades = [(58, 5.6, 0.95), (35, 7.6, 1.15), (12, 8.3, 1.2), (-12, 6.6, 1.05), (-37, 4.9, 0.9), (-64, 3.4, 0.72)]
    tips = []
    for i, (a, long, wide) in enumerate(blades):
        d = way(a, 10)
        o = HUB + d * 1.0 - BACK * 0.25
        bend = -44 if a > 0 else 40
        nodes = [q[1] for q in w_arc(o, d, long, bend)]
        w.chain(f"f{i + 1}", nodes, "hand", "plate", stiffness=(0.8, 0.6), delay=(0.06 + 0.02 * i, 0.14 + 0.02 * i))
        st = w.feather("second", o, d, long, wide, bend=bend, steps=8, lead=0.62, sweep=0.0, droop=0.1, thick=0.14, profile=[0.3, 0.32, 0.36, 0.5, 0.86, 1.0, 0.8, 0.44, 0.0], shade=[0.55, 0.7, 0.9, 1.0], weights=f"f{i + 1}",
                       notches=[(0.52, "trail", 0.6)],
                       inlays=[dict(slot="body", start=0.0, end=1.02, width=0.68, lead=0.97, sweep=0, steps=7, point=1.7, shade=[0.6, 0.85, 1.0], rise=0.025, grow=lambda q: 0.45 + 0.55 * smooth((q - 0.3) * 3)),
                               dict(slot="light", start=0.16, end=0.9, width=0.1, lead=0.4, sweep=0, steps=5, shade=1.0, rise=0.05)])
        tips.append(st[-1][1])
    # ---- planets on their arms
    for i, (a, long, size, slot) in enumerate(((47, 6.0, 0.5, "second"), (23, 5.0, 0.36, "body"), (0, 7.4, 0.42, "second"), (-25, 5.0, 0.44, "body"), (-50, 4.1, 0.3, "second"))):
        d = way(a, 16)
        o, e = HUB + d * 0.9, HUB + d * long
        name = w.bone(f"p{i + 1}", o, e, "hand", "plate", stiffness=0.7, delay=0.12 + 0.03 * i)
        w.tube("body", [o, o.lerp(e, 0.5) + way(a + 90) * 0.12, e], [0.1, 0.07, 0.06], 5, steps=3, weights=name)
        globe(w, slot, e, size, name, 10, 5)
        x, y, z = square(way(a + 70, 20), BACK)
        band(w, "body" if slot == "second" else "light", e, (y + z * 0.5).normalized(), size * 1.5, 0.05, 0.16, name, 14)
    w.point("Tip", tips[2])
    w.point("Aura", (0, -0.6, 0.6))
    w.point("Star", HUB)
    w.notes["rings"] = "turn ring1 (about 14 s a turn) and ring2 (about 9 s, the other way) about their Y"
    w.poses["up"], w.poses["down"] = w.flap(1, arm=(16, 6, 6), lag=6, bend=5), w.flap(-1, arm=(26, 10, 6), lag=6, bend=5)
    for pose, back, drop in (("settle", 66, 6), ("fold", 78, 18)):
        p = w.poses[pose] = {}
        w.aim(p, "arm1", way(26, 42 if pose == "settle" else 48))
        for i, (a, *_) in enumerate(blades):
            w.aim(p, f"f{i + 1}_1", way(a - drop, back - abs(a) * 0.2), flat(back - 15))
        for i, a in enumerate((47, 23, 0, -25, -50)):
            w.aim(p, f"p{i + 1}", way(a - drop, back - abs(a) * 0.2 + 3), flat(back - 15))


def w_arc(o, d, long, bend):
    from kit import arc
    return arc(o, d, BACK, long, bend, ts=(0, 0.45, 1))
