"""Scenery of the Lost biomes. Same rules as props.py."""
import random
from math import cos, pi, sin

from mathutils import Vector as V

from props_fantasy import *  # noqa: F403
from props import LEAF2, LR, STONE, UP, edges, patches, ring_points, rocks
from props_fantasy import PEAK, shards
from props_nature import BONE

WOOD, WOOD2, MARBLE, MARBLE2, DEEP, DEEP2, HELL, HELL2 = "#7a5230", "#9b6d42", "#e6dcc3", "#c9bb9b", "#2f5f8f", "#4b86b8", "#3b2226", "#573035"


def skull(r, c, q, eyes="d"):
    c = V(c); r.ball(BONE, c, (q, q, q * .95), n=12, k=8); r.box(BONE, c - V((0, q * .35, q * .85)), (q * 1.1, q * .9, q * .7), bev=q * .12)
    for s in LR:
        r.ball(eyes, c + V((s * q * .4, -q * .82, -q * .05)), (q * .28, q * .25, q * .32), n=8, k=6)
    for k in (-1, 0, 1):
        r.box("d", c + V((k * q * .3, -q * .82, -q * 1)), (q * .07, q * .1, q * .4), bev=0)


# Pirate Cove
def treasure_chest(r):
    r.ball("#f0d596", (0, 0, -.6), (5, 4, 1.4), n=12, k=5); r.box(WOOD, (0, 0, 1.8), (5, 3.2, 2.6), bev=.15); r.cyl(WOOD2, (-2.5, .9, 4), (2.5, .9, 4), 1.6, n=12)
    for x in (-1.7, 1.7):
        r.box("#d8a441", (x, 0, 1.8), (.5, 3.4, 2.7), bev=0); r.ring("#d8a441", (x, .9, 4), 1.55, .22, (1, 0, 0), n=12, k=4)
    r.ball("#ffd84f", (0, -.4, 3.1), (2.2, 1.3, .8), n=10, k=5); r.gem("*#ff4d6a", (-.8, -1, 3.9), .5, 1.3, n=6); r.gem("*#4fe0ff", (.9, -.9, 3.8), .5, 1.3, n=6); r.box("#d8a441", (0, -1.7, 2.6), (.9, .3, 1), bev=0)


def cannon(r):
    r.box(WOOD, (0, 1, 1.4), (2.6, 5, 1.2), bev=.1)
    for s in LR:
        for y in (-.8, 2.6):
            r.cyl(WOOD2, (s * 1.3, y, .9), (s * 1.9, y, .9), .9, n=12)
    r.cyl("#33383f", (0, 3, 2.6), (0, -4.4, 3.8), 1.3, 1, 12); r.ring("#33383f", (0, -4.4, 3.8), 1, .3, (0, -1, .16), n=12, k=5); r.cyl("d", (0, -4.5, 3.82), (0, -4.7, 3.85), .7, n=10)
    for p, d in ring_points(3, .9):
        r.ball("#33383f", V((4, 1.6, .7)) + p, .85, n=9, k=6)
    r.ball("#33383f", (4, 1.6, 2), .85, n=9, k=6)


def rum_barrels(r):
    for x, y, z in ((0, 0, 0), (3.4, .6, 0), (1.7, .2, 4)):
        r.cyl(WOOD2, (x, y, z), (x, y, z + 2), 1.3, 1.65, 12); r.cyl(WOOD2, (x, y, z + 2), (x, y, z + 4), 1.65, 1.3, 12)
        for k in (.8, 3.2):
            r.ring("#5c6874", (x, y, z + k), 1.5, .14, n=12, k=4)


def pirate_flag(r):
    r.cyl(WOOD, (0, 0, 0), (0, 0, 15), .35, n=7); r.box("#1d1f24", (3.4, 0, 12), (6, .25, 4.4), bev=0); skull(r, (3.4, -.1, 12.4), .95); r.cyl(BONE, (2, -.4, 10.6), (4.8, -.4, 11.2), .18, n=5); r.cyl(BONE, (2, -.4, 11.2), (4.8, -.4, 10.6), .18, n=5)


def sand_rock(r):
    rocks(r, "#a08d72", ((0, 0, 4.2, 4.4), (4, 1.4, 2.6, 2.4), (-3.2, 2, 2.2, 1.8))); r.ball("#f0d596", (0, 0, -.8), (6, 5, 1.4), n=12, k=5)


