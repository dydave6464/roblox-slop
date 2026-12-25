"""Geode (legendary): broken geodes that hang in the air in the shape of a wing. Each one is a long rough shell, open towards the
player: dark stone, a thin glowing line, a pale band and a hollow full of amethyst. A stone lid stands open on the leading side of
every shell; folded, the lids close and only grey stone is left."""
from mathutils import Vector

from crystal_parts import install, rings, rock, spike, wire
from kit import BACK, lerp, square, way

V = Vector
STONE = (0.60, 0.92, 0.46)  # turns the violet of the palette into grey rock
DARK = (0.26, 0.38, 0.22)
DEEP = (0.42, 0.24, 0.52)  # the foot of a crystal


def shell(w, name, base, d, long, wide, deep, lid, count):
    """One open geode with its crystals on bone `name`, its lid on bone `lid`."""
    x, y, z = square(d, V((-0.12, -1, 0.1)))

    def at(a, b, c):
        return base + x * a * wide / 2 + y * b * long + z * c
    # half a turn from the foot over the leading side to the broken tip, and back; widest in the outer half
    outline = [(-0.42, 0.02), (-0.8, 0.24), (-1.0, 0.55), (-0.82, 0.8), (-0.44, 0.93), (0.1, 0.87), (0.62, 0.95), (0.98, 0.66), (0.9, 0.36), (0.5, 0.06)]
    outline = [(a * (1 + 0.09 * w.rng.uniform(-1, 1)), b + 0.02 * w.rng.uniform(-1, 1)) for a, b in outline]
    n = len(outline)

    def loop(size, c, rough=0.0):
        less = (1 - size) * wide / 2 / long  # the same width of rim on all sides
        return [at(a * size, lerp(b, 0.5, min(1, less / max(0.05, abs(b - 0.5)))), c + rough * w.rng.uniform(-1, 1)) for a, b in outline]
    stone = [[tuple(c * w.rng.uniform(0.75, 1.0) for c in STONE) for _ in range(n)] for _ in range(2)]
    rings(w, "body", [loop(0.4, -deep), loop(0.86, -deep * 0.62, 0.05), loop(1.0, -0.04), loop(0.93, 0.17, 0.07), loop(0.77, 0.05), loop(0.77, -deep * 0.3)],
          [DARK, *stone, STONE, DARK, DARK], name, low=0.4, jitter=0.34)
    rings(w, "light", [loop(0.82, -0.03), loop(0.79, 0.13), loop(0.7, 0.03)], [0.8, 1.0, 0.9], name, hoop=True, low=0.85)
    rings(w, "body", [loop(0.74, -deep * 0.4), loop(0.74, 0.05), loop(0.58, -deep * 0.15), loop(0.46, -deep * 0.38)], [DEEP, (0.95, 0.9, 1.0), (0.6, 0.45, 0.7), (0.16, 0.08, 0.22)], name,
          low=0.55, jitter=0.25)

    crack = [at(0.5, 0.2, -deep * 0.84), at(0.12, 0.36, -deep * 1.02), at(0.28, 0.52, -deep * 1.02), at(-0.2, 0.64, -deep * 1.02), at(-0.6, 0.72, -deep * 0.86)]
    wire(w, "light", crack, [0.02, 0.07, 0.05, 0.06, 0.015], name, 0.8, -z, sides=3)  # the front is a closed shell with a glowing crack

    def amethyst(p, lean, high, thick, slot="body", sides=5):
        spike(w, slot, p, lean, high, thick, name, sides, 0.64, 0.85, 0.35, 0.72, V((0.1, -1, 0.2)), w.rng.random() * 3, ((0.8, 0.8, 0.8) if slot == "light" else DEEP, 1.0),
              low=0.5, jitter=0.2)
    for i in range(count):  # down the middle, growing towards the tip
        u = i / (count - 1)
        side = (0.1, -0.2, 0.28)[i % 3]
        amethyst(at(side, 0.14 + 0.62 * u, -deep * 0.4), d * lerp(0.55, 1.9, u) + z * lerp(1.1, 0.8, u) + x * side * 0.8, wide * (0.75, 0.48, 0.55)[i % 3] * lerp(0.85, 1.5, u),
                 wide * (0.36, 0.24, 0.2)[i % 3], "light" if i % 4 == 3 else "body", 6 if i % 3 == 0 else 5)
    for i in range(count):  # from the trailing wall and the leading wall inwards
        u = (i + 0.5) / count
        side = 0.66 if i % 2 else -0.62
        amethyst(at(side, 0.12 + 0.7 * u, -deep * 0.22), z * 0.9 - x * side * 0.7 + d * (0.5 + 0.8 * u), wide * (0.36 + 0.12 * (i % 3)), wide * 0.19, "second" if i % 3 == 1 else "body")
    for side, a, size in ((-0.3, -0.24, 0.8), (0.42, 0.32, 0.72), (0.06, 0.02, 1.35)):  # broken through the tip
        amethyst(at(side, 0.78, -deep * 0.25), d + x * a + z * 0.14, wide * 0.68 * size, wide * 0.26 * size ** 0.5, "body", 6)
    # the lid: two broken plates over the leading side, the light falls out under them
    for lo, hi, reach in ((0.1, 0.42, 0.62), (0.46, 0.8, 0.5)):
        plan = [(-1.02, lo), (-1.1, lerp(lo, hi, 0.55)), (-1.0, hi), (-1.0 + 0.75 * reach, hi - 0.02), (-1.0 + reach, lerp(lo, hi, 0.62)), (-1.0 + 1.15 * reach, lerp(lo, hi, 0.3)), (-1.0 + 0.6 * reach, lo + 0.01)]
        plan = [(a, b + 0.012 * w.rng.uniform(-1, 1)) for a, b in plan]
        middle = (sum(p[0] for p in plan) / len(plan), sum(p[1] for p in plan) / len(plan))

        def layer(size, c):
            return [at(lerp(middle[0], a, size), lerp(middle[1], b, size), c + 0.55 * (a + 1.0) * wide / 2) for a, b in plan]
        rings(w, "body", [layer(0.96, 0.13), layer(1.0, 0.2), layer(0.72, 0.36)], [DARK, [tuple(c * w.rng.uniform(0.75, 1) for c in STONE) for _ in plan], STONE], lid, low=0.4, jitter=0.34)


