"""Plot designs. The entrance is at +Y, the ground is z = 0, 1 unit = 1 stud, plots are 120 x 120."""
from math import cos, pi, radians, sin

from mathutils import Vector as V

LR = (-1, 1)
SLOTS = [(-40, 32), (40, 32), (-40, -4), (40, -4), (0, -40)]
SPARE = [(-40, -40), (40, -40)]


def floor(r, m):
    r.box(m, (0, 0, -.5), (120, 120, 1), bev=0)


def walls(r, m, h, top=None, th=2):
    """Low walls with the front left open."""
    for c, s in (((0, -59, h / 2), (120, th, h)), ((-59, 0, h / 2), (th, 116, h)), ((59, 0, h / 2), (th, 116, h)), ((-52, 59, h / 2), (16, th, h)), ((52, 59, h / 2), (16, th, h))):
        r.box(m, c, s, bev=0)
        if top:
            r.box(top, (c[0], c[1], h + .25), (s[0] if s[0] > th else th * .5, s[1] if s[1] > th else th * .5, .5), bev=0)


def person(r, x, y):
    """A 5 stud tall figure, to show scale."""
    r.box("#f5cd30", (x, y, 4.6), (1.2, 1.2, 1.1)); r.box("#1f7fd1", (x, y, 3), (2, 1, 2))
    for s in LR:
        r.box("#f5cd30", (x + s * 1.5, y, 3), (.95, 1, 2)); r.box("#4b974b", (x + s * .5, y, 1), (.95, 1, 2))
        r.ball("d", (x + s * .25, y + .6, 4.7), .1)


def bolt(r, m, c, k, th=1):
    c = V(c)
    for pts in ([(.5, 2.4), (-.9, -.1), (.1, -.1), (.35, .4)], [(-.5, -2.4), (.9, .1), (-.1, .1), (-.35, -.4)]):
        r.slab(m, [c + V((x * k, 0, z * k)) for x, z in pts], th)


def cog(r, m, c, R, th, n=10):
    c = V(c); r.cyl(m, c - V((0, th / 2, 0)), c + V((0, th / 2, 0)), R, n=24)
    for i in range(n):
        t = 2 * pi * i / n; r.box(m, c + V((cos(t) * R * 1.08, 0, sin(t) * R * 1.08)), (R * .34, th, R * .34), (0, -360 * i / n, 0), bev=0)
    r.cyl("d", c + V((0, th / 2, 0)), c + V((0, th / 2 + .2, 0)), R * .35, n=16)


def charging_dock(r, c=(0, 0), out=(0, -1)):
    """One dock. out points away from the walkway, where the charging arms stand."""
    c, o = V((*c, 0)), V((*out, 0))
    side, up = V((-o.y, o.x, 0)), V((0, 0, 1))
    r.cyl("d", c, c + up, 12, 11.4, 32); r.ring("g", c + up * 1.05, 10, .45, n=36); r.cyl("s", c + up, c + up * 1.2, 8.6, n=28)
    for q in LR:
        b = c + o * 11.5 + side * q * 6; r.tube("w", [b, b + up * 7, b - o * 2 + up * 11, b - o * 5 + up * 12.5], [1.1, .95, .8, .6], 10); r.ball("g", b - o * 5.6 + up * 12.5, 1.1)


