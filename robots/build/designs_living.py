"""Living machines: smooth robots of curved armour plates (chosen by the user for all robots on 2026-12-13).

Every design draws into a normal Robot, so movement, checks and export stay the same. Tools: machine.py."""
from math import cos, pi, radians, sin

import numpy as np
from mathutils import Vector as V

from machine import Area, Machine, add, tube

LIVING = ("kettlebop", "cheetorque")  # old robots that use this file now; designs.py and motion.py read it
LIGHTS = ("*#ff4d7a", "*#ff9b3d", "*#ffe14d", "*#3df0a0", "*#3dd9ff", "*#c07bff")  # from tail to head
WING = ("#ff5c86", "#ff8a6b", "#ffa850", "#ffcb4d", "#f4e45c", "#a6ec7e", "#4fe9ae", "#45dcd6", "#58c2ff", "#a58cff")


def curve(pts, n=40):
    """A flowing line through points."""
    p = [V(q) for q in pts]; p = [p[0] * 2 - p[1]] + p + [p[-1] * 2 - p[-2]]; out = []; k = len(p) - 3
    for i in range(n + 1):
        u = i / n * k; j = min(int(u), k - 1); t = u - j; a, b, c, d = p[j:j + 4]; out.append(.5 * ((2 * b) + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t * t + (3 * b - a - 3 * c + d) * t ** 3))
    return out


def piece(name, points, faces, colour, smooth=True):
    return points, faces, colour


def pour_piece(r, colour, part, p):
    add(r, colour, p[0], p[1], part)


class Pieces:
    """Loose pieces, straight into a Robot."""

    def __init__(self, r):
        self.r = r

    def append(self, q):
        add(self.r, q[1][2], q[1][0], q[1][1], q[0])