def beach_grass(r):
    for i in range(10):
        t = i * 2.4; q = .4 + i * .16; r.tube("#8fb04e", [(cos(t) * q, sin(t) * q, -.1), (cos(t) * q * 1.5, sin(t) * q * 1.5, 2.2), (cos(t) * q * 2.6, sin(t) * q * 2.6, 3.4)], [.16, .13, .03], 4)


def skull_rock(r):
    rocks(r, "#8d8272", ((0, 0, 26, 12), (22, 12, 13, 10), (-22, -10, 14, 12), (16, -18, 10, 8), (-14, 20, 11, 9)))
    r.ball("#a39785", (0, 0, 36), (23, 22, 22), n=16, k=10); r.box("#a39785", (9, 0, 16), (24, 26, 16), bev=3)
    for s in LR:  # it looks at the road, towards +x
        r.ball("d", (18.6, s * 8.4, 36), (5, 5, 6), n=12, k=8); r.ball("*#63ff9c", (21, s * 8.4, 35.4), (2, 2, 2.4), n=9, k=6)
    r.slab("d", [(22.8, 0, 31), (21.8, 3, 25.6), (21.8, -3, 25.6)], 2)
    for k in range(5):
        r.box("#efe6d0", (21, -9 + k * 4.5, 17), (2.6, 3.4, 6), bev=.5)
    r.cyl(WOOD, (0, 0, 56), (0, 0, 80), .9, n=7); r.box("#1d1f24", (0, 8, 74), (.5, 16, 10), bev=0); r.ball("w", (.5, 8, 75), (.6, 2.6, 2.6), n=10, k=6)


# Ancient Ruins
def ruin_column(r):
    r.box(MARBLE2, (0, 0, .7), (5, 5, 1.4), bev=.15); r.cyl(MARBLE, (0, 0, 1.4), (0, 0, 12), 1.7, 1.5, 12)
    for z in (1.8, 11.6):
        r.ring(MARBLE2, (0, 0, z), 1.7, .3, n=14, k=5)
    r.box(MARBLE2, (0, 0, 12.7), (4.6, 4.6, 1.4), bev=.15); r.ball(LEAF2, (1.2, -1, 13.4), (1.6, 1.4, .5), n=8, k=4); r.tube(LEAF2, [(1.9, -1.6, 13.2), (2, -1.5, 9.6), (1.6, -1, 6)], [.3, .25, .08], 5)


def broken_statue(r):
    """Half of a stone robot."""
    r.box(MARBLE2, (0, 0, 1), (6, 5, 2), bev=.2)
    for s in LR:
        r.cyl(MARBLE, (s * 1.3, 0, 2), (s * 1.2, 0, 5), .9, 1, 9); r.cyl(MARBLE, (s * 2.8, 0, 9), (s * 3.6, -.6, 6.4 if s > 0 else 8), .7, n=8)
    r.box(MARBLE, (0, 0, 7.4), (4.8, 3.2, 5), bev=.4); r.box("*#ffd24d", (0, -1.7, 7.6), (1.4, .3, 1.4), (0, 45, 0), bev=0)
    r.box(MARBLE, (4.6, -2.6, 1.3), (3, 2.8, 2.6), (10, 24, 30), bev=.3); r.box("d", (4.2, -4, 1.7), (1.8, .4, .6), (10, 24, 30), bev=0)


def ruin_arch(r):
    for s in LR:
        for i in range(4):
            r.box((MARBLE, MARBLE2)[i % 2], (s * 3.4, 0, 1.2 + i * 2.3), (2.4, 2.8, 2.3), (0, 0, i * 5 * s), bev=.15)
    for x, z, t in ((-2.6, 10.8, -35), (0, 11.8, 0), (2.6, 10.8, 35)):
        r.box(MARBLE, (x, 0, z), (2.7, 2.8, 2), (0, t, 0), bev=.15)
    r.ball(LEAF2, (-3.4, -.6, 9.6), (1.6, 1.5, .8), n=8, k=4)


def glyph_stone(r):
    r.box("#b3a587", (0, 0, 3.6), (4.6, 1.8, 7.4), (4, -3, 0), bev=.25, taper=.85)
    for z, x, w in ((6, 0, 1.8), (4.8, -.6, 1), (4.8, .9, .8), (3.6, 0, 2.2), (2.4, .5, 1.2)):
        r.box("*#ffd24d", (x, -1.1, z), (w, .5, .4), (4, -3, 0), bev=0)


