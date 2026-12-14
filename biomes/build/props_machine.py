"""Scenery of World 3, Machine. Same rules as props.py."""
import random
from math import cos, pi, sin

from mathutils import Vector as V

from props_nature import *  # noqa: F403
from props import LR, UP, cog, edges, patches, ring_points, rocks

RUST, RUST2, STEEL, STEEL2, BRASS, COPPER, RUBBER, YELLOW = "#a4562c", "#c9793f", "#8793a0", "#5c6874", "#d8a441", "#b9693a", "#26292e", "#f5c431"


def tire(r, c, q=2, ax=(0, 0, 1)):
    r.ring(RUBBER, c, q * .72, q * .34, ax, n=14, k=6)


# Junkyard
def scrap_pile(r):
    rocks(r, RUST, ((0, 0, 5.4, 3.4), (3.6, 1.6, 3.4, 2.2), (-3.4, -1, 3.4, 2.6)))
    for c, s, t, m in (((0, 0, 4), (4, 3, 2.4), (14, 22, 30), STEEL), ((2.6, -2, 2.8), (3, 3, 1), (40, 10, 10), RUST2), ((-2.6, 1, 3.6), (3.4, 1, 3), (10, 30, 70), STEEL2), ((-3, -3, 1.6), (2.4, 2.4, 2.4), (20, 40, 10), YELLOW)):
        r.box(m, c, s, t, bev=.1)
    cog(r, BRASS, (3, 1, 4.6), (.5, -.6, .6), 2, .8, 8); r.tube(STEEL, [(-1, 1, 4), (-1.4, 1.6, 7.4), (.4, 2, 8.6)], .4, 6); tire(r, (4.6, -2.6, 1), 1.8, (.5, -.4, .7))


def car_cube(r):
    """Crushed cars, stacked."""
    for i, (m, t) in enumerate((("#c9473d", 6), ("#3f7fc4", -8), ("#e0b23a", 12))):
        z = i * 3.2; r.box(m, (0, 0, z + 1.5), (7.4, 5, 2.8), (0, 2, t), bev=.35); r.box("d", (0, -.1, z + 1.9), (5, 5.2, .8), (0, 2, t), bev=0)
        for s in LR:
            r.cyl(RUBBER, (s * 2.4, -2.7, z + .9), (s * 2.4, -2.2, z + .9), .9, n=10)
    r.ball("*#ffe9a0", (2.7, -2.75, 2), .4)


def tire_stack(r):
    for i in range(4):
        tire(r, (.2 * (i % 2), 0, .7 + i * 1.35), 2.4)
    for i in range(2):
        tire(r, (4.2, 1, .7 + i * 1.35), 2.1)
    tire(r, (-3.4, -1, 1.9), 2.1, (.9, .2, .3))


def ooze_barrel(r):
    for x, y, t in ((0, 0, 0), (3.4, 1.2, 0), (1.6, 3, 0)):
        r.cyl(YELLOW, (x, y, 0), (x, y, 4.6), 1.5, n=14); r.ring(STEEL2, (x, y, 1.5), 1.5, .16, n=14, k=4); r.ring(STEEL2, (x, y, 3.1), 1.5, .16, n=14, k=4); r.cyl("d", (x, y, 4.6), (x, y, 4.7), 1.3, n=14)
    r.cyl(YELLOW, (-4, -1.6, 1.5), (-.6, -3.4, 1.5), 1.5, n=14); r.ball("*#8dff4a", (-5, -1.2, 0), (3, 2.4, .6), n=12, k=4); r.ball("*#c8ff8a", (-5.4, -1, .4), .6, n=8, k=5)


