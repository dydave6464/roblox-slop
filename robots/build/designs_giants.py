"""Robots of the 3 new rarities: Galaxy, Black Hole and Infinity. Same rules as designs.py.

Size in the game: the longest side, in studs (ROSTER). On the ground a giant is at most 24 studs wide."""
from math import cos, pi, radians, sin

from designs import LR, V, limb, turn
from eyes import draw_eye, slit

RAINBOW = ("*#ff4d7a", "*#ff9b3d", "*#ffe14d", "*#3df0a0", "*#3dd9ff", "*#c07bff")


def _robot(id, name, rarity, studs, concept, primary, secondary, glow):
    return {"id": id, "name": name, "rarity": rarity, "longest_studs": studs, "concept": concept,
            "colors": {"primary": primary, "secondary": secondary, "glow": glow}}


ROSTER = [
    _robot("spiralynx", "Spiralynx", "galaxy", 36, "A sabre-toothed lynx that hunts with a galaxy on its back.", "#1d2a6b", "#7f9fdc", "#2ee6c8"),
    _robot("galaxolotl", "Galaxolotl", "galaxy", 37, "A deep-space axolotl that bites through stars.", "#35238f", "#f03d94", "#2ee6c8"),
    _robot("orbitoise", "Orbitoise", "galaxy", 39, "A spiked war tortoise so heavy that planets circle round it.", "#123f4c", "#5f86a8", "#2ee6c8"),
    _robot("umbrachnid", "Umbrachnid", "black-hole", 42, "A spider with a black hole for a body.", "#3a3440", "#6b6272", "#ff8a1f"),
    _robot("gravitaur", "Gravitaur", "black-hole", 44, "A bull so strong that rocks fall towards it.", "#2d2833", "#7a6f84", "#ff8a1f"),
    _robot("voidwyrm", "Voidwyrm", "black-hole", 45, "A serpent that swallows light and wears the last of it.", "#26212e", "#5b4a78", "#ff8a1f"),
    _robot("infinicorn", "Infinicorn", "infinity", 48, "An armoured war unicorn with a mane of endless fire.", "#231a52", "#f0c75e", "#f4f0ff"),
    _robot("eternadragon", "Eternadragon", "infinity", 50, "A pearl dragon with every colour in its wings.", "#eeeaf8", "#f5bb3a", "#ffffff"),
    _robot("omegatron", "Omegatron", "infinity", 50, "The first robot ever built, and the last one standing.", "#2b2452", "#f0c75e", "#f4f0ff"),
]


def galaxy(r, c, R, ax=(0, 0, 1), arms=3, q=.16, m="g", m2="s"):
    """A flat spiral of arms round a bright centre."""
    c = V(c); ax, u, v = r.basis(ax)
    r.ball(m, c, R * .26, n=12, k=7)
    for a in range(arms):
        pts = []
        for i in range(13):
            t, d = 2 * pi * a / arms + i * .27, R * (.2 + .8 * i / 12)
            pts.append(c + (u * cos(t) + v * sin(t)) * d)
        r.tube(m, pts[:7], [q * (.9 + .25 * sin(i / 6 * pi)) for i in range(7)], 6)
        r.tube(m2, pts[6:], [q * (.9 - .7 * i / 6) for i in range(7)], 6)
        r.ball(m, pts[-1], q * .75, n=8, k=5)


def hole(r, c, R, ax, big=1.75):
    """A black ball inside a burning flat ring."""
    c = V(c); ax = V(ax).normalized()
    r.ball("#08070b", c, R, n=18, k=11)
    r.ring("g", c, R * 1.12, R * .1, (0, 1, .12), n=24, k=5)


def disc(r, c, R, ax, q):
    c = V(c)
    r.ring("*#ffc23d", c, R * .78, q, ax, n=30, k=5); r.ring("g", c, R * .9, q * .85, ax, n=30, k=5); r.ring("*#ff5a1f", c, R, q * .7, ax, n=30, k=5)
    _, u, v = r.basis(ax)
    for i in range(6):  # bright lumps show that it turns
        a, b = turn(i, 6); r.gem("*#fff0c0" if i % 2 else "*#ffc23d", c + (u * a + v * b) * R * .98, q * 1.5, q * 4.5, u * -b + v * a, 4)


def legs(r, spec, q, upper="p", lower="p", joint="s"):
    """spec: name, hip, knee, foot, phase of the step."""
    r.legs = getattr(r, "legs", []) + spec
    for name, hip, knee, foot, _ in spec:
        limb(r, name, hip, knee, foot, q, upper, lower, joint, 10)
        yield V(foot)
    r.tag = "body"


def glare(r, at, w, x, m="g", brow="p"):
    """An angry robot eye (eyes.py). w: half its width."""
    slit(r, V(at) + V((0, w * .1, 0)), w * .82, (x * .35, 1, .05), x, brow, glow=m)


def fang(r, at, long, q=.1, lean=0, m="w"):
    at = V(at); r.cyl(m, at, at + V((0, lean, -long)), q, 0, 5)


def beast(r, front, back, q, upper="p", lower="p", joint="s"):
    """Four legs with an extra joint above the foot, like a cat or a horse.
    front, back: shoulder, elbow, wrist and toe on the right side. q: thickness at each of them."""
    r.long = []
    for x in LR:
        for n, rows, ph in (("front", front, .5), ("back", back, .75)):  # back foot, then the front foot on that side
            hip, knee, hock, toe = (V((x * a, b, c)) for a, b, c in rows); name = f"{n}{x}"
            r.long.append((name, hip, knee, hock, toe, (ph + (0 if x > 0 else .5)) % 1))
            r.tag = name; r.ball(upper, hip, q[0] * 1.15, n=10, k=6); r.cyl(upper, hip, knee, q[0], q[1], 10)
            r.tag = name + "_low"; r.ball(joint, knee, q[1] * 1.06, n=8, k=5); r.cyl(lower, knee, hock, q[1] * .95, q[2], 10)
            r.tag = name + "_shin"; r.ball(joint, hock, q[2] * 1.1, n=8, k=5); r.cyl(lower, hock, toe, q[2] * .95, q[3], 9)
            r.tag = name + "_foot"
            yield n, x, toe
    r.tag = "body"


def four(x, front, back, fx, bx, reach=(.5, .75)):
    """Legs of one side: front and back as (hip, knee, foot) in y and z."""
    out = []
    for n, rows, w, ph in (("front", front, fx, reach[0]), ("back", back, bx, reach[1])):
        hip, knee, foot = ((x * k, *yz) for k, yz in zip(w, rows))
        out.append((f"{n}{x}", hip, knee, foot, (ph + (0 if x > 0 else .5)) % 1))
    return out


def lean(design):
    """Thin rings and tubes need fewer sides: keeps a giant under 5,000 triangles."""
    def make(r):
        ring, tube, cyl = r.ring, r.tube, r.cyl
        r.ring = lambda m, c, R, q, ax=(0, 0, 1), n=20, k=6, arc=360, u=None: ring(m, c, R, q, ax, max(10, round(n * (.6 if R < 1 else .75))), 4, arc, u)
        r.tube = lambda m, pts, q, n=8: tube(m, pts, q, n if n < 6 else round(n * .85) if n > 9 else 5)
        r.cyl = lambda m, a, b, q, q2=None, n=14: cyl(m, a, b, q, q2, n if n < 8 else round(n * .85))
        design(r)
    return make


