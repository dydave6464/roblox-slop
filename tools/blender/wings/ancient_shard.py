"""Ancient Shard (legendary): the broken tablets of a lost temple, held in the shape of a wing by threads of golden light. Every long
stone is snapped in two, teal signs run over it and teal crystal shows where it broke. Nothing touches: gaps everywhere."""
from mathutils import Vector

from crystal_parts import install, rings, rock, spike
from kit import square, way

V = Vector
STONE = (0.74, 0.40, 0.45)  # turns the teal of the palette into grey stone
PALE = (0.80, 0.52, 0.58)  # further out
DARK = (0.42, 0.24, 0.28)
SIGNS = (  # strokes in a field of 1 x 1.4, invented: an eye in a gate, a stair, a roof over water, two peaks, a key
    ((-0.5, 0, -0.5, 1.4), (0.5, 0, 0.5, 1.4), (-0.5, 1.4, 0, 1.0), (0, 1.0, 0.5, 1.4), (0, 0.2, 0, 0.6)),
    ((-0.5, 0.1, -0.1, 0.1), (-0.1, 0.1, -0.1, 0.65), (-0.1, 0.65, 0.35, 0.65), (0.35, 0.65, 0.35, 1.35)),
    ((-0.5, 0.15, 0, 0.45), (0, 0.45, 0.5, 0.15), (-0.5, 0.8, 0, 1.3), (0, 1.3, 0.5, 0.8), (0, 0.72, 0, 0.95)),
    ((-0.5, 0.0, -0.1, 0.9), (-0.1, 0.9, 0.12, 0.35), (0.12, 0.35, 0.5, 1.35)),
    ((0, 0, 0, 0.8), (0, 0.8, -0.35, 1.1), (-0.35, 1.1, 0, 1.4), (0, 1.4, 0.35, 1.1), (0.35, 1.1, 0, 0.8), (0, 0.25, 0.35, 0.25)))


def frame(origin, d, normal):
    x, y, z = square(d, normal)
    return lambda a, b, c=0.0: V(origin) + x * a + y * b + z * c


def stroke(w, slot, at, line, wide, front, back, weights, shade=1.0):
    """A sign cut through the stone: it shows on both faces."""
    ax, ay, bx, by = line
    d = V((bx - ax, by - ay, 0)).normalized()
    s, e = V((-d.y, d.x, 0)) * wide / 2, d * wide * 0.5
    corners = [V((ax, ay, 0)) - e - s, V((ax, ay, 0)) - e + s, V((bx, by, 0)) + e + s, V((bx, by, 0)) + e - s]
    rings(w, slot, [[at(p.x, p.y, c) for p in corners] for c in (front, back)], [times_(shade, 0.9), shade], weights, low=0.85, jitter=0.05)


def times_(a, k):
    return tuple(k * c for c in a) if isinstance(a, tuple) else a * k


def stone(w, at, plan, thick, weights, tone=1.0, grey=STONE):
    """A tablet with a worn edge; plan in studs."""
    plan = [(a + 0.03 * w.rng.uniform(-1, 1), b + 0.03 * w.rng.uniform(-1, 1)) for a, b in plan]
    n = len(plan)
    middle = (sum(p[0] for p in plan) / n, sum(p[1] for p in plan) / n)

    def loop(c, less):
        r = []
        for a, b in plan:
            v = V((middle[0] - a, middle[1] - b, 0))
            v = v.normalized() * min(less, v.length * 0.4)
            r.append(at(a + v.x, b + v.y, c))
        return r
    tones = [[times_(grey, tone * w.rng.uniform(0.62, 1.0)) for _ in range(n)] for _ in range(2)]
    rings(w, "body", [loop(-thick / 2, 0.1), loop(-thick * 0.28, 0), loop(thick * 0.24, 0), loop(thick / 2, 0.12)], [DARK, times_(DARK, 1.1), tones[0], [times_(grey, tone * w.rng.uniform(0.82, 1.0)) for _ in range(n)]], weights,
          low=0.45, jitter=0.22)


def shards(w, at, spots, weights):
    for a, b, da, db, long, wide in spots:
        p, q = at(a, b), at(a + da, b + db)
        spike(w, "body", p, q - p, long, wide, weights, 5, 0.6, 0.8, 0.35, 0.7, shade=((0.3, 0.45, 0.5), 1.0), low=0.36, jitter=0.25)