def ruin_blocks(r):
    r.box(MARBLE, (0, 0, 1.2), (4, 3, 2.4), (0, 0, 12), bev=.15); r.box(MARBLE2, (3.8, 1, .9), (2.6, 2.6, 1.8), (0, 0, -20), bev=.15); r.box(MARBLE2, (.4, .2, 3.2), (2.6, 2.2, 1.6), (0, 0, 34), bev=.15)
    r.cyl(MARBLE, (-4.4, -1.4, 1.2), (-1.8, -2.8, 1.2), 1.2, n=10)


def fallen_giant(r):
    """A huge stone robot that still stands guard."""
    r.box(MARBLE2, (0, 0, 4), (34, 34, 10), bev=.6)
    for s in LR:
        r.cyl(MARBLE, (0, s * 6, 9), (0, s * 6, 28), 5, 4.4, 12); r.box(MARBLE2, (3, s * 6, 11), (14, 9, 5), bev=.6); r.ball(MARBLE2, (0, s * 15.4, 51), (5.4, 5, 5.4), n=12, k=8)
    r.box(MARBLE, (0, 0, 42), (17, 25, 27), bev=1.4, taper=1.12); r.cyl("*#ffd24d", (8.6, 0, 44), (9.8, 0, 44), 5, n=20); r.ring(MARBLE2, (9.4, 0, 44), 5.6, 1, (1, 0, 0), n=20, k=6)
    r.cyl(MARBLE, (0, -15.6, 49), (4, -17.6, 28), 3.4, 2.8, 10); r.ball(MARBLE2, (5, -18, 25), 4, n=11, k=7); r.cyl(MARBLE, (0, 15.6, 49), (6, 18, 38), 3.4, 3, 10)  # one arm broke off
    r.box(MARBLE, (0, 0, 64), (15, 16, 14), bev=1.6); r.box("d", (7.5, 0, 65.4), (1, 12, 4), bev=0)
    for s in LR:
        r.ball("*#ffd24d", (8, s * 3.4, 65.4), (.8, 1.5, 1.5), n=9, k=6)
    r.ball(LEAF2, (-2, 4, 71), (7, 6, 1.8), n=10, k=5); r.ball(LEAF2, (2, 14, 56.4), (5, 4, 1.6), n=9, k=5); r.cyl(MARBLE2, (0, 0, 71), (1, 0, 80), .9, .5, 7)


# Frozen Deep
def ice_spire(r):
    shards(r, "#9ed8f5", ((0, 0, 0, 0, 16, 2), (2, .6, .25, .1, 11, 1.5), (-2, .2, -.3, .1, 9, 1.4)), DEEP); r.ball("w", (0, 0, -.3), (4, 3.6, 1.2), n=11, k=5)


def frozen_bot(r):
    """A robot caught in a block of ice."""
    r.box("#8fd0f2", (0, 0, 4.6), (7, 5.4, 9.4), (0, 0, 8), bev=.8, taper=.88); r.box("#c9eefc", (-1.6, -2.75, 6.4), (1, .3, 4.4), (0, 14, 8), bev=0)
    r.box("#6c7884", (.2, -2.6, 6.6), (2.8, .7, 2), (0, 0, 8), bev=.2); r.box("#6c7884", (.4, -2.75, 3.4), (3.4, .6, 3), (0, 0, 8), bev=.2)
    for s in LR:
        r.ball("*#ff5a4d", (.2 + s * .7, -3, 6.7), (.45, .3, .45), n=8, k=5)
    r.ball("w", (0, 0, -.2), (5, 4.2, 1), n=11, k=5); r.ball("w", (0, 0, 9.2), (3.2, 2.5, .7), n=10, k=5)


def glow_kelp(r):
    for x, y, h, ph in ((0, 0, 14, 0), (1.8, .8, 10, 1.6), (-1.6, 1, 12, 3)):
        pts = [(x + sin(ph + i * 1.1) * .8, y, h * i / 5) for i in range(6)]; r.tube("#2a6f7d", pts, [.32, .3, .26, .22, .18, .1], 5)
        for p in pts[1:]:
            r.ball("*#5dffe0", (p[0] + .5, p[1], p[2]), .42, n=7, k=5)