# ---------------------------------------------------------------- Galaxy
@lean
def spiralynx(r):
    r.tag = "body"
    r.tube("p", [(0, -2.7, 4.2), (0, -2.0, 4.45), (0, -.9, 4.3), (0, .4, 4.4), (0, 1.5, 4.75), (0, 2.3, 4.8)], [.5, 1.05, .92, 1.15, 1.4, .9], 12)
    for i in range(7):  # crystal blades along the spine
        y = 1.3 - i * .62; z = 5.95 - i * .09 - .1 * (i % 2); r.cyl("g" if i % 2 else "s", (0, y, z - .7), (0, y - .65, z + .55 - i * .05), .26, 0, 4)
    for x in LR:
        r.slab("s", [(x * 1.2, .7, 5.75), (x * 1.75, .6, 4.7), (x * 1.75, 1.8, 4.5), (x * 1.2, 2.1, 5.6)], .24)  # shoulder plate
        r.cyl("s", (x * 1.4, 1.1, 5.2), (x * 2.1, .3, 6.2), .26, 0, 4)
        for k in range(3):  # claw marks full of light
            r.tube("g", [(x * .9, -.2 - k * .42, 4.95), (x * 1.12, -.35 - k * .42, 4.4), (x * .95, -.6 - k * .42, 3.85)], [0, .1, 0], 4)
    for n, x, f in beast(r, ((1.05, 1.6, 4.2), (1.25, .9, 2.85), (1.15, 1.65, 1.35), (1.15, 1.75, .42)), ((.9, -1.9, 4.3), (1.45, -1.15, 2.95), (1.15, -2.75, 1.75), (1.1, -2.35, .42)), (.72, .46, .34, .32)):
        r.ball("s", f + V((0, .28, -.1)), (.56, .78, .32), n=10, k=6)
        for q in (-.34, 0, .34):
            r.cyl("g", f + V((q, .85, -.02)), f + V((q * 1.15, 1.45, -.38)), .15, 0, 5)
        r.tag = f"{n}{x}_low"; e = V(dict((a, b) for a, _, b, *_ in r.long)[f"{n}{x}"])
        if n == "front": r.cyl("s", e, e + V((x * .4, -.35, .45)), .2, 0, 4)
    r.tag = "tail"; r.ball("p", (0, -2.6, 4.3), .42, n=10, k=6); r.tube("p", [(0, -2.6, 4.3), (0, -3.5, 4.5), (0, -4.3, 5.2)], [.38, .3, .22], 8)
    for a in (-35, 0, 35):
        r.cyl("g", (0, -4.2, 5.1), (sin(radians(a)) * 1.1, -4.9, 5.2 + cos(radians(a)) * .9), .2, 0, 4)
    r.tag = "neck"; a, b = V((0, 2.1, 4.95)), V((0, 3.2, 5.55)); r.ball("p", a, 1.05, n=12, k=7); r.cyl("p", a, b, 1.0, .8, 11)
    for j, (k, l) in enumerate(((.1, 1.5), (.6, 1.25))):  # mane of blades
        for i in range(9):
            t = radians(-115 + i * 28.75 + 14 * j); d = V((sin(t), 0, cos(t))); o = a.lerp(b, k) + d * .75
            r.cyl(("s", "p", "#3d55b8")[(i + j) % 3], o, o + d * l + V((0, -1.05, -.1)), .34, 0, 4)
    r.tag = "head"; h = V((0, 3.85, 5.8)); r.ball("p", h, (1.05, 1.1, .85), n=14, k=9); r.box("p", h + V((0, .95, -.12)), (1.1, 1.25, .62), (-6, 0, 0), bev=.16, taper=.85); r.box("#08070b", h + V((0, .7, -.45)), (.85, 1.2, .25), bev=0); r.ball("g", h + V((0, 1.6, .1)), (.2, .12, .13), n=8, k=5)
    for x in LR:
        glare(r, h + V((x * .52, .86, .33)), .32, x)
        fang(r, h + V((x * .4, 1.35, -.35)), 1.75, .17, .12)
        for k in range(3):
            fang(r, h + V((x * (.14 if k == 0 else .46), 1.45 - k * .34, -.38)), .32, .08)
        r.cyl("s", h + V((x * .8, .1, -.2)), h + V((x * 1.55, -.6, -.7)), .34, 0, 4); r.cyl("p", h + V((x * .8, 0, .1)), h + V((x * 1.65, -.8, -.1)), .32, 0, 4)
        e = h + V((x * .6, -.1, .5)); t = e + V((x * .55, -1.1, 1.35)); r.cyl("p", e, t, .42, 0, 4); r.cyl("g", e + V((0, .22, .05)), e.lerp(t, .75) + V((0, .1, 0)), .2, 0, 4)
    r.jaw = j = h + V((0, .2, -.45)); r.tag = "jaw"; r.box("p", j + V((0, .7, -.5)), (.8, 1.35, .26), (-24, 0, 0), bev=.06); r.box("#c22a55", j + V((0, .7, -.34)), (.5, 1.0, .12), (-24, 0, 0), bev=0)
    for x in LR:
        for k in range(3):
            o = j + V((x * .32, 1.25 - k * .32, -.58 + k * .14)); r.cyl("w", o, o + V((0, .05, .48 - k * .1)), .1, 0, 4)
    r.tag = "galaxy"; r.middle = V((0, -1.3, 7.7)); r.axis = V((.45, .3, 1)).normalized(); galaxy(r, r.middle, 2.0, r.axis, 3, .2)


