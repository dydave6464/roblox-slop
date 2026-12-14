"""Scenery of World 2, Nature. Same rules as props.py."""
import random
from math import cos, pi, sin

from mathutils import Vector as V

from props import *  # noqa: F403  the build looks up every prop in the last file of this chain
from props import LR, STONE, UP, edges, patches, ring_points, rocks

TRUNK, JUNGLE, JUNGLE2, MOSS, BONE = "#6a4a30", "#1f7a3d", "#49b04a", "#7d9a3c", "#efe6d0"


def leaf(r, m, a, d, length, width, rise=.4, droop=.5, th=.2):
    """A pointed leaf from a in direction d: up first, then hanging down."""
    d = V(d).normalized(); s = V((-d.y, d.x, 0)).normalized(); a = V(a)
    b = a + d * length * .5 + UP * length * rise; c = a + d * length + UP * length * (rise - droop)
    r.slab(m, [a, b + s * width, c, b - s * width], th)


# Jungle
def jungle_tree(r):
    r.tube(TRUNK, [(0, 0, 0), (.5, 0, 8), (0, .4, 18)], [1.9, 1.3, 1.1], 8)
    for p, d in ring_points(4, 1, .5):
        r.slab(TRUNK, [d * 1 + UP * 5, d * 4.2 - UP * .2, d * .6 - UP * .2], .8)
    for c, q, m in (((0, 0, 20), 6.4, JUNGLE), ((4, 2, 17.4), 4.2, JUNGLE2), ((-4, -1.6, 18), 4.4, JUNGLE2)):
        r.ball(m, c, (q, q, q * .55), n=10, k=6)
    for x, y, z in ((5, 3, 15.6), (-5, -2.6, 16), (2, -4.4, 17.6)):
        r.tube(JUNGLE2, [(x, y, z), (x * 1.05, y, z - 5), (x, y * 1.1, z - 9)], [.22, .18, .1], 5)


def banana(r):
    r.tube("#8aa04a", [(0, 0, 0), (.3, 0, 4), (0, 0, 8)], [1.1, .9, .7], 8)
    for p, d in ring_points(7, 1):
        leaf(r, JUNGLE2, (0, 0, 7.6), d, 8, 1.5, .35, .6)
    for i in range(5):
        t = i * 1.25; r.tube("#ffd83d", [(1 + cos(t) * .5, sin(t) * .5, 6.6), (1.5 + cos(t) * .9, sin(t) * .9, 5.7), (1.4 + cos(t), sin(t), 4.8)], [.15, .32, .12], 5)


def fern(r):
    for p, d in ring_points(9, 1):
        leaf(r, JUNGLE, (0, 0, .2), d, 5, .7, .45, .4)
    for p, d in ring_points(5, 1, .5):
        leaf(r, JUNGLE2, (0, 0, .2), d, 3.6, .6, .8, .4)


def snapper(r):
    """A plant with a toothy mouth."""
    r.tube("#3c9a45", [(0, 0, 0), (1, 0, 3), (.2, 0, 6)], [.5, .45, .5], 7)
    for p, d in ring_points(5, 1):
        leaf(r, JUNGLE, (0, 0, .2), d, 4, .9, .3, .4)
    for s, tilt in ((1, 28), (-1, -22)):
        r.ball("#e8447a", (0, -1, 7.4 + s * .5), (2.6, 2.8, 1.5), rot=(tilt, 0, 0), n=12, k=6)
    r.ball("#7d1538", (0, -2, 7.4), (2, 2, .9), n=10, k=5)
    for x in (-1.6, -.8, 0, .8, 1.6):
        y = -3.4 + abs(x) * .4; r.cyl("w", (x, y, 8.4), (x, y - .2, 7.4), .26, 0, 5); r.cyl("w", (x + .3, y, 6.3), (x + .3, y - .2, 7.2), .26, 0, 5)


