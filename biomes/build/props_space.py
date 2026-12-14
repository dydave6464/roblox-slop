"""Scenery of the Space biomes. Same rules as props.py."""
import random
from math import cos, pi, sin

from mathutils import Vector as V

from props_lost import *  # noqa: F403
from props import LR, UP, cog, edges, patches, ring_points, rocks
from props_fantasy import shards

DUST, DUST2, HULL, HULL2, MARS, MARS2, ROCK, ROCK2, GOLD = "#c3c7d0", "#9aa0ad", "#eef1f6", "#aab4c2", "#b5502f", "#d67a4d", "#4f4a63", "#6a6484", "#e3b341"


def dish(r, c, q, d, m=HULL):
    c, d = V(c), V(d).normalized(); r.cyl(m, c, c + d * q * .45, q * .3, q, 14); r.cyl(HULL2, c + d * q * .2, c + d * q * 1.1, q * .06, n=5); r.ball("*#ff5a4d", c + d * q * 1.1, q * .14, n=7, k=5)


def crater(r, m, m2, q):
    r.ring(m, (0, 0, 0), q, q * .24, n=16, k=6); r.cyl(m2, (0, 0, -.2), (0, 0, .25), q * .92, n=16)


# Moon
def moon_crater(r):
    crater(r, DUST, DUST2, 5); r.ball(DUST2, (1.4, .8, .2), (1.3, 1.2, .8), n=8, k=5)


def moon_rock(r):
    rocks(r, DUST2, ((0, 0, 4.2, 4.6), (3.8, 1.4, 2.6, 2.6), (-3.2, 2, 2.2, 1.8)))


def moon_flag(r):
    r.ball(DUST, (0, 0, -.2), (2.4, 2.2, .9), n=10, k=4); r.cyl(HULL2, (0, 0, 0), (0, 0, 10), .22, n=6); r.box("#3f6fd8", (2.8, 0, 8.2), (5.4, .2, 3.4), bev=0); r.box("w", (2.8, -.15, 8.6), (1.8, .15, 1.4), bev=0); r.box("*#4fe0ff", (2.4, -.25, 8.7), (.4, .12, .5), bev=0); r.box("*#4fe0ff", (3.2, -.25, 8.7), (.4, .12, .5), bev=0)


def moon_rover(r):
    r.box(GOLD, (0, 0, 2.8), (4.4, 7, 1.4), bev=.2); r.box(HULL, (0, 1, 4), (3.6, 4, 1.4), bev=.3)
    for s in LR:
        for y in (-2.8, 0, 2.8):
            r.cyl("#3b4048", (s * 2.3, y, 1.2), (s * 3.3, y, 1.2), 1.2, n=12); r.cyl(HULL2, (s * 3.3, y, 1.2), (s * 3.36, y, 1.2), .6, n=8)
    r.cyl(HULL2, (0, -2.4, 3.4), (0, -2.4, 6.6), .25, n=6); r.box(HULL, (0, -2.6, 7), (1.8, 1.1, 1), bev=.2)
    for s in LR:
        r.ball("*#4fe0ff", (s * .45, -3.2, 7), .3, n=7, k=5)
    dish(r, (1, 2.4, 4.8), 1.5, (.3, .5, 1))


def space_dome(r):
    r.cyl(HULL2, (0, 0, 0), (0, 0, 1.6), 5.4, n=18); r.ball("#8fd8ff", (0, 0, 1.6), (4.9, 4.9, 4.6), half=1, n=18, k=8)
    for i in range(3):
        t = i * pi / 3; r.tube(HULL, [(cos(t) * 5 * cos(a), sin(t) * 5 * cos(a), 1.6 + 4.7 * sin(a)) for a in [k * pi / 8 for k in range(9)]], .22, 5)
    r.cyl("#57b04e", (0, 0, 1.6), (0, 0, 1.8), 4, n=14); r.box(HULL, (0, -5.6, 1.9), (3.4, 2.4, 3.8), bev=.3); r.box("*#ffd76b", (0, -6.85, 1.8), (1.8, .2, 2.6), bev=0)


def moon_pebbles(r):
    for x, y, q in ((0, 0, 1.5), (2.4, .8, 1), (-2, 1.2, 1.1), (.6, -1.8, .8)):
        r.ball(DUST2, (x, y, .2), (q, q * .9, q * .8), n=7, k=5)


