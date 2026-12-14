"""The other 15 robots of the 3 new rarities. Helpers and rules: designs_giants.py."""
from math import cos, pi, radians, sin

from designs import LR, V, turn
from designs_giants import RAINBOW, _robot, beast, disc, fang, four, galaxy, glare, hole, lean, legs
from eyes import draw_eye

MORE = [
    _robot("lunawolf", "Lunawolf", "galaxy", 36, "A wolf that caught the moon and never gave it back.", "#33425f", "#dfe8f7", "#2ee6c8"),
    _robot("gorillaxy", "Gorillaxy", "galaxy", 37, "A gorilla with a whole galaxy turning on its back.", "#1b2350", "#8a7bd8", "#2ee6c8"),
    _robot("cometaw", "Cometaw", "galaxy", 37, "A pirate parrot that rides its own comet tail.", "#8f1d4f", "#f0a53a", "#2ee6c8"),
    _robot("meteorhino", "Meteorhino", "galaxy", 38, "A rhino that hits as hard as a falling star.", "#40506b", "#b9c6dd", "#2ee6c8"),
    _robot("galagriff", "Galagriff", "galaxy", 38, "Half eagle, half lion, and king of the night sky.", "#33247f", "#e6c36a", "#2ee6c8"),
    _robot("ursanova", "Ursanova", "galaxy", 39, "The Great Bear, come down from the stars and hungry.", "#16324f", "#6fb0c9", "#2ee6c8"),
    _robot("singolem", "Singolem", "black-hole", 42, "A golem with a black hole where its heart should be.", "#3b3642", "#8d8398", "#ff8a1f"),
    _robot("abyssangler", "Abyssangler", "black-hole", 43, "A fish from the deepest dark. Its lamp is a black hole.", "#1d2b38", "#4f8290", "#ff8a1f"),
    _robot("cerbervoid", "Cerbervoid", "black-hole", 44, "Three heads, three mouths, and nothing gets past it.", "#2a2028", "#96403a", "#ff8a1f"),
    _robot("eclipsatops", "Eclipsatops", "black-hole", 44, "A horned dinosaur that carries an eclipse on its head.", "#33302f", "#a3835a", "#ff8a1f"),
    _robot("nullipede", "Nullipede", "black-hole", 45, "A centipede that digs through space itself.", "#2c2338", "#8a63b8", "#ff8a1f"),
    _robot("aeonsphinx", "Aeonsphinx", "infinity", 48, "It asks one riddle, and has waited forever for the answer.", "#1d3c86", "#f0c75e", "#f4f0ff"),
    _robot("foreversaur", "Foreversaur", "infinity", 49, "A dinosaur so old that time lives on its back.", "#134a42", "#f0c75e", "#f4f0ff"),
    _robot("infinishogun", "Infinishogun", "infinity", 50, "The last samurai. Its sword has every colour there is.", "#7a1430", "#f0c75e", "#f4f0ff"),
    _robot("starviathan", "Starviathan", "infinity", 50, "The sea monster of the Milky Way.", "#3a1f86", "#f0c75e", "#f4f0ff"),
]


def snout(r, h, w, l, high=.6, z=-.12, m="p", head="head", jaw="jaw", teeth=4, long=.35, big=.9, gape=-18):
    """A muzzle with teeth and, as its own part, a jaw. h: the middle of the skull. big: how long the front fangs are."""
    h = V(h); y = .5; r.tag = head
    r.box(m, h + V((0, y + l / 2, z)), (w, l, high), (-5, 0, 0), bev=.14, taper=.85); r.box("#08070b", h + V((0, y + l / 2 - .1, z - high * .55)), (w * .78, l * .9, .2), bev=0)
    for x in LR:
        for k in range(teeth):
            fang(r, h + V((x * w * .4, y + l - .12 - k * l * .22, z - high * .45)), big if k == 0 else long, .15 if k == 0 else .09, .04)
    r.jaws = getattr(r, "jaws", {}); j = r.jaws[jaw] = h + V((0, .2, z - high * .5)); r.tag = jaw
    a = radians(gape); at = lambda x, d, up=0: j + V((x, .25 + d * cos(a) - up * sin(a), d * sin(a) + up * cos(a) - .1))
    r.box(m, at(0, l / 2, 0), (w * .82, l, .26), (gape, 0, 0), bev=.06)
    for x in LR:
        for k in range(3):
            r.cyl("w", at(x * w * .33, l * (.9 - k * .25), .08), at(x * w * .33, l * (.92 - k * .25), .5 - k * .08), .1, 0, 4)
    r.tag = head


def paw(r, f, q, claw="g", pad="s"):
    r.ball(pad, f + V((0, q * .45, -.1)), (q, q * 1.4, .32), n=9, k=5)
    for x in (-.6, 0, .6):
        r.cyl(claw, f + V((x * q, q * 1.5, -.05)), f + V((x * q * 1.15, q * 2.5, -.36)), q * .27, 0, 5)


def ruff(r, a, b, rings, n, colours, spread=115, q=.32):
    """Blades round a neck from a to b. rings: (how far, distance, length, how far back)."""
    for j, (k, out, long, back) in enumerate(rings):
        for i in range(n):
            t = radians(-spread + i * 2 * spread / (n - 1) + 9 * (j % 2)); d = V((sin(t), 0, cos(t))); o = V(a).lerp(V(b), k) + d * out
            r.cyl(colours[(i + j) % len(colours)], o, o + d * long + V((0, -back, 0)), q, 0, 4)


# ---------------------------------------------------------------- Galaxy
@lean
def lunawolf(r):
    r.tag = "body"
    r.tube("p", [(0, -2.6, 4.35), (0, -1.9, 4.5), (0, -.8, 4.35), (0, .5, 4.5), (0, 1.6, 4.75), (0, 2.3, 4.9)], [.45, .9, .78, 1.1, 1.3, .85], 12); r.ball("s", (0, .9, 4.05), (.8, 1.5, .7), n=10, k=6)
    for i in range(6):
        y = 1.2 - i * .65; r.cyl("s" if i % 2 else "p", (0, y, 5.35 - i * .06), (0, y - .85, 6.15 - i * .1), .3, 0, 4)
    for x in LR:
        r.slab("s", [(x * 1.05, .8, 5.7), (x * 1.5, .7, 4.8), (x * 1.45, 1.8, 4.6), (x * 1.05, 2.0, 5.6)], .2)
        r.tube("g", [(x * .8, -2.0, 4.9), (x * .86, -1.1, 4.5), (x * 1.02, -.2, 4.75), (x * 1.18, .6, 4.45)], [0, .08, .08, 0], 4)
    for n, x, f in beast(r, ((.95, 1.5, 4.3), (1.15, .85, 2.95), (1.05, 1.6, 1.4), (1.05, 1.7, .42)), ((.8, -1.9, 4.4), (1.3, -1.1, 3.05), (1.0, -2.8, 1.85), (1.0, -2.35, .42)), (.62, .4, .28, .28)):
        paw(r, f, .44)
    r.tag = "tail"; a = r.hang = V((0, -2.55, 4.5)); r.ball("p", a, .42, n=8, k=5); r.tube("p", [a, a + V((0, -1.2, .35)), a + V((0, -2.5, 1.0))], [.36, .62, .3], 8)
    for i in range(7):
        t = i * 2.4; o = a + V((0, -1.1 - i * .2, .35 + i * .1)); d = V((cos(t), -.9, sin(t))).normalized(); r.cyl("s" if i % 2 else "p", o + d * .2, o + d * 1.35, .28, 0, 4)
    r.cyl("g", a + V((0, -2.4, .95)), a + V((0, -3.5, 1.5)), .3, 0, 5)
    r.tag = "neck"; a, b = r.neck = V((0, 2.0, 5.05)), V((0, 3.1, 5.85)); r.ball("p", a, .95, n=10, k=6); r.cyl("p", a, b, .92, .72, 10)
    ruff(r, a, b, ((.0, .7, 1.2, .9), (.45, .65, 1.1, .8), (.85, .55, .95, .7)), 8, ("s", "s", "p"), 140, .34)
    r.tag = "head"; h = V((0, 3.75, 6.1)); r.ball("p", h, (.92, 1.0, .8), n=12, k=8); snout(r, h, .85, 1.5, .52, -.16, big=.75); r.ball("d", h + V((0, 2.0, .08)), (.2, .14, .14), n=8, k=5); r.box("s", h + V((0, 1.0, .18)), (.36, 1.3, .14), (-8, 0, 0), bev=0)
    for x in LR:
        draw_eye("moon", r, h + V((x * .5, .74, .24)), .3, (x * .45, 1, .12), x)
        e = h + V((x * .5, -.1, .55)); t = e + V((x * .25, -.3, 1.45)); r.cyl("p", e, t, .42, 0, 4); r.cyl("g", e + V((0, .2, .05)), e.lerp(t, .72) + V((0, .12, 0)), .2, 0, 4)
        for k in range(2):
            r.cyl("s", h + V((x * .7, .1, -.15 - k * .3)), h + V((x * 1.45, -.5, -.45 - k * .35)), .28, 0, 4)
    r.tag = "moon"; c = r.middle = V((0, -.9, 7.75)); r.tube("g", [c + V((0, 1.45 * cos(t), 1.45 * sin(t))) for t in (radians(60 + i * 24) for i in range(11))], [0, .16, .28, .37, .42, .44, .42, .37, .28, .16, 0], 8)
    for i, (y, z, q) in enumerate(((.5, .5, .34), (.15, -.35, .22), (.85, -.2, .16))):
        r.gem("w", c + V((0, y, z)), q * .55, q * 2.4, (0, .3, 1), 4)


