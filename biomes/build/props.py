"""Scenery. Each prop stands on z = 0 around the origin, 1 unit = 1 stud.
ROAD props lie on the road: the road is 80 wide and 300 long, centred on the origin."""
import random
from math import cos, pi, sin

from mathutils import Vector as V

UP, LR = V((0, 0, 1)), (-1, 1)
BARK, LEAF, LEAF2, STONE, ICE, LAVA = "#7a5230", "#3f8f45", "#6dbb52", "#8d949c", "*#8fe3ff", "*#ff6a1f"


def ring_points(n, r, off=0):
    for i in range(n):
        t = 2 * pi * (i + off) / n
        yield V((cos(t) * r, sin(t) * r, 0)), V((cos(t), sin(t), 0))


def cog(r, m, c, ax, R, th, n=10):
    c = V(c); ax, u, v = r.basis(ax)
    r.cyl(m, c - ax * th / 2, c + ax * th / 2, R, n=n * 2)
    for i in range(n):
        t = 2 * pi * i / n; d = u * cos(t) + v * sin(t); r.cyl(m, c + d * R * .9, c + d * R * 1.25, R * .17, R * .12, 4)
    r.cyl("d", c - ax * th * .55, c + ax * th * .55, R * .35, n=12)


def rocks(r, m, parts):
    for x, y, s, h in parts:
        r.cyl(m, (x, y, -.3), (x + s * .12, y, h), s, s * .55, 6)


# Forest
def pine(r, leaf=LEAF, snow=None):
    r.cyl(BARK, (0, 0, 0), (0, 0, 8), 1.3, 1, 7)
    for i, (z, R, h) in enumerate(((5, 7, 9), (10.5, 5.6, 8), (15.5, 4, 8))):
        r.cyl(leaf, (0, 0, z), (0, 0, z + h), R, 0, 8)
        if snow:
            r.cyl(snow, (0, 0, z + h * .45), (0, 0, z + h * 1.03), R * .62, 0, 8)


def round_tree(r):
    r.tube(BARK, [(0, 0, 0), (.4, 0, 5), (0, 0, 11)], [1.7, 1.2, 1], 7)
    for c, q, m in (((0, 0, 14), 5.6, LEAF2), ((3.6, 1, 11.6), 3.8, LEAF), ((-3.4, -1.4, 12), 4, LEAF)):
        r.ball(m, c, (q, q, q * .85), n=9, k=6)


def bush(r):
    for c, q, m in (((0, 0, 1.2), 2.6, LEAF), ((2.2, .6, .9), 1.9, LEAF2), ((-2, -.5, .9), 1.8, LEAF2)):
        r.ball(m, c, (q, q, q * .8), n=8, k=5)


def mushroom(r):
    for x, y, h, q in ((0, 0, 4.6, 2.8), (3, 1, 2.6, 1.6), (-2.2, 1.8, 2, 1.3)):
        r.cyl("#f2e6cf", (x, y, 0), (x, y, h), q * .3, q * .24, 8); r.ball("*#ff7a6b", (x, y, h), (q, q, q * .72), half=1, n=10)
        for p, d in ring_points(4, q * .62, .5):
            r.ball("w", V((x, y, h + q * .5)) + p, q * .15)


def log(r):
    r.cyl(BARK, (-5, 0, 1.6), (5, .6, 1.6), 1.6, n=9)
    for s in LR:
        r.cyl("#d9b382", (s * 4.95, .3 + s * .3, 1.6), (s * 5.1, .3 + s * .3, 1.6), 1.25, n=9)
    r.ball(LEAF2, (1, 0, 3.1), (1.8, 1.1, .5), n=8, k=5)


def giant_tree(r):
    r.tube(BARK, [(0, 0, 0), (0, 0, 10), (1, 0, 24), (0, 0, 38)], [9, 6.6, 5.4, 4.6], 10)
    for p, d in ring_points(6, 7):
        r.tube(BARK, [p + UP * 4, d * 11 + UP * 1.4, d * 15 - UP * .4], [2.4, 1.6, .5], 6)
    r.ball("d", (-6.2, -3, 7), (2, 3.6, 5)); r.ball("*#ffd76b", (-6.9, -3.2, 5), (1.6, 2.4, 2.6))
    for c, q, m in (((0, 0, 46), 17, LEAF), ((12, 5, 40), 11, LEAF2), ((-12, -4, 41), 11.5, LEAF2), ((2, -12, 39), 10, LEAF), ((-2, 12, 42), 11, LEAF2)):
        r.ball(m, c, (q, q, q * .72), n=12, k=7)