def charging_base(r):
    """Everything except the ground and the docks."""
    walls(r, "d", 4, "g"); r.box("s", (0, 14, .08), (30, 90, .16), bev=0)
    for s in LR:
        r.box("g", (s * 15.5, 14, .1), (.8, 90, .2), bev=0)
        for y in (32, -4):
            r.tube("d", [(s * 51, y, .5), (s * 55.5, y - 3, .6), (s * 55.5, -50, .6), (s * 48, -55, .6), (s * 24, -55, .8)], .7, 8)
        r.cyl("d", (s * 20, -54, 0), (s * 20, -54, 2), 5, n=24); r.cyl("w", (s * 20, -54, 2), (s * 20, -54, 22), 4.5, n=24); r.cyl("s", (s * 20, -54, 22), (s * 20, -54, 24), 4.8, n=24); r.cyl("d", (s * 20, -54, 24), (s * 20, -54, 25.5), 2, n=16)
        for i in range(4):
            r.box("g", (s * 20, -49.6, 5 + i * 4.4), (5, .8, 3), bev=0)
        r.box("d", (s * 28, 57, 10), (3, 3, 20)); r.box("g", (s * 28, 58.6, 10), (.8, .3, 16), bev=0); r.ball("g", (s * 28, 57, 21.5), 1.8)
    for x, y in SPARE:
        r.ring("s", (x, y, .1), 10, .3, n=32, k=4); r.box("s", (x, y, .15), (5, 1.2, .2), bev=0); r.box("s", (x, y, .15), (1.2, 5, .2), bev=0)
    r.box("s", (0, -56, 17), (32, 3, 10)); bolt(r, "g", (0, -54, 17), 2, 1)
    r.box("d", (0, 57, 19), (54, 3, 4)); r.cyl("s", (0, 55.8, 23), (0, 58.2, 23), 7, n=28); bolt(r, "g", (0, 58.6, 23), 2.2, 1)


# The 200 x 200 land where robots roam. The entrance is at +Y.
HOME = 200
MACHINE = (0, 62)
TEAM = [(-40, -64), (0, -64), (40, -64)]


def charging_home(r):
    """Everything except the ground, the machine (charging_dock) and the red team spots."""
    e = HOME / 2 - 1
    for c, s in (((0, -e), (200, 2)), ((-e, 0), (2, 196)), ((e, 0), (2, 196)), ((-70, e), (60, 2)), ((70, e), (60, 2))):
        r.box("d", (*c, 3), (*s, 6), bev=0); r.box("g", (*c, 6.25), (s[0] if s[0] > 2 else 1, s[1] if s[1] > 2 else 1, .5), bev=0)
    # A path from the gate round the machine, and a stage for the team
    r.box("s", (0, 87, .08), (44, 26, .16), bev=0); r.cyl("s", (0, 62, 0), (0, 62, .16), 24, n=48)
    r.ring("g", (0, 62, .18), 24, .4, n=56); r.box("s", (0, -64, .08), (126, 40, .16), bev=0)
    for q in LR:
        r.box("g", (0, -64 + q * 20, .12), (126, .8, .2), bev=0); r.box("g", (q * 63, -64, .12), (.8, 40, .2), bev=0)
        r.box("g", (q * 22, 91.5, .12), (.8, 17, .2), bev=0)
    for s in LR:
        # Gate
        r.box("d", (s * 38, 97, 14), (4, 4, 28)); r.box("g", (s * 38, 99.1, 14), (1, .3, 22), bev=0); r.ball("g", (s * 38, 97, 30), 2.4)
        # Main batteries at the back
        x = s * 36
        r.cyl("d", (x, -91, 0), (x, -91, 3), 7.5, n=28); r.cyl("w", (x, -91, 3), (x, -91, 37), 6.8, n=28); r.cyl("s", (x, -91, 37), (x, -91, 40), 7.2, n=28); r.cyl("d", (x, -91, 40), (x, -91, 42.5), 3, n=18)
        for i in range(5):
            r.box("g", (x, -84.4, 7 + i * 6.3), (7.5, 1, 4.4), bev=0)
        # Cable from the batteries along the wall, with a charging post and a small battery at each stop
        r.tube("d", [(s * 43, -92, 1), (s * 88, -92, .9), (s * 95, -86, .9), (s * 95, 80, .9)], .9, 8)
        for y in (-44, 4, 52):
            b = V((s * 95.5, y, 0)); k = V((-s, 0, 0)); up = V((0, 0, 1))
            r.cyl("d", b, b + up * 1.6, 2.6, n=18); r.tube("w", [b, b + up * 11, b + k * 2 + up * 15, b + k * 6 + up * 17], [1.3, 1.1, 1, .8], 10); r.ball("g", b + k * 6.8 + up * 17, 1.4)
        for y in (-20, 28):
            for d, h in ((-3.6, 7), (0, 9.5), (3.6, 7)):
                b = V((s * 95, y + d, 0)); r.cyl("w", b, b + V((0, 0, h)), 1.7, n=16); r.cyl("g", b + V((0, 0, h * .55)), b + V((0, 0, h * .55 + 1.4)), 1.78, n=16); r.cyl("s", b + V((0, 0, h)), b + V((0, 0, h + .9)), 1.2, n=14)
    r.box("s", (0, -95, 28), (60, 3, 15)); bolt(r, "g", (0, -93, 28), 3, 1)
    r.box("d", (0, 97, 27), (74, 4, 5)); r.cyl("s", (0, 95.6, 32), (0, 98.4, 32), 9, n=32); bolt(r, "g", (0, 98.9, 32), 2.8, 1)