def totem(r):
    """Old stone robot heads on top of each other."""
    for i, (z, w, glow) in enumerate(((0, 5.4, "*#5dffb0"), (5, 4.6, "*#ffd24d"), (9.6, 3.8, "*#5dffb0"))):
        h = 4.8 - i * .4; r.box("#7f8a78", (0, 0, z + h / 2), (w, w, h), (0, 0, i * 4 - 4), bev=.3)
        for s in LR:
            r.box(glow, (s * w * .24, -w / 2 - .05, z + h * .62), (w * .22, .5, h * .2), bev=0); r.box("#6a7566", (s * (w / 2 + .4), 0, z + h * .5), (1, w * .5, h * .5), bev=0)
        r.box("#566152", (0, -w / 2 - .05, z + h * .25), (w * .56, .5, h * .14), bev=0)
    r.ball(JUNGLE2, (0, 0, 13.6), (2.2, 2.2, .8), n=9, k=5); r.ball(JUNGLE2, (2.2, -1, 4.8), (1.4, 1.6, .6), n=8, k=4)


def jungle_temple(r):
    for i in range(5):
        w = 46 - i * 8; r.box("#8d957c" if i % 2 else "#9ba38a", (0, 0, i * 8 + 3.5), (w, w, 8.4), bev=.5); r.box(JUNGLE2, (0, 0, i * 8 + 7.7), (w + .8, w + .8, .7), bev=0)
    r.box("#8d957c", (0, 0, 45), (13, 13, 9), bev=.4); r.box("#9ba38a", (0, 0, 50.6), (16, 16, 2.4), bev=.3)
    for s in LR:  # steps and a doorway on the two sides that can be seen from the road
        for i in range(10):
            r.box("#b1b89f", (s * (24.5 - i * 2), 0, i * 4 + 1.9), (3, 9, 4), bev=0)
        r.box("*#5dffb0", (s * 6.4, 0, 45), (.6, 4.6, 6.4), bev=0)
    r.gem("*#5dffb0", (0, 0, 57), 3, 9, n=6)
    for x, y, z in ((19, 19, 8), (-19, 19, 8), (15, -15, 16), (-15, -15, 16), (11, 11, 24)):
        r.ball(JUNGLE, (x, y, z + 1), (4, 4, 2.4), n=9, k=5); r.tube(JUNGLE2, [(x * 1.12, y, z), (x * 1.2, y, z - 5), (x * 1.22, y, z - 9)], [.4, .3, .1], 5)


# Swamp
def willow(r):
    m = "#4d4638"; r.tube(m, [(0, 0, 0), (1, 0, 6), (-.4, 0, 12), (.4, 0, 16)], [2, 1.3, 1, .7], 8)
    for p, d in ring_points(5, 1.4):
        r.tube(m, [p + UP * 2, d * 3.4 + UP * .6, d * 4.6 - UP * .4], [.8, .6, .2], 6)
    for c, q in (((.4, 0, 17), 5.4), ((3.4, 1.6, 15.4), 3.6), ((-3.4, -1, 15.8), 3.8)):
        r.ball("#5d7a3a", c, (q, q, q * .5), n=10, k=6)
    for i in range(11):
        t = i * 2.4; q = 3 + i % 3 * 1.1; x, y = cos(t) * q, sin(t) * q; r.tube(MOSS, [(x, y, 15.6), (x * 1.12, y * 1.12, 12), (x * 1.1, y * 1.1, 8.4 - i % 3 * 1.4)], [.5, .45, .1], 5)


def glow_stump(r):
    m = "#5a4a3a"; r.cyl(m, (0, 0, -.3), (.2, 0, 3.6), 2.4, 1.9, 9); r.cyl("#b59a72", (.2, 0, 3.6), (.2, 0, 3.7), 1.5, n=9)
    for p, d in ring_points(4, 2):
        r.tube(m, [p * .8 + UP * 1.2, d * 3.6 + UP * .3, d * 4.4 - UP * .3], [.8, .5, .2], 6)
    for x, y, z, q in ((-2, -1.2, 1.6, 1), (-2.1, .4, 2.6, .8), (1.4, -2, 2.2, .9), (2.2, -.4, 1.2, .7)):
        r.ball("*#7dffcf", (x, y, z), (q, q, q * .4), n=9, k=4)


def slime_pool(r):
    r.ball("#3d4a2c", (0, 0, -.2), (7.4, 6, .9), n=14, k=5); r.cyl("*#8fe04a", (0, 0, 0), (0, 0, .75), 5, n=14)
    for x, y, q in ((1.6, 1, 1.1), (-2, -1.4, .8), (-1, 2.2, .6), (3, -1.6, .6)):
        r.ball("*#c2ff7a", (x, y, .7), q, n=9, k=6)