def moon_rocket(r):
    r.cyl(DUST2, (0, 0, -1), (0, 0, 2), 26, 24, 22)
    r.cyl(HULL, (0, 0, 14), (0, 0, 58), 9, 9, 18); r.cyl("#d8483f", (0, 0, 58), (0, 0, 64), 9, 7.6, 18); r.cyl("#d8483f", (0, 0, 64), (0, 0, 84), 7.6, .6, 18); r.cyl("#3b4048", (0, 0, 8), (0, 0, 14), 7.4, 5, 16); r.cyl("#d8483f", (0, 0, 24), (0, 0, 27), 9.2, n=18)
    for p, d in ring_points(4, 9, .5):
        r.slab("#d8483f", [p * .9 + UP * 34, p * .9 + UP * 14, d * 22 + UP * 2, d * 20 + UP * 16], 1.6)
    for s in LR:
        for z in (36, 48):
            r.cyl(HULL2, (s * 8.4, 0, z), (s * 9.6, 0, z), 3.4, n=16); r.cyl("*#6fe8ff", (s * 9.6, 0, z), (s * 9.8, 0, z), 2.6, n=16)
    for x, y in ((0, 22), (0, -22)):
        r.box("#f5c431", (x, y, 24), (3, 3, 48), bev=0); r.box("#f5c431", (x, y * .7, 44), (2, 14, 2), bev=0); r.ball("*#ff5a4d", (x, y, 49), 1.6, n=8, k=6)


# Red Planet
def mars_rock(r):
    rocks(r, MARS, ((0, 0, 4.6, 6), (4, 1.6, 2.8, 3.4), (-3.6, 2, 2.4, 2.4)))


def mars_spire(r):
    for x, y, h, q in ((0, 0, 14, 3), (3.4, 1, 8, 2.2), (-3, .8, 6, 1.9)):
        for i in range(4):
            k = q * (1 - i * .2) * (1.1 if i % 2 else 1); r.cyl((MARS, MARS2)[i % 2], (x, y, h * i / 4 - .3), (x + .2 * i, y, h * (i + 1) / 4 - .3), k, k * .9, 7)


def solar_panel(r):
    r.cyl(HULL2, (0, 0, 0), (0, 0, 5), .5, n=8); r.box("#27407a", (0, 0, 6), (10, 5, .4), (28, 0, 0), bev=0); r.box(HULL, (0, .1, 5.9), (10.5, 5.5, .3), (28, 0, 0), bev=0)
    for i in range(4):
        r.box(HULL, (-3 + i * 2, 0, 6.1), (.15, 5, .4), (28, 0, 0), bev=0)


def alien_plant(r):
    for x, y, h, q in ((0, 0, 8, 1.6), (2.4, .8, 5.4, 1.2), (-2.2, .4, 6.4, 1.3)):
        r.tube("#5a2f7a", [(x * .3, y * .3, 0), (x * 1.2, y, h * .6), (x, y, h)], [.6, .4, .35], 7); r.ball("*#63ff9c", (x, y, h + q * .6), q, n=10, k=7)
        for p, d in ring_points(5, q * .9):
            r.tube("#8a4bb0", [(x, y, h), V((x, y, h - .2)) + p * 1.3, V((x, y, h + 1)) + p * 1.9], [.3, .25, .05], 5)


def mars_base(r):
    r.cyl(HULL, (-3.4, 0, 2.4), (3.4, 0, 2.4), 2.6, n=14)
    for s in LR:
        r.ball(HULL, (s * 3.4, 0, 2.4), (1.4, 2.6, 2.6), n=12, k=8)
        r.ring("#ff7a3d", (s * 2.2, 0, 2.4), 2.65, .22, (1, 0, 0), n=16, k=5)
    r.box(HULL2, (0, -2.4, 1.8), (2, 1.2, 3.4), bev=.2); r.box("*#6fe8ff", (0, -3.05, 2.4), (1.2, .2, 1), bev=0); r.cyl(HULL2, (1.6, 0, 4.8), (1.6, 0, 8), .15, n=5); r.ball("*#ff5a4d", (1.6, 0, 8.1), .4, n=7, k=5); dish(r, (-1.4, 0, 4.9), 1.2, (-.3, -.4, 1))


def mars_crater(r):
    crater(r, MARS2, "#8f3d22", 4.6)