# ---------------------------------------------------------------- Scrap
def kettlebop(r):
    """Kettlebop: an old copper kettle, all in one flowing line from its spout to its handle."""
    b = Machine(.036, .042)
    b.ball("body", (0, 0, 1.95), (1.3, 1.22, .98), k=.2).ball("body", (0, 0, 1.45), (1.12, 1.05, .6), k=.3)
    r.spout = sp = curve(((.85, 0, 1.55), (1.45, 0, 1.75), (1.8, 0, 2.3), (2.2, 0, 2.75)), 8); thick = (.5, .46, .4, .34, .3, .26, .23, .22, .25)
    for i in range(8): b.limb("body", sp[i], sp[i + 1], thick[i], thick[i + 1], k=.3 if i < 3 else .12)
    b.ball("body", sp[8] + V((.1, 0, .12)), (.2, .16, .2), (0, 40, 0), k=.08, cut=True)
    hd = curve(((-1.0, 0, 2.45), (-1.75, 0, 2.75), (-2.05, 0, 2.1), (-1.75, 0, 1.4), (-1.05, 0, 1.35)), 12)
    for i in range(12): b.limb("body", hd[i], hd[i + 1], .15 + .04 * abs(i - 6) / 6, .15 + .04 * abs(i - 5) / 6, k=.16, flat=1.0)
    b.ball("lid", (0, 0, 2.92), (.82, .8, .24), k=.05).limb("lid", (0, 0, 3.0), (0, 0, 3.3), .13, .1, k=.14).ball("lid", (0, 0, 3.42), (.24, .24, .2), k=.1)
    r_legs = []
    for i, a in enumerate((90, 215, 325)):
        d = V((cos(radians(a)), sin(radians(a)), 0)); n = f"leg{i}"; hip, knee, foot = d * .62 + V((0, 0, 1.15)), d * 1.12 + V((0, 0, .78)), d * 1.05 + V((0, 0, .2)); r_legs.append((n, hip)); b.limb(n, hip, knee, .25, .17, k=.2).limb(n, knee, foot, .17, .13, k=.1).ball(n, foot + d * .1 + V((0, 0, -.06)), (.27, .27, .14), k=.1)

    cop, dark, glass, hot, iron = "p", "d", "#0a0d12", "g", "s"
    face = Area().ball("", (0, 1.15, 2.0), (.86, .6, .43)); b.plate(glass, face, .05, None)
    b.plate(iron, Area().limb("", (0, 1.0, 2.0), (0, 1.3, 2.0), .01, .01).ball("", (0, 1.15, 2.0), (1.0, .62, .55)), .09)  # the frame of its window
    b.plate(cop, Area().ball("", (0, 0, 3.1), (.95, .95, .6)).limit((0, 0, 2.86), (0, 0, -1)), .03, None)
    b.plate(cop, Area().ball("", (0, 0, 2.1), (1.45, 1.45, 1.2)).limit((0, 0, 1.47), (0, 0, -1)).limit((0, 0, 2.8), (0, 0, 1)), .05, None, both=False)
    b.plate(cop, Area().limb("", sp[2], sp[5], .7, .55, k=.1).limit(sp[2], -(sp[3] - sp[2])).limit(sp[5], sp[6] - sp[5]), .05, None, both=False); b.plate(iron, Area().limb("", sp[6], sp[8] + V((.15, 0, .15)), .5, .6), .05, None, both=False)
    b.plate(iron, Area().limb("", hd[4], hd[8], .4, .4), .05, None, both=False); b.plate(cop, Area().ball("", (0, 0, 1.3), (1.6, 1.6, .9)).limit((0, 0, .7), (0, 0, -1)), .05, hot, both=False)
    for n, hip in r_legs: d = V((hip.x, hip.y, 0)).normalized(); b.plate(iron, Area().limb("", d * .85 + V((0, 0, 1.0)), d * 1.13 + V((0, 0, .7)), .3, .26), .05, None, both=False); b.plate(cop, Area().ball("", d * 1.15 + V((0, 0, .1)), (.42, .42, .28)), .04, None, both=False)
    eyes = Area()
    for x in (-1, 1):
        for q, top in ((.0, 1.98), (.17, 2.1), (.34, 2.24)): eyes.limb("", (x * (.22 + q), 1.2, 1.9), (x * (.22 + q), 1.2, top), .062, .062, k=.01)
    stains = Area()  # old copper turns green
    for c, q in (((-1.0, .85, 2.35), (.3, .34, .24)), ((1.35, .5, 1.45), (.24, .3, .2)), ((.5, -1.05, 2.2), (.36, .3, .26)), ((-.8, -.9, 1.3), (.3, .3, .2)), ((.35, .55, 3.05), (.3, .24, .16))): stains.ball("", c, q, k=.08)
    b.mark("#6fa593", stains, .078, both=False); r.hips = r_legs
    for x in (-1, 1):  # two heat meters
        one = Area(); one.shapes = [s for s in eyes.shapes if s[2][0] * x > 0]; one.through((0, 1.15, 2), (0, 1, 0)); b.mark(hot, one, .1, both=False, eye=(.12, 1, 0))
    b.pour(r, dark, 8000)


LEGS = {"front": ((.5, 1.4, 4.0), (.6, .85, 2.85), (.52, 1.3, 1.2), (.52, 1.4, .36)), "back": ((.46, -2.1, 4.2), (.7, -1.35, 2.95), (.5, -2.95, 1.75), (.5, -2.5, .34))}