def swamp_lamp(r):
    m = "#57442f"; r.tube(m, [(0, 0, -.4), (.5, 0, 5), (0, 0, 10)], [.6, .5, .45], 7); r.tube(m, [(0, 0, 9.4), (1.6, 0, 10.6), (3.2, 0, 10)], [.4, .35, .3], 6)
    r.cyl("d", (3.1, 0, 10), (3.1, 0, 9.2), .08, n=5); r.cyl("d", (3.1, 0, 9.2), (3.1, 0, 8.6), .4, 1, 8); r.cyl("*#ffd76b", (3.1, 0, 8.6), (3.1, 0, 6.9), .8, n=8); r.cyl("d", (3.1, 0, 6.9), (3.1, 0, 6.5), 1, n=8)
    r.box(m, (-.2, -.7, 4.6), (3.4, .35, 1.2), (0, 8, 0), bev=0)


def toad_rock(r):
    r.ball("#6f7d5c", (0, 0, 1), (4.4, 3.8, 3), n=12, k=7)
    for s in LR:
        r.ball("#6f7d5c", (s * 1.8, -1.6, 3.6), 1.1, n=10, k=6); r.ball("*#ffe27a", (s * 1.9, -2.2, 3.8), .7, n=9, k=6); r.ball("#7f8f68", (s * 3.6, -1.6, .2), (1.4, 2, 1), n=8, k=5)
    r.box("#4c573e", (0, -3.5, 1.7), (3.8, .5, .3), bev=0); r.ball(MOSS, (.4, 1.2, 3.6), (2, 1.6, .7), n=8, k=4)


def moss_rock(r):
    rocks(r, "#5f6a58", ((0, 0, 4, 3.6), (3.8, 1.2, 2.4, 2), (-3, 2, 2, 1.6))); r.ball(MOSS, (.4, 0, 3.4), (2.6, 2.4, .7), n=9, k=4); r.ball(MOSS, (3.9, 1.2, 1.9), (1.5, 1.4, .5), n=8, k=4)


def swamp_hut(r):
    m = "#6b5138"
    for x in LR:
        for y in LR:
            r.tube(m, [(x * 11, y * 11, -1), (x * 9, y * 9, 12), (x * 8, y * 8, 24)], [1.6, 1.3, 1.2], 7)
    r.box("#7d6145", (0, 0, 24), (26, 26, 2), bev=.2); r.box("#8a6c4c", (0, 0, 33), (17, 17, 17), (0, 0, 4), bev=.3)
    for z, w, h in ((41, 15, 12), (49, 10.5, 10), (56, 6, 9)):
        r.cyl("#5d7a3a", (0, 0, z), (.8, 0, z + h), w, w * .25, 8)
    r.ball(MOSS, (6, -6, 45), (5, 4, 2), n=9, k=5)
    for s in LR:
        r.box("*#ffd76b", (s * 8.7, 2, 34), (.6, 5, 5), (0, 0, 4), bev=0); r.box("d", (s * 9, 2, 34), (.5, .6, 5.4), (0, 0, 4), bev=0)
        r.tube(m, [(s * 12, -12, 24), (s * 12, -12, 31)], .6, 6); r.ball("*#8fe04a", (s * 12, -12, 32), 1.6, n=9, k=6)
    r.tube("#4d4638", [(5, 5, 50), (5.4, 5, 58), (6.4, 5, 62)], [1.8, 1.6, 1.4], 8); r.ball("#8aa889", (8, 5, 67), (3, 3, 2.4), n=9, k=5); r.ball("#8aa889", (11, 6, 72), (4, 4, 3), n=9, k=5)


# Canyon
RED, RED2, RED3 = "#b8532f", "#d9763f", "#eba15c"


def strata(r, x, y, s, h, n, bands=(RED, RED2, RED3)):
    """Rock in coloured layers."""
    for i in range(n):
        q = s * (1 - .09 * i) * (1.07 if i % 2 else 1); r.cyl(bands[i % len(bands)], (x, y, h * i / n - .3), (x + .15 * i, y, h * (i + 1) / n - .3), q, q * .96, 7)


