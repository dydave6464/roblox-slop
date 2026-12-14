"""One core shape per biome. The rarity gives the colours: p, s and g (glow). A biome only adds
small parts in its own colours. Every shape fits in a cylinder of radius 1.6, from z 0 to 4."""
from math import cos, pi, sin

from mathutils import Vector as V

C = V((0, 0, 2))
LR = (-1, 1)


def turn(i, n, off=0):
    a = 2 * pi * i / n + off
    return cos(a), sin(a)


def around(n, off=0):
    for i in range(n):
        z = 1 - 2 * (i + .5) / n
        q, a = (1 - z * z) ** .5, i * 2.39996 + off
        yield V((cos(a) * q, sin(a) * q, z))


def forest(r):
    """An acorn: a glowing nut in a cap of scales, with a twig and a leaf."""
    r.ball("g", (0, 0, 1.62), (1.22, 1.22, 1.5), n=20, k=12)
    r.cyl("s", (0, 0, .34), (0, 0, 0), .3, .02, 10)
    for i in range(6):  # ribs that hold the nut
        x, y = turn(i, 6)
        r.tube("s", [(x * .28, y * .28, .26), (x * .98, y * .98, .8), (x * 1.27, y * 1.27, 1.6), (x * 1.18, y * 1.18, 2.3)], [.07, .1, .11, .12], 6)
    r.ball("p", (0, 0, 2.25), (1.5, 1.5, 1.05), n=20, k=12, half=1)
    r.ring("s", (0, 0, 2.27), 1.46, .15, n=24, k=6)
    for row, (z, q, n) in enumerate(((2.5, 1.42, 14), (2.82, 1.24, 12), (3.08, .92, 9))):  # scales
        for i in range(n):
            x, y = turn(i, n, row * .25)
            r.ball("s" if (i + row) % 3 else "p", (x * q, y * q, z), (.24, .24, .16), n=7, k=4)
    r.tube("#7a5230", [(0, 0, 3.2), (.06, 0, 3.6), (.26, 0, 3.95)], [.15, .12, .14], 8)
    a = V((.1, 0, 3.6))
    r.slab("#5fb04f", [a, a + V((-.45, .3, .28)), a + V((-1.0, .28, .22)), a + V((-1.25, 0, .02)), a + V((-.9, -.26, .12)), a + V((-.4, -.2, .16))], .07)
    r.tube("#3f7f38", [a, a + V((-.6, .03, .24)), a + V((-1.15, 0, .08))], .035, 5)


def lake(r):
    """A snail shell: one big spiral with a glowing groove, on a bed of pebbles and drops."""
    pts, rs, N = [], [], 50
    for i in range(N):
        u = i / (N - 1); a = 2 * pi * 2.3 * (u - 1) - .75
        q = .1 + 1.08 * u ** 1.2
        pts.append(V((q * cos(a), -.35 + .5 * u, 2.3 + q * sin(a)))); rs.append(.1 + .56 * u ** 1.1)
    r.tube("p", pts, rs, 12)
    for side in LR:
        r.tube("g", [p + V((0, side * q * .95, 0)) for p, q in zip(pts, rs)], [.04 + .06 * i / N for i in range(N)], 6)
    for i in range(14, N, 5):
        d = (pts[min(i + 1, N - 1)] - pts[i - 1]).normalized()
        r.ring("s", pts[i], rs[i] + .02, .075, d, n=14, k=5)
    end, d = pts[-1], (pts[-1] - pts[-2]).normalized()
    r.ring("s", end, rs[-1] + .05, .15, d, n=18, k=6); r.ball("g", end, rs[-1] * .92, n=14, k=8)
    r.ball("g", pts[0] + V((0, .25, 0)), .2, n=10, k=6)
    r.ball("s", (0, 0, .2), (1.45, 1.15, .3), n=18, k=7)
    for i in range(9):
        x, y = turn(i, 9, .4); q = .2 + .09 * (i % 3)
        r.ball("g" if i % 3 == 0 else "#8d949c", (x * 1.4, y * 1.1, .14), (q, q, q * .7), n=8, k=5)


def swamp(r):
    """A jar of bubbling slime, tied with rope, with a mushroom on its lid."""
    r.cyl("s", (0, 0, 0), (0, 0, .3), 1.25, 1.35, 18)
    r.ball("g", (0, 0, 1.45), (1.22, 1.22, 1.15), n=20, k=11)
    for i in range(8):  # the bars of the jar
        x, y = turn(i, 8, .2)
        r.tube("p", [(x * 1.25, y * 1.25, .25), (x * 1.42, y * 1.42, 1.1), (x * 1.36, y * 1.36, 1.9), (x * .95, y * .95, 2.6)], .1, 6)
    r.ring("p", (0, 0, 1.45), 1.42, .1, n=24, k=6); r.cyl("p", (0, 0, 2.5), (0, 0, 2.85), .98, .92, 18)
    r.ring("#b8935a", (0, 0, 2.62), 1.0, .11, n=20, k=6); r.ring("#b8935a", (0, 0, 2.8), .98, .1, n=20, k=6)
    r.tube("#b8935a", [(.9, .4, 2.65), (1.2, .55, 2.3), (1.15, .6, 1.9)], .07, 5)
    r.cyl("s", (0, 0, 2.85), (0, 0, 3.1), 1.1, .95, 18)
    for x, y, z, q in ((.55, .75, 2.15, .2), (-.5, .8, 1.9, .15), (.2, -.9, 2.2, .18), (-.85, -.2, 2.15, .13)):
        r.ball("g", (x, y, z), q, n=9, k=6)
    for x, y, h, q in ((0, 0, 3.55, .55), (.6, .25, 3.35, .3), (-.5, -.35, 3.3, .26)):  # mushrooms
        r.cyl("#e8dcc0", (x, y, 3.05), (x, y, h), q * .3, q * .24, 8); r.ball("g", (x, y, h), (q, q, q * .75), n=12, k=8, half=1)
        for i in range(3):
            a, b = turn(i, 3, x)
            r.ball("w", (x + a * q * .6, y + b * q * .6, h + q * .5), q * .15)
    for i in range(7):  # moss hanging down
        x, y = turn(i, 7, .5)
        r.cyl("#6f8a3c", (x * 1.05, y * 1.05, 2.95), (x * 1.14, y * 1.14, 2.45 - .15 * (i % 3)), .12, .02, 5)


