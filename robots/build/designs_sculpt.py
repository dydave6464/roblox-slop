"""Robots sculpted from anatomy, with a painted metal texture (sculpt.py)."""
from math import cos, pi, radians, sin

import numpy as np
from mathutils import Vector as V

from machine import add
from sculpt import Ball, Disc, Poly, Wheel, armour_plate, grain, lock, tube, Loft, Sculpture, claw, finish_lights, hexes, least, most, scales, smooth


def plane(at, way):
    a, n = np.array(at, np.float32), np.array(V(way).normalized(), np.float32); return lambda P, info=None: (P - a) @ n


def both_of(*f): return lambda P, info=None: np.max([g(P, info) for g in f], 0)


def lapped(S, A, long, high, lean=.3):
    """Armour that lies over the next piece, like the tail of a lobster."""
    u = (S + lean * A) / long; f = u % 1; return high * ((1 - f) * smooth(0, .09, f)), np.floor(u)


def line(M, wide, deep): return deep * np.exp(-(M / wide) ** 2)


def blend(colour, other, where): return colour * (1 - where[:, None]) + other * where[:, None]


def reactosaur(r):
    """A T-rex in lapped steel, with a reactor behind its ribs."""
    r.lights = []; s = Sculpture(r, 11000, 1024); iron, plum, dark, pale, brass = hexes("#4c5c74", "#6a4fc0", "#20242d", "#8b9bb4", "#a08cf0")
    spine = [(0, -7.3, 5.75, .05, .05, .05), (0, -6.2, 5.05, .2, .2, .2), (0, -5.1, 4.62, .36, .36, .38), (0, -3.9, 4.45, .54, .55, .6), (0, -2.7, 4.5, .78, .76, .85), (0, -1.5, 4.72, 1.02, 1.0, 1.1), (0, -.4, 4.95, 1.12, 1.12, 1.25), (0, .7, 5.2, 1.26, 1.1, 1.5), (0, 1.55, 5.62, 1.16, .95, 1.4), (0, 2.1, 6.25, .86, .78, 1.05), (0, 2.4, 6.95, .66, .68, .8), (0, 2.62, 7.6, .6, .55, .6)]
    r.path = [V((0, -1.4, 4.7)), V((0, -2.7, 4.35)), V((0, -3.9, 4.25)), V((0, -5.1, 4.5))]; neck = plane((0, 2.0, 6.15), (0, .45, .9)); cuts = [plane((0, y, 4.5), (0, 1, 0)) for y in (-1.75, -3.0, -4.3)]; inv = lambda f: lambda P, i=None: -f(P, i)
    # ------------------------------------------------ leg
    thigh = [(.8, -.75, 5.35, .22, .45, .5), (1.02, -.45, 4.85, .46, .85, .85), (1.2, .05, 4.1, .52, .86, .86), (1.32, .5, 3.35, .42, .6, .62), (1.37, .82, 2.72, .31, .4, .4)]
    shank = [(1.37, .85, 2.75, .31, .37, .37), (1.37, .6, 2.3, .32, .34, .44), (1.35, .05, 1.8, .24, .26, .34), (1.33, -.52, 1.36, .17, .2, .22), (1.32, -.62, 1.12, .19, .22, .24), (1.31, -.45, .75, .18, .17, .2), (1.3, -.22, .42, .24, .2, .22)]
    up_ = Loft(thigh, side=(1, 0, 0)); hip = plane((1.37, .8, 2.85), (0, .35, -1))

    def spine_at(P, info): return info[0], info[1]

    def armour(P, D, info):
        S, A = info; size = np.clip(S / 5, .25, 1); lap, _ = lapped(S, A, .72, .1); top = smooth(1.32, 1.22, A); belly = smooth(2.25, 2.35, A); low, _ = lapped(S, A, .4, .06, 0); side, _ = lapped(S, A, 1.44, .035, -.18)
        D = D - size * (top * (lap + .05) + belly * low + (1 - top) * (1 - belly) * side); D = D + line(A - 1.28, .035, .05 * size) + line(A - 2.3, .03, .04 * size)
        for f in (*cuts, neck): D = D + line(f(P), .045, .07)
        socket = most(up_.at(P) - .07, -(D + .28), .03); return most(D, -socket, .04)

    def trunk_paint(Q, N, info):
        S, A = info; c = np.repeat(iron[None], len(Q), 0); top = smooth(1.29, 1.27, A); belly = smooth(2.29, 2.31, A); c = blend(c, plum, top); c = blend(c, dark * 1.5, belly); _, row = lapped(S, A, .72, 1); c = c * (1 + .1 * ((row % 2) * 2 - 1) * top)[:, None]
        mid = (1 - top) * (1 - belly); stripe = smooth(.28, .34, np.sin((S + .5 * A) * 4.36)) * smooth(1.95, 1.5, A) * mid; fin = np.min([f.at(Q) for f in fins], 0); fin = smooth(.02, .0, fin) * (Q[:, 0] < .13) * (np.interp(Q[:, 1], [a[1] for a in spine], [a[2] + a[4] for a in spine]) + .12 < Q[:, 2]); ring = np.hypot(Q[:, 0], (Q - np.array(o)) @ np.array(V((1, 0, 0)).cross(f_)))
        c = blend(c, dark * 1.4, smooth(.98, .95, ring) * (Q[:, 1] > 1.6)); c = blend(c, pale, fin); c = blend(c, plum * 1.1, smooth(.02, -.02, shoulder.at(Q))); return c, .25 + .55 * top, scales(Q, .15, .012) * mid
    f_ = V((0, 1, -.42)).normalized(); o = V((0, 2.02, 4.75))
    trunk = s.solid({"tail2": cuts[2], "tail1": both_of(cuts[1], inv(cuts[2])), "tail0": both_of(cuts[0], inv(cuts[1])), "body": both_of(inv(cuts[0]), neck), "neck": inv(neck)}, trunk_paint); trunk.put(Loft(spine, square=2.15), Ball((.62, 1.75, 5.35), (.42, .6, .62), (20, 0, -15), .3), Ball((.7, -.3, 5.1), (.45, .95, .55), k=.35), Ball((.42, 2.2, 6.4), (.28, .5, .75), (28, 0, 0), .25))
    fins = []
    for i in range(10):  # a crest of steel blades, biggest over the hips
        y = 1.95 - i * .8; q = 1.12 - abs(i - 3) / 8.5; z = np.interp(y, [a[1] for a in spine], [a[2] + a[4] for a in spine]) - .02; fins.append(Poly([(y + .34 * q, z - .25), (y + .2 * q, z + .3 * q), (y - .42 * q, z + 1.0 * q), (y - .3 * q, z + .42 * q), (y - .46 * q, z - .25)]))

    class Blade:
        k, cut = .035, False

        def __init__(self, f): self.f = f; self.lo, self.hi = np.array((-.1, *f.p.min(0))), np.array((.1, *f.p.max(0)))

        def at(self, P): M = self.f.at(P); return np.maximum(M, P[..., 0] * 1.0 - .085 * np.clip(-M / .16, .0, 1)) * .9
    trunk.late += [Blade(f) for f in fins]
    trunk.put(Disc(o - f_ * .6, o + f_ * .24, .92, .12), Disc(o + f_ * .08, o + f_ * .6, .66, .04, True)); trunk.detail(armour)
    shoulder = Poly([(1.05, 6.35), (1.75, 6.5), (2.0, 5.95), (1.65, 5.2), (1.1, 4.75), (.7, 5.3)], only=lambda P: .55 - P[..., 0]); trunk.detail(lambda P, D, i: armour_plate(D, P, shoulder, .08, inner=.1))
    e1, e2 = np.array((1, 0, 0)), np.array(V((1, 0, 0)).cross(f_)); core = Disc(o - f_ * .05, o + f_ * .13, .56)

    def reactor(P, D, info, plain):
        w = P - np.array(o); a, b = w @ e1, w @ e2; q = np.hypot(a, b); t = np.arctan2(b, np.abs(a)); blades = np.abs(((t * 3 / pi + q * .5) % 1) - .5) * q; return most(most(core.at(P), .055 - blades, .02), .13 - q, .02)

    def hub(P, D, info, plain): w = P - np.array(o); return Ball(o + f_ * .12, .13).at(P)
    trunk.lights += [("body", "g", reactor, None), ("body", "w", hub, None)]
    # A line of light along its flank, deep in the groove under the plates
    trunk.lights.append(("body", "g", lambda P, D, i, plain: np.max([np.abs(i[1] - 1.28) - .03, plain + .0, -(plain + .06), -up_.at(P) + .1, np.abs(P[..., 1] - .1) - 1.45], 0), None))
    # ------------------------------------------------ legs
    out = lambda P: 1.15 - P[..., 0]; plate1 = Poly([(-.75, 5.2), (.1, 5.15), (.55, 4.45), (.3, 3.75), (-.35, 3.6), (-.95, 4.3)], only=out); plate2 = Poly([(.42, 3.95), (.78, 3.85), (1.12, 3.1), (.75, 2.95), (.2, 3.4)], only=out)

    def leg_paint(Q, N, info):
        shell = smooth(.02, -.02, plate1.at(Q)); two = smooth(.02, -.02, plate2.at(Q)); c = np.repeat(iron[None] * .8, len(Q), 0); c = blend(c, plum, shell); c = blend(c, iron * 1.35, two); band = np.abs(Q[:, 2] - .55 * Q[:, 1] - 4.45) < .07; c = blend(c, pale, shell * band); return c, .3 + .5 * np.maximum(shell, two), scales(Q, .16, .012) * (1 - shell) * (1 - two)
    top = s.solid({"leg{}": None}, leg_paint, both=False, mirror=True); top.put(up_, Ball((1.35, .35, 3.9), (.3, .42, .75), (-28, 0, 0), .2), Ball((1.2, -.55, 4.0), (.3, .4, .8), (-35, 0, 0), .22)); top.detail(lambda P, D, i: armour_plate(armour_plate(D, P, plate1, .09, inner=.12), P, plate2, .07, bolts=.12))
    foot = plane((1.3, -.25, .62), (0, .25, -1)); guard = Poly([(1.16, 3.05), (1.37, 3.2), (1.58, 3.05), (1.6, 2.6), (1.37, 2.15), (1.14, 2.6)], (0, 2), only=lambda P: .75 + .25 * (P[..., 2] - 2.7) - P[..., 1]); calf = Poly([(.1, 2.75), (.55, 2.6), (.35, 1.95), (-.3, 1.62), (-.42, 1.8)], only=lambda P: 1.36 - P[..., 0])

    def low_detail(P, D, info): S, A = info; d = armour_plate(armour_plate(D, P, guard, .1, bolts=0, inner=.07), P, calf, .06, bolts=.1, size=.028); return d + line(S - .85, .03, .035) + line(S - 2.05, .03, .04) + line(S - 2.3, .03, .04)

    def low_paint(Q, N, info): S, A = info; g = smooth(.02, -.02, guard.at(Q)); k = smooth(.02, -.02, calf.at(Q)); c = np.repeat(iron[None], len(Q), 0); c = blend(c, dark * 1.5, smooth(2.0, 2.1, S)); c = blend(blend(c, iron * 1.35, k), plum, g); return c, .3 + .5 * np.maximum(g, k), scales(Q, .12, .01) * (1 - g) * (1 - k)
    low = s.solid({"leg{}_low": None}, low_paint, both=False, mirror=True, cell=.026); low.put(Loft(shank), Ball((1.39, .98, 2.72), (.3, .3, .36), k=.12), Ball((1.36, -.05, 2.25), (.24, .3, .5), (-35, 0, 0), .15)); low.detail(low_detail)

    def foot_paint(Q, N, info): c = np.repeat(dark[None] * 1.6, len(Q), 0); bar = smooth(.5, .6, np.sin(Q[:, 1] * 15)) * (Q[:, 1] > .25) * (N[:, 2] > .2); return blend(c, iron, bar * .9), .5, scales(Q, .1, .008)
    foot_ = s.solid({"leg{}_foot": None}, foot_paint, both=False, mirror=True, cell=.026); foot_.put(Loft([(1.3, -.45, .42, .2, .2, .2), (1.3, -.2, .36, .3, .24, .26), (1.3, .15, .26, .32, .2, .2)]))
    for a, l in ((-24, 1.2), (0, 1.42), (24, 1.2)):
        d = V((sin(radians(a)), cos(radians(a)), 0)); b = V((1.3, -.15, 0)); P_ = [(*(b + d * l * t + V((0, 0, z))), w, h, h2) for t, z, w, h, h2 in ((.1, .3, .16, .15, .2), (.4, .3, .15, .16, .2), (.62, .2, .13, .12, .16), (.82, .22, .14, .14, .16), (1.0, .15, .09, .09, .11))]; foot_.put(Loft(P_, .08, side=(cos(radians(a)), -sin(radians(a)), 0))); e = b + d * l * .96; foot_.extra.append(("leg{}_foot", claw(e + V((0, 0, .2)), e + d * .5 + V((0, 0, .03)), .11, (0, 0, -.06)), "#e6dfd0"))
    foot_.extra.append(("leg{}_foot", claw((1.2, -.45, .4), (1.12, -.85, .1), .07, (0, 0, -.05)), "#e6dfd0")); foot_.detail(lambda P, D, info: D + sum(line(P[..., 1] - y, .02, .02) for y in (.45, .8)))
    # ------------------------------------------------ arms
    arm = s.solid({"arm{}": None}, lambda Q, N, info: (blend(np.repeat(iron[None], len(Q), 0), dark * 1.6, smooth(.95, 1.0, info[0])), .35, scales(Q, .1, .008)), both=False, mirror=True, cell=.024); arm.put(Loft([(.85, 2.0, 5.55, .2, .28, .28), (1.05, 2.3, 5.45, .2, .25, .25), (1.3, 2.75, 5.12, .13, .16, .16), (1.35, 2.95, 5.1, .13, .15, .14), (1.25, 3.25, 5.2, .1, .11, .11), (1.2, 3.42, 5.22, .12, .1, .1)]))
    for x in (-.09, .09): arm.extra.append(("arm{}", claw((1.2 + x, 3.42, 5.22), (1.2 + x * 2.2, 3.85, 5.0), .065, (0, 0, -.06)), "#e6dfd0"))
    # ------------------------------------------------ head
    cheek = Ball((.56, 3.0, 7.55), (.32, .66, .5), (12, 0, 0), .25); flap = Poly([(2.5, 8.1), (3.05, 8.05), (3.42, 7.7), (3.3, 7.32), (2.75, 7.12), (2.4, 7.5)], only=lambda P: .3 - P[..., 0]); gaze = Poly([(3.36, 8.0), (3.5, 8.12), (3.98, 7.98), (3.8, 7.88), (3.55, 7.86)], only=lambda P: .3 - P[..., 0]); frame = Poly([(3.2, 8.02), (3.42, 8.24), (4.2, 8.0), (3.9, 7.78), (3.45, 7.74)], only=lambda P: .3 - P[..., 0]); crest = [(0, 2.3, 8.15, .2, .1, .2), (0, 3.0, 8.5, .3, .1, .2), (0, 3.8, 8.34, .26, .08, .2), (0, 4.8, 8.02, .17, .07, .15), (0, 5.2, 7.85, .08, .05, .1)]; mask = Loft(crest)

    def head_detail(P, D, info):
        S, A = info; D = D - .045 * smooth(.04, 0, mask.at(P) - .1) + line(mask.at(P) - .13, .022, .03); D = armour_plate(D, P, flap, .07, bolts=.12, size=.03, inner=.08); D = D + .1 * smooth(.02, -.03, frame.at(P)) - .0; lip = P[..., 2] - (7.5 - .02 * (P[..., 1] - 3)); D = D - .04 * smooth(.05, .0, np.abs(lip + .02) - .05) * smooth(3.1, 3.4, P[..., 1]); return D + sum(line(P[..., 1] - y - .25 * (P[..., 2] - 7.8), .02, .02) for y in (4.35, 4.75)) * (P[..., 2] < 8.0)

    def head_paint(Q, N, info):
        c = np.repeat(iron[None], len(Q), 0); m = smooth(.12, .09, mask.at(Q)); c = blend(c, plum, m); c = blend(c, iron * 1.4, smooth(.02, -.02, flap.at(Q))); lip = np.abs(Q[:, 2] - 7.48) < .07; c = blend(c, dark * 1.8, (lip & (Q[:, 1] > 3.2)).astype(np.float32)); eye = smooth(.03, .0, frame.at(Q)); c = blend(c, dark * .5, eye); return c, .3 + .5 * m, scales(Q, .12, .009) * (1 - m) * (1 - eye)
    head = s.solid({"head": None}, head_paint, cell=.024); head.put(Loft([(0, 2.3, 7.6, .5, .42, .45), (0, 2.7, 7.82, .68, .56, .5), (0, 3.25, 7.96, .72, .5, .5), (0, 3.85, 7.9, .56, .42, .44), (0, 4.5, 7.8, .46, .34, .36), (0, 5.0, 7.72, .41, .28, .28), (0, 5.3, 7.64, .28, .18, .2)], square=2.5), cheek, Loft([(.5, 2.85, 8.42, .1, .12, .1), (.64, 3.3, 8.38, .15, .13, .13), (.66, 3.75, 8.24, .14, .12, .12), (.5, 4.15, 8.06, .07, .07, .08)], .1), Loft(crest, .1), Ball((.3, 5.05, 7.9), (.14, .2, .1), k=.08), Ball((.56, 4.32, 7.88), (.14, .3, .15), (8, 0, 8), .08, True), Ball((.4, 5.12, 7.88), (.09, .13, .05), (20, 0, 20), .03, True)); head.detail(head_detail)
    head.lights.append(("head", "g", lambda P, D, i, plain: most(most(D + .0, gaze.at(P), .015) - .03, -(D + .06), .01), (.85, .4, .1)))
    for k, (y, l) in enumerate(((3.45, .22), (3.72, .3), (4.0, .42), (4.28, .34), (4.54, .42), (4.8, .3), (5.02, .34), (5.18, .22))):
        x = np.interp(y, [3.4, 4.5, 5.0, 5.3], [.58, .41, .34, .12]); head.extra += [("head", claw((a * x, y, 7.5), (a * (x - .02), y - .05, 7.46 - l), .075 if l > .3 else .058, (0, -.03, 0), 8, 4), "#efe8d8") for a in (1, -1)]

    def jaw_paint(Q, N, info): c = np.repeat(plum[None] * .8, len(Q), 0); return blend(blend(c, dark * 1.5, smooth(7.02, 6.98, Q[:, 2])), np.array((.35, .06, .12), np.float32), smooth(.5, .8, N[:, 2]) * (np.abs(Q[:, 0]) < .3)), .5, None
    jaw = s.solid({"jaw": None}, jaw_paint, cell=.024); jaw.put(Loft([(0, 2.75, 7.2, .56, .2, .3), (0, 3.3, 7.06, .54, .13, .3), (0, 4.0, 6.98, .42, .1, .24), (0, 4.6, 6.98, .34, .1, .22), (0, 5.0, 7.06, .28, .1, .2), (0, 5.18, 7.12, .16, .07, .12)], square=2.6), Loft([(0, 3.2, 7.35, .3, .14, .2), (0, 4.0, 7.3, .22, .14, .2), (0, 4.8, 7.35, .15, .13, .2)], .03, cut=True)); jaw.detail(lambda P, D, i: D + line(P[..., 2] - 7.0, .02, .025) + line(P[..., 1] - 3.55, .02, .02))
    for y, l in ((3.6, .16), (3.88, .22), (4.15, .3), (4.42, .22), (4.68, .3), (4.92, .26), (5.08, .2)):
        x = np.interp(y, [3.5, 4.5, 5.0, 5.2], [.42, .3, .22, .08]); jaw.extra += [("jaw", claw((a * x, y, 7.05), (a * x, y - .03, 7.1 + l), .055, (0, -.02, 0), 8, 4), "#efe8d8") for a in (1, -1)]
    for x in (1, -1):
        steel, rubber = "#aeb9c9", "#15181e"
        for part, pts, q, col in ((f"leg{x}_low", ((1.33, .22, 2.05), (1.32, -.5, .72)), .075, steel), (f"leg{x}_low", ((1.33, .3, 2.2), (1.33, -.12, 1.4)), .12, rubber), (f"arm{x}", ((1.02, 2.2, 5.22), (1.3, 2.72, 4.96)), .05, steel)):
            v, f = tube([V((a * x, b, c)) for a, b, c in pts], [q, q], 10); add(r, col, v, f if x > 0 else [g[::-1] for g in f], part)
        for k in (0, 1):
            pts = [V((x * a, b, c)) for a, b, c in ((.5 + k * .12, 2.5, 5.55 + k * .12), (.62 + k * .14, 2.95, 6.1 + k * .1), (.55 + k * .12, 3.0, 6.75), (.42 + k * .1, 2.85, 7.3))]; pts = [pts[0].lerp(pts[1], t) if u == 0 else pts[u].lerp(pts[u + 1], t) for u in range(3) for t in (0, .34, .67)] + [pts[-1]]; v, f = tube(pts, [.07] * len(pts), 8); add(r, rubber, v, f, "neck")
    s.build(); finish_lights(r)