# Lake
def lily(r):
    for x, y, q in ((0, 0, 3.4), (5, 2.4, 2.4), (-3.4, 4, 2)):
        r.cyl("#4fae57", (x, y, .05), (x, y, .35), q, n=12)
    for p, d in ring_points(6, .8):
        r.gem("#ff9ecb", p + UP * .8, .45, 1.6, d + UP * 1.3, 4)
    r.ball("*#ffe27a", (0, 0, .9), .5)


def reeds(r):
    for i in range(9):
        t = i * 2.4; q = .5 + i * .3; x, y = cos(t) * q, sin(t) * q; h = 5 + i % 4 * 1.2
        r.cyl("#5d9c4a", (x, y, -.4), (x * 1.3, y * 1.3, h), .16, .1, 5)
        if i % 2:
            r.cyl("#7a4a2a", (x * 1.25, y * 1.25, h - 1.8), (x * 1.3, y * 1.3, h), .36, n=7)


def buoy(r):
    r.cyl("#d8483f", (0, 0, -.6), (0, 0, 1.6), 2.2, 1.9, 12); r.ring("w", (0, 0, .7), 2.15, .3, n=14, k=5); r.cyl("w", (0, 0, 1.6), (0, 0, 5), 1.1, .6, 8); r.cyl("#d8483f", (0, 0, 2.8), (0, 0, 3.9), .98, .8, 8); r.ball("*#ffe27a", (0, 0, 5.6), .9, n=8, k=6)


def boat(r):
    r.slab("#b5653a", [(-3, -5, .2), (3, -5, .2), (3, 3, .2), (0, 7.4, .2), (-3, 3, .2)], 1)
    for a, b in (((-3, -5), (3, -5)), ((3, -5), (3, 3)), ((3, 3), (0, 7.4)), ((0, 7.4), (-3, 3)), ((-3, 3), (-3, -5))):
        r.cyl("#e8dcc4", (*a, 1.3), (*b, 1.3), .75, n=6)
    r.cyl(BARK, (0, 1, .5), (0, 1, 13), .35, n=7); r.slab("#f4f1e8", [(0, .6, 3), (0, .6, 12.4), (0, -5, 3.4)], .25); r.slab("#d8483f", [(0, 1.5, 4), (0, 1.5, 11), (0, 5.4, 4.2)], .25)


def lake_rock(r):
    rocks(r, STONE, ((0, 0, 4, 4.6), (4.4, 1.4, 2.6, 2.4), (-3, 2.8, 2.2, 1.8))); r.ball(LEAF2, (.5, 0, 4.4), (2.2, 2.2, .6), n=8, k=4)


def lighthouse(r):
    rocks(r, STONE, ((0, 0, 12, 4), (8, 5, 5, 3), (-8, -4, 6, 3)))
    for i in range(5):
        a, b = 6 - i * .55, 5.45 - i * .55; r.cyl("w" if i % 2 else "#d8483f", (0, 0, 3.5 + i * 7), (0, 0, 10.5 + i * 7), a, b, 16)
    r.cyl("d", (0, 0, 38.5), (0, 0, 39.8), 5, n=16); r.cyl("*#ffe27a", (0, 0, 39.8), (0, 0, 44), 2.6, n=12); r.cyl("#d8483f", (0, 0, 44), (0, 0, 49), 4.4, 0, 14)
    for p, d in ring_points(6, 3.2):
        r.cyl("d", p + UP * 39.8, p + UP * 44, .2, n=5)
    r.box("#5b3a22", (-5.6, 0, 6.6), (1.2, 2.8, 5))


# Desert
def cactus(r):
    g = "#4c9a57"; r.tube(g, [(0, 0, 0), (0, 0, 6), (0, 0, 11), (0, 0, 12)], [1.5, 1.6, 1.4, .5], 9)
    for s, z, h in ((-1, 4, 5), (1, 5.6, 4)):
        r.tube(g, [(0, 0, z), (s * 3.4, 0, z + .3), (s * 3.8, 0, z + 1.6), (s * 3.8, 0, z + h)], [.9, .95, .95, .6], 8)
    r.ball("#ff7fae", (0, 0, 12.2), .8)