def angler(r):
    """A fish with its own lamp."""
    r.ball(DEEP, (0, 0, 5), (2.4, 3.4, 2.3), n=12, k=8); r.ball("#1b2b40", (0, -2.6, 4.4), (1.8, 1.1, 1), n=10, k=6); r.slab(DEEP2, [(0, 2.8, 5), (0, 5.6, 7.2), (0, 4.8, 5), (0, 5.6, 2.8)], .4)
    for s in LR:
        r.ball("w", (s * 1.5, -1.9, 6), .6, n=8, k=6); r.ball("d", (s * 1.65, -2.4, 6), .3, n=7, k=5); r.slab(DEEP2, [(s * 2.2, 0, 5), (s * 4, 1.2, 5.6), (s * 3.6, 1.6, 4)], .3)
        for k in range(2):
            r.cyl("w", (s * (.4 + k * .7), -3.5 + k * .3, 4.9), (s * (.4 + k * .7), -3.6 + k * .3, 4), .2, 0, 4)
    r.tube(DEEP2, [(0, -.6, 7.2), (0, -2.4, 9.4), (0, -4.4, 8.6)], [.25, .2, .12], 5); r.ball("*#b8ffe9", (0, -4.6, 8.2), .7, n=9, k=6); r.cyl(DEEP2, (0, 0, 0), (0, 0, 3), .3, n=5)


def deep_rock(r):
    rocks(r, "#35577a", ((0, 0, 4.6, 5), (4.2, 1.6, 2.8, 2.8), (-3.6, 2, 2.4, 2))); r.ball("w", (.5, 0, 4.9), (2.4, 2.2, .5), n=9, k=4)


def ice_chunk(r):
    for x, y, z, w, t in ((0, 0, 1.4, 3.2, 14), (3, 1.2, 1, 2.2, 40), (-2.4, 1.6, .8, 1.8, -20)):
        r.box("#a9dcf2", (x, y, z), (w, w * .9, w * .9), (8, 6, t), bev=.2)


def ice_palace(r):
    """The end of the road: a palace in the ice."""
    r.ball("w", (0, 4, -4), (84, 44, 14), n=20, k=8); r.box("#a9dcf2", (0, 8, 22), (64, 34, 40), bev=1); r.box("#c9eefc", (0, -7, 14), (28, 10, 28), bev=1); r.box("*#6fe8ff", (0, -12.2, 10), (13, 1, 18), bev=0); r.cyl("*#6fe8ff", (0, -11.7, 19), (0, -12.7, 19), 6.5, n=18)
    for x, y, h, q in ((0, 12, 108, 13), (-30, 4, 74, 9), (30, 4, 74, 9), (-50, 12, 52, 8), (50, 12, 52, 8)):
        r.cyl("#b9e6f8", (x, y, -2), (x, y, h * .66), q, q * .86, 10); r.cyl("#e6f8ff", (x, y, h * .66), (x, y, h * .7), q * 1.15, n=10); r.cyl("*#6fe8ff", (x, y, h * .7), (x, y, h), q * .95, 0, 10)
        for z in (.3, .5):
            r.box("*#d8fbff", (x, y - q * .9, h * z), (q * .4, 1, h * .07), bev=0)
    for s in LR:
        for x, h, l in ((68, 46, .16), (78, 28, .3), (60, 24, -.1)):
            d = V((s * l, 0, 1)).normalized(); a = V((s * x, -8, -2)); r.cyl("#9ed8f5", a, a + d * h * .7, 5, 5.6, 6); r.cyl("*#6fe8ff", a + d * h * .7, a + d * h, 5.6, 0, 6)


# Toxic Wasteland
def toxic_barrel(r):
    for x, y in ((0, 0), (3.6, .8)):
        r.cyl("#4b5a3a", (x, y, 0), (x, y, 4.8), 1.6, n=14); r.cyl("*#b6ff3d", (x, y, 2), (x, y, 2.9), 1.68, n=14); r.ring("#33402a", (x, y, 4.7), 1.5, .2, n=14, k=4)
    r.cyl("#4b5a3a", (-4.6, -2, 1.5), (-1.2, -3.2, 1.5), 1.55, n=14); r.ball("*#b6ff3d", (-5.8, -1.6, 0), (3.2, 2.4, .6), n=12, k=4)