def mars_city(r):
    r.cyl(MARS, (0, 0, -1), (0, 0, 3), 44, 40, 24)
    for x, y, q in ((0, 0, 24), (4, 34, 14), (2, -33, 15)):
        r.cyl(HULL2, (x, y, 2), (x, y, 5), q * 1.06, n=24); r.ball("#8fd8ff", (x, y, 5), (q, q, q * .95), half=1, n=22, k=9)
        for i in range(3):
            t = i * pi / 3; r.tube(HULL, [(x + cos(t) * q * 1.01 * cos(a), y + sin(t) * q * 1.01 * cos(a), 5 + q * .97 * sin(a)) for a in [k * pi / 10 for k in range(11)]], .6, 5)
    r.cyl(HULL, (0, 0, 26), (0, 0, 66), 5, 3.4, 14); r.cyl(HULL2, (0, 0, 62), (0, 0, 70), 5, 11, 18); r.cyl("*#ffd76b", (0, 0, 70), (0, 0, 74), 11, n=18); r.cyl(HULL2, (0, 0, 74), (0, 0, 79), 11, 4, 18); r.cyl(HULL, (0, 0, 79), (0, 0, 94), .7, .3, 6); r.ball("*#ff5a4d", (0, 0, 94), 1.6, n=9, k=6)


# Asteroid Belt
def rock_ball(r, c, q, m=ROCK, seed=0):
    rnd = random.Random(seed); c = V(c); r.ball(m, c, (q, q * .9, q * .86), (seed * 20, seed * 35, 0), n=9, k=6)
    for _ in range(4):
        d = V((rnd.uniform(-1, 1), rnd.uniform(-1, 1), rnd.uniform(-.6, 1))).normalized(); r.ball(ROCK2, c + d * q * .66, q * .38, n=7, k=5)


def floating_rock(r):
    rock_ball(r, (0, 0, 8), 3.4, seed=1); rock_ball(r, (4.4, 1, 4), 1.6, seed=2); rock_ball(r, (-3.8, .6, 12), 1.3, seed=3); r.cyl("*#8f7bff", (0, 0, .1), (0, 0, .5), 2.4, n=14); r.ring("#3b3850", (0, 0, .2), 2.8, .4, n=14, k=5)


def ore_rock(r):
    rock_ball(r, (0, 0, 2), 3.8, seed=4); shards(r, "*#ffb13d", ((-1.4, -2, -.5, -.6, 5, .9), (1.2, -2.2, .4, -.7, 4.4, .8), (2, 0, .8, -.1, 4.6, .9)), ROCK2)


def mining_drone(r):
    r.ball("#f5c431", (0, 0, 8), (2.4, 2.4, 1.9), n=12, k=8); r.ball("*#4fe0ff", (0, -2, 8), (1, .7, 1), n=9, k=6)
    for s in LR:
        r.cyl("#3b4048", (s * 2.2, 0, 8.6), (s * 4.4, 0, 9.4), .3, n=6); r.ring("#3b4048", (s * 5, 0, 9.4), 1.4, .25, n=14, k=5); r.cyl(HULL2, (s * 3.6, 0, 9.4), (s * 6.4, 0, 9.4), .12, n=4); r.tube("#3b4048", [(s * 1, 0, 6.4), (s * 1.6, -.6, 5), (s * .8, -.8, 4)], .25, 5)
    r.cyl("*#ff5a4d", (0, -.8, 6.2), (0, -.8, .2), .16, n=5); rock_ball(r, (0, -.4, 0), 1.6, seed=5)


def beacon(r):
    r.cyl("#3b4048", (0, 0, 0), (0, 0, 1.4), 2, 1.4, 8)
    for i in range(3):
        t = i * 2 * pi / 3; r.cyl(HULL2, (cos(t) * 1.2, sin(t) * 1.2, 1), (cos(t) * .4, sin(t) * .4, 11), .22, n=5)
    r.cyl("*#ff5a4d", (0, 0, 11), (0, 0, 13), 1, n=10); r.cyl("#3b4048", (0, 0, 13), (0, 0, 13.8), 1.3, .5, 10); r.ring("#f5c431", (0, 0, 6), 1, .25, n=10, k=4)


def space_rock(r):
    rock_ball(r, (0, 0, 1), 3.6, seed=6); rock_ball(r, (4, 1.4, .5), 2, seed=7)


def small_rocks(r):
    for i, (x, y, q) in enumerate(((0, 0, 1.6), (2.8, .8, 1.1), (-2.4, 1, 1.2))):
        rock_ball(r, (x, y, .4), q, seed=8 + i)


