"""Scenery of worlds 7 and 8: Broken Dimensions and The Beginning of Everything. Same rules as props.py.
The front of a prop looks to -y."""
import random
from math import cos, pi, sin

from mathutils import Vector as V

from props_space import *  # noqa: F403
from props import LR, UP, cog, edges, patches, ring_points, rocks
from props_fantasy import shards

SILVER, SILVER2, MIRROR = "#c9d5e4", "#8fa0b8", "*#8fdcff"
CITY, CITY2, SUNLIT = "#6a5fa8", "#51478a", "*#ffb24d"
CLOUD, CLOUD2, SPARK, BOLT = "#66748a", "#475366", "*#7fd4ff", "*#fff27a"
SHADE, SHADE2, VIOLET = "#2b2138", "#1a1324", "*#a03bff"
IRON, RUST, EMBER, BONE = "#7b8188", "#a8643a", "*#ff8a2b", "#d8d2c4"
MARBLE, MARBLE2, GILD, HOLY = "#fbf7ec", "#ded5bf", "#e8b93c", "*#ffe48a"
CRUST, CRUST2, FIRE, FLAME = "#7a230c", "#4f1608", "*#ffd23d", "*#ff6a14"
VOID, VOID2, HORIZON, PULL = "#2a2340", "#171226", "*#ff9a3d", "*#9a5bff"
PURE, PURE2, FIRST = "#f2f6ff", "#b9c8e6", "*#5ff2ff"


def flame(r, c, q, h, outer=FLAME, inner=FIRE):
    c = V(c)
    for k, (x, y, s) in enumerate(((0, 0, 1), (.55, .2, .62), (-.5, .3, .7))):
        a = c + V((x * q, y * q, 0)); m = inner if k == 0 else outer
        r.ball(m, a + UP * q * s * .5, (q * s * .62, q * s * .62, q * s * .6), n=8, k=5); r.cyl(m, a + UP * q * s * .6, a + V((x * q * .3, 0, h * s)), q * s * .56, 0, 7)


def zigzag(r, m, pts, q):
    r.tube(m, pts, [q * (1 - .75 * i / (len(pts) - 1)) for i in range(len(pts))], 5)


def bot_head(r, c, q, m, m2, eye, tilt=(0, 0, 0)):
    """A square robot head, front to -y, q wide."""
    x, y, z = c
    r.box(m, (x, y, z), (q, q * .85, q * .8), tilt, bev=q * .06); r.box(m2, (x, y - q * .1, z - q * .46), (q * .8, q * .7, q * .2), tilt, bev=0)
    for s in LR:
        r.box(eye, (x + s * q * .23, y - q * .43, z + q * .08), (q * .24, q * .06, q * .16), tilt, bev=0); r.cyl(m2, (x + s * q * .5, y, z), (x + s * q * .62, y, z), q * .17, n=10)


# Mirror World
def mirror_shard(r):
    for x, y, h, w, t in ((0, 0, 11, 3.2, 8), (3, .8, 7, 2.2, -14), (-2.8, .6, 8, 2.4, 22)):
        r.slab(MIRROR, [(x - w / 2, y, 0), (x + w / 2, y, 0), (x + w * .62, y + .3, h * .62), (x + t * .05, y + .5, h), (x - w * .5, y + .2, h * .7)], .5)
        r.slab(SILVER2, [(x - w / 2 - .3, y + .5, -.2), (x + w / 2 + .3, y + .5, -.2), (x + w * .7, y + .8, h * .62), (x + t * .05, y + 1, h + .5), (x - w * .6, y + .7, h * .7)], .4)


def standing_mirror(r):
    r.ring("#d8a441", (0, 0, 6.4), 4, .55, (0, 1, 0), n=26, k=6); r.cyl(MIRROR, (0, -.15, 6.4), (0, .15, 6.4), 3.8, n=26); r.cyl("#d8a441", (0, 0, 0), (0, 0, 2.2), .6, .4, 8); r.cyl("#d8a441", (0, 0, 0), (0, 0, .6), 2.4, 1.8, 14); r.gem(MIRROR, (0, 0, 11.4), .7, 2)


def mirror_ball(r):
    r.cyl(SILVER2, (0, 0, 0), (0, 0, 1.4), 2.2, 1.6, 12); r.ball(SILVER, (0, 0, 4.6), 3.3, n=12, k=8)
    for z, q in ((2.9, 2.9), (4.6, 3.35), (6.3, 2.9)):
        r.ring(MIRROR, (0, 0, z), q, .16, n=24, k=4)


def twin_bot(r):
    """The same robot twice, once on its head."""
    r.box(SILVER2, (0, 0, .4), (4.6, 4, .8), bev=.1); r.box("#5fa8ff", (0, 0, 3), (2.6, 2, 3), bev=.25); bot_head(r, (0, 0, 5.6), 2.2, "#5fa8ff", SILVER2, MIRROR)
    r.box(MIRROR, (0, 0, 7.2), (5.4, 4, .22), bev=0)
    r.box("#ff9ad0", (0, 0, 11.4), (2.6, 2, 3), bev=.25); bot_head(r, (0, 0, 8.8), 2.2, "#ff9ad0", SILVER2, MIRROR); r.box(SILVER2, (0, 0, 13.6), (4.6, 4, .8), bev=.1)
    for s in LR:
        r.cyl(SILVER2, (s * 2.4, 1.6, .6), (s * 2.4, 1.6, 13.4), .18, n=6)


def silver_tree(r):
    r.tube(SILVER2, [(0, 0, 0), (.4, 0, 4), (0, 0, 8)], [1, .7, .4], 7)
    for p, d in ring_points(5, 1):
        e = d * 3.6 + UP * 9.4; r.tube(SILVER2, [(0, 0, 5.4), d * 2 + UP * 7, e], [.4, .3, .15], 5); r.gem(MIRROR, e + UP * .8, .9, 3, d + UP, 4)
    r.gem(MIRROR, (0, 0, 10.4), 1.3, 4.4, n=4)


def mirror_rock(r):
    rocks(r, SILVER2, ((0, 0, 4, 3.4), (3.4, 1.4, 2.6, 2.2), (-3, 1.6, 2.2, 1.8))); r.gem(MIRROR, (.6, -1.4, 3.4), .9, 3.4, (.2, -.5, 1))


def great_mirror(r):
    """A mirror as tall as a tower, cracked from side to side."""
    c = V((0, 0, 52)); ax = V((0, 1, 0)); r.cyl(SILVER2, (0, 2, -1), (0, 2, 5), 26, 20, 22); r.cyl(MIRROR, c, c + ax * 2, 36, n=40); r.cyl(SILVER, c + ax * 2, c + ax * 5, 40, n=40); r.ring("#d8a441", c, 38, 3.2, ax, n=44, k=7)
    for p in ([(-34, 60), (-18, 54), (-10, 60), (2, 50), (14, 56), (24, 44), (35, 46)], [(2, 50), (-2, 38), (6, 28), (2, 17)], [(-10, 60), (-6, 72), (-12, 86)], [(14, 56), (18, 70), (28, 76)]):
        r.tube("#3f5878", [(x, -.4, z) for x, z in p], .7, 5)
    for i in range(8):
        t = i * pi / 4; r.gem("#d8a441", c + V((cos(t), 0, sin(t))) * 42, 3, 12, (cos(t), 0, sin(t)), 6)
    for x, y, z, q in ((-30, -10, 14, 5), (28, -12, 18, 6), (-42, -4, 34, 4), (44, -6, 60, 5), (-46, -2, 78, 4)):
        r.slab(MIRROR, [(x - q, y, z - q), (x + q * .8, y + 1, z - q * .4), (x + q * .3, y + 2, z + q * 1.5)], .8)