def mutant_tree(r):
    m = "#4f4a3a"; r.tube(m, [(0, 0, 0), (1.6, 0, 5), (-.6, 0, 10), (1, 0, 14)], [1.7, 1.2, .9, .3], 7)
    for a, b, c in (((.8, 0, 7), (4.6, .6, 9), (5.4, .8, 12)), ((-.4, 0, 10), (-4, -.5, 11.4), (-5, -.6, 14))):
        r.tube(m, [a, b, c], [.7, .5, .2], 6)
    for c, q in (((1, 0, 14.6), 2), ((5.4, .8, 12.6), 1.7), ((-5, -.6, 14.6), 1.6), ((1.5, -1.2, 5), .8)):
        r.ball("*#b6ff3d", c, q, n=9, k=6)


def gas_sign(r):
    r.cyl("#6b7480", (0, 0, 0), (0, 0, 8), .35, n=7); r.box("#f5c431", (0, -.2, 8.6), (5.2, .4, 5.2), (0, 45, 0), bev=.1); r.ball("d", (0, -.5, 8.8), (.7, .3, .7), n=9, k=5)
    for i in range(3):
        t = pi / 2 + i * 2 * pi / 3; a = V((cos(t), 0, sin(t))); s = V((-a.z, 0, a.x)); c = V((0, -.55, 8.8)); r.slab("d", [c + a * .95 + s * .4, c + a * 2.1 + s * .95, c + a * 2.1 - s * .95, c + a * .95 - s * .4], .2)


def acid_pipe(r):
    r.cyl("#6b7480", (0, 4, 3), (0, -1, 3), 2.2, n=14); r.ring("#8a94a0", (0, -1, 3), 2.2, .4, (0, 1, 0), n=14, k=5); r.box("#8a8f7a", (0, 4, 2.6), (7, 2.4, 6), bev=.3)
    r.tube("*#b6ff3d", [(0, -.6, 2.4), (0, -2, 1.8), (0, -2.6, 0)], [1.5, 1.3, 1.7], 8); r.ball("*#b6ff3d", (0, -3.6, 0), (4, 2.6, .6), n=12, k=4); r.ball("*#e0ff9a", (1.4, -4, .5), .6, n=8, k=5)


def gas_mask(r):
    """A lost gas mask, as big as a car."""
    r.ball("#4f5b4a", (0, 0, 2.6), (3.2, 2.8, 3), n=12, k=8)
    for s in LR:
        r.cyl("#33382f", (s * 1.4, -2, 3.4), (s * 1.6, -2.9, 3.5), 1.15, n=12); r.cyl("*#ffe14a", (s * 1.6, -2.9, 3.5), (s * 1.63, -3, 3.5), .85, n=12)
    r.cyl("#33382f", (0, -2.2, 1.6), (0, -4.2, 1), 1.2, 1.4, 12); r.ball("#6b5f45", (0, 1, -.6), (5, 4.4, 1.8), n=12, k=5)


def dead_rock(r):
    rocks(r, "#5f5a44", ((0, 0, 4.4, 4), (4, 1.4, 2.8, 2.4), (-3.4, 2, 2.4, 1.6)))


def cracked_slab(r):
    r.box("#7d7a68", (0, 0, .8), (6, 4, .9), (10, 4, 10), bev=0); r.box("#8d8a77", (3.8, 1.4, .9), (3.4, 4, .9), (-8, 18, 30), bev=0); r.box("#7d7a68", (-3, 2.2, .7), (3, 3, .8), (6, -16, -14), bev=0)