def rock_arch(r):
    """Floating asteroids in a bow over the road."""
    for i in range(13):
        t = i * pi / 12; q = 8 if i in (0, 12) else 5.2 + (i * 7 % 4) * .6; rock_ball(r, (cos(t) * 53, (i * 5 % 3 - 1) * 2.4, max(2, sin(t) * 62)), q, seed=20 + i)
        if i % 2 and 0 < i < 12:
            a = V((cos(t) * 53, 0, sin(t) * 62)); r.gem("*#8f7bff", a + V((cos(t), 0, sin(t))) * 5, 2, 7, (cos(t), 0, sin(t)), 6)


def ringed_planet(r):
    r.ball("#d98f5c", (0, 0, 60), 30, n=24, k=14)
    for z, q, m in ((48, 27.6, "#b86f45"), (60, 30.2, "#e8b07f"), (72, 27.6, "#b86f45")):
        r.ring(m, (0, 0, z), q - 1.2, 1.8, n=30, k=5)
    for q, w, m in ((42, 2.6, "*#ffe0a8"), (49, 2, "*#8f7bff")):
        r.ring(m, (0, 0, 60), q, w, (.5, .2, 1), n=40, k=4)


# Nebula
def star_cloud(r, m, m2):
    for x, y, z, q, k in ((0, 0, 4, 3.2, m), (3.2, 1, 3, 2.4, m2), (-3, .6, 3.4, 2.6, m2), (.6, -1.6, 2, 2.2, m), (.4, .8, 6.8, 2.1, m2)):
        r.ball(k, (x, y, z), (q, q, q * .8), n=10, k=6)
    for x, y, z in ((1.6, -3, 5.4), (-2.4, -2.6, 5.6), (3.6, -1.6, 5), (0, -1.4, 9.2)):
        r.gem("*#ffffff", (x, y, z), .4, 1.6, n=4)


def pink_cloud(r):
    star_cloud(r, "#d65bc0", "#a24be0")


def blue_cloud(r):
    star_cloud(r, "#3f9be0", "#5a5ff0")


def star_lamp(r):
    r.cyl("#3a2f6b", (0, 0, 0), (0, 0, 1), 1.8, 1.2, 8); r.cyl("#3a2f6b", (0, 0, 1), (0, 0, 8), .35, n=7)
    for k in range(5):
        t = pi / 2 + k * 2 * pi / 5; r.cyl("*#ffe27a", (0, 0, 10.4), (cos(t) * 2.8, 0, 10.4 + sin(t) * 2.8), 1.1, 0, 5)
    r.ball("*#ffe27a", (0, 0, 10.4), 1.2, n=9, k=6)


def orbit_orb(r):
    r.cyl("#3a2f6b", (0, 0, 0), (0, 0, 1.2), 2.2, 1.6, 10); r.ball("*#ff8ae0", (0, 0, 6.4), 2.2, n=14, k=9)
    for ax, q, m in (((.3, .2, 1), 3.8, "*#6fe8ff"), ((1, .3, .4), 4.6, "#b7a4ff")):
        r.ring(m, (0, 0, 6.4), q, .18, ax, n=24, k=4)
    r.ball("*#ffe27a", (3.7, 0, 5.3), .6, n=8, k=6); r.ball("#8fd0ff", (-2.2, -3, 9), .8, n=9, k=6)


def comet(r):
    r.ball("*#bff4ff", (0, -3, 6), 1.9, n=11, k=7)
    for x, z, l, q, m in ((0, 0, 9, 1.6, "#6fb8ff"), (1, .6, 7, .9, "#b7a4ff"), (-1, -.4, 7.6, .9, "#b7a4ff")):
        r.cyl(m, (x * .6, -2.4, 6 + z * .6), (x * 2, -2.4 + l, 6 + z * 2 + 1.6), q, 0, 9)
    r.cyl("#3a2f6b", (0, -2.6, 0), (0, -2.8, 4.2), .3, n=6); r.cyl("#3a2f6b", (0, -2.6, 0), (0, -2.6, .8), 1.5, 1, 8)


def dark_cloud(r):
    for x, y, z, q in ((0, 0, 1.2, 2.8), (3, .6, .9, 2), (-2.8, .8, 1, 2.2)):
        r.ball("#4a3a80", (x, y, z), (q, q, q * .7), n=10, k=6)