@lean
def gorillaxy(r):
    r.tag = "body"
    r.tube("p", [(0, -2.0, 2.9), (0, -1.5, 3.4), (0, -.5, 4.2), (0, .6, 5.0), (0, 1.5, 5.4), (0, 2.1, 5.4)], [.75, 1.25, 1.5, 1.85, 1.75, .9], 13); r.ball("s", (0, 1.15, 4.35), (1.35, 1.1, 1.0), n=12, k=7); r.slab("s", [(0, 2.3, 5.1), (.95, 2.05, 4.7), (0, 2.25, 3.7), (-.95, 2.05, 4.7)], .2)
    r.gem("g", (0, 2.42, 4.6), .26, .85, (0, .1, 1), 4)
    for x in LR:
        r.slab("s", [(x * 1.2, .6, 6.6), (x * 2.3, .7, 6.1), (x * 2.5, 1.9, 5.5), (x * 1.4, 2.2, 6.2)], .34)
        for k in range(3):
            r.cyl("g" if k == 1 else "s", (x * (1.7 + k * .28), 1.0 + k * .2, 6.2 - k * .2), (x * (2.1 + k * .45), .5 + k * .1, 7.1 - k * .35), .24, 0, 5)
        for k in range(3):
            r.tube("g", [(x * 1.05, -1.5 + k * .55, 4.3 + k * .42), (x * 1.5, -1.2 + k * .55, 3.8 + k * .42), (x * 1.35, -.9 + k * .55, 3.2 + k * .4)], [0, .09, 0], 4)
        for f in legs(r, four(x, ((1.45, 5.3), (1.0, 3.1), (1.9, .62)), ((-1.5, 3.0), (-.75, 1.9), (-1.6, .4)), (1.7, 2.1, 1.75), (.95, 1.45, 1.25)), (.85, .62, .48), "p", "p", "s"):
            back = f.y < 0; r.box("s", f + V((0, .2, -.18 if back else -.2)), (.95, 1.35, .42) if back else (1.15, 1.2, .8), bev=.12)
            for q in (-.36, 0, .36):
                r.box("d", f + V((q, .95 if back else .85, -.22)), (.28, .4, .3 if back else .55), bev=.04)
            if not back:
                r.tag = f"front{x}_low"; r.ring("g", f + V((x * .06, -.22, .85)), .62, .09, (x * .15, -.4, 1), n=14, k=4)
    r.tag = "head"; h = V((0, 2.65, 6.35)); r.neck = V((0, 1.9, 5.8)); r.cyl("p", r.neck - V((0, .3, 0)), h, 1.0, .75, 10); r.ball("p", h, (.98, .95, .98), n=12, k=8); r.cyl("s", h + V((0, -.35, .5)), h + V((0, -.95, 1.75)), .55, 0, 5)
    r.ball("s", h + V((0, .72, -.1)), (.72, .4, .62), n=10, k=6); r.box("p", h + V((0, .82, .45)), (1.65, .5, .3), (-14, 0, 0), bev=.06); snout(r, h + V((0, -.1, -.28)), 1.05, .85, .5, -.12, "s", teeth=3, big=.75, long=.25)
    for x in LR:
        draw_eye("laser", r, h + V((x * .38, 1.0, .16)), .26, (x * .25, 1, 0), x); r.ball("d", h + V((x * .17, 1.28, -.24)), (.1, .08, .08), n=6, k=4); r.ball("s", h + V((x * 1.0, -.05, .05)), (.14, .28, .32), n=8, k=5)
    r.tag = "galaxy"; r.middle = V((0, -1.5, 6.3)); r.axis = V((0, -.75, .8)).normalized(); galaxy(r, r.middle, 1.95, r.axis, 3, .2)
    r.tag = "body"; r.cyl("d", (0, -.7, 5.1), (0, -1.35, 6.0), .22, n=6)


@lean
def cometaw(r):
    """Flies: it hangs forward, with a comet for a tail."""
    r.tag = "body"; blue = "#2757c9"; r.tube("p", [(0, -1.9, 4.6), (0, -1.2, 4.75), (0, 0, 5.1), (0, 1.1, 5.6), (0, 1.9, 6.2)], [.5, 1.0, 1.3, 1.2, .8], 13); r.ball("s", (0, .7, 4.95), (.95, 1.2, .85), (25, 0, 0), n=11, k=7)
    for k in range(4):
        for x in (-.5, 0, .5):
            y = 1.35 - k * .55; r.slab("s" if k % 2 else "*#ffd24d", [(x - .28, y, 4.75 - k * .14), (x + .28, y, 4.75 - k * .14), (x, y - .6, 4.2 - k * .1)], .12)
    r.joints = {}
    for x in LR:
        r.tag = f"foot{x}"; a = r.joints[x] = V((x * .55, -.5, 4.2)); b = a + V((x * .12, -.35, -.85)); r.ball("p", a, .42, n=8, k=5); r.cyl("s", a, b, .26, .18, 7)
        for q in (-.3, 0, .3):
            r.cyl("d", b, b + V((q, .55, -.45)), .13, 0, 5)
        r.cyl("d", b, b + V((0, -.5, -.3)), .13, 0, 5)
    r.wings = {}
    for x in LR:  # feathers in three colours
        s, el, w = V((x * .9, .7, 5.85)), V((x * 2.7, 1.1, 6.9)), V((x * 4.6, .6, 7.2)); r.wings[x] = (s, el); r.tag = f"wing{x}"; r.ball("p", s, .45, n=8, k=5); r.cyl("p", s, el, .34, .26, 8); r.ball("s", el, .32, n=8, k=5)
        for i in range(5):
            a = s.lerp(el, (i + .2) / 5); r.slab((blue, "s", "g")[i % 3], [a + V((-x * .05, 0, .04)), a + V((x * .44, .05, .04)), a + V((x * .42, -2.1 - i * .12, -.35)), a + V((x * .12, -2.5 - i * .14, -.45))], .1)
            r.slab("p", [a + V((-x * .05, .05, .14)), a + V((x * .46, .1, .14)), a + V((x * .4, -1.1, .0)), a + V((x * .05, -1.2, -.02))], .12)
        r.tag = f"tip{x}"; r.cyl("p", el, w, .24, .1, 8)
        for i in range(6):
            a = el.lerp(w, i / 5.5); t = radians(i * 15); d = V((x * sin(t), -cos(t), -.12)); side = V((cos(t) * x, sin(t), 0)) * .27; l = 2.6 - i * .08; r.slab((blue, "s", "g")[i % 3], [a - side, a + side, a + side * .8 + d * l * .8, a + d * l, a - side * .8 + d * l * .8], .1)
    r.tails = [V((0, -1.8, 4.6)), V((0, -3.4, 4.25)), V((0, -5.4, 4.1)), V((0, -7.4, 4.3))]; cols = ("p", "s", blue, "g", blue, "s", "p")
    for k in range(3):
        r.tag = f"tail{k}"; a, b = r.tails[k], r.tails[k + 1]; w0, w1 = (.55, 1.2, 1.75)[k], (1.2, 1.75, 2.3)[k]
        if k == 0: r.ball("p", a, .55, n=8, k=5)
        for i, c in enumerate(cols):
            x = (i - 3) * .2; z = -abs(i - 3) * .06; e = b + V((0, -2.0 + abs(i - 3) * .45, 0)) if k == 2 else b
            if k == 2 and c in ("p", "s"): c = "*#9afbe9"
            r.slab(c, [a + V((x * w0 - .11 * w0, 0, z)), a + V((x * w0 + .11 * w0, 0, z)), b + V((x * w1 + .11 * w1, 0, z)), e + V((x * w1 * 1.1, -.1, z)), b + V((x * w1 - .11 * w1, 0, z))], .12)
    for i, (x, y, z) in enumerate(((-.5, -.6, .35), (.55, -1.1, .3), (-.2, -1.7, .4), (.2, -.2, .45))):  # sparks over it
        r.star("*#eafffb", r.tails[2] + V((x, y, z)), .3, 6)
    r.tag = "head"; r.neck = V((0, 1.8, 6.1)); h = V((0, 2.55, 6.85)); r.cyl("p", r.neck, h, .82, .75, 10); r.ball("p", h, (.95, 1.0, .95), n=12, k=8)
    for x in LR:
        r.slab("w", [h + V((x * .72, .72, .5)), h + V((x * .96, .2, .3)), h + V((x * .94, .15, -.35)), h + V((x * .72, .72, -.5)), h + V((x * .55, .95, 0))], .12); draw_eye("gem", r, h + V((x * .84, .52, .1)), .25, (x * .9, .75, .05), x); r.slab("d", [h + V((x * .5, 1.05, .22)), h + V((x * .62, 1.0, .46)), h + V((x * 1.12, -.1, .95)), h + V((x * 1.05, -.05, .6))], .3)
    r.tube("d", [h + V((0, .7, .25)), h + V((0, 1.45, .25)), h + V((0, 2.0, -.3)), h + V((0, 1.95, -1.05))], [.62, .55, .34, 0], 8)
    for i in range(5):
        t = i / 4; r.cyl(("s", "g", blue, "g", "s")[i], h + V(((i - 2) * .16, -.25 + .05 * abs(i - 2), .8)), h + V(((i - 2) * .42, -1.5 + abs(i - 2) * .2, 2.0 - abs(i - 2) * .3)), .2, 0, 4)
    r.jaws = {"jaw": h + V((0, .55, -.45))}; r.tag = "jaw"; j = r.jaws["jaw"]; r.tube("d", [j, j + V((0, .6, -.25)), j + V((0, 1.05, -.1))], [.4, .34, .05], 7); r.box("*#ff4d7a", j + V((0, .5, .0)), (.26, .7, .12), (-10, 0, 0), bev=0)