# Upside-Down City
def tower(r, c, w, h, seed, m=CITY, down=1):
    """A block of flats. down=-1 hangs from c, down=1 stands on it."""
    rnd, (x, y, z) = random.Random(seed), c; mid = z + down * h / 2
    r.box(m, (x, y, mid), (w, w, h), bev=0); r.box(CITY2, (x, y, z + down * h * .98), (w * 1.12, w * 1.12, h * .04 + .4), bev=0); r.cyl(CITY2, (x, y, z + down * h), (x, y, z + down * (h + w * .5)), w * .06, n=5)
    n = max(3, int(h / (w * .45)))
    for i in range(n):
        for k in (-.28, 0, .28):
            for s in LR:
                if rnd.random() < .62:
                    zz = z + down * h * (i + .6) / (n + .4); q = (w * .17, w * .02 + .1, h / n * .5)
                    r.box(SUNLIT, (x + k * w, y + s * w * .505, zz), q, bev=0)
                    r.box(SUNLIT, (x + s * w * .505, y + k * w, zz), (q[1], q[0], q[2]), bev=0)


def flipped_house(r):
    """A little house standing on its roof."""
    r.slab("#e0605a", [(-3.6, 0, 4.4), (3.6, 0, 4.4), (0, 0, .2)], 6.4); r.box("#ffd9a0", (0, 0, 7.2), (6, 5.4, 5.6), bev=.1); r.box(CITY2, (0, -2.8, 8.4), (1.6, .2, 3.2), bev=0)
    for s in LR:
        r.box(SUNLIT, (s * 2, -2.8, 7.4), (1.1, .2, 1.4), bev=0)
    r.box("#7fbf5f", (0, 0, 10.4), (8, 7.2, .8), bev=0)


def flipped_lamp(r):
    r.ball(SUNLIT, (0, 0, 1.2), 1.2, n=10, k=7); r.cyl(CITY2, (0, 0, 2), (0, 0, 2.6), 1.3, .4, 10); r.cyl(CITY2, (0, 0, 2.4), (0, 0, 10.6), .28, n=7); r.cyl(CITY2, (0, 0, 10.6), (0, 0, 11.4), 1.4, n=10); r.ball(CITY, (0, 0, 12), (2.4, 2.2, 1), n=9, k=5)


def flipped_tree(r):
    for c, q in (((0, 0, 2.4), 2.8), ((2, .6, 3.8), 2), ((-2, -.4, 3.8), 2.1)):
        r.ball("#8fd06a", c, (q, q, q * .85), n=9, k=6)
    r.tube("#8a6248", [(0, 0, 4), (.3, 0, 8), (0, 0, 11)], [.6, .8, 1.2], 7); r.ball("#7a5230", (0, 0, 11.4), (3, 2.8, 1.3), n=9, k=5)


def small_tower(r):
    tower(r, (0, 0, 0), 5, 13, 3)


def lost_car(r):
    """A car parked on nothing."""
    r.box("#e0605a", (0, 0, 6), (3.4, 7, 1.4), (0, 24, 0), bev=.25); r.box("#bfe6ff", (.35, .2, 7), (2.8, 3.6, 1.2), (0, 24, 0), bev=.2)
    for s in LR:
        for y in (-2.3, 2.3):
            r.cyl("#2b2f38", (s * 1.6, y, 5.3 - s * .7), (s * 2, y, 5.2 - s * .8), .85, n=10)
        r.box(SUNLIT, (s * 1, -3.55, 6 - s * .45), (.7, .15, .5), bev=0)
    r.cyl(SUNLIT, (0, 0, .1), (0, 0, .4), 2, n=14); r.ring(CITY2, (0, 0, .2), 2.3, .35, n=14, k=5)


def city_rubble(r):
    for x, y, z, w, t in ((0, 0, 1.2, 3, 20), (3, 1, .9, 2.2, 50), (-2.6, 1.2, .8, 2, 8), (.8, -2.4, .5, 1.4, 30)):
        r.box((CITY, CITY2)[int(w) % 2], (x, y, z), (w, w * .8, w * .7), (8, -10, t), bev=.1)


def sky_city(r):
    """A whole city that hangs from the sky, high over the road. Its lowest tip is 46 studs up."""
    r.box("#7fbf5f", (0, 0, 133), (176, 112, 4), bev=0); r.box("#7a5a48", (0, 0, 138), (166, 102, 8), bev=0); r.box("#5f4538", (0, 0, 144), (120, 70, 8), bev=0); r.box("#59616f", (0, 0, 130.8), (14, 112, .6), bev=0)
    for i, (x, y, w, h) in enumerate(((-22, -30, 16, 62), (24, -34, 14, 46), (-26, 4, 14, 44), (22, 2, 18, 74), (-20, 36, 18, 56), (26, 36, 14, 60), (-54, -26, 18, 40), (56, -20, 18, 52), (-56, 18, 16, 58), (54, 24, 16, 38), (-76, -6, 12, 34), (76, 4, 12, 30))):
        tower(r, (x, y, 131), w, h, 40 + i, (CITY, "#8a6fc0", "#5f78b8")[i % 3], -1)


# World Tree
TRUNK, TRUNK2, LEAFY, LEAFY2, SAP = "#6b4a33", "#523826", "#3f8f5a", "#6cc07a", "*#ffd67a"


def big_root(r):
    r.tube(TRUNK, [(-6, 1, -.6), (-3.4, 0, 3), (0, -.6, 4.2), (3.4, 0, 2.4), (6, .8, -.6)], [1.2, 1.5, 1.4, 1.1, .7], 8); r.tube(TRUNK2, [(-1, -.4, 3.6), (1, -2.6, 1.6), (2, -4, -.4)], [.9, .7, .3], 7)
    for x, z in ((-2.4, 4.6), (.8, 5.4)):
        r.ball(LEAFY2, (x, -.3, z - .3), (1.5, 1.1, .5), n=8, k=4)


def giant_leaf(r):
    """A leaf of the tree, fallen on its side."""
    for s, t in ((1, 0), (-1, 2.4)):
        r.slab(LEAFY if s > 0 else LEAFY2, [(t - 1.2 * s, 0, .2), (t + 1.6 * s, .4, 3.6), (t + .8 * s, .8, 8), (t - 1.4 * s, .6, 5), (t - 2 * s, .2, 2)], .3); r.tube(LEAFY2 if s > 0 else LEAFY, [(t - s, -.2, 0), (t - .2 * s, .1, 4), (t + .6 * s, .5, 7.8)], [.24, .18, .06], 5)


def sap_fruit(r):
    """Fruit full of light on a bent stem."""
    r.tube(TRUNK2, [(0, 0, 0), (-.6, 0, 4), (.6, 0, 7.6), (2.6, 0, 7.8)], [.6, .45, .35, .2], 7); r.ball(SAP, (2.6, 0, 6), (1.3, 1.3, 1.6), n=11, k=7); r.cyl(LEAFY, (2.6, 0, 7.2), (2.6, 0, 7.9), 1.1, .3, 7)
    r.ball(LEAFY2, (0, 0, 0), (1.8, 1.6, .7), n=8, k=4); r.slab(LEAFY, [(.4, 0, 7.4), (-1.6, .8, 8.6), (-3.2, 0, 7.8), (-1.4, -.8, 7.6)], .2)


def acorn_hut(r):
    r.ball("#b5834f", (0, 0, 3), (3, 3, 3.4), n=12, k=8); r.ball(TRUNK2, (0, 0, 4.6), (3.5, 3.5, 2.5), half=1, n=12, k=8); r.cyl(TRUNK2, (0, 0, 6.8), (.4, 0, 8.4), .4, .3, 6); r.box(TRUNK2, (0, -2.8, 1.8), (1.8, .6, 3), bev=.2); r.ball(SAP, (1.7, -2.4, 3.2), (.5, .4, .5), n=8, k=5)


def big_fern(r):
    for p, d in ring_points(7, .4):
        r.tube(LEAFY, [p, d * 2.2 + UP * 3.6, d * 4 + UP * 4, d * 5 + UP * 2.8], [.2, .5, .4, .05], 5)


