"""What an event adds to a core, with its movement. One model per event: a part called "t3_..."
belongs to tier 3 and is also there in tier 4. The core stands in the middle: radius 1.6, z 0 to 4.

Parts only move and turn, as in robots/build/motion.py. Parts in "jumps" don't glide between
frames, so lightning and neon can flicker from one place to another. Every movement must loop;
parts in "restart" look the same again after a part of a turn, or start anew out of sight."""
from math import cos, pi, radians, sin
from random import Random

from mathutils import Matrix, Vector as V

from motion import Moves, S, X, Y, Z, mv, tagged, up

C = V((0, 0, 2))
LR = (-1, 1)
# Parts that turn over a part of a circle and then look the same again
SAME = {"t2_ring", "t3_flake0", "t3_flake1", "t4_crown", "t1_crown", "t4_sun0", "t4_sun1", "t4_corona0", "t4_corona1", "t4_fire0", "t4_fire1"} | {f"t1_shell{i}" for i in range(6)} | {f"t1_splinter{i}" for i in range(6)} | {f"t2_coin{i}" for i in range(6)} | {"t2_carry"}
AWAY = V((0, 0, -60))  # a part that must not be seen for a moment waits down here


def at(a, q, z):
    return V((cos(radians(a)) * q, sin(radians(a)) * q, z))