def nebula_ring(r):
    """A ring of light to run through."""
    for q, w, m in ((55, 2.4, "*#c48bff"), (60, 1.4, "*#6fe8ff")):
        r.tube(m, [(cos(t) * q * .96, 0, sin(t) * q) for t in [k * pi / 22 for k in range(23)]], w, 7)
    for i in range(11):
        t = (i + .5) * pi / 11; a = V((cos(t) * 55, 0, sin(t) * 57.4)); q = 4.6 + i % 3 * .8; r.ball(("#d65bc0", "#5a5ff0", "#a24be0")[i % 3], a + V((0, 3 - i % 2 * 6, 0)), (q, q * .8, q), n=10, k=6)
    for s in LR:
        r.ball("#a24be0", (s * 53, 5, 1), (9, 7, 7), n=11, k=7); r.ball("#d65bc0", (s * 50, -5, 0), (7, 6, 5), n=11, k=7)


# Edge of Time
TIME, TIME2 = "#1c1a33", "#322e58"


def hourglass(r):
    for z in (0, 11):
        r.cyl(GOLD, (0, 0, z), (0, 0, z + 1), 2.9, n=14)
    r.cyl("#bfe6f5", (0, 0, 1), (0, 0, 6), 2.4, .5, 12); r.cyl("#bfe6f5", (0, 0, 6), (0, 0, 11), .5, 2.4, 12); r.cyl("*#ffd24d", (0, 0, 1), (0, 0, 3), 2.46, 1.75, 12); r.cyl("*#ffd24d", (0, 0, 8.4), (0, 0, 10), 1.46, 2.1, 12)
    for p, d in ring_points(3, 2.5):
        r.cyl(GOLD, p + UP * 1, p + UP * 11, .28, n=6)


def melted_clock(r):
    r.box(TIME2, (0, .6, 2), (5, 4, 4), (0, 0, 8), bev=.3); r.cyl("#f4ecd8", (0, 0, 4), (0, 0, 4.5), 2.8, n=18); r.ring(GOLD, (0, 0, 4.3), 2.8, .35, n=18, k=5); r.slab("#f4ecd8", [(-2.2, -1.8, 4.4), (2.2, -1.8, 4.4), (1.8, -2.4, 1.6), (.4, -2.6, .6), (-1.6, -2.4, 2)], .5)
    r.cyl("d", (0, 0, 4.7), (0, 1.8, 4.7), .2, n=5); r.cyl("d", (0, 0, 4.7), (1.2, -.6, 4.7), .2, n=5)


def time_shard(r):
    shards(r, "*#7ff0ff", ((0, 0, .05, 0, 14, 1.4), (1.8, .4, .35, .1, 8, 1), (-1.7, .4, -.3, .1, 9.4, 1.1)), TIME2); r.ring(GOLD, (.3, 0, 7), 3, .22, (.3, .2, 1), n=20, k=4)


def broken_gear(r):
    cog(r, GOLD, (0, 0, 2.4), (.2, 1, .1), 4.6, 1.2, 10); r.ball(TIME, (0, 0, -1.4), (7, 4, 2.6), n=12, k=6); cog(r, "#8f7bff", (5.2, -.6, 1), (.3, .8, .5), 1.9, .8, 8)


def time_door(r):
    """A door to another time."""
    for s in LR:
        r.box(TIME2, (s * 2.9, 0, 4.6), (1.2, 1.8, 9.4), bev=.15)
    r.box(TIME2, (0, 0, 9.6), (7.4, 2, 1.4), bev=.15); r.box("*#c48bff", (0, 0, 4.4), (4.6, .5, 8.8), bev=0); r.ball(GOLD, (0, -1, 9.6), (.9, .5, .9), n=9, k=6)
    for x, z in ((-1.2, 6), (.8, 3), (1.2, 7.2), (-.6, 1.8)):
        r.gem("*#ffffff", (x, -.4, z), .3, 1.1, n=4)


def time_rock(r):
    rocks(r, TIME2, ((0, 0, 4.4, 5), (4, 1.5, 2.8, 3), (-3.4, 2, 2.4, 2.2)))


def time_tile(r):
    for x, y, z, w, t in ((0, 0, .6, 4, 10), (3.6, 1, 1.4, 2.6, 34), (-3, 1.4, 1, 2.8, -18)):
        r.box("#4a4580", (x, y, z), (w, w, .8), (6, -8, t), bev=.1)