@lean
def galaxolotl(r):
    r.tag = "body"; z = 3.0
    r.tube("p", [(0, -2.2, z), (0, -1.2, z), (0, .2, z), (0, 1.4, z + .1), (0, 2.3, z + .15)], [.7, .95, 1.15, 1.25, .95], 13)
    r.ball("s", (0, .2, z - .5), (.8, 2.1, .7), n=11, k=7)
    for i in range(6):  # fin of blades
        y = 1.5 - i * .68; r.slab("s" if i % 2 else "g", [(0, y + .35, z + .95), (0, y - 1.0, z + 2.15 - abs(i - 1) * .13), (0, y - .4, z + .75)], .14)
    for x in LR:
        r.tag = "body"
        for k in range(4):
            r.ball("g", (x * (1.12 - k * .05), 1.2 - k * .75, z + .2), (.1, .2, .12), n=8, k=5)
        for n, y in (("front", 1.35), ("back", -1.35)):
            r.tag = f"{n}{x}"; a = V((x * .8, y, z - .35)); b = a + V((x * .95, -.5, -.7)); r.ball("p", a, .42, n=10, k=6); r.cyl("p", a, b, .38, .24, 8); r.ball("s", b, (.36, .34, .22), n=8, k=5); r.cyl("s", a.lerp(b, .6), a.lerp(b, .6) + V((x * .3, -.8, .2)), .16, 0, 4)
            for q in (-.3, 0, .3):
                r.cyl("g", b, b + V((x * .45 + q * .9, .65, -.5)), .13, 0, 5)
    r.tag = "head"; h = V((0, 3.35, z + .45)); r.ball("p", h, (1.6, 1.4, .78), n=16, k=9); r.ball("#14082e", h + V((0, .1, -.32)), (1.4, 1.22, .5), n=14, k=7)
    for x in LR:
        glare(r, h + V((x * .85, .95, .42)), .36, x); r.cyl("s", h + V((x * .5, .5, .55)), h + V((x * .85, -.5, 1.65)), .24, 0, 5)
    for i in range(11):  # needle teeth
        a = radians(-75 + i * 15); fang(r, h + V((1.42 * sin(a), 1.2 * cos(a) + .06, -.28)), .72 if i % 2 else .42, .12, .05)
    r.gills = {}
    for x in LR:
        for i, (a, l) in enumerate(((58, 1.9), (22, 2.15), (-12, 1.7))):  # gills like burning blades
            r.tag = f"gill{x}{i}"; d = V((x * cos(radians(a)), -.75, sin(radians(a)))).normalized(); o = h + V((x * 1.15 * cos(radians(a)), -.45, .5 * sin(radians(a)))); e = o + d * l; r.gills[x, i] = o
            r.ball("s", o, .28, n=8, k=5); r.tube("s", [o, o.lerp(e, .55) + V((0, 0, .15)), e], [.27, .2, .08], 6); r.cyl("g", o.lerp(e, .93), e + d * .75, .17, 0, 4); side = V((0, -.6, .8))
            for k in range(3):
                p = o.lerp(e, .3 + k * .22) + V((0, 0, .08)); r.cyl("g", p, p + (side + d * .9).normalized() * .62, .1, 0, 4); r.cyl("s", p, p + (side * -1 + d * .9).normalized() * .55, .1, 0, 4)
    r.jaw = j = h + V((0, -.3, -.4)); r.tag = "jaw"; r.ball("s", j + V((0, .42, -.5)), (1.3, 1.25, .34), (-20, 0, 0), n=14, k=7)
    for i in range(9):
        a = radians(-68 + i * 17); o = j + V((1.15 * sin(a), .42 + 1.08 * cos(a), -.36 - .4 * cos(a))); r.cyl("w", o, o + V((0, .08, .55 if i % 2 == 0 else .34)), .11, 0, 4)
    r.path = p = [V((0, -2.0, z)), V((0, -3.2, z)), V((0, -4.4, z + .05)), V((0, -5.5, z + .1))]
    for i in range(3):
        r.tag = f"tail{i}"; q, q2 = (.72, .52, .34)[i], (.52, .34, .06)[i]; r.ball("p", p[i], q, n=10, k=6); r.cyl("p", p[i], p[i + 1], q, q2, 10)
        a, b = p[i] + V((0, .1, 0)), p[i + 1]
        for k in (1, -1):  # torn fins
            w = (1.5, 1.75, 1.3)[i]; r.slab("s", [a, b, b + V((0, -.55, k * w)), a.lerp(b, .45) + V((0, 0, k * w * .62))], .12)
            r.tube("g", [a.lerp(b, .45) + V((0, 0, k * w * .62)), b + V((0, -.55, k * w))], [.06, .02], 4)


@lean
def orbitoise(r):
    dark = "#0a2a33"; r.tag = "body"; c = V((0, 0, 2.6))
    r.ball("p", c, (2.1, 2.9, 2.1), n=18, k=10, half=1); r.ball("s", c, (2.0, 2.75, .85), n=16, k=7, half=-1)
    r.tube(dark, [c + V((2.15 * cos(a), 2.95 * sin(a), 0)) for a in (2 * pi * i / 20 for i in range(21))], .26, 5)
    for i in range(14):  # spikes round the edge, small at the sides where players run
        a = 2 * pi * (i + .5) / 14; d = V((cos(a), sin(a), 0)); l = .35 + .75 * abs(d.y); o = c + V((2.15 * d.x, 2.95 * d.y, .02)); r.cyl("s", o, o + d * l + V((0, 0, .3)), .26, 0, 5)
    for k, (n, up) in enumerate(((1, 0), (6, 45), (8, 74))):  # plates with light between them, and a horn on each
        for i in range(n):
            a = 2 * pi * (i + .5 * (k == 1)) / n; d = V((sin(radians(up)) * cos(a), sin(radians(up)) * sin(a), cos(radians(up)))); p = V((d.x * 2.1, d.y * 2.9, d.z * 2.1)); nn = V((d.x / 2.1, d.y / 2.9, d.z / 2.1)).normalized()
            _, u, v = r.basis(nn); q = (.9, .82, .66)[k]
            for m, s, o, th in (("g", 1.0, .03, .12), (dark, .86, .1, .18)):
                r.slab(m, [c + p + nn * o + (u * cos(t) + v * sin(t)) * q * s for t in (2 * pi * j / 6 for j in range(6))], th)
            if k < 2: r.cyl("s", c + p, c + p + nn * (.95 if k else .5) + V((0, -.35 * k, 0)), .42, 0, 5)
    for x in LR:
        for f in legs(r, four(x, ((1.75, 2.2), (2.35, 1.4), (2.0, .45)), ((-1.75, 2.2), (-1.4, 1.25), (-1.95, .45)), (1.35, 1.75, 1.75), (1.35, 1.95, 1.8)), (.78, .66, .5), "s", dark, "s"):
            r.cyl("s", f - V((0, 0, .45)), f + V((0, 0, .1)), .68, .58, 10)
            for q in (-.38, 0, .38):
                r.cyl("w", f + V((q, .62, -.22)), f + V((q * 1.2, 1.2, -.42)), .19, 0, 5)
    r.tag = "tail"; r.ball("s", (0, -2.6, 2.3), .45, n=10, k=6); r.cyl("s", (0, -2.6, 2.3), (0, -4.1, 2.0), .42, .26, 8); r.ball(dark, (0, -4.3, 2.0), .52, n=10, k=7)  # a mace
    for d in ((0, -1, 0), (1, -.1, 0), (-1, -.1, 0), (0, -.1, 1), (.6, -.6, .6), (-.6, -.6, .6)):
        d = V(d).normalized(); o = V((0, -4.3, 2.0)); r.cyl("g", o + d * .4, o + d * 1.0, .2, 0, 5)
    r.tag = "neck"; a, b = V((0, 2.5, 2.6)), V((0, 3.9, 3.3)); r.ball("s", a, .82, n=10, k=7); r.cyl("s", a, b, .78, .62, 10)
    for k in (.35, .8):
        o = a.lerp(b, k); r.cyl(dark, o + V((0, 0, .5)), o + V((0, -.6, 1.35)), .28, 0, 4)
    r.tag = "head"; h = V((0, 4.4, 3.6)); r.ball("s", h, (1.0, 1.1, .78), n=14, k=8); r.ball(dark, h + V((0, -.1, .28)), (.92, .98, .66), n=12, k=7)
    r.tube(dark, [h + V((0, .5, .12)), h + V((0, 1.25, .02)), h + V((0, 1.6, -.55)), h + V((0, 1.5, -1.0))], [.62, .5, .26, 0], 7); r.box("#08070b", h + V((0, .6, -.5)), (1.1, 1.1, .22), bev=0)  # hooked beak
    for x in LR:
        glare(r, h + V((x * .6, .78, .22)), .32, x); r.tube("s", [h + V((x * .6, -.2, .55)), h + V((x * 1.15, -.5, 1.0)), h + V((x * 1.3, .1, 1.75))], [.3, .24, 0], 6); r.cyl("s", h + V((x * .85, -.2, 0)), h + V((x * 1.6, -.8, .05)), .26, 0, 5)
    r.jaw = j = h + V((0, .05, -.45)); r.tag = "jaw"; r.box("s", j + V((0, .65, -.42)), (1.05, 1.3, .3), (-18, 0, 0), bev=.08)
    for x in LR:
        r.cyl("w", j + V((x * .38, 1.12, -.48)), j + V((x * .42, 1.25, .12)), .14, 0, 5); r.cyl("w", j + V((x * .42, .7, -.34)), j + V((x * .42, .75, .0)), .11, 0, 5)
    # A burning sun over the shell, and three planets round it
    r.middle = k = V((0, 0, 6.6)); r.tag = "sun"; r.star("*#ff9a2e", k, 1.15, 14, inner=.55); r.ball("*#ffe07a", k, .72, n=10, k=7)
    r.axis = V((.16, 0, 1)).normalized()
    for i, (R, q, m, a) in enumerate(((1.45, .24, "#ff5a3c", 20), (2.3, .4, "#4a7dff", 150), (3.1, .34, "#a14dff", 265))):
        _, u, v = r.basis(r.axis); r.tag = f"planet{i}"; p = k + (u * cos(radians(a)) + v * sin(radians(a))) * R
        r.ball(m, p, q, n=10, k=7); r.ring("g", k, R, .04, r.axis, n=32, k=4)
        if i == 1: r.ring("s", p, .54, .07, (.4, .2, 1), n=16, k=4)


