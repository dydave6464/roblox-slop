"""Scenery of World 4, Fantasy. Same rules as props.py."""
import random
from math import cos, pi, sin

from mathutils import Vector as V

from props_machine import *  # noqa: F403
from props import LEAF, LEAF2, LR, STONE, UP, edges, patches, ring_points, rocks
from props_nature import BONE

CANDY = ("#ff6fae", "#6fd3ff", "#ffd84f", "#9be36b", "#b98cff")
CHOC, CREAM, GINGER = "#6b3f28", "#fff1d6", "#c98445"


def striped(r, pts, q, a="#e8323f", b="w", n=9):
    """A bent candy stick: the points are joined with stripes."""
    pts = [V(p) for p in pts]
    for i, (p, o) in enumerate(zip(pts, pts[1:])):
        r.cyl(a if i % 2 else b, p, o + (o - p) * .06, q, n=n)


# Candy Land
def lollipop(r):
    for x, y, h, q, m, o in ((0, 0, 10, 3.4, "#ff6fae", "w"), (4.4, 1.2, 6, 2.2, "#6fd3ff", "#ffd84f")):
        r.cyl("w", (x, y, 0), (x, y, h), .35, n=7); r.cyl(m, (x, y - .5, h + q * .7), (x, y + .5, h + q * .7), q, n=20)
        for s in LR:
            for k in (.8, .45):
                r.ring(o, (x, y + s * .5, h + q * .7), q * k, .22, (0, 1, 0), n=18, k=4)


def candy_cane(r):
    pts = [(0, 0, i * 1.5) for i in range(8)] + [(2 - cos(t) * 2, 0, 10.5 + sin(t) * 2.4) for t in (pi * .25, pi * .5, pi * .75, pi)] + [(4, 0, 9)]
    striped(r, pts, .8); r.ball("#4fc36a", (0, -.7, 4.4), (1.3, .7, 1), n=8, k=5); r.ball("#4fc36a", (1.4, -.8, 5), (1.2, .6, .8), n=8, k=5)


def gumdrop(r):
    for i, (x, y, q) in enumerate(((0, 0, 2.6), (3.6, 1, 1.9), (-2.8, 1.6, 1.7), (1, -2.8, 1.4))):
        r.ball(CANDY[i], (x, y, 0), (q, q, q * 1.25), half=1, n=12, k=8)


def cupcake(r):
    r.cyl("#ff9ac4", (0, 0, 0), (0, 0, 3.6), 2.4, 3.2, 12)
    for p, d in ring_points(12, 2.9):
        r.cyl("#e8578f", d * 2.4, d * 3.25 + UP * 3.6, .25, n=5)
    for z, q in ((4.4, 3.6), (6, 2.8), (7.3, 1.8)):
        r.ball(CREAM, (0, 0, z), (q, q, 1.2), n=12, k=6)
    r.ball("#e8323f", (0, 0, 8.9), 1, n=10, k=7)
    for i in range(9):
        t = i * 2.4; q = 2.9 if i % 2 else 2; r.box(CANDY[i % 5], (cos(t) * q, sin(t) * q, 5.3 if i % 2 else 6.9), (.8, .25, .25), (0, 20, i * 50), bev=0)


def ice_cream(r):
    r.cyl(GINGER, (0, 0, -.4), (0, 0, 7), .6, 2.6, 12)
    for z, q, m in ((8, 2.9, "#ff9ac4"), (11, 2.5, "#b8f0d0"), (13.6, 2, CREAM)):
        r.ball(m, (0, 0, z), q, n=12, k=8)
    r.cyl(CHOC, (.6, 0, 14), (2.8, 0, 18), .4, n=7); r.ball("#e8323f", (-.4, 0, 15.8), .8, n=9, k=6)