def great_clock(r):
    """The end of the road: the clock at the end of time."""
    r.ball(TIME, (0, 12, -6), (80, 40, 22), n=20, k=8); c = V((0, 0, 72)); ax = V((0, 1, 0))
    r.cyl(TIME2, c + ax * 1, c + ax * 7, 46, n=40); r.cyl("*#5a4bd8", c, c + ax * 1.2, 41, n=40); r.ring(GOLD, c, 45, 3.4, ax, n=44, k=7); r.ring(GOLD, c, 27, 1, ax, n=36, k=5)
    for i in range(12):
        t = i * pi / 6; d = V((cos(t), 0, sin(t))); r.cyl(GOLD if i % 3 else "*#ffd24d", c + d * 33 - ax * .8, c + d * 40 - ax * .8, 1.4 if i % 3 else 2.2, n=6)
    for a, l, w in ((pi * .5 + .5, 30, 1.8), (pi * .5 - .9, 20, 2.6)):
        d = V((cos(a), 0, sin(a))); r.cyl("*#ffffff", c - ax * 2, c + d * l - ax * 2, w, .4, 6)
    r.ball("*#ffd24d", c - ax * 2, 4.4, n=14, k=9); cog(r, GOLD, (-50, 4, 40), (0, 1, 0), 15, 4, 12); cog(r, "#8f7bff", (51, 4, 38), (0, 1, 0), 13, 4, 12); cog(r, "#8f7bff", (-40, 5, 112), (0, 1, 0), 9, 3, 10); cog(r, GOLD, (42, 5, 110), (0, 1, 0), 10, 3, 10)
    for s in LR:
        for x, h, l in ((66, 46, .12), (76, 28, .24), (30, 22, -.05)):
            d = V((s * l, 0, 1)).normalized(); a = V((s * x, -10, -2)); r.cyl("*#7ff0ff", a, a + d * h * .7, 3.6, 4.2, 6); r.cyl("*#7ff0ff", a + d * h * .7, a + d * h, 4.2, 0, 6)


# Flat details on the road
def moon_road(r):
    edges(r, DUST, 91, 5.5, 3.4); patches(r, "#8d93a0", 92, 26, 2, 5); rnd = random.Random(93)
    for _ in range(12):
        c = (rnd.uniform(-30, 30), rnd.uniform(-135, 135), .02); r.ring("#c9cdd6", c, rnd.uniform(2, 4), .2, n=16, k=4)
    for i in range(34):  # footprints
        r.box("#8a909c", (-12 + (i % 2) * 2.6 + sin(i * .2) * 8, -140 + i * 8, .04), (1.4, 2.8, .1), bev=0)


def mars_road(r):
    edges(r, MARS2, 94, 5.5, 3.6); patches(r, "#a5482a", 95, 26, 2, 5); patches(r, "#e39a6d", 96, 18, .6, 1.6)
    for s in LR:  # wheel tracks of the rovers
        r.tube("#a5482a", [(12 + s * 2.4 + sin(i * .5) * 7, -146 + i * 20, .04) for i in range(15)], .35, 4)


def belt_road(r):
    for s in LR:
        r.box("#f5c431", (s * 38.8, 0, .07), (1, 298, .18), bev=0)
        for i in range(25):
            r.box("*#8f7bff", (s * 36.4, -144 + i * 12, .06), (.7, 5, .14), bev=0)
    for i in range(12):
        r.box("#454a5c", (0, -138 + i * 25, .03), (72, .5, .1), bev=0)
    patches(r, ROCK2, 97, 26, .6, 2)


def nebula_road(r):
    edges(r, "#6b4bb0", 98, 5, 3.6); patches(r, "#5b3fa0", 99, 22, 2.4, 6); patches(r, "#3f5fc0", 100, 16, 2, 5); patches(r, "*#ffffff", 101, 60, .2, .5)


def time_road(r):
    rnd = random.Random(102)
    for s in LR:
        r.box("#e3b341", (s * 38.8, 0, .07), (1, 298, .18), bev=0)
    for i in range(19):
        for k in range(5):
            if rnd.random() < .6:
                r.box(rnd.choice(("#3a3568", "#45407a")), (-29 + k * 14.5, -142 + i * 16, .03), (13.6, 15, .1), bev=0)
    for i in range(5):
        c = V((0, -120 + i * 58, .08)); r.ring("*#ffd24d", c, 12, .22, n=36, k=4)
        for k in range(12):
            t = k * pi / 6; r.box("*#ffd24d", c + V((cos(t) * 10.4, sin(t) * 10.4, 0)), (1.6, .4, .12), (0, 0, k * 30), bev=0)
        for a, l in ((.6 + i, 8), (2.4 + i * 2, 5.4)):
            r.cyl("*#ffd24d", c, c + V((cos(a), sin(a), 0)) * l, .16, n=4)