def dead_arm(r):
    """A robot arm that gave up."""
    r.cyl(STEEL2, (0, 0, -.2), (0, 0, 1.6), 3, 2.6, 12); r.ball(YELLOW, (0, 0, 2.4), 1.8, n=10, k=7); r.cyl(YELLOW, (0, 0, 2.4), (2.4, 0, 9.4), 1, .9, 9); r.ball(STEEL2, (2.4, 0, 9.4), 1.4, n=10, k=7)
    r.cyl(YELLOW, (2.4, 0, 9.4), (8, 0, 5.4), .8, .7, 9); r.ball(STEEL2, (8, 0, 5.4), 1, n=9, k=6)
    for s in LR:
        r.tube(STEEL, [(8, s * .4, 5.2), (9, s * 1.6, 3.8), (8.6, s * .8, 2.2)], [.5, .45, .15], 6)
    r.ball("*#ff5a4d", (2.4, -1.3, 9.6), .5)


def scrap_crane(r):
    for x in LR:
        for y in LR:
            r.tube(YELLOW, [(x * 8, y * 8, -1), (x * 3.4, y * 3.4, 52)], 1.1, 6)
    for i in range(6):
        z = 4 + i * 8; q = 8 - 4.6 * z / 52
        for a, b in (((-q, -q), (q, -q)), ((q, -q), (q, q)), ((q, q), (-q, q)), ((-q, q), (-q, -q))):
            r.cyl(YELLOW, (*a, z), (*b, z + 7), .5, n=5)
    r.box(STEEL2, (0, 0, 54), (11, 11, 5), bev=.4); r.box("*#ffe9a0", (5.7, -1.5, 54.6), (.4, 5, 2.6), bev=0)
    for s in LR:
        r.box(YELLOW, (-6, s * 2.4, 60), (68, 1, 1.2), bev=0)
    for i in range(12):
        r.cyl(YELLOW, (-38 + i * 5.6, -2.4, 60), (-35.2 + i * 5.6, 2.4, 60), .4, n=5)
    r.box("#6d6a63", (24, 0, 57), (9, 8, 8), bev=.4); r.cyl("d", (-32, 0, 60), (-32, 0, 33), .3, n=5); r.cyl("#c9473d", (-32, 0, 33), (-32, 0, 29), 6.6, n=18); r.cyl(STEEL, (-32, 0, 29), (-32, 0, 27.6), 6, n=18)
    for c, t, m in (((-33, 1, 25.6), (20, 10, 30), RUST2), ((-29.6, -1, 25), (50, 20, 0), STEEL2)):
        r.box(m, c, (5, 4, 3.6), t, bev=.2)
    rocks(r, RUST, ((14, 12, 12, 10), (-14, 10, 10, 8), (12, -14, 9, 7))); r.ball("*#ff5a4d", (0, 0, 62.4), 1.2, n=8, k=6)


# Clockwork Town
def brass_lamp(r):
    r.cyl(COPPER, (0, 0, 0), (0, 0, 1.4), 1.5, 1, 10); r.cyl(BRASS, (0, 0, 1.4), (0, 0, 11), .4, n=8); cog(r, BRASS, (0, 0, 8.6), (0, 1, 0), 1.3, .5, 8)
    r.cyl(COPPER, (0, 0, 11), (0, 0, 11.7), .6, 1.4, 8); r.cyl("*#ffd98a", (0, 0, 11.7), (0, 0, 14.2), 1.1, 1.3, 8); r.cyl(COPPER, (0, 0, 14.2), (0, 0, 16), 1.8, .2, 8)


def gear_stack(r):
    cog(r, COPPER, (0, 0, 4.6), (0, 1, .05), 4, 1.2, 10); cog(r, BRASS, (4.6, -.8, 2.7), (0, 1, 0), 2.3, 1, 8); cog(r, STEEL, (-4.4, -.6, 2.2), (.1, 1, 0), 1.9, 1, 8)