def toxic_tank(r):
    for x in LR:
        for y in LR:
            r.cyl("#6b7480", (x * 14, y * 14, -1), (x * 10, y * 10, 26), 1.8, n=8)
    r.cyl("#7d8a6a", (0, 0, 26), (0, 0, 58), 20, n=22); r.ball("#68755a", (0, 0, 58), (20, 20, 9), half=1, n=22, k=8); r.ball("#68755a", (0, 0, 26), (20, 20, 7), half=-1, n=22, k=6)
    for z in (30, 42, 54):
        r.ring("#4b5a3a", (0, 0, z), 20.2, .9, n=26, k=5)
    for s in LR:  # seen from the road on either side
        r.box("#f5c431", (s * 20, 0, 43), (1, 14, 14), (45, 0, 0), bev=0); r.ball("d", (s * 20.6, 0, 43), (.8, 2.4, 2.4), n=10, k=6)
        for i in range(3):
            t = pi / 2 + i * 2 * pi / 3; r.ball("d", (s * 20.6, cos(t) * 4.6, 43 + sin(t) * 4.6), (.7, 2, 2), n=9, k=5)
        r.tube("*#b6ff3d", [(s * 20, 11, 34), (s * 21.4, 11, 26), (s * 20, 11.4, 12), (s * 20.6, 11, -1)], [2.4, 2, 1.6, 3.4], 8)
    r.cyl("*#b6ff3d", (0, 0, -.6), (0, 0, .6), 27, n=22); r.cyl("#6b7480", (6, 6, 62), (6, 6, 74), 2.4, n=9)
    for x, z, q in ((6, 80, 6), (10, 89, 8), (4, 99, 9)):
        r.ball("#b9c98a", (x, 6, z), (q, q, q * .75), n=10, k=6)


# Underworld
def soul_flame(r):
    r.cyl(HELL2, (0, 0, 0), (0, 0, 1.6), 2, 1.4, 8); r.cyl(HELL2, (0, 0, 1.6), (0, 0, 5), .8, n=7); r.cyl("#241518", (0, 0, 5), (0, 0, 6.4), 1, 2.1, 9)
    for x, y, h, q, m in ((0, 0, 5, 1.5, "*#4da6ff"), (.8, .3, 3.2, .9, "*#8fd0ff"), (-.8, -.2, 3.6, .9, "*#8fd0ff")):
        r.cyl(m, (x, y, 6.2), (x * 1.1, y, 6.2 + h), q, 0, 7)


def skull_pile(r):
    for x, y, z, q in ((0, 0, 1.5, 1.7), (3, .4, 1.3, 1.4), (-2.8, .6, 1.3, 1.4), (.4, 2.4, 1.3, 1.4), (1.4, .6, 3.6, 1.4), (-1.2, .6, 3.4, 1.2)):
        skull(r, (x, y, z), q, "*#ff5a2e")


def hell_spike(r):
    for x, y, h, q, l in ((0, 0, 15, 2.6, .1), (3.6, 1, 10, 2, .24), (-3.4, 1.2, 11, 2.1, -.2), (.6, -2.8, 6, 1.6, 0)):
        r.tube(HELL2, [(x, y, -.3), (x + l * h * .3, y, h * .5), (x + l * h, y, h)], [q, q * .7, 0], 6)
    r.ring("*#ff3b1f", (0, 0, .2), 5, .35, n=14, k=4)


def chain_post(r):
    r.cyl(HELL, (0, 0, -.2), (0, 0, 10), 1.3, 1, 8); r.cyl(HELL2, (0, 0, 10), (0, 0, 12), 1.5, 0, 6); r.ring("#8a7f86", (0, -1.2, 8), .8, .2, (0, 1, 0), n=10, k=4)
    for i in range(6):
        r.ring("#8a7f86", (.1 * (i % 2), -1.3 - i * .1, 7 - i * 1.15), .62, .18, (1, 0, 0) if i % 2 else (0, 1, 0), n=8, k=4)


def soul_lantern(r):
    r.tube("#241518", [(0, 0, 0), (0, 0, 9), (1.2, 0, 11), (3, 0, 10.6)], .35, 6); r.cyl("#241518", (3, 0, 10.4), (3, 0, 9.4), .2, .9, 6); r.ball("*#4da6ff", (3, 0, 8.3), (.9, .9, 1.1), n=9, k=6); r.cyl("#241518", (3, 0, 7.2), (3, 0, 6.9), 1, n=6)


def hell_rock(r):
    rocks(r, HELL, ((0, 0, 4.6, 5.4), (4.2, 1.6, 2.8, 3), (-3.6, 2, 2.4, 2.2)))


def old_bones(r):
    for a, c in (((-3, 0, .5), (3, 1.4, .6)), ((-1, 3, .5), (2, -2.4, .6))):
        a, c = V(a), V(c); r.cyl(BONE, a, c, .35, n=6)
        for e in (a, c):
            r.ball(BONE, e + V((.2, .3, 0)), .5, n=7, k=5); r.ball(BONE, e - V((.2, .3, 0)), .5, n=7, k=5)