def palm(r):
    r.tube("#a9794a", [(0, 0, 0), (1.4, 0, 6), (3.8, 0, 12), (5.4, 0, 16)], [1.2, .95, .8, .7], 7); t = V((5.4, 0, 16))
    for p, d in ring_points(7, 1):
        s = V((-d.y, d.x, 0)); a = t + d * 3.6 + UP * 1.4; b = t + d * 8 - UP * 2.4
        r.slab("#57a84e", [t, a + s * 1.3, b, a - s * 1.3], .25)
    for p, d in ring_points(3, .9):
        r.ball("#6b4426", t + p - UP * .7, .7)


def buried_cog(r):
    cog(r, "#b5713c", (0, 0, 2.6), (.25, 1, .2), 6, 1.6); r.ball("#efd39a", (0, 0, -1.6), (9, 5, 3), n=12, k=6)


def buried_robot(r):
    m = "#9aa7ad"; r.box(m, (0, 0, 3.2), (9, 7, 7), (12, 14, 10)); r.box("d", (-.6, -3.7, 4), (6.4, .6, 2.6), (12, 14, 10))
    r.ball("*#ffb347", (-2.4, -4, 4.4), .9); r.ball("d", (1.2, -4, 3.5), .8); r.cyl("#b5713c", (1.5, 0, 6.5), (2.8, -.4, 10), .3, n=6); r.ball("*#ff5a4d", (2.9, -.4, 10.3), .7)
    r.tube(m, [(8, 1, -.5), (9, 1, 4), (11.6, .6, 6)], [1, .9, .8], 7); r.ring(m, (12.6, .5, 7), 1.5, .5, (0, 1, 0), n=10, k=5, arc=250); r.ball("#efd39a", (0, 0, -2), (10, 8, 3.4), n=12, k=6)


def desert_rock(r):
    for x, y, s, h in ((0, 0, 5, 9), (5.6, 1.5, 3.4, 5), (-4, 3, 3, 3.6)):
        r.cyl("#c9824a", (x, y, -.3), (x, y, h * .5), s, s * .8, 7); r.cyl("#dd9c5f", (x, y, h * .5), (x + .4, y, h), s * .9, s * .6, 7)


def stone_arch(r):
    for s in LR:
        r.tube("#c9824a", [(s * 52, 0, -1), (s * 51, 0, 22), (s * 46, 0, 42)], [8, 6, 5.4], 8); r.cyl("#dd9c5f", (s * 54, 5, -1), (s * 54, 5, 8), 6, 4, 7)
    r.tube("#dd9c5f", [(-48, 0, 39), (-32, 0, 51), (-12, 0, 56), (12, 0, 56), (32, 0, 51), (48, 0, 39)], [5.2, 4.4, 4, 4, 4.4, 5.2], 8)


# Snow
def snow_pine(r):
    pine(r, "#3f7f6d", "w")


def ice_crystal(r):
    for a, h, q in (((0, 0, 1), 11, 1.9), ((.45, .1, 1), 8, 1.4), ((-.5, .2, 1), 7.4, 1.3), ((.1, -.5, 1), 6, 1.1), ((-.1, .6, 1), 5.4, 1)):
        d = V(a).normalized(); r.cyl(ICE, (0, 0, -.2), d * h * .72, q * .8, q, 6); r.cyl(ICE, d * h * .72, d * h, q, 0, 6)
    r.ball("w", (0, 0, -.4), (3.6, 3.6, 1.4), n=10, k=5)


def snow_bot(r):
    for z, q in ((2, 2.8), (5.6, 2.1), (8.6, 1.6)):
        r.ball("w", (0, 0, z), q, n=12, k=8)
    r.box("d", (0, -1.4, 8.9), (2.2, .6, .9)); r.box("*#4fd8ff", (0, -1.75, 8.9), (1.6, .15, .45), bev=0); r.cyl("#e0702f", (0, -1.5, 8.1), (0, -3.2, 7.9), .3, 0, 7)
    r.cyl("#7d8a91", (0, 0, 9.9), (0, 0, 11.4), 1.3, 1.1, 10); r.cyl("#7d8a91", (0, 0, 11.4), (0, 0, 12.6), .15, n=5); r.ball("*#ff5a4d", (0, 0, 12.8), .4)
    for s in LR:
        r.tube("#7d8a91", [(s * 1.8, 0, 6), (s * 3.8, -.4, 6.6), (s * 4.8, -.6, 8)], .25, 6); r.ring("#7d8a91", (s * 5, -.6, 8.5), .6, .2, (0, 1, 0), n=8, k=4, arc=270)


