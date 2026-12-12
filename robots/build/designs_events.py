"""The 6 robots that only come from events. Same rules as designs.py, which loads this file."""
from math import cos, pi, sin

from designs import LR, V


def around(n, off=0):
    """n directions spread evenly over a ball."""
    for i in range(n):
        z = 1 - 2 * (i + .5) / n
        t = i * 2.39996 + off
        q = (1 - z * z) ** .5
        yield V((cos(t) * q, sin(t) * q, z))


def plate(r, m, c, d, R, size, th, n=6, turn=0):
    """A flat stone lying on a ball."""
    _, u, v = r.basis(d)
    r.slab(m, [c + d * R + (u * cos(turn + 2 * pi * i / n) + v * sin(turn + 2 * pi * i / n)) * size for i in range(n)], th)


def flash(r, m, top, size, th):
    """A flash of lightning hanging from a point, seen from the side."""
    top = V(top)
    p = lambda y, z: top + V((0, y * size, z * size))
    r.slab(m, [p(-.2, .15), p(.22, .15), p(.12, -.42), p(-.3, -.42)], th)
    r.slab(m, [p(-.12, -.3), p(.4, -.3), p(-.16, -1.15)], th)


def thunderam(r):
    c = V((0, -.25, 3.15))
    r.tag = "body"
    r.ball("p", c, (1.2, 1.6, 1.0), n=16, k=10)
    for i, d in enumerate(around(17)):
        q = (.66, .55, .74, .6)[i % 4]
        m = "p" if d.z < .25 else "#8d99b8"  # lighter where the sun would be
        r.ball(m, c + V((d.x * 1.15, d.y * 1.6, d.z * .95)), q, n=9, k=5)
    for x in LR:  # flashes that hang out of the cloud
        flash(r, "g", c + V((x * 1.25, -.2, -.75)), 1.0, .2)
        flash(r, "g", c + V((x * .95, -1.95, -.35)), .7, .16)
    r.tag = "tail"
    for y, z, q in ((-2.05, .3, .42), (-2.4, .45, .3), (-2.62, .62, .2)):
        r.ball("#8d99b8", c + V((0, y, z)), q, n=9, k=6)
    r.tag = "head"
    h = c + V((0, 2.35, .75))
    r.cyl("s", c + V((0, 1.1, .3)), h, .5, .5, 10)
    r.ball("s", h, (.68, .75, .72), n=14, k=9)
    r.ball("s", h + V((0, .68, -.32)), (.46, .62, .42), n=12, k=8)
    r.ball("d", h + V((0, 1.24, -.22)), (.24, .14, .16))
    r.tube("d", [h + V((-.25, 1.13, -.5)), h + V((0, 1.24, -.56)), h + V((.25, 1.13, -.5))], .04, 5)
    for d in (V((0, -.05, .62)), V((.34, -.2, .52)), V((-.34, -.2, .52)), V((0, .3, .6))):
        r.ball("#8d99b8", h + d, .34, n=8, k=5)
    for x in LR:
        r.eye(h + V((x * .46, .46, .14)), .23, (x * .5, 1, 0))
        # A copper coil for a horn, turning out and forwards
        o, pts = h + V((x * .72, -.15, .22)), []
        for i in range(21):
            a, q = i / 20 * 2 * pi * 1.6, .86 - .62 * i / 20
            pts.append(o + V((x * (.05 + .75 * i / 20), -q * cos(a) * .95 - .1, q * sin(a))))
        r.tube("#c98245", pts, [.24 - .13 * i / 20 for i in range(21)], 7)
        for i in (2, 6, 10, 14):
            d = (pts[i + 1] - pts[i]).normalized()
            r.ring("g", pts[i], .25 - .13 * i / 20, .05, d, n=8, k=3)
        r.ball("g", pts[-1], .2, n=10, k=6)
    for x in LR:
        for name, y in (("front", .85), ("back", -1.35)):
            hip, knee, foot = V((x * .68, y, 2.6)), V((x * .68, y + (.12 if y > 0 else -.16), 1.35)), V((x * .68, y, .25))
            r.tag = f"{name}{x}"
            r.ball("s", hip, .4, n=9, k=5); r.cyl("s", hip, knee, .32, .22, 9)
            r.tag = f"{name}{x}_low"
            r.ball("d", knee, .23); r.cyl("s", knee, foot, .19, .17, 8)
            r.ring("g", knee.lerp(foot, .55), .2, .05, n=9, k=3)
            r.tag = f"{name}{x}_foot"
            r.cyl("d", foot - V((0, 0, .25)), foot + V((0, 0, .1)), .32, .22, 10)