def moss_stone(r):
    rocks(r, "#7d8579", ((0, 0, 4, 3.8), (3.4, 1.4, 2.6, 2.4), (-3, 1.4, 2.2, 1.8))); r.ball(LEAFY2, (.4, 0, 3.8), (2.2, 2, .7), n=8, k=4); r.ball(LEAFY, (3.7, 1.4, 2.4), (1.5, 1.4, .5), n=8, k=4)


def world_tree(r):
    """The tree that holds the worlds together. Its fruit glows."""
    r.tube(TRUNK, [(0, 0, -2), (2, 0, 24), (-3, 0, 56), (0, 0, 88)], [20, 13, 11, 9], 14)
    for i, (p, d) in enumerate(ring_points(8, 1, .3)):
        r.tube(TRUNK if i % 2 else TRUNK2, [d * 10 + UP * 18, d * 24 + UP * 8, d * 38 - UP * 1], [6.4, 4.6, 1.4], 8)
    crowns = ((0, 0, 112, 36), (30, 6, 98, 24), (-32, -4, 100, 25), (6, -28, 96, 23), (-4, 28, 98, 24), (20, -20, 120, 20), (-20, 14, 124, 21))
    for i, (x, y, z, q) in enumerate(crowns):
        r.ball((LEAFY, LEAFY2, "#4fa56a")[i % 3], (x, y, z), (q, q, q * .66), n=14, k=8)
        if i:
            r.tube(TRUNK, [(0, 0, 70), (x * .5, y * .5, 82), (x * .9, y * .9, z - 4)], [6, 4, 2.4], 7)
    for x, y, z, l in ((-34, -20, 84, 14), (-18, -34, 82, 22), (4, -46, 84, 16), (22, -34, 82, 26), (38, -14, 84, 14), (44, 6, 86, 20), (-46, 2, 86, 18), (-10, -40, 86, 9), (14, -42, 84, 10)):
        r.tube(LEAFY, [(x, y, z), (x + 1, y, z - l)], .4, 4); r.ball(SAP, (x + 1, y, z - l - 2.6), (2.6, 2.6, 3.4), n=10, k=7)
    r.ball(SAP, (0, -12.4, 24), (5, 3, 7.4), n=12, k=8)  # a hollow full of light
    for s in LR:
        r.tube(TRUNK2, [(s * 1, -13, 15), (s * 6.4, -13, 23), (s * 1, -13, 33)], [1.4, 2, 1.2], 7)


# Storm Realm
def storm_cloud(r):
    for x, y, z, q in ((0, 0, 9, 3), (3, .6, 8.4, 2.2), (-3, .4, 8.6, 2.4), (.6, -1.4, 8.2, 2.2)):
        r.ball(CLOUD, (x, y, z), (q, q, q * .75), n=10, k=6)
    zigzag(r, BOLT, [(.4, -.6, 7), (-.9, -.6, 4.8), (.7, -.6, 4), (-.4, -.6, .2)], .55); r.ball(CLOUD2, (0, 0, .1), (2.4, 2.2, .6), n=9, k=4)


def lightning_rod(r):
    r.cyl(CLOUD2, (0, 0, 0), (0, 0, 1), 2, 1.5, 8); r.cyl("#8d98a8", (0, 0, 1), (0, 0, 12), .4, .25, 8); r.ball(SPARK, (0, 0, 12.6), 1.1, n=10, k=7)
    for z, q in ((4, 1.5), (6.4, 1.25), (8.8, 1)):
        r.ring("#c9793f", (0, 0, z), q, .28, n=14, k=5)
    zigzag(r, BOLT, [(0, 0, 13), (1.4, 0, 14.4), (.8, 0, 15), (2.2, 0, 17)], .35)


def bent_tree(r):
    r.tube("#4d4238", [(0, 0, 0), (.6, 0, 4), (2.4, 0, 7.4), (5, 0, 9)], [1.1, .85, .55, .2], 7)
    for a, b, c in (((1, 0, 5), (3, 1.4, 6), (5.4, 2, 6.2)), ((2, 0, 7), (3.4, -1.4, 9), (6, -2, 10.4))):
        r.tube("#4d4238", [a, b, c], [.45, .3, .08], 5)


def wind_turbine(r):
    r.cyl("#c5ced9", (0, 0, 0), (0, 0, 11), .7, .4, 9); r.ball("#c5ced9", (0, -.5, 11.2), .8, n=9, k=6)
    for k in range(3):
        t = k * 2 * pi / 3 + .4; d = V((cos(t), 0, sin(t))); r.slab("#eef2f7", [V((0, -1, 11.2)) + d * .5 + V((-sin(t), 0, cos(t))) * .45, V((0, -1, 11.2)) + d * 5, V((0, -1, 11.2)) + d * .5 - V((-sin(t), 0, cos(t))) * .45], .2)


def storm_crystal(r):
    shards(r, SPARK, ((0, 0, 0, 0, 8, 1.5), (1.8, .4, .5, .1, 5.4, 1), (-1.7, .2, -.5, .1, 6, 1.1)), CLOUD2)


def storm_rock(r):
    rocks(r, CLOUD2, ((0, 0, 4.6, 4.4), (3.8, 1.6, 3, 2.8), (-3.4, 1.4, 2.6, 2))); zigzag(r, SPARK, [(.4, -3.1, 3.8), (-.4, -3.8, 2.6), (.5, -4, 1.9), (0, -4.6, .3)], .22)


def tornado(r):
    """A tornado taller than any tower."""
    rnd = random.Random(12); r.ball(CLOUD2, (0, 0, -4), (34, 34, 9), n=18, k=7)
    for i in range(15):
        k = i / 14; z = 3 + k * 112; q = 6 + 30 * k ** 1.5; x, y = sin(k * 7) * 7 * k, cos(k * 5) * 5 * k
        r.ring((CLOUD, CLOUD2, "#8894a8")[i % 3], (x, y, z), q, 4.6 + k * 2.4, (.12 * sin(i), .12 * cos(i), 1), n=22, k=6)
        if i % 3 == 1:
            r.ring(SPARK, (x, y, z + 3), q + 3.6, .7, (.12 * sin(i), .12 * cos(i), 1), n=26, k=4)
    for i in range(12):
        t = i * 2.4; k = rnd.uniform(.1, .8); q = 14 + 30 * k ** 1.5; r.box(("#7a5a48", "#8d98a8")[i % 2], (cos(t) * q, sin(t) * q, 8 + k * 100), (4, 3, 5), (i * 40, i * 25, 0), bev=0)
    for x, y, q in ((0, 0, 24), (28, 8, 20), (-28, -6, 20), (6, -28, 18), (-6, 28, 19)):
        r.ball(CLOUD2, (x, y, 124), (q, q, q * .5), n=12, k=7)
    for s in LR:
        zigzag(r, BOLT, [(s * 30, -14, 118), (s * 24, -16, 88), (s * 36, -15, 78), (s * 27, -17, 44), (s * 35, -16, 36), (s * 30, -16, 2)], 1.7)


# Shadow Realm
def shadow_tree(r):
    r.tube(SHADE2, [(0, 0, 0), (-.4, 0, 5), (.3, 0, 11)], [1.8, 1.2, .5], 8)
    for p, d in ring_points(5, 1, .2):
        r.tube(SHADE2, [(0, 0, 7), d * 2.6 + UP * 9.6, d * 4 + UP * 9.2, d * 5 + UP * 12], [.6, .4, .28, .05], 5)
    for s in LR:
        r.ball(VIOLET, (s * .62 - .3, -1.1, 5.4), (.42, .3, .62), n=8, k=5)


def eye_bush(r):
    for x, y, z, q in ((0, 0, 1.4, 2.6), (2.4, .6, 1, 1.9), (-2.2, .4, 1.1, 2)):
        r.ball(SHADE, (x, y, z), (q, q, q * .85), n=9, k=6)
    for x, y, z in ((-.7, -2.3, 2), (.4, -2.4, 2), (2.1, -1.2, 1.5), (2.9, -1.1, 1.5), (-2.5, -1.4, 1.5)):
        r.ball(VIOLET, (x, y, z), (.32, .25, .42), n=7, k=5)