def mesa_rock(r):
    strata(r, 0, 0, 5, 13, 5); strata(r, 5.4, 2, 3, 6, 3); strata(r, -4.6, -2, 2.6, 4, 2)


def balance_rock(r):
    strata(r, 0, 0, 3, 5, 3); r.cyl(RED2, (.4, 0, 4.6), (.6, 0, 7.6), 1.1, 1.5, 7); r.ball(RED3, (.8, 0, 9.8), (4, 3.4, 2.8), n=8, k=5); r.ball(RED, (1, .2, 13), (2.2, 2, 1.5), n=7, k=5)


def mine_cart(r):
    for s in LR:
        r.box("#7d8a91", (s * 2, 0, .3), (.4, 13, .4), bev=0)
        for y in (-1.8, 1.8):
            r.cyl("d", (s * 1.7, y, 1.2), (s * 2.3, y, 1.2), 1, n=12)
    for i in range(6):
        r.box("#7a5230", (0, -5.5 + i * 2.2, .1), (6, .9, .3), bev=0)
    r.box("#5f6b73", (0, 0, 3.2), (4.8, 6.6, 3.4), bev=.2, taper=1.15); r.box("#8d6a3f", (0, 0, 4.9), (5.8, 7.8, .5), bev=0)
    for x, y, h in ((-1, -1.6, 2.6), (1, .4, 3.2), (-.8, 1.8, 2.2), (1.2, -2.2, 1.8)):
        r.gem("*#4fe0ff", (x, y, 5.2), .9, h * 1.5, (x * .2, y * .1, 1), 5)


def dry_bush(r):
    for i in range(10):
        t = i * 2.4; q = 1.2 + i % 3 * .6; r.tube("#a5803f", [(0, 0, 0), (cos(t) * q, sin(t) * q, 1.6), (cos(t) * q * 1.6, sin(t) * q * 1.6, 3.4 - i % 3 * .6)], [.2, .16, .05], 4)


def gold_rock(r):
    rocks(r, RED, ((0, 0, 4, 5), (3.8, 1.6, 2.6, 2.8), (-3, 2, 2.2, 2)))
    for x, y, z, q in ((-1.8, -2.8, 2.6, .8), (.8, -3, 1.4, .6), (1.2, -2, 4, .7), (4, -.6, 1.8, .6)):
        r.ball("*#ffc93d", (x, y, z), q, n=6, k=4)


def canyon_bridge(r):
    """An old railway high over the road."""
    for s in LR:
        for i in range(6):
            q = 10 * (1 - .07 * i) * (1.06 if i % 2 else 1); r.box((RED, RED2, RED3)[i % 3], (s * 53, 0, i * 8 + 3.6), (q * 1.9, q * 2.2, 8.2), (0, 0, i * 5), bev=.8)
    m = "#7a5230"; r.box("#8d6a3f", (0, 0, 49), (112, 13, 1.6), bev=0)
    for s in LR:
        r.box(m, (0, s * 6, 53), (108, .8, .8), bev=0); r.box("#7d8a91", (0, s * 2.6, 50.2), (112, .6, .7), bev=0)
        for i in range(13):
            r.box(m, (-54 + i * 9, s * 6, 51.4), (.8, .8, 4), bev=0)
        r.tube(m, [(-42, s * 4, 33), (-24, s * 4, 45), (0, s * 4, 48), (24, s * 4, 45), (42, s * 4, 33)], [1.5, 1.2, 1, 1.2, 1.5], 6)
    for i in range(19):
        r.box(m, (-54 + i * 6, 0, 49.9), (1.4, 8, .4), bev=0)
    r.box("#5f6b73", (14, 0, 54.4), (10, 6, 5), bev=.3, taper=1.12)
    for x in (10.6, 17.4):
        for s in LR:
            r.cyl("d", (x, s * 2.3, 51.6), (x, s * 3, 51.6), 1.4, n=12)
    for x, h in ((11, 5), (14, 7), (17, 5)):
        r.gem("*#4fe0ff", (x, 0, 57), 1.5, h * 1.4, n=5)