def charging_station(r):
    floor(r, "p"); charging_base(r)
    for x, y in SLOTS:
        charging_dock(r, (x, y), ((1 if x > 0 else -1), 0) if x else (0, -1))


def robot_workshop(r):
    floor(r, "p"); walls(r, "s", 5, "d"); Y = "#f2b632"
    for x, y in SLOTS:
        r.box("d", (x, y, .3), (24, 24, .6), bev=0); r.box("w", (x, y, .7), (19, 19, .4), bev=0)
        for i in range(6):
            q = -10 + i * 4
            for s in LR:
                r.box(Y, (x + q, y + s * 10.8, .7), (2.2, 2, .4), bev=0); r.box(Y, (x + s * 10.8, y + q, .7), (2, 2.2, .4), bev=0)
    for x, y in SPARE:
        for s in LR:
            r.box(Y, (x, y + s * 11, .1), (23, .8, .2), bev=0); r.box(Y, (x + s * 11, y, .1), (.8, 23, .2), bev=0)
    for y in range(-18, 56, 9):
        r.box(Y, (0, y, .1), (1.2, 5, .2), bev=0)
    r.box("s", (0, -58, 12), (118, 2, 24), bev=0); r.box("d", (0, -57.8, 24.6), (120, 3, 1.4), bev=0)
    for x, z, R, m in ((-8, 15, 6, Y), (4.5, 18.5, 4.2, "g"), (12.5, 13.5, 3.6, "w")):
        cog(r, m, (x, -56, z), R, 1.6)
    for s in LR:
        r.box("d", (s * 38, -56.8, 14), (26, .6, 12), bev=0)
        for i in range(4):
            x = s * 38 - 9 + i * 6; r.box("w", (x, -56.2, 13), (.9, .6, 7), bev=0); (r.ring("w", (x, -56.2, 17.6), 1.3, .5, (0, 1, 0), n=10, k=5, arc=270, u=(1, 0, 1)) if i % 2 else r.box("#d4502e", (x, -56.2, 17), (3.4, 1, 1.8), bev=0))
        b = V((s * 54, 14, 0)); r.cyl("d", b, b + V((0, 0, 3)), 4, 3.4, 20); r.ball(Y, b + V((0, 0, 4.5)), 2.8); e = b + V((s * .5, 0, 17)); w = b + V((-s * 11, 0, 20)); h = b + V((-s * 14, 0, 13.5))
        r.cyl(Y, b + V((0, 0, 4)), e, 1.7, 1.4); r.ball("d", e, 2.2); r.cyl(Y, e, w, 1.4, 1.1); r.ball("d", w, 1.7); r.cyl("w", w, h, .9, .7)
        for q in LR:
            r.tube("d", [h, h + V((0, q * 1.6, -1)), h + V((0, q * .8, -3))], [.5, .5, .2], 6)
        r.box("s", (s * 54, 57, 9), (4, 4, 18)); r.box("d", (s * 54, 57, 18.5), (5, 5, 1))
    r.box("d", (0, -54.3, 3), (100, 4, 1), bev=0); r.box("w", (0, -54.3, 3.6), (100, 3, .3), bev=0)
    for i in range(6):
        r.cyl("s", (-45 + i * 18, -54.3, 0), (-45 + i * 18, -54.3, 2.5), .8, n=8)
    for x, m in ((-44, "g"), (-30, "#d4502e"), (26, Y), (42, "g")):
        r.box(m, (x, -54.3, 5.4), (3.2, 3, 3.2))
    r.box("s", (0, 57, 20), (112, 2.4, 5)); r.box(Y, (0, 58.4, 20), (60, .4, 3.4), bev=0)
    for i in range(9):
        r.box("d", (-28 + i * 7, 58.7, 20), (2.4, .3, 3.4), (0, 25, 0), bev=0)
    cog(r, "g", (0, 57, 25), 4.5, 2)


