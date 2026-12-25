"""Ancient Frost (legendary, crafted): the hands of a machine that froze an age ago. Each wing is one huge arm of dark metal with five
jointed fingers spread like quills; ice has grown over its back, icicles hang from the joints and one dim lamp still burns in the palm."""
from mathutils import Vector

from crystal_parts import rings, spike
from frost_parts import icicle, start, swing
from kit import BACK, key, lerp, square, way

V = Vector


def bar(w, slot, a, b, wide, deep, weights, shade=(0.6, 1.0), normal=BACK, waist=0.8, edge=0.3, **light):
    """A forged limb between two joints: eight sides, thick at both ends, slimmer between. wide, deep: (first, last)."""
    x, y, z = square(V(b) - V(a), normal)
    long = (V(b) - V(a)).length
    loops, tones = [], []
    for t, k in ((0.0, 0.72), (0.08, 1.0), (0.3, waist), (0.72, waist), (0.92, 1.0), (1.0, 0.72)):
        p, r, d = V(a) + y * t * long, lerp(wide[0], wide[1], t) / 2 * k, lerp(deep[0], deep[1], t) / 2 * k
        e = 1 - edge * 1.6
        loops.append([p - x * r + z * d * e, p - x * r * e + z * d, p + x * r * e + z * d, p + x * r + z * d * e, p + x * r - z * d * e, p + x * r * e - z * d, p - x * r * e - z * d, p - x * r - z * d * e])
        tones.append(lerp(shade[0], shade[1], t))
    light.setdefault("low", 0.4)
    rings(w, slot, loops, tones, weights, **light)
    return x, y, z


def joint(w, p, axis, radius, wide, weights, slot="metal"):
    """A drum between two limbs with a bolt on both ends."""
    w.lathe(slot, [(-wide * 0.62, radius * 0.6), (-wide * 0.5, radius), (wide * 0.5, radius), (wide * 0.62, radius * 0.6)], p, axis, 8, [0.7, 1.0, 1.0, 0.8], weights, turn=0.3)


def crust(w, a, b, wide, z, weights, count, size):
    """Ice on the upper side of a limb: a low jagged ridge that grew against the wind."""
    d = (V(b) - V(a)).normalized()
    long = (V(b) - V(a)).length
    up = V((0, 0, 1)) - d * d.z
    up = (up.normalized() + z * 0.35).normalized()
    for i in range(count):
        t = (i + 0.5 + 0.2 * w.rng.uniform(-1, 1)) / count
        p = V(a) + d * long * t + up * wide * 0.3
        k = size * w.rng.uniform(0.7, 1.25) * (1.25 if i % 2 else 0.8)
        spike(w, "body", p, (up + d * w.rng.uniform(0.3, 0.8) + z * w.rng.uniform(-0.3, 0.3)).normalized(), k, 0.3 + 0.32 * k, weights, 5, 0.34, shade=((0.5, 0.68, 0.86), 1.0), low=0.62, jitter=0.15)