def cookie_stack(r):
    for i, (x, y) in enumerate(((0, 0), (.4, -.2), (-.3, .2))):
        z = i * 1.5; r.cyl(GINGER, (x, y, z), (x, y, z + 1.2), 3.4, n=16)
    for p, d in ring_points(7, 2.2, .3):
        r.ball(CHOC, p + UP * 4.25, .45, n=7, k=5)
    r.cyl(GINGER, (3.6, -2.4, 2.6), (4.2, -3.1, 2.9), 2.8, n=16); r.ball(CHOC, (4.4, -3.3, 3.8), .4, n=7, k=5); r.ball(CHOC, (3.6, -3, 1.9), .4, n=7, k=5)


def marshmallow(r):
    for x, y, z, m in ((0, 0, 0, "w"), (3, .6, 0, "#ffd3e4"), (1.4, .2, 2.2, "w"), (-2.6, 1.4, 0, "#ffd3e4")):
        r.cyl(m, (x, y, z), (x, y, z + 2), 1.5, n=12)


def candy_arch(r):
    """Two giant candy canes that meet over the road, with a donut in the middle."""
    for s in LR:
        pts = [(s * 51, 0, -1 + i * 6.2) for i in range(6)] + [(s * 51 * cos(t), 0, 30 + 26 * sin(t)) for t in [i * pi / 2 / 9 for i in range(1, 10)]]
        striped(r, pts, 4, n=12); r.ball("#ff9ac4", (s * 51, 0, 0), (8, 8, 5), half=1, n=14); r.ball("#9be36b", (s * 53, -9, 0), (5, 5, 6), half=1, n=12); r.ball("#6fd3ff", (s * 53, 9, 0), (5, 5, 6), half=1, n=12)
    r.ring(GINGER, (0, 0, 60), 8, 4, (0, 1, 0), n=24, k=9); r.ring("#ff6fae", (0, -1, 60), 8, 3.7, (0, 1, 0), n=24, k=9); r.ring("#ff6fae", (0, 1, 60), 8, 3.7, (0, 1, 0), n=24, k=9)
    for i in range(16):
        t = i * pi / 8; q = 8 + (i % 3 - 1) * 1.4
        for s in LR:
            r.box(CANDY[i % 5], (cos(t) * q, s * 4.6, 60 + sin(t) * q), (1.8, .6, .6), (0, i * 47, 0), bev=0)


# Crystal Cave
CAVE, CAVE2 = "#4a4668", "#5d587f"


def shards(r, m, parts, base=CAVE2):
    for x, y, lx, ly, h, q in parts:
        d = V((lx, ly, 1)).normalized(); a = V((x, y, -.3)); r.cyl(base, a, a + d * h * .16, q * 1.1, q * .95, 6); r.cyl(m, a + d * h * .16, a + d * h * .74, q * .85, q, 6); r.cyl(m, a + d * h * .74, a + d * h, q, 0, 6)


def blue_shard(r):
    shards(r, "*#4fb8ff", ((0, 0, 0, 0, 12, 1.7), (1.6, .4, .4, .1, 8, 1.2), (-1.6, .3, -.45, .1, 8.6, 1.2), (.2, -1.6, .1, -.5, 6, 1))); rocks(r, CAVE2, ((2.6, -1.4, 1.8, 1.4), (-2.6, -1, 1.6, 1.2)))


def pink_shard(r):
    shards(r, "*#ff6fe0", ((0, 0, .1, 0, 9, 1.6), (1.8, .2, .5, .1, 7, 1.1), (-1.4, -.6, -.4, -.2, 11, 1.4))); rocks(r, CAVE2, ((2.4, 1.6, 1.8, 1.4), (-2.8, 1, 1.6, 1.2)))


def geode(r):
    r.ball(CAVE2, (0, 1, 2.6), (4.6, 3, 4.4), n=12, k=8); r.ball("*#b57bff", (0, -1, 2.8), (3.4, 1.8, 3.2), n=12, k=7)
    for p, d in ring_points(7, 1.9):
        r.gem("*#e3c4ff", (p.x, -2.6, 2.8 + p.y * 1.1), .6, 2.4, (d.x * .5, -1, d.y * .5), 5)