def clock_house(r):
    r.box("#e9d3a8", (0, 0, 4.6), (8, 7, 9.4), bev=.2); r.box("#7a4a2a", (0, 0, 4.6), (8.4, 1, 9.4), bev=0)
    for s in LR:
        r.slab("#a6402f", [(0, -4.4, 13.8), (0, 4.4, 13.8), (s * 5.4, 4.4, 8.6), (s * 5.4, -4.4, 8.6)], .7); r.box("*#ffd98a", (s * 2.4, -3.6, 3.4), (1.6, .3, 2.2), bev=0)
    r.cyl("w", (0, -3.6, 8), (0, -4.1, 8), 2, n=16); r.ring(BRASS, (0, -4.1, 8), 2, .25, (0, 1, 0), n=16, k=5); r.box("d", (0, -4.3, 8.6), (.3, .2, 1.4), bev=0); r.box("d", (.5, -4.3, 8), (1.1, .2, .3), bev=0)
    r.box("#7a4a2a", (0, -3.6, 1.6), (1.8, .4, 3.2), bev=0); r.cyl(COPPER, (2.6, 1.6, 10), (2.6, 1.6, 15), .8, n=8); r.cyl(BRASS, (2.6, 1.6, 15), (2.6, 1.6, 15.6), 1.1, n=8)


def key_statue(r):
    r.box("#8d949c", (0, 0, 1), (5, 5, 2), bev=.2); r.box("#a5adb5", (0, 0, 2.6), (3.6, 3.6, 1.2), bev=.2); r.cyl(BRASS, (0, 0, 3), (0, 0, 10), .7, n=9)
    for s in LR:
        r.ring(BRASS, (s * 2.1, 0, 12), 1.7, .6, (0, 1, 0), n=14, k=6)
    r.ball(COPPER, (0, 0, 11), 1.2, n=9, k=6)


def steam_pipes(r):
    for x, h, m in ((-2.6, 7, COPPER), (0, 10, BRASS), (2.6, 5.6, COPPER)):
        r.tube(m, [(x, 0, -.2), (x, 0, h - 1.4), (x, -.5, h - .3), (x, -1.8, h)], .85, 8); r.ring(STEEL2, (x, 0, 1.4), .95, .25, n=10, k=5)
    r.ring("#c9473d", (0, -1.4, 5), 1.1, .25, (0, 1, 0), n=12, k=5); r.ball("#e8edf0", (0, -3.4, 10.6), (1.4, 1.4, 1), n=8, k=5); r.ball("#e8edf0", (.4, -5, 12), (1.8, 1.6, 1.2), n=8, k=5)


def brass_crate(r):
    r.box("#8a5c34", (0, 0, 1.7), (3.4, 3.4, 3.4), (0, 0, 12), bev=.12); r.box(BRASS, (0, 0, 1.7), (3.6, 3.6, .5), (0, 0, 12), bev=0); r.box("#8a5c34", (3.4, 1, 1.2), (2.4, 2.4, 2.4), (0, 0, -20), bev=.12); r.box(BRASS, (3.4, 1, 1.2), (2.6, 2.6, .4), (0, 0, -20), bev=0)


def low_gear(r):
    cog(r, COPPER, (0, 0, .7), (.08, 0, 1), 3.4, 1.2, 10); cog(r, BRASS, (.6, .4, 1.9), (0, .1, 1), 2, 1, 8)


def clock_tower(r):
    r.box("#8d6a4c", (0, 0, 4), (25, 25, 10), bev=.5); r.box("#e0c48f", (0, 0, 31), (18, 18, 46), bev=.4)
    for x in LR:
        for y in LR:
            r.box("#7a4a2a", (x * 9, y * 9, 31), (2.4, 2.4, 46), bev=0)
    r.box("#8d6a4c", (0, 0, 55), (22, 22, 3), bev=.3); r.box("#e0c48f", (0, 0, 65), (19, 19, 18), bev=.3); r.box("#8d6a4c", (0, 0, 75), (23, 23, 2.4), bev=.3); r.cyl("#3f8f86", (0, 0, 76), (0, 0, 98), 15, .6, 4); r.cyl(BRASS, (0, 0, 97), (0, 0, 106), .5, n=6); cog(r, BRASS, (0, 0, 104), (1, 0, 0), 3, 1, 8)
    for d in (V((1, 0, 0)), V((-1, 0, 0)), V((0, -1, 0))):
        s = V((-d.y, d.x, 0)); c = d * 9.6 + UP * 65; r.cyl("*#fff0c2", c, c + d * .5, 7.4, n=24); r.ring(BRASS, c + d * .5, 7.6, .8, d, n=24, k=5)
        for a, b, w in ((c, c + UP * 5.6, .55), (c, c + s * 3.6 + UP * 1.6, .7)):
            r.cyl("d", a + d * .8, b + d * .8, w, n=5)
        for z, q, m in ((30, 5.4, COPPER), (42, 3.6, BRASS), (19.6, 4, BRASS)):
            cog(r, m, d * 9.4 + UP * z + s * (3 if z == 42 else -2 if z == 30 else 2.5), d, q, 1.4, 10)