# Mushroom Grove
def shroom(r, x, y, h, q, cap, stem="#efe3ff", dots="*#fff3a8", flat=.6):
    r.tube(stem, [(x, y, -.2), (x + q * .12, y, h * .5), (x, y, h)], [q * .34, q * .22, q * .26], 9); r.ball(cap, (x, y, h), (q, q, q * flat), half=1, n=14); r.cyl("#d8c6ee", (x, y, h - .05), (x, y, h - q * .12), q * .92, q * .3, 14)
    for p, d in ring_points(5, q * .62, .3):
        r.ball(dots, V((x, y, h + q * flat * .72)) + p, (q * .15, q * .15, q * .1), n=8, k=4)


def blue_shroom(r):
    shroom(r, 0, 0, 10, 6, "#4b7bec"); shroom(r, 4.4, 2, 5, 3, "#62a0ff"); shroom(r, -3.6, -2, 3, 2, "#4b7bec")


def pink_shroom(r):
    shroom(r, 0, 0, 7, 5, "#e356b0", flat=.85); shroom(r, -4, 1.4, 4, 2.6, "#ff86cf", flat=.85)


def plain_shroom(r):
    """Small and without glow, for the part where the guard stands."""
    for x, y, h, q in ((0, 0, 3, 2.4), (2.6, 1, 1.8, 1.5), (-2, 1.2, 2.2, 1.4)):
        r.cyl("#cbb9dd", (x, y, -.2), (x, y, h), q * .3, q * .24, 8); r.ball("#8a6bb5", (x, y, h), (q, q, q * .55), half=1, n=12)


def tall_shroom(r):
    for x, y, h, q in ((0, 0, 15, 2.8), (2.6, 1, 11, 2.2), (-2.4, -.8, 8.4, 1.9)):
        r.tube("#efe3ff", [(x * .4, y * .4, -.2), (x * 1.2, y, h * .6), (x, y, h)], [.7, .5, .45], 8); r.cyl("#8b4bd8", (x, y, h - .6), (x, y, h + q * 1.5), q, 0, 12); r.ring("*#62ffd9", (x, y, h - .5), q * .95, .16, n=14, k=4)


def spore_puff(r):
    r.ball("#7a5aa6", (0, 0, 1), (2.8, 2.8, 2.2), n=12, k=7)
    for p, d in ring_points(6, 1.9):
        r.ball("*#b6ff7a", p + UP * 2.2, .5, n=8, k=5)
    for x, y, z, q in ((.6, 0, 5, .5), (-1, .8, 6.6, .4), (.8, -1, 8, .3)):
        r.ball("*#b6ff7a", (x, y, z), q, n=8, k=5)


def shroom_house(r):
    r.cyl("#f2e6cf", (0, 0, -.2), (0, 0, 6.4), 4.2, 3.6, 14); r.ball("#e2483d", (0, 0, 6), (7, 7, 5), half=1, n=16); r.cyl("#d9c7a4", (0, 0, 6), (0, 0, 5.4), 6.4, 4, 16)
    for p, d in ring_points(6, 4.4, .25):
        r.ball("w", p + UP * 9.2, (1, 1, .7), n=8, k=5)
    r.box("#7a4a2a", (0, -3.9, 2), (2.2, .8, 4), bev=.1); r.ball("#ffd24d", (.7, -4.4, 2), .25)
    for s in LR:
        r.ball("*#ffe27a", (s * 2.5, -3, 4), (.9, .6, .9), n=10, k=6)
    r.tube("#8d949c", [(3.6, 1, 9), (3.8, 1, 12)], .7, 7)


def great_shroom(r):
    r.tube("#efe3ff", [(0, 0, -1), (2, 0, 16), (-1, 0, 34), (0, 0, 48)], [12, 7.6, 6, 7], 14); r.ball("#8b4bd8", (0, 0, 46), (29, 29, 20), half=1, n=24, k=10); r.cyl("#d8c6ee", (0, 0, 46), (0, 0, 41), 27.6, 8, 24); r.ring("*#62ffd9", (0, 0, 46), 28.8, .8, n=30, k=5)
    for n, q, z, s in ((8, 21, 59.5, 3.4), (5, 11, 64.6, 3)):
        for p, d in ring_points(n, q, .4):
            r.ball("*#fff3a8", p + UP * z, (s, s, s * .6), n=10, k=6)
    for i in range(4):
        t = i * 1.7; p = V((cos(t), sin(t), 0)); r.ball("#e356b0", p * 8 + UP * (9 + i * 7), (5, 5, 1.6), n=12, k=5)
    for x, y, h, q in ((15, -8, 14, 8), (-14, 9, 18, 9), (-12, -13, 8, 5)):
        shroom(r, x, y, h, q, "#4b7bec")