def igloo(r):
    r.ball("w", (0, 0, 0), (7, 7, 6), half=1, n=16); r.cyl("#dbeaf4", (0, -5, 0), (0, -9.4, 0), 3, n=14); r.cyl("d", (0, -9.2, 0), (0, -9.6, 0), 2.2, n=14)
    for z, q in ((1.8, 6.7), (3.6, 5.6)):
        r.ring("#c6dcea", (0, 0, z), q, .14, n=18, k=4)
    r.box("#f3f8fc", (0, -5, -3.2), (12, 12, 6), bev=0)


def snow_drift(r):
    r.ball("w", (0, 0, -.6), (7, 4.4, 3), n=12, k=6); r.ball("w", (5, 1.6, -.6), (4.4, 3.4, 2.2), n=10, k=6)


def ice_gate(r):
    for s in LR:
        for x, y, h, q, l in ((50, 0, 54, 5, -.07), (54, 4, 30, 4.4, .1), (54, -5, 18, 3.8, .16), (46, -6, 12, 3, -.2)):
            a = V((s * x, y, -1)); d = V((s * l, 0, 1)).normalized(); r.cyl("#a9dcf2", a, a + d * h * .75, q * .85, q, 6); r.cyl(ICE, a + d * h * .75, a + d * h, q, 0, 6)
        r.ball("w", (s * 51, 0, -1), (12, 11, 4), n=12, k=6)
    r.tube("#a9dcf2", [(-47, 0, 40), (-24, 0, 52), (0, 0, 56), (24, 0, 52), (47, 0, 40)], [3.4, 2.6, 2.4, 2.6, 3.4], 6)
    for i in range(9):
        x = -32 + i * 8; z = 55 - (x / 32) ** 2 * 8; r.cyl(ICE, (x, 0, z), (x, 0, z - 4 - i % 3 * 2), 1, 0, 6)


# Volcano
def burnt_tree(r):
    m = "#1f1a1d"; r.tube(m, [(0, 0, 0), (.6, 0, 6), (0, 0, 12), (1, 0, 16)], [1.5, 1.1, .7, .1], 7)
    for a, b, c in (((.4, 0, 6), (4, 1, 9.4), (5, 1.4, 13)), ((.2, 0, 9), (-3.4, -.6, 12), (-4, -.8, 15.4)), ((.1, 0, 10.6), (1.4, 2.6, 13), (1.8, 3.4, 15.4))):
        r.tube(m, [a, b, c], [.6, .4, 0], 6)
    r.ring(LAVA, (.1, 0, 1), 1.5, .2, n=10, k=4)


def dark_crystal(r):
    for a, h, q in (((0, 0, 1), 12, 2), ((.5, .1, 1), 8.6, 1.5), ((-.5, -.2, 1), 8, 1.4), ((0, .6, 1), 6, 1.1)):
        d = V(a).normalized(); r.cyl("#33203f", (0, 0, -.2), d * h * .7, q * .8, q, 6); r.cyl("*#c04dff", d * h * .7, d * h, q, 0, 6)


def lava_pool(r):
    r.cyl(LAVA, (0, 0, -.2), (0, 0, .35), 7, n=14); r.ball("*#ffc13d", (2, 1, .2), (1.6, 1.6, .8), n=8, k=5); r.ball("*#ffc13d", (-3, -2, .2), (1, 1, .6), n=8, k=5)
    for i, (p, d) in enumerate(ring_points(11, 7.6)):
        s = 1.5 + i % 3 * .5; r.cyl("#453b40", p - UP * .3, p + UP * (1 + i % 3 * .6), s, s * .6, 6)


def spikes(r):
    for x, y, h, q, l in ((0, 0, 15, 3.2, .08), (4.6, 1, 9, 2.4, .2), (-4, 1.6, 10, 2.6, -.16), (1, -3.6, 6, 2, 0)):
        r.cyl("#453b40", (x, y, -.3), (x + l * h, y, h), q, 0, 6)
    r.ring(LAVA, (0, 0, .25), 5.6, .35, n=14, k=4)


def lava_rock(r):
    rocks(r, "#453b40", ((0, 0, 4.6, 4.6), (4.6, 2, 2.8, 2.6), (-3.6, 2.6, 2.6, 2)))
    r.tube(LAVA, [(.4, -.2, 4.7), (.6, -2.8, 4), (.4, -4.4, 1.6), (.3, -4.9, 0)], [.8, .6, .6, .9], 6)


