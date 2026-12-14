"""Natural side walls: pieces of 30 studs of rock, earth, roots, ice or cloud, with something in them that may
glow: lava, water, crystals, moss, mushrooms or ore. The shapes are shared by all biomes; each biome
gives its own colours (biomes/build/nature.py).

The colours are roles: p the wall, s a second tone of it, w what lies on top, d loose rocks, g what glows.
A piece runs along x, its front looks to -y, and it stands on z = 0."""
import random
from math import cos, pi, sin

from mathutils import Vector as V

from props import LR, UP

LONG, HIGH = 33, 24  # a little longer than 30, so pieces grow into each other


def lerp(a, b, k):
    return a + (b - a) * k


class Face:
    """The front of a wall: y at any x and z."""

    def __init__(self, xs, zs, ys):
        self.xs, self.zs, self.ys = xs, zs, ys

    def __call__(self, x, z):
        def find(v, l):
            v = min(max(v, l[0]), l[-1])
            for i in range(len(l) - 1):
                if v <= l[i + 1]:
                    return i, (v - l[i]) / (l[i + 1] - l[i])
        i, a = find(x, self.xs)
        k, b = find(z, self.zs)
        return lerp(lerp(self.ys[i][k], self.ys[i + 1][k], a), lerp(self.ys[i][k + 1], self.ys[i + 1][k + 1], a), b)


def stone(r, m, c, q, rnd, flat=.75):
    r.ball(m, c, (q * rnd.uniform(.85, 1.2), q * rnd.uniform(.8, 1.1), q * flat * rnd.uniform(.85, 1.2)), (rnd.uniform(-25, 25), rnd.uniform(-25, 25), rnd.uniform(0, 180)), n=7, k=4)


def foot(r, face, rnd, n=7):
    """Loose rocks at the foot of the wall."""
    for i in range(n):
        x = -14 + 28 * (i + rnd.random() * .8) / n
        q = rnd.uniform(.8, 2.2)
        stone(r, "d" if i % 3 else "s", (x, face(x, 1) - q * .5, q * .25), q, rnd)


def cap(r, xs, tops, face, rnd, drip=3, back=5):
    """Grass, snow or sand on top, hanging over the edge."""
    rings = []
    for x, h in zip(xs, tops):
        low, y = rnd.uniform(.8, drip), face(x, h)
        rings.append([(x, y - .7, h - low), (x, y - .9, h + .2), (x, y + 1.2, h + 1.3), (x, back - .4, h + 1), (x, back + .3, h - .6)])
    r._sweep("w", rings)


# The walls. Each returns its face.
def cliff(r, rnd, top=True):
    """Broken rock, wider at the foot."""
    xs, zs = [-LONG / 2 + LONG * i / 10 for i in range(11)], [-1, 2.5, 6, 10, 14, 18, 21.5, HIGH]
    tops = [HIGH + rnd.uniform(-2.4, 2.4) for _ in xs]
    lean = [rnd.uniform(-1.2, 1.2) for _ in xs]
    ys = [[-3.4 + 3 * (k / 7) ** .8 + lean[i] + rnd.uniform(-.9, .9) for k in range(8)] for i in range(len(xs))]
    face = Face(xs, zs, ys)
    r._sweep("p", [[(x + (rnd.uniform(-.7, .7) if 0 < i < 10 and 0 < k < 7 else 0), ys[i][k], z * tops[i] / HIGH if z > 0 else z) for k, z in enumerate(zs)] + [(x, 5, tops[i]), (x, 5, -1)] for i, x in enumerate(xs)])
    for _ in range(6):  # ledges
        x, z = rnd.uniform(-14, 14), rnd.uniform(4, 20); q = rnd.uniform(1.6, 3)
        stone(r, "s", (x, face(x, z) + q * .35, z), q, rnd, .6)
    if top:
        cap(r, xs, tops, face, rnd)
    foot(r, face, rnd)
    return face


def layers(r, rnd):
    """Bands of sandstone, worn by the wind."""
    xs = [-LONG / 2 + LONG * i / 8 for i in range(9)]
    zs, z = [-1], -1
    while z < HIGH - 3:
        z += rnd.uniform(2.6, 4.6); zs.append(min(z, HIGH))
    if zs[-1] < HIGH:
        zs[-1] = HIGH
    wave = [rnd.uniform(-.9, .9) for _ in xs]
    front = []
    for k in range(len(zs) - 1):
        o = -2.6 + 2.6 * k / len(zs) + (-.7 if k % 2 else .7)
        ys = [o + wave[i] + rnd.uniform(-.35, .35) for i in range(len(xs))]
        front.append(ys)
        rise = [rnd.uniform(-1.4, 1.4) if k == len(zs) - 2 else 0 for _ in xs]
        r._sweep(("p", "s")[k % 2], [[(x, ys[i] + .3, zs[k] - .1), (x, ys[i] - .2, lerp(zs[k], zs[k + 1], .3)), (x, ys[i], zs[k + 1] + rise[i]), (x, 5, zs[k + 1] + rise[i]), (x, 5, zs[k] - .1)] for i, x in enumerate(xs)])
    face = Face(xs, [(zs[k] + zs[k + 1]) / 2 for k in range(len(zs) - 1)], [[f[i] - .2 for f in front] for i in range(len(xs))])
    cap(r, xs, [HIGH + .6] * len(xs), face, rnd, 1.4)
    foot(r, face, rnd)
    return face


