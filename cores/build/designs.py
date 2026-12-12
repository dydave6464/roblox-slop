"""Power Core designs. Centred on the origin, front is +Y. build.py scales them."""
from math import cos, pi, sin

from mathutils import Vector as V

UP = V((0, 0, 1))
LR = (-1, 1)


def around(n, r, z=0, off=0):
    """n points on a circle, each with its outward direction."""
    for i in range(n):
        t = 2 * pi * (i + off) / n + pi / 2
        d = V((cos(t), sin(t), 0))
        yield d * r + UP * z, d


def cog(r, m, c, ax, R, th, n=10):
    c = V(c); ax, u, v = r.basis(ax)
    r.cyl(m, c - ax * th / 2, c + ax * th / 2, R, n=n * 2)
    for i in range(n):
        t = 2 * pi * i / n; d = u * cos(t) + v * sin(t)
        r.cyl(m, c + d * R * .9, c + d * R * 1.24, R * .17, R * .12, 4)


def scrap_core(r):
    r.ball("g", (0, 0, 0), .78)
    for z, q in ((-1, 1), (1, -1)):
        r.cyl("p", (0, 0, z * 1.25), (0, 0, z * .78), 1.02, 1.12, 12); r.ring("s", (0, 0, z * .78), 1.12, .1, n=14, k=5)
    r.cyl("s", (.12, 0, 1.25), (.2, .05, 1.5), .5, .42, 8); r.cyl("d", (.2, .05, 1.5), (.24, .06, 1.66), .2, n=6)
    for k, (p, d) in enumerate(around(4, 1.02, off=.5)):
        r.box("s" if k % 2 else "p", p, (.36, .16, 1.9), (k * 4 - 6, 0, 0 if abs(d.x) < .1 else (45 if d.x * d.y < 0 else -45)), bev=0)
        for z in LR:
            r.ball("d", p + d * .12 + UP * z * .82, .11)
    r.box("w", (.35, 1.06, -1), (.75, .12, .28), (0, 22, -14), bev=0); r.box("w", (.35, 1.07, -1), (.75, .12, .28), (0, -50, -14), bev=0)


def wind_up_core(r):
    r.ball("p", (0, 0, 0), 1.1, half=-1, n=18); r.ball("p", (0, 0, .34), 1.1, half=1, n=18); r.cyl("g", (0, 0, -.02), (0, 0, .36), 1.02, n=18)
    for z in (0, .34):
        r.ring("s", (0, 0, z), 1.1, .09, n=20, k=5)
    for k, (p, d) in enumerate(around(4, 1.16, .17)):
        cog(r, "s" if k % 2 else "p", p, d, .5, .2, 8); r.cyl("g", p, p + d * .2, .2, n=8)
    r.cyl("s", (0, 0, 1.36), (0, 0, 1.6), .34, .26, 10); r.key("p", (0, 0, 1.5), 1.5); r.cyl("s", (0, 0, -1.25), (0, 0, -1), .6, .7, 12)


def battery_core(r):
    r.cyl("p", (0, 0, -1.2), (0, 0, 1.2), 1, n=20)
    for z in LR:
        r.cyl("s", (0, 0, z * 1.05), (0, 0, z * 1.45), 1.12, n=20)
    r.cyl("d", (0, 0, 1.45), (0, 0, 1.75), .42, n=12); r.ring("g", (0, 0, 1.47), .62, .08, n=16, k=5)
    for p, d in around(4, 1):
        a = 0 if abs(d.x) < .1 else 90
        for i in range(3):
            r.box("g", p + UP * (-.62 + i * .62), (.95, .2, .42), (0, 0, a), bev=.05)
    for p, d in around(4, 1.02, off=.5):
        r.cyl("s", p - UP * 1.1, p + UP * 1.1, .15, n=8)


def turbo_core(r):
    r.tube("p", [(0, 0, z) for z in (-1, -.5, .2, .9)], [.75, 1, 1.12, 1.02], 20); r.ring("s", (0, 0, .92), 1.0, .17, n=22)
    r.cyl("d", (0, 0, .9), (0, 0, .96), .9, n=20); r.ball("g", (0, 0, .96), (.34, .34, .42))
    for i in range(7):
        t = 2 * pi * i / 7; d = V((cos(t), sin(t), 0)); q = V((-d.y, d.x, 0))
        r.slab("s", [d * .28 + UP * 1.0, d * .84 + q * .2 + UP * 1.0, d * .84 - q * .14 + UP * 1.12], .05)
    r.cyl("s", (0, 0, -1.3), (0, 0, -1), .85, .72, 18); r.cyl("g", (0, 0, -1.75), (0, 0, -1.28), .25, .66, 14); r.ring("g", (0, 0, .1), 1.1, .1, n=22, k=5)
    for p, d in around(3, 1):
        r.slab("s", [p + UP * .1, p + d * .75 - UP * .85, p + d * .75 - UP * 1.4, p - d * .2 - UP * .75], .14); r.ball("g", p + d * .75 - UP * 1.1, .12)


def laser_core(r):
    r.gem("g", (0, 0, 0), .72, 2.7, n=6)
    for z in LR:
        r.cyl("p", (0, 0, z * 1.75), (0, 0, z * 1.4), .5, .78, 6); r.cyl("s", (0, 0, z * 2), (0, 0, z * 1.75), .22, .5, 6)
        for p, d in around(3, .72, z * 1.45, 0 if z > 0 else .5):
            r.tube("p", [p, d * 1.3 + UP * z * 1.05, d * 1.28 + UP * z * .5, d * .84 + UP * z * .12], [.2, .2, .14, 0], 5); r.ball("g", d * 1.36 + UP * z * .85, .1)
    for p, d in around(3, 1.15, 0, .25):
        r.gem("g", p, .13, .6, n=4)