def shadow_hand(r):
    r.ball(SHADE2, (0, 0, 0), (3, 2.6, .8), n=10, k=4); r.tube(SHADE, [(0, 0, 0), (.2, 0, 3), (0, 0, 5)], [1.3, 1, 1.5], 8)
    for i in range(5):
        t = pi * (.12 + i * .19); d = V((cos(t), 0, sin(t))); r.tube(SHADE, [V((0, 0, 5)), V((0, 0, 5)) + d * 2.6, V((0, -1, 5.4)) + d * 4.2], [.55, .42, .08], 6)
    r.ball(VIOLET, (0, -1.3, 5.2), (.7, .4, .7), n=9, k=6)


def dark_lantern(r):
    r.tube(SHADE2, [(0, 0, 0), (0, 0, 8), (.8, 0, 9.6), (2.4, 0, 9.4)], [.5, .35, .3, .2], 7); r.cyl(SHADE2, (2.4, 0, 8.8), (2.4, 0, 9.3), 1, .3, 8); r.gem(VIOLET, (2.4, 0, 7.4), .9, 2.8, n=6); r.cyl(SHADE2, (0, 0, 0), (0, 0, .8), 1.6, 1, 8)


def shadow_wisp(r):
    r.cyl(VIOLET, (0, 0, .05), (0, 0, .3), 1.8, n=12); r.ball(SHADE2, (0, 0, 5.4), (1.9, 1.7, 2.1), n=11, k=7); r.cyl(SHADE2, (0, 0, 5), (.6, 0, 1), 1.7, .1, 9)
    for s in LR:
        r.ball(VIOLET, (s * .7, -1.5, 5.8), (.4, .3, .6), n=8, k=5); r.tube(SHADE2, [(s * 1.4, 0, 5), (s * 2.8, -.6, 4.4), (s * 3.4, -.8, 5.8)], [.5, .35, .08], 5)


def shade_rock(r):
    rocks(r, SHADE, ((0, 0, 4.4, 5), (3.8, 1.4, 2.8, 3), (-3.4, 1.6, 2.4, 2.2)))


def shadow_beast(r):
    """It sits behind the wall and watches the road."""
    r.ball(SHADE2, (0, 10, 18), (46, 32, 40), n=20, k=11); r.ball(SHADE, (0, -6, 62), (27, 22, 22), n=18, k=10)
    for s in LR:
        r.tube(SHADE2, [(s * 16, -4, 78), (s * 30, -4, 92), (s * 26, -10, 112)], [7, 5, .4], 8); r.ball(VIOLET, (s * 10.4, -25, 66), (6, 3.4, 3.8), (0, s * 22, 0), n=12, k=8); r.ball("w", (s * 10, -28, 66), (1.4, 1, 3), n=8, k=6)
        r.tube(SHADE2, [(s * 34, 4, 40), (s * 48, -12, 26), (s * 40, -26, 6)], [11, 9, 8], 9)
        for k in range(4):
            x = s * (33 + k * 5); r.cyl(VIOLET, (x, -30, 5), (x - s * .5, -41, 1), 2, 0, 6)
        r.ball(VIOLET, (s * 20, -13, 73), (2.2, 1.6, 1.8), n=8, k=6)
    for i in range(9):
        x = -16 + i * 4; z = 51.5 - 4.2 * cos((i - 4) * .35); r.cyl("w", (x, -24.5, z), (x, -25.5, z - (5 if i % 2 else 3.4)), 1.7, 0, 5)
    for i in range(6):
        r.cyl(VIOLET, (0, 20 + i * 3, 62 - i * 9), (0, 30 + i * 4, 72 - i * 9), 3.4, 0, 6)


# Titan Graveyard
def titan_skull(r):
    bot_head(r, (0, 0, 3.6), 7, IRON, "#555b63", EMBER, (6, 10, 0)); r.box(RUST, (2, -.4, 6.6), (2.6, 3, .5), (6, 10, 0), bev=0); r.cyl("#555b63", (-2, 0, 6), (-3.2, 0, 10), .3, .2, 6); r.ball(EMBER, (-3.2, 0, 10.2), .6, n=8, k=5)


def titan_hand(r):
    r.ball("#6b5b4c", (0, 0, 0), (4.4, 4, .9), n=10, k=4); r.cyl(IRON, (0, 0, 0), (0, 0, 4), 1.7, 1.9, 10); r.box(IRON, (0, 0, 5.4), (5, 2.2, 3.4), bev=.3); r.cyl(EMBER, (0, -1.15, 5.4), (0, -1.3, 5.4), 1, n=12)
    for i in range(4):
        x = -1.9 + i * 1.27; r.box(IRON, (x, -.2, 8.4), (1, 1.2, 2.6), (8, 0, 0), bev=.12); r.box(RUST, (x, -1.1, 10.4), (.9, 1, 2), (38, 0, 0), bev=.12)
    r.box(RUST, (3.4, -.4, 5.8), (1.1, 1.2, 3), (0, 34, 0), bev=.12)


def titan_sword(r):
    r.ball("#6b5b4c", (0, 0, 0), (3.2, 2.6, .9), n=9, k=4); r.slab("#aab3bd", [(-1.1, 0, 0), (1.1, 0, 0), (2, 0, 10.4), (-.4, 0, 10.4)], .5); r.box(RUST, (.9, 0, 10.8), (6, 1, .9), (0, 7, 0), bev=.1); r.cyl("#4a3a30", (.95, 0, 11), (1.3, 0, 14), .45, n=8); r.ball(EMBER, (1.35, 0, 14.4), .8, n=9, k=6); r.slab(EMBER, [(0, -.3, 2), (.25, -.3, 2), (.95, -.3, 9.4), (.6, -.3, 9.4)], .1)


def titan_gear(r):
    cog(r, RUST, (0, 0, 3), (.2, 1, .3), 4, 1.2, 12); cog(r, IRON, (4, 1, 1.2), (.5, .3, 1), 2, .8, 9)


def titan_core(r):
    """An old chest with a little life in it."""
    r.box(IRON, (0, 0, 2.6), (6.4, 4.6, 5.4), (0, 12, 0), bev=.4); r.ring(RUST, (0, -2.4, 2.8), 1.6, .35, (0, 1, 0), n=18, k=5); r.cyl(EMBER, (0, -2.3, 2.8), (0, -2.6, 2.8), 1.4, n=16)
    for s in LR:
        r.tube("#555b63", [(s * 3, 0, 4 - s * .6), (s * 4.4, -.4, 3.4), (s * 4.8, -.8, .4)], .4, 6)


def grave_rubble(r):
    rocks(r, "#6b5b4c", ((0, 0, 3.2, 2.4), (3, 1, 2.2, 1.8))); r.cyl(RUST, (-3, -1, .6), (1, -2.4, .9), .6, n=8); r.box(IRON, (-2, 1.6, .8), (2.4, 1.6, 1), (10, 20, 30), bev=.1)


def giant_head(r, c, q, m, m2, trim, eye, sleepy=0):
    """The head of a giant, q wide, front to -y: a round helmet, a dark visor with two big eyes, and a jaw."""
    c = V(c); at = lambda x, y, z: c + V((x, y, z)) * q
    r.ball(m, at(0, .04, .1), (q * .56, q * .52, q * .5), n=20, k=12); r.box(m, at(0, .04, -.14), (q * 1.04, q * .94, q * .42), bev=q * .16)
    r.box("#20242b", at(0, -.4, .06), (q * .84, q * .24, q * .34), bev=q * .11)
    for s in LR:
        r.ball(eye, at(s * .2, -.5, .06), (q * .115, q * .06, q * .13), n=14, k=9); r.ball("w", at(s * .2 + .035, -.555, .105), (q * .03, q * .02, q * .035), n=8, k=5)
        r.box(m, at(s * .21, -.5, .2 - sleepy * .06), (q * .34, q * .16, q * .1), (0, s * (-13 if not sleepy else 10), 0), bev=q * .04)  # brow
        r.cyl(m2, at(s * .5, .06, .02), at(s * .64, .06, .02), q * .2, q * .17, 16); r.cyl(trim, at(s * .63, .06, .02), at(s * .68, .06, .02), q * .1, n=14)
        r.box(m2, at(s * .33, -.42, -.24), (q * .2, q * .18, q * .2), (0, 0, s * 14), bev=q * .05)  # cheek
    r.box(m2, at(0, -.36, -.34), (q * .62, q * .34, q * .24), bev=q * .08)  # jaw
    for i in range(4):
        r.box("#20242b", at(-.165 + i * .11, -.535, -.33), (q * .045, q * .03, q * .13), bev=0)