def columns(r, rnd):
    """Six-sided pillars of stone or ice, all of another height."""
    xs, ys, back = [], [], []
    x = -LONG / 2 + 1.5
    while x < LONG / 2:
        q = rnd.uniform(1.7, 2.5); y = rnd.uniform(-2, .2); h = HIGH + rnd.uniform(-5, 5)
        r.cyl(rnd.choice("pps"), (x, y, -1), (x + rnd.uniform(-.3, .3), y + .6, h), q * 1.08, q * .96, 6)
        r.cyl("w", (x, y + .6, h - .1), (x, y + .6, h + .5), q * .98, q * .6, 6)
        if rnd.random() < .6:
            k = rnd.uniform(.7, 1.3); h2 = rnd.uniform(2.5, 9); r.cyl("s", (x + .8, y - q - k * .4, -1), (x + .8, y - q - k * .2, h2), k, k * .9, 6)
        xs.append(x); ys.append([y - q * .9, y - q * .85 + .5]); x += q * 1.55
    for i in range(6):
        x = -13.5 + i * 5.4; h = HIGH + rnd.uniform(-3, 4); r.cyl("s", (x, 3, -1), (x, 3.2, h), 3.3, 3, 6)
    face = Face(xs, [0, HIGH], ys)
    foot(r, face, rnd, 5)
    return face


def boulders(r, rnd):
    """Big round rocks on top of each other."""
    for z, q, n in ((3.4, 5.4, 5), (10.4, 4.9, 6), (17, 4.5, 6), (22, 3.6, 7)):
        for i in range(n):
            x = -14.5 + 29 * (i + (.5 if z in (10.4, 22) else .1)) / n + rnd.uniform(-.8, .8); s = q * rnd.uniform(.85, 1.12)
            if abs(x) < 16.5:
                r.ball(rnd.choice("pps"), (x, 1.2 + z * .06 + rnd.uniform(-.7, .7), z), (s, s * .85, s * .82), (rnd.uniform(-20, 20), rnd.uniform(-20, 20), rnd.uniform(0, 90)), n=8, k=5)
                if z == 22:
                    r.ball("w", (x, 2.6, z + s * .5), (s * .86, s * .75, s * .42), n=8, k=4)
    r.box("s", (0, 3.4, 10), (31, 3, 21), bev=0)
    face = Face([-16, 16], [0, 12, 24], [[-3, -2.8, -.8]] * 2)
    foot(r, face, rnd, 8)
    return face


def roots(r, rnd):
    """Earth held together by the trunks and roots of old trees."""
    xs, zs = [-LONG / 2 + LONG * i / 8 for i in range(9)], [-1, 5, 11, 17, HIGH]
    ys = [[-1.2 + .5 * k + rnd.uniform(-.6, .6) for k in range(5)] for _ in xs]
    tops = [HIGH - 1 + rnd.uniform(-1.6, 1.6) for _ in xs]
    r._sweep("s", [[(x, ys[i][k], z * tops[i] / HIGH if z > 0 else z) for k, z in enumerate(zs)] + [(x, 5, tops[i]), (x, 5, -1)] for i, x in enumerate(xs)])
    face = Face(xs, zs, [[y - 1.2 for y in l] for l in ys])
    for i in range(5):
        x = -13 + i * 6.5 + rnd.uniform(-1.2, 1.2); q = rnd.uniform(1.3, 2); b = rnd.uniform(-1.6, 1.6)
        r.tube("p", [(x, -1.2, -.6), (x + b, -1.8, 8), (x - b * .6, -1.2, 16), (x + b * .4, -.4, HIGH + rnd.uniform(0, 3))], [q * 1.5, q, q * .85, q * .7], 8)
        for s in LR:  # roots over the ground, branches over the wall
            r.tube("p", [(x, -1.6, 4), (x + s * 2, -3.2, 1.6), (x + s * rnd.uniform(3, 4.4), -rnd.uniform(4.4, 6), -.2)], [q * .7, q * .5, q * .2], 6)
            r.tube("p", [(x + b * .2, -1, 15), (x + s * 2.6, -1.6, 18.6), (x + s * 5, -.6, 21 + rnd.uniform(-1, 1.6))], [q * .5, q * .38, q * .22], 6)
    cap(r, xs, [t + .4 for t in tops], face, rnd, 4)
    return face