# ---------------------------------------------------------------- Black Hole
@lean
def umbrachnid(r):
    r.tag = "body"; r.ball("p", (0, 1.15, 3.4), (1.05, 1.35, .85), n=16, k=10); r.ball("s", (0, 1.0, 3.95), (.7, 1.0, .5), n=12, k=7); r.cyl("p", (0, .1, 3.5), (0, -.9, 3.9), .45, .6, 10)
    for y in (.5, 1.05, 1.6):
        r.gem("g", (0, y, 4.42 - abs(y - 1.05) * .2), .16, .75, (0, -.25, 1), 4)
    r.tag = "hole"; c = r.middle = V((0, -2.6, 6.0)); hole(r, c, 1.65, (0, -.35, 1))
    for i in range(3):  # claws that hold the hole
        a = radians(90 + i * 120); d = V((cos(a), 0, sin(a))); o = V((0, -.75, 3.95))
        r.tube("s", [o + d * .4, o + d * 1.5 + V((0, .15, .1)), c + d * 2.0 + V((0, .6, 0)), c + d * 1.85 - V((0, .6, 0))], [.3, .26, .2, .02], 7)
    r.tag = "disc"; r.axis = V((.2, -.12, 1)).normalized(); disc(r, c, 2.6, r.axis, .13)
    r.tag = "head"; h = V((0, 2.55, 3.35)); r.ball("p", h, (.85, .75, .68), n=14, k=9)
    for x in LR:
        glare(r, h + V((x * .36, .62, .3)), .3, x, brow="s")  # two big eyes, and four small ones
        for dx, dz, q in ((.2, -.1, .13), (.58, .0, .12)):
            draw_eye("gem", r, h + V((x * dx, .72 - dx * .4, dz)), q, (x * dx, 1, 0), x)
        r.box("s", h + V((x * .4, .62, .74)), (.85, .5, .16), (-20, x * -26, x * -18), bev=0); r.cyl("s", h + V((x * .45, .2, .5)), h + V((x * .95, .75, 1.75)), .2, 0, 5); r.cyl("s", h + V((x * .7, .1, .1)), h + V((x * 1.5, .5, .75)), .18, 0, 5)
        r.tag = f"fang{x}"; a = h + V((x * .36, .5, -.35)); r.ball("s", a, .32, n=8, k=5); r.tube("s", [a, a + V((x * .3, .6, -.55)), a + V((x * .05, .85, -1.35))], [.31, .27, .12], 6); r.cyl("g", a + V((x * .07, .83, -1.28)), a + V((-x * .12, .75, -2.0)), .13, 0, 5); r.tag = "head"
    spec = []
    for x in LR:
        for i, (hy, ky, fy, kx, fx) in enumerate(((1.95, 3.0, 4.7, 1.75, 2.0), (1.4, 1.9, 2.3, 2.1, 2.65), (.85, -.1, -1.0, 2.15, 2.7), (.35, -1.7, -4.3, 1.9, 2.3))):
            spec.append((f"leg{x}{i}", (x * .85, hy, 3.4), (x * kx, ky, (5.3, 5.05, 4.9, 4.5)[i]), (x * fx, fy, .35), ((i + (x > 0)) % 2) / 2))
    for f, (name, hip, knee, foot, _) in zip(legs(r, spec, (.3, .26, .16), "p", "p", "g"), spec):
        r.cyl("s", f, f - V((0, 0, .35)), .2, 0, 6)
        k = V(knee); r.tag = name + "_low"; s = LR[0] * (1 if V(f).x * LR[0] > 0 else -1)
        for t in (.25, .5):
            r.cyl("s", k.lerp(f, t), k.lerp(f, t) + V((s * .62, 0, .3)), .14, 0, 4)
        if name[-1] in "01":
            r.tag = name; r.cyl("s", k + V((0, 0, .1)), k + V((0, 0, .75)), .17, 0, 5)