def stalagmite(r):
    for x, y, h, q in ((0, 0, 11, 2.4), (2.8, 1, 7, 1.8), (-2.6, .8, 5.6, 1.7), (.6, -2.4, 3.6, 1.3)):
        r.cyl(CAVE, (x, y, -.3), (x, y, h * .4), q, q * .66, 7); r.cyl(CAVE2, (x, y, h * .4), (x + .2, y, h), q * .66, 0, 7)


def cave_rock(r):
    rocks(r, CAVE, ((0, 0, 4.4, 4), (4, 1.4, 2.8, 2.4), (-3.4, 2, 2.4, 1.8)))


def cave_lantern(r):
    r.cyl("#7a5230", (0, 0, -.2), (0, 0, 9), .4, n=7); r.cyl("#7a5230", (0, 0, 8.4), (2.6, 0, 8.4), .3, n=6); r.cyl("d", (2.4, 0, 8.4), (2.4, 0, 7.4), .08, n=5); r.box("d", (2.4, 0, 7.3), (1.7, 1.7, .3), bev=0); r.box("*#ffd76b", (2.4, 0, 6.3), (1.2, 1.2, 1.8), bev=0); r.box("d", (2.4, 0, 5.3), (1.7, 1.7, .3), bev=0)
    rocks(r, CAVE, ((0, 1.2, 1.8, 1.2),))


def giant_crystal(r):
    shards(r, "*#4fb8ff", ((0, 0, .04, 0, 88, 11), (13, 5, .3, .1, 54, 7), (-13, -3, -.32, -.1, 58, 7.4))); shards(r, "*#ff6fe0", ((6, -13, .16, -.34, 44, 6), (-7, 13, -.16, .34, 46, 6))); shards(r, "*#b57bff", ((17, -9, .55, -.3, 30, 4.4), (-17, 9, -.5, .3, 32, 4.6)))
    rocks(r, CAVE, ((0, 0, 20, 8), (19, 10, 11, 12), (-19, -10, 11, 10), (14, -16, 9, 8), (-13, 17, 9, 9)))


# Haunted Woods
DEADWOOD, GRAVE = "#3a3040", "#7c8494"


def spooky_tree(r):
    """A bare tree with a face."""
    r.tube(DEADWOOD, [(0, 0, -.2), (.4, 0, 6), (-.4, 0, 12), (.6, 0, 16)], [2.2, 1.7, 1.1, .3], 8)
    for a, b, c, e in (((.2, 0, 8), (4, .6, 11), (6, .4, 14.6), (7.4, .8, 13.4)), ((-.2, 0, 10), (-4, -.4, 12.6), (-5.4, -.6, 16.4), (-7, -.6, 16)), ((.1, 0, 12), (2.4, 1.8, 15), (2.6, 3, 18.6), (3.6, 3.2, 20))):
        r.tube(DEADWOOD, [a, b, c, e], [.8, .55, .35, .05], 6)
    for p, d in ring_points(5, 1.6):
        r.tube(DEADWOOD, [p + UP * 1.4, d * 3.6 + UP * .4, d * 5 - UP * .3], [.8, .5, .1], 6)
    for s in LR:
        r.ball("*#ffb02e", (s * .75, -1.6, 6.6), (.5, .4, .7), n=8, k=6)
    r.ball("*#ffb02e", (0, -1.9, 4.6), (.9, .4, .6), n=9, k=6)


def pumpkin(r):
    for x, y, q, face in ((0, 0, 2.6, 1), (4, 1.2, 1.7, 0)):
        for p, d in ring_points(7, q * .42):
            r.ball("#f0801f", V((x, y, q * .78)) + p, (q * .62, q * .62, q * .8), n=8, k=6)
        r.cyl("#4c7a3a", (x, y, q * 1.45), (x + .3, y, q * 1.9), .3, .22, 6)
        if face:
            for s in LR:
                r.box("*#ffe14a", (s * .95, -2.55, 2.6), (.9, .5, .8), (0, 45, 0), bev=0)
            for k in (-1, 0, 1):
                r.box("*#ffe14a", (k * .85, -2.6, 1.4 + abs(k) * .25), (.8, .5, .5), bev=0)


