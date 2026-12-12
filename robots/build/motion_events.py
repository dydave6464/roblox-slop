"""How the 6 event robots move. Same rules as motion.py, which loads this file."""
from math import cos, pi, sin

from motion import V, X, Y, Z, Moves, S, mv, path, spin, step, tagged, up


def thunderam(r):
    m = Moves("Walk", 1.6, (0, 3.2))
    m.body(lambda t: mv([(X, 2.5 * S(t, 2)), (Y, 2 * S(t))], (0, 0, -.14 + .07 * S(t, 2, .1))), (0, 0, 2.8))
    for s in (-1, 1):
        for n, y, dy, ph in (("front", .85, .12, 0), ("back", -1.35, -.16, .5)):
            k = f"{n}{s}"
            m.leg(k, tagged(k), tagged(k + "_low"), (s * .68, y, 2.6), (s * .68, y + dy, 1.35), (s * .68, y, .25), path(.6, .45, ph + (0 if s > 0 else .5)), sole=tagged(k + "_foot"))
    # Lowers its head, then butts the air
    m.add("head", tagged("head"), (0, 1.0, 3.5), lambda t: mv([(X, -13 * up(S(t)) + 9 * up(S(t, 1, .5)) ** 2), (Z, 4 * S(t, 2))]))
    m.add("tail", tagged("tail"), (0, -1.8, 3.4), lambda t: mv([(Z, 18 * S(t, 2))]))
    return m


def frostusk(r):
    m = Moves("Crawl", 1.8, (0, 2.6))
    # Both flippers pull together, the body heaves up and slides on
    m.body(lambda t: mv([(X, 4 * up(S(t)))], (0, .18 * S(t, 1, -.12), 0)), (0, -2.2, .1))
    for s in (-1, 1):
        m.add(f"flipper{s}", tagged(f"flipper{s}"), (s * 1.45, .55, 1.05), lambda t, s=s: mv([(Z, s * 20 * S(t, 1, .2)), (Y, -s * 9 * up(S(t, 1, .5)))]))
    m.add("head", tagged("head"), (0, .6, 2.2), lambda t: mv([(X, 6 * S(t, 1, -.1)), (Z, 5 * S(t, 1, .25))]))
    m.add("tail", tagged("tail"), (0, -2.0, .85), lambda t: mv([(Z, 14 * S(t, 2))]))
    return m


def glimmerbat(r):
    m = Moves("Fly", 1.0)
    m.body(lambda t: mv([(X, 5 * S(t, 1, .1))], (0, 0, 1.3 + .4 * S(t, 1, -.3))), (0, 0, 2.6))
    for s in (-1, 1):
        m.add(f"wing{s}", tagged(f"wing{s}"), (s * .92, -.1, 3.15), lambda t, s=s: mv([(Y, -s * (8 + 27 * S(t)))]))
        # The tip folds where the two halves meet, a little later than the wing
        m.add(f"tip{s}", tagged(f"wing{s}_tip"), (s * 2.35, -.2, 3.95), lambda t, s=s: mv([(V((-.15, 0, -1.9)) if s > 0 else V((.15, 0, -1.9)), -s * 26 * S(t, 1, -.2))]), f"wing{s}")
    m.add("head", tagged("head"), (0, .05, 3.5), lambda t: mv([(X, -5 * S(t, 1, .1)), (Z, 8 * S(t))]))
    return m


def goldoink(r):
    m = Moves("Walk", 1.2, (0, 2.4))
    m.body(lambda t: mv([(Y, 4 * S(t)), (X, 2.5 * S(t, 2))]), (0, 0, 1.6))
    for s in (-1, 1):
        for n, y, ph in (("front", .85, 0), ("back", -1.05, .5)):
            k = f"{n}{s}"
            m.add(k, tagged(k), (s * .85, y, 1.5), lambda t, p=ph + (0 if s > 0 else .5): mv([(X, 16 * step(t, p)[0])]))
            m.flat(k + "_foot", tagged(k + "_foot"), (s * .88, y, .42), k)
    m.standing = tuple(f"{n}{s}_foot" for n in ("front", "back") for s in (-1, 1))
    m.add("head", tagged("head"), (0, 1.0, 2.6), lambda t: mv([(X, 5 * S(t, 2, .2)), (Z, 7 * S(t))]))
    m.add("tail", tagged("tail"), (0, -1.75, 2.6), lambda t: mv([(Y, 18 * S(t, 2))]))
    for i in range(3):
        def hop(t, i=i):
            u = (t - i / 3) % 1 * 2
            high = 4 * u * (1 - u) if u < 1 else 0
            return mv([(Z, 360 * min(u, 1))], (0, 0, 1.9 * high))
        m.add(f"coin{i}", tagged(f"coin{i}"), (0, -.6 + .35 * i, 3.3), hop)
        m.sliding.add(f"coin{i}")
    return m


def meteordillo(r):
    m = Moves("Roll", 1.5, (0, 2 * pi * r.big))
    m.body(lambda t: mv(), r.middle)
    m.add("ball", tagged("ball"), r.middle, spin(X, -1))
    for i in range(5):
        m.add(f"flame{i}", tagged(f"flame{i}"), (0, -2.6, 2.2), lambda t, i=i: mv([(Y, 6 * S(t, 2, i * .23))], (0, -.25 * up(S(t, 3, i * .37)), .14 * S(t, 2, i * .31))))
    return m


def titanling(r):
    m = Moves("Walk", 1.8, (0, 2.6))
    m.body(lambda t: mv([(Y, 5 * S(t)), (Z, 4 * S(t, 1, .25))], (0, 0, -.12 + .08 * S(t, 2, .1))), (0, 0, 3.2))
    for s in (-1, 1):
        ph = 0 if s > 0 else .5
        # The fists carry it, so they step like front legs
        m.leg(f"arm{s}", tagged(f"arm{s}"), tagged(f"arm{s}_low"), (s * 1.75, 0, 4.35), (s * 2.45, -.3, 2.75), (s * 2.25, .65, 1.1), path(.6, .6, ph), sole=tagged(f"arm{s}_foot"))
        m.leg(f"leg{s}", tagged(f"leg{s}"), tagged(f"leg{s}_low"), (s * .52, -.45, 2.15), (s * .58, -.25, 1.2), (s * .58, -.45, .25), path(.5, .3, ph + .5), sole=tagged(f"leg{s}_foot"))
    m.add("head", tagged("head"), (0, .5, 4.6), lambda t: mv([(Z, 10 * S(t, 1, .1)), (Y, -4 * S(t))]))
    return m