def fallen_titan(r):
    """It sits against its sword and has not moved for a thousand years."""
    r.ball("#574a40", (0, 4, -4), (48, 40, 10), n=18, k=6); r.box(IRON, (0, 6, 36), (40, 24, 42), (-8, 0, 0), bev=5); r.box("#555b63", (0, 4, 10), (34, 26, 14), bev=2); r.ring(RUST, (0, -8.6, 38), 8.6, 2, (0, 1, .14), n=26, k=6); r.ball(EMBER, (0, -7.4, 38), (7, 2.4, 7), n=16, k=8); r.cyl("#555b63", (0, 2, 54), (0, 0, 62), 8, 7, 14)
    giant_head(r, (0, -3, 73), 29, IRON, "#555b63", RUST, EMBER)
    r.tube(RUST, [(0, -14, 86), (0, -8, 92.5), (0, 4, 93), (0, 13, 86), (0, 14, 76)], [1.4, 2.6, 3.2, 2.8, 1.6], 7)  # crest of the helmet
    for s in LR:
        r.tube("#d8cdb8", [(s * 18, -1, 76), (s * 26, -2, 81), (s * 28, -4, 92)], [4, 3, .4], 9)  # horns
        r.ball(RUST, (s * 26, 4, 52), (11, 12, 11), n=16, k=9); r.ring("#555b63", (s * 26, 4, 48), 10.6, 1.4, n=24, k=5); r.tube(IRON, [(s * 28, 2, 48), (s * 36, -6, 28), (s * 30, -20, 10)], [6.4, 5.6, 5], 10); r.box("#555b63", (s * 28, -24, 7), (12, 12, 10), bev=2.4); r.box(IRON, (s * 13, -16, 9), (13, 34, 14), (0, 0, s * 8), bev=3); r.box(RUST, (s * 16, -36, 10), (14, 9, 20), (0, 0, s * 8), bev=2)
    r.slab("#aab3bd", [(38, 8, -2), (47, 8, -2), (51, 12, 88), (45, 12, 96), (40, 12, 88)], 2.6); r.box(RUST, (45, 12, 24), (1.6, 3, 40), bev=0); r.slab(EMBER, [(42.4, 6, 4), (43.6, 6, 4), (46, 9.6, 82), (44.6, 9.6, 82)], .5)
    for x, y, h in ((-20, 10, 64), (14, 14, 60)):
        r.tube("#5d7a3a", [(x, y - 14, h - 4), (x + 1, y - 17, h - 22), (x - 1, y - 18, h - 40)], [1.4, 1, .3], 5)


def stone_giant(r):
    """The stone robot of the Ancient Ruins that still stands guard, half asleep under its moss."""
    m, m2, g = "#d9cfb4", "#b5a988", "*#ffd24d"; leaf, leaf2 = "#6f9a4a", "#8aa05b"
    r.box(m2, (0, 0, 4), (36, 34, 10), bev=1.4); r.box(m, (0, 0, 41), (27, 18, 27), bev=4, taper=1.12); r.ring(m2, (0, -9.6, 43), 5.8, 1.2, (0, 1, 0), n=22, k=6); r.cyl(g, (0, -8.6, 43), (0, -10, 43), 5, n=20); r.cyl(m2, (0, 0, 53), (0, 0, 59), 5.6, 5, 14)
    for s in LR:
        r.cyl(m, (s * 6.5, 0, 9), (s * 6.5, 0, 29), 5, 4.6, 12); r.box(m2, (s * 6.5, -3, 11), (9.6, 15, 5), bev=1.2); r.ball(m2, (s * 16.4, 0, 51), (6, 6.4, 6), n=14, k=9)
    r.cyl(m, (-17, 0, 49), (-19, -5, 29), 3.8, 3.2, 10); r.ball(m2, (-19, -6, 26), 4.6, n=12, k=8); r.cyl(m, (17, 0, 49), (19, -5, 39), 3.8, 3.4, 10)  # one arm broke off
    giant_head(r, (0, -1, 68), 21, m, m2, m2, g, 1)
    r.ball(leaf, (2, 2, 78), (8, 7.4, 2.6), n=12, k=6); r.ball(leaf2, (-5, -2, 76.4), (5, 4.6, 2.2), n=10, k=5); r.ball(leaf2, (16, 0, 56.6), (5.4, 5, 2), n=10, k=5)
    for x, y, h, l in ((8, -8, 75, 9), (-8, -8.4, 74, 6), (18, -6, 55, 12), (-12, -10, 50, 10)):
        r.tube(leaf, [(x, y, h), (x + .6, y - 1.4, h - l * .5), (x, y - 1, h - l)], [.9, .7, .2], 5)
    for x in (-4, 0, 4):  # a small tree grew on its head
        r.ball(leaf, (x * .8, 2, 86 - abs(x) * .4), (3, 3, 2.6), n=9, k=6)
    r.cyl("#7a5230", (0, 2, 78), (0, 2, 85), .8, .6, 7)


# Temple of the Gods
def god_column(r):
    r.box(MARBLE2, (0, 0, .6), (4.6, 4.6, 1.2), bev=.1); r.cyl(MARBLE, (0, 0, 1.2), (0, 0, 12), 1.6, 1.4, 12); r.ring(GILD, (0, 0, 1.8), 1.6, .35, n=16, k=5); r.ring(GILD, (0, 0, 11.4), 1.5, .35, n=16, k=5); r.box(MARBLE2, (0, 0, 12.5), (4.2, 4.2, 1), bev=.1); r.ball(HOLY, (0, 0, 14.4), 1.3, n=11, k=7)


def god_statue(r):
    r.box(MARBLE2, (0, 0, 1), (5, 4.4, 2), bev=.15); r.box(GILD, (0, 0, 2.1), (4.2, 3.6, .3), bev=0); r.cyl(MARBLE, (0, 0, 2.2), (0, 0, 7.4), 1.7, 1.2, 9); r.box(MARBLE, (0, 0, 7.6), (3.4, 1.8, 2.4), bev=.25); bot_head(r, (0, 0, 10), 2.1, MARBLE, MARBLE2, HOLY); r.ring(HOLY, (0, .6, 10.6), 2.2, .2, (0, 1, 0), n=20, k=4)
    for s in LR:
        r.slab(GILD, [(s * 1.4, 1, 8.6), (s * 5, 1.4, 11.4), (s * 4, 1.4, 7.4), (s * 1.4, 1, 6.4)], .35)
    r.cyl(GILD, (2.4, -.8, 2.2), (2.4, -.8, 12), .2, n=6); r.gem(HOLY, (2.4, -.8, 12.4), .5, 1.8)


def god_bowl(r):
    r.cyl(MARBLE2, (0, 0, 0), (0, 0, 1), 2, 1.5, 10); r.cyl(MARBLE, (0, 0, 1), (0, 0, 5), .8, .7, 9); r.cyl(GILD, (0, 0, 5), (0, 0, 6.6), .9, 2.4, 14); flame(r, (0, 0, 6.4), 2, 5, HOLY, "*#ffffff")