def frostusk(r):
    ice = "#cfefff"
    c = V((0, -.5, 1.55))
    r.tag = "body"
    r.ball("p", c, (1.75, 2.0, 1.5), n=20, k=12)
    r.ball(ice, c + V((0, .35, -.3)), (1.5, 1.75, 1.2), n=16, k=9)
    # Ice blocks frozen onto its back
    for x, y, z, q, a in ((0, -.1, 1.45, 1.0, 12), (.85, -.55, 1.05, .8, -28), (-.85, -.35, 1.1, .85, 30), (.1, -1.25, 1.05, .8, 40), (-.75, -1.35, .55, .6, 15), (.8, -1.4, .5, .6, -20), (1.25, .35, .75, .55, 20), (-1.25, .4, .75, .55, -15)):
        r.box(ice if q < .84 else "#a9ddf7", c + V((x, y, z)), (q, q * .9, q), (a, a * .6, a * 1.7), bev=.07)
    for x, y, q in ((.35, -.45, 1.0), (-.4, -.8, .8), (.05, .45, .7)):
        r.cyl("g", c + V((x, y, 1.3)), c + V((x * 1.4, y - .3, 1.65 + q)), .24, .0, 6)
    r.tag = "tail"
    t = c + V((0, -1.75, -.85))
    r.cyl("p", t + V((0, .3, .1)), t - V((0, .6, .15)), .55, .3, 12)
    for x in LR:
        r.ball("s", t + V((x * .5, -.95, -.35)), (.42, .7, .16), (0, 0, x * 28), n=12, k=6)
    r.tag = "head"
    h = c + V((0, 1.75, 1.25))
    r.ball("p", h, (1.1, 1.0, 1.0), n=18, k=11)
    r.cyl("p", c + V((0, .6, .5)), h, 1.2, .9, 16)
    for x in LR:
        r.ball("w", h + V((x * .42, .82, -.28)), (.52, .45, .4), n=12, k=8)
        for i, z in enumerate((-.12, -.28, -.44)):
            r.cyl("d", h + V((x * .75, 1.05, z)), h + V((x * 1.45, 1.0, z - .12 + i * -.06)), .025, n=4)
        r.eye(h + V((x * .52, .74, .3)), .25, (x * .4, 1, .1))
        r.box(ice, h + V((x * .52, .72, .68)), (.5, .22, .16), (0, x * 18, 0), bev=.04)
        r.cyl("w", h + V((x * .42, 1.0, -.5)), h + V((x * .46, 1.12, -.85)), .22, .2, 10)
        r.cyl("g", h + V((x * .46, 1.12, -.85)), h + V((x * .6, 1.45, -2.25)), .2, 0, 10)
    r.ball("d", h + V((0, 1.22, -.08)), (.24, .14, .17))
    for x, q in ((0, .62), (.36, .42), (-.36, .42)):  # a crown of icicles
        r.cyl("g", h + V((x, -.05, .82)), h + V((x * 1.35, -.15, 1.02 + q)), .17, 0, 6)
    for x in LR:
        r.tag = f"flipper{x}"
        s = V((x * 1.45, .55, 1.05))
        r.ball("p", s, .45, n=12, k=7)
        r.ball("s", s + V((x * .75, .25, -.72)), (.85, .5, .17), (0, x * 38, x * 12), n=14, k=7)