def grave(r):
    r.box(GRAVE, (0, 0, 2), (3.2, .9, 4), (4, 3, 0), bev=.1); r.cyl(GRAVE, (-.1, -.6, 4), (-.1, .3, 4), 1.6, n=14); r.box("#5c6372", (0, -.65, 3.2), (.4, .2, 1.8), bev=0); r.box("#5c6372", (0, -.65, 3.5), (1.3, .2, .4), bev=0)
    r.ball("#4a4038", (0, -2.6, -.3), (1.8, 2.6, .9), n=10, k=5); r.box(GRAVE, (4.4, .6, 1.5), (2.4, .8, 3), (-5, -8, 10), bev=.1)


def ghost(r):
    r.ball("*#d8f4ff", (0, 0, 6.4), (1.9, 1.7, 1.9), n=12, k=8); r.cyl("*#d8f4ff", (0, 0, 6.4), (0, .6, 3.4), 1.9, 2.1, 12)
    for p, d in ring_points(6, 1.6):
        r.cyl("*#d8f4ff", p + V((0, .6, 3.6)), p * 1.1 + V((0, .9, 2.2)), .7, 0, 7)
    for s in LR:
        r.ball("d", (s * .7, -1.5, 6.8), (.35, .3, .55), n=7, k=5); r.ball("*#d8f4ff", (s * 2.1, -.6, 5.4), (.9, .6, .6), n=8, k=5)
    r.ball("d", (0, -1.75, 5.8), (.35, .25, .45), n=7, k=5)


def cauldron(r):
    r.ball("#2b2d33", (0, 0, 2.6), (3, 3, 2.5), n=14, k=8); r.ring("#2b2d33", (0, 0, 4.4), 2.5, .4, n=16, k=6); r.cyl("*#b04dff", (0, 0, 4), (0, 0, 4.6), 2.3, n=14)
    for x, y, z, q in ((.8, .4, 4.8, .7), (-.9, -.4, 4.8, .5), (.2, 0, 6.4, .5), (-.4, .6, 7.8, .35)):
        r.ball("*#d38bff", (x, y, z), q, n=8, k=6)
    for p, d in ring_points(3, 2):
        r.cyl("#2b2d33", p + UP * 1, d * 2.8 - UP * .2, .4, n=6)
    for p, d in ring_points(5, 1.3):
        r.cyl("*#ff8a2e", p, p * .6 + UP * 1.2, .5, 0, 5)


def dead_bush(r):
    for i in range(9):
        t = i * 2.4; q = 1 + i % 3 * .6; r.tube(DEADWOOD, [(0, 0, 0), (cos(t) * q, sin(t) * q, 1.8), (cos(t) * q * 1.8, sin(t) * q * 1.8, 3.6 - i % 3 * .7)], [.26, .2, .05], 4)


def haunted_house(r):
    W, R, G = "#4a4258", "#2f2a3c", "*#ffb02e"; r.box("#3a3446", (0, 0, 2), (36, 32, 6), bev=.4); r.box(W, (0, 0, 18), (28, 25, 28), (0, 0, 1), bev=.3)
    r.cyl(R, (0, 0, 31), (1, 0, 48), 23, 3, 4); r.box(W, (-12, -12, 26), (11, 11, 46), (0, 0, -3), bev=.3); r.cyl(R, (-12, -12, 48), (-11, -12, 72), 10, 0, 6); r.box(W, (13, 11, 22), (10, 10, 38), (0, 2, 4), bev=.3); r.cyl(R, (13.6, 11, 40), (15, 11, 58), 9, 0, 6)
    r.cyl("#3a3446", (5, -5, 40), (5, -5, 54), 1.8, n=4)
    for s in LR:  # windows on the sides that can be seen from the road
        for y, z in ((-4, 13), (5, 13), (-4, 24), (5, 24)):
            r.box(G, (s * 14.3, y, z), (.6, 3.4, 5), bev=0); r.box(R, (s * 14.6, y, z), (.5, .5, 5.2), bev=0)
        r.box(G, (-12 + s * 5.7, -12, 40), (.6, 3, 5), bev=0); r.box(G, (13.4 + s * 5.2, 11, 34), (.6, 3, 5), bev=0)
    r.ball("*#f4f0c8", (26, 22, 92), 9, n=18, k=12)
    for x, y, z in ((-2, -14, 66), (9, -4, 72), (-20, 4, 64)):
        for s in LR:
            r.slab("d", [(x, y, z), (x + s * 2.6, y, z + 1.6), (x + s * 5, y, z + .2), (x + s * 2.4, y, z - .6)], .3)