def build(w):
    install(w)
    root, elbow, wrist, end = V((0.55, -0.35, 0.15)), V((1.7, -0.95, 1.1)), V((2.45, -1.2, 2.9)), V((3.6, -1.35, 3.65))
    w.arm(root, elbow, wrist, end)
    # ---- shells: base, angle, length, width, parent
    for i, (p, a, back, long, wide, parent, n) in enumerate((
            (V((3.2, -1.42, 3.75)), 40, 12, 6.0, 2.6, "hand", 9), (V((3.15, -1.62, 2.2)), 11, 14, 5.9, 2.75, "hand", 9), (V((2.4, -1.4, 0.95)), -20, 16, 4.6, 2.35, "arm2", 7),
            (V((1.35, -1.0, 0.2)), -54, 18, 3.1, 1.75, "arm1", 5))):
        d = way(a, back)
        name = w.bone(f"f{i + 1}", p, p + d * long, parent, "plate", V((-0.12, -1, 0.1)), stiffness=0.85, delay=0.14 + 0.04 * i)
        x, _, _ = square(d, V((-0.12, -1, 0.1)))
        q = p - x * wide / 2 + d * long * 0.2 + BACK * 0.12
        lid = w.bone(f"lid{i + 1}", q, q + d * long * 0.5, name, "plate", V((-0.12, -1, 0.1)), stiffness=0.9, delay=0.18 + 0.04 * i)
        shell(w, name, p, d, long, wide, 0.6 * wide ** 0.5, lid, n)
    # ---- broken boulders along the arm, each with a few crystals
    for i, (p, d, size, bone, slot) in enumerate(((V((0.72, -0.42, 0.25)), way(38, 10), (0.7, 0.85, 0.6), "arm1", 0), (V((1.62, -0.85, 1.12)), way(52, 10), (0.95, 1.15, 0.8), "arm2", 1),
                                                  (V((2.18, -1.05, 2.2)), way(66, 8), (0.8, 0.8, 0.7), "arm2", 0), (V((2.75, -1.25, 3.2)), way(34, 8), (1.15, 1.4, 0.95), "hand", 1))):
        rock(w, "body", p, d, size, bone, 8, shade=(tuple(0.75 * c for c in STONE), STONE), low=0.48, jitter=0.25)
        for k, (a, long) in enumerate(((112, 1.0), (84, 1.5), (140, 0.75), (60, 0.9))[:4 if slot else 3]):
            spike(w, "body" if k != 2 else "second", p + BACK * 0.12 + way(a, 20) * size[0] * 0.25, way(a - 10 * i, 24), long * size[1] * 0.95, 0.3 * size[1], bone, 6, 0.68,
                  shade=(DEEP, 1.0), low=0.42, jitter=0.16)
        spike(w, "light", p + BACK * size[2] * 0.3, BACK + way(80), size[1] * 0.45, 0.24 * size[1], bone, 5, 0.6, shade=(0.6, 1.0), low=0.8)
    # ---- crumbs of stone and crystal that float in the gaps
    for i, (p, size) in enumerate(((V((5.4, -1.8, 3.9)), 0.3), (V((4.9, -1.9, 1.95)), 0.26), (V((3.6, -1.7, 0.45)), 0.24), (V((9.0, -2.6, 6.0)), 0.34), (V((2.1, -1.4, -0.6)), 0.2))):
        name = w.bone(f"bit{i + 1}", p, p + V((0, 0, size)), ("f1", "f2", "f3", "f1", "f4")[i], "plate", stiffness=0.4, delay=0.3)
        if i % 2:
            spike(w, "body", p, way(60 + 40 * i, 20), size * 2.6, size * 0.9, name, 5, 0.55, shade=(0.6, 1.0), low=0.45)
        else:
            rock(w, "body", p, way(30 * i, 0), (size, size * 1.2, size), name, 6, shade=(STONE, STONE), low=0.5)
    w.point("Tip", V((3.75, -1.42, 3.95)) + way(40, 12) * 6.4)
    w.point("Aura", (0, -0.6, 0.8))
    w.point("Glow", (4.2, -1.9, 2.9))

    w.poses["up"] = up = w.flap(1, arm=(14, 7, 5), lag=6, bend=6)
    w.poses["down"] = down = w.flap(-1, arm=(36, 14, 8), lag=6, bend=6)
    fold = w.poses["fold"] = {}
    for b, a, k in (("arm1", 40, 34), ("arm2", 88, 24), ("hand", 40, 40)):
        w.aim(fold, b, way(a, k), V((0.5, -1, 0)))
    for i in range(4):
        w.aim(fold, f"f{i + 1}", way(-70 - 3 * i, (46, 48, 52, 50)[i]), V((-0.5, 1, 0)))  # the stone outside turns to the player
    settle = w.poses["settle"] = {}
    for b, a, k in (("arm1", 24, 42), ("arm2", 62, 30), ("hand", 4, 42)):
        w.aim(settle, b, way(a, k), V((0.45, -1, 0.1)))
    for i in range(4):
        w.aim(settle, f"f{i + 1}", way((-34, -46, -58, -72)[i], (52, 48, 44, 40)[i]), V((0.45, -1, 0.1)))
    for i in range(4):  # the lids: closed when folded, half closed at rest
        fold[f"lid{i + 1}"], settle[f"lid{i + 1}"] = (0, 26, 0), (0, 12, 0)
        up[f"lid{i + 1}"], down[f"lid{i + 1}"] = (0, -34, 0), (0, 8, 0)
    w.notes["lids"] = "bones lid1..4 turn about Y: 26 closed, 0 rest, -34 wide open; under them is the glow"