@lean
def meteorhino(r):
    r.tag = "body"
    r.tube("p", [(0, -3.0, 4.0), (0, -2.4, 4.3), (0, -1.0, 4.3), (0, .6, 4.6), (0, 1.8, 4.8), (0, 2.6, 4.5)], [.7, 1.5, 1.6, 1.75, 1.7, 1.15], 14)
    for i, (y, q) in enumerate(((1.7, 1.86), (.35, 1.86), (-1.0, 1.74), (-2.3, 1.6))):  # plates of armour
        c = V((0, y, 4.55 if i < 2 else 4.3)); ps = [radians(a) for a in (-72, -36, 0, 36, 72)]
        for a, b in zip(ps, ps[1:]):
            r.slab("s", [c + V((sin(a) * q, .62, cos(a) * q)), c + V((sin(b) * q, .62, cos(b) * q)), c + V((sin(b) * (q + .12), -.62, cos(b) * (q + .12))), c + V((sin(a) * (q + .12), -.62, cos(a) * (q + .12)))], .2)
        r.cyl("g", c + V((0, .2, q - .05)), c + V((0, -.75, q + 1.0)), .3, 0, 5)
        for x in LR:
            r.cyl("s", c + V((x * q * .7, .1, q * .7)), c + V((x * q * 1.05, -.6, q * 1.05)), .22, 0, 4)
    for x in LR:
        r.tube("g", [(x * 1.4, -2.0, 3.6), (x * 1.6, -.8, 3.4), (x * 1.75, .4, 3.7), (x * 1.6, 1.5, 3.6)], [0, .1, .1, 0], 4)
        for f in legs(r, four(x, ((1.6, 3.9), (1.95, 2.2), (1.7, .55)), ((-1.95, 3.8), (-1.45, 2.2), (-2.1, .55)), (1.3, 1.5, 1.4), (1.1, 1.4, 1.3)), (.82, .66, .48), "p", "p", "s"):
            r.cyl("s", f - V((0, 0, .55)), f + V((0, 0, .12)), .68, .58, 9)
            for q in (-.38, 0, .38):
                r.box("d", f + V((q, .55, -.38)), (.32, .34, .32), bev=.05)
    r.tag = "tail"; a = r.hang = V((0, -3.1, 4.3)); r.ball("p", a, .3, n=8, k=5); r.tube("p", [a, a + V((0, -.8, -.2)), a + V((0, -1.1, -1.0))], [.22, .16, .12], 6); r.cyl("g", a + V((0, -1.1, -.9)), a + V((0, -1.35, -1.9)), .3, 0, 5)
    r.tag = "neck"; a, b = r.neck = V((0, 2.4, 4.7)), V((0, 3.4, 4.35)); r.ball("p", a, 1.08, n=11, k=7); r.cyl("p", a, b, 1.05, .92, 11); r.slab("s", [(-.9, 2.5, 5.6), (.9, 2.5, 5.6), (.7, 3.5, 5.25), (-.7, 3.5, 5.25)], .2)
    r.tag = "head"; h = V((0, 3.85, 4.25)); r.box("p", h, (1.7, 1.6, 1.5), (-14, 0, 0), bev=.24); r.box("p", h + V((0, 1.35, -.42)), (1.3, 1.6, 1.05), (-16, 0, 0), bev=.2); r.box("s", h + V((0, 1.25, .1)), (.95, 1.7, .22), (-17, 0, 0), bev=.05); r.box("#08070b", h + V((0, 1.75, -.98)), (1.0, .9, .14), (-14, 0, 0), bev=0)
    o = h + V((0, 1.75, .05)); r.cyl("d", o - V((0, 0, .15)), o + V((0, .12, .3)), .52, .42, 8); r.tube("s", [o + V((0, .08, .2)), o + V((0, .5, 1.2)), o + V((0, .62, 1.9))], [.42, .3, .2], 7); r.tube("g", [o + V((0, .62, 1.85)), o + V((0, .6, 2.5)), o + V((0, .35, 3.3))], [.21, .15, 0], 7)
    r.cyl("g", h + V((0, .7, .55)), h + V((0, .85, 1.75)), .28, 0, 6)
    for x in LR:
        glare(r, h + V((x * .72, .66, .28)), .32, x, brow="s"); r.ball("d", h + V((x * .34, 2.1, -.5)), (.13, .12, .12), n=7, k=4); r.cyl("p", h + V((x * .65, -.45, .6)), h + V((x * 1.05, -.6, 1.5)), .3, .05, 5); fang(r, h + V((x * .55, 1.95, -.95)), -.75, .16, .25)
        for k in range(2):  # fire beside its horn, like a meteor
            r.cyl("g" if k else "*#9afbe9", o + V((x * .32, -.1 - k * .3, .25)), o + V((x * (.75 + k * .2), -1.1 - k * .4, .95 - k * .15)), .2, 0, 4)
    r.jaws = {"jaw": h + V((0, .5, -.75))}; r.tag = "jaw"; r.box("s", h + V((0, 1.35, -1.22)), (1.0, 1.5, .3), (-20, 0, 0), bev=.08)


@lean
def galagriff(r):
    gold = "s"; r.tag = "body"; r.tube("p", [(0, -2.2, 4.9), (0, -1.5, 5.05), (0, -.4, 4.95), (0, .8, 5.25), (0, 1.8, 5.7)], [.55, 1.0, .9, 1.25, 1.0], 13)
    ruff(r, (0, 1.0, 5.4), (0, 1.9, 5.9), ((.0, .95, .7, 1.0), (.9, .8, .75, .9)), 6, (gold, "w"), 44, .3); r.gem("g", (0, 2.1, 4.95), .28, .9, (0, .5, 1), 4)
    r.joints = {}
    for x in LR:
        r.tag = "body"; r.slab(gold, [(x * .95, .3, 5.6), (x * 1.3, .4, 4.9), (x * 1.25, 1.4, 4.9), (x * 1.0, 1.5, 5.6)], .16)
        for n, y, z, q in (("front", 1.25, 4.7, .36), ("back", -1.55, 4.75, .55)):  # an eagle's claws in front, a lion's paws behind
            r.tag = f"{n}{x}"; a = r.joints[r.tag] = V((x * .8, y, z)); k = a + V((x * .25, .55 if n == "front" else .45, -.95)); f = k + V((0, -.35 if n == "front" else -1.15, -.95 if n == "front" else -.55)); r.ball("p", a, q * 1.2, n=9, k=6); r.cyl("p", a, k, q, q * .7, 8); r.ball(gold, k, q * .75, n=8, k=5); r.cyl(gold if n == "front" else "p", k, f, q * .62, q * .45, 8)
            for t in (-1, 0, 1):
                r.cyl("d" if n == "front" else "g", f + V((t * .14, .05, 0)), f + V((t * .42, .75, -.45)), .17, 0, 5)
            if n == "front": r.cyl("d", f, f + V((0, -.6, -.35)), .16, 0, 5)
            else: r.ball("p", f, (.34, .45, .24), n=8, k=5)
    r.tails = [V((0, -2.1, 4.95)), V((0, -3.5, 4.7)), V((0, -4.8, 5.1))]
    for k in range(2):
        r.tag = f"tail{k}"; a, b = r.tails[k], r.tails[k + 1]; r.ball("p", a, .3 - k * .08, n=7, k=5); r.cyl("p", a, b, .25 - k * .06, .17 - k * .03, 8)
    for i in range(6):
        t = i * pi / 3; r.cyl("g" if i % 2 else gold, r.tails[2] + V((0, .1, 0)), r.tails[2] + V((cos(t) * .5, -1.25, sin(t) * .5)), .2, 0, 4)
    r.wings = {}
    for x in LR:
        s, el, w = V((x * .85, .9, 6.2)), V((x * 2.5, 1.1, 7.9)), V((x * 4.6, .5, 8.5)); r.wings[x] = (s, el); r.tag = f"wing{x}"; r.ball(gold, s, .42, n=8, k=5); r.cyl(gold, s, el, .34, .25, 8); r.ball(gold, el, .33, n=8, k=5)
        for i in range(5):
            a = s.lerp(el, (i + .3) / 5); side = (el - s).normalized() * .27; r.slab("p" if i % 2 else "#4a37a8", [a - side, a + side, a + side * .8 + V((0, -2.0 - i * .12, -.75)), a + V((0, -2.4 - i * .12, -.95)), a - side * .8 + V((0, -2.0 - i * .12, -.75))], .12)
            r.slab(gold, [a - side + V((0, .05, .12)), a + side + V((0, .05, .12)), a + side * .7 + V((0, -.95, -.2)), a - side * .7 + V((0, -.95, -.2))], .12)
        r.tag = f"tip{x}"; r.cyl(gold, el, w, .26, .1, 8)
        for i in range(7):
            a = el.lerp(w, i / 6.3); t = radians(i * 14); d = V((x * sin(t), -cos(t), -.22 + i * .05)); side = V((cos(t) * x, sin(t), .1)) * .27; l = 2.9 - abs(i - 4) * .12; r.slab("p" if i % 2 else "#4a37a8", [a - side, a + side, a + side * .8 + d * l * .82, a + d * l, a - side * .8 + d * l * .82], .12); r.slab("g", [a - side * .35 + d * l * .5, a + side * .35 + d * l * .5, a + d * l * .95], .16)
    r.tag = "neck"; a, b = r.neck = V((0, 1.8, 5.85)), V((0, 2.7, 7.1)); r.ball("w", a, .85, n=10, k=6); r.cyl("w", a, b, .82, .65, 10); ruff(r, a, b, ((.5, .6, .7, .8),), 9, ("w", gold), 150, .26)
    r.tag = "head"; h = V((0, 3.1, 7.5)); r.ball("w", h, (.82, .95, .78), n=12, k=8)
    r.tube(gold, [h + V((0, .6, .15)), h + V((0, 1.4, .1)), h + V((0, 1.95, -.35)), h + V((0, 1.9, -1.0))], [.55, .46, .28, 0], 8)
    for x in LR:
        draw_eye("flame", r, h + V((x * .58, .62, .18)), .28, (x * .75, 1, .05), x); r.box("p", h + V((x * .56, .7, .48)), (.72, .42, .14), (-12, x * -20, x * -26), bev=0); r.cyl("p", h + V((x * .45, -.3, .5)), h + V((x * .75, -1.0, 1.7)), .3, 0, 4); r.cyl("g", h + V((x * .46, -.16, .52)), h + V((x * .68, -.75, 1.35)), .16, 0, 4)
    r.jaws = {"jaw": h + V((0, .45, -.35))}; j = r.jaws["jaw"]; r.tag = "jaw"; r.tube(gold, [j, j + V((0, .75, -.35)), j + V((0, 1.2, -.42))], [.38, .28, .04], 7)