# Sky Islands
CLOUD = "#ffffff"


def cloud_puff(r):
    for x, y, z, q in ((0, 0, 1.4, 3), (3, .8, 1, 2.2), (-3, -.4, 1.1, 2.4), (.8, -2, .8, 1.8)):
        r.ball(CLOUD, (x, y, z), (q, q, q * .75), n=10, k=6)


def island(r, x, y, z, q, tree=1):
    r.cyl("#7cc95a", (x, y, z), (x, y, z - q * .16), q, q * .96, 12); r.cyl("#a9794a", (x, y, z - q * .16), (x, y, z - q * .6), q * .95, q * .55, 10); r.cyl("#8d6239", (x, y, z - q * .6), (x + q * .06, y, z - q * 1.3), q * .55, 0, 9)
    if tree:
        r.cyl("#7a5230", (x, y, z), (x, y, z + q * .7), q * .12, n=7); r.ball("#ff9ecb", (x, y, z + q * 1), (q * .55, q * .55, q * .45), n=10, k=6); r.ball("#ffc2de", (x + q * .3, y, z + q * .8), q * .3, n=9, k=6)


def float_island(r):
    island(r, 0, 0, 9, 4.6); island(r, 5.2, 2, 5.6, 2.2, 0)


def windmill(r):
    r.cyl("#f4efe2", (0, 0, 0), (0, 0, 10), 2.6, 1.7, 10); r.cyl("#e0573f", (0, 0, 10), (0, 0, 13), 2.4, 0, 10); r.box("#7a5230", (0, -2.4, 1.6), (1.6, .6, 3.2), bev=0); r.ball("*#ffe27a", (0, -2, 6), .6, n=8, k=5); r.cyl("d", (0, -1.6, 9.6), (0, -2.8, 9.6), .4, n=7)
    for i in range(4):
        t = i * pi / 2 + .5; d = V((cos(t), 0, sin(t))); s = V((-d.z, 0, d.x)); c = V((0, -2.6, 9.6)); r.slab("w", [c + d, c + d * 6.4, c + d * 6.4 + s * 1.6, c + d * 1.4 + s * 1.3], .2)


def sky_balloon(r):
    c = V((0, 0, 14))
    for i in range(8):
        t = i * pi / 4; r.ball(("#ff5f6d", "#ffd84f")[i % 2], c + V((cos(t) * 1.4, sin(t) * 1.4, 0)), (2.7, 2.7, 4.4), n=9, k=7)
    r.box("#a9794a", (0, 0, 6), (2.6, 2.6, 2), bev=.15)
    for x in LR:
        for y in LR:
            r.cyl("#e0cfa4", (x * 1.2, y * 1.2, 7), (x * 1.8, y * 1.8, 11), .12, n=4)
    r.tube("#e0cfa4", [(0, 0, 5), (.6, 0, 2.4), (0, 0, 0)], .14, 4); r.ball("*#ffb347", (0, 0, 8.4), .6, n=8, k=5)


def sky_pillar(r):
    r.box("#e9e4f2", (0, 0, .7), (4.6, 4.6, 1.4), bev=.15); r.cyl("#f7f4fc", (0, 0, 1.4), (0, 0, 10), 1.5, 1.3, 12); r.box("#e9e4f2", (0, 0, 10.6), (4, 4, 1.2), bev=.15); r.ball("*#8fe3ff", (0, 0, 12.8), 1.6, n=12, k=8)