@lean
def gravitaur(r):
    r.tag = "body"
    r.tube("p", [(0, -2.9, 4.1), (0, -2.1, 4.2), (0, -.8, 4.2), (0, .6, 4.7), (0, 1.7, 5.0), (0, 2.4, 4.8)], [.75, 1.25, 1.3, 1.75, 1.85, 1.2], 16)
    r.ball("s", (0, .9, 6.0), (1.35, 1.6, .95), n=14, k=8)
    for i, (y, z) in enumerate(((2.0, 6.55), (1.2, 6.95), (.3, 6.85), (-.6, 6.1), (-1.4, 5.6))):  # spine of broken rock
        r.cyl("d" if i % 2 else "s", (0, y, z - .5), (0, y - .55, z + .55), .42, 0, 5); r.ball("g", (0, y + .12, z - .22), .2)
    f = V((0, 1, -.15)).normalized(); o = V((0, 2.6, 4.45)); r.cyl("s", o - f * .9, o, 1.15, 1.05, 18); r.ball("#08070b", o + f * .02, (.82, .5, .82), n=16, k=9); r.ring("g", o + f * .08, .95, .13, f, n=24, k=5); r.ring("*#ffc23d", o + f * .22, .74, .06, f, n=22, k=4)
    for x in LR:
        r.tube("g", [(x * 1.3, -2.1, 4.5), (x * 1.34, -1.1, 4.1), (x * 1.6, 0, 4.6), (x * 1.86, 1.1, 4.5)], .09, 5)
        r.slab("s", [(x * 1.35, .4, 6.2), (x * 2.05, .7, 5.4), (x * 2.1, 1.9, 5.3), (x * 1.35, 2.0, 6.1)], .3)
    for n, x, f in beast(r, ((1.35, 1.5, 4.4), (1.7, .95, 3.0), (1.4, 1.55, 1.85), (1.4, 1.5, .7)), ((1.05, -2.0, 4.2), (1.75, -1.35, 2.95), (1.25, -2.7, 2.0), (1.1, -2.35, .7)), (.85, .58, .42, .42), "p", "s", "p"):
        for q in (-.26, .26):  # split hooves
            r.cyl("d", f + V((q, .1, -.7)), f + V((q * .7, 0, .1)), .38, .28, 6)
        r.ring("g", f + V((0, 0, .15)), .46, .09, (0, 0, 1), n=12, k=5)
    r.tag = "tail"; a = V((0, -3.0, 4.5)); r.ball("p", a, .3); r.tube("p", [a, a + V((0, -.9, -.3)), a + V((0, -1.2, -1.5))], [.24, .15, .1], 7); r.cyl("g", a + V((0, -1.2, -1.35)), a + V((0, -1.3, -2.4)), .32, 0, 7)
    r.tag = "neck"; a, b = V((0, 2.2, 5.4)), V((0, 3.3, 5.5)); r.ball("p", a, 1.2, n=14, k=9); r.cyl("p", a, b, 1.15, .9, 14)
    r.tag = "head"; h = V((0, 3.75, 5.35)); r.box("p", h, (1.65, 1.5, 1.5), (-12, 0, 0), bev=.22); m = h + V((0, 1.0, -.55)); r.box("s", m, (1.15, 1.2, 1.0), (-18, 0, 0), bev=.2); r.ring("*#ffc23d", m + V((0, .72, -.42)), .34, .08, (0, 1, .5), n=16, k=5)
    for x in LR:
        r.ball("g", m + V((x * .28, .6, .08)), (.13, .12, .09), n=8, k=5); glare(r, h + V((x * .55, .84, .22)), .34, x); r.cyl("w", m + V((x * .5, .35, -.4)), m + V((x * .85, .95, .45)), .16, 0, 5)
        r.slab("p", [h + V((x * .8, -.3, .1)), h + V((x * 1.55, -.55, .05)), h + V((x * 1.4, -.1, -.35)), h + V((x * .8, .1, -.3))], .18)
        q = h + V((x * .7, -.15, .6)); pts = [q, q + V((x * 1.0, -.1, .1)), q + V((x * 1.75, .5, .3)), q + V((x * 1.75, 1.6, .7)), q + V((x * 1.15, 2.6, 1.25))]
        r.tube("s", pts[:4], [.48, .46, .38, .26], 8); r.tube("g", pts[3:], [.26, .0], 8); r.ring("g", pts[1], .42, .07, pts[2] - pts[0], n=14, k=4)
    r.middle = V((0, -.4, 4.9)); r.rocks = []
    for i in range(6):
        a = 2 * pi * i / 6; p = r.middle + V((2.65 * cos(a), 2.65 * sin(a), 2.4 + .35 * sin(a * 2))); r.rocks.append(p); r.tag = "rocks"; r.gem("s" if i % 2 else "p", p, .28 + .08 * (i % 3), .9 + .15 * (i % 2), (cos(a * 3), sin(a * 2), .7), 5); r.ball("g", p + V((0, 0, .3)), .11)


@lean
def voidwyrm(r):
    n = 9; r.path = path = [V((1.15 * sin(i * .95), -6.6 + i * .95, .85 - .05 * (n - i) * .9)) for i in range(n + 1)]
    for i in range(n):
        r.tag = f"tail{i}" if i < n - 1 else "body"; q = .24 + .066 * i; a, b = path[i], path[i + 1]; d = (b - a).normalized(); mid = a.lerp(b, .5)
        r.ball("d", b, q * .86, n=10, k=7); r.cyl("p", a.lerp(b, -.02), mid, q * .75, q, 9); r.cyl("p", mid, a.lerp(b, .98), q, q * .85, 9); r.ring("g", a.lerp(b, .5), q * .98, .06 + .006 * i, d, n=14, k=4)
        for x in LR:
            s = d.cross(V((0, 0, 1))).normalized() * x; r.cyl("s", mid + s * q * .5 + V((0, 0, q * .7)), mid + s * q * 1.0 + V((0, 0, q * 1.15)) - d * .6, q * .34, 0, 5)
    r.tag = "tail0"; d = (path[0] - path[1]).normalized(); r.cyl("s", path[0] - d * .1, path[0] + d * 1.3, .22, 0, 6)
    r.tag = "body"; e = path[n]; g = V((0, 3.0, 2.2)); r.tube("p", [e, e + V((-e.x * .5, .55, .35)), g], [.82, .88, .84], 12); r.ball("d", e, .74, n=10, k=7)
    r.neck = g; r.tag = "neck"; t = V((0, 2.85, 4.6)); m = V((0, 3.25, 3.4)); r.ball("p", g, .86, n=12, k=8); r.tube("p", [g, m, t], [.84, .78, .62], 12); r.top = t
    for k in (.25, .6):
        p = g.lerp(m, k * 1.5) if k < .5 else m.lerp(t, k - .2); r.ring("g", p, .86 - k * .1, .08, t - g, n=16, k=5)
    for k in range(3):
        p = g.lerp(t, .2 + k * .3); r.cyl("s", p + V((0, -.45, 0)), p + V((0, -1.25, .5)), .28, 0, 5)
    r.tag = "disc"; r.middle = V((0, 2.95, 4.0)); r.axis = V((.12, .35, 1)).normalized(); disc(r, r.middle, 1.95, r.axis, .12)
    r.tag = "head"; h = V((0, 3.2, 5.2)); r.ball("p", h, (.95, 1.0, .75), n=16, k=10); r.box("p", h + V((0, 1.15, -.02)), (1.15, 1.7, .6), (-4, 0, 0), bev=.18, taper=.8); r.box("s", h + V((0, .95, .36)), (.5, 1.7, .2), (-6, 0, 0), bev=.05)
    for x in LR:
        glare(r, h + V((x * .56, .82, .34)), .34, x, "*#ff3b1f"); r.ball("g", h + V((x * .3, 1.98, .12)), .09)
        pts = [h + V((x * .55, -.4, .35)), h + V((x * 1.0, -1.1, .9)), h + V((x * 1.05, -1.9, 1.7)), h + V((x * .75, -2.3, 2.6))]; r.tube("s", pts, [.3, .26, .17, .0], 8); r.ring("g", pts[1], .28, .06, pts[2] - pts[0], n=12, k=4)
        r.cyl("s", h + V((x * .8, -.1, -.1)), h + V((x * 1.6, -.9, .1)), .24, 0, 6)
        for i in range(4):
            r.cyl("w", h + V((x * .46, .8 + i * .34, -.25)), h + V((x * .46, .9 + i * .34, (-.7, -.6, -.75, -1.35)[i])), .13, 0, 4)
    r.tag = "jaw"; r.box("s", h + V((0, .95, -.82)), (.9, 1.9, .26), (-7, 0, 0), bev=.07)
    for x in LR:
        for i in range(3):
            r.cyl("w", h + V((x * .33, .95 + i * .36, -.76)), h + V((x * .33, .95 + i * .36, -.42)), .09, 0, 4)
    r.tube("g", [h + V((0, .5, -.64)), h + V((0, 1.5, -.66)), h + V((0, 2.15, -.5))], [.16, .13, .02], 6)