def rollalog(r):
    """A fallen log on racing wheels: real bark, steel straps, and a face cut with an axe."""
    r.lights = []; s = Sculpture(r, 9500, 1024); bark, wood, deep, steel, moss, rubber = hexes("#8a5a35", "#e0b27a", "#3a2415", "#97a0aa", "#6fa83c", "#1d2026"); front, rear = 2.5, -2.45; straps = (1.55, -1.5)
    eye = Poly([(.16, 1.98), (.3, 2.1), (.72, 2.32), (.66, 2.02), (.36, 1.9)], (0, 2)); lids = Poly([(.06, 1.92), (.14, 2.12), (.84, 2.5), (.8, 1.92), (.36, 1.76)], (0, 2)); mouth = Poly([(-.62, 1.55), (-.46, 1.5), (-.36, 1.62), (-.22, 1.46), (-.08, 1.6), (.06, 1.44), (.2, 1.6), (.34, 1.46), (.46, 1.6), (.62, 1.55), (.48, 1.24), (.34, 1.34), (.2, 1.2), (.06, 1.32), (-.08, 1.18), (-.22, 1.32), (-.36, 1.22), (-.5, 1.32)], (0, 2)); half = lambda P: np.concatenate([np.abs(P[..., :1]), P[..., 1:]], -1)

    def strap(P): return np.min([np.abs(P[..., 1] - y) for y in straps], 0) - .17

    def body_detail(P, D, info):
        t = np.arctan2(P[..., 0], P[..., 2] - 1.8); q = np.hypot(P[..., 0], P[..., 2] - 1.8); y = P[..., 1]; wob = .35 * np.sin(y * 2.1 + 3 * np.sin(t)) + .18 * np.sin(y * 5.3 + t * 4); u = t * 4.2 + wob; crack = np.abs(((u / 1.0) % 1) - .5) * 2; row = np.floor(u); across = np.abs(((y * .85 + .37 * row) % 1) - .5) * 2; band = smooth(.0, .05, strap(P)); side = (y < front - .08) * (y > rear + .08)
        D = D + band * side * (.11 * smooth(.45, 0, crack) + .075 * smooth(.14, 0, across) + .03 * np.sin(u * 19 + y * 3) * .35); D = D - .09 * smooth(.02, -.02, strap(P)) + line(strap(P) - .02, .02, .03)
        for yy in straps:
            for k in range(10): e = np.hypot((((t / (2 * pi) * 10) % 1) - .5) * 2 * pi / 10 * 1.05, y - yy); D = D - .004 * smooth(.07, .04, e); break
        D = np.maximum(D, np.maximum(y - front, rear - y)); rings = .016 * np.sin(q * 46 + .8 * np.sin(t * 3)); face = np.maximum(smooth(front - .06, front - .02, y), smooth(rear + .06, rear + .02, y)) * (q < .84); D = D + face * (rings + .05) + line(q - .84, .02, .04) * (np.abs(y) > 2.3)
        F = y > 1.9; D = np.where(F, most(D, -np.maximum(mouth.at(P), 2.22 - y), .02), D); m = lids.at(half(P)); D = D - F * .12 * smooth(.02, -.02, m); brow = Poly([(.02, 2.06), (.1, 2.24), (.9, 2.64), (.96, 2.44)], (0, 2)).at(half(P)); D = D - F * .16 * smooth(.02, -.03, brow); hole = np.maximum(np.hypot(P[..., 0], P[..., 2] - 1.8) - .62, y + 1.9); return most(D, -hole, .04)

    def body_paint(Q, N, info):
        t = np.arctan2(Q[:, 0], Q[:, 2] - 1.8); q = np.hypot(Q[:, 0], Q[:, 2] - 1.8); y = Q[:, 1]; c = bark * (1 + .3 * grain(Q * (3, .5, 3), .7, 4))[:, None]; c = blend(c, np.array((.42, .36, .3), np.float32), smooth(.1, .9, grain(Q, .9, 12)) * .35); end = ((y > front - .12) | (y < rear + .1)) & (q < .86); tan = wood * (1 - .28 * smooth(-.2, 1, np.sin(q * 46 + .8 * np.sin(t * 3))))[:, None]; c = blend(c, tan, end.astype(np.float32)); c = blend(c, deep * .5, (np.maximum(q - .64, y + 1.5) < 0) * (y > rear + .05) * (y < -1.4) * 1.0)
        pipe = smooth(.03, 0, pipes.at(half(Q))); green = smooth(.1, .5, grain(Q, 1.1, 21) + (N[:, 2] - .75) * 1.6) * (q > .9) * smooth(.05, .1, strap(Q)) * (1 - pipe); c = blend(c, moss * (1 + .35 * grain(Q, .12, 8))[:, None], green); iron = smooth(.02, -.01, strap(Q)) * (q > .9); F = y > 2.3; H = half(Q); plate = smooth(.03, .0, lids.at(H)) * F; brow = smooth(.03, 0, Poly([(.02, 2.06), (.1, 2.24), (.9, 2.64), (.96, 2.44)], (0, 2)).at(H)) * F; c = blend(c, steel, iron); c = blend(c, rubber, plate); c = blend(c, bark * .75, brow); c = blend(c, deep * .4, (mouth.at(Q) < .015) * (y < front - .03) * F * 1.0); c = blend(c, steel, pipe); e = np.array((-1.5, .45, 2.69)); w_ = np.array(V((-.75, .2, .52)).normalized()); cut_ = (np.linalg.norm(Q - e, axis=1) < .45) & (N @ w_ > .8); c = blend(c, wood * (1 - .3 * smooth(-.2, 1, np.sin(np.linalg.norm(Q - e, axis=1) * 60)))[:, None], cut_ * 1.0)
        leaf = np.linalg.norm(Q - (.1, -.2, 3.75), axis=1) < .95; leaf = leaf & (Q[:, 2] > 3.28) & (np.abs(Q[:, 0] - .08) > .12); c = blend(c, moss * 1.15, leaf * 1.0); return c, .85 * np.maximum(iron, pipe) + .2 * plate, green * (.03 + .03 * grain(Q, .1, 5)) - .006 * grain(Q * (4, .6, 4), .25, 6) * (1 - iron) * (1 - pipe)
    body = s.solid({"body": None}, body_paint, both=False); body.put(Loft([(0, y, 1.8 + .03 * sin(y * 2), w, w, w) for y, w in ((-2.6, 1.02), (-1.8, .97), (-.9, 1.02), (0, .98), (.9, 1.0), (1.8, 1.0), (2.65, 1.04))], part=5)); pipes = Loft([(1.1, 1.0, 1.7, .13, .13, .13), (1.13, -.2, 1.66, .13, .13, .13), (1.14, -1.5, 1.7, .14, .14, .14), (1.14, -2.2, 1.95, .16, .16, .16), (1.14, -2.5, 2.6, .2, .2, .2)], .04)

    class Two:
        k, cut = .04, False; lo, hi = np.array((-1.4, -2.8, 1.5)), np.array((1.4, 1.2, 2.9))

        def at(self, P): return most(pipes.at(half(P)), -Loft([(1.14, -2.35, 2.3, .1, .1, .1), (1.14, -2.55, 2.75, .15, .15, .15)]).at(half(P)), .02)
    branch = Loft([(-.7, .25, 2.2, .38, .36, .36), (-1.25, .38, 2.5, .3, .29, .29), (-1.8, .52, 2.9, .28, .28, .28)], side=(0, 1, 0))

    class Stub:
        k, cut, lo, hi = .12, False, branch.lo, branch.hi

        def at(self, P): d, S_, A_ = branch.at(P, True); t = np.arctan2(P[..., 1] - .4, P[..., 2] - 2.5); return most(d + .035 * smooth(.6, 1, np.abs(np.sin(t * 5 + 2 * np.sin(S_ * 5)))), (P - np.array((-1.5, .45, 2.69))) @ np.array(V((-.75, .2, .52)).normalized()), .03)
    stub = Stub(); twig = Loft([(.08, -.2, 2.65, .16, .16, .16), (.16, -.2, 3.1, .085, .085, .085), (.05, -.22, 3.5, .065, .065, .065), (.1, -.2, 3.8, .03, .03, .03)], .12); body.detail(body_detail); body.late += [Two(), stub, twig, Loft([(.1, -.2, 3.66, .03, .03, .03), (.4, -.2, 3.9, .05, .03, .03), (.72, -.16, 3.98, .03, .02, .02)], .02), Loft([(.12, -.2, 3.72, .02, .03, .03), (.38, -.2, 3.86, .035, .17, .17), (.66, -.14, 3.9, .03, .15, .15), (.95, -.08, 3.82, .01, .01, .01)], .03, side=(0, 0, 1)), Loft([(.06, -.2, 3.36, .02, .03, .03), (-.22, -.16, 3.52, .035, .15, .15), (-.46, -.1, 3.54, .03, .12, .12), (-.7, -.06, 3.46, .01, .01, .01)], .03, side=(0, 0, 1))]
    body.lights.append(("body", "g", lambda P, D, i, plain: most(most(D - .025, eye.at(half(P)), .01), np.maximum(-(D + .06), 2.2 - P[..., 1]), .01), (0, 1, .05)))
    axle = s.solid({"axles": None}, lambda Q, N, i: (np.repeat(steel[None] * .7, len(Q), 0), .9, None), both=False); axle.put(Loft([(-1.3, 1.5, .6, .13, .13, .13), (1.3, 1.5, .6, .13, .13, .13)], side=(0, 1, 0)), Loft([(-1.3, -1.5, .9, .16, .16, .16), (1.3, -1.5, .9, .16, .16, .16)], .01, side=(0, 1, 0)), Loft([(0, 1.5, .6, .16, .16, .16), (0, 1.5, 1.1, .2, .2, .2)], .05), Loft([(0, -1.5, .9, .18, .18, .18), (0, -1.5, 1.2, .22, .22, .22)], .05))
    for y, q in ((1.5, .6), (-1.5, .9)):
        def wheel_paint(Q, N, info): u, a = info[0], info[1]; c = np.repeat(rubber[None] * 1.5, len(Q), 0); hub = smooth(.57, .54, u); c = blend(c, steel, hub); return blend(c, hexes("#9be564")[0] * .8, smooth(.16, .14, u) + smooth(.015, .0, np.abs(u - .66)) * (a > .7)), .9 * hub, None
        w = s.solid({"wheel{}" + str(y): None}, wheel_paint, both=False, mirror=True, cell=.026); w.put(Wheel((1.36, y, q), q, .27 if y > 0 else .34, 12 if y > 0 else 16))
    s.build(); finish_lights(r)