def monolith(w, i, base, d, long, wide, thick, parent):
    """Two pieces on two bones; the outer one leans to the leading side, so the row curves like feathers. A thread of light joins them."""
    normal = V((-0.12, -1, 0.1))
    at = frame(base, d, normal)
    x = square(d, normal)[0]
    cut = long * (0.5, 0.46, 0.54, 0.48, 0.52, 0.5)[i % 6]
    s = 1 if i % 2 else -1
    h, far = wide / 2, long - cut - 0.24
    lean = (d - x * 0.2).normalized()
    foot = at(0.05 * s, cut + 0.24, 0.08 * s)
    up = frame(foot, lean, normal)
    low = w.bone(f"f{i + 1}", at(0, 0), at(0, cut), parent, "plate", normal, stiffness=0.85, delay=0.12 + 0.03 * i)
    high = w.bone(f"top{i + 1}", foot, up(0, far), low, "plate", normal, stiffness=0.6, delay=0.2 + 0.03 * i)
    stone(w, at, [(-h * 0.4, 0.0), (-h * 0.86, cut * 0.3), (-h * 1.04, cut * 0.72), (-h * 0.96, cut - 0.26 * s), (-h * 0.3, cut - 0.1), (h * 0.12, cut + 0.16 * s), (h * 0.96, cut + 0.28 * s),
                  (h * 1.04, cut * 0.6), (h * 0.74, cut * 0.22), (h * 0.3, 0.03)], thick, low)
    stone(w, up, [(-h * 0.94, -0.26 * s), (-h * 0.3, -0.1), (h * 0.12, 0.16 * s), (h * 0.96, 0.28 * s), (h * 0.9, far * 0.4), (h * 0.6, far * 0.72), (h * 0.1, far * 0.86), (-h * 0.42, far * 0.9), (-h * 0.86, far * 0.66),
                  (-h * 1.04, far * 0.32)], thick * 0.86, high, 1.0, PALE)
    # one sign on the inner piece with two short lines under it, one broken line that runs to the crystal on the outer piece
    f, b = -thick / 2 - 0.012, thick / 2 + 0.02
    size = wide * 0.62
    for line in SIGNS[(i + 2) % 5]:
        stroke(w, "body", at, (line[0] * size, cut * 0.5 + (line[1] - 0.45) * size, line[2] * size, cut * 0.5 + (line[3] - 0.45) * size), 0.1, f, b, low)
    f, b = -thick * 0.43 - 0.012, thick * 0.43 + 0.02
    run = [(0.12, 0.13), (-0.14, 0.3), (0.16, 0.44), (-0.12, 0.6), (-0.08, 0.84)]
    for p, q in zip(run, run[1:]):
        stroke(w, "body", up, (p[0] * wide, p[1] * far, q[0] * wide, q[1] * far), 0.1, f, b, high)
    # golden band and thread
    stroke(w, "light", at, (-h * 0.62, cut * 0.1, h * 0.5, cut * 0.1), 0.085, -thick / 2 - 0.02, thick / 2 + 0.03, low)
    for side in (-0.2, 0.22):
        w.tube("light", [at(side * wide, cut * 0.8), at(side * wide, cut + 0.05), up(side * wide, 0.0), up(side * wide, far * 0.2)], [0.02, 0.045, 0.045, 0.02], 4, steps=3,
               weights=w.mix(low, high, lambda t: 1.0 if t > 0.5 else 0.0))
    # crystal in the break and at the tip
    shards(w, at, [(-h * 0.5, cut - 0.3, -0.12, 0.4, 0.56, 0.26), (h * 0.55, cut - 0.15, 0.12, 0.4, 0.5, 0.24)], low)
    shards(w, up, [(-h * 0.15, far * 0.62, -0.1, 1.0, wide * 1.75, wide * 0.58), (h * 0.42, far * 0.58, 0.02, 1.0, wide * 1.05, wide * 0.3), (-h * 0.62, far * 0.52, -0.16, 1.0, wide * 1.15, wide * 0.26)], high)
    return up(-0.1 * wide, far * 0.62 + wide * 1.7)