# ---------------------------------------------------------------- Infinity
@lean
def infinicorn(r):
    gold, dark = "s", "#120c2e"; r.tag = "body"
    r.tube("p", [(0, -2.5, 4.9), (0, -1.8, 5.15), (0, -.6, 4.9), (0, .7, 5.0), (0, 1.6, 5.35), (0, 2.3, 5.45)], [.6, 1.15, .95, 1.12, 1.3, .85], 13)
    for x in LR:  # the sign of infinity on its side, and armour
        pts = [V((x * (1.14 - .06 * abs(cos(t))), -.5 + 1.0 * cos(t), 5.0 + .85 * sin(t) * cos(t))) for t in (2 * pi * i / 18 for i in range(19))]
        for i, c in enumerate(RAINBOW):
            r.tube(c, pts[i * 3:i * 3 + 4], .1, 5)
        r.slab(gold, [(x * .75, .9, 6.5), (x * 1.6, .8, 5.6), (x * 1.55, 2.0, 5.0), (x * .8, 2.4, 6.1)], .2); r.slab(gold, [(x * .6, -1.3, 6.35), (x * 1.4, -1.2, 5.5), (x * 1.25, -2.4, 5.3), (x * .6, -2.4, 5.95)], .2)
        for y, z, l in ((1.1, 6.0, 1.3), (1.7, 5.8, 1.0), (-1.7, 5.9, .9)):
            r.cyl(gold, (x * 1.1, y, z), (x * 1.95, y - .6, z + l * .75), .24, 0, 5)
    for n, x, f in beast(r, ((.92, 1.4, 4.9), (1.2, .9, 3.7), (.88, 1.5, 2.3), (.88, 1.45, .85)), ((.8, -1.8, 5.1), (1.5, -1.2, 3.75), (.88, -2.6, 2.6), (.88, -2.2, .85)), (.68, .42, .3, .27), "p", "p", gold):
        r.cyl(dark, f - V((0, -.08, .85)), f + V((0, 0, .05)), .54, .34, 8)
        for q in (-.26, .26):
            r.cyl(gold, f + V((q, .35, -.55)), f + V((q, .95, -.8)), .16, 0, 5)
        for c, q in zip((RAINBOW[0], RAINBOW[1], RAINBOW[2]), (-.28, 0, .28)):  # fire round the hooves
            r.cyl(c, f + V((q, -.2, -.05)), f + V((q * 1.7, -.95, .55)), .2, 0, 4)
    r.tag = "body"; r.slab(gold, [(0, 2.45, 6.1), (.75, 2.35, 5.7), (0, 2.65, 4.2), (-.75, 2.35, 5.7)], .22); r.gem("g", (0, 2.75, 5.35), .24, .8, (0, .2, 1), 4)
    r.tag = "neck"; a, b = V((0, 1.9, 5.8)), V((0, 3.2, 7.5)); m = V((0, 2.4, 7.0)); r.ball("p", a, .95, n=11, k=7); r.tube("p", [a, m, b], [.95, .76, .58], 11)
    for i in range(7):  # mane of fire
        o = (a.lerp(m, i / 3) if i < 3 else m.lerp(b, (i - 3) / 3)) + V((0, -.4, .25)); c = RAINBOW[5 - min(i, 5)]
        for x in (-1, 0, 1):
            l = 1.55 + .3 * (i % 2) - .25 * abs(x); r.tube(c if x else RAINBOW[(6 - min(i, 5)) % 6], [o + V((x * .25, 0, 0)), o + V((x * .5, -.6 * l, .25 * l)), o + V((x * .72, -1.15 * l, .85 * l))], [.26, .25, 0], 5)
    r.tag = "head"; h = V((0, 3.45, 7.8)); r.ball("p", h, (.72, .85, .74), n=12, k=8); r.tube("p", [h + V((0, .3, 0)), h + V((0, 1.15, -.3)), h + V((0, 1.95, -.65))], [.64, .48, .4], 10)
    r.slab(gold, [h + V((-.3, .35, .78)), h + V((.3, .35, .78)), h + V((.2, 1.9, -.2)), h + V((-.2, 1.9, -.2))], .16); r.box("#08070b", h + V((0, 1.2, -.72)), (.5, 1.2, .2), (-22, 0, 0), bev=0)
    for x in LR:
        glare(r, h + V((x * .5, .62, .2)), .28, x); r.ball("g", h + V((x * .24, 2.2, -.5)), (.09, .12, .07), n=6, k=4)
        r.cyl(gold, h + V((x * .38, -.2, .45)), h + V((x * .75, -1.0, 1.35)), .25, 0, 4); r.cyl(gold, h + V((x * .6, .1, -.35)), h + V((x * 1.15, -.6, -.5)), .22, 0, 4)
        for k in range(4):
            fang(r, h + V((x * .3, 1.95 - k * .25, -.85 + k * .09)), .62 if k == 1 else .34, .09)
    o, d = h + V((0, .4, .6)), V((0, .85, 1)).normalized(); r.cyl(gold, o - d * .2, o + d * 3.5, .32, 0, 8); _, u, v = r.basis(d)
    for i, c in enumerate(RAINBOW):  # a rainbow winds up the horn
        r.tube(c, [o + d * (2.9 * t) + (u * cos(t * 22) + v * sin(t * 22)) * (.34 * (1 - t * .9)) for t in ((i + k / 4) / 6 for k in range(5))], .085 - .007 * i, 4)
    for x in LR:  # two small blades beside it
        r.cyl("g", o + V((x * .25, -.1, -.05)), o + V((x * .6, .5, 1.1)), .14, 0, 4)
    r.jaw = j = h + V((0, .45, -.45)); r.tag = "jaw"; r.box("p", j + V((0, .75, -.72)), (.55, 1.5, .24), (-36, 0, 0), bev=.06)
    for x in LR:
        for k in range(2):
            q = j + V((x * .2, 1.25 - k * .35, -1.02 + k * .25)); r.cyl("w", q, q + V((0, .12, .42)), .09, 0, 4)
    r.path = [V((0, -2.4, 5.3)), V((0, -3.4, 5.3))]
    for k in range(2):
        r.tag = f"tail{k}"
        if not k: r.ball("p", r.path[0], .4, n=8, k=5)
        for i, c in enumerate(RAINBOW):
            x = (i - 2.5) * .2; a = r.path[0] + V((x * .6, 0, 0)); b = r.path[1] + V((x, 0, .25 - abs(x) * .4)); e = V((x * 2.6, -5.0 - .5 * (i % 2), 4.6 + .55 * (i % 3))); m = b.lerp(e, .5) + V((x * .3, -.1, -.35))
            r.tube(c, [a, a.lerp(b, .5) + V((0, 0, .3)), b] if not k else [b, m, e], [.14, .2, .24] if not k else [.24, .24, 0], 5)