def fusion_core(r):
    r.ball("g", (0, 0, 0), .82, n=18, k=10)
    for ax in ((.5, 0, 1), (-.5, 0, 1)):
        r.ring("p", (0, 0, 0), 1.18, .09, ax, n=28, k=6)
    r.ring("s", (0, 0, 0), 1.62, .13, (0, 0, 1), n=30, k=6)
    for p, d in around(6, 1.62):
        r.ball("g", p, .2, n=10, k=6)
    for z in LR:
        r.ball("p", (0, 0, z * .95), (.7, .7, .55), half=z, n=16); r.ring("s", (0, 0, z * .97), .7, .09, n=18, k=5); r.cyl("s", (0, 0, z * 1.45), (0, 0, z * 1.75), .24, .14, 8); r.ball("g", (0, 0, z * 1.85), .17, n=10, k=6)


def starcore(r):
    r.star("g", (0, 0, 0), 1.64, 22, .6)
    r.ball("*#fff6c9", (0, .34, .1), .8, n=14, k=8)
    for R, ax, m in ((1.72, (.35, .2, 1), "p"), (1.95, (-1, .25, .45), "p")):
        r.ring(m, (0, 0, 0), R, .1, ax, n=36, k=6)
        a, u, v = r.basis(ax)
        for i in range(4):
            t = pi / 2 * i + .5; d = u * cos(t) + v * sin(t); r.gem("g" if i % 2 else "s", d * R, .2, .62, d, 4)
    for s in LR:
        r.cyl("s", (0, 0, s * 2.2), (0, 0, s * 1.95), .3, .42, 8); r.gem("g", (0, 0, s * 2.35), .2, .55, n=4)


def galaxy_core(r):
    ax, u, v = r.basis((.3, 1, .75)); far = "*#4f6bff"
    r.ball("g", (0, 0, 0), (.5, .5, .5), n=16, k=10)
    for a in range(3):
        pts, size = [], []
        for i in range(15):
            q = i / 14; t = 2 * pi * a / 3 + q * 3.9; R = .5 + q * 1.35
            pts.append((u * cos(t) + v * sin(t)) * R); size.append(.24 * (1 - q) + .06)
        r.tube("g", pts[:8], size[:8], 7); r.tube(far, pts[7:], size[7:], 7)
        for i, up in ((6, .34), (9, -.3), (12, .28)):
            r.gem("w" if i == 9 else "g", pts[i] + ax * up, .1, .34, ax, 4)
        r.ball(far, pts[-1], .15)
    r.ring("p", (0, 0, 0), 2.15, .13, (0, 1, 0), n=40, k=6)
    for s in LR:
        r.cyl("p", (0, 0, s * 2.4), (0, 0, s * 1.95), .36, .56, 8); r.cyl("s", (0, 0, s * 2), (0, 0, s * 1.88), .62, n=8); r.gem("g", (0, 0, s * 2.55), .2, .6, n=4)


def black_hole_core(r):
    ax = V((.22, -.34, 1)); hot = "*#ffd27a"
    r.ball("#050507", (0, 0, 0), .98, n=20, k=12)
    r.ring(hot, (0, 0, 0), 1.16, .07, ax, n=34, k=5)
    for R, th, m in ((1.4, .15, "g"), (1.72, .12, "g"), (2.0, .06, "*#c2410c")):
        r.ring(m, (0, 0, 0), R, th, ax, n=38, k=4)
    r.ring("g", (0, 0, 0), 1.1, .08, (0, 1, .12), n=34, k=5)  # light bent round the hole
    for s in LR:
        r.cyl("p", (0, 0, s * 2.35), (0, 0, s * 1.9), .34, .7, 6); r.gem("g", (0, 0, s * 2.45), .17, .5, n=4)
        for p, d in around(3, .58, s * 1.95, 0 if s > 0 else .5):
            r.tube("p", [p, d * 1.5 + UP * s * 1.75, d * 1.62 + UP * s * 1.1, d * 1.28 + UP * s * .72], [.2, .2, .14, 0], 5)
    for k, (p, d) in enumerate(around(5, 2.3, .1, .3)):
        r.gem("s", p + UP * (.5 if k % 2 else -.45), .15, .46, d + UP * .6, 4)


def infinity_core(r):
    pts = []
    for i in range(49):
        t = 2 * pi * i / 48 + pi / 2; q = 1 + sin(t) ** 2
        pts.append(V((2.15 * cos(t) / q, .5 * sin(t), 2.5 * sin(t) * cos(t) / q)))
    hues = ("*#ff4d6d", "*#ffa62b", "*#ffe45c", "*#3ddc84", "*#38bdf8", "*#a56bff")
    for i, m in enumerate(hues):
        r.tube(m, pts[i * 8:i * 8 + 9], .27, 8)
    r.gem("g", (0, 0, 0), .6, 1.9, n=6)
    r.ring("p", (0, 0, 0), 2.45, .11, (0, 1, 0), n=44, k=6); r.ring("s", (0, 0, 0), 2.25, .06, (0, 1, 0), n=44, k=5)
    for i, m in enumerate(hues):
        t = 2 * pi * (i + .5) / 6; d = V((cos(t), 0, sin(t))); r.gem(m, d * 2.45, .24, .74, d, 4)
    for s in LR:
        r.cyl("s", (0, 0, s * 2.75), (0, 0, s * 2.4), .24, .44, 8); r.gem("g", (0, 0, s * 2.95), .2, .62, n=4)
