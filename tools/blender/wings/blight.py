"""Blight (legendary): a dead bramble that grew into a wing. Every branch is twisted from strands of grey wood round a core of sick light,
curls up at its end and is full of thorns; the branches cross each other, and a few torn leaves still hang on them."""
from toxic_parts import BACK, V, door, hang, horn, key, lerp, line, math, start, sting, swing, vine, way

ARM = [(0.4, -0.2, 0.0), (1.8, -1.05, 1.0), (3.0, -1.45, 3.2), (4.0, -1.6, 4.4)]
# points (x, z), depth, thickness, parent
BRANCHES = [([(3.7, 4.0), (4.9, 6.3), (7.1, 7.6), (9.3, 7.1), (10.8, 5.6), (11.4, 3.7)], -1.85, 0.36, "hand"),
            ([(3.6, 3.9), (5.6, 5.0), (7.5, 4.2), (9.0, 2.3), (10.5, 1.9), (11.3, 0.4)], -1.35, 0.32, "hand"),
            ([(3.0, 3.1), (4.7, 1.9), (6.8, 2.0), (8.4, 3.5), (9.4, 5.2), (9.0, 6.6)], -1.85, 0.27, "arm2"),
            ([(2.4, 2.1), (4.0, 0.7), (5.6, -1.0), (7.5, -1.4), (9.3, -1.1), (10.3, -2.6)], -1.35, 0.29, "arm2"),
            ([(1.7, 0.9), (3.0, -1.0), (4.9, -1.4), (6.4, 0.1), (8.0, 1.0), (9.4, 0.4)], -1.85, 0.25, "arm1"),
            ([(1.0, 0.4), (1.4, -1.0), (2.5, -2.3), (4.2, -2.6), (5.9, -2.2), (6.8, -3.2)], -1.35, 0.23, "arm1")]


def build(w):
    start(w, "dragon")
    rng = w.rng
    w.arm(*ARM)
    arm = w.follow("arm")
    vine(w, ARM, lambda t: lerp(0.5, 0.36, t), arm, 3, 1.6, 12, 4, glow=(0.02, 0.98), tight=0.74)
    lines = []
    for i, (points, y, thick, parent) in enumerate(BRANCHES):
        rough = [V((x, y - 0.25 * math.sin(k * 0.9 + i), z)) for k, (x, z) in enumerate(points)]
        points = [key(rough, k / 9) + V((rng.uniform(-0.2, 0.2), 0, rng.uniform(-0.2, 0.2))) * (0 < k < 9) for k in range(10)]  # it grew in jerks
        name = f"b{i + 1}"
        w.chain(name, [key(points, u) for u in (0, 0.28, 0.54, 0.78, 1.0)], parent, "skin", stiffness=(0.9, 0.5), delay=(0.06 + 0.015 * i, 0.24 + 0.02 * i))
        radius = lambda t, thick=thick: thick * (1 - 0.8 * t ** 1.4)  # noqa: E731
        vine(w, points, radius, name, 2, 2.6, 19, 3, glow=(0.0, 0.7), tight=0.6, inner=3)
        lines.append((name, points, radius))
        # ---- thorns on both sides, the long ones outside
        count = 10 if i < 4 else 8
        for k in range(count):
            t = lerp(0.1, 0.94, (k + 0.5 * rng.random()) / count)
            _, p, x, d, z = line(points, [t])[0]
            side = -1 if k % 3 else 1
            size = (1.7, 0.7, 1.05)[k % 3] * lerp(1.1, 0.7, t) * (1.1 if side < 0 else 0.8)
            out = (x * side + z * rng.uniform(-0.3, 0.5)).normalized()
            sting(w, "body", p + out * radius(t) * 0.6, out, d, size, 0.06 + 0.075 * size, name, (0.75, 1.0), 3, 4)
    # ---- the big thorns of the arm
    for u, size, bone in ((0.36, 1.3, "arm2"), (0.56, 1.0, "arm2"), (0.72, 2.3, "hand")):
        p = key([V(q) for q in ARM], u)
        horn(w, "body", p, [way(100) * size * 0.45, way(112, 8) * size, way(78, 14) * size * 1.35], 0.16 + 0.07 * size, bone, 5, 5, (0.5, 1.0))
    # ---- torn leaves
    for j, (b, t, long, turn) in enumerate(((0, 0.36, 2.0, -70), (1, 0.42, 1.7, -96), (2, 0.4, 1.9, -78), (3, 0.36, 1.6, -100), (4, 0.4, 1.3, -86), (0, 0.6, 1.4, -104))):
        name, points, _ = lines[b]
        p = key(points, t)
        links = w.chains[name]
        d = way(turn, 14)
        bone = w.bone(f"leaf{j + 1}", p, p + d * long, links[min(3, int(t * 4))], "ribbon", stiffness=0.3, delay=0.3)
        w.feather("second", p, d, long, long * 0.52, bend=(30, -50), curl=30, roll=rng.uniform(-30, 30), steps=5, lead=0.5, tip=0.35, point=1.3, root=0.12,
                  notches=[(0.4, "lead", 0.7), (0.62, "trail", 0.75), (0.8, "lead", 0.5)], shade=(0.4, 0.9), thick=0.05, droop=0.25, weights=bone,
                  inlays=[dict(slot="light", start=0.05, end=0.8, width=0.09, shade=[1.0, 0.5], rise=0.02)])
    w.point("Tip", key(lines[0][1], 0.6))
    w.point("Edge", key(lines[2][1], 0.75))
    w.point("Joint", V(ARM[2]) + BACK * 0.5)
    w.point("Aura", (0, -0.6, 0.6))
    poses(w)


def poses(w):
    def laid(arm, turn, back):
        return door(w, swing(w, {}, arm), [(f"b{i + 1}_1", a, back) for i, a in enumerate(turn)])
    w.poses["up"] = laid([("arm1", 50, 28), ("arm2", 78, 16), ("hand", 64, 12)], (22, 22, 20, 18, 14, 8), 14)
    w.poses["down"] = laid([("arm1", 6, 24), ("arm2", 32, 8), ("hand", 14, 4)], (-44, -36, -28, -20, -12, -4), 4)
    w.poses["settle"] = laid([("arm1", 32, 44), ("arm2", 64, 40), ("hand", 46, 46)], (-16, -12, -8, 4, 8, 12), 57)
    w.poses["fold"] = laid([("arm1", 34, 56), ("arm2", 66, 56), ("hand", 40, 60)], (-26, -22, -16, -6, 4, 10), 71)
    for pose in w.poses.values():
        hang(w, pose, [f"leaf{k + 1}" for k in range(6)])