@lean
def ursanova(r):
    r.tag = "body"
    r.tube("p", [(0, -2.9, 3.9), (0, -2.1, 4.4), (0, -.8, 4.5), (0, .7, 4.85), (0, 1.7, 5.1), (0, 2.5, 4.8)], [.7, 1.45, 1.45, 1.75, 1.95, 1.2], 14); r.ball("s", (0, .9, 3.85), (1.3, 1.9, .9), n=11, k=6)
    for i in range(9):
        y = 1.9 - i * .55; r.cyl("s" if i % 2 else "p", (0, y, (6.7 if y > .5 else 6.1) - max(0, -y) * .12), (0, y - .85, (7.5 if y > .5 else 6.75) - max(0, -y) * .12), .34, 0, 4)
    dipper = [(-2.5, 5.0), (-1.75, 5.35), (-1.0, 5.1), (-.35, 4.85), (.0, 4.1), (1.0, 4.35), (.75, 5.15)]  # the Great Bear, on both sides
    for x in LR:
        on = [V((x * (1.62 + .18 * max(0, y + .6) - abs(z - 4.6) * .22), y, z)) for y, z in dipper]
        for i, p in enumerate(on):
            r.gem("*#eafffb", p, .16, .55, (0, .2, 1), 4)
            if i: r.tube("g", [on[i - 1], p], .045, 4)
        r.tube("g", [on[3], on[6]], .045, 4)
        r.slab("s", [(x * 1.45, .9, 6.5), (x * 2.15, 1.0, 5.6), (x * 2.1, 2.0, 5.4), (x * 1.4, 2.2, 6.3)], .28)
        for k in range(2): r.cyl("s", (x * 1.75, 1.2 + k * .5, 6.0), (x * 2.55, .7 + k * .5, 6.9), .24, 0, 5)
    for n, x, f in beast(r, ((1.4, 1.7, 4.3), (1.85, 1.2, 2.8), (1.5, 1.7, 1.45), (1.5, 1.8, .48)), ((1.2, -2.1, 4.0), (2.0, -1.65, 2.7), (1.45, -2.95, 1.6), (1.4, -2.3, .48)), (.95, .66, .52, .5)):
        paw(r, f, .68)
    r.tag = "tail"; a = r.hang = V((0, -3.0, 4.2)); r.ball("p", a, .48, n=8, k=5); r.star("g", a + V((0, -.6, .15)), .62, 9)
    r.tag = "neck"; a, b = r.neck = V((0, 2.2, 5.1)), V((0, 3.2, 5.3)); r.ball("p", a, 1.35, n=11, k=7); r.cyl("p", a, b, 1.3, 1.0, 11); ruff(r, a, b, ((.1, 1.05, .9, .9), (.7, .9, .8, .8)), 8, ("s", "p"), 130, .38)
    r.tag = "head"; h = V((0, 3.9, 5.45)); r.ball("p", h, (1.2, 1.1, 1.0), n=13, k=8); snout(r, h + V((0, .1, -.1)), 1.05, 1.2, .68, -.2, "s", big=.95, long=.42); r.ball("d", h + V((0, 1.85, .02)), (.28, .16, .2), n=8, k=5)
    for x in LR:
        draw_eye("star", r, h + V((x * .58, .92, .3)), .34, (x * .4, 1, .12), x); r.box("p", h + V((x * .58, .95, .68)), (.9, .42, .18), (-12, x * -20, x * -22), bev=0)
        r.cyl("p", h + V((x * .75, -.2, .6)), h + V((x * 1.1, -.35, 1.35)), .42, .2, 5); r.cyl("g", h + V((x * .78, 0, .68)), h + V((x * 1.05, -.12, 1.25)), .22, .08, 5)
    r.tag = "nova"; r.middle = V((0, -.9, 7.75)); r.star("g", r.middle, 1.25, 14, inner=.42); r.ball("*#eafffb", r.middle, .62, n=8, k=6)


# ---------------------------------------------------------------- Black Hole
@lean
def singolem(r):
    r.tag = "body"; fire = "*#ffc23d"
    r.box("p", (0, -.1, 6.7), (3.9, 2.1, 2.0), (6, 0, 0), bev=.3, taper=1.1); r.box("s", (0, 0, 5.1), (2.4, 1.6, 1.0), bev=.2); r.box("p", (0, 0, 4.3), (2.5, 1.7, .9), bev=.2); r.box("g", (0, .82, 5.1), (1.5, .1, .16), bev=0)
    for x, y, z, s, a in ((-1.2, -.4, 8.0, 1.2, 14), (.2, -.75, 8.15, 1.35, -8), (1.35, -.35, 7.95, 1.1, -20), (0, -1.3, 7.0, 1.6, 10)):  # rocks grown on its back
        r.box("s", (x, y, z), (s, s * .9, s * .8), (a, a * .7, a), bev=.12)
    for x, y, z in ((-.7, -1.0, 8.4), (.95, -.9, 8.35), (-1.8, -.5, 8.1)):
        r.cyl("g", (x, y, z), (x * 1.25, y - .5, z + 1.1), .26, 0, 5)
    c = V((0, 1.05, 6.65)); r.cyl("d", c - V((0, .3, 0)), c, 1.12, n=14); r.ball("#08070b", c, (.85, .5, .85), n=14, k=8); r.ring("g", c + V((0, .1, 0)), 1.02, .14, (0, 1, 0), n=22, k=4)
    for i in range(8):  # cracks run away from the hole
        a, b = turn(i, 8, .2); r.tube("g", [c + V((a * 1.0, .0, b * 1.0)), c + V((a * 1.35 + .1, -.02, b * 1.2)), c + V((a * 1.75, -.08, b * 1.3))], [.09, .07, 0], 4)
    r.tag = "disc"; r.middle = c; r.axis = V((.25, .5, 1)).normalized(); disc(r, c, 1.8, r.axis, .11)
    for f, x in zip(legs(r, [(f"leg{x}", (x * .85, 0, 4.2), (x * 1.0, .35, 2.6), (x * 1.05, -.05, .75), 0 if x > 0 else .5) for x in LR], (.68, .56, .52), "d", "d", "s"), LR):
        r.box("p", f + V((0, .25, -.4)), (1.45, 2.0, .7), bev=.15)
        for q in (-.42, 0, .42):
            r.box("s", f + V((q, 1.25, -.5)), (.36, .4, .48), bev=.06)
        r.tag = f"leg{x}_low"; r.box("p", f + V((0, .05, .95)), (1.3, 1.3, 1.3), (0, 0, x * 8), bev=.16, taper=.88); r.box("g", f + V((0, .68, .95)), (.7, .1, .13), (0, 25, 0), bev=0); r.tag = f"leg{x}"; r.box("s", (x * .95, .15, 3.5), (1.1, 1.05, .95), bev=.14)
    r.arms = {}
    for x in LR:
        s, h = V((x * 2.55, 0, 7.2)), V((x * 3.05, .95, 4.2)); r.arms[x] = (s, h); r.tag = f"arm{x}"; r.box("s", s + V((x * .1, 0, .2)), (1.5, 1.6, 1.3), (0, x * 12, 0), bev=.2); r.cyl("g", s + V((x * .3, 0, .7)), s + V((x * .75, -.1, 2.0)), .34, 0, 5)
        for i, q in enumerate((.42, .34, .28)):  # stones that float where its arm should be
            r.gem("p" if i % 2 else "s", s.lerp(h, .34 + i * .17), q, q * 2.1, (x * .4, i - 1, .8), 5)
        r.tag = f"hand{x}"; r.box("p", h, (1.45, 1.6, 1.4), (12, 0, 0), bev=.2); r.ring("g", h + V((0, -.05, .78)), .56, .1, (0, 0, 1), n=14, k=4)
        for k in range(3):
            r.box("s", h + V((-.45 + k * .45, .75, -.32)), (.4, .6, .75), (16, 0, 0), bev=.07)
    r.tag = "head"; r.neck = V((0, .35, 7.6)); h = V((0, .85, 8.25)); r.box("p", h, (1.5, 1.3, 1.15), (4, 0, 0), bev=.2); r.box("s", h + V((0, .55, -.48)), (1.15, .75, .42), bev=.1); r.box("s", h + V((0, .62, .42)), (1.6, .5, .28), (-12, 0, 0), bev=.06)
    for x in LR:
        glare(r, h + V((x * .37, .72, .08)), .31, x, brow="s"); r.cyl("s", h + V((x * .65, -.1, .4)), h + V((x * 1.35, -.2, 1.3)), .28, 0, 5)
        for k in range(2):
            fang(r, h + V((x * (.18 + k * .28), .95, -.62)), -.42, .11)