@lean
def eternadragon(r):
    gold = "s"; r.tag = "body"; c = V((0, 0, 5.2))
    r.tube("p", [(0, -2.0, 5.0), (0, -1.2, 5.05), (0, .2, 5.2), (0, 1.3, 5.5), (0, 2.0, 5.9)], [.72, 1.05, 1.25, 1.1, .75], 12); r.ball(gold, (0, .35, 4.78), (.9, 1.85, .85), n=11, k=7)
    for i in range(4):
        y = 1.4 - i * .95; r.slab(RAINBOW[i], [(0, y + .35, 6.2 - i * .06), (0, y - .55, 7.0 - i * .12), (0, y - .45, 6.0 - i * .12)], .16)
    r.gem("g", (0, 1.95, 5.1), .3, 1.1, (0, .2, 1), 5)
    r.joints = {}
    for x in LR:
        for n, y, z, q in (("front", 1.2, 4.75, .36), ("back", -1.35, 4.6, .46)):
            r.tag = f"{n}{x}"; a = V((x * .85, y, z)); k = a + V((x * .3, .35 if n == "front" else .5, -.85)); f = k + V((0, -.75, -.6)); r.joints[r.tag] = a
            r.ball("p", a, q * 1.15, n=9, k=5); r.cyl("p", a, k, q, q * .72, 8); r.ball(gold, k, q * .76, n=8, k=5); r.cyl("p", k, f, q * .68, q * .5, 8); r.ball("p", f, (q * .85, q * 1.1, q * .5), n=8, k=5)
            for t in (-1, 0, 1):
                r.cyl(gold, f + V((t * q * .5, q * .7, 0)), f + V((t * q * .95, q * 2.5, -.4)), .14, 0, 5)
    p = r.neck = [V((0, 1.75, 5.85)), V((0, 2.75, 6.9)), V((0, 3.35, 8.0))]
    for i in range(2):
        r.tag = f"neck{i}"; q = .74 - i * .16; r.ball("p", p[i], q, n=8, k=5); r.cyl("p", p[i], p[i + 1], q, q - .14, 12); r.ring(gold, p[i].lerp(p[i + 1], .6), q - .04, .08, p[i + 1] - p[i], n=14, k=5)
        for k in (.25, .75):
            m = p[i].lerp(p[i + 1], k); r.slab(RAINBOW[4 + (k > .5)], [m + V((0, -.35, .25)), m + V((0, -1.1, .55)), m + V((0, -.45, -.3))], .13)
    r.tag = "head"; h = V((0, 3.6, 8.35)); r.ball("p", h, (.72, .82, .65), n=8, k=5); r.box("p", h + V((0, 1.0, -.12)), (.85, 1.45, .55), bev=.18, taper=.8); r.ball(gold, h + V((0, 1.68, .02)), (.36, .25, .22), n=8, k=5)
    for x in LR:
        glare(r, h + V((x * .48, .68, .26)), .3, x, "*#ff3d6e"); r.cyl(gold, h + V((x * .5, .1, .4)), h + V((x * .95, -.5, 1.5)), .2, 0, 5); r.ball("d", h + V((x * .16, 1.9, .06)), .06)
        r.tube(gold, [h + V((x * .4, -.3, .4)), h + V((x * .8, -1.0, .95)), h + V((x * 1.1, -1.9, 1.1)), h + V((x * .95, -2.7, 1.9))], [.3, .27, .19, 0], 7)
        for i, a in enumerate((-35, 0, 32)):  # frills of three colours
            d = V((x * .8, -.75, sin(radians(a)))).normalized(); r.slab(RAINBOW[i * 2], [h + V((x * .55, -.1, -.1 + .2 * i - .15)), h + V((x * .5, -.4, .05 + .2 * i)), h + d * 1.55], .1)
        for i in range(4):
            fang(r, h + V((x * .34, .7 + i * .3, -.35)), .75 if i == 3 else .4, .1, .04)
    r.tag = "jaw"; r.box(gold, h + V((0, .85, -.9)), (.65, 1.5, .22), (-18, 0, 0), bev=.06)
    for x in LR:
        for i in range(3):
            o = h + V((x * .25, .85 + i * .3, -.85 - i * .1)); r.cyl("w", o, o + V((0, .08, .42)), .08, 0, 4)
    r.tails = t = [V((0, -1.85, 5.0)), V((0, -3.0, 4.75)), V((0, -4.1, 4.7)), V((0, -5.2, 4.95)), V((0, -6.1, 5.4))]
    for i in range(4):
        r.tag = f"tail{i}"; q = .72 - i * .15; r.ball("p", t[i], q, n=9, k=5); r.cyl("p", t[i], t[i + 1], q, max(.1, q - .15), 12); r.ring(gold, t[i].lerp(t[i + 1], .6), q - .06, .06, t[i + 1] - t[i], n=12, k=4); m = t[i].lerp(t[i + 1], .4); r.slab(RAINBOW[(i + 4) % 6], [m + V((0, .35, q * .85)), m + V((0, -.4, q + .55)), m + V((0, -.35, q * .7))], .13)
    e = t[4]
    for i, c in enumerate(RAINBOW):  # a fan of light at the end of the tail
        a = radians(-62 + i * 25); b = radians(-62 + (i + 1) * 25); r.slab(c, [e + V((0, .15, 0)), e + V((sin(a) * 1.2, -cos(a) * 1.2, .25)), e + V((sin((a + b) / 2) * 1.6, -cos((a + b) / 2) * 1.6, .35)), e + V((sin(b) * 1.2, -cos(b) * 1.2, .25))], .12)
    r.wings = {}
    for x in LR:  # an arm with two halves, and fingers with coloured skin between them
        s, el, w = V((x * .85, .75, 6.1)), V((x * 2.6, .75, 8.0)), V((x * 4.7, .3, 8.9)); r.wings[x] = (s, el)
        r.tag = f"wing{x}"; r.ball(gold, s, .4, n=9, k=5); r.cyl(gold, s, el, .28, .2, 10); r.ball(gold, el, .29, n=8, k=5)
        back = [V((x * .75, -1.5, 5.9)), V((x * 1.7, -2.5, 6.3)), V((x * 2.8, -2.9, 6.9))]
        for i in range(2):
            a, b = s.lerp(el, i / 2), s.lerp(el, (i + 1) / 2); r.slab(RAINBOW[i], [a, b, back[i + 1]], .08); r.slab(RAINBOW[i], [a, back[i + 1], back[i]], .08)
        r.tube(gold, [el, back[2]], [.13, .04], 6); r.tube(gold, [s.lerp(el, .5), back[1]], [.11, .04], 6)
        r.tag = f"tip{x}"; r.cyl(gold, el, w, .2, .12, 10); r.cyl("w", w, w + V((x * .25, .4, .35)), .12, 0, 6); out = [back[2], V((x * 4.2, -2.8, 7.4)), V((x * 5.3, -2.3, 8.0)), V((x * 5.9, -1.2, 8.7)), V((x * 5.6, -.1, 9.2))]
        for i in range(4):
            a, b = el.lerp(w, i / 4), el.lerp(w, (i + 1) / 4); r.slab(RAINBOW[2 + i], [a, b, out[i + 1]], .08); r.slab(RAINBOW[2 + i], [a, out[i + 1], out[i]], .08); r.tube(gold, [b, out[i + 1]], [.1, .03], 4)