def broken_pillar(r):
    r.box("#e9e4f2", (0, 0, .7), (4.6, 4.6, 1.4), bev=.15); r.cyl("#f7f4fc", (0, 0, 1.4), (.2, 0, 4.4), 1.5, 1.4, 12); r.cyl("#f7f4fc", (3, -1.6, 1.3), (7, .4, 1.3), 1.35, n=12)


def rainbow(r):
    for i, m in enumerate(("#ff5a5a", "#ff9d3d", "#ffe14a", "#5fd86a", "#4fa8ff", "#a06bff")):
        q = 56 - i * 2.1; r.tube(m, [(cos(t) * q * .98, 0, sin(t) * q) for t in [k * pi / 18 for k in range(19)]], 1.15, 6)
    for s in LR:
        for x, y, z, q in ((51, 0, 1, 8), (46, 4, 0, 5.4), (56, -5, 0, 6), (52, 7, 0, 6), (47, -6, 0, 5)):
            r.ball(CLOUD, (s * x, y, z), (q, q, q * .75), n=11, k=7)


# Dragon Peak
PEAK, PEAK2, SCALE, SCALE2 = "#5a4c52", "#6f5f64", "#b02c3a", "#7d1c2b"


def dragon_nest(r):
    for i in range(14):
        t = i * 2 * pi / 14; d = V((cos(t), sin(t), 0)); s = V((-d.y, d.x, 0)); r.cyl("#7a5a3a", d * 3.8 - s * 1.8 + UP * (.6 + i % 3 * .5), d * 3.8 + s * 1.8 + UP * (1 + i % 2 * .6), .45, n=5)
    for x, y, m, o in ((-1.3, .2, "#c23b4a", "#ff8a8a"), (1.4, .8, "#3f8fc4", "#9fd8ff"), (.3, -1.7, "#d8a441", "#ffe08a")):
        r.ball(m, (x, y, 2.4), (1.4, 1.4, 2), n=12, k=8)
        for p, d in ring_points(4, 1.15, .4):
            r.ball(o, V((x, y, 2.9)) + p, .38, n=7, k=4)


def dragon_skull(r):
    r.ball(BONE, (0, 0, 3), (3, 3.2, 2.6), n=12, k=8); r.box(BONE, (0, -4, 2.2), (3.4, 4.6, 2.2), (-6, 0, 0), bev=.4, taper=.8); r.box(BONE, (0, -3.6, .5), (3, 4.4, .8), bev=.2)
    for s in LR:
        r.ball("d", (s * 1.5, -2.5, 3.7), (.9, .7, .9), n=9, k=6); r.ball("*#ff6a1f", (s * 1.5, -2.9, 3.7), .4, n=7, k=5); r.tube(BONE, [(s * 1.8, 1, 4.6), (s * 3.6, 3, 6.6), (s * 4, 3.6, 9.2)], [1, .7, .05], 7); r.ball("d", (s * .7, -6.2, 2.9), .35, n=7, k=5)
        for k in range(4):
            r.cyl("w", (s * 1.5, -2.4 - k * 1.1, 1.5), (s * 1.5, -2.4 - k * 1.1, .6), .35, 0, 5)


def brazier(r):
    r.cyl(PEAK2, (0, 0, 0), (0, 0, 1.4), 1.9, 1.3, 8); r.cyl(PEAK2, (0, 0, 1.4), (0, 0, 6), .8, n=8); r.cyl("#33282d", (0, 0, 6), (0, 0, 7.6), 1, 2.3, 10)
    for x, y, h, q, m in ((0, 0, 4.6, 1.6, "*#ff6a1f"), (.9, .4, 3, 1, "*#ff9d3d"), (-.8, -.3, 3.4, 1, "*#ff9d3d"), (0, -.6, 2.6, .8, "*#ffe14a")):
        r.cyl(m, (x, y, 7.4), (x * 1.2, y, 7.4 + h), q, 0, 7)