@lean
def abyssangler(r):
    r.tag = "body"; c = V((0, 0, 4.2)); r.ball("p", c, (1.95, 2.5, 1.95), n=18, k=11); r.ball("#08070b", c + V((0, 1.15, -.35)), (1.62, 1.62, 1.2), n=14, k=8)
    for i in range(7):  # a fin of spikes
        y = 1.0 - i * .52; z = 4.2 + 1.95 * (1 - (y / 2.5) ** 2) ** .5; r.cyl("s" if i % 2 else "g", (0, y, z - .25), (0, y - .7, z + 1.2 - abs(i - 2) * .12), .24, 0, 4)
        if i: r.slab("s", [(0, y + .52, z), (0, y, z), (0, y - .5, z + .75), (0, y + .02, z + .85)], .08)
    for x in LR:
        for k in range(3):
            r.tube("g", [(x * (1.92 - k * .12), -.1 - k * .45, 4.9), (x * (2.0 - k * .13), -.25 - k * .45, 4.2), (x * (1.88 - k * .12), -.1 - k * .45, 3.5)], [0, .1, 0], 4)
        for y, z, q in ((.6, 5.4, .16), (-.9, 5.3, .12), (-1.3, 3.2, .14), (-.4, 2.7, .12)):
            r.gem("g", (x * 1.95 * (1 - ((y / 2.5) ** 2) - ((z - 4.2) / 1.95) ** 2) ** .5, y, z), q, q * 2.4, (x, 0, .3), 4)
        glare(r, c + V((x * 1.02, 1.85, 1.12)), .46, x, brow="s"); r.tag = "body"
        r.cyl("s", c + V((x * 1.25, 1.2, 1.35)), c + V((x * 2.0, .5, 2.4)), .28, 0, 5)
    for i in range(11):  # upper teeth, long and crooked
        a = radians(-80 + i * 16); fang(r, c + V((1.62 * sin(a), .95 + 1.62 * cos(a), .42)), (1.15, .6, .95, .5)[i % 4], .16, .12)
    r.jaws = {"jaw": c + V((0, .5, -.75))}; j = r.jaws["jaw"]; r.tag = "jaw"; r.ball("p", j + V((0, .95, -.55)), (1.85, 1.85, .62), (-16, 0, 0), n=15, k=7); r.ball("*#ff5a1f", j + V((0, 1.0, -.18)), (1.2, 1.2, .25), (-16, 0, 0), n=11, k=5)
    for i in range(10):
        a = radians(-76 + i * 17); o = j + V((1.62 * sin(a), .95 + 1.62 * cos(a), -.28 - .45 * cos(a))); r.cyl("w", o, o + V((0, .14, (1.35, .7, 1.0)[i % 3])), .17, 0, 5)
    for x in LR:
        r.cyl("s", j + V((x * 1.2, 1.6, -1.0)), j + V((x * 1.5, 1.9, -1.75)), .2, 0, 4)
    r.tag = "lure"; a = r.lure = c + V((0, 1.0, 1.65)); pts = [a, a + V((0, .5, 1.5)), a + V((0, 1.7, 2.3)), a + V((0, 2.9, 1.95))]; r.ball("s", a, .3, n=8, k=5); r.tube("s", pts, [.24, .2, .16, .12], 7); k = r.middle = pts[-1] + V((0, .35, -.55)); r.ball("#08070b", k, .55, n=12, k=8); r.ring("g", k, .62, .09, (0, 1, .1), n=16, k=4)
    r.tag = "disc"; r.axis = V((.3, .2, 1)).normalized(); r.ring("*#ffc23d", k, .85, .08, r.axis, n=22, k=4); r.ring("*#ff5a1f", k, 1.08, .07, r.axis, n=24, k=4)
    _, u, v = r.basis(r.axis)
    for i in range(4):
        p, q = turn(i, 4); r.gem("*#fff0c0", k + (u * p + v * q) * 1.0, .12, .4, u * -q + v * p, 4)
    r.fins = {}
    for x in LR:
        r.tag = f"fin{x}"; a = r.fins[x] = c + V((x * 1.8, -.2, -.5)); r.ball("p", a, .4, n=8, k=5)
        for i in range(4):
            t = radians(-25 - i * 22); t2 = radians(-25 - (i + 1) * 22); d = lambda t, l: a + V((x * cos(t) * l * .85, sin(t) * l, .16 * l)); r.slab("s", [a, d(t, 2.3 - i * .2), d((t + t2) / 2, 1.7 - i * .15), d(t2, 2.1 - i * .2)], .1); r.tube("g", [a, d(t, 2.45 - i * .2)], [.09, .02], 4)
    r.tails = [c + V((0, -2.1, 0)), c + V((0, -3.6, .1)), c + V((0, -4.8, .2))]
    r.tag = "tail0"; a, b = r.tails[0], r.tails[1]; r.ball("p", a, .95, n=10, k=6); r.cyl("p", a, b, .95, .48, 10); r.slab("s", [a + V((0, -.3, .8)), b + V((0, .2, .45)), b + V((0, -.4, 1.2)), a + V((0, -.9, 1.6))], .1)
    r.tag = "tail1"; r.ball("p", b, .48, n=8, k=5); r.cyl("p", b, r.tails[2], .46, .2, 8); e = r.tails[2]
    for z in (1, -1):
        r.slab("s", [b + V((0, -.2, z * .2)), e + V((0, -1.3, z * 2.2)), e + V((0, -.75, z * .9)), e + V((0, -1.5, z * .75)), e + V((0, -.5, 0))], .12); r.tube("g", [b + V((0, -.2, z * .2)), e + V((0, -1.3, z * 2.2))], [.1, .02], 4)


@lean
def cerbervoid(r):
    red = "s"; r.tag = "body"
    r.tube("p", [(0, -2.9, 4.1), (0, -2.1, 4.3), (0, -.9, 4.2), (0, .5, 4.5), (0, 1.6, 4.9), (0, 2.3, 4.9)], [.55, 1.1, .95, 1.3, 1.65, 1.1], 13)
    for i in range(6):
        y = .9 - i * .65; r.cyl("g" if i % 2 else red, (0, y, 5.35 - i * .08), (0, y - .7, 6.5 - i * .12), .3, 0, 5)
    for x in LR:
        r.slab(red, [(x * 1.3, .7, 6.0), (x * 1.95, .8, 5.2), (x * 1.9, 1.8, 5.0), (x * 1.3, 2.0, 6.0)], .26); r.cyl(red, (x * 1.6, 1.1, 5.6), (x * 2.35, .4, 6.6), .26, 0, 5)
        for k in range(3):  # ribs of fire
            r.tube("g", [(x * .85, .1 - k * .5, 5.0), (x * 1.12, 0 - k * .5, 4.4), (x * .85, .15 - k * .5, 3.65)], [0, .1, 0], 4)
    for n, x, f in beast(r, ((1.2, 1.5, 4.3), (1.45, .85, 2.95), (1.3, 1.6, 1.45), (1.3, 1.7, .45)), ((.95, -2.1, 4.2), (1.5, -1.3, 2.95), (1.15, -2.9, 1.8), (1.15, -2.5, .45)), (.8, .52, .4, .38), joint=red):
        paw(r, f, .56, "w", "p"); r.tag = f"{n}{x}_shin"; r.ring("g", f + V((0, 0, .3)), .42, .08, (0, 0, 1), n=12, k=4)
    r.tag = "tail"; a = r.hang = V((0, -2.85, 4.25)); r.ball("p", a, .36, n=8, k=5); r.tube(red, [a, a + V((0, -1.0, .5)), a + V((0, -1.6, 1.5)), a + V((0, -1.5, 2.3))], [.3, .24, .18, .12], 7); r.cyl("g", a + V((0, -1.5, 2.1)), a + V((0, -1.9, 3.3)), .34, 0, 5); r.cyl("*#ffc23d", a + V((0, -1.45, 2.1)), a + V((0, -1.0, 2.95)), .24, 0, 5)
    r.necks = {}
    for name, x, y, z, yaw in (("", 0, 4.1, 6.5, 0), ("1", 1.75, 3.45, 5.75, -24), ("-1", -1.75, 3.45, 5.75, 24)):
        a = V((x * .42, 2.0 - abs(x) * .1, 5.25 - abs(x) * .12)); h = V((x, y, z)); r.necks[name] = (a, a.lerp(h, .8)); r.tag = f"neck{name}"; r.ball("p", a, .85, n=9, k=6); r.cyl("p", a, a.lerp(h, .85), .8, .6, 9); r.ring("g", a.lerp(h, .55), .78, .1, h - a, n=14, k=4)
        for i in range(4):
            t = radians(-75 + i * 50); d = V((sin(t), -.35, cos(t))); o = a.lerp(h, .5) + d * .55; r.cyl(red if i % 2 else "p", o, o + d * .95, .26, 0, 4)
        q, soft = len(r.shapes), len(getattr(r, "soft", [])); r.tag = f"head{name}"; o = V((0, 0, 0)); r.ball("p", o, (.78, .85, .68), n=10, k=7); snout(r, o, .74, 1.25, .46, -.14, head=f"head{name}", jaw=f"jaw{name}", teeth=3, big=.7, long=.3); r.ball("d", o + V((0, 1.72, .02)), (.17, .12, .13), n=7, k=4)
        for s in LR:
            glare(r, o + V((s * .4, .68, .2)), .27, s, brow=red); r.cyl("p", o + V((s * .42, -.1, .4)), o + V((s * .8, -.75, 1.3)), .28, 0, 4); r.cyl("g", o + V((s * .44, .02, .42)), o + V((s * .74, -.55, 1.05)), .13, 0, 4)
        from mathutils import Matrix
        turned = Matrix.Translation(h) @ Matrix.Rotation(radians(yaw), 4, "Z")  # every head looks its own way
        for s in r.shapes[q:]:
            for v in s.verts: v.co = turned @ v.co
        for s in getattr(r, "soft", [])[soft:]: s.turn(turned)  # caught by remake.py
        r.jaws[f"jaw{name}"] = turned @ r.jaws[f"jaw{name}"]
        k = len(r.blinks) - 2; r.blinks[k:] = [(n, turned @ at, turned.to_3x3() @ side, turned.to_3x3() @ d, *rest) for n, at, side, d, *rest in r.blinks[k:]]
    r.tag = "body"