def cheetorque(r):
    """Cheetorque: a cheetah shaped like a racing car, with an engine for a heart."""
    b = Machine(.046, .065); r.tail = tail = curve(((0, -2.7, 4.5), (0, -3.6, 4.0), (0, -4.6, 3.8), (0, -5.5, 4.3), (0, -6.2, 5.1)), 10)
    b.ball("body", (0, 1.1, 4.15), (.66, 1.5, 1.05), (8, 0, 0)).ball("body", (0, 2.0, 4.1), (.46, .62, .78), k=.3).ball("body", (0, -.8, 4.5), (.42, 1.5, .5), (-5, 0, 0), k=.4).ball("body", (0, -2.05, 4.45), (.56, .85, .68), k=.35).limb("body", (0, 1.6, 4.95), (0, -2.0, 4.9), .34, .3, k=.35)
    b.both("ball", "body", (.46, 1.42, 4.2), (.3, .62, .95), (14, 4, 0), k=.26); b.both("ball", "back{}", (.48, -1.9, 3.95), (.3, .68, .95), (-18, 4, 0), k=.28)
    for n, (hip, knee, hock, toe) in LEGS.items():
        q = (.34, .23, .14, .13) if n == "front" else (.42, .25, .13, .13); b.both("limb", n + "{}", hip, knee, q[0], q[1], k=.22); b.both("limb", n + "{}_low", knee, hock, q[1], q[2], k=.12); b.both("limb", n + "{}_shin", hock, toe, q[2], q[3], k=.08); f = V(toe); b.both("ball", n + "{}_foot", f + V((0, .2, -.12)), (.22, .42, .19), k=.12)
        for x, y in ((-.12, .52), (0, .6), (.12, .52)): b.both("ball", n + "{}_foot", f + V((x, y, -.2)), (.075, .17, .1), k=.05)
    b.limb("neck", (0, 1.75, 4.75), (0, 2.75, 5.65), .62, .42, k=.35); h = V((0, 3.2, 6.0)); b.ball("head", h, (.5, .62, .46), k=.2).limb("head", h + V((0, .3, -.06)), h + V((0, .92, -.2)), .31, .21, k=.2).ball("head", h + V((0, 1.12, -.1)), (.11, .09, .08), k=.06).both("ball", "head", h + V((.3, .2, -.16)), (.2, .36, .24), k=.14); b.both("limb", "head", h + V((.28, -.12, .28)), h + V((.46, -.36, .74)), .18, .07, k=.1, flat=1.15)
    for i in range(10): b.limb(f"tail{i // 2}", tail[i], tail[i + 1], .23 - .012 * i, .218 - .012 * i, k=.12)

    car, black, dark, glass, light, cream = "p", "s", "d", "#0a0d12", "g", "#ffe7bd"
    A = Area; b.plate(glass, A().ball("", h + V((.3, .62, .1)), (.34, .4, .17), (0, 18, -20)), .05, None)  # dark glass over its eyes
    b.plate(car, A().ball("", h + V((0, .1, .42)), (.36, 1.15, .4)), .05, None, ((0, 3.9, 6), (0, 2.8, 6), .06)); b.plate(black, A().ball("", h + V((0, 1.19, -.07)), (.14, .13, .12)), .04); b.plate(car, A().ball("", h + V((.46, .02, -.2)), (.36, .46, .3)), .07, None); b.plate(cream, A().ball("", h + V((0, .85, -.22)), (.5, .42, .28)), .05); b.plate(car, A().limb("", h + V((.33, -.18, .42)), h + V((.46, -.36, .74)), .25, .16), .04)
    b.plate(car, A().ball("", (.55, 1.42, 4.25), (.6, .72, 1.0), (14, 0, 0)), .1, light); b.plate(car, A().ball("", (.5, -2.0, 4.0), (.6, .85, 1.02), (-18, 0, 0)).limit((.12, 0, 0), (-1, 0, 0)).limit((0, -2.62, 0), (0, -1, 0)), .1, light, part="back{}")
    b.plate(black, A().limb("", (0, 2.3, 5.4), (0, -2.6, 5.3), .42, .4), .09, light)  # its spine
    for y, w in ((.45, .62), (-.25, .56), (-.92, .5)): b.plate(car, A().ball("", (.5, y, 4.35), (.8, .31, 1.25), (-16, 0, 0)), .06, None, ((0, y + .4, 4), (0, y - .4, 4), .05))  # ribs that overlap
    b.plate(cream, A().ball("", (0, 2.5, 4.0), (.62, .6, .85)), .08, light); na, nb = V((0, 1.75, 4.75)), V((0, 2.75, 5.65)); d = nb - na
    for q in (.38, .74): b.plate(car, A().limb("", na.lerp(nb, q - .1), na.lerp(nb, q + .1), .9, .9).limit(na.lerp(nb, q - .15), -d).limit(na.lerp(nb, q + .15), d), .05, None, (na.lerp(nb, q + .15), na.lerp(nb, q - .15), .05))
    for n, (hip, knee, hock, toe) in LEGS.items():
        hip, knee, hock, toe = V(hip), V(knee), V(hock), V(toe); b.plate(car, A().limb("", knee.lerp(hock, .14), knee.lerp(hock, .8), .3, .2), .06, light); b.plate(black, A().limb("", hock.lerp(toe, .12), hock.lerp(toe, .72), .22, .2), .05); b.plate(car, A().ball("", toe + V((0, .3, 0)), (.34, .5, .24)), .05)
    for i in range(9): a, c = tail[i], tail[i + 1]; b.plate(car if i % 2 == 0 else black, A().limb("", a, c, .5, .5).limit(a.lerp(c, .1), -(c - a)).limit(a.lerp(c, .92), c - a), .03, None, (a, c, .045))
    eyes = A().limb("", h + V((.17, .8, .05)), h + V((.45, .5, .2)), .03, .075, k=.02).through(h + V((.32, .65, .12)), (.62, .78, .1)); b.mark(light, eyes, .105, eye=(.62, .78, .1))
    tears = A().limb("", h + V((.2, .86, -.08)), h + V((.22, .98, -.3)), .035, .025, k=.01).through(h + V((.2, .9, -.2)), (.75, .6, 0)); b.mark(black, tears, .1)
    spots = A(); rng = np.random.default_rng(4)
    for y, z in ((1.75, 4.75), (1.35, 4.55), (1.0, 4.85), (1.5, 4.05), (1.1, 4.2), (.45, 4.7), (.5, 4.2), (-.2, 4.75), (-.25, 4.3), (-.95, 4.7), (-1.6, 4.65), (-2.0, 4.35), (-2.4, 4.5), (-1.7, 4.1), (-2.2, 3.85), (-1.75, 3.6), (1.45, 3.65)): spots.ball("", (.75, y, z), (.6, *(rng.uniform(.1, .15, 2))), (rng.uniform(-40, 40), 0, 0), k=.001)
    b.mark(black, spots.through((.7, 0, 4.3), (1, 0, 0), .4), .1)
    b.pour(r, dark, 11500)
    for x in (-1, 1):  # exhausts at its hips, and an engine that glows in its chest
        a = V((x * .5, -1.35, 4.55)); e = a + V((x * .22, -.85, .22)); pour_piece(r, black, f"back{x}", piece("pipe", *tube([a, a.lerp(e, .5) + V((x * .05, 0, .02)), e], [.13, .16, .19], 12), None)); pour_piece(r, light, f"back{x}", piece("fire", *tube([e - V((x * .03, -.1, .03)), e + V((x * .02, -.06, .015)), e + V((x * .14, -.6, .12))], [.13, .14, .0], 10), None))
    c = V((0, 2.66, 4.1)); pour_piece(r, light, "body", piece("core", *tube([c - V((0, .14, 0)), c, c + V((0, .07, 0))], [.2, .2, .14], 6), None, False))