def war_banner(r):
    r.cyl("#4b3a2c", (0, 0, 0), (0, 0, 14), .4, n=7); r.cyl("#4b3a2c", (-2.8, 0, 13), (2.8, 0, 13), .3, n=6); r.slab(SCALE, [(-2.4, -.4, 12.8), (2.4, -.4, 12.8), (2.4, -.4, 5.4), (0, -.4, 3.4), (-2.4, -.4, 5.4)], .25); r.gem("#ffd24d", (0, -.7, 9.4), 1.2, 3.4, n=4); r.cyl("#ffd24d", (0, 0, 14), (0, 0, 15.8), .5, 0, 6)


def treasure(r):
    r.ball("#f2c230", (0, 0, 0), (4.2, 3.6, 2.2), half=1, n=12, k=6); rnd = random.Random(3)
    for _ in range(14):
        t, q = rnd.uniform(0, 2 * pi), rnd.uniform(2, 5); c = V((cos(t) * q, sin(t) * q, max(.1, 2 - q * .42))); r.cyl("#ffe08a", c, c + UP * .25, .6, n=8)
    r.box("#7a4a2a", (1, 1, 2.6), (3.6, 2.4, 2), (0, -10, 20), bev=.15); r.cyl("#7a4a2a", (-.6, .6, 3.8), (2.6, 1.8, 4.2), 1.2, n=10)
    for x, y, z, m in ((-2, -1.4, 2, "*#ff4d6a"), (-.6, -2.6, 1.6, "*#4fe0ff"), (2.6, -1.8, 1.4, "*#63ff9c")):
        r.gem(m, (x, y, z), .7, 1.8, n=6)


def peak_rock(r):
    rocks(r, PEAK, ((0, 0, 4.4, 7), (4, 1.6, 2.8, 4), (-3.6, 1.4, 2.6, 3.2)))


def rib_bone(r):
    for i in range(3):
        for s in LR:
            r.tube(BONE, [(s * .6, i * 2.2, .2), (s * 2.6, i * 2.2, 1.8), (s * 1.6, i * 2.2, 3.4 - i * .5)], [.4, .35, .08], 6)
    r.tube(BONE, [(0, -1.6, .4), (0, 2, .6), (0, 6, .3)], [.5, .6, .4], 7)


