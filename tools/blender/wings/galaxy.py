"""Galaxy (legendary): the wings of a manta cut out of the night sky. One broad calm sheet with horns at the shoulders, glowing tips and long
tails; on each wing a spiral galaxy turns, stars in three sizes lie in a band, and one constellation is drawn with lines."""
import math

from mathutils import Vector

from cloth_parts import along, bow, by, even, sheet, silk_place, star
from kit import BACK, key, lerp, smooth, way

V = Vector
FRONT = [(0.35, 0.6), (1.7, 1.5), (3.6, 2.75), (5.9, 3.55), (8.1, 4.15), (9.9, 5.4), (10.95, 7.9)]  # leading edge x, z
REAR = [(0.35, -2.3), (1.7, -3.2), (3.6, -2.5), (5.7, -0.9), (8.2, 0.8), (10.6, 3.4), (11.05, 7.5)]
MIDDLE = V((4.5, 0, 0.75))  # of the spiral
SLANT, FLAT = 0.6, 0.6  # the spiral is seen from the side a little


def depth(x, z):
    """How far behind the back the sheet is: bulges, and its tips sweep back."""
    return key([-0.35, -1.05, -1.5, -1.8, -2.05, -2.35, -2.6], x / 11) + 0.1 * math.sin(1.25 * z + 0.7 * x)


def on(x, z, off=0.0):
    return V((x, depth(x, z) - off, z))


def edge(s, v):
    a, b = V((*key(FRONT, s), 0)), V((*key(REAR, s), 0))
    p = a + (b - a) * v
    ripple = 0.13 * v ** 3 * math.sin(34 * s) * (1 - s)  # the hem waves
    return p.x + 0.5 * ripple, p.y - ripple


def oval(x, z):
    """Distance and angle from the middle of the spiral, measured in its own slanted plane."""
    c, q = math.cos(SLANT), math.sin(SLANT)
    dx, dz = x - MIDDLE.x, z - MIDDLE.z
    a, b = dx * c + dz * q, (dz * c - dx * q) / FLAT
    return math.hypot(a, b), math.atan2(b, a)


def disc(r, a):
    x, z = r * math.cos(a), r * math.sin(a) * FLAT
    c, q = math.cos(SLANT), math.sin(SLANT)
    return MIDDLE.x + x * c - z * q, MIDDLE.z + x * q + z * c


def sky(s, v):
    """The painted night: deep blue, a violet band from the shoulder to the tip, light round the spiral and in the tip."""
    x, z = edge(s, v)
    r, a = oval(x, z)
    cloud = 0.5 + 0.5 * math.sin(1.9 * x + 1.1 * math.sin(1.7 * z)) * math.sin(1.6 * z - 0.8 * x + 0.6)
    band = math.exp(-((v - 0.6 + 0.12 * math.sin(7 * s)) / 0.2) ** 2) * (0.25 + 0.75 * cloud)
    heart = math.exp(-(r / 1.9) ** 2) * (0.8 + 0.2 * math.cos(2 * a - 3 * r))
    glow = smooth((s - 0.7) / 0.28)
    hem = smooth((v - 0.86) / 0.14) * 0.3
    parts = (((0.13, 0.05, 0.17), 1), ((0.44, 0.15, 0.55), band), ((0.6, 0.38, 0.7), heart), ((0.8, 0.85, 0.75), glow), ((0.6, 0.5, 0.7), hem))
    return tuple(min(1.0, sum(c[i] * k for c, k in parts)) for i in range(3))


def place(s, v):
    return on(*edge(s, v))