# ---------------------------------------------------------------- Infinity
def eternadragon(r):
    """Eternadragon: pearl plates, gold edges, and wings of pure light."""
    b = Machine(.06, .075); tail = curve(((0, -1.9, 5.0), (0, -3.2, 4.5), (0, -4.6, 4.35), (0, -6.0, 4.9), (0, -7.3, 5.9)), 12); neck = curve(((0, 1.5, 5.5), (0, 2.6, 6.1), (0, 3.0, 7.2), (0, 3.5, 8.2)), 6); h = V((0, 3.95, 8.5))
    b.ball("body", (0, .75, 5.25), (.95, 1.5, 1.1), (14, 0, 0)).ball("body", (0, -.8, 5.1), (.72, 1.5, .78), k=.45).ball("body", (0, 1.6, 5.4), (.7, .75, .85), k=.35); b.both("ball", "body", (.6, .9, 5.95), (.5, .75, .5), k=.35)
    for i in range(12): b.limb(f"tail{i // 3}", tail[i], tail[i + 1], .62 - .047 * i, .573 - .047 * i, k=.2)
    for i in range(6): b.limb(f"neck{i // 3}", neck[i], neck[i + 1], .68 - .045 * i, .635 - .045 * i, k=.25)
    b.ball("head", h, (.52, .68, .46), k=.2).limb("head", h + V((0, .35, -.02)), h + V((0, 1.65, -.24)), .4, .22, k=.22).both("limb", "head", h + V((.2, .35, .24)), h + V((.36, .95, .06)), .14, .08, k=.12).both("ball", "head", h + V((.14, 1.6, -.06)), (.13, .2, .11), k=.1).both("ball", "head", h + V((.36, -.05, -.16)), (.22, .42, .28), k=.15)
    b.limb("jaw", h + V((0, .2, -.42)), h + V((0, 1.45, -.72)), .24, .13, k=.1).both("limb", "jaw", h + V((.2, .15, -.34)), h + V((.1, 1.35, -.7)), .13, .08, k=.1)
    joints = {}
    for n, y, z, q in (("front", 1.35, 4.85, .3), ("back", -1.45, 4.7, .42)):
        hip = V((.62, y, z)); knee = hip + V((.3, .5 if n == "front" else .75, -.85)); foot = knee + V((-.02, -.55 if n == "front" else -1.15, -.75)); joints[n] = (hip, knee, foot); b.both("limb", n + "{}", hip, knee, q, q * .62, k=.25); b.both("limb", n + "{}", knee, foot, q * .6, q * .38, k=.1); b.both("ball", n + "{}", foot + V((0, .12, -.08)), (.2, .32, .15), k=.1)
        for x in (-.15, 0, .15): b.both("limb", n + "{}", foot + V((x, .3, -.1)), foot + V((x * 1.5, .72, -.32)), .075, .02, k=.05)

    white, gold, dark, glass, hot, A = "p", "s", "d", "#0a0d12", "*#ff3d8a", Area; aura = lambda y: LIGHTS[max(0, min(5, int((y + 7.5) / 12 * 6)))]
    b.plate(glass, A().ball("", h + V((.36, .6, .1)), (.28, .45, .15), (6, 20, -14)), .05); b.plate(gold, A().limb("", h + V((0, .1, .55)), h + V((0, 1.8, .05)), .2, .13), .1); b.plate(white, A().ball("", h + V((.28, .2, .42)), (.42, .75, .32)), .07); b.plate(white, A().ball("", h + V((.2, 1.2, -.05)), (.36, .75, .22)), .06); b.plate(white, A().ball("", h + V((.5, -.1, -.2)), (.4, .55, .4)), .08, aura(4)); b.plate(gold, A().limb("", h + V((0, .4, -.95)), h + V((0, 1.6, -.95)), .3, .24), .05)
    b.plate(gold, A().ball("", (0, 2.3, 5.0), (.46, .62, .75)), .12, aura(2)); b.plate(white, A().ball("", (.85, .95, 5.95), (.75, .9, .72)), .12, aura(1)); b.plate(white, A().ball("", (.62, -1.4, 4.85), (.5, .8, .75)), .1, aura(-1.5))
    for i in range(4): y = 1.2 - i * .78; b.plate(gold, A().ball("", (0, y, 4.15), (.55, .36, .55)), .07, None, ((0, y + .4, 4), (0, y - .4, 4), .05)); b.plate(white, A().ball("", (.7, y - .2, 5.15), (.75, .37, .95), (-14, 0, 0)), .06, None, ((0, y + .3, 5), (0, y - .6, 5), .07))
    b.plate(gold, A().limb("", (0, 1.7, 6.4), (0, -1.9, 5.8), .3, .26), .12, aura(0))
    for path, n, belly in ((neck, 6, 1), (tail, 12, -1)):
        for i in range(n):
            a, c = path[i], path[i + 1]; d = c - a; way = (a, c) if path is tail else (c, a); under = V((0, d.z, -d.y)).normalized() * (1 if path is neck else -1); under = under if (under.y > 0 if path is neck else under.z < 0) else -under; th = (.68 - .045 * i) if path is neck else (.62 - .047 * i)
            b.plate(gold, A().limb("", a + under * th, c + under * th, th * .62, th * .58).limit(a.lerp(c, .04), -d).limit(a.lerp(c, .96), d), .05, None, (*way, .05)); b.plate(white, A().limb("", a, c, th + .3, th + .3).limit(a.lerp(c, .04), -d).limit(a.lerp(c, .96), d), .04, aura(a.y) if i % 3 == 1 else None, (*way, .08))
    for n, (hip, knee, foot) in joints.items(): b.plate(white, A().limb("", hip.lerp(knee, .25), hip.lerp(knee, .85), .42, .3), .07); b.plate(gold, A().ball("", knee, (.27, .27, .22)), .07); b.plate(white, A().limb("", knee.lerp(foot, .3), knee.lerp(foot, .8), .26, .2), .06); b.plate(gold, A().ball("", foot + V((0, .35, -.12)), (.4, .5, .26)), .04)
    b.mark(hot, A().limb("", h + V((.26, .86, .02)), h + V((.46, .42, .17)), .03, .075, k=.02).through(h + V((.36, .64, .1)), (.85, .5, .1)), .105, eye=(.85, .5, .1))
    b.pour(r, dark, 15000); more = Pieces(r); ivory = "w"
    for x in (-1, 1):
        for q, (l, up_) in enumerate(((1.0, 1.0), (.62, .35))): pts = curve((h + V((x * .3, -.3, .3 - q * .3)), h + V((x * .62, -1.0 * l - .1, .62 * up_ + .1)), h + V((x * .72, -2.0 * l, .7 * up_ + .1)), h + V((x * .5, -2.9 * l, 1.5 * up_ + .1))), 12); more.append(("head", piece("horn", *tube(pts, [.2 * (1 - .4 * q) * (1 - (i / 12) ** 1.6) + .004 for i in range(13)], 12), gold)))
        for k in range(5): a = h + V((x * (.2 - k * -.018), 1.5 - k * .22, -.36 + k * .0)); l = .4 if k == 0 else .2; more.append(("head", piece("tooth", *tube([a, a + V((0, .03, -l * .5)), a + V((0, -.03, -l))], [.06, .045, 0], 8), ivory)))
        for k in range(4): a = h + V((x * (.11 + k * .02), 1.36 - k * .22, -.66 + k * .04)); l = .3 if k == 0 else .16; more.append(("jaw", piece("tooth", *tube([a, a + V((0, .03, l * .5)), a + V((0, -.02, l))], [.045, .035, 0], 8), ivory)))
    ridge = [*reversed(neck), *(V((0, y, z)) for y, z in ((.9, 5.75), (.1, 5.6), (-.8, 5.45), (-1.5, 5.3))), *tail[:11]]  # a crest of light from its neck to its tail
    for i, p in enumerate(ridge[1:], 1):
        a, c = ridge[i - 1], ridge[min(i + 1, len(ridge) - 1)]; d = (c - a).normalized(); n = V((0, d.z, -d.y)); n = n if n.z > 0 or (abs(n.z) < .3 and n.y < 0) else -n; q = .95 - .035 * abs(i - 5); root = p + n * max(.16, .55 - .022 * abs(i - 4)); pts = curve((root, root + n * .42 * q + d * .2 * q, root + n * .72 * q + d * .75 * q), 7); v, f = tube(pts, [.15 * q * (1 - (k / 7) ** 1.5) + .003 for k in range(8)], 8); on = f"neck{1 if i < 4 else 0}" if i < 7 else "body" if i < 12 else f"tail{min(3, (i - 12) // 3)}"; more.append((on, piece("crest", [V((e.x * .45, e.y, e.z)) for e in v], f, LIGHTS[i * 6 // len(ridge)])))
    # Wings: golden arms with a skin of light between the fingers, which bends
    wings = {}
    for x in (-1, 1):
        s, el, w = V((x * .85, .85, 6.2)), V((x * 2.9, 1.15, 8.3)), V((x * 4.7, 1.0, 9.2)); wings[x] = (s, el); arm = curve((s - V((x * .3, .1, .2)), s + V((x * 1.0, .25, .75)), el, w), 16)
        for part, rng_, r0, r1 in ((f"wing{x}", range(0, 12), .3, .17), (f"tip{x}", range(11, 17), .18, .09)): pts = [arm[i] for i in rng_]; more.append((part, piece("arm", *tube(pts, [r0 + (r1 - r0) * i / (len(pts) - 1) for i in range(len(pts))], 14), gold)))
        ends = [V((x * 8.2, .4, 10.4)), V((x * 8.3, -1.5, 9.1)), V((x * 7.0, -3.0, 7.9)), V((x * 5.0, -3.7, 7.1)), V((x * 2.9, -3.5, 6.5)), V((x * .75, -2.2, 5.9))]; roots = [w, w, w, el.lerp(w, .55), el, s]; fingers = []
        for i, (a, e) in enumerate(zip(roots, ends)):
            c = a.lerp(e, .5) + V((0, .25, .55 if i < 5 else .1)); pts = curve((a, c, e), 14); fingers.append(pts)
            if i < 5: more.append((f"tip{x}", piece("finger", *tube(pts, [.1 * (1 - (j / 14)) + .012 for j in range(15)], 8), gold)) if i != 4 else (f"wing{x}", piece("finger", *tube(pts, [.1 * (1 - (j / 14)) + .012 for j in range(15)], 8), gold)))
        v, f, c, t = [], [], [], []; n = 9
        for i in range(5):
            o = len(v)
            for j in range(15):
                for k in range(n):
                    u = k / (n - 1); q = fingers[i][j].lerp(fingers[i + 1][j], u); scoop = 4 * u * (1 - u); q = q.lerp(fingers[i][0].lerp(fingers[i + 1][0], u), .2 * scoop * (j / 14) ** 2) - V((0, 0, .22 * scoop * (j / 14) ** .5)); v.append(q)
            f += [(o + j * n + k, o + j * n + k + 1, o + (j + 1) * n + k + 1, o + (j + 1) * n + k) for j in range(14) for k in range(n - 1)]
        for i in range(5):
            for half in (0, 1):  # two bands of colour between every two fingers
                col = [k + half * 4 for k in range(5)]; vs = [v[i * 135 + j * 9 + k] for j in range(0, 15, 2) for k in col]; fs = [(q * 5 + k, q * 5 + k + 1, q * 5 + k + 6, q * 5 + k + 5) for q in range(7) for k in range(4)]; back = [V(p) - V((0, 0, .03)) for p in vs]; n_ = len(vs)
                more.append((f"tip{x}" if i < 4 else f"wing{x}", piece("membrane", vs + back, fs + [tuple(n_ + e for e in f_[::-1]) for f_ in fs], WING[i * 2 + half])))
    for j, (z, w) in enumerate(((.0, 1.0), (.9, .75), (-.9, .75))): e = tail[12]; pts = curve((e + V((0, .5, 0)), e + V((0, -.7, .25 + z * .7)), e + V((0, -2.1 * w, .75 + z * 1.5))), 10); more.append(("tail3", piece("fan", *tube(pts, [.24 * w * sin(pi * min(1, .12 + i / 10)) + .004 for i in range(11)], 10), LIGHTS[(0, 3, 5)[j]])))
    r.wings, r.joints, r.neck, r.tail, r.h = wings, joints, neck, tail, h