def dragon_mountain(r):
    """The end of the road: a red dragon on top of its mountain."""
    prof = [(80, -1), (62, 16), (46, 36), (34, 54), (27, 62)]
    for i, ((a, z), (c, y)) in enumerate(zip(prof, prof[1:])):
        r.cyl(PEAK if i % 2 == 0 else PEAK2, (0, 0, z), (0, 0, y), a, c, 11)
    for x, y, h, q in ((-58, -20, 46, 16), (58, -18, 50, 17), (-36, -46, 24, 11), (38, -46, 26, 11), (-72, 12, 30, 14), (72, 12, 32, 14)):
        r.cyl(PEAK, (x, y, -1), (x * .97, y, h), q, 0, 7)
    z = 62; r.ball(SCALE, (0, 4, z + 13), (14, 17, 13), n=16, k=10); r.ball("#e8a35a", (0, -5, z + 12), (9, 10, 11), n=14, k=9)
    r.tube(SCALE, [(0, -4, z + 20), (0, -8, z + 32), (0, -10, z + 42)], [8, 6, 5], 10); r.ball(SCALE, (0, -13, z + 46), (7, 8, 6), n=14, k=9); r.box(SCALE, (0, -22, z + 44), (8, 11, 5), (8, 0, 0), bev=.8, taper=.85); r.box(SCALE2, (0, -20, z + 39.4), (7, 10, 2), (14, 0, 0), bev=.4); r.ball("*#ff8a2e", (0, -23, z + 41.2), (2.6, 4, 1.2), n=10, k=6)
    for s in LR:
        r.ball("*#ffe14a", (s * 4.4, -18, z + 48.6), (1.6, 1.8, 1.6), n=10, k=7); r.tube(BONE, [(s * 3.6, -9, z + 50), (s * 7, -3, z + 56), (s * 8, 2, z + 63)], [1.8, 1.3, .1], 7); r.ball("d", (s * 2, -27.4, z + 46), .8, n=7, k=5)
        for k in range(4):
            r.cyl("w", (s * 3.4, -18 - k * 2.6, z + 42), (s * 3.4, -18 - k * 2.6, z + 39), .7, 0, 5)
        a = V((s * 8, 8, z + 22)); tip = V((s * 34, 12, z + 52)); ends = [V((s * 66, 10, z + 36)), V((s * 56, 10, z + 16)), V((s * 38, 10, z + 10)), V((s * 18, 10, z + 10))]
        r.cyl(SCALE2, a, tip, 2.4, 1.6, 7)
        for e, f in zip(ends, ends[1:]):
            r.slab("#d8564f", [tip, e, f], .8); r.cyl(SCALE2, tip, e, 1.3, .4, 6)
        r.ball(SCALE, (s * 11, -4, z + 5), (6, 8, 7), n=11, k=7)
        for k in (-1, 0, 1):
            r.cyl(BONE, (s * 11 + k * 3, -11, z + 1.6), (s * 11 + k * 3, -15, z), 1.1, 0, 6)
    for i in range(6):
        r.cyl(SCALE2, (0, -5 + i * 4.4, z + 42 - i * 4.4), (0, -1 + i * 4.6, z + 47 - i * 4.4), 2, 0, 5)
    r.tube(SCALE, [(0, 18, z + 8), (18, 22, z + 3), (32, 8, z - 6), (40, -14, z - 18), (34, -34, z - 24)], [8, 6, 4.4, 3, .6], 9)


# Flat details on the road
def candy_road(r):
    for s in LR:
        for i in range(60):
            q = 2.6; r.ball(CANDY[i % 5], (s * 40, -147.5 + i * 5, 0), (q, q, .6), n=9, k=4)
    patches(r, "#ffb3d1", 51, 22, 2, 5); rnd = random.Random(52)
    for i in range(70):
        r.box(CANDY[i % 5], (rnd.uniform(-34, 34), rnd.uniform(-145, 145), .06), (2, .5, .16), (0, 0, rnd.uniform(0, 180)), bev=0)


def crystal_road(r):
    edges(r, CAVE2, 53, 5, 3.2); patches(r, "#544f76", 54, 26, 2, 5); patches(r, "*#4fb8ff", 55, 18, .4, .9); patches(r, "*#ff6fe0", 56, 14, .4, .8)


def haunted_road(r):
    edges(r, "#3f4a3a", 57, 5, 3.2); patches(r, "#4a4250", 58, 26, 2, 5); patches(r, "#7a6a58", 59, 18, 1, 2); patches(r, "#c9682e", 60, 30, .4, .9)


def sky_road(r):
    edges(r, CLOUD, 61, 4.4, 4); rnd = random.Random(62)
    for i in range(12):
        for k in range(5):
            if rnd.random() < .5:
                r.box("#dcd5ec", (-28 + k * 14, -137 + i * 25, .03), (13.2, 24, .1), bev=0)
    patches(r, "#ffe9a8", 63, 12, .8, 1.6)


def dragon_road(r):
    edges(r, PEAK, 64, 5.5, 3.6); patches(r, "#6a565a", 65, 24, 2, 5); patches(r, "#f2c230", 66, 22, .4, .8); rnd = random.Random(67)
    for _ in range(7):  # claw marks
        x, y, t = rnd.uniform(-26, 26), rnd.uniform(-135, 80), rnd.uniform(-.4, .4)
        for k in range(3):
            r.tube("#3a2f34", [(x + k * 2.6, y, .02), (x + k * 2.6 + t * 6, y + 6, .05), (x + k * 2.6 + t * 12, y + 12, .02)], [.05, .5, .05], 5)