def build(w):
    start(w, "robot")
    root, elbow, wrist, end = V((0.5, -0.45, 0.25)), V((1.5, -1.2, 2.1)), V((3.5, -1.6, 3.3)), V((4.9, -1.8, 3.8))
    w.arm(root, elbow, wrist, end)
    # ---- arm: a shoulder drum, two limbs, a palm
    joint(w, root, BACK, 0.5, 0.5, "arm1")
    bar(w, "second", root, elbow, (0.62, 0.72), (0.55, 0.62), "arm1", (0.5, 0.9))
    joint(w, elbow, BACK, 0.46, 0.75, {"arm1": 0.5, "arm2": 0.5})
    x, y, z = bar(w, "second", elbow, wrist, (0.72, 0.95), (0.6, 0.75), "arm2", (0.6, 0.95))
    joint(w, wrist, BACK, 0.5, 0.85, {"arm2": 0.5, "hand": 0.5})
    w.piston("press", "arm1", root.lerp(elbow, 0.35) + V((0.5, -0.1, -0.1)), "arm2", elbow.lerp(wrist, 0.5) + V((0.2, -0.05, -0.42)), radius=0.1)
    hx, hy, hz = square(end - wrist, BACK)

    def palm(a, b, c=0.0):
        return wrist + hx * a + hy * b + hz * c
    outline = [(-0.5, 0.05), (-1.15, 0.9), (-1.0, 1.75), (-0.2, 2.1), (0.7, 1.85), (1.5, 1.1), (1.55, 0.35), (0.75, -0.15)]
    loops = [[palm(a * k, 0.95 + (b - 0.95) * k, c) for a, b in outline] for k, c in ((0.78, -0.42), (1.0, -0.2), (1.0, 0.22), (0.8, 0.45))]
    rings(w, "second", loops, [0.5, 0.55, 0.9, 1.0], "hand", low=0.42, jitter=0.12)
    # the lamp: a dark ring, a dim glass eye, two bars across it
    eye = palm(0.12, 0.95, 0.45)
    w.lathe("metal", [(-0.1, 0.62), (0.16, 0.6), (0.2, 0.52), (0.12, 0.42), (-0.1, 0.42)], eye, hz, 12, [0.7, 1.0, 1.0, 0.6, 0.4], "hand", ring=True)
    w.lathe("light", [(-0.12, 0.44), (0.06, 0.42), (0.13, 0.22), (0.15, 0.01)], eye, hz, 12, [0.25, 0.42, 0.62, 0.95], "hand")
    for s in (-0.17, 0.17):
        w.tube("metal", [eye + hx * s - hy * 0.52 + hz * 0.19, eye + hx * s + hy * 0.52 + hz * 0.19], 0.05, 5, weights="hand")
    # ---- fingers: three limbs, two drums and a claw each; angle, start on the palm, lengths, thickness
    fingers = [("f1", (-0.95, 1.55), 42, (2.3, 1.9, 2.1), 0.62), ("f2", (-0.15, 2.0), 22, (2.5, 2.0, 2.2), 0.66), ("f3", (0.7, 1.75), 2, (2.3, 1.9, 2.0), 0.62), ("f4", (1.45, 1.0), -22, (1.9, 1.6, 1.8), 0.56),
               ("f5", (1.1, 0.1), -58, (1.5, 1.3, 1.5), 0.5)]
    tips = []
    for n, (name, at, angle, long, thick) in enumerate(fingers):
        p = palm(*at)
        nodes, bend = [p], angle
        for k, l in enumerate(long):
            nodes.append(nodes[-1] + way(bend, 12 + 5 * k) * l)
            bend -= (16, 20, 0)[k]  # crooked, like a claw
        bones = w.chain(name, nodes, "hand", "plate", stiffness=(0.95, 0.8), delay=(0.1 + 0.03 * n, 0.2 + 0.03 * n))
        for k in range(2):
            joint(w, nodes[k], BACK, thick * (0.62, 0.56)[k], thick * 1.0, bones[k])
            a, b = nodes[k].lerp(nodes[k + 1], 0.1), nodes[k].lerp(nodes[k + 1], 0.93)
            _, _, fz = bar(w, "second", a, b, (thick * (1.05 - 0.15 * k), thick * (0.9 - 0.15 * k)), (thick * 0.95, thick * 0.8), bones[k], (0.55, 0.95))
            crust(w, a, b, thick, fz, bones[k], 4, 0.66 - 0.06 * k)
            q = nodes[k + 1] + V((0, -0.1, -thick * 0.4))
            icicle(w, "body", q, [1.5, 1.0, 1.8, 1.2, 1.4][(n + 2 * k) % 5], 0.28, bones[k], 5, shade=((0.5, 0.7, 0.9), 1.0), low=0.55)
        # the claw: metal root, grown over into a long blade of ice
        joint(w, nodes[2], BACK, thick * 0.5, thick * 0.9, bones[2])
        d = (nodes[3] - nodes[2]).normalized()
        cx, cy, cz = square(d, BACK)
        r = thick * 0.42
        path = [nodes[2] + d * long[2] * t + cx * long[2] * 0.22 * t * t for t in (0.08, 0.4, 0.75, 1.12)]
        rings(w, "second", [[path[0] + cx * a * r + cz * c * r for a, c in ((-1, 0), (-0.4, 0.8), (0.6, 0.7), (1, 0), (0.4, -0.8), (-0.6, -0.7))],
                            [path[1] + cx * a * r * 0.8 + cz * c * r * 0.8 for a, c in ((-1, 0), (-0.4, 0.8), (0.6, 0.7), (1, 0), (0.4, -0.8), (-0.6, -0.7))], [path[2]]], [0.6, 0.85, 1.0], bones[2], low=0.42)
        rings(w, "body", [[path[0].lerp(path[1], 0.55) + cx * (a * r * 1.35 - r * 0.2) + cz * c * r * 1.15 for a, c in ((-1, 0), (-0.4, 0.8), (0.6, 0.7), (1, 0), (0.4, -0.8), (-0.6, -0.7))],
                          [path[2] + cx * a * r * 0.95 + cz * c * r * 0.8 for a, c in ((-1, 0), (-0.4, 0.8), (0.6, 0.7), (1, 0), (0.4, -0.8), (-0.6, -0.7))], [path[3]]], [(0.5, 0.72, 0.92), (0.8, 0.92, 1.0), 1.0], bones[2], low=0.5, jitter=0.18)
        tips.append(path[3])
    # ---- ice on arm and palm, icicles under them, a torn cable
    crust(w, root.lerp(elbow, 0.36), elbow, 0.7, z, "arm1", 4, 0.75)
    crust(w, elbow, wrist, 0.85, z, "arm2", 7, 1.1)
    for i, (a, b, size) in enumerate(((-1.05, 0.7, 1.1), (-1.15, 1.2, 1.5), (-0.8, 1.7, 1.0), (-0.7, 0.3, 1.3))):
        spike(w, "body", palm(a, b, 0.05), (hx * -0.9 + hy * (0.4 + 0.2 * i) + hz * 0.2).normalized(), size, 0.5, "hand", 5, 0.35, shade=((0.45, 0.62, 0.8), 1.0), low=0.5)
    for p, long, bone in ((elbow.lerp(wrist, 0.25), 1.6, "arm2"), (elbow.lerp(wrist, 0.6), 1.1, "arm2"), (elbow.lerp(wrist, 0.85), 2.0, "arm2"), (palm(1.3, 0.3), 1.7, "hand"), (palm(1.5, 0.8), 1.1, "hand")):
        icicle(w, "body", p + V((0, 0, -0.3)), long, 0.32, bone, 5, shade=((0.5, 0.7, 0.9), 1.0), low=0.55)
    cable = [elbow + V((0.2, 0.35, -0.1)), elbow + V((1.0, 0.5, -0.9)), wrist + V((-0.4, 0.45, -1.1)), wrist + V((0.2, 0.3, -0.2))]
    w.tube("metal", cable, 0.09, 6, steps=7, shade=0.6, weights=w.mix("arm2", "hand", lambda t: t if t > 0.6 else 0.0))
    w.point("Tip", tips[1])
    w.point("Aura", (0, -0.6, 1.0))
    w.point("Lamp", eye + hz * 0.2)
    w.poses["up"] = {"arm1": (0, 0, 14), "arm2": (0, 0, 8), "hand": (4, 0, 8), **{f"f{i + 1}_{k + 1}": ((-4, 0, 5 - 2.5 * i) if k == 0 else (-6, 0, 6)) for i in range(5) for k in range(3)}}
    w.poses["down"] = {"arm1": (0, 0, -26), "arm2": (0, 0, -12), "hand": (0, 0, -8), **{f"f{i + 1}_{k + 1}": ((6, 0, 3 - 2 * i) if k == 0 else (8, 0, -5)) for i in range(5) for k in range(3)}}
    fold, settle = {}, {}
    w.poses["fold"], w.poses["settle"] = fold, settle
    angles = [f[2] for f in fingers]
    swing(w, fold, [("arm1", 62, 40), ("arm2", 26, 58), ("hand", 4, 70), *((f"f{i + 1}_1", a * 0.7 - 22, 76) for i, a in enumerate(angles))])
    swing(w, settle, [("arm1", 44, 26), ("arm2", 28, 46), ("hand", 10, 52), *((f"f{i + 1}_1", a * 0.8 - 12, 56) for i, a in enumerate(angles))])
    for i in range(5):
        fold[f"f{i + 1}_2"], fold[f"f{i + 1}_3"] = (6, 0, -16), (10, 0, -22)  # half a fist
        settle[f"f{i + 1}_2"], settle[f"f{i + 1}_3"] = (4, 0, -5), (6, 0, -9)