def hell_gate(r):
    """A gate over the road, with horns and a burning eye."""
    for s in LR:
        r.tube(HELL, [(s * 52, 0, -1), (s * 50, 0, 20), (s * 51, 0, 44)], [8, 6, 5.4], 8); r.tube(HELL2, [(s * 46, 0, 48), (s * 56, 0, 62), (s * 48, 0, 82)], [5, 3.6, .2], 8)
        for z in (10, 22, 34):
            r.ring("*#ff3b1f", (s * 50.6, 0, z), 6.6, .6, n=14, k=4)
        for y in (-8, 8):
            r.cyl(HELL2, (s * 53, y, -1), (s * 53, y, 14), 3.4, 0, 6)
    r.tube(HELL, [(-51, 0, 46), (-28, 0, 54), (0, 0, 57), (28, 0, 54), (51, 0, 46)], [6, 5, 5.4, 5, 6], 8); r.ball(HELL2, (0, 0, 58), (12, 6, 9), n=14, k=8)
    for y in LR:
        r.ball("*#ffb02e", (0, y * 4.4, 58), (7, 2.4, 5.4), n=14, k=8); r.ball("d", (0, y * 6.4, 58), (1.6, 1, 4.4), n=9, k=6)
    for i in range(8):
        x = -28 + i * 8; r.cyl(HELL2, (x, 0, 52 - abs(x) * .06), (x, 0, 46 - abs(x) * .06), 1.6, 0, 6)


# Flat details on the road
def pirate_road(r):
    edges(r, "#f7e6b4", 71, 6, 4); patches(r, "#dcbc7a", 72, 26, 2, 5); patches(r, "#ffd84f", 73, 16, .4, .8); rnd = random.Random(74)
    for i in range(16):  # a dotted line to a red cross, as on a treasure map
        r.box("#c9473d", (sin(i * .7) * 14, -120 + i * 17, .05), (1.2, 6, .12), (0, 0, -cos(i * .7) * 28), bev=0)
    for s in LR:
        r.box("#c9473d", (sin(16 * .7) * 14, 158 - 10, .06), (2, 4, .12), (0, 0, s * 45), bev=0)


def ruins_road(r):
    edges(r, "#a9a074", 75, 6, 3); rnd = random.Random(76)
    for i in range(20):
        for k in range(6):
            if rnd.random() < .62:
                r.box(rnd.choice(("#d8ccaa", "#c6b995", "#e0d6ba")), (-33 + k * 13.2, -142 + i * 15, .03), (12.4, 14, .1), bev=0)
    patches(r, LEAF2, 77, 18, 1, 2.6)


def deep_road(r):
    edges(r, "w", 78, 6, 3.6); patches(r, "#3f78a8", 79, 24, 2, 5.5); patches(r, "#bfe9fa", 80, 14, 1, 3); rnd = random.Random(81)
    for _ in range(14):
        x, y, a = rnd.uniform(-28, 28), rnd.uniform(-135, 135), rnd.uniform(0, 2 * pi); pts = [V((x, y, .02))]
        for _ in range(4):
            a += rnd.uniform(-.8, .8); pts.append(pts[-1] + V((cos(a), sin(a), 0)) * rnd.uniform(2, 4))
        r.tube("#d8f6ff", pts, [.05, .25, .3, .2, .05], 4)


def toxic_road(r):
    edges(r, "#5f5a3c", 82, 5.5, 3.4); patches(r, "#6b6648", 83, 26, 2, 5); patches(r, "*#b6ff3d", 84, 9, 1.2, 3); patches(r, "#3f3c2c", 85, 16, 1, 3)


def under_road(r):
    edges(r, HELL2, 86, 5.5, 3.4); patches(r, "#4a2c31", 87, 24, 2, 5); patches(r, BONE, 88, 14, .4, .9); rnd = random.Random(89)
    for _ in range(18):
        x, y, a = rnd.uniform(-28, 28), rnd.uniform(-135, 135), rnd.uniform(0, 2 * pi); pts = [V((x, y, .02))]
        for _ in range(4):
            a += rnd.uniform(-.8, .8); pts.append(pts[-1] + V((cos(a), sin(a), 0)) * rnd.uniform(2, 4))
        r.tube("*#ff3b1f", pts, [.05, .3, .38, .26, .05], 4)