# Power Plant
def transformer(r):
    r.box("#7d8a78", (0, 0, 3.4), (6, 4.6, 6.4), bev=.25)
    for i in range(5):
        r.box("#66725f", (-2.4 + i * 1.2, -2.7, 3.2), (.5, .9, 4.8), bev=0)
    for x in (-1.8, 0, 1.8):
        for k in range(3):
            r.cyl("#c97b4a", (x, 0, 6.6 + k * .9), (x, 0, 7.2 + k * .9), .75, .5, 9)
        r.ball("*#6fe8ff", (x, 0, 9.7), .5, n=8, k=6)
    r.box(YELLOW, (0, -3.2, 4.8), (1.7, .2, 1.7), (0, 45, 0), bev=0)


def power_pole(r):
    r.box("#8d949c", (0, 0, .5), (3, 3, 1.4), bev=.1)
    for s in LR:
        r.cyl(STEEL, (s * 1.2, 0, 1), (s * .4, 0, 17), .3, n=6); r.cyl(STEEL, (s * 1.1, 0, 3), (-s * .9, 0, 8), .2, n=5); r.cyl(STEEL, (s * .9, 0, 8), (-s * .6, 0, 13), .2, n=5)
    for z, w in ((13, 4.2), (16, 3)):
        r.box(STEEL, (0, 0, z), (w * 2, .5, .5), bev=0)
        for s in LR:
            r.cyl("#c97b4a", (s * w, 0, z), (s * w, 0, z - 1.5), .4, .6, 8); r.ball("*#6fe8ff", (s * w, 0, z - 1.8), .4, n=8, k=5)


def reactor_tank(r):
    r.cyl(STEEL2, (0, 0, -.2), (0, 0, 1.6), 4.4, 4, 16); r.cyl("*#63ff9c", (0, 0, 1.6), (0, 0, 8), 3, n=16); r.cyl(STEEL2, (0, 0, 8), (0, 0, 9.4), 4, 3, 16); r.ball(STEEL2, (0, 0, 9.2), (2.6, 2.6, 1.4), n=12, k=6)
    for p, d in ring_points(6, 3.5):
        r.cyl(STEEL, p + UP * 1.4, p + UP * 8.2, .4, n=7)
    r.tube(YELLOW, [(3.4, 0, 1), (5.4, 0, 1.2), (5.6, 0, -.4)], .7, 8)


def hot_pipes(r):
    for y, z, m in ((-1.2, 1.2, "#c9473d"), (1.2, 1.2, YELLOW), (0, 3.2, STEEL)):
        r.cyl(m, (-6, y, z), (6, y, z), .95, n=10)
        for x in (-4, 0, 4):
            r.ring(STEEL2, (x, y, z), 1, .25, (1, 0, 0), n=10, k=5)
    r.ring("#c9473d", (2, 0, 5.2), 1.2, .25, n=12, k=5); r.cyl(STEEL2, (2, 0, 4), (2, 0, 5.2), .3, n=6)


def cable_reel(r):
    for s in LR:
        r.cyl("#a98052", (s * 1.7, 0, 2.8), (s * 2.2, 0, 2.8), 2.8, n=18)
    r.cyl("#33383f", (-1.7, 0, 2.8), (1.7, 0, 2.8), 2, n=16); r.tube("#33383f", [(0, -2, 2.6), (0, -3.4, .6), (1.6, -5, .2)], .3, 5)