# Coral Reef
def branch_coral(r, m="#ff6f61", tip="*#ffd1c4"):
    for i in range(7):
        t = i * 2 * pi / 7; d = V((cos(t), sin(t), 0)); h = 7 + i % 3 * 2; a = d * 2.2 + UP * h * .45; b = d * (3.2 + i % 2) + UP * h
        r.tube(m, [(0, 0, -.2), a, b], [1, .8, .5], 6); r.ball(tip, b, .62, n=8, k=5); c = a + V((-d.y, d.x, 0)) * 2 + UP * 3; r.tube(m, [a, c], [.6, .4], 6); r.ball(tip, c, .5, n=8, k=5)


def blue_coral(r):
    branch_coral(r, "#8a5cf0", "*#d9c4ff")


def brain_coral(r):
    r.ball("#ffa63d", (0, 0, .6), (5, 4.6, 4.2), n=16, k=9)
    for z, q in ((1.4, 4.9), (2.8, 4.3), (4, 3.1)):
        r.ring("#e07f22", (0, 0, z), q, .28, n=20, k=4)
    r.ball("#ff8fb8", (5, 1.6, 0), (2.6, 2.6, 2.2), n=12, k=7)


def tube_sponge(r):
    for x, y, h, q in ((0, 0, 11, 1.7), (2.8, 1, 8, 1.4), (-2.6, .6, 8.8, 1.5), (.8, -2.6, 6, 1.3), (-1.6, -2.4, 4.4, 1.1)):
        r.cyl("#ffd23d", (x * .7, y * .7, -.2), (x, y, h), q * .75, q, 10); r.ring("#ffe98a", (x, y, h), q * .85, .34, n=12, k=5); r.cyl("#a8741a", (x, y, h - .1), (x, y, h + .06), q * .72, n=10)


def kelp(r):
    for x, y, h, ph in ((0, 0, 17, 0), (1.8, 1, 13, 1.4), (-1.6, .8, 15, 2.6), (.4, -1.8, 10, 4)):
        pts = [(x + sin(ph + i * 1.1) * .9, y, h * i / 5) for i in range(6)]; r.tube("#2fa36b", pts, [.3, .28, .25, .22, .18, .1], 5)
        for i in range(1, 6):
            leaf(r, "#49c27f", pts[i], (1 if i % 2 else -1, .3, 0), 2.8, .5, .3, .1, .15)


def clam(r):
    for tilt, z, m in ((0, .8, "#c79be8"), (-52, 2, "#b184dc")):
        r.ball(m, (0, 0 if not tilt else 1.4, z), (4.2, 3.4, 1.1), rot=(tilt, 0, 0), n=12, k=6)
    r.ball("#ffb3cf", (0, -.4, 1.5), (3.2, 2.4, .6), n=12, k=5); r.ball("*#ffffff", (0, -.8, 2.6), 1.1, n=12, k=8)


def whale_bones(r):
    """The ribs of a huge whale over the road."""
    for y, w, h in ((-30, 46, 47), (-15, 48.5, 53), (0, 50, 56), (15, 48.5, 53), (30, 46, 47)):
        for s in LR:
            r.tube(BONE, [(s * (w + 1), y - 2, -1), (s * (w + 3), y, h * .35), (s * w * .84, y + 1, h * .72), (s * w * .42, y + 1, h * .95), (0, y, h)], [2.8, 2.6, 2.3, 2.1, 2.2], 7)
        r.ball(BONE, (0, y, h + 1), (4.6, 5, 4), n=10, k=6)
    r.tube(BONE, [(0, -36, 45), (0, -15, 54), (0, 0, 57), (0, 15, 54), (0, 36, 45)], [2, 2.6, 2.8, 2.6, 2], 8)
    for s in LR:
        for y in (-24, 4, 24):
            r.ball("#ff6f61", (s * 52, y + 3, 0), (4, 3.4, 4), n=9, k=6); r.ball("#49c27f", (s * 48, y - 4, 0), (3, 3, 2), n=9, k=5)