def clouds(r, rnd):
    """A bank of cloud."""
    for z, q, n in ((2.4, 4.6, 6), (8, 4.8, 6), (14, 4.6, 6), (19.6, 4, 6), (23, 3, 5)):
        for i in range(n):
            x = -14 + 28 * (i + rnd.uniform(.1, .7)) / n; s = q * rnd.uniform(.8, 1.2)
            r.ball("w" if z > 18 else rnd.choice("pps"), (x, 1.4 + rnd.uniform(-1, .6), z), (s, s * .9, s * .84), n=10, k=6)
    r.box("s", (0, 3.6, 10), (30, 3, 20), bev=0)
    return Face([-16, 16], [0, 12, 24], [[-3, -3, -1.6]] * 2)


# What glows. It lies on the face of the wall.
def flow(r, face, rnd):
    """Lava, water or light that runs down the wall into a pool."""
    def stream(x, z, end, q):
        rings = []
        n = max(4, int((z - end) / 1.5))
        for i in range(n + 1):
            k = i / n; zz = lerp(z, end, k); x += rnd.uniform(-.75, .75); w = q * (.55 + .6 * k) * rnd.uniform(.8, 1.2); y = min(face(x - w, zz), face(x + w, zz), face(x, zz))
            rings.append([(x - w, y + .5, zz), (x - w * .5, y - .42, zz), (x + w * .5, y - .42, zz), (x + w, y + .5, zz)])
        r._sweep("g", rings)
        return x
    x0 = rnd.uniform(-6, 6)
    x = stream(x0, 23, -.2, 1.5)
    stream(x0 + rnd.choice(LR) * rnd.uniform(4, 6), rnd.uniform(14, 18), -.2, .8)
    y = face(x, 0) - 3
    r.ball("g", (x, y, 0), (4.4, 3.2, .42), n=14, k=4)
    for i in range(11):
        t = 2 * pi * i / 11 + rnd.uniform(-.15, .15); q = rnd.uniform(.6, 1.15)
        if sin(t) < .75:
            stone(r, "d", (x + cos(t) * 4.7, y + sin(t) * 3.5, .15), q, rnd)


def crystals(r, face, rnd):
    def bunch(c, d, q):
        stone(r, "d", c, q * .9, rnd)
        for i in range(5):
            a = V((rnd.uniform(-.75, .75), rnd.uniform(-.5, .3), rnd.uniform(-.3, .5))) + V(d); a.normalize()
            h = q * (3.6 if i == 0 else rnd.uniform(1.6, 2.8)); w = q * (.55 if i == 0 else .36); c = V(c)
            r.cyl("g" if i != 3 else "w", c, c + a * h * .72, w * .8, w, 6); r.cyl("g" if i != 3 else "w", c + a * h * .72, c + a * h, w, 0, 6)
    for x, z, q in ((rnd.uniform(-12, -5), rnd.uniform(12, 18), 1.7), (rnd.uniform(3, 11), rnd.uniform(7, 13), 2.1)):
        bunch((x, face(x, z) + .4, z), (rnd.uniform(-.3, .3), -1, .8), q)
    for x, q in ((rnd.uniform(-9, -3), 2.5), (rnd.uniform(6, 13), 1.8)):
        bunch((x, face(x, 0) - 1.4, .2), (rnd.uniform(-.3, .3), -.35, 1.2), q)


def moss(r, face, rnd):
    """Patches of moss, some of them glowing, with strands that hang down."""
    for i in range(6):
        x, z = -13 + 26 * (i + rnd.random()) / 6, rnd.uniform(5, 20)
        for k in range(4):
            a, b = x + rnd.uniform(-2.2, 2.2), z + rnd.uniform(-1.8, 1.8); q = rnd.uniform(.8, 1.7)
            r.ball("g" if (i + k) % 3 == 0 else "w", (a, face(a, b) + .05, b), (q, .55, q * .75), n=8, k=5)
        for k in range(3):
            a = x + rnd.uniform(-2, 2); l = rnd.uniform(2, 4.5); y = face(a, z) - .35; r.tube("w", [(a, y, z), (a + .2, y - .2, z - l * .5), (a, y, z - l)], [.22, .2, .08], 4); r.ball("g", (a, y, z - l), .32, n=7, k=5)
    for i in range(5):
        x = -12 + i * 6 + rnd.uniform(-1.6, 1.6); r.ball("g" if i % 2 else "w", (x, face(x, 0) - 1.8, .05), (rnd.uniform(1.4, 2.4), rnd.uniform(1, 1.6), .4), n=9, k=4)