def build(w):
    install(w)
    root, elbow, wrist, end = V((0.55, -0.35, 0.2)), V((1.55, -0.95, 1.05)), V((2.2, -1.2, 2.75)), V((3.2, -1.35, 3.5))
    w.arm(root, elbow, wrist, end)
    tips = []
    for i, (p, a, back, long, wide, thick, parent) in enumerate((
            (V((2.75, -1.35, 3.95)), 46, 12, 6.3, 1.4, 0.44, "hand"), (V((3.2, -1.5, 3.05)), 25, 13, 6.5, 1.5, 0.46, "hand"), (V((3.05, -1.55, 2.0)), 5, 14, 5.6, 1.5, 0.46, "hand"),
            (V((2.55, -1.45, 1.1)), -15, 15, 4.6, 1.36, 0.42, "arm2"), (V((1.85, -1.2, 0.45)), -36, 16, 3.6, 1.18, 0.38, "arm2"), (V((1.05, -0.85, -0.1)), -60, 17, 2.7, 0.98, 0.34, "arm1"))):
        tips.append(monolith(w, i, p, way(a, back), long, wide, thick, parent))
    # ---- small tablets, one sign each, float in front of the roots
    for i, (p, a, size, parent) in enumerate(((V((2.6, -1.85, 3.75)), 58, 1.45, "hand"), (V((2.85, -2.05, 2.85)), 28, 1.5, "hand"), (V((2.5, -1.95, 1.85)), 2, 1.35, "arm2"),
                                             (V((1.95, -1.7, 1.1)), -24, 1.15, "arm2"), (V((1.2, -1.25, 0.5)), -46, 0.95, "arm1"))):
        d = way(a + 6 * w.rng.uniform(-1, 1), 10)
        name = w.bone(f"rune{i + 1}", p, p + d * size, parent, "plate", stiffness=0.6, delay=0.16 + 0.03 * i)
        at = frame(p, d, V((-0.1, -1, 0.15)))
        h = size * 0.42
        stone(w, at, [(-h * 0.7, 0.0), (-h * 1.02, size * 0.6), (-h * 0.75, size * 0.98), (-h * 0.1, size * 1.16), (h * 0.7, size * 0.9), (h, size * 0.5), (h * 0.62, size * 0.04)], 0.3, name, 1.0, PALE)
        for one in SIGNS[i]:
            stroke(w, "body", at, tuple(c * size * 0.52 + (0 if k % 2 == 0 else 0.16 * size) for k, c in enumerate(one)), 0.095, -0.16, 0.175, name)
    # ---- the arm: temple stones in a row with light between them
    for p, a, size, bone in ((V((0.72, -0.5, 0.3)), 40, (0.72, 0.8, 0.6), "arm1"), (V((1.4, -0.9, 0.98)), 50, (0.7, 0.75, 0.6), "arm1"), (V((1.85, -1.1, 1.85)), 70, (0.72, 0.8, 0.6), "arm2"),
                             (V((2.25, -1.25, 2.85)), 62, (0.85, 0.95, 0.7), "hand")):
        d = way(a, 10)
        at = frame(p, d, V((-0.1, -1, 0.15)))
        h, k = size[0] / 2, size[1] / 2
        stone(w, at, [(-h * 0.7, -k), (-h, -k * 0.4), (-h * 0.9, k * 0.7), (-h * 0.4, k), (h * 0.6, k * 0.9), (h, k * 0.2), (h * 0.8, -k * 0.8)], size[2], bone)
        stroke(w, "light", at, (-h * 0.5, 0, h * 0.5, 0), 0.09, -size[2] / 2 - 0.02, size[2] / 2 + 0.03, bone)
        shards(w, at, [(-h * 0.8, 0.0, -0.6, 0.5, size[1] * 0.75, 0.24), (-h * 0.7, -k * 0.6, -0.6, 0.2, size[1] * 0.5, 0.2)], bone)
    w.tube("light", [root, elbow, wrist, wrist + way(62, 10) * 0.4], [0.03, 0.06, 0.06, 0.02], 4, steps=5, weights=w.follow("arm"))
    # ---- crumbs
    for i, (k, inward, size) in enumerate(((0, 0.22, 0.42), (1, 0.12, 0.36), (2, 0.16, 0.4), (3, 0.14, 0.34), (4, 0.05, 0.28))):
        p, parent = ((tips[k] + tips[k + 1]) / 2).lerp(wrist, inward), f"f{k + 1}"  # in the gap between two tablets
        name = w.bone(f"bit{i + 1}", p, p + V((0, 0, size)), parent, "plate", stiffness=0.3, delay=0.32)
        if i % 2:
            spike(w, "body", p, way(35 + 50 * i, 15), size * 2.4, size * 0.9, name, 5, 0.5, shade=((0.5, 0.6, 0.65), 1.0), low=0.45)
        else:
            rock(w, "body", p, way(40 * i, 0), (size, size * 1.3, size), name, 6, shade=(STONE, STONE), low=0.45, jitter=0.2)
    w.point("Tip", tips[1])
    w.point("Aura", (0, -0.6, 0.8))
    w.point("Runes", (3.2, -1.9, 2.4))
    w.poses["up"] = w.flap(1, arm=(12, 7, 5), lag=6, bend=6)
    w.poses["down"] = w.flap(-1, arm=(36, 14, 8), lag=6, bend=6)
    fold = w.poses["fold"] = {}
    for b, a, k in (("arm1", 40, 34), ("arm2", 88, 24), ("hand", 60, 40)):
        w.aim(fold, b, way(a, k), V((0.5, -1, 0)))
    for i in range(6):
        w.aim(fold, f"f{i + 1}", way(-68 - 3 * i, 66 - 4 * i), V((0.6, -1, 0)))
    settle = w.poses["settle"] = {}
    for b, a, k in (("arm1", 26, 49), ("arm2", 66, 36), ("hand", 10, 51)):
        w.aim(settle, b, way(a, k), V((0.45, -1, 0.1)))
    for i in range(6):
        w.aim(settle, f"f{i + 1}", way((-34, -40, -46, -54, -64, -76)[i], (62, 61, 57, 52, 48, 44)[i]), V((0.45, -1, 0.1)))
        settle[f"top{i + 1}"] = (5 * (-1) ** i, 9 * (-1) ** i, 7 * (-1) ** (i // 2), 0.05 * (-1) ** i, 0.14, 0.08 * (-1) ** (i // 2))  # at rest the broken ends hang loose
    for i in range(5):
        settle[f"rune{i + 1}"] = (0, 12 * (-1) ** i, 10 * (-1) ** (i // 2), 0, 0, 0.12)
    w.notes["order"] = "rune1..5, then f1..6 with top1..6: light the signs in this order"