@lean
def eclipsatops(r):
    bone = "s"; r.tag = "body"
    r.tube("p", [(0, -2.7, 4.0), (0, -2.0, 4.4), (0, -.6, 4.6), (0, .8, 4.5), (0, 1.9, 4.3), (0, 2.6, 4.2)], [.9, 1.55, 1.75, 1.7, 1.4, 1.0], 14)
    for i in range(7):
        y = 1.0 - i * .62; r.cyl("g" if i % 2 else bone, (0, y, 6.0 - abs(i - 2) * .1), (0, y - .45, 7.15 - abs(i - 2) * .15), .34, 0, 5)
        for x in LR:
            if i < 5: r.gem(bone, (x * 1.3, y - .2, 5.75 - abs(i - 2) * .08), .24, .8, (x, 0, 1), 4)
    for x in LR:
        r.tube("g", [(x * 1.2, -2.1, 3.9), (x * 1.68, -1.0, 4.2), (x * 1.74, .2, 3.8), (x * 1.5, 1.3, 4.1)], [0, .1, .1, 0], 4)
        for f in legs(r, four(x, ((1.6, 3.9), (2.0, 2.2), (1.7, .55)), ((-1.8, 3.9), (-1.3, 2.3), (-1.95, .55)), (1.2, 1.4, 1.35), (1.15, 1.5, 1.35)), (.82, .64, .48), "p", "p", bone):
            r.cyl("p", f - V((0, 0, .55)), f + V((0, 0, .1)), .7, .58, 9)
            for q in (-.4, 0, .4):
                r.cyl(bone, f + V((q, .4, -.3)), f + V((q * 1.1, .95, -.5)), .2, 0, 5)
    r.tails = [V((0, -2.5, 4.0)), V((0, -3.7, 3.6)), V((0, -4.9, 3.5)), V((0, -6.0, 3.8))]
    for i in range(3):
        r.tag = f"tail{i}"; a, b = r.tails[i], r.tails[i + 1]; q = (.85, .6, .38)[i]; r.ball("p", a, q, n=9, k=6); r.cyl("p", a, b, q, (.58, .36, .12)[i], 9); m = a.lerp(b, .5); r.cyl(bone, m + V((0, 0, q * .6)), m + V((0, -.45, q * .7 + .75)), .22, 0, 4); r.ring("g", a.lerp(b, .55), q * .9, .06, b - a, n=12, k=4)
    for x in LR:
        r.cyl("g", r.tails[3] + V((0, .25, 0)), r.tails[3] + V((x * .9, -.35, .25)), .16, 0, 4)
    r.tag = "neck"; a, b = r.neck = V((0, 2.3, 4.4)), V((0, 3.1, 4.5)); r.ball("p", a, 1.1, n=10, k=6); r.cyl("p", a, b, 1.05, .9, 10)
    r.tag = "head"; h = V((0, 3.9, 4.6)); k = h + V((0, -.45, 1.05)); d = V((0, -.45, .0)); ax = V((0, 1, .35)).normalized()  # the frill is an eclipse: a black sun with a burning edge
    _, u, v = r.basis(ax); r.cyl("#08070b", k - ax * .12, k + ax * .12, 1.95, n=22); r.ring("*#ffc23d", k, 1.98, .15, ax, n=28, k=4); r.ring("*#ff5a1f", k, 2.2, .1, ax, n=28, k=4); r.ring(bone, k + ax * .14, 1.35, .09, ax, n=20, k=4)
    for i in range(12):
        p, q = turn(i, 12); w = u * p + v * q; r.cyl("g" if i % 2 else "*#ffc23d", k + w * 2.1, k + w * (3.05 if i % 2 else 2.75), .24, 0, 4)
    r.ball("p", h, (1.05, 1.25, .95), n=12, k=8); r.box("p", h + V((0, 1.2, -.25)), (1.15, 1.3, .95), (-10, 0, 0), bev=.2, taper=.75); r.tube("d", [h + V((0, 1.5, -.1)), h + V((0, 2.1, -.25)), h + V((0, 2.35, -1.0))], [.52, .4, 0], 7); r.box("#08070b", h + V((0, 1.35, -.78)), (.8, 1.1, .14), (-8, 0, 0), bev=0)
    for x in LR:
        glare(r, h + V((x * .66, .78, .18)), .34, x, brow=bone); r.ball(bone, h + V((x * .5, .55, .65)), .34, n=8, k=5); r.tube(bone, [h + V((x * .5, .6, .7)), h + V((x * .85, 1.5, 1.3)), h + V((x * 1.0, 2.5, 1.5))], [.32, .26, .18], 7); r.tube("g", [h + V((x * 1.0, 2.45, 1.49)), h + V((x * 1.0, 3.5, 1.45))], [.185, 0], 7); r.cyl(bone, h + V((x * .85, .1, -.35)), h + V((x * 1.65, -.3, -.65)), .28, 0, 5)
    r.cyl(bone, h + V((0, 1.5, .1)), h + V((0, 2.0, 1.1)), .28, .15, 7); r.cyl("g", h + V((0, 1.98, 1.06)), h + V((0, 2.15, 1.65)), .155, 0, 7)
    r.jaws = {"jaw": h + V((0, .5, -.7))}; r.tag = "jaw"; r.box(bone, h + V((0, 1.2, -1.1)), (.85, 1.5, .28), (-14, 0, 0), bev=.07)


@lean
def nullipede(r):
    n = 8; r.tag = "body"; path = [V((0, 2.2 - i * 1.15, 1.75 + .12 * sin(i * 1.1))) for i in range(n)]; r.crawl = []
    for i, p in enumerate(path):
        q = (.98, 1.12, 1.15, 1.12, 1.05, .95, .84, .72)[i]; tail = i >= n - 2; r.tag = "tail0" if tail else "body"
        r.ball("p", p, (q * 1.12, .78, q * .82), n=10, k=6); r.slab("s", [p + V((-q * .95, .5, q * .52)), p + V((q * .95, .5, q * .52)), p + V((q * 1.05, -.5, q * .62)), p + V((-q * 1.05, -.5, q * .62))], .16)
        r.cyl("g" if i % 2 else "s", p + V((0, .1, q * .6)), p + V((0, -.65, q * .6 + 1.05)), .26, 0, 5)
        if i + 1 < n: r.ring("g", p.lerp(path[i + 1], .5), q * .72, .1, (0, 1, 0), n=16, k=4)
        for x in LR:
            r.tag = "tail0" if tail else "body"; r.cyl("s", p + V((x * q * .8, 0, q * .4)), p + V((x * q * 1.5, -.5, q * .95)), .2, 0, 4)
            if i < n - 1 and i > 0:
                r.tag = f"leg{x}{i}"; o = p + V((x * q * .95, 0, -.1)); k = o + V((x * .95, 0, .75)); f = V((k.x + x * .62, p.y, 0)); r.crawl.append((r.tag, o, tail, (i * .18 + (x > 0) * .5) % 1)); r.ball("s", o, .25, n=7, k=4); r.cyl("p", o, k, .2, .17, 6); r.ball("g", k, .2, n=7, k=4); r.cyl("s", k, f, .18, 0, 6)
    r.tails = [path[n - 2] + V((0, .55, 0))]; r.tag = "tail0"; e = path[-1]
    for x in LR:  # pincers at its tail
        r.tube("s", [e + V((x * .35, -.5, 0)), e + V((x * .95, -1.4, .25)), e + V((x * .45, -2.5, .4))], [.24, .2, 0], 6)
    r.tag = "neck"; a = path[0] + V((0, .2, .1)); m = a + V((0, .95, 1.1)); b = a + V((0, 1.15, 2.4)); r.neck = (a, b); r.ball("p", a, .95, n=10, k=6); r.tube("p", [a, m, b], [.95, .88, .7], 11)
    for k, q in ((.35, .96), (.75, .86)):
        p = a.lerp(b, k) + V((0, .28, 0)); r.ring("g", p, q, .09, b - a, n=16, k=4)
        for x in LR:
            r.tube("s", [p + V((x * .75, .1, 0)), p + V((x * 1.5, .7, .25)), p + V((x * 1.25, 1.5, -.35))], [.22, .18, 0], 6)
    r.tag = "head"; h = b + V((0, .45, .45)); r.ball("p", h, (1.2, 1.15, .72), n=13, k=8); r.slab("s", [h + V((-.85, .6, .6)), h + V((.85, .6, .6)), h + V((1.0, -.7, .68)), h + V((-1.0, -.7, .68))], .16); r.cyl("g", h + V((0, .1, .6)), h + V((0, -.5, 1.6)), .26, 0, 5); r.ball("#08070b", h + V((0, .85, -.3)), (.62, .5, .35), n=9, k=5)
    for x in LR:
        draw_eye("facets", r, h + V((x * .78, .72, .16)), .42, (x * .75, 1, .1), x); r.tube("s", [h + V((x * .4, .7, .5)), h + V((x * .95, 1.7, 1.5)), h + V((x * 1.7, 1.9, 2.5))], [.13, .1, .03], 5); r.gem("g", h + V((x * 1.7, 1.9, 2.5)), .16, .6, (x * .4, 0, 1), 4)
    r.bites = {}
    for x in LR:
        r.tag = f"bite{x}"; a = r.bites[x] = h + V((x * .65, .75, -.35)); r.ball("s", a, .32, n=8, k=5); r.tube("s", [a, a + V((x * .45, .85, -.15)), a + V((x * .1, 1.6, -.3))], [.3, .27, .14], 7); r.cyl("g", a + V((x * .12, 1.57, -.29)), a + V((-x * .4, 2.15, -.35)), .15, 0, 5)