def concrete_block(r):
    r.box("#a3a9ad", (0, 0, 1.2), (8, 2.6, 2.6), (0, 0, 6), bev=.2, taper=.75); r.box(YELLOW, (-1.6, 0, 1.3), (1.2, 2.7, 2.3), (0, 0, 6), bev=0, taper=.78); r.box(YELLOW, (1.8, .3, 1.3), (1.2, 2.7, 2.3), (0, 0, 6), bev=0, taper=.78)


def cooling_towers(r):
    for x, y, k in ((0, 0, 1), (10, 44, .8)):
        prof = [(19, -1), (15, 16), (12, 34), (11.6, 46), (13, 58)]
        for i, ((a, z), (b, w)) in enumerate(zip(prof, prof[1:])):
            r.cyl("#d5d9dc" if i != 2 else "#c9473d", (x, y, z * k), (x, y, w * k), a * k, b * k, 20)
        r.cyl("d", (x, y, 58 * k), (x, y, 58.3 * k), 11.6 * k, n=20)
        for dx, dz, q in ((0, 64, 10), (5, 74, 12), (-3, 86, 14)):
            r.ball("#eef2f4", (x + dx * k, y, dz * k), (q * k, q * k, q * .7 * k), n=12, k=6)
    r.box("#8f999f", (-2, -32, 9), (22, 18, 20), bev=.4); r.box("*#ffe27a", (-13.2, -32, 12), (.4, 13, 3), bev=0); r.box("*#ffe27a", (-13.2, -32, 6), (.4, 13, 3), bev=0); r.tube(STEEL, [(0, -24, 16), (0, -16, 18), (0, -12, 12)], 2, 8)


# Race Track
def race_flag(r):
    r.cyl("#d5d9dc", (0, 0, 0), (0, 0, 12), .3, n=7); r.ball(YELLOW, (0, 0, 12.2), .6, n=8, k=6)
    for i in range(5):
        for k in range(4):
            r.box("w" if (i + k) % 2 else "d", (.9 + i * 1.3, sin(i * 1.1) * .4, 11 - k * 1.1), (1.32, .2, 1.12), bev=0)


def tire_wall(r):
    for i in range(4):
        for k in range(2):
            r.ring("#d8352f" if (i + k) % 2 else "w", (-4.5 + i * 3, 0, .7 + k * 1.3), 1.1, .6, n=12, k=5)


def traffic_cone(r):
    for x, y in ((0, 0), (3, 1.4), (-2.6, 1.8)):
        r.box("#ff7a1f", (x, y, .2), (2.2, 2.2, .4), bev=0); r.cyl("#ff7a1f", (x, y, .3), (x, y, 1.4), .85, .6, 10); r.cyl("w", (x, y, 1.4), (x, y, 2.2), .6, .42, 10); r.cyl("#ff7a1f", (x, y, 2.2), (x, y, 3.3), .42, .18, 10)


def race_car(r):
    m = "#e0322f"; r.box(m, (0, 0, 1.5), (3, 9, 1.2), bev=.3); r.box(m, (0, -5.6, 1.2), (1.7, 4, .8), bev=.2, taper=.8); r.box("w", (0, -.4, 2.15), (1, 8.4, .2), bev=0); r.box("d", (0, 1, 2.5), (1.9, 2.6, 1.2), bev=.3, taper=.75)
    r.box("d", (0, -7.4, .9), (5.4, 1.4, .3), bev=0); r.box(m, (0, 4.6, 3.6), (5, 1.4, .35), bev=0)
    for s in LR:
        r.box("d", (s * 1.6, 4.4, 2.6), (.3, .8, 2), bev=0)
        for y, q in ((-4.6, 1.3), (3.2, 1.5)):
            r.cyl(RUBBER, (s * 1.7, y, q), (s * 3, y, q), q, n=14); r.cyl(YELLOW, (s * 3, y, q), (s * 3.08, y, q), q * .5, n=10)
        r.ball("*#ffb347", (s * .6, 4.7, 1.5), .35, n=7, k=5)