def glimmerbat(r):
    c = V((0, 0, 2.6))
    r.tag = "body"
    r.ball("p", c, (.95, .85, 1.15), n=16, k=11)
    r.ball("s", c + V((0, .22, -.12)), (.72, .7, .88), n=14, k=9)
    for i in range(3):  # ribs of light
        z = .25 - i * .38
        w = .58 - abs(i - 1) * .1
        r.tube("g", [c + V((-w, .62 - .06 * i, z + .1)), c + V((0, .98 - .02 * abs(i - 1), z - .08)), c + V((w, .62 - .06 * i, z + .1))], .055, 6)
    for x in LR:
        r.cyl("d", c + V((x * .35, .05, -1.0)), c + V((x * .38, .15, -1.45)), .11, .09, 8)
        for q in (-.16, 0, .16):
            r.cyl("g", c + V((x * .38 + q * .5, .15, -1.4)), c + V((x * .38 + q, .42, -1.6)), .055, .02, 5)
    r.tag = "head"
    h = c + V((0, .12, 1.55))
    r.ball("p", h, (1.1, .92, .88), n=18, k=11)
    for x in LR:
        r.ball("d", h + V((x * .45, .6, .08)), (.45, .34, .45), n=14, k=8)
        r.ball("g", h + V((x * .46, .74, .08)), (.34, .28, .34), n=14, k=8)
        r.ball("d", h + V((x * .44, 1.0, .1)), (.12, .06, .2))
        a, b, t = h + V((x * .25, 0, .7)), h + V((x * .98, -.05, .4)), h + V((x * 1.05, -.1, 1.95))
        r.slab("p", [a, b, t], .22)
        r.tube("g", [a + V((0, .06, .05)), t, b + V((x * .04, .06, 0))], .065, 6)
        r.slab("s", [a.lerp(t, .15) + V((x * .13, .14, 0)), b.lerp(t, .15) + V((-x * .13, .14, 0)), t - V((0, -.1, .35))], .06)
        r.cyl("w", h + V((x * .2, .82, -.38)), h + V((x * .2, .9, -.72)), .09, 0, 6)
    r.ball("g", h + V((0, .92, -.18)), (.13, .1, .09))
    for x in LR:
        # Two wing halves: black skin with a neon frame
        s, e, tip = c + V((x * .92, -.1, .55)), c + V((x * 2.35, -.2, 1.35)), c + V((x * 4.3, -.3, .75))
        low, mid = c + V((x * 1.15, -.13, .2)), c + V((x * 2.2, -.2, -.55))
        r.tag = f"wing{x}"
        r.ball("d", s, .2)
        r.slab("p", [s, e, mid, c + V((x * 1.7, -.17, .02)), low], .09)
        r.tube("g", [s, s.lerp(e, .5) + V((0, 0, .08)), e], .085, 7)
        r.tube("g", [e, mid], .055, 6)
        r.tube("g", [mid, c + V((x * 1.7, -.17, .02)), low, s], .05, 6)
        r.tag = f"wing{x}_tip"
        r.ball("g", e, .17)
        r.slab("p", [e, tip, c + V((x * 3.25, -.25, .05)), mid], .09)
        r.tube("g", [e, e.lerp(tip, .5) + V((0, 0, .1)), tip], .075, 7)
        r.tube("g", [tip, c + V((x * 3.25, -.25, .05)), mid], .05, 6)
        r.tube("g", [e, c + V((x * 3.25, -.25, .05))], .045, 6)
        r.cyl("g", e, e + V((x * .12, 0, .45)), .08, 0, 6)


def coin(r, c, R, ax=(0, 1, 0)):
    c, ax = V(c), V(ax).normalized()
    r.cyl("s", c - ax * .07, c + ax * .07, R, n=16)
    r.cyl("g", c - ax * .09, c + ax * .09, R * .68, n=12)