def zigzag(r, m, a, b, th, seed, steps=7, wild=.32):
    """Lightning between two points."""
    rnd, a, b = Random(seed), V(a), V(b)
    pts = [a.lerp(b, i / steps) + (V((rnd.uniform(-1, 1), rnd.uniform(-1, 1), rnd.uniform(-1, 1))) * wild if 0 < i < steps else V()) for i in range(steps + 1)]
    for p, q in zip(pts, pts[1:]):
        r.cyl(m, p, q, th, th * .8, 5)
    k = pts[steps // 2]
    r.cyl(m, k, k + V((rnd.uniform(-1, 1), rnd.uniform(-1, 1), -.6)) * .6, th * .7, .01, 4)


def bend(c, q, a0, a1, z, wave=0, n=8):
    return [c + V((cos(radians(a0 + (a1 - a0) * i / n)) * q, sin(radians(a0 + (a1 - a0) * i / n)) * q, z + wave * sin(pi * i / n))) for i in range(n + 1)]


def orbit(m, name, n, turns, bob=.15):
    """n parts that go round the core together, each bobbing in its own time."""
    for i in range(n):
        m.add(f"{name}{i}", tagged(f"{name}{i}"), C, lambda t, i=i: mv([(Z, 360 * turns * t)], (0, 0, bob * S(t, 2, i / n))))


# ---------------------------------------------------------------- Thunderstorm
HOT, YELLOW, BLUE = "*#fff08a", "*#ffd92e", "*#4db8ff"


def jagged(r, m, R, z, th, seed, n=26):
    """A ring of lightning."""
    rnd = Random(seed); pts = [at(360 * i / n, R + rnd.uniform(-.17, .17), z + rnd.uniform(-.2, .2)) for i in range(n)]
    for p, q in zip(pts, pts[1:] + pts[:1]):
        r.cyl(m, p, q, th, n=5)


def flow(r, m, name, base, n, th, wild, seed, colours=(HOT, YELLOW), waves=2, taper=True):
    """Lightning that flows: a chain of n pieces that bend and glide and never jump.
    base(u, t): the line it follows, u from 0 to 1 along it, t the time. wild: how jagged."""
    rnd = Random(seed); zig = [(rnd.uniform(0, 2 * pi), rnd.uniform(.7, 1.15)) for _ in range(n + 1)]

    def point(k, t):
        u = k / n; p = base(u, t)
        if k in (0, n):
            return p
        along = (base(min(1, u + .04), t) - base(max(0, u - .04), t)).normalized(); _, a, b = r.basis(along, V((.31, .22, .9)))
        ang, q = zig[k]; side = 1 if k % 2 else -1  # left, right, left: jagged, but every corner swings slowly
        swing = .75 * sin(2 * pi * (t * waves - u * 1.5) + ang)
        return p + (a * cos(ang * .25 + swing) + b * sin(ang * .25 + swing)) * side * wild * q * (.8 + .3 * sin(2 * pi * (2 * t + u) + ang))

    for k in range(n):
        p, q = point(k, 0), point(k + 1, 0); d = q - p; mid, way = (p + q) / 2, d.normalized(); u = (k + .5) / n
        w = th * ((.35 + .9 * sin(pi * min(1, u * 1.15)) ** .6) if taper else 1); r.tag = f"{name}_{k}"
        r.cyl(colours[k % len(colours)], p - way * d.length * .09, q + way * d.length * .09, w, w, 5)  # a little too long, so no gap opens

        def move(t, k=k, mid=mid, way=way):
            p, q = point(k, t), point(k + 1, t)
            return Matrix.Translation((p + q) / 2 - mid) @ way.rotation_difference((q - p).normalized()).to_matrix().to_4x4()
        m.add(r.tag, tagged(r.tag), mid, move)


def storm(r):
    m = Moves("Float", 4)
    steel, copper = "#39446b", "#c98245"
    # 1: two bolts that wind round the core
    for k in range(2):
        flow(r, m, f"t1_wind{k}", lambda u, t, k=k: at(180 * k + 360 * t + 150 * u, 1.85 + .12 * sin(pi * u), 3.7 - 3.3 * u), 9, .075, .2, k, ((YELLOW, HOT), (BLUE, "*#a8dcff"))[k])
    # 2: a ring with four coils, and arcs that sway from coil to coil
    r.tag = "t2_ring"
    r.ring(steel, (0, 0, .1), 2.15, .17, n=32, k=8); r.ring(BLUE, (0, 0, .25), 2.15, .07, n=32, k=5)
    for i in range(4):
        b = at(90 * i + 45, 2.15, .15); r.cyl(steel, b, b + Z * .3, .34, .28, 10); r.cyl(steel, b + Z * .3, b + Z * 1.25, .13, n=8)
        for j in range(5):
            r.ring(copper, b + Z * (.42 + j * .17), .23 - j * .015, .065, n=10, k=4)
        r.ring(BLUE, b + Z * 1.3, .2, .05, n=12, k=4); r.ball(YELLOW, b + Z * 1.5, .22, n=10, k=7)
    m.add(r.tag, tagged(r.tag), C, lambda t: mv())
    for k in range(4):
        flow(r, m, f"t2_arc{k}", lambda u, t, k=k: at(45 + 90 * k + 90 * u, 2.15 + .35 * sin(pi * u), 1.65 + (.75 + .25 * sin(2 * pi * (t + k / 4))) * sin(pi * u)), 5, .055, .16, 20 + k, ((BLUE, HOT), (HOT, YELLOW))[k % 2], taper=False)
    # 3: two big bolts from the sky that wander round it, with a burst where they touch the ground
    def foot(a, n_):
        p = at(a, 2.8, -.1)
        for i in range(n_):
            r.cyl((YELLOW, HOT)[i % 2], p, p + at(a + i * 360 / n_, .6, .28 + .2 * (i % 2)), .07, 0, 4)
    for k in range(2):
        flow(r, m, f"t3_sky{k}", lambda u, t, k=k: at(180 * k + 30 + 360 * t + 22 * sin(2 * pi * (t + u)) * (1 - u), 2.35 + .45 * u, 7.1 - 7.2 * u), 10, .13, .36, 30 + k)
        r.tag = f"t3_foot{k}"; foot(180 * k + 30, 7)
        m.add(r.tag, tagged(r.tag), C, lambda t: mv([(Z, 360 * t)]))
    r.tag = "t3_halo"; jagged(r, BLUE, 2.45, 2.2, .055, 90)
    m.add(r.tag, tagged(r.tag), C, lambda t: mv([(Z, -360 * t), (X, 12 * S(t))]))
    # 4: ball lightning above it, with three great bolts that swing round like a carousel
    r.tag = "t4_orb"; top = V((0, 0, 6.4)); r.ball(YELLOW, top, .5, n=14, k=9)
    for k, ax in enumerate((V((.5, 0, 1)), V((-.5, .6, .7)), V((0, -.9, .5)))):
        r.ring((BLUE, HOT, BLUE)[k], top, .85 + .16 * k, .045, ax, n=28, k=4)
    for i in range(10):
        z = 1 - 2 * (i + .5) / 10; q, a = (1 - z * z) ** .5, i * 2.39996; d = V((cos(a) * q, sin(a) * q, z))
        r.cyl((BLUE, YELLOW)[i % 2], top + d * .45, top + d * (1.35 + .35 * (i % 3)), .1, 0, 4)
    m.add(r.tag, tagged(r.tag), top, lambda t: mv([(Z, 360 * t), (X, 14 * S(t))], (0, 0, .18 * S(t, 2))))
    for k in range(3):
        flow(r, m, f"t4_cage{k}", lambda u, t, k=k: at(120 * k + 360 * t - 40 * u, .45 + 3.4 * u ** 1.3, 6.4 + .18 * S(t, 2) * (1 - u) - 6.5 * u), 11, .15, .42, 50 + k)
        r.tag = f"t4_foot{k}"; a = 120 * k - 40; p = at(a, 3.85, -.1)
        for i in range(8):
            r.cyl((HOT, YELLOW)[i % 2], p, p + at(a + i * 45, .75, .25 + .35 * (i % 2)), .08, 0, 4)
        m.add(r.tag, tagged(r.tag), C, lambda t: mv([(Z, 360 * t)]))
    flow(r, m, "t4_down", lambda u, t: V((.35 * sin(2 * pi * t) * u, .35 * cos(2 * pi * t) * u, 5.95 + .18 * S(t, 2) * (1 - u) - 2.1 * u)), 5, .1, .22, 70)
    m.until = {n: 3 for n in m.parts if n.startswith(("t3_sky", "t3_foot", "t1_wind"))}  # the great bolts take their place
    m.restart |= m.jumps | {n for n in m.parts if n in SAME}
    return m


# ---------------------------------------------------------------- Deep Freeze
def flake(r, m, c, R, th, ax=Z, u=X):
    """A snowflake with six branched arms."""
    _, u, v = r.basis(ax, u); c = V(c)
    for i in range(6):
        d = u * cos(pi * i / 3) + v * sin(pi * i / 3); e = u * cos(pi * i / 3 + pi / 2) + v * sin(pi * i / 3 + pi / 2)
        r.cyl(m, c, c + d * R, th, th * .6, 6)
        for k, w in ((.42, .3), (.68, .22)):
            for s in LR:
                r.cyl(m, c + d * R * k, c + d * R * (k + w * .75) + e * s * R * w, th * .75, th * .35, 5)
        r.gem(m, c + d * R, th * 1.9, th * 5, d, 4)
    r.cyl(m, c - V(ax).normalized() * th, c + V(ax).normalized() * th, R * .2, n=6)


def shard(r, m, a, d, h, q):
    a, d = V(a), V(d).normalized()
    r.cyl(m, a, a + d * h * .68, q * .8, q, 6); r.cyl(m, a + d * h * .68, a + d * h, q, 0, 6)


def freeze(r):
    m = Moves("Float", 5)
    ice, pale, light = "#8fd8ff", "#d8f3ff", "*#7fe6ff"
    # 1: frost growing from below, and splinters of ice in the air
    r.tag = "t1_frost"
    rnd = Random(3)
    for i in range(18):
        a = i * 20 + rnd.uniform(-6, 6); h = rnd.uniform(.45, 1.15)
        shard(r, (ice, pale, light)[i % 3], at(a, 1.45, -.1), at(a, .55, 1), h, .13 + .06 * (i % 2))
    r.ring(pale, (0, 0, 0), 1.5, .16, n=26, k=6)
    m.add(r.tag, tagged(r.tag), C, lambda t: mv())
    for i in range(6):
        r.tag = f"t1_splinter{i}"; r.gem(light, at(60 * i, 2.0, 1.2 + .45 * (i % 4)), .11, .5, (.2, .1, 1), 4)
    orbit(m, "t1_splinter", 6, .5, .25)
    # 2: big crystals that push up and sink back, one after the other
    for i in range(7):
        r.tag = f"t2_crystal{i}"; a = 360 / 7 * i; b = at(a, 1.75, -.2); d = at(a, .42, 1)
        shard(r, ice, b, d, 2.3, .34); shard(r, pale, b + at(a + 70, .3, 0), d + at(a + 70, .25, 0), 1.5, .2); shard(r, light, b + at(a - 60, .26, .05), d + at(a - 60, .3, 0), 1.15, .13)
        m.add(r.tag, tagged(r.tag), b, lambda t, i=i, d=d.normalized(): mv([], d * (-.55 + .55 * S(t, 2, i / 7))))
    # 3: a snowflake above and one below, turning against each other
    for k, (z, R, way) in enumerate(((5.0, 1.5, 1), (-.25, 2.75, -1))):
        r.tag = f"t3_flake{k}"; flake(r, light, (0, 0, z), R, .085 + .02 * k); flake(r, pale, (0, 0, z + .06), R * .55, .07, Z, at(30, 1, 0))
        m.add(r.tag, tagged(r.tag), (0, 0, z), lambda t, way=way, k=k: mv([(Z, way * 60 * t), (X, 5 * S(t, 1, k / 2))], (0, 0, .12 * S(t))))
    # 4: a shell of ice that bursts and closes again, with a crown of huge icicles
    def burst(t):
        u = (t * 2) % 1
        return .12 * sin(pi * u / .55) if u < .55 else (1 - (1 - (u - .55) / .13) ** 2 if u < .68 else max(0, 1 - ((u - .68) / .3) ** 1.6) if u < .98 else 0)
    for i in range(12):
        z = 1 - 2 * (i + .5) / 12; q = (1 - z * z) ** .5; a = i * 137.5; d = V((cos(radians(a)) * q, sin(radians(a)) * q, z))
        r.tag = f"t4_shell{i}"; _, u, v = r.basis(d); c = C + V((d.x * 2.05, d.y * 2.05, d.z * 2.45))
        pts = [c + (u * cos(2 * pi * k / 5 + i) + v * sin(2 * pi * k / 5 + i)) * (.72 + .12 * (k % 2)) for k in range(5)]
        r.slab(pale if i % 2 else ice, pts, .2); r.tube(light, pts + [pts[0]], .045, 4); r.gem(light, c + d * .18, .16, .5, d, 5)
        ax = d.cross(Z).normalized() if abs(d.z) < .95 else X
        m.add(r.tag, tagged(r.tag), c, lambda t, d=d, ax=ax: mv([(ax, 50 * burst(t))], d * 1.5 * burst(t)))
    r.tag = "t4_crown"
    for i in range(10):
        a = i * 36; shard(r, (light, ice)[i % 2], at(a, 2.9, .2), at(a, .75, 1), 2.5 if i % 2 else 1.7, .2)
    m.add(r.tag, tagged(r.tag), C, lambda t: mv([(Z, 36 * t)], (0, 0, .15 * S(t))))
    m.restart |= m.jumps | {n for n in m.parts if n in SAME}
    return m


# ---------------------------------------------------------------- Power Cut
def dark(r):
    m = Moves("Float", 4)
    black, edge, cyan, pink, fire = "#12101a", "#2a2438", "*#2affd5", "*#ff3df0", "*#ff6a1f"
    # 1: pieces of a black shell with neon edges
    for i in range(6):
        r.tag = f"t1_shell{i}"; a = 60 * i; z = 1.3 + 1.4 * (i % 2)
        low, high = bend(V(), 2.0, a - 17, a + 17, z - .42, 0, 4), bend(V(), 1.92, a - 11, a + 11, z + .42, 0, 4)
        r.tube(black, low, .1, 5); r.tube(black, high, .1, 5)
        for p, q in zip(zip(low, low[1:]), zip(high, high[1:])):
            r.slab(black, [p[0], p[1], q[1], q[0]], .13)
        col = cyan if i % 2 else pink; push = at(a, .1, 0)
        r.tube(col, [p + push for p in low + high[::-1] + [low[0]]], .05, 5)
        # a circuit on the plate: lines that end in dots
        mid = [p.lerp(q, .5) + push for p, q in zip(low, high)]; r.tube(col, mid[1:4], .03, 4)
        for p, q, w in ((mid[1], low[1] + push, .55), (mid[2], high[2] + push, .6), (mid[3], low[3] + push, .5)):
            e = p.lerp(q, w); r.cyl(col, p, e, .03, n=4); r.ball(col, e, .07, n=6, k=4)
        m.add(r.tag, tagged(r.tag), C, lambda t, i=i, a=a: mv([(Z, 90 * t)], at(a, .16 + .16 * S(t, 2, i / 6), .08 * S(t, 2, i / 3))))
    # 2: a neon ring that turns in quick steps, like a clock without power
    def steps(t, n):
        u = t * n % 1
        return (int(t * n + 1e-6) + (min(u / .22, 1) if u > 1e-6 else 0)) / n
    r.tag = "t2_ring"
    r.ring(edge, (0, 0, 2), 2.35, .1, n=6, k=6); r.ring(cyan, (0, 0, 2), 2.35, .055, n=48, k=5)
    for i in range(12):
        p = at(30 * i, 2.35, 2); r.box(pink if i % 3 == 0 else cyan, p, (.34 if i % 3 == 0 else .2, .09, .3), (0, 0, 30 * i), bev=0)
    m.add(r.tag, tagged(r.tag), C, lambda t: mv([(X, 14), (Z, 360 * steps(t, 8))]))
    # 3: two tilted rings like a gyroscope, and squares that flicker like a broken screen
    for k, (R, col, ax) in enumerate(((2.65, pink, V((1, .35, 0))), (2.85, cyan, V((-.4, 1, 0))))):
        r.tag = f"t3_gyro{k}"; n = ax.normalized()
        r.ring(col, C, R, .06, n, n=44, k=5); r.ring(black, C, R + .12, .09, n, n=44, k=5)
        for i in range(3):
            _, u, v = r.basis(n); p = C + (u * cos(2 * pi * i / 3) + v * sin(2 * pi * i / 3)) * R; r.ball(col, p, .19, n=9, k=6)
        m.add(r.tag, tagged(r.tag), C, lambda t, k=k: mv([(Z, (1 if k else -1) * 360 * t), (Y if k else X, 22 * S(t))]))
    rnd = Random(9)
    for k in range(4):
        r.tag = f"t3_glitch{k}"
        for i in range(5):
            s = rnd.uniform(.12, .34); r.box(pink if i % 2 else cyan, at(rnd.uniform(0, 360), rnd.uniform(1.8, 2.7), rnd.uniform(.3, 3.9)), (s * 1.6, .06, s * .5), (0, 0, rnd.uniform(0, 90)), bev=0)
        m.add(r.tag, tagged(r.tag), C, lambda t, k=k: mv([(Z, 80 * (int(t * 16) * 3 % 16))], (0, 0, .2 * ((int(t * 16) + k) % 3)) if (int(t * 16) + k) % 4 < 2 else AWAY)); m.jumps.add(r.tag)
    # 4: the eclipse: a black moon behind the core in a burning corona
    r.tag = "t4_moon"; back = V((0, -2.1, 2.6))
    r.cyl(black, back, back - Y * .35, 2.5, 2.35, 36); r.ring(fire, back, 2.52, .12, Y, n=44, k=6); r.ring("*#ffd27a", back + Y * .03, 2.42, .05, Y, n=44, k=4)
    for x, z, q in ((-.9, .8, .5), (.7, 1.2, .34), (1.1, -.4, .42), (-.5, -1.1, .3)):
        r.ring(edge, back + V((x, .02, z)), q, .06, Y, n=16, k=4)
    m.add(r.tag, tagged(r.tag), back, lambda t: mv([], (0, 0, .12 * S(t))))
    for k in range(2):
        r.tag = f"t4_corona{k}"
        for i in range(18):
            a = radians(20 * i + 10 * k); d = V((cos(a), 0, sin(a))); e = V((-sin(a), 0, cos(a))); h = (1.5 if i % 3 == 0 else .85) * (1 - .25 * k); b = back - Y * (.12 + .1 * k) + d * 2.5
            r.slab(("*#ffd27a", fire)[k], [b - e * .26, b + e * .26, b + d * h * .55 + e * .16, b + d * h + e * .1], .07)
        m.add(r.tag, tagged(r.tag), back, lambda t, k=k: mv([(Y, (1 if k else -1) * 80 * t)], (0, 0, .12 * S(t))))
    m.restart |= m.jumps | {n for n in m.parts if n in SAME}
    return m


# ---------------------------------------------------------------- Gold Rush
def coin(r, c, R, ax=X):
    c, ax = V(c), V(ax).normalized()
    r.cyl("*#ffe27a", c - ax * .05, c + ax * .05, R * .88, n=12); r.ring("#f0ad1c", c, R * .92, .08, ax, n=12, k=4)
    r.cyl("#e09a14", c - ax * .07, c + ax * .07, R * .62, n=10); r.gem("*#ffe27a", c, R * .34, .26, ax, 4)


def gold(r):
    m = Moves("Float", 3)
    gold_, deep, light = "#ffc21a", "#d98a12", "*#ffe27a"
    # 1: a small crown
    def crown(z, R, n, h, gems):
        r.ring(deep, (0, 0, z), R, .12, n=26, k=6); r.ring(gold_, (0, 0, z + .16), R * 1.02, .09, n=26, k=6); r.ring(light, (0, 0, z + .08), R * 1.1, .035, n=26, k=4)
        for i in range(n):
            a = 360 / n * i; b, d, e = at(a, R, z + .15), at(a, 1, 0), at(a + 90, 1, 0); t = b + d * .14 + Z * h
            r.slab(gold_, [b - e * R * 2.6 / n, b + e * R * 2.6 / n, t], .1); r.ball(light, t + Z * .07, .1 + .02 * gems, n=8, k=6)
            if gems:
                r.gem(("*#ff4d6d", "*#4dd2ff", "*#7dff8a")[i % 3], at(a + 180 / n, R * 1.12, z + .1), .13, .34, Z, 4)
    r.tag = "t1_crown"; crown(4.15, .8, 7, .6, 0)
    m.add(r.tag, tagged(r.tag), (0, 0, 4.3), lambda t: mv([(Z, 360 / 7 * t), (X, 6 * S(t))], (0, 0, .16 * S(t, 1, .2))))
    # 2: coins that go round and spin
    for i in range(6):
        r.tag = f"t2_coin{i}"; c = at(60 * i, 2.15, 1.5 + .9 * (i % 2)); coin(r, c, .42, at(60 * i, 1, 0))
        m.add(r.tag, tagged(r.tag), c, lambda t, i=i: mv([(Z, 720 * t)]), "t2_carry")
    m.add("t2_carry", None, C, lambda t: mv([(Z, 120 * t)], (0, 0, .15 * S(t, 1))))
    # 3: a treasure under it, and a wreath of golden leaves
    r.tag = "t3_hoard"; rnd = Random(4)
    for i in range(26):
        a, q = i * 137.5, 1.2 + 1.25 * (i / 25) ** .7; tilt = V((rnd.uniform(-.5, .5), rnd.uniform(-.5, .5), 1))
        coin(r, at(a, q, -.12 + .45 * (1 - (q - 1.2) / 1.25) + rnd.uniform(0, .1)), .4, tilt)
    for i in range(5):
        r.gem(("*#ff4d6d", "*#4dd2ff", "*#7dff8a")[i % 3], at(72 * i + 15, 2.0, .3), .24, .62, at(72 * i, .5, 1), 6)
    m.add(r.tag, tagged(r.tag), C, lambda t: mv())
    for s in LR:
        r.tag = f"t3_wreath{s}"
        pts = [V((s * 2.55 * sin(radians(a)), -.55, 2.3 - 2.35 * cos(radians(a)))) for a in range(12, 166, 11)]
        r.tube(deep, pts, .07, 6)
        for i, p in enumerate(pts[1:]):
            d = (pts[i + 1] - pts[i]).normalized(); n = V((d.z, 0, -d.x))
            for w in LR:
                q = p + d * .42 + n * w * .34; r.slab(gold_ if w > 0 else light, [p, p.lerp(q, .5) + n * .14, q, p.lerp(q, .5) - n * .14], .07)
        m.add(r.tag, tagged(r.tag), (0, -.55, 0), lambda t, s=s: mv([(Y, s * 3 * S(t))]))
    # 4: a great crown, a sun behind it, and a fountain of coins
    m.until = {"t1_crown": 3}  # the great crown takes its place
    r.tag = "t4_crown"; crown(4.75, 1.35, 9, 1.05, 1)
    m.add(r.tag, tagged(r.tag), (0, 0, 4.9), lambda t: mv([(Z, -40 * t)], (0, 0, .2 * S(t))))
    for k in range(2):
        r.tag = f"t4_sun{k}"; b = V((0, -1.7 - .12 * k, 2.6))
        for i in range(16):
            a = radians(22.5 * i + 11.25 * k); d = V((cos(a), 0, sin(a))); e = V((-sin(a), 0, cos(a))); h = (3.9 if i % 2 else 3.2) - .3 * k
            r.slab((light, gold_)[k], [b + d * 2.7 - e * .2, b + d * 2.7 + e * .2, b + d * h], .08)
        if not k:
            r.ring(gold_, b, 2.65, .13, Y, n=40, k=6); r.ring(light, b + Y * .1, 2.65, .06, Y, n=40, k=4)
        m.add(r.tag, tagged(r.tag), b, lambda t, k=k: mv([(Y, (1 if k else -1) * 22.5 * 2 * t)]))
    for i in range(10):
        r.tag = f"t4_jump{i}"; a = 36 * i; c = at(a, .5, 3.8); coin(r, c, .34, at(a, 1, 0))
        def leap(t, i=i, a=a):
            u = (t * 2 + i / 10) % 1
            return mv([(at(a + 90, 1, 0), 540 * u)], at(a, 2.6 * u, 2.3 * 4 * u * (1 - u) - 4.0 * u * u))
        m.add(r.tag, tagged(r.tag), c, leap); m.restart.add(r.tag)
    m.restart |= m.jumps | {n for n in m.parts if n in SAME}
    return m


# ---------------------------------------------------------------- Meteor Shower
def rock(r, c, q, seed, crack=True):
    """A lump of lava rock: fire inside, seen between its plates."""
    rnd, c = Random(seed), V(c)
    r.ball("*#ff7a1f", c, q * .86, n=8, k=6)
    for i in range(9):
        z = 1 - 2 * (i + .5) / 9; a = i * 2.39996 + seed; s = (1 - z * z) ** .5; d = V((cos(a) * s, sin(a) * s, z)); _, u, v = r.basis(d)
        r.slab(("#4a3734", "#2e2224", "#5e453c")[i % 3], [c + d * q * rnd.uniform(.86, .98) + (u * cos(2 * pi * k / 5 + i) + v * sin(2 * pi * k / 5 + i)) * q * rnd.uniform(.48, .62) for k in range(5)], q * .26)


def flame(r, c, h, q, d=Z, lean=0):
    c, d = V(c), V(d).normalized(); side = V((lean, lean * .6, 0))
    for col, k in (("*#ff4a12", 1), ("*#ff9a2a", .68), ("*#fff0a0", .36)):
        r.tube(col, [c, c + d * h * .25 * k, c + d * h * .6 * k + side * .5, c + d * h * k + side], [q * .55 * k, q * k, q * .5 * k, 0], 7)


def meteor(r):
    m = Moves("Float", 4)
    stone = ("#4a3734", "#2e2224", "#5e453c")
    # 1: the crater it made, with glowing cracks, and embers that rise
    r.tag = "t1_crater"; rnd = Random(2)
    r.ring("*#ff6a1f", (0, 0, -.08), 1.75, .2, n=26, k=6)
    for i in range(13):
        a = 360 / 13 * i; r.box(stone[i % 3], at(a, 1.85, .05), (.62, .75, rnd.uniform(.45, .95)), (rnd.uniform(-16, 16), rnd.uniform(-22, 6), a), bev=.1, taper=.7)
    for i in range(6):
        zigzag(r, "*#ffb13a", at(60 * i + 12, 1.95, .02), at(60 * i + 20, 3.0, -.1), .055, 60 + i, 4, .13)
    m.add(r.tag, tagged(r.tag), C, lambda t: mv())
    for i in range(8):
        r.tag = f"t1_ember{i}"; a = 45 * i; c = at(a, 1.75, .3); r.gem("*#ffb13a", c, .09, .26, (.3, .2, 1), 4)
        def rise(t, i=i, a=a):
            u = (t * 2 + i * .618) % 1
            return mv([(Z, 360 * u)], at(a + 60 * u, .5 * u, 4.6 * u - .2) - at(a, 0, 0) if u < .93 else AWAY)
        m.add(r.tag, tagged(r.tag), c, rise); m.restart.add(r.tag)
    # 2: burning rocks that fly round it and leave a tail
    for i in range(4):
        r.tag = f"t2_rock{i}"; c = at(90 * i, 2.45, 1.3 + .75 * (i % 3)); rock(r, c, .42 + .06 * (i % 2), i + 1)
        back = at(90 * i - 90, 1, .12); flame(r, c + back * .25, 1.5, .34, back)
        m.add(r.tag, tagged(r.tag), C, lambda t, i=i: mv([(Z, 360 * t)], (0, 0, .25 * S(t, 2, i / 4))))
    # 3: flames that lick up round the core
    for i in range(9):
        r.tag = f"t3_flame{i}"; a = 40 * i; c = at(a, 1.65, .05); flame(r, c, 1.9 + .6 * (i % 3), .36, at(a, .18, 1), .2 * (-1) ** i)
        m.add(r.tag, tagged(r.tag), c, lambda t, i=i: mv([(Z, 26 * S(t, 3, i * .29)), (X, 9 * S(t, 5, i * .37)), (Y, 9 * S(t, 4, i * .61))], (0, 0, -.35 + .35 * S(t, 6, i * .43))))
    # 4: a shell of rock that swells, breaks open and slams shut, in a ring of fire
    def open_(t):
        u = (t * 2) % 1
        return (u / .78) ** .7 if u < .78 else max(0, 1 - ((u - .78) / .12) ** 2) if u < .9 else .12 * sin(pi * (u - .9) / .1)
    for i in range(14):
        z = 1 - 2 * (i + .5) / 14; q = (1 - z * z) ** .5; a = i * 2.39996; d = V((cos(a) * q, sin(a) * q, z)); c = C + V((d.x * 1.95, d.y * 1.95, d.z * 2.3))
        r.tag = f"t4_shell{i}"; _, u, v = r.basis(d); rnd = Random(i)
        pts = [c + (u * cos(2 * pi * k / 6) + v * sin(2 * pi * k / 6)) * rnd.uniform(.55, .78) for k in range(6)]
        r.slab(stone[i % 3], pts, .42); r.slab("*#ff7a1f", [c - d * .24 + (p - c) * .9 for p in pts], .1)
        r.cyl(stone[(i + 1) % 3], c + d * .15, c + d * .55, .3, .06, 5)
        ax = u
        m.add(r.tag, tagged(r.tag), c, lambda t, d=d, ax=ax, i=i: mv([(ax, 35 * open_(t))], d * (1.25 + .3 * (i % 3)) * open_(t)))
    for k in range(2):
        r.tag = f"t4_fire{k}"
        for i in range(12):
            a = 30 * i + 15 * k; flame(r, at(a, 3.3 + .25 * k, .0), 1.0 + .5 * ((i + k) % 2), .28, at(a + 70, .75, 1) if k else at(a - 70, .75, 1))
        m.add(r.tag, tagged(r.tag), C, lambda t, k=k: mv([(Z, (1 if k else -1) * 180 * t)], (0, 0, .1 * S(t, 4, k / 2))))
    m.restart |= m.jumps | {n for n in m.parts if n in SAME}
    return m


EVENTS = {"storm": storm, "freeze": freeze, "dark": dark, "gold": gold, "meteor": meteor}