def scrapyard_fort(r):
    floor(r, "p"); cols = ("s", "#7d8a91", "#8a4b2d", "#5f6b55", "#a65f35")
    for i in range(12):
        q = -55 + i * 10
        for k, (c, sz) in enumerate((((q, -58.5, 0), (10.6, 1.4)), ((-58.5, q, 0), (1.4, 10.6)), ((58.5, q, 0), (1.4, 10.6)))):
            h = 8 + (i * 7 + k * 5) % 9; r.box(cols[(i + k * 2) % 5], (c[0], c[1], h / 2), (*sz, h), (((i * 3 + k) % 5 - 2) * 1.2 if k else 0, 0 if k else ((i * 3) % 5 - 2) * 1.2, 0), bev=0)
            if (i + k) % 3 == 0:
                r.box(cols[(i + k + 1) % 5], (c[0] * .985, c[1] * .985, h * .55), (5 if sz[0] > 2 else 1, 5 if sz[1] > 2 else 1, 4), bev=0)
    for n, (x, y) in enumerate(SLOTS):
        for i in range(5):
            r.box(cols[(i + n) % 2 * 4], (x - 9.6 + i * 4.8, y, .7), (4.5, 24, .7), bev=0)
        for q in LR:
            r.box("d", (x, y + q * 9, .2), (24, 2.4, .4), bev=0)
            for k in LR:
                r.ball("g", (x + q * 11, y + k * 11, 1.3), .7)
    for x, y in SPARE:
        r.ring("d", (x, y, .6), 7, 1.1, n=20)
    def tyres(x, y, n):
        for i in range(n):
            r.ring("d", (x + (i % 2) * .5, y, 1 + i * 1.9), 2.3, 1, n=16)
    for x, y, n in ((-54, 14, 4), (-49.5, 14.5, 2), (54, -22, 5), (49.5, -22, 3), (-24, 55, 3), (24, 55, 3), (22, -54, 4), (-54, 51, 3)):
        tyres(x, y, n)
    for x, y, z, s, a in ((53, 14, 2.5, 5, 8), (53, 14, 7, 4, -15), (-54, -22, 2.5, 5, 0), (28.5, -54, 2, 4, 12), (54, 52, 2.5, 5, 20), (-16, -54.5, 2, 4, 5)):
        r.box("s", (x, y, z), (s, s, s), (0, 0, a)); r.box("#8a4b2d", (x, y, z), (s * 1.04, s * 1.04, s * .2), (0, 0, a), bev=0)
    b = V((-30, -55, 0)); r.box("d", b + V((0, 0, 1)), (9, 7, 2)); t = b + V((0, 0, 32)); j = V((-14, -22, 34))
    for q in LR:
        for k in LR:
            r.cyl("#e0a030", b + V((q * 2, k * 2, 2)), t + V((q * 1, k * 1, 0)), .45, n=6)
    for i in range(6):
        z = 5 + i * 4.6; r.cyl("#e0a030", b + V((-1.9, 1.9, z)), b + V((1.8, 1.8, z + 4)), .3, n=6)
    r.box("#e0a030", t, (5, 5, 4)); r.box("g", t + V((0, 2.6, .3)), (3, .3, 1.6), bev=0); r.cyl("#e0a030", t, j, 1.3, .8, 6); r.cyl("d", j, j - V((0, 0, 11)), .25, n=6)
    m = j - V((0, 0, 12)); r.cyl("d", m, m + V((0, 0, 2)), 4.2, 2.6, 20); r.ring("g", m + V((0, 0, .3)), 4.2, .35, n=20, k=5)
    for i, (x, y, z) in enumerate(((0, 0, -1.2), (2, 1, -1.5), (-2, -1, -1.4), (.6, -2, -2.4), (-1, 1.6, -2.6))):
        r.box(cols[i], m + V((x, y, z)), (2.4, 1.6, 1.6), (30 * i, 50 * i, 20))
    for s in LR:
        for i in range(3):
            r.cyl(cols[(i * 2 + (s > 0)) % 5], (s * 34, 56, i * 5.4), (s * 34, 56, i * 5.4 + 5.2), 3, n=16); r.ring("d", (s * 34, 56, i * 5.4 + 2.6), 3, .25, n=16, k=4)
    r.box("s", (0, 56, 17.5), (74, 2.4, 3), (0, 1.5, 0)); r.box("#7d8a91", (0, 57.4, 19), (30, 1, 8), (0, -3, 0)); r.ring("d", (0, 58, 19.5), 2.8, 1, (0, 1, 0), n=18); r.ball("g", (0, 58, 19.5), 1.6)
    for s in LR:
        r.box("g", (s * 10, 58, 19.2), (5, .4, 1), (0, s * 30, 0), bev=0)