def shrooms(r, face, rnd):
    """Mushrooms: shelves on the wall, and a few that stand at its foot."""
    for i in range(3):
        x, z = -10 + i * 9.4 + rnd.uniform(-2, 2), rnd.uniform(7, 13)
        for k in range(4):
            a, b = x + rnd.uniform(-1.5, 1.5), z + k * 1.9; q = rnd.uniform(1.1, 2) * (1 - k * .12)
            r.ball("g", (a, face(a, b) + .2, b), (q, q * .95, q * .42), half=1, n=10, k=6); r.cyl("w", (a, face(a, b) + .2, b - .3), (a, face(a, b) + .2, b), q * .5, q * .9, 9)
    for i in range(4):
        x = -12 + i * 7.6 + rnd.uniform(-2, 2); y = face(x, 0) - rnd.uniform(1.4, 2.6); h = rnd.uniform(2.4, 5.4); q = h * .42
        r.tube("w", [(x, y, -.2), (x + .2, y, h * .5), (x, y - .2, h)], [q * .34, q * .24, q * .22], 7); r.ball("g", (x, y - .2, h - .1), (q, q, q * .68), half=1, n=11, k=7)


def ore(r, face, rnd):
    """Nuggets and veins of something precious in the rock."""
    for i in range(4):
        x, z, d = -11 + i * 7.2 + rnd.uniform(-2, 2), rnd.uniform(4, 15), rnd.choice(LR)
        for k in range(7):
            q = rnd.uniform(.45, 1.15); a, b = x + d * k * .75 + rnd.uniform(-.5, .5), z + k * .85 + rnd.uniform(-.5, .5)
            r.ball("g" if k % 4 else "w", (a, face(a, b) + .1, b), (q, q * .9, q * .85), (k * 40, k * 25, 0), n=5, k=3)
    for i in range(6):
        x = rnd.uniform(-14, 14); q = rnd.uniform(.4, .9); r.ball("g", (x, face(x, 0) - rnd.uniform(1, 3), q * .4), q, (i * 50, i * 20, 0), n=5, k=3)


WALLS = {f.__name__: f for f in (cliff, layers, columns, boulders, roots, clouds)}
GLOWS = {f.__name__: f for f in (flow, crystals, moss, shrooms, ore)}


# The ground beside the road
def ground_patch(r, rnd):
    """Uneven ground in two tones."""
    for i in range(9):
        q = rnd.uniform(1.6, 4.2); r.ball("s" if i % 2 else "w", (rnd.uniform(-9, 9), rnd.uniform(-9, 9), 0), (q, q * rnd.uniform(.7, 1.4), .22), (0, 0, rnd.uniform(0, 180)), n=9, k=4)


def ground_stones(r, rnd):
    for i in range(10):
        stone(r, "d" if i % 3 else "s", (rnd.uniform(-8, 8), rnd.uniform(-9, 9), .05), rnd.uniform(.3, 1), rnd)


def ground_tufts(r, rnd):
    """Small plants. Some have a glowing bud."""
    for i in range(6):
        x, y = rnd.uniform(-8, 8), rnd.uniform(-8, 8)
        for k in range(5):
            t = k * 1.3 + i; h = rnd.uniform(1.2, 2.4); r.cyl("w", (x, y, -.1), (x + cos(t) * .9, y + sin(t) * .9, h), .22, 0, 4)
        if i % 2:
            r.tube("w", [(x, y, 0), (x + .2, y, 1.4), (x, y, 2.6)], [.12, .1, .08], 4); r.ball("g", (x, y, 2.8), .42, n=8, k=5)


def ground_pool(r, rnd):
    """A small pool of what glows, with stones round it."""
    r.ball("g", (0, 0, 0), (3, 2.4, .34), n=12, k=4); r.ball("g", (2.2, 1.2, 0), (1.7, 1.5, .3), n=10, k=4)
    for i in range(11):
        t = 2 * pi * i / 11; stone(r, "d", (.6 + cos(t) * 4, .4 + sin(t) * 3.1, .1), rnd.uniform(.4, .9), rnd)


GROUNDS = {f.__name__: f for f in (ground_patch, ground_stones, ground_tufts, ground_pool)}


def build(r, name):
    """name: wall-glow-number, wall-plain-number or ground_x-number."""
    kind, *rest = name.split("-")
    rnd = random.Random(name)
    if kind in GROUNDS:
        return GROUNDS[kind](r, rnd)
    face = WALLS[kind](r, rnd)
    if rest[0] != "plain":
        GLOWS[rest[0]](r, face, rnd)