def goldoink(r):
    c = V((0, -.1, 2.3))
    r.tag = "body"
    r.ball("p", c, (1.65, 1.95, 1.55), n=22, k=13)
    r.box("s", c + V((0, -.15, 1.5)), (.62, 1.5, .2), bev=.05)
    r.box("d", c + V((0, -.15, 1.56)), (.26, 1.15, .16), bev=0)
    r.ring("s", c + V((0, -.35, 0)), 1.6, .09, (0, 1, 0), n=26, k=6)
    for x in LR:  # a coin pressed into each side
        coin(r, c + V((x * 1.6, .25, .1)), .62, (1, 0, 0))
    r.tag = "head"
    h = c + V((0, 1.65, .3))
    r.ball("p", h, (1.1, .95, 1.0), n=16, k=10)
    r.cyl("s", h + V((0, .75, -.15)), h + V((0, 1.25, -.18)), .5, .54, 16)
    for x in LR:
        r.ball("d", h + V((x * .2, 1.25, -.16)), (.11, .07, .17))
        r.eye(h + V((x * .52, .72, .32)), .24, (x * .4, 1, .1))
        r.slab("s", [h + V((x * .35, .1, .85)), h + V((x * .98, .05, .5)), h + V((x * 1.02, .35, 1.4))], .16)
        r.ball("#ff9d6e", h + V((x * .78, .62, -.12)), (.16, .12, .12))
    r.tube("d", [h + V((-.35, .85, -.62)), h + V((0, .93, -.72)), h + V((.35, .85, -.62))], .045, 5)
    r.tag = "tail"
    b = c + V((0, -1.85, .35))
    r.tube("s", [b + V((.26 * sin(i * .75), -.09 * i, .26 * cos(i * .75) - .26)) for i in range(13)], [.13 - .006 * i for i in range(13)], 7)
    for x in LR:
        for name, y in (("front", .85), ("back", -1.05)):
            r.tag = f"{name}{x}"
            r.cyl("p", (x * .85, y, 1.5), (x * .88, y, .42), .46, .38, 12)
            r.tag = f"{name}{x}_foot"
            r.cyl("s", (x * .88, y, 0), (x * .88, y, .42), .42, .36, 12)
    # Three coins jump out of the slot, one after the other
    for i, y in enumerate((-.5, -.15, .2)):
        r.tag = f"coin{i}"
        coin(r, c + V((0, y, 1.1)), .34, (1, 0, 0))


def meteordillo(r):
    c = V((0, 0, 2.2)); R = 1.75
    r.middle, r.big = c, 2.0
    front = V((0, 1, -.05)).normalized()
    r.tag = "ball"
    r.ball("g", c, R, n=20, k=13)  # the fire between the stones
    for i, d in enumerate(around(64)):
        if d.dot(front) > .8:
            continue
        plate(r, "p" if i % 3 else "s", c, d, R + .1, .4 + .05 * (i % 3), .3, 6 if i % 2 else 5, i)
        if i % 7 == 2:
            r.cyl("s", c + d * (R + .1), c + d * 2.12, .26, .05, 5)
    skin = "#e8a06a"
    r.ball(skin, c + front * .62, (1.38, 1.26, 1.34), n=18, k=10)
    r.cyl(skin, c + front * 1.6, c + front * 2.06 + V((0, 0, -.15)), .4, .17, 10)
    r.ball("d", c + front * 2.1 + V((0, 0, -.15)), .15)
    for x in LR:
        r.eye(c + V((x * .48, 1.66, .4)), .27, (x * .2, 1, 0))
        r.ball("s", c + V((x * .68, 1.4, 1.0)), (.22, .17, .46), (0, x * 24, 0), n=9, k=6)
        r.ball("s", c + V((x * .55, 1.55, -.7)), (.24, .26, .2), n=9, k=6)
        for q in (-.12, 0, .12):
            r.cyl("w", c + V((x * .55 + q, 1.7, -.72)), c + V((x * .55 + q, 1.95, -.82)), .05, 0, 5)
    # The comet tail hangs in the air behind the ball and doesn't roll
    for i, (x, z, y, q) in enumerate(((0, .35, -3.5, .62), (.85, .75, -3.2, .46), (-.85, .7, -3.2, .46), (.6, -.35, -3.25, .42), (-.6, -.4, -3.25, .42))):
        r.tag = f"flame{i}"
        p = V((x, y + .6, c.z + z))
        r.ball("#ff7a1c", p, (q * .8, q, q * .8), n=10, k=6)
        r.cyl("#ff7a1c", p - V((0, q * .3, 0)), p + V((x * .2, -q * 2.9, .25)), q * .75, 0, 8)
        r.cyl("g", p + V((0, q * .5, 0)), p + V((0, q * 1.15, 0)), q * .45, q * .1, 8)