def space_hangar(r):
    floor(r, "p"); walls(r, "w", 3, "s")
    for n, (x, y) in enumerate(SLOTS):
        r.cyl("s", (x, y, 0), (x, y, .8), 12, 11.6, 32); r.cyl("w", (x, y, .8), (x, y, 1), 10.6, n=32); r.ring("g", (x, y, 1.05), 8.5, .3, n=32, k=5); r.ring("s", (x, y, 1), 5, .25, n=24, k=4)
        for i in range(8):
            t = 2 * pi * i / 8 + pi / 8; r.box("g" if i % 2 else "#f2b632", (x + cos(t) * 11.2, y + sin(t) * 11.2, 1), (1.4, 1.4, .8), (0, 0, degrees_(t)))
    for x, y in SPARE:
        r.ring("s", (x, y, .1), 11, .35, n=32, k=4)
    r.box("s", (0, 14, .08), (26, 90, .16), bev=0)
    for y in range(-24, 60, 9):
        for s in LR:
            r.ball("g", (s * 14, y, .3), .9, half=1)
        r.slab("#f2b632", [(-3, y, .2), (0, y - 3, .2), (3, y, .2), (3, y + 1.4, .2), (0, y - 1.6, .2), (-3, y + 1.4, .2)][:3], .2)
    for s in LR:
        for y in (50, 14, -22, -55):
            r.tube("w", [(s * 57, y, 0), (s * 57, y, 14), (s * 54, y, 22), (s * 46, y, 27), (s * 36, y, 29)], [1.6, 1.5, 1.3, 1.1, .7], 8); r.ball("g", (s * 35, y, 29), 1)
        for a, b, z in ((50, 14, 14), (14, -22, 14), (-22, -56, 14)):
            r.cyl("s", (s * 57, a, z), (s * 57, b, z), .6, n=8)
            r.box("*#1d6fb8" if 0 else "s", (s * 57.6, (a + b) / 2, 8.4), (.5, 30, 10), bev=0)
        c = V((s * 27, -53, 0)); r.cyl("w", c, c + V((0, 0, 12)), 2, 1.2, 12); d = V((s * .3, .7, .65)).normalized(); h = c + V((0, 0, 14)); r.cyl("s", h - d * 2, h, 1.2, 2); r.cyl("w", h, h + d * 3, 2, 6, 24); r.cyl("s", h + d * 3, h + d * 3.1, 5.6, n=24); r.cyl("d", h + d * 3, h + d * 8, .3, n=6); r.ball("g", h + d * 8, .9)
    c = V((0, -55.5, 0)); r.cyl("d", c, c + V((0, 0, 2)), 4.4, 4, 24); r.tube("w", [c + V((0, 0, z)) for z in (4, 8, 16, 24, 30, 35, 39)], [3, 3.8, 4.1, 4, 3.2, 1.8, .1], 20)
    r.cyl("#d4502e", c + V((0, 0, 31)), c + V((0, 0, 39.5)), 3, 0, 20); r.cyl("d", c + V((0, 0, 2.4)), c + V((0, 0, 4.4)), 3, 2.2, 16); r.cyl("g", c + V((0, 0, 2)), c + V((0, 0, 2.6)), 2.8, n=16)
    r.ring("s", c + V((0, 4, 22)), 1.9, .5, (0, 1, 0), n=18); r.ball("g", c + V((0, 3.6, 22)), (1.7, .7, 1.7)); r.ring("#d4502e", c + V((0, 0, 14)), 4.05, .4, n=24, k=5)
    for i in range(3):
        t = pi / 2 + pi / 3 + 2 * pi * i / 3; d = V((cos(t), sin(t) * .45, 0)); r.slab("#d4502e", [c + d * 3.6 + V((0, 0, 13)), c + d * 8 + V((0, 0, 5)), c + d * 8 + V((0, 0, 1)), c + d * 3.2 + V((0, 0, 6))], .8)
    for s in LR:
        r.box("w", (s * 30, 57, 9), (4, 3, 18)); r.box("g", (s * 30, 58.7, 9), (1, .3, 14), bev=0)
    r.box("w", (0, 57, 19), (64, 3, 4)); r.ball("#f2b632", (0, 55, 25), 3.6, n=20, k=12); r.ring("g", (0, 55, 25), 5.6, .45, (.25, .3, 1), n=32)