def grandstand(r):
    for i in range(4):
        r.box(STEEL2 if i % 2 else STEEL, (0, -3 + i * 2, .9 + i * 1.3), (13, 2.1, 1.8 + i * 2.6), bev=0)
        for k in range(7):
            if (i * 3 + k * 5) % 7 > 1:
                m = ("#e0322f", "#3f8fe0", YELLOW, "#4fc36a")[(i + k) % 4]; z = 1.8 + i * 2.6; r.box(m, (-5.4 + k * 1.8, -3 + i * 2, z + .7), (1, .8, 1.2), bev=0); r.ball("#e9edf0", (-5.4 + k * 1.8, -3 + i * 2, z + 1.8), .5, n=7, k=5)
    for s in LR:
        r.cyl("w", (s * 6.2, 4, 0), (s * 6.2, 4, 14), .35, n=6)
    r.box("#e0322f", (0, 1, 14), (14, 9, .6), (-8, 0, 0), bev=0)


def speed_sign(r):
    r.cyl(STEEL, (0, 0, 0), (0, 0, 9), .35, n=7); r.box("d", (0, -.2, 8), (6, .6, 3.6), bev=.2)
    for x in (-1.6, .1, 1.8):
        r.tube("*#ffe14a", [(x - .5, -.6, 9.1), (x + .5, -.6, 8), (x - .5, -.6, 6.9)], .24, 5)


def start_arch(r):
    for s in LR:
        r.box(STEEL2, (s * 50, 0, 24), (6, 8, 50), bev=.4); r.box("#e0322f", (s * 50, 0, 3), (9, 11, 8), bev=.5); r.box("*#ffe14a", (s * 46.9, -2, 26), (.3, 2, 34), bev=0)
    r.box("#e0322f", (0, 0, 52), (110, 7, 11), bev=.6)
    for i in range(26):
        for k in range(2):
            r.box("w" if (i + k) % 2 else "d", (-50 + i * 4, -3.7, 54.6 - k * 4), (4, .5, 4), bev=0); r.box("w" if (i + k) % 2 else "d", (-50 + i * 4, 3.7, 54.6 - k * 4), (4, .5, 4), bev=0)
    r.box("d", (0, 0, 44.6), (34, 4, 4.6), bev=.4)
    for i in range(5):
        for s in LR:
            r.ball("*#ff3b30" if i < 3 else "*#4dff6a", (-12 + i * 6, s * 2.1, 44.6), (1.7, .8, 1.7), n=10, k=6)


# Neon City
NIGHT, NIGHT2, PINK, CYAN, PURPLE = "#262b45", "#363d63", "*#ff4fc3", "*#3fe9ff", "*#a66bff"


def neon_block(r):
    for x, y, w, h, m in ((0, 0, 7, 19, CYAN), (5.4, 2, 5, 12, PINK)):
        r.box(NIGHT, (x, y, h / 2), (w, w, h), bev=.2)
        for i in range(int(h / 3)):
            for s in LR:
                r.box("*#ffe9a0" if (i * 3 + s) % 4 else m, (x + s * w * .24, y - w / 2 - .05, 2 + i * 2.9), (w * .24, .2, 1.3), bev=0)
        r.box(m, (x, y, h + .1), (w + .4, w + .4, .5), bev=0)
    r.cyl(STEEL, (0, 0, 19), (0, 0, 23), .2, n=5); r.ball("*#ff3b30", (0, 0, 23.2), .5, n=7, k=5)


def neon_lamp(r):
    r.cyl(NIGHT2, (0, 0, 0), (0, 0, 1), 1.1, .7, 8); r.tube(NIGHT2, [(0, 0, 1), (0, 0, 10), (1, 0, 12), (3.4, 0, 12.6)], .35, 7); r.box(CYAN, (3, 0, 12.2), (3.4, 1, .35), bev=0); r.ring(PINK, (0, 0, 5), .6, .16, n=10, k=4)