def build(w):
    root, elbow, wrist, end = place(0, 0.12), place(0.3, 0.05), place(0.55, 0.04), place(0.74, 0.04)
    w.arm(root, elbow, wrist, end)
    arm = w.follow("arm")
    rays = [(0.06, "r1", "arm1"), (0.29, "r2", "arm1"), (0.5, "r3", "arm2"), (0.7, "r4", "hand")]
    for i, (s, name, parent) in enumerate(rays):
        w.chain(name, [place(s, k) for k in (0.16, 0.46, 0.74, 1.0)], parent, "skin", stiffness=(0.55, 0.15), delay=(0.2 + 0.04 * i, 0.42 + 0.04 * i))
    w.chain("tip", [place(s, 0.3) for s in (0.74, 0.84, 0.93, 1.0)], "hand", "skin", stiffness=(0.55, 0.2), delay=(0.22, 0.45))

    def hang(s, v):
        """The arm in front, the rays behind it, the tip chain outside."""
        r = {}

        def put(what, k):
            for b, x in what.items():
                r[b] = r.get(b, 0) + x * k
        out = smooth((s - 0.72 - 0.07 * v) / 0.12)  # the hem follows the last ray for longer: it must not turn over when the wing is folded
        if out > 0:
            put(along(w.chains["tip"], max(0, (s - 0.74) / 0.26)), out)
        if out < 1:
            soft = smooth((v - 0.08) / 0.3)
            put(arm(place(min(s, 0.74), 0.06), 0), (1 - out) * (1 - soft))
            t = max(0.0, (v - 0.16) / 0.84)
            i = max(0, min(len(rays) - 2, sum(s > q[0] for q in rays) - 1))
            f = smooth((s - rays[i][0]) / (rays[i + 1][0] - rays[i][0]))
            put(along(w.chains[rays[i][1]], t), (1 - out) * soft * (1 - f))
            put(along(w.chains[rays[i + 1][1]], t), (1 - out) * soft * f)
        return r
    grid = [(s / 80, v / 24, *edge(s / 80, v / 24)) for s in range(81) for v in range(25)]

    def lying(p, _t=0):
        """Weights of anything that lies on the sheet, found by its place."""
        s, v, _, _ = min(grid, key=lambda g: (g[2] - p.x) ** 2 + (g[3] - p.z) ** 2)
        return hang(s, v)

    # ---- the sheet: a picture of the sky, dark on the side of the character's face
    ss = [0.03, 0.06, 0.1] + even(19, 0.14, 0.9) + [0.93, 0.96, 0.985, 1.0]
    sheet(w, "light", place, ss, [0.06, 0.15, 0.24, 0.33, 0.42, 0.5, 0.58, 0.66, 0.74, 0.82, 0.9, 0.96, 1.0], sky, by(hang), 0.05, back=0.45)

    # ---- the front: a thick dark shell with a line of light where the sky begins
    def shell_end(s):
        return key([0.3, 0.25, 0.27, 0.22, 0.26, 0.3, 0.5], s) + 0.03 * math.sin(20 * s)

    def shell(u, t):
        s = lerp(0.0, 0.985, t)
        x, z = edge(s, lerp(-0.03, shell_end(s), u))
        return on(x, z, 0.03)
    sheet(w, "body", shell, [0, 0.12, 0.35, 0.65, 1.0], even(24), lambda u, t: lerp(1.0, 0.65, u), by(lambda u, t: hang(lerp(0, 0.985, t), 0.1 * u)),
          lambda u, t: 0.08 + 0.3 * math.sin(math.pi * min(1, u + 0.18)) * (1 - 0.75 * t), crease=70)
    sheet(w, "light", lambda u, t: shell(lerp(-0.05, 0.1, u), t), even(2), even(24), lambda u, t: key([(0.3, 0.2, 0.36), (0.6, 0.45, 0.7), (0.9, 0.8, 1.0), 1.0], t), by(lambda u, t: hang(lerp(0, 0.985, t), 0.02)), 0.16)
    sheet(w, "light", lambda u, t: shell(lerp(0.93, 1.05, u), t), even(2), even(24), lambda u, t: key([(0.25, 0.16, 0.3), (0.5, 0.36, 0.6), (0.8, 0.7, 0.9), 1.0], t), by(lambda u, t: hang(lerp(0, 0.985, t), 0.12)), 0.17)

    # ---- the marks of a manta on the shell
    for i, (a, b, wide) in enumerate(((0.1, 0.3, 0.1), (0.16, 0.42, 0.13), (0.26, 0.6, 0.1), (0.46, 0.76, 0.07))):
        def mark(u, t, a=a, b=b, wide=wide, i=i):
            s = lerp(a, b, t)
            v = shell_end(s) * (0.62 - 0.36 * smooth(t * 1.2) + (i % 2) * 0.12) + (u - 0.5) * wide * (0.06 + max(0.0, math.sin(math.pi * t)) ** 0.8) * 0.45
            return on(*edge(s, v), 0.03)
        sheet(w, "light", mark, even(2), even(9), lambda u, t: lerp((0.75, 0.6, 0.85), (0.3, 0.2, 0.36), t), by(lambda u, t, a=a, b=b: hang(lerp(a, b, t), 0.08)), 0.44)

    # ---- the spiral
    for k in range(4):
        big = k % 2 == 0

        def spiral(u, t, k=k, big=big):
            a = math.pi / 2 * k + 0.4 + (4.6 if big else 3.4) * t
            r = 0.26 + (2.5 if big else 1.75) * t ** 1.15
            half = (0.62 if big else 0.34) * (0.3 + 0.7 * math.sin(math.pi * t) ** 0.7) * (1.04 - t ** 5)
            return on(*disc(r + (u - 0.5) * half, a))
        sheet(w, "light", spiral, even(2), even(16 if big else 11), lambda u, t, big=big: tuple(c * (1.0 if big else 0.7) for c in lerp((1.0, 1.0, 1.0), (0.7, 0.42, 0.85), t)), lying, 0.17)
    c = on(MIDDLE.x, MIDDLE.z)
    star(w, "light", c, 0.62, points=4, inner=0.42, thick=0.44, turn=0, long=1.35, weights=lying)

    # ---- stars in three sizes, away from the spiral and the constellation
    drawing = [edge(*q) for q in ((0.56, 0.42), (0.62, 0.78), (0.69, 0.5), (0.76, 0.76), (0.84, 0.55))]
    rng = w.rng
    stars = []
    while len(stars) < 26:
        t = rng.random()
        x, z = edge(0.06 + 0.86 * t, rng.uniform(0.36, 0.94))
        inside = min(grid, key=lambda g: (g[2] - x) ** 2 + (g[3] - z) ** 2)
        if inside[0] > 0.93 or oval(x, z)[0] < 2.4 or any((V((x, z, 0)) - o).length < 0.42 for o in stars + [V((*q, 0)) for q in drawing]):
            continue
        i = len(stars)
        stars.append(V((x, z, 0)))
        size = 0.27 if i % 7 == 0 else (0.15 if i % 3 == 0 else 0.085)
        star(w, "light", on(x, z), size, points=4 if size > 0.1 else 2, inner=0.3 if size > 0.1 else 0.8, thick=0.13, weights=lying, long=1.35 if size > 0.2 else 1.0, turn=0 if size > 0.1 else rng.random() * 90,
             shade=(1, 1, 1) if i % 2 else (0.9, 0.7, 1.0))

    # ---- one constellation near the wrist
    for (x, z), (x2, z2) in zip(drawing, drawing[1:]):
        a, b = V((x, z)), V((x2, z2))
        d = (b - a).normalized()
        n = V((-d.y, d.x))

        def stroke(u, t, a=a, b=b, d=d, n=n):
            p = a.lerp(b, t) + n * (u - 0.5) * 0.07
            return on(p.x, p.y, 0.1)
        sheet(w, "light", stroke, even(2), even(2), 0.8, lying, 0.1)
    for i, (x, z) in enumerate(drawing):
        star(w, "light", on(x, z, 0.1), 0.26 if i % 2 else 0.36, points=4, inner=0.32, thick=0.2, weights=lying, long=1.3)
        w.point(f"Star{i + 1}", on(x, z, 0.12))

    # ---- streams of light that leave the hem like the tails of comets
    for i, (at, long, wide) in enumerate(((0.1, 2.4, 0.8), (0.24, 3.3, 1.0), (0.38, 2.7, 0.85), (0.51, 3.3, 0.95), (0.64, 2.5, 0.75), (0.76, 2.6, 0.7))):
        x, z = edge(at, 0.86)
        x2, z2 = edge(at + 0.08, 0.97)
        d = V((x2 - x, z2 - z)).normalized()
        d = (d + V((0.25, -0.35))).normalized()
        n = V((-d.y, d.x))
        points = [on(x + d.x * long * q + n.x * long * h, z + d.y * long * q + n.y * long * h, -0.07 + 0.12 * q * (1 + i % 2)) for q, h in ((0, 0), (0.25, -0.03), (0.5, 0.0), (0.76, 0.12), (0.98, 0.34))]
        held = by(lambda u, t, at=at: hang(at + 0.03 * t, 1.0)) if at < 0.7 else w.chains["tip"][0]
        stream = silk_place(points, [wide * 0.9, wide, wide * 0.72, wide * 0.36, 0.03], cup=0.12, twist=[0, 5, 12, 22, 35])
        sheet(w, "glass", stream, even(2), even(6), lambda u, t: lerp((0.5, 0.32, 0.6), (1.0, 0.85, 1.0), t), held, 0.03)
        sheet(w, "light", lambda u, t, stream=stream: stream(lerp(-0.03, 0.12, u), t), even(2), even(6), lambda u, t: lerp((0.35, 0.2, 0.42), (0.95, 0.9, 1.0), smooth(t * 1.5)), held, 0.06)

    # ---- horns beside the head
    horn = [V(p) for p in ((0.75, -0.5, 0.3), (1.0, -0.62, 1.1), (1.15, -0.66, 1.95), (1.5, -0.62, 2.75), (2.15, -0.55, 3.2))]
    place_horn = silk_place(horn, [0.3, 0.55, 0.5, 0.3, 0.03], twist=[0, 10, 20, 30, 40], cup=0.2)
    sheet(w, "body", place_horn, even(3), even(8), lambda u, t: lerp(0.6, 1.0, t), "arm1", 0.12)
    sheet(w, "light", lambda u, t: place_horn(lerp(0.9, 1.04, u), t), even(2), even(8), lambda u, t: lerp((0.3, 0.2, 0.35), (1, 1, 1), t), "arm1", 0.1)

    # ---- tails
    tails = {"t1": ([(0.75, -0.55, -2.0), (1.35, -1.1, -3.5), (2.5, -1.8, -4.9), (4.1, -2.4, -5.8), (5.9, -2.9, -6.0), (7.5, -3.2, -5.3)], [1.0, 0.8, 0.55, 0.38, 0.24, 0.05]),
             "t2": ([(2.3, -1.2, -2.6), (3.3, -1.6, -3.4), (4.7, -2.0, -4.0), (6.2, -2.3, -4.0), (7.7, -2.6, -3.3), (8.9, -2.8, -2.1)], [0.8, 0.62, 0.42, 0.3, 0.2, 0.04])}
    for i, (name, (points, width)) in enumerate(tails.items()):
        points = [V(p) for p in points]
        names = w.chain(name, points, "arm1", "ribbon", stiffness=(0.45, 0.1), delay=(0.3, 0.65))
        at = silk_place(points, width, twist=[0, 30, -20, 30, 0], cup=0.15)
        sheet(w, "body", at, even(2), even(14), 1.0, by(lambda u, t, n=names: along(n, t)), 0.07)
        sheet(w, "light", lambda u, t, at=at: at(lerp(-0.05, 0.2, u), t), even(2), even(14), lambda u, t: lerp((0.25, 0.15, 0.3), (1, 1, 1), t), by(lambda u, t, n=names: along(n, t)), 0.09)
        star(w, "light", points[-1] + (points[-1] - points[-2]).normalized() * 0.2, 0.34, points=4, inner=0.35, thick=0.14, weights=names[-1], long=1.5, up=points[-1] - points[-2])
    w.point("Tip", place(1.0, 0.5))
    w.point("Aura", (0, -0.6, 0.6))
    w.point("Spiral", on(MIDDLE.x, MIDDLE.z, 0.2))
    w.poses["up"], w.poses["down"] = up, down = w.flap(1, (26, 9, 7), lag=6, bend=9), w.flap(-1, (34, 12, 9), lag=6, bend=9)
    for i in range(5):  # the tails hang below the wings
        w.aim(down, f"t1_{i + 1}", way((-78, -70, -58, -40, -22)[i], (30, 36, 38, 36, 30)[i]))
        w.aim(down, f"t2_{i + 1}", way((-66, -58, -46, -28, -10)[i], (26, 30, 32, 30, 26)[i]))
    settle, fold = w.poses["settle"], w.poses["fold"] = {}, {}
    for pose, arms, tips, more in ((settle, ((40, 24), (-12, 42), (-54, 44)), [(-70, 40), (-62, 40), (-30, 46)], 0), (fold, ((56, 24), (-22, 38), (-70, 38)), [(-80, 36), (-78, 38), (-50, 46)], -8)):
        for b, (a, k) in zip(("arm1", "arm2", "hand"), arms):
            w.aim(pose, b, way(a, k), V((-0.5, -1, 0)))
        bow(w, pose, "tip", tips, V((-0.5, -1, 0)))
        for name, ways in (("r1", [(-84, 20), (-86, 28), (-104, 42)]), ("r2", [(-86, 20), (-90, 30), (-118, 44)]), ("r3", [(-92, 22), (-102, 30), (-126, 42)]), ("r4", [(-108, 18), (-120, 26), (-134, 36)])):
            bow(w, pose, name, [(a + more, k) for a, k in ways], V((-0.5, -1, 0)))
    for name, ways in (("t1", [(-60, 58), (-44, 68), (-10, 74), (10, 70), (24, 58)]), ("t2", [(-50, 54), (-36, 62), (-8, 68), (14, 64), (30, 52)])):
        bow(w, settle, name, ways, V((0.1, -1, 0.6)))
        bow(w, fold, name, ways, V((0.1, -1, 0.6)))