def olive_tree(r):
    r.cyl(GILD, (0, 0, 0), (0, 0, 2), 1.6, 2, 10); r.tube("#8a7256", [(0, 0, 1.4), (.5, 0, 4.6), (0, 0, 7.4)], [.7, .5, .4], 7)
    for c, q in (((0, 0, 9), 2.8), ((2, .4, 7.8), 1.9), ((-2, -.3, 8), 2)):
        r.ball("#a8bf6a", c, (q, q, q * .8), n=9, k=6)
    for x, y, z in ((1.4, -2.2, 9), (-1.2, -2.3, 8.4), (2.6, -1.4, 7.6)):
        r.ball(GILD, (x, y, z), .45, n=7, k=5)


def god_cloud(r):
    for x, y, z, q in ((0, 0, 1.2, 2.6), (2.8, .4, 1, 2), (-2.6, .4, 1, 2.1), (.4, -1.4, .8, 1.8)):
        r.ball("w", (x, y, z), (q, q, q * .7), n=10, k=6)


def gold_lyre(r):
    """A harp that plays by itself."""
    r.box(MARBLE2, (0, 0, .6), (4, 3, 1.2), bev=.1)
    for s in LR:
        r.tube(GILD, [(0, 0, 1.4), (s * 2.4, 0, 3), (s * 2, 0, 6), (s * 3, 0, 8.6)], [.5, .45, .38, .3], 7); r.ball(GILD, (s * 3, 0, 8.8), .55, n=8, k=5)
    r.cyl(GILD, (-2.4, 0, 7), (2.4, 0, 7), .3, n=7)
    for i in range(5):
        x = -1.3 + i * .65; r.cyl(HOLY, (x, 0, 2), (x, 0, 7), .09, n=4)


def god_temple(r):
    """The temple on its steps, with a robot god on the throne."""
    for i in range(4):
        r.box((MARBLE2, MARBLE)[i % 2], (0, 0, i * 3), (118 - i * 8, 66 - i * 8, 3), bev=0)
    for i in range(8):
        for y in (-18, 18):
            if y > 0 or i not in (3, 4):
                x = -42 + i * 12; r.cyl(MARBLE, (x, y, 10.5), (x, y, 60), 3.2, 2.7, 12); r.box(GILD, (x, y, 11.4), (8, 8, 2), bev=0); r.box(GILD, (x, y, 60), (8, 8, 2.4), bev=0)
    r.box(MARBLE, (0, 0, 64), (102, 50, 7), bev=0); r.box(GILD, (0, 0, 68.4), (106, 54, 2), bev=0); r.slab(MARBLE, [(-53, 0, 69), (53, 0, 69), (0, 0, 94)], 48); r.slab(GILD, [(-40, -24.6, 72), (40, -24.6, 72), (0, -24.6, 90)], 1); r.ball(HOLY, (0, -25.4, 77.5), (5, 2, 5), n=16, k=8); r.cyl(HOLY, (0, 0, 94), (0, 0, 100), 1.4, n=8); r.star(HOLY, (0, 0, 105), 10, 12, seed=2)
    r.box(GILD, (0, 8, 26), (24, 5, 34), bev=.5); r.box(MARBLE, (0, 2, 20), (18, 14, 12), bev=1); r.box(MARBLE, (0, 3, 34), (15, 9, 17), bev=1); bot_head(r, (0, 1, 48), 11, MARBLE, MARBLE2, HOLY)
    for s in LR:
        r.box(MARBLE, (s * 10, -2, 30), (4.6, 12, 4.6), bev=.6); r.box(MARBLE, (s * 5, -6, 15), (5.4, 5.4, 11), bev=.6)


# Heart of the Sun
def fire_arc(r):
    r.tube(FLAME, [(cos(t) * 4.2, 0, sin(t) * 7.4) for t in [k * pi / 10 for k in range(11)]], .75, 7); r.tube(FIRE, [(cos(t) * 2.4, 0, sin(t) * 4.2) for t in [k * pi / 8 for k in range(9)]], .4, 6)
    for s in LR:
        r.ball(CRUST2, (s * 4.2, 0, .2), (1.8, 1.8, .9), n=9, k=5); r.ball(CRUST2, (s * 2.4, 0, .1), (1.1, 1.1, .6), n=8, k=4)


def sun_flame(r):
    r.ball(CRUST2, (0, 0, 0), (3, 3, 1), n=10, k=5); flame(r, (0, 0, .4), 2.8, 10)


def sun_crystal(r):
    shards(r, FIRE, ((0, 0, 0, 0, 9, 1.6), (1.8, .4, .45, .1, 6, 1.1), (-1.8, .2, -.5, .1, 6.6, 1.1)), CRUST2)


def small_sun(r):
    r.cyl(CRUST2, (0, 0, 0), (0, 0, 1.2), 2.2, 1.6, 10); r.star(FIRE, (0, 0, 6.4), 3.4, 14, .62, seed=3); r.ring(GILD, (0, 0, 6.4), 4.4, .25, (.3, .2, 1), n=24, k=5)


def lava_boil(r):
    r.ring(CRUST2, (0, 0, .1), 3.8, 1, n=16, k=6); r.cyl(FLAME, (0, 0, 0), (0, 0, .5), 3.6, n=16)
    for x, y, q in ((.8, .4, 1.4), (-1.4, -.8, 1), (-.4, 1.6, .7)):
        r.ball(FIRE, (x, y, .5), q, half=1, n=10, k=6)


def sun_rock(r):
    rocks(r, CRUST, ((0, 0, 4.8, 5), (3.8, 1.4, 3, 3), (-3.6, 1.4, 2.6, 2.2))); r.tube(FIRE, [(.3, -2.9, 4.6), (-.3, -3.8, 3), (.4, -4.3, 1.6), (0, -4.9, .2)], [.2, .28, .3, .35], 5)


def phoenix(r):
    """A bird of fire as big as a hill, just landed."""
    r.ball(CRUST2, (0, 6, -2), (42, 34, 12), n=18, k=7); r.ball(FLAME, (0, 0, 40), (14, 12, 21), (14, 0, 0), n=16, k=10); r.tube(FLAME, [(0, -4, 54), (0, -12, 68), (0, -10, 80)], [9, 6.4, 5.4], 10); r.ball(FLAME, (0, -12, 85), (7.4, 8.4, 7), n=14, k=8); r.cyl("#ffb13d", (0, -18, 85), (0, -30, 80), 3.4, 0, 7); r.ball(FIRE, (0, -10.5, 40), (8, 5, 14), (14, 0, 0), n=12, k=8)
    for s in LR:
        r.ball("*#ffffff", (s * 5, -17, 88), 1.6, n=8, k=6); r.cyl("#ffb13d", (s * 6, 0, 26), (s * 7, -4, 8), 1.8, 1.4, 7)
        for k in range(3):
            r.cyl("#ffb13d", (s * 7, -4, 9), (s * 7 + (k - 1) * 4, -11, 8), 1.2, .2, 5)
        for i in range(8):  # feathers of the wings, spread up and out
            t = .18 + i * .17; d = V((s * cos(t), .12, sin(t))); a = V((s * (10 + i * .8), 2, 50 + i * .9)); l = 56 - abs(i - 4) * 5
            r.cyl(CRUST if i == 0 else FLAME if i % 2 else FIRE, a, a + d * l * .6, 3.4, 4.6, 6); r.cyl(CRUST if i == 0 else FLAME if i % 2 else FIRE, a + d * l * .6, a + d * l, 4.6, 0, 6)
    for i in range(5):
        x = (i - 2) * 6; r.tube((FLAME, FIRE)[i % 2], [(x * .4, 8, 30), (x * 1.4, 24, 20), (x * 2.4, 34, 34), (x * 2.8, 36, 48)], [3, 3, 2.2, .3], 6)
    for k in range(3):
        r.cyl(FIRE, (0, -8 + k * 3, 90), (0, -4 + k * 7, 103 - k * 3), 1.6, 0, 6)