def holo_sign(r):
    r.box(NIGHT2, (0, 0, .8), (4, 4, 1.6), bev=.2); r.cyl(NIGHT2, (0, 0, 1.6), (0, 0, 4), .4, n=7); r.box(NIGHT, (0, 0, 7.6), (8, .8, 6.6), bev=.2)
    for z in LR:
        r.box(PINK, (0, 0, 7.6 + z * 3.4), (8.4, 1, .3), bev=0); r.box(PINK, (z * 4.1, 0, 7.6), (.3, 1, 7), bev=0)
    for s in LR:  # a robot face
        r.box(CYAN, (s * 1.7, -.5, 8.6), (1.4, .3, 1.4), bev=0); r.box(CYAN, (s * 1.7, .5, 8.6), (1.4, .3, 1.4), bev=0)
    for y in LR:
        r.box(CYAN, (0, y * .5, 6), (4.6, .3, .6), bev=0)


def neon_palm(r):
    r.tube(PURPLE, [(0, 0, 0), (.8, 0, 5), (.4, 0, 11)], [.5, .42, .36], 7)
    for p, d in ring_points(7, 1):
        r.tube("*#4dffb0", [(.4, 0, 11), V((.4, 0, 12.4)) + d * 2.4, V((.4, 0, 10)) + d * 5], [.35, .3, .1], 5)
    r.cyl(NIGHT2, (0, 0, -.1), (0, 0, .8), 2, 1.6, 10)


def vending(r):
    r.box("#b02a6b", (0, 0, 3.6), (4.4, 3.4, 7.2), bev=.25); r.box(CYAN, (-.6, -1.75, 4.4), (2.8, .2, 4.4), bev=0)
    for z in (3, 4.4, 5.8):
        for x in (-1.4, -.6, .2):
            r.cyl(("#ffd24d", "#ff7a4d", "w")[int(z) % 3], (x, -1.95, z - .45), (x, -1.95, z + .35), .28, n=7)
    r.box("d", (1.5, -1.75, 4.6), (.8, .2, 1.8), bev=0); r.box("d", (-.4, -1.75, 1.2), (2.6, .2, .9), bev=0)


def hover_car(r):
    r.box("#f2b632", (0, 0, 2.8), (4, 8.6, 1.5), bev=.5); r.box("d", (0, .4, 4), (3.2, 4.2, 1.5), bev=.4, taper=.75)
    for s in LR:
        r.box(CYAN, (s * 1.6, 0, 1.7), (.8, 6.6, .4), bev=0); r.box("*#ff3b30", (s * 1.3, 4.35, 3), (.9, .2, .4), bev=0); r.box("*#fff3c4", (s * 1.3, -4.35, 2.9), (.9, .2, .5), bev=0)


def city_planter(r):
    r.box(NIGHT2, (0, 0, .9), (7, 3, 1.8), bev=.2)
    for x in (-2.2, 0, 2.2):
        r.ball("#2f7d6b", (x, 0, 2.3), (1.5, 1.3, 1.2), n=9, k=5)


def city_bench(r):
    r.box("#4a5280", (0, 0, 1.6), (6, 1.8, .4), bev=0); r.box("#4a5280", (0, .9, 2.8), (6, .3, 1.6), bev=0)
    for s in LR:
        r.box(NIGHT, (s * 2.3, 0, .7), (.5, 1.6, 1.5), bev=0)


def neon_skyline(r):
    """The end of the road: a wall of skyscrapers."""
    for i, (x, y, w, h, m) in enumerate(((0, 0, 24, 112, CYAN), (-25, 4, 20, 82, PINK), (25, 4, 20, 90, PURPLE), (-46, 0, 19, 58, CYAN), (46, 0, 19, 64, PINK), (-63, 5, 15, 40, PURPLE), (63, 5, 15, 44, CYAN))):
        r.box(NIGHT if i % 2 else "#1f2440", (x, y, h / 2 - 1), (w, w, h), bev=.4); f = y - w / 2 - .1
        for s in LR:
            r.box(m, (x + s * w / 2, f, h / 2 - 1), (.7, .6, h), bev=0)
        for z in range(8, int(h) - 8, 7):
            for k in LR:
                if (z + i + k) % 3:
                    r.box("*#ffe9a0" if (z * 3 + i) % 5 else m, (x + k * w * .22, f, z), (w * .3, .3, 2.6), bev=0)
        r.box(m, (x, y, h - .4), (w + 1, w + 1, 1), bev=0)
    r.box(NIGHT2, (0, 0, 116), (12, 12, 8), bev=.4); r.cyl(STEEL, (0, 0, 120), (0, 0, 140), .8, .3, 6); r.ball("*#ff3b30", (0, 0, 140), 1.6, n=9, k=6)
    for s in LR:  # a huge robot face on the middle tower
        r.box(PINK, (s * 5, -12.6, 94), (5, .8, 5), bev=0)
    r.box(PINK, (0, -12.6, 84), (14, .8, 2), bev=0)