def lunawolf(r):
    """A wolf of night-blue steel with a mane of blades, under its own moon."""
    r.lights = []; s = Sculpture(r, 9500, 1024); coat, silver, dark, pale, night = hexes("#3d5078", "#cfd9ea", "#151a26", "#8fa3c4", "#24304c"); A_, B_ = V((0, 2.0, 5.05)), V((0, 3.05, 5.85)); r.neck = (A_, B_); r.hang = V((0, -2.6, 4.75)); r.middle = V((0, -.9, 7.75)); r.jaws = {"jaw": V((0, 3.75, 5.82))}; r.long = []
    LEG = {"front": ((.66, 1.5, 4.35), (.74, .95, 3.1), (.74, 1.22, 1.22), (.74, 1.36, .36)), "back": ((.56, -1.9, 4.4), (.78, -1.15, 3.1), (.7, -2.62, 1.75), (.7, -2.32, .34))}
    for x in (-1, 1):
        for n, ph in (("front", .5), ("back", .75)): r.long.append((f"{n}{x}", *(V((x * a, b, c)) for a, b, c in LEG[n]), (ph + (0 if x > 0 else .5)) % 1))

    def fur(Q, flow=(0, 1, .0), seed=0):
        """Strokes that lie along the body."""
        f = np.array(V(flow).normalized()); k = Q + (Q @ f)[:, None] * f * -.86; return grain(k, .13, seed) * .6 + grain(k, .3, seed + 1) * .4

    def hide(Q, N, flow, seed=0): v = fur(Q, flow, seed); c = coat * (1 + .42 * v)[:, None]; light = smooth(-.15, -.75, N[:, 2]); return blend(c, pale * (1 + .3 * v)[:, None], light * .55), .016 * v
    back = [(0, -2.95, 4.85, .2, .2, .22), (0, -2.4, 4.8, .5, .42, .6), (0, -1.75, 4.78, .66, .5, .8), (0, -.85, 4.72, .56, .46, .62), (0, .1, 4.66, .7, .52, .95), (0, 1.0, 4.68, .8, .64, 1.2), (0, 1.7, 4.8, .74, .72, 1.18), (0, 2.25, 5.1, .56, .62, .95), (0, 2.75, 5.5, .47, .52, .72), (0, 3.25, 5.95, .4, .42, .5)]
    neck = plane((0, 2.15, 5.1), (0, .75, .66)); shoulder = Poly([(.75, 5.15), (1.35, 5.5), (1.9, 5.2), (1.8, 4.4), (1.35, 3.9), (.95, 4.3)], only=lambda P: .3 - P[..., 0]); flank = Poly([(.55, 5.0), (.6, 4.3), (-.1, 4.15), (-.75, 4.45), (-.55, 4.95)], only=lambda P: .25 - P[..., 0]); thighs = Loft([(.35, -2.0, 4.95, .22, .4, .4), (.55, -1.9, 4.4, .36, .62, .66), (.72, -1.5, 3.7, .33, .5, .5), (.8, -1.15, 3.1, .22, .28, .3)], .15)

    def back_detail(P, D, info):
        S, A = info; lap, _ = lapped(S, A, .52, .085, .22); top = smooth(.78, .7, A) * (P[..., 1] > -2.5) * (P[..., 1] < 2.0); D = D - top * (lap + .045) + line(A - .8, .035, .035) * (P[..., 1] < 2.0); D = armour_plate(D, P, flank, .05, bolts=.1, size=.026); D = D + line(neck(P), .04, .06); return most(D, -most(thighs.at(P) - .05, -(D + .2), .03), .04)

    def back_paint(Q, N, info): S, A = info; c, b = hide(Q, N, (0, 1, .1)); top = smooth(.79, .77, A) * (Q[:, 1] < 2.0) * (Q[:, 1] > -2.5); rib = smooth(.015, -.015, flank.at(Q)); _, row = lapped(S, A, .52, 1, .22); c = blend(c, silver * .85, top); c = blend(c, night * 1.3, rib); return c, .25 + .6 * np.maximum(top, rib), b * (1 - top) * (1 - rib)
    trunk = s.solid({"body": neck, "neck": lambda P, i: -neck(P)}, back_paint); trunk.put(Loft(back, square=2.15), Ball((.48, 1.45, 4.6), (.36, .62, .85), (12, 0, 0), .3), Ball((0, 2.2, 4.3), (.42, .5, .55), k=.3), Ball((.42, -1.8, 4.75), (.32, .7, .5), k=.3)); trunk.detail(back_detail)
    for k, y in enumerate((.42, .12, -.18, -.46)): trunk.lights.append(("body", "g", (lambda y: lambda P, D, i, plain: np.max([np.abs(P[..., 1] + .35 * (P[..., 2] - 4.6) - y) - .035, np.abs(P[..., 2] - 4.58) - .2 + .02 * 1, D - .006, -(D + .05), .3 - P[..., 0]], 0))(y), None))
    blue, white = "#4a6296", "#dbe5f5"; rng = np.random.default_rng(8); cover = trunk.extra

    def mane(part, at, way, out, long, wide, bend=.3):
        cover.append((part, lock(at, way, out, long, wide, bend), white if rng.random() < .36 else blue))
    for j, (y, z, w, up, dn, l) in enumerate(((1.55, 4.85, .8, .72, 1.1, 1.0), (1.95, 5.05, .7, .7, 1.05, 1.15), (2.35, 5.2, .58, .62, .95, 1.15), (2.72, 5.5, .5, .54, .75, 1.05), (3.05, 5.8, .44, .48, .6, .85))):
        n = 9 if j else 5
        for i in range(n):
            t = radians(6 + (i + .5 * (j % 2)) * (172 if j else 70) / n); q = np.array((sin(t) * w, 0, cos(t) * (up if cos(t) > 0 else dn))); out = V((sin(t), 0, cos(t))); p = V((q[0], y, z + q[2])) - out * .07; mane("body" if y < 2.2 and cos(t) > -.2 or y < 2 else "neck", p, V((sin(t) * .45, -1.0, cos(t) * .42 - .18)), out, l * rng.uniform(.75, 1.1), .17 * rng.uniform(.85, 1.15))
    for i in range(6): y = 1.95 - i * .1; mane("body", (rng.uniform(.05, .3), y + .35, 3.85 - i * .06), (rng.uniform(.0, .3), -.45, -1), (0, 1, 0), .75 - i * .05, .15)
    for i in range(7): y = 1.05 - i * .5; z = np.interp(y, [b[1] for b in back], [b[2] + b[4] for b in back]); cover.append(("body", lock((.035, y, z), (.12, -1, .62 - .05 * i), (0, .5, 1), .78 - .05 * i, .13, .1), white))
    # ------------------------------------------------ legs
    def limb(name, rows, flow, plate, shapes=(), cell=.026, high=.06, big=1.0):
        if not isinstance(rows, Loft): rows = [(a, b, c, w * big, u * big, d * big) for a, b, c, w, u, d in rows]
        def paint(Q, N, info): c, b = hide(Q, N, flow, 3); m = smooth(.015, -.015, plate.at(Q)) if plate else np.zeros(len(Q), np.float32); return blend(c, silver * .9, m), .25 + .6 * m, b * (1 - m)
        x = s.solid({name: None}, paint, both=False, mirror=True, cell=cell); x.put(rows if isinstance(rows, Loft) else Loft(rows), *shapes)
        if plate: x.detail(lambda P, D, i: armour_plate(D, P, plate, high, bolts=.09, size=.024, inner=.06))
        return x
    outer = lambda q: lambda P: q - P[..., 0]
    f1 = limb("front{}", [(.5, 1.45, 4.85, .2, .36, .36), (.68, 1.5, 4.35, .31, .5, .5), (.76, 1.2, 3.65, .27, .38, .4), (.75, .97, 3.05, .19, .24, .26)], (0, -.4, -1), Poly([(1.05, 4.75), (1.6, 4.95), (2.0, 4.5), (1.75, 3.85), (1.25, 3.45), (.95, 4.0)], only=outer(.7)), (Ball((.82, 1.5, 4.2), (.2, .34, .5), (15, 0, 0), .18),))
    limb("front{}_low", [(.75, .88, 3.15, .16, .2, .2), (.74, .98, 2.75, .19, .22, .25), (.74, 1.12, 2.0, .14, .15, .17), (.74, 1.2, 1.4, .115, .125, .13), (.74, 1.23, 1.15, .13, .13, .14)], (0, .1, -1), Poly([(.58, 2.75), (.74, 2.9), (.9, 2.75), (.87, 1.75), (.74, 1.5), (.61, 1.75)], (0, 2), only=lambda P: 1.05 - P[..., 1]), big=1.38)
    limb("front{}_shin", [(.74, 1.2, 1.28, .12, .13, .13), (.74, 1.26, .9, .115, .12, .12), (.74, 1.34, .45, .13, .14, .13)], (0, .1, -1), None, big=1.5)
    limb("back{}", thighs, (0, -.2, -1), Poly([(-2.35, 4.6), (-1.75, 4.95), (-1.3, 4.5), (-1.15, 3.7), (-1.6, 3.55), (-2.15, 4.0)], only=outer(.55)))
    limb("back{}_low", [(.79, -1.1, 3.15, .18, .24, .22), (.78, -1.45, 2.8, .2, .24, .3), (.74, -2.05, 2.25, .13, .15, .2), (.71, -2.52, 1.85, .1, .11, .14), (.7, -2.64, 1.68, .11, .12, .14)], (0, -.7, -.6), Poly([(.6, 3.15), (.78, 3.3), (.96, 3.15), (.94, 2.75), (.78, 2.5), (.62, 2.75)], (0, 2), only=lambda P: -1.45 - P[..., 1] + .0), high=.07, big=1.35)
    limb("back{}_shin", [(.7, -2.66, 1.8, .1, .14, .12), (.7, -2.58, 1.4, .1, .11, .12), (.7, -2.44, .8, .105, .11, .11), (.7, -2.34, .4, .13, .13, .13)], (0, .1, -1), None, big=1.6)
    for n, (x, y) in (("front", (.74, 1.36)), ("back", (.7, -2.32))):
        paw = limb(n + "{}_foot", [(x, y - .16, .28, .14, .12, .16), (x, y + .05, .3, .2, .16, .2), (x, y + .3, .22, .21, .13, .18)], (0, 1, 0), None, cell=.024, big=1.3)
        for k, a in enumerate((-.23, -.08, .08, .23)): l = .5 if k in (1, 2) else .42; paw.put(Loft([(x + a * .8, y + .15, .24, .1, .14, .17), (x + a * 1.1, y + l * .85, .22, .105, .14, .16), (x + a * 1.15, y + l + .12, .15, .08, .08, .1)], .035)); paw.extra.append((n + "{}_foot", claw((x + a * 1.15, y + l + .12, .16), (x + a * 1.2, y + l + .45, .02), .065, (0, 0, -.03), 6, 3), "#2ee6c8"))
    for k in range(4): z = 4.1 - k * .3; f1.extra.append(("front{}", lock((.72, .92 + .12 * k * .3, z - .35), (.05, -.75, -.8), (0, -1, .3), .55, .1, .1), blue))
    # ------------------------------------------------ tail: a brush of blades
    t_ = [(0, -2.5, 4.85, .24, .24, .24), (0, -3.1, 4.8, .26, .26, .28), (0, -3.8, 4.55, .3, .3, .32), (0, -4.5, 4.5, .22, .22, .24), (0, -5.1, 4.7, .06, .06, .06)]; tail = s.solid({"tail": None}, lambda Q, N, i: (hide(Q, N, (0, 1, .1), 5)[0], .3, hide(Q, N, (0, 1, .1), 5)[1])); tail.put(Loft(t_))
    for j in range(8):
        y = -2.85 - j * .29; row = [np.interp(-y, [-a[1] for a in t_], [a[k] for a in t_]) for k in (2, 3)]
        for i in range(5): t = radians(10 + (i + .5 * (j % 2)) * 170 / 5); out = V((sin(t), 0, cos(t))); tail.extra.append(("tail", lock(V((0, y, row[0])) + out * row[1] * .8, V((sin(t) * .42, -1, cos(t) * .35 + .12)), out, rng.uniform(.75, 1.05), .15, .2), "#2ee6c8" if j > 6 else white if rng.random() < .3 else blue))
    # ------------------------------------------------ head
    crown = Poly([(-.02, 3.2), (.16, 3.3), (.3, 3.75), (.2, 4.05), (.1, 4.5), (.085, 5.2), (-.02, 5.3)], (0, 1), only=lambda P: 5.98 - P[..., 2]); gaze = Poly([(3.9, 6.21), (3.95, 6.32), (4.08, 6.31), (4.36, 6.17), (4.14, 6.15)], only=lambda P: .16 - P[..., 0]); frame = Poly([(3.8, 6.2), (3.9, 6.42), (4.16, 6.45), (4.52, 6.17), (4.2, 6.07)], only=lambda P: .12 - P[..., 0]); cheek = Poly([(3.35, 6.25), (3.75, 6.1), (4.05, 5.92), (3.85, 5.7), (3.4, 5.72), (3.15, 5.95)], only=lambda P: .2 - P[..., 0])

    def head_detail(P, D, i): D = armour_plate(D, P, crown, .05, rim=.02, bolts=0, inner=.04); D = armour_plate(D, P, cheek, .05, rim=.022, bolts=.09, size=.022); return D + .05 * smooth(.02, -.02, frame.at(P)) - .02 * smooth(.04, 0, np.abs(P[..., 2] - 5.8) - .01) * (P[..., 1] > 4.4)

    def head_paint(Q, N, info): c, b = hide(Q, N, (.0, -1, .1), 7); lips = smooth(5.84, 5.78, Q[:, 2]) * (Q[:, 1] > 4.2); c = blend(c, pale, smooth(6.05, 5.95, Q[:, 2]) * (Q[:, 1] > 4.2) * .6); c = blend(c, dark, lips); m = smooth(.01, -.01, crown.at(Q)); k = smooth(.01, -.01, cheek.at(Q)); c = blend(c, silver, m); c = blend(c, night * 1.4, k); e = smooth(.03, .0, frame.at(Q)); nose = smooth(5.37, 5.4, Q[:, 1]); c = blend(c, dark * .7, np.maximum(e, nose)); inner_ = (N[:, 1] > .3) * (Q[:, 2] > 6.62) * (np.abs(Q[:, 0] - .12 - .38 * (Q[:, 2] - 5.95)) < .17); c = blend(c, night * .8, inner_ * 1.0); return c, .25 + .6 * np.maximum(m, k), b * (1 - m) * (1 - k) * (1 - e) * (1 - nose)
    head = s.solid({"head": None}, head_paint, cell=.02); head.put(Loft([(0, 3.05, 6.0, .36, .36, .36), (0, 3.45, 6.18, .52, .42, .42), (0, 3.9, 6.2, .48, .36, .38), (0, 4.25, 6.1, .31, .26, .28), (0, 4.7, 6.02, .26, .22, .24), (0, 5.15, 5.98, .23, .19, .2), (0, 5.42, 5.96, .15, .13, .13)], square=2.25), Ball((.34, 3.75, 5.95), (.2, .42, .24), (0, 0, -12), .18), Loft([(.16, 3.75, 6.5, .07, .07, .07), (.27, 4.0, 6.5, .08, .07, .07), (.26, 4.3, 6.36, .06, .06, .06)], .08), Ball((0, 5.42, 6.05), (.11, .1, .085), k=.04), Ball((.07, 5.5, 6.04), (.03, .05, .025), k=.015, cut=True))
    head.put(Loft([(.32, 3.45, 6.4, .25, .13, .15), (.4, 3.4, 6.72, .25, .09, .11), (.47, 3.33, 7.0, .16, .055, .07), (.53, 3.26, 7.26, .015, .015, .015)], .08), Loft([(.35, 3.61, 6.55, .15, .1, .1), (.41, 3.53, 6.78, .16, .09, .09), (.48, 3.42, 7.02, .07, .05, .05)], .03, cut=True)); head.detail(head_detail); head.lights.append(("head", "g", lambda P, D, i, plain: most(most(D - .02, gaze.at(P), .008), -(D + .05), .008), (.75, .7, .1)))
    for k, (y, l, q) in enumerate(((5.28, .42, .055), (5.4, .13, .03), (5.02, .15, .04), (4.84, .17, .045), (4.66, .2, .05), (4.48, .16, .045))): x = np.interp(y, [4.4, 5.2, 5.42], [.19, .14, .07]); head.extra.append(("head", claw((x, y, 5.84), (x, y - .06, 5.82 - l), q, (0, -.04 if k == 0 else -.01, 0), 7, 3), "#f3eee0"))
    for k, (z, l) in enumerate(((6.1, .7), (5.92, .8), (5.74, .7), (5.6, .5))): head.extra.append(("head", lock((.4, 3.5 - .03 * k, z), (.5, -1, -.12 - .12 * k), (1, 0, 0), l, .12, .2), white if k % 2 else blue))

    def jaw_paint(Q, N, info): c, b = hide(Q, N, (0, -1, 0), 9); c = blend(c, pale * .8, np.full(len(Q), .5)); return blend(c, np.array((.3, .05, .1), np.float32), smooth(.4, .7, N[:, 2]) * (np.abs(Q[:, 0]) < .13)), .3, b
    jaw = s.solid({"jaw": None}, jaw_paint, cell=.02); jaw.put(Loft([(0, 3.65, 5.75, .28, .12, .18), (0, 4.1, 5.58, .23, .09, .15), (0, 4.6, 5.43, .155, .07, .11), (0, 5.02, 5.34, .12, .06, .09), (0, 5.2, 5.34, .07, .05, .06)], square=2.3))
    for y, l, q in ((5.1, .32, .045), (4.9, .12, .032), (4.72, .14, .036), (4.54, .16, .04), (4.36, .14, .036)): z = np.interp(y, [4.1, 4.6, 5.02, 5.2], [5.64, 5.47, 5.37, 5.36]); x = np.interp(y, [4.1, 5.1], [.16, .075]); jaw.extra.append(("jaw", claw((x, y, z), (x, y + .02, z + l), q, (0, -.02, 0), 7, 3), "#f3eee0"))
    # ------------------------------------------------ the moon it caught
    c = r.middle; arc = [(0, c.y + 1.4 * cos(t), c.z + 1.4 * sin(t), w, w * 1.15, w * 1.15) for t, w in zip((radians(62 + i * 26) for i in range(10)), (.02, .13, .24, .33, .38, .38, .33, .24, .13, .02))]; holes = [(.3, c.y + 1.35 * cos(radians(a)) + b, c.z + 1.35 * sin(radians(a)) + b * .4, q) for a, b, q in ((120, .1, .12), (150, -.12, .16), (175, .12, .1), (190, -.14, .13), (215, .08, .17), (240, -.1, .1), (262, .05, .09))]

    def crater(P, D, i):
        for x, y, z, q in holes: e = np.hypot(P[..., 1] - y, P[..., 2] - z); D = D + .05 * smooth(q, q * .6, e) - .022 * np.exp(-((e - q) / .025) ** 2)
        return D
    moon = s.solid({"moon": None}, lambda Q, N, i: (np.repeat(hexes("#d4e4ee"), len(Q), 0) * (1 + .18 * grain(Q, .5, 31))[:, None], .05, .012 * grain(Q, .14, 32)), cell=.026); moon.put(Loft(arc, part=3)); moon.detail(crater); moon.lights.append(("moon", "g", lambda P, D, i, plain: np.max([np.abs(np.hypot(P[..., 1] - c.y, P[..., 2] - c.z) - 1.4) - .022, D - .008, -(D + .05)], 0), None))
    for y, z, q in ((.5, .5, .34), (.15, -.35, .22), (.85, -.2, .16)): r.tag = "moon"; r.gem("*#dffcf6", c + V((0, y, z)), q * .5, q * 2.4, (0, .3, 1), 4)
    r.tag = None; s.build(); finish_lights(r)