def jungle(r):
    """A stone idol from the temple: a face with glowing eyes and mouth, under a crown of leaves."""
    r.box("s", (0, 0, .22), (2.3, 2.0, .44), bev=.08); r.box("p", (0, 0, 1.75), (2.0, 1.7, 2.7), bev=.18, taper=.92)
    r.box("g", (0, .1, 1.75), (1.5, 1.72, 2.2), bev=.1)  # the light inside, seen through eyes and mouth
    r.box("p", (0, .84, 2.75), (1.9, .34, .42), bev=.08); r.box("p", (0, .95, 1.95), (.46, .5, 1.2), bev=.09, taper=.7)  # brow, nose
    for x in LR:
        r.box("p", (x * .86, .8, 2.1), (.3, .34, 1.1), bev=.06); r.ball("d", (x * .46, .98, 2.3), (.12, .06, .16))
        r.box("p", (x * .58, .82, 1.6), (.7, .34, .34), (0, x * 8, 0), bev=.06)
        r.box("s", (x * 1.15, 0, 1.95), (.4, .8, 1.1), bev=.1); r.cyl("g", (x * 1.3, 0, 1.95), (x * 1.4, 0, 1.95), .28, n=12); r.ring("s", (x * 1.37, 0, 1.95), .32, .07, (1, 0, 0), n=14, k=5)
    r.box("p", (0, .86, .72), (1.8, .34, .4), bev=.07)
    for i in range(4):
        r.box("w", (-.42 + i * .28, .95, 1.3 - .08 * (i % 2)), (.18, .14, .3), bev=.03)
    for z, n in ((.95, 3), (2.6, 2)):
        for i in range(n):
            r.box("g", (-.5 + i / (n - 1), -.87, z), (.34, .08, .34), (0, 45, 0), bev=0)
    r.box("s", (0, 0, 3.18), (2.2, 1.9, .26), bev=.07)
    for i in range(9):
        x, y = turn(i, 9)
        a = V((x * .35, y * .3, 3.28)); b = a + V((x * .75, y * .7, .5 + .12 * (i % 2)))
        u = V((-y, x, 0)) * .2
        r.slab("#49b04a" if i % 2 else "#2f8a3d", [a - u * .5, a.lerp(b, .5) - u + V((0, 0, .12)), b, a.lerp(b, .5) + u + V((0, 0, .12)), a + u * .5], .06)
    r.gem("g", (0, 0, 3.72), .3, .62, n=6)


def coral(r):
    """An open clam with a glowing pearl, standing on coral."""
    hinge, n = V((0, -1.15, 1.55)), 13
    for half in LR:
        def rib(k):
            a = pi * (.04 + .92 * k / (n - 1)); out = V((cos(a) * 1.6, sin(a) * 2.3, 0))
            wave = .1 * (k % 2)
            tip = hinge + out + V((0, 0, (1.75 if half > 0 else -.1) * sin(a) ** .8 + half * wave))
            return [hinge.lerp(tip, u) + V((0, 0, half * .62 * sin(pi * u ** .8))) for u in (0, .22, .45, .7, .9, 1)]
        ribs = [rib(k) for k in range(n)]
        for k in range(n - 1):
            for i in range(5):
                q = [ribs[k][i], ribs[k][i + 1], ribs[k + 1][i + 1], ribs[k + 1][i]]
                r.slab("p" if k % 2 else "s", q[1:] if i == 0 else q, .12)
        r.tube("g", [p[-1] for p in ribs], .085, 6)
        r.tube("s", [p[3] + V((0, 0, half * .05)) for p in ribs], .06, 5)
    r.ball("s", hinge + V((0, -.02, 0)), (.75, .3, .34), n=12, k=7)
    r.ball("g", (0, .3, 1.98), .68, n=20, k=12); r.ball("#ff9db0", (0, .2, 1.42), (1.15, 1.15, .24), n=16, k=7)
    r.cyl("s", (0, -.1, 0), (0, -.1, .4), 1.2, .9, 14)
    for i in range(9):
        x, y = turn(i, 9, .2); h = .8 + .5 * (i * .618 % 1); c = ("#ff7f6a", "#ffb35c", "#c77dff")[i % 3]
        a = V((x * 1.0, y * 1.0 - .1, .2)); b = a + V((x * .4, y * .4, h * .7))
        r.tube(c, [a, a.lerp(b, .5) + V((0, 0, .05)), b], [.14, .11, .09], 6); r.ball(c, b, .13, n=7, k=5)
        for w in LR:
            e = a.lerp(b, .55); f = e + V((-y * w * .28, x * w * .28, .3)); r.cyl(c, e, f, .08, .06, 5); r.ball(c, f, .085, n=6, k=4)
    for x, y, z, q in ((.55, 1.0, 2.9, .13), (-.5, .9, 3.2, .17)):
        r.ball("g", (x, y, z), q, n=8, k=5)


SHAPES = {"forest": forest, "lake": lake, "swamp": swamp, "jungle": jungle, "coral": coral}