# Flat details on the road
def junk_road(r):
    edges(r, "#7d6a55", 41, 5.5, 3.4); patches(r, "#6b5a48", 42, 26, 2, 5); patches(r, "#33302c", 43, 12, 1.6, 4); patches(r, RUST2, 44, 24, .5, 1.4)


def clock_road(r):
    edges(r, "#a5764a", 45, 5, 2.6); rnd = random.Random(46)
    for _ in range(90):
        r.box(rnd.choice(("#b0926a", "#c2a67c", "#a08460")), (rnd.uniform(-36, 36), rnd.uniform(-145, 145), .03), (rnd.uniform(2.4, 4), 2, .12), bev=0)
    for i in range(6):
        c = (rnd.uniform(-26, 26), -125 + i * 50, .05); r.ring(BRASS, c, 5, .14, n=24, k=4); r.ring(BRASS, c, 1.6, .14, n=14, k=4)
        for k in range(8):
            t = k * pi / 4; r.box(BRASS, (c[0] + cos(t) * 5.6, c[1] + sin(t) * 5.6, .06), (1.4, 1.4, .16), (0, 0, k * 45), bev=0)


def power_road(r):
    for s in LR:
        for i in range(30):
            r.box(YELLOW if i % 2 else "#2b2f33", (s * 38.6, -145 + i * 10, .06), (2.4, 10, .16), bev=0)
    patches(r, "#7b848a", 47, 22, 2, 5); patches(r, "*#63ff9c", 48, 10, .6, 1.4)
    for i in range(8):
        r.box("#767f86", (0, -135 + i * 38, .04), (74, .5, .1), bev=0)


def race_road(r):
    for s in LR:
        for i in range(50):
            r.box("#e0322f" if i % 2 else "w", (s * 38.8, -147 + i * 6, .08), (2.4, 6, .24), bev=0)
        r.box("w", (s * 18, 0, .04), (.8, 296, .1), bev=0)
    for i in range(20):
        for k in range(3):
            r.box("w" if (i + k) % 2 else "#23262b", (-35.6 + i * 3.75, -6 + k * 3.75, .06), (3.75, 3.75, .14), bev=0)
    for i in range(12):
        r.box("w", (0, -138 + i * 25, .04), (1, 9, .1), bev=0)
    rnd = random.Random(49)
    for _ in range(9):
        x, y = rnd.uniform(-28, 26), rnd.uniform(-130, 110); w = rnd.uniform(-5, 5)
        for s in (0, 3.4):
            r.tube("#2c2f34", [(x + s, y, .02), (x + s + w * .4, y + 9, .04), (x + s + w, y + 20, .02)], [.1, .4, .1], 4)


def neon_road(r):
    for s in LR:
        r.box(CYAN, (s * 38.8, 0, .08), (.8, 298, .2), bev=0); r.box(PINK, (s * 36.6, 0, .06), (.35, 298, .16), bev=0)
    for i in range(15):
        r.box(PURPLE, (0, -140 + i * 20, .05), (.8, 8, .12), bev=0)
    for i in range(7):
        r.box("#343a5c", (0, -128 + i * 43, .03), (70, .5, .1), bev=0)
    patches(r, "#2c3252", 50, 18, 2, 5)