def titanling(r):
    c = V((0, -.1, 3.5))
    r.tag = "body"
    r.box("p", c + V((0, 0, .35)), (2.7, 1.75, 1.9), (-8, 0, 0), bev=.22, taper=1.12)
    r.box("s", c + V((0, -.12, -.95)), (1.6, 1.25, .95), bev=.15)
    r.cyl("d", c + V((0, .75, .4)), c + V((0, 1.06, .38)), .62, .56, 8)
    r.ball("g", c + V((0, 1.0, .38)), (.44, .2, .44), n=14, k=8)
    for x in LR:
        for i in range(2):
            r.box("g", c + V((x * .98, .98 - i * .02, .62 - i * .42)), (.42, .1, .13), (-8, 0, x * -6), bev=0)
        r.cyl("d", c + V((x * .6, -.95, .7)), c + V((x * .72, -1.35, 1.55)), .26, .2, 10)  # chimneys
        r.ball("g", c + V((x * .72, -1.36, 1.58)), .17)
    r.tag = "head"
    h = c + V((0, .62, 1.75))
    r.cyl("d", h - V((0, .1, .65)), h, .42, n=10)
    r.box("s", h, (1.3, 1.15, .9), bev=.16)
    r.box("p", h + V((0, .08, .46)), (1.45, 1.25, .26), bev=.08)
    r.box("d", h + V((0, .56, .06)), (1.06, .16, .46), bev=.05)
    r.ball("g", h + V((0, .62, .06)), (.27, .16, .22), n=12, k=8)
    r.box("d", h + V((0, .56, -.3)), (.7, .12, .12), bev=0)
    for x in LR:
        r.cyl("p", h + V((x * .6, -.1, .4)), h + V((x * .98, -.2, 1.1)), .2, 0, 6)  # small horns
    for x in LR:
        s, e, w = V((x * 1.75, 0, 4.35)), V((x * 2.45, -.3, 2.75)), V((x * 2.25, .65, 1.1))
        r.tag = f"arm{x}"
        r.ball("p", s, .82, n=14, k=9)
        r.ring("g", s, .84, .06, (1, 0, 0), n=20, k=4)
        r.cyl("d", s, e, .42, .36, 10)
        r.tag = f"arm{x}_low"
        r.ball("s", e, .45, n=12, k=7)
        r.cyl("p", e, w, .48, .74, 12)
        r.tag = f"arm{x}_foot"
        r.box("s", w + V((0, .08, -.45)), (1.45, 1.5, 1.25), bev=.2)
        for i in range(4):
            r.box("p", w + V((-.5 + i * .333, .86, -.5)), (.29, .32, .85), bev=.06)
        r.box("g", w + V((0, .08, .2)), (.8, .8, .1), bev=0)
        hip, knee, foot = V((x * .52, -.45, 2.15)), V((x * .58, -.25, 1.2)), V((x * .58, -.45, .25))
        r.tag = f"leg{x}"
        r.ball("d", hip, .36); r.cyl("s", hip, knee, .32, .27, 10)
        r.tag = f"leg{x}_low"
        r.ball("d", knee, .28); r.cyl("p", knee, foot, .3, .36, 10)
        r.tag = f"leg{x}_foot"
        r.box("d", foot + V((0, .14, -.1)), (.78, 1.0, .3), bev=.06)