# ---------------------------------------------------------------- Infinity
@lean
def aeonsphinx(r):
    gold, deep = "s", "#12245a"; r.tag = "body"
    r.tube("p", [(0, -2.7, 4.3), (0, -2.0, 4.5), (0, -.8, 4.35), (0, .5, 4.5), (0, 1.6, 4.8), (0, 2.2, 5.1)], [.55, 1.1, .95, 1.2, 1.4, .95], 13); r.ball(gold, (0, 1.2, 4.1), (.95, 1.3, .8), n=10, k=6)
    for i in range(4):
        r.ring(gold, (0, -2.0 + i * .62, 4.48 - .05 * i), (1.12, 1.04, 1.0, 1.08)[i], .09, (0, 1, 0), n=18, k=4)
    r.gem("g", (0, 2.45, 4.75), .3, 1.0, (0, .2, 1), 4)
    for i, c in enumerate(RAINBOW):  # a collar of every colour
        r.ring(c, (0, 1.95 + i * .035, 5.35 - i * .12), .86 + i * .12, .085, (0, .75, .7), n=20, k=4)
    for x in LR:
        r.slab(gold, [(x * 1.05, .6, 6.0), (x * 1.6, .7, 5.1), (x * 1.55, 1.7, 5.0), (x * 1.05, 1.8, 6.0)], .22)
    for n, x, f in beast(r, ((1.1, 1.5, 4.3), (1.35, .85, 2.95), (1.2, 1.6, 1.45), (1.2, 1.7, .45)), ((.9, -1.95, 4.3), (1.5, -1.2, 3.0), (1.1, -2.8, 1.8), (1.1, -2.4, .45)), (.74, .48, .37, .35), joint=gold):
        paw(r, f, .55, "g", gold); r.tag = f"{n}{x}_shin"; r.ring("g", f + V((0, 0, .35)), .4, .08, (0, 0, 1), n=12, k=4)
    r.tag = "tail"; a = r.hang = V((0, -2.65, 4.45)); r.ball("p", a, .34, n=8, k=5); r.tube("p", [a, a + V((0, -1.1, .2)), a + V((0, -1.9, 1.1)), a + V((0, -1.8, 2.2))], [.28, .22, .17, .13], 7)
    for i, c in enumerate(RAINBOW):
        t = i * pi / 3; r.cyl(c, a + V((0, -1.8, 2.1)), a + V((cos(t) * .45, -1.85 + sin(t) * .45, 3.3)), .17, 0, 4)
    r.wings = {}
    for x in LR:  # golden wings, held high
        s = V((x * 1.0, .5, 5.5)); r.tag = f"wing{x}"; r.wings[x] = (s, s); r.ball(gold, s, .45, n=8, k=5); el = s + V((x * .9, -.5, 1.9)); w = el + V((x * .5, -1.5, 1.3)); r.cyl(gold, s, el, .34, .26, 8); r.cyl(gold, el, w, .26, .1, 8)
        for i in range(9):
            a2 = s.lerp(el, .35 + i * .16) if i < 4 else el.lerp(w, (i - 4) / 4.5); d = V((x * (.16 + i * .035), -1.0, -.32 + i * .1)).normalized(); side = d.cross(V((x, 0, .25))).normalized() * .23; l = 1.7 + i * .13
            r.slab(gold if i % 2 else "p", [a2 - side, a2 + side, a2 + side * .85 + d * l * .8, a2 + d * l, a2 - side * .85 + d * l * .8], .12); r.slab(RAINBOW[min(5, i * 2 // 3)], [a2 - side * .6 + d * l * .62, a2 + side * .6 + d * l * .62, a2 + d * l * 1.08], .17)
    r.tag = "neck"; a, b = r.neck = V((0, 1.9, 5.5)), V((0, 2.5, 6.7)); r.ball("p", a, .8, n=9, k=6); r.cyl("p", a, b, .76, .6, 10)
    r.tag = "head"; h = V((0, 2.85, 7.3)); r.box("p", h, (1.35, 1.35, 1.55), bev=.24, taper=1.06); r.box(deep, h + V((0, .45, .1)), (1.12, .6, .55), bev=.06); r.box(gold, h + V((0, .72, -.12)), (.24, .3, .55), (-8, 0, 0), bev=.05); r.box(gold, h + V((0, .6, -.52)), (.85, .3, .34), bev=.06)
    for k in range(4):
        r.cyl("w", h + V((-.27 + k * .18, .75, -.4)), h + V((-.27 + k * .18, .77, -.72)), .085, 0, 4)
    r.box("g", h + V((0, .64, -1.0)), (.26, .28, .8), (8, 0, 0), bev=0); r.cyl(gold, h + V((0, .7, -1.35)), h + V((0, .85, -1.9)), .18, 0, 4)  # the beard of a pharaoh
    for x in LR:
        draw_eye("shard", r, h + V((x * .34, .74, .16)), .3, (x * .12, 1, 0), x)
        for i in range(5):  # striped headdress
            r.slab(gold if i % 2 == 0 else deep, [h + V((x * .62, .45 - i * .06, .85 - i * .42)), h + V((x * (1.0 + i * .12), -.05, .75 - i * .42)), h + V((x * (1.12 + i * .12), -.08, .35 - i * .42)), h + V((x * .68, .42 - i * .06, .43 - i * .42))], .22)
    r.slab(gold, [h + V((-.72, .55, .72)), h + V((.72, .55, .72)), h + V((.95, -.3, 1.15)), h + V((-.95, -.3, 1.15))], .24); r.box(deep, h + V((0, -.5, .1)), (1.7, .5, 1.9), bev=.14)
    r.tube(gold, [h + V((0, .6, .75)), h + V((0, .95, 1.1)), h + V((0, .75, 1.6)), h + V((0, 1.05, 1.95))], [.16, .17, .2, .05], 6)  # a cobra on its forehead
    for x in LR: r.cyl(gold, h + V((x * .5, -.1, 1.0)), h + V((x * .95, -.35, 2.3)), .24, 0, 4)


@lean
def foreversaur(r):
    gold, deep = "s", "#0a2d29"; r.tag = "body"
    r.tube("p", [(0, -2.4, 3.9), (0, -1.6, 4.3), (0, -.2, 4.45), (0, 1.1, 4.5), (0, 2.0, 4.7)], [.95, 1.6, 1.8, 1.65, 1.05], 14); r.ball(gold, (0, .1, 3.75), (1.35, 2.1, 1.15), n=12, k=6)
    for x in LR:
        for i in range(5):
            r.gem(gold if i % 2 else "g", (x * (1.6 - abs(i - 2) * .06), 1.15 - i * .62, 5.2 - abs(i - 2) * .07), .24, .85, (x, 0, .75), 4)
        r.tube("g", [(x * 1.35, -1.9, 4.1), (x * 1.78, -.9, 4.35), (x * 1.82, .3, 4.1), (x * 1.6, 1.4, 4.35)], [0, .1, .1, 0], 4)
        for f in legs(r, four(x, ((1.45, 3.9), (1.8, 2.2), (1.5, .55)), ((-1.65, 3.8), (-1.2, 2.2), (-1.8, .55)), (1.25, 1.5, 1.4), (1.2, 1.5, 1.4)), (.85, .66, .48), "p", "p", gold):
            r.cyl("p", f - V((0, 0, .55)), f + V((0, 0, .1)), .74, .6, 10)
            for q in (-.42, 0, .42):
                r.cyl(gold, f + V((q, .45, -.3)), f + V((q * 1.1, 1.0, -.5)), .2, 0, 5)
    # A clock as a sail: time lives on its back
    c = r.middle = V((0, -.65, 7.5)); r.tag = "body"; r.ring(gold, c, 1.75, .2, (1, 0, 0), n=30, k=5); r.box(gold, (0, -.6, 6.0), (.7, 1.9, .55), bev=.1)
    for i in range(12):
        a, b = turn(i, 12); r.gem(RAINBOW[i // 2], c + V((0, a * 1.75, b * 1.75)), .2, .85, (0, a, b), 4)
    r.cyl(deep, c - V((.12, 0, 0)), c + V((.12, 0, 0)), 1.6, n=22)
    for name, l, w, t in (("long", 1.4, .13, 70), ("short", .95, .17, -25)):
        r.tag = name; d = V((0, sin(radians(t)), cos(radians(t)))); u = V((0, d.z, -d.y))
        for x in LR:
            k = c + V((x * (.24 if name == "long" else .33), 0, 0)); r.slab("g", [k - u * w - d * .25, k + u * w - d * .25, k + u * w * .8 + d * l * .7, k + d * l, k - u * w * .8 + d * l * .7], .08)
    for x in LR: r.cyl(gold, c, c + V((x * .42, 0, 0)), .2, n=8)
    r.tails = [V((0, -2.2, 3.9)), V((0, -3.5, 3.5)), V((0, -4.8, 3.5)), V((0, -6.2, 4.0))]
    for i in range(3):
        r.tag = f"tail{i}"; a, b = r.tails[i], r.tails[i + 1]; q = (.9, .62, .4)[i]; r.ball("p", a, q, n=9, k=6); r.cyl("p", a, b, q, (.6, .38, .1)[i], 9); r.ring(gold, a.lerp(b, .5), q * .88, .08, b - a, n=14, k=4)
        for k in range(2):
            m = a.lerp(b, .25 + k * .5) + V((0, 0, q * .55)); r.cyl(RAINBOW[(i * 2 + k) % 6], m, m + V((0, -.45, .9 - i * .12)), .24, 0, 4)
    r.spine = [V((0, 1.8, 4.9)), V((0, 2.7, 6.3)), V((0, 3.3, 7.9)), V((0, 3.75, 9.4))]
    for i in range(3):
        r.tag = f"neck{i}"; a, b = r.spine[i], r.spine[i + 1]; q = (1.0, .78, .62)[i]; r.ball("p", a, q, n=10, k=6); r.cyl("p", a, b, q, (.78, .62, .52)[i], 10); r.ring(gold, a.lerp(b, .5), q * .93, .09, b - a, n=16, k=4); r.cyl(gold, a.lerp(b, .2) + V((0, q * .6, 0)), a.lerp(b, .8) + V((0, q * .55, 0)), q * .4, q * .32, 6)
        for k in range(2):
            m = a.lerp(b, .2 + k * .5) + V((0, -q * .7, .1)); r.cyl(RAINBOW[(i * 2 + k) % 6], m, m + V((0, -1.05, .55)), .28, 0, 4)
    r.tag = "head"; h = r.spine[3] + V((0, .45, .2)); r.ball("p", h, (.85, 1.0, .72), n=12, k=8); snout(r, h, .85, 1.2, .55, -.14, teeth=4, big=.8, long=.38); r.box(gold, h + V((0, .95, .24)), (.42, 1.2, .16), (-6, 0, 0), bev=0)
    for x in LR:
        draw_eye("clock", r, h + V((x * .58, .6, .22)), .27, (x * .7, 1, .1), x); r.box(gold, h + V((x * .56, .62, .58)), (.72, .4, .14), (-10, x * -20, x * -24), bev=0); r.tube(gold, [h + V((x * .45, -.3, .4)), h + V((x * .85, -1.0, .9)), h + V((x * .8, -1.6, 1.7))], [.27, .2, 0], 7); r.cyl(gold, h + V((x * .7, -.1, -.2)), h + V((x * 1.4, -.8, -.25)), .24, 0, 4)


@lean
def infinishogun(r):
    gold, black = "s", "#1b1420"; r.tag = "body"
    r.box(black, (0, 0, 7.2), (2.9, 1.7, 2.2), bev=.2, taper=1.1); r.box("p", (0, .2, 7.3), (2.6, 1.6, 1.7), bev=.16); r.box(gold, (0, .05, 6.0), (2.4, 1.65, .32), bev=.06); r.box(black, (0, 0, 5.4), (2.0, 1.4, 1.0), bev=.12)
    for i in range(3):
        r.box(gold if i == 1 else black, (0, .98, 6.65 + i * .42), (2.3, .12, .12), bev=0)
    pts = [V((.72 * cos(t), 1.1, 7.45 + .75 * sin(t) * cos(t))) for t in (2 * pi * i / 18 for i in range(19))]
    for i, c in enumerate(RAINBOW): r.tube(c, pts[i * 3:i * 3 + 4], .1, 5)
    for i in range(6):  # skirt of armour plates
        a = radians(i * 60 + 30); d = V((sin(a), cos(a) * .85, 0)); u = V((cos(a), -sin(a) * .85, 0)); c = V((0, 0, 5.75)) + d * .95
        for k in range(2):
            e = c + d * (.12 + k * .22) + V((0, 0, -.45 - k * .62)); r.slab("p" if k else black, [e - u * (.5 + k * .08) + V((0, 0, .36)), e + u * (.5 + k * .08) + V((0, 0, .36)), e + d * .18 + u * (.58 + k * .08) - V((0, 0, .34)), e + d * .18 - u * (.58 + k * .08) - V((0, 0, .34))], .16)
        r.slab(gold, [e + d * .2 - u * .66 - V((0, 0, .28)), e + d * .2 + u * .66 - V((0, 0, .28)), e + d * .23 + u * .68 - V((0, 0, .44)), e + d * .23 - u * .68 - V((0, 0, .44))], .2)
    for f, x in zip(legs(r, [(f"leg{x}", (x * .75, 0, 4.9), (x * .92, .35, 2.95), (x * .95, -.1, .8), 0 if x > 0 else .5) for x in LR], (.58, .46, .42), black, black, gold), LR):
        r.box(black, f + V((0, .25, -.5)), (1.0, 1.75, .6), bev=.12); r.box(gold, f + V((0, 1.0, -.55)), (.9, .45, .4), bev=.08); r.tag = f"leg{x}_low"; r.box("p", f + V((0, .16, 1.05)), (.95, .95, 1.5), bev=.14, taper=.92); r.box(gold, f + V((0, .66, 1.05)), (.22, .1, 1.3), bev=0); r.cyl(gold, f + V((0, .55, 2.0)), f + V((0, 1.05, 2.75)), .34, 0, 4)
    r.arms = {}
    for x in LR:
        s, e, h = V((x * 1.95, 0, 8.0)), V((x * 2.45, -.1, 6.2)), V((x * 2.3, 1.1, 5.1)); r.arms[x] = (s, e); r.tag = f"arm{x}"; r.ball(black, s, .55, n=9, k=6); r.cyl(black, s, e, .4, .34, 9)
        for k in range(3):  # big shoulder plates
            o = s + V((x * (.25 + k * .22), 0, .45 - k * .5)); r.slab("p" if k % 2 == 0 else gold, [o + V((-x * .55, -.85, .35)), o + V((-x * .55, .85, .35)), o + V((x * .45, .95, -.3)), o + V((x * .45, -.95, -.3))], .2)
        r.tag = f"hand{x}"; r.ball(gold, e, .42, n=8, k=5); r.cyl("p", e, h, .42, .48, 9); r.ring(gold, e.lerp(h, .8), .5, .09, h - e, n=14, k=4); r.box(black, h + V((0, .25, -.1)), (.75, .75, .75), bev=.14)
    r.tag = "hand1"; h = V((2.3, 1.4, 5.0)); d = V((.42, .7, 1)).normalized(); side = V((0, d.z, -d.y)); r.cyl(black, h - d * 1.1, h + d * .55, .17, n=7); r.cyl(gold, h + d * .5, h + d * .66, .55, n=8)
    for i, c in enumerate(RAINBOW):  # a sword of every colour
        a, b = h + d * (.66 + i * .72), h + d * (.66 + (i + 1) * .72); w = .27 - i * .012; bend = side * -.05 * i * i * .35; bend2 = side * -.05 * (i + 1) ** 2 * .35; r.slab(c, [a - side * w + bend, a + side * w + bend, b + side * w + bend2, b - side * w + bend2], .14)
    a = h + d * (.66 + 6 * .72) + side * -.63; r.slab("g", [a - side * .22, a + side * .22, a + d * .75 - side * .25], .14)
    r.tag = "body"; o = V((-1.5, -1.05, 9.3)); d = V((.62, 0, -1)).normalized(); r.cyl(black, o, o + d * 1.1, .15, n=7); r.cyl(gold, o + d * 1.1, o + d * 1.24, .4, n=8); r.box("p", o + d * 3.2, (.34, .22, 3.9), (0, 31.8 * -1, 0), bev=0); r.box(black, (0, -.9, 7.6), (1.6, .25, 1.2), bev=0)  # a second one on its back
    r.tag = "head"; r.neck = V((0, 0, 8.3)); h = V((0, .15, 9.2)); r.cyl(black, r.neck, h, .42, .4, 9); r.box(black, h, (1.25, 1.2, 1.15), bev=.16); r.box("p", h + V((0, .5, -.32)), (1.1, .45, .55), bev=.1)  # a mask with teeth
    for k in range(5):
        r.cyl("w", h + V((-.36 + k * .18, .78, -.2)), h + V((-.36 + k * .18, .82, -.55)), .09, 0, 4)
    r.ball("p", h + V((0, -.05, .42)), (1.0, 1.0, .75), n=14, k=8, half=1); r.ring(gold, h + V((0, -.05, .45)), 1.02, .12, (0, .12, 1), n=22, k=4); r.cyl(gold, h + V((0, -.05, 1.05)), h + V((0, -.2, 1.75)), .16, 0, 6)
    for x in LR:
        glare(r, h + V((x * .32, .66, .12)), .29, x, brow=gold)
        for k in range(3):  # neck guard
            r.slab("p" if k % 2 == 0 else gold, [h + V((x * .55, -.85 - k * .12, .4 - k * .32)), h + V((x * (1.0 + k * .14), .15, .4 - k * .32)), h + V((x * (1.15 + k * .16), .1, .05 - k * .32)), h + V((x * .62, -1.0 - k * .14, .05 - k * .32))], .14)
        r.tube(gold, [h + V((x * .2, .95, .7)), h + V((x * .85, 1.0, 1.15)), h + V((x * 1.2, .9, 1.9)), h + V((x * 1.05, .75, 2.75))], [.2, .22, .16, 0], 6)  # golden horns
    r.gem("g", h + V((0, 1.05, .75)), .24, .7, (0, 0, 1), 4)


@lean
def starviathan(r):
    gold, belly = "s", "#8f7be8"; n = 7; r.path = path = [V((0, 2.2 - i * 1.35, 3.2 + .28 * sin(i * 1.25))) for i in range(n + 1)]; q = (1.12, 1.2, 1.08, .9, .7, .5, .32)
    for i in range(n):
        r.tag = "body" if i < 2 else f"tail{i - 2}"; a, b = path[i], path[i + 1]; t = q[i + 1] if i + 1 < n else .08; r.ball("p", a, q[i], n=11, k=7); r.cyl("p", a, b, q[i], t, 11); m = a.lerp(b, .5); w = (q[i] + t) / 2
        r.slab(belly, [a + V((-q[i] * .62, 0, -q[i] * .8)), a + V((q[i] * .62, 0, -q[i] * .8)), b + V((t * .62, .06, -t * .8)), b + V((-t * .62, .06, -t * .8))], .16); r.ring(gold, m, w * 1.0, .08, b - a, n=16, k=4)
        for k in range(2):  # a fin of every colour along its back
            o = a.lerp(b, .12 + k * .48) + V((0, 0, w * .85)); l = (1.5, 1.75, 1.6, 1.35, 1.1, .85, .6)[i]; r.slab(RAINBOW[(i * 2 + k) % 6], [o + V((0, .38, -.12)), o + V((0, -.45, -.12)), o + V((0, -.95, l)), o + V((0, -.25, l * .55))], .12)
        for x in LR:
            for k in range(2):
                r.gem("g", a.lerp(b, .25 + k * .45) + V((x * w * .98, 0, w * .12)), .1, .34, (x, 0, .2), 4)
    e = path[n]
    for j, z in enumerate((1, -1)):
        for i in range(3):
            c = RAINBOW[j * 3 + i]; t = radians(18 + i * 24); t2 = radians(18 + (i + 1) * 24); r.slab(c, [e + V((0, .35, 0)), e + V((0, -cos(t) * 1.9, z * sin(t) * 1.9)), e + V((0, -cos((t + t2) / 2) * 2.5, z * sin((t + t2) / 2) * 2.5)), e + V((0, -cos(t2) * 1.9, z * sin(t2) * 1.9))], .13)
    r.fins = {}
    for x in LR:
        for name, y, z, l in (("front", 1.5, 2.75, 1.0), ("back", -1.3, 2.9, .72)):
            r.tag = f"{name}{x}"; a = r.fins[r.tag] = V((x * .95, y, z)); r.ball(gold, a, .42 * l, n=8, k=5); r.tube(gold, [a, a + V((x * 1.2 * l, .1, -.1)), a + V((x * 2.5 * l, -.9 * l, -.15))], [.3 * l, .22 * l, .05], 6)
            for i in range(4):
                p = a + V((x * (.45 + i * .55) * l, .05 - i * .16 * l, -.05)); g = p + V((x * .55 * l, -.15 * l, 0)); r.slab(RAINBOW[i + (name == "back") * 2], [p, g, g + V((x * .25 * l, -1.75 * l + i * .22 * l, -.2)), p + V((x * .12 * l, -1.75 * l + i * .16 * l, -.2))], .1)
    r.tag = "neck"; a, b = r.neck = path[0] + V((0, .2, .15)), path[0] + V((0, 1.5, 1.35)); r.ball("p", a, 1.08, n=10, k=6); r.cyl("p", a, b, 1.05, .78, 11); r.ring(gold, a.lerp(b, .6), .92, .1, b - a, n=18, k=4)
    r.tag = "head"; h = b + V((0, .55, .25)); r.ball("p", h, (1.05, 1.15, .82), n=13, k=8); snout(r, h + V((0, .1, 0)), 1.05, 1.75, .6, -.14, teeth=4, big=1.0, long=.5, gape=-22); r.box(gold, h + V((0, 1.2, .24)), (.5, 1.8, .16), (-6, 0, 0), bev=0); r.cyl("g", h + V((0, 1.9, .2)), h + V((0, 2.2, 1.15)), .22, 0, 5)
    for x in LR:
        draw_eye("flame", r, h + V((x * .66, .82, .28)), .34, (x * .65, 1, .08), x); r.box(gold, h + V((x * .62, .85, .68)), (.85, .45, .16), (-12, x * -20, x * -24), bev=0); r.ball("d", h + V((x * .24, 2.28, .08)), (.09, .1, .07), n=6, k=4)
        r.tube(gold, [h + V((x * .55, -.2, .5)), h + V((x * 1.1, -1.0, 1.1)), h + V((x * 1.15, -2.0, 1.4)), h + V((x * .85, -2.9, 2.2))], [.32, .28, .19, 0], 7)
        for i, t in enumerate((-30, 5, 40)):  # frills
            d = V((x * .85, -.75, sin(radians(t)))).normalized(); r.slab(RAINBOW[i * 2], [h + V((x * .8, .1, -.35 + i * .25)), h + V((x * .75, -.3, -.1 + i * .25)), h + d * 2.0], .11)