def degrees_(t):
    return t * 180 / pi


def neon_showroom(r):
    floor(r, "p"); walls(r, "d", 3, "g"); P2, P3 = "*#ff4fd8", "*#ffd23f"; neon = ("g", P2, "g", P2, P3)
    for n, (x, y) in enumerate(SLOTS):
        m = neon[n]
        for i, (R, z) in enumerate(((12, 1), (10.4, 2), (8.8, 3))):
            r.cyl("s", (x, y, z - 1), (x, y, z), R, n=32); r.ring(m, (x, y, z), R, .22, n=32, k=4)
        o = V((1 if x > 0 else -1, 0, 0)) if x else V((0, -1, 0)); ax = o; u = V((-o.y, o.x, 0))
        u = u if ax.cross(u).z > 0 else -u
        for k, R in enumerate((12, 10.6)):
            r.ring(m if k == 0 else "w", V((x, y, 4)) + o * 11.4, R, .45 if k == 0 else .25, ax, n=24, k=6, arc=180, u=u)
        for q in LR:
            b = V((x, y, 0)) + o * 11.4 + u * q * 12; r.cyl(m, b, b + V((0, 0, 4)), .45, n=8)
    for x, y in SPARE:
        r.ring("s", (x, y, .1), 11, .3, n=32, k=4)
    r.box("s", (0, 16, .1), (24, 86, .2), bev=0)
    for s in LR:
        r.box(P2, (s * 12.4, 16, .15), (.7, 86, .3), bev=0)
        for y in (32, -4):
            r.box("g", (s * 20, y, .12), (15, .6, .24), bev=0)
        for i, y in enumerate((52, 14, -22)):
            r.cyl("d", (s * 55.5, y, 0), (s * 55.5, y, 1.5), 2.4, n=16); r.cyl("g" if i % 2 else P2, (s * 55.5, y, 1.5), (s * 55.5, y, 18), 1.3, n=12); r.cyl("d", (s * 55.5, y, 18), (s * 55.5, y, 19.5), 2, n=16)
        r.cyl("d", (s * 31, 57, 0), (s * 31, 57, 12), 2, n=16)
    for k, (R, m) in enumerate(((31, "g"), (29.2, P2), (27.4, P3))):
        r.ring(m, (0, 57, 0), R, .6, (0, -1, 0), n=32, k=6, arc=180, u=(1, 0, 0))
    r.box("d", (0, -57, 19), (62, 3, 28)); r.box("#0d1b3d", (0, -55.3, 19), (58, .4, 24.6), bev=0); r.box("g", (0, -57, 33.4), (63, 3.4, .8), bev=0)
    for s in LR:
        r.box("g", (s * 31.4, -57, 19), (.8, 3.4, 28), bev=0); r.box("s", (s * 24, -57, 2.5), (4, 3, 5)); r.box("g", (s * 10, -54.9, 22), (8, .4, 8), bev=0); r.box("w", (s * 10 + 1.6, -54.6, 23.4), (2.4, .3, 2.4), bev=0); r.box(P2, (s * 21, -54.9, 15), (5, .4, 2), bev=0)
    for x, z in ((-8, 12.5), (-4, 11), (0, 10.5), (4, 11), (8, 12.5)):
        r.box(P3, (x, -54.9, z), (4, .4, 2), bev=0)