@lean
def omegatron(r):
    gold = "s"; r.tag = "body"
    r.box("p", (0, 0, 8.0), (3.4, 2.0, 2.7), bev=.2, taper=1.12); r.box(gold, (0, .06, 6.35), (2.2, 1.7, .5), bev=.1); r.cyl("d", (0, 0, 5.4), (0, 0, 6.3), .75, n=14); r.box("p", (0, 0, 5.1), (2.2, 1.5, .9), bev=.15)
    for x in LR:
        r.box(gold, (x * 1.15, .98, 9.05), (1.25, .3, .4), (0, x * 12, 0), bev=.08); r.box("d", (x * 1.2, .98, 6.95), (.7, .22, .28), bev=0)
        for k in range(3):
            r.box("g", (x * 1.2, 1.08, 6.87 + k * .08), (.55, .1, .04), bev=0)
    pts = [V((1.0 * cos(t), 1.2, 8.0 + 1.0 * sin(t) * cos(t))) for t in (2 * pi * i / 24 for i in range(25))]  # its heart: infinity
    r.cyl("d", (0, .9, 8.0), (0, 1.1, 8.0), 1.25, n=22); r.ring(gold, (0, 1.1, 8.0), 1.27, .12, (0, 1, 0), n=24, k=5)
    for i, c in enumerate(RAINBOW):
        r.tube(c, pts[i * 4:i * 4 + 5], .14, 6)
    for f, x in zip(legs(r, [(f"leg{x}", (x * .78, 0, 4.9), (x * .85, .3, 2.95), (x * .88, -.1, .85), 0 if x > 0 else .5) for x in LR], (.6, .5, .5), "d", "p", gold), LR):
        r.box("p", f + V((0, .25, -.5)), (1.15, 1.95, .7), bev=.14); r.box(gold, f + V((0, 1.05, -.6)), (1.0, .5, .5), bev=.1)
        r.tag = f"leg{x}_low"; r.box("p", f + V((0, .08, 1.0)), (1.15, 1.15, 1.6), bev=.15, taper=.9); r.box("g", f + V((0, .68, 1.0)), (.16, .1, 1.1), bev=0); r.box(gold, f + V((x * -.03, .5, 2.15)), (.8, .4, .6), bev=.1)
        r.tag = f"leg{x}"; r.box("p", (x * .82, .16, 4.0), (1.0, .95, 1.1), bev=.14)
    r.arms = {}
    for x in LR:
        s, e, h = V((x * 2.25, 0, 8.75)), V((x * 2.5, -.15, 6.7)), V((x * 2.45, .4, 4.9)); r.arms[x] = (s, e)
        r.tag = f"arm{x}"; r.ball("d", s, .6, n=12, k=8); r.ball(gold, s + V((x * .15, 0, .25)), (.95, 1.0, .8), n=16, k=8, half=1); r.ring("g", s + V((x * .15, 0, .25)), .93, .07, (0, 0, 1), n=20, k=4); r.cyl("d", s, e, .42, .36, 12); r.box("p", s.lerp(e, .55), (.8, .85, 1.0), bev=.12)
        for k, l in ((-.45, .9), (0, 1.25), (.45, .9)):  # spikes on its shoulders
            r.cyl(gold, s + V((x * .45, k, .7)), s + V((x * (.75 + l * .35), k * 1.5, .75 + l)), .24, 0, 5)
        r.tag = f"hand{x}"; r.cyl("*#ff3d6e", e + V((0, -.2, 0)), e + V((x * .25, -1.15, .5)), .22, 0, 4); r.ball(gold, e, .45, n=12, k=7); r.cyl("p", e, h, .42, .6, 12); r.ring("g", e.lerp(h, .55), .56, .07, h - e, n=16, k=4); r.ring(gold, e.lerp(h, .95), .6, .1, h - e, n=16, k=5); r.box("d", h + V((0, .08, -.4)), (.85, .9, .75), bev=.15)
        for k in range(3):
            r.box("p", h + V((x * .28, -.2 + k * .3, -.75)), (.35, .24, .45), bev=.05)
    r.tag = "head"; h = V((0, .1, 10.35)); r.cyl("d", h - V((0, .05, 1.0)), h - V((0, 0, .4)), .42, n=12); r.box("p", h, (1.45, 1.4, 1.25), bev=.22); r.box("d", h + V((0, .64, .12)), (1.2, .22, .42), bev=.05); r.box(gold, h + V((0, .68, -.4)), (.9, .25, .4), bev=.06)
    for i in range(4):  # teeth of steel
        r.cyl("w", h + V((-.3 + i * .2, .82, -.22)), h + V((-.3 + i * .2, .84, -.58)), .1, 0, 4)
    for x in LR:
        slit(r, h + V((x * .34, .68, .12)), .25, (x * .1, 1, 0), x, gold, glow="*#ff3d6e")
        r.cyl(gold, h + V((x * .7, 0, 0)), h + V((x * .95, 0, 0)), .36, n=12); r.slab(gold, [h + V((x * .15, .5, .5)), h + V((x * .7, .3, .5)), h + V((x * 1.15, -.1, 1.75))], .14)
    # The letter omega behind its head, with every colour on it
    r.tag = "omega"; r.middle = c = V((0, -1.35, 10.3)); q = []
    for i in range(25):
        a = radians(-52 + 284 * i / 24); q.append(c + V((2.0 * cos(a), 0, 2.0 * sin(a))))
    r.tube(gold, q, .24, 8)
    for s, p in ((1, q[0]), (-1, q[-1])):
        r.box(gold, p + V((s * .45, 0, -.02)), (1.1, .46, .44), bev=.08)
    for i, m in enumerate(RAINBOW):
        a = radians(-25 + 230 * i / 5); r.gem(m, c + V((2.0 * cos(a), 0, 2.0 * sin(a))), .3, 1.15, (cos(a), 0, sin(a)), 4)
    r.cyl("d", (0, -.9, 8.9), (0, -1.35, 8.95), .3, n=8); r.box("d", (0, -1.35, 8.75), (2.6, .3, .3), bev=0)


# ---------------------------------------------------------------- The other 15
from designs_giants_more import *  # noqa: E402,F401,F403
from designs_giants_more import MORE  # noqa: E402

ROSTER += MORE

from designs_living import eternadragon  # noqa: E402,F401 (the smooth one replaces the one above)
from remake import remake  # noqa: E402

for _robot_ in ROSTER:  # all the others are melted into living machines by remake.py
    if _robot_["id"] != "eternadragon":
        globals()[_robot_["id"]] = remake(globals()[_robot_["id"]])