def big_volcano(r):
    prof = [(78, -1), (60, 14), (44, 34), (31, 56), (22, 76), (19, 84)]
    for (a, z), (b, y) in zip(prof, prof[1:]):
        r.cyl("#3a3136" if z < 50 else "#4b4046", (0, 0, z), (0, 0, y), a, b, 14)
    r.cyl(LAVA, (0, 0, 84), (0, 0, 84.6), 17, n=14)
    for p, d in ring_points(9, 19):
        r.cyl("#3a3136", p + UP * 82, p + UP * (87 + abs(d.x) * 4), 5, 2.6, 6)
    for t, w in ((-pi / 2, 5), (-pi / 2 + .62, 3.4), (-pi / 2 - .7, 3), (pi * .2, 3), (pi * .75, 3)):
        d = V((cos(t), sin(t), 0)); r.tube(LAVA, [d * (a * .97) + UP * (z + .8) for a, z in reversed(prof)], [w * .7, w * .8, w, w * 1.1, w * 1.3, w * 1.6], 6)
    for c, q in (((0, 0, 98), 9), ((8, 3, 108), 11), ((-5, -2, 118), 13)):
        r.ball("#6b6267", c, (q, q, q * .8), n=10, k=6)


# Flat details on the road. They never stick up more than a quarter of a stud.
def edges(r, m, seed, step, size):
    rnd = random.Random(seed)
    for s in LR:
        y = -148
        while y < 148:
            q = size * rnd.uniform(.7, 1.3); r.ball(m, (s * (40 + rnd.uniform(-.6, 1.4)), y, -.1), (q, q * 1.2, .35), n=7, k=4); y += step * rnd.uniform(.7, 1.3)


def patches(r, m, seed, n, lo, hi):
    rnd = random.Random(seed)
    for _ in range(n):
        q = rnd.uniform(lo, hi); r.cyl(m, (rnd.uniform(-34, 34), rnd.uniform(-140, 140), 0), (0, 0, 0), q, n=8) if False else r.ball(m, (rnd.uniform(-33, 33), rnd.uniform(-140, 140), 0), (q, q * rnd.uniform(.6, 1.5), .12), n=9, k=4)


def forest_road(r):
    edges(r, LEAF2, 1, 5, 3); patches(r, "#a67b4a", 2, 26, 2, 5); patches(r, "#cfc4b0", 3, 24, .5, 1)


def lake_road(r):
    for i in range(38):
        r.box("#9c6f3f", (0, -148 + i * 8, .04), (80, .45, .1), bev=0)
    for s in LR:
        for i in range(16):
            y = -145 + i * 19.4; r.cyl(BARK, (s * 40.6, y, -1), (s * 40.6, y, 4.4), .9, n=7); r.ball("w", (s * 40.6, y, 4.5), (1, 1, .5), n=7, k=4)
        for i in range(15):
            y = -145 + i * 19.4; r.tube("#e0cfa4", [(s * 40.6, y, 3.8), (s * 40.6, y + 9.7, 2.6), (s * 40.6, y + 19.4, 3.8)], .22, 5)


def desert_road(r):
    edges(r, "#efd39a", 4, 7, 4); rnd = random.Random(5)
    for _ in range(34):
        x, y, w = rnd.uniform(-30, 30), rnd.uniform(-140, 140), rnd.uniform(4, 9); r.tube("#cba05a", [(x - w, y, .02), (x - w / 3, y + 1, .06), (x + w / 3, y - .6, .06), (x + w, y + .4, .02)], [.05, .3, .3, .05], 5)


def snow_road(r):
    edges(r, "w", 6, 5.5, 4); patches(r, "#dcecf7", 7, 26, 2, 5.5); patches(r, "#94c8e6", 8, 10, 2, 4)


def volcano_road(r):
    edges(r, "#2d272b", 9, 6, 3.4); rnd = random.Random(10)
    for _ in range(24):
        x, y, a = rnd.uniform(-28, 28), rnd.uniform(-135, 135), rnd.uniform(0, 2 * pi); pts = [V((x, y, .02))]
        for _ in range(4):
            a += rnd.uniform(-.8, .8); pts.append(pts[-1] + V((cos(a), sin(a), 0)) * rnd.uniform(2, 4))
        r.tube(LAVA, pts, [.05, .32, .4, .28, .05], 5)