# Event Horizon
def pulled_rock(r):
    for i, (x, y, z, q) in enumerate(((0, 0, 2, 2.6), (1.2, .4, 6, 1.9), (2.8, .6, 9.2, 1.3), (4.6, .6, 11.6, .8), (6.2, .4, 13.2, .5))):
        r.ball((VOID, "#3b3158")[i % 2], (x, y, z), (q, q * .9, q * .86), (i * 30, i * 50, 0), n=8, k=5)
    r.ring(PULL, (0, 0, .2), 3.2, .25, n=20, k=4)


def small_hole(r):
    r.cyl(VOID2, (0, 0, 0), (0, 0, 1), 2.2, 1.5, 10); r.ball("#050308", (0, 0, 6), 2.2, n=14, k=9)
    for q, w, m, ax in ((3.4, .5, HORIZON, (.3, .25, 1)), (4.4, .22, PULL, (.3, .25, 1)), (2.6, .16, "*#fff0d0", (0, 1, .1))):
        r.ring(m, (0, 0, 6), q, w, ax, n=26, k=4)


def broken_planet(r):
    r.ball("#4f7fc0", (0, 0, 5.4), 3.4, half=-1, n=14, k=9); r.cyl(HORIZON, (0, 0, 5.3), (0, 0, 5.5), 3, n=14); r.ball("#4f7fc0", (1.2, .4, 7.4), 3.2, (0, 18, 0), half=1, n=14, k=9); r.ball("#62b06a", (-1.6, -2.2, 4), (1.4, 1, 1), n=8, k=5); r.ball("#62b06a", (2, -1.8, 8.8), (1.3, 1.1, .9), n=8, k=5); r.cyl(VOID2, (0, 0, 0), (0, 0, 2.2), 1.4, .5, 8)


def space_wreck(r):
    r.cyl("#8d95a8", (-3, 0, 1.6), (3.4, .6, 4), 1.8, 1.4, 12); r.cyl(HORIZON, (-3.2, 0, 1.5), (-3, 0, 1.6), 1.4, n=12); r.slab("#5f6780", [(-1, 0, 2), (2, 0, 3), (.4, -5, 3.6), (-1.4, -4.6, 3)], .3); r.slab("#5f6780", [(-1, 1, 2.4), (2, 1, 3.4), (1.6, 4.6, 6.4), (.2, 4.6, 6)], .3); r.box(PULL, (1.6, -1.1, 3.8), (1.6, .3, .6), (0, -20, 0), bev=0)


def void_crystal(r):
    shards(r, PULL, ((0, 0, .25, 0, 9, 1.5), (1.8, .4, .6, .1, 6, 1), (-1.4, .2, -.1, .1, 6.4, 1)), VOID2)


def void_rock(r):
    rocks(r, VOID, ((0, 0, 4.4, 5.4), (3.8, 1.4, 2.8, 3.4), (-3.4, 1.6, 2.4, 2.4)))


def black_hole(r):
    """It hangs behind the wall and eats planets."""
    c = V((0, 0, 74)); ax = V((.28, -.34, 1)); r.ball("#030205", c, 25, n=28, k=16)
    for q, w, m in ((34, 3.4, "*#fff0d0"), (42, 3.6, HORIZON), (51, 3, "*#ff5f2a"), (59, 2.2, PULL), (66, 1.2, "*#5b3fc0")):
        r.ring(m, c, q, w, ax, n=44, k=4)
    r.ring("*#fff0d0", c, 27.4, 1.5, (0, 1, .12), n=40, k=5)
    for i, (x, y, z, q, m) in enumerate(((-60, -14, 30, 7, "#4f7fc0"), (54, -18, 116, 6, "#d67a4d"), (-48, 6, 122, 5, "#8f7bff"))):
        a = V((x, y, z)); d = (c - a).normalized(); r.ball(m, a, q, n=14, k=9)
        for k in range(4):
            r.ball(m, a + d * (q * 1.35 + k * 4.4) + V((0, 0, k * k * .4)), q * (.42 - k * .09), n=7, k=5)
    r.cyl(VOID2, (0, 0, -1), (0, 0, 6), 34, 26, 20); r.ring(PULL, (0, 0, 6), 24, 1, n=30, k=4)
    for p, d in ring_points(5, 26, .25):
        r.cyl(VOID, p, p * .72 + UP * 30, 5, 0, 6)


# The First Core
def first_pillar(r):
    r.box(PURE2, (0, 0, .5), (4.4, 4.4, 1), bev=.1); r.box(PURE, (0, 0, 6.4), (2.6, 2.6, 11), bev=.15)
    for s in LR:
        r.box(FIRST, (s * 1.34, 0, 6.4), (.14, .7, 9.4), bev=0); r.box(FIRST, (0, s * 1.34, 6.4), (.7, .14, 9.4), bev=0)
    r.ring(GILD, (0, 0, 12.2), 1.9, .35, n=18, k=5); r.gem(FIRST, (0, 0, 14.6), 1.3, 4, n=6)


def small_core(r):
    """A core on a stand: what the first one gave away."""
    r.cyl(PURE2, (0, 0, 0), (0, 0, 1.4), 2.6, 1.8, 12); r.ball(FIRST, (0, 0, 5.4), 1.9, n=14, k=9); r.ring(PURE, (0, 0, 5.4), 2.9, .4, (.4, .1, 1), n=24, k=5); r.ring(GILD, (0, 0, 5.4), 3.5, .28, (-.5, .3, 1), n=24, k=5)


def first_bot(r):
    """The very first robots, kneeling."""
    r.box(PURE, (0, 0, 3), (3, 2.2, 3.2), (14, 0, 0), bev=.3); bot_head(r, (0, -.9, 5.7), 2.3, PURE, PURE2, FIRST, (20, 0, 0)); r.ball(FIRST, (0, -1.5, 3.2), .7, n=9, k=6)
    for s in LR:
        r.box(PURE2, (s * 1, -1.6, .7), (1.2, 3.4, 1.4), bev=.2); r.tube(PURE2, [(s * 1.7, 0, 4), (s * 2.2, -1.4, 2.6), (s * .5, -2.3, 2.8)], .4, 6)
    r.cyl(GILD, (0, -.6, 7), (0, -.4, 8.4), .14, n=5); r.ball(FIRST, (0, -.4, 8.6), .35, n=7, k=5)


def light_tree(r):
    r.tube(PURE, [(0, 0, 0), (.3, 0, 4), (0, 0, 8)], [1, .7, .5], 8)
    for p, d in ring_points(6, 1):
        e = d * 3.8 + UP * 8.6; r.tube(PURE, [(0, 0, 5), d * 2.4 + UP * 8, e], [.4, .3, .15], 5); r.ball(FIRST, e, .9, n=9, k=6)
    r.ball(FIRST, (0, 0, 9.6), 1.7, n=12, k=8)


def first_shard(r):
    shards(r, FIRST, ((0, 0, 0, 0, 10, 1.6), (1.9, .4, .45, .1, 6.6, 1.1), (-1.8, .3, -.45, .1, 7.2, 1.2)), PURE2); r.ring(GILD, (0, 0, 5), 2.7, .25, (.2, .1, 1), n=20, k=4)


def first_tile(r):
    for x, y, z, w in ((0, 0, .5, 4.4), (3.6, 1.4, 1.2, 2.6), (-3.2, 1.2, .9, 2.8)):
        r.box(PURE, (x, y, z), (w, w, .8), bev=.1); r.box(FIRST, (x, y, z + .45), (w * .5, w * .5, .12), bev=0)