# Flat details on the road
def jungle_road(r):
    edges(r, JUNGLE2, 21, 5, 3.4); patches(r, "#8a6a3f", 22, 26, 2, 5); patches(r, "#5f9a45", 23, 18, 1.5, 3.4); patches(r, "#a9ad97", 24, 16, 1.4, 2.6)


def swamp_road(r):
    edges(r, "#4b5a31", 25, 5, 3.6); patches(r, "#5c4c37", 26, 28, 2.4, 6); patches(r, "#7f9a4a", 27, 14, 1.4, 3); rnd = random.Random(28)
    for _ in range(12):
        x, y = rnd.uniform(-30, 30), rnd.uniform(-135, 135); r.ball("#8fb0a0", (x, y, 0), (rnd.uniform(3, 6), rnd.uniform(2, 4), .16), n=10, k=4)


def canyon_road(r):
    edges(r, RED2, 29, 6, 3.6); patches(r, "#c98350", 30, 26, 2, 5); patches(r, "#f0bb80", 31, 20, .6, 1.6)
    for s in LR:  # rails along both sides
        r.box("#8d949c", (s * 33 - 2.2, 0, .12), (.5, 296, .24), bev=0); r.box("#8d949c", (s * 33 + 2.2, 0, .12), (.5, 296, .24), bev=0)
        for i in range(50):
            r.box("#7a5230", (s * 33, -147 + i * 6, .05), (7, 1.5, .12), bev=0)


def mushroom_road(r):
    edges(r, "#7a5aa6", 32, 5, 3.4); patches(r, "#5b4683", 33, 26, 2, 5); patches(r, "*#62ffd9", 34, 26, .4, .9); patches(r, "#a98bd6", 35, 14, 1, 2.4)


def coral_road(r):
    edges(r, "#ffe3a8", 36, 6, 4); patches(r, "#e6c98c", 37, 26, 2, 5); patches(r, "#fff6dd", 38, 22, .5, 1.1); rnd = random.Random(39)
    for i in range(14):
        c = V((rnd.uniform(-31, 31), rnd.uniform(-138, 138), .08)); a = rnd.uniform(0, 6)
        for k in range(5):
            t = a + k * 2 * pi / 5; r.tube(("#ff7a4d", "#ff5f8f")[i % 2], [c, c + V((cos(t), sin(t), 0)) * 2.2], [.8, .15], 5)


def shipwreck(r):
    """The end of the road: an old ship on the sea floor."""
    m, o = "#7a5536", "#936a45"
    for i in range(7):
        z = i * 5; w = 13 + i * 2.2; n = 54 + i * 2.4; r.slab(m if i % 2 else o, [(-n, -w * .7, z), (-n, w * .7, z), (n * .55, w, z), (n, 0, z + 2), (n * .55, -w, z)], 5.2)
    r.box(o, (-44, 0, 40), (26, 36, 14), bev=.6); r.box(m, (-44, 0, 48), (29, 39, 2), bev=.3)
    for s in (-1, 0, 1):
        r.box("*#ffd76b", (-44 + s * 7.6, -18.3, 41), (4, .6, 5), bev=0)
    for x, h in ((-14, 92), (22, 78)):
        r.cyl("#5d4029", (x, 0, 30), (x + 3, 0, h), 2, 1.2, 8); r.cyl("#5d4029", (x - 16 + 2, 0, h * .78), (x + 18, 0, h * .8), 1, n=7); r.slab("#e9dfc4", [(x - 13, -1.6, h * .77), (x + 16, -1.6, h * .79), (x + 13, -1.6, h * .5), (x + 3, -1.6, h * .55), (x - 11, -1.6, h * .47)], .5)
    r.ball("d", (10, -23.6, 16), (7, 2, 5.4), n=9, k=6); r.ball("*#4fe0ff", (10, -24.4, 14), (3, 1.6, 2.4), n=9, k=6)
    for x, q, c in ((-60, 9, "#ff6f61"), (-30, 7, "#8a5cf0"), (36, 8, "#ffa63d"), (62, 9, "#ff6f61"), (50, 6, "#49c27f")):
        r.ball(c, (x, -26, 0), (q, q * .8, q * .8), n=11, k=7)
