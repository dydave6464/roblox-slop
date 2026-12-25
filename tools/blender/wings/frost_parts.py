"""Shared shapes of the Frozen Planet wings, on top of crystal_parts.py: icicles that always hang straight down, branches of frost,
and the six palettes (until they are in guns/kit.py). Call start(w, style) first."""
from mathutils import Vector

from crystal_parts import gem, install, rings, spike
from kit import BACK, PALETTES, key, lerp, square

V = Vector
DOWN = V((0, 0, -1))
FROST = {  # body, second, light: the same three as in guns/kit.py
    "frost": ((222, 240, 250), (84, 132, 184), (138, 192, 204)),
    "frozen": ((184, 222, 246), (42, 62, 124), (84, 170, 204)),
    "absolute_zero": ((226, 242, 255), (52, 100, 204), (156, 198, 204)),
    "glacier": ((204, 232, 250), (30, 66, 124), (74, 196, 204)),
    "aurora": ((164, 255, 222), (66, 74, 138), (70, 204, 142)),
    "ancient_frost": ((196, 222, 238), (78, 88, 108), (204, 148, 64)),
}
for _name, _colours in FROST.items():
    PALETTES.setdefault(_name, _colours)


def start(w, style):
    install(w)
    w.style = style
    w.notes["palette"] = [list(c) for c in PALETTES[w.name]]


def icicle(w, slot, top, length, width, weights, sides=5, lean=(0.0, 0.0), shade=(0.5, 1.0), **light):
    """Hangs straight down: a thick root, one swelling, a long needle."""
    top = V(top)
    turn = w.rng.random() * 6
    d = (DOWN + V((lean[0], lean[1], 0))).normalized()
    x, y, z = square(d, BACK)
    import math
    r = width / 2

    def loop(h, k):
        return [top + y * h * length + (x * math.cos(a) + z * math.sin(a)) * r * k * (1 + 0.12 * w.rng.uniform(-1, 1)) for a in (turn + 2 * math.pi * i / sides for i in range(sides))]
    light.setdefault("low", 0.5)
    return rings(w, slot, [loop(-0.04, 0.7), loop(0.1, 1.0), loop(0.42, 0.5), [top + d * length]], [shade[0], lerp(*shade, 0.35), lerp(*shade, 0.75), shade[1]], weights, **light)


def needle(w, slot, base, tip, wide, weights, sides=4, shade=(0.6, 1.0), waist=0.24, **light):
    """A thin branch: thickest near its foot, sharp at the end. 14 triangles with 4 sides."""
    d = V(tip) - V(base)
    light.setdefault("low", 0.5)
    return spike(w, slot, base, d, d.length, wide, weights, sides, waist, 0.8, 0.0, 0.7, shade=shade, **light)


def bough(points, u):
    """Point and direction on a curve."""
    a, b = key(points, max(0, u - 0.02)), key(points, min(1, u + 0.02))
    return key(points, u), (b - a).normalized()


def blend(*c):
    return tuple(x / 255 for x in c)


__all__ = ["BACK", "DOWN", "FROST", "blend", "bough", "gem", "icicle", "needle", "rings", "spike", "start", "swing"]


def swing(w, pose, bones, normal_turn=0.0):
    """Turns bones only about the upright axis, like a door: what hangs down keeps hanging down. bones: [(name, angle, back)]."""
    import math
    for name, angle, back in bones:
        a, b = math.radians(angle), math.radians(back)
        d = V((math.cos(a) * math.cos(b), -math.cos(a) * math.sin(b), math.sin(a)))
        c = math.radians(back + normal_turn)
        w.aim(pose, name, d, V((-math.sin(c), -math.cos(c), 0)))