def first_core(r):
    """The end of the road: the core all other cores came from."""
    c = V((0, 14, 84))
    for i in range(5):
        r.cyl((PURE2, PURE)[i % 2], (0, 14, -2 + i * 3), (0, 14, 1 + i * 3), 62 - i * 8, n=40); r.ring(FIRST, (0, 14, 1.1 + i * 3), 61.4 - i * 8, .5, n=44, k=4)
    r.ball(FIRST, c, 27, n=30, k=18); r.ball("*#ffffff", c + V((0, -5, 0)), 23.4, n=22, k=14)
    for q, w, m, ax in ((36, 3.4, PURE, (.35, .25, 1)), (44, 3, GILD, (-.45, .3, 1)), (53, 2.6, PURE, (.1, 1, .28)), (61, 1.5, FIRST, (.7, .5, 1))):
        r.ring(m, c, q, w, ax, n=48, k=6)
    for i, hexa in enumerate(("#8a8f98", "#5fb04a", "#3f8fe0", "#a64bd0", "#ff5a3d", "#ff9a2b", "#ffd84d", "#4f5ff0", "#3a2a5c", "#ff8ae0")):  # ten little cores, one for each rarity
        t = i * 2 * pi / 10; a = c + V((cos(t) * 76, 0, sin(t) * 76)); r.ball("*" + hexa, a, 5, n=14, k=9); r.ring(GILD, a, 7, .7, (0, 1, 0), n=22, k=4)
    for s in LR:
        for x, y, h in ((56, -2, 62), (72, 4, 84), (88, 12, 60)):
            r.box(PURE, (s * x, y, h / 2 - 2), (9, 9, h), bev=.6); r.box(FIRST, (s * x, y - 4.6, h / 2), (1.8, .4, h * .8), bev=0); r.ring(GILD, (s * x, y, h - 4), 6.8, 1.1, n=22, k=5); r.gem(FIRST, (s * x, y, h + 7), 4.2, 15, n=6)
    r.cyl(FIRST, (0, 14, 13), (0, 14, 60), 5, 9, 16)


# Flat details on the road
def mirror_road(r):
    rnd = random.Random(201)
    edges(r, "#dbe6f2", 220, 5.5, 3.2)
    for i in range(26):
        x, y, q, t = rnd.uniform(-30, 30), -140 + i * 11, rnd.uniform(3, 7), rnd.uniform(0, 6); r.slab(rnd.choice(("#d5e0ee", "#a3b4cb", "#e8f1fa")), [(x + cos(t + a) * q, y + sin(t + a) * q * 1.3, .03) for a in (0, 1.9, 4)], .1)
    for i in range(5):
        x = rnd.uniform(-18, 18); r.tube(MIRROR, [(x + rnd.uniform(-5, 5), -136 + i * 58 + k * 8, .05) for k in range(5)], .16, 4)


def updown_road(r):
    for s in LR:
        r.box("#8f9ab8", (s * 35, 0, .05), (5, 298, .12), bev=0)
    edges(r, "#7fae62", 221, 5, 3); patches(r, "#536079", 222, 20, 2, 5)
    for i in range(15):
        r.box("#f3f4f6", (0, -140 + i * 20, .05), (1.2, 9, .12), bev=0)
    for y in (-96, 4, 104):
        for k in range(9):
            r.box("#f3f4f6", (-28 + k * 7, y, .05), (4, 12, .12), bev=0)


def tree_road(r):
    edges(r, LEAFY2, 230, 5, 3.2); patches(r, "#83633f", 231, 26, 2, 5); patches(r, LEAFY2, 232, 22, .6, 1.6); rnd = random.Random(233)
    for i in range(8):  # roots that cross under the path
        x, y = rnd.uniform(-26, 20), -134 + i * 36; r.tube(TRUNK2, [(x - 12, y - 3, -.2), (x - 4, y, .06), (x + 5, y + 2, .06), (x + 13, y - 1, -.2)], [.5, .7, .6, .3], 6)


def storm_road(r):
    edges(r, CLOUD2, 203, 5.5, 3.6); patches(r, "#48525f", 204, 24, 2, 5); patches(r, "#8fa6bf", 205, 12, 1.4, 4); rnd = random.Random(206)
    for i in range(7):
        x, y = rnd.uniform(-24, 24), -130 + i * 42; zigzag(r, SPARK, [(x + (k % 2) * 4 - 2 + k, y + k * 4, .05) for k in range(6)], .3)


def shadow_road(r):
    edges(r, SHADE2, 207, 5, 4); patches(r, "#3a2e48", 208, 24, 2, 5); patches(r, SHADE2, 209, 16, 2, 6); rnd = random.Random(210)
    for i in range(11):
        x, y = rnd.uniform(-28, 28), -136 + i * 27
        for s in LR:
            r.ball(VIOLET, (x + s * 1.2, y, .05), (.8, .4, .12), (0, 0, s * 20), n=8, k=4)


def titan_road(r):
    edges(r, "#6b5b4c", 211, 5.5, 3.6); patches(r, "#6b5a4a", 212, 26, 2, 5); patches(r, RUST, 213, 18, .6, 1.5); rnd = random.Random(214)
    for i in range(6):
        x, y = rnd.uniform(-20, 20), -126 + i * 50; r.box("#5f6369", (x, y, .03), (13, 9, .1), (0, 0, rnd.uniform(0, 90)), bev=0); r.ring(EMBER, (x, y, .06), 2.4, .16, n=20, k=4)
    for i in range(5):
        x = rnd.uniform(-22, 22); r.tube(EMBER, [(x + rnd.uniform(-4, 4), -130 + i * 56 + k * 6, .05) for k in range(5)], .2, 4)


def gods_road(r):
    for s in LR:
        r.box(GILD, (s * 38.4, 0, .07), (1.4, 298, .18), bev=0)
    for i in range(19):
        for k in range(5):
            r.box((MARBLE, "#e6dcc6")[(i + k) % 2], (-28 + k * 14, -144 + i * 16, .03), (13.6, 15.6, .1), bev=0)
    for i in range(5):
        c = (0, -120 + i * 60, .08); r.ring(GILD, c, 10, .5, n=36, k=4); r.ring(HOLY, c, 7.6, .25, n=30, k=4)
        for k in range(8):
            t = k * pi / 4; r.box(GILD, (cos(t) * 4.4, c[1] + sin(t) * 4.4, .08), (5, .8, .12), (0, 0, k * 45), bev=0)


def sun_road(r):
    edges(r, CRUST2, 215, 5, 3.8); patches(r, "#c94a1a", 216, 24, 2, 5); patches(r, CRUST, 217, 18, 2, 5); rnd = random.Random(218)
    for i in range(14):
        x = rnd.uniform(-30, 30); y = -140 + i * 20; r.tube((FIRE, FLAME)[i % 2], [(x, y, .04), (x + rnd.uniform(-5, 5), y + 6, .04), (x + rnd.uniform(-6, 6), y + 13, .04), (x + rnd.uniform(-7, 7), y + 19, .04)], [.45, .35, .3, .1], 4)


def hole_road(r):
    edges(r, VOID, 223, 5, 3.6)
    for i, y in enumerate((-100, 0, 100)):  # rings that fall inwards
        r.cyl("#060409", (0, y, 0), (0, y, .06), 7, n=26)
        for k in range(5):
            r.ring((HORIZON, "*#c0552a", PULL, "*#5b3fc0", "#3b3158")[k], (0, y, .07), 8.6 + k * 4.6, .34 - k * .04, n=40, k=4)
    patches(r, "#241d36", 219, 18, 2, 5)


def first_road(r):
    """Old stone slabs, with moss between them, that lead to the first core."""
    edges(r, "#7fc08c", 224, 5, 3.4); rnd = random.Random(225)
    for i in range(24):
        for k in range(5):
            if rnd.random() < .7:
                r.box(rnd.choice(("#7c8ba8", "#8b9ab6", "#70809c")), (-28 + k * 14 + rnd.uniform(-1.5, 1.5), -143 + i * 12.4, .02), (rnd.uniform(9, 12.5), rnd.uniform(8, 11), .12), (0, 0, rnd.uniform(-9, 9)), bev=0)
    patches(r, "#7fc08c", 226, 22, .8, 2.4)
    for i in range(5):
        c = (0, -119 + i * 60, .1); r.ring("#c9b26a", c, 11, .4, n=36, k=4); r.ring("#c9b26a", c, 7, .3, n=30, k=4)


# The names the layout uses for roads start with the id of the biome
horizon_road = hole_road
