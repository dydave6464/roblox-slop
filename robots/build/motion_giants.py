"""How the robots of the 3 new rarities move. Same rules as motion.py. Big, so slow and heavy."""
from motion import V, X, Y, Z, Moves, S, mv, path, spin, step, stride, tagged, up


def walk(m, r, reach, lift, duty):
    for name, hip, knee, foot, ph in r.legs:
        m.leg(name, tagged(name), tagged(name + "_low"), hip, knee, foot, path(reach, lift, ph, duty), sole=tagged(name + "_foot"))


def jaw(m, r, wide, n=1, ph=0):
    """A mouth that opens wider and snaps."""
    m.add("jaw", tagged("jaw"), r.jaw, lambda t: mv([(X, 6 - wide * up(S(t, n, ph)))]), "head"); m.sliding = set(m.sliding) | {"jaw"}


def turning(m, name, middle, axis, turns=1):
    m.parts[name] = (tagged(name), "body", V(middle), spin(V(axis).normalized(), turns)); m.sliding = set(m.sliding) | {name}


def spiralynx(r):
    reach, duty = .95, .64; m = Moves("Walk", 1.7, (0, 2 * reach / duty))
    m.body(lambda t: mv([(X, 1.5 * S(t, 2)), (Z, 2 * S(t))], (0, 0, -.35 + .07 * S(t, 2, .1))), (0, 0, 4.4)); stride(m, r, reach, .65, duty)
    m.add("neck", tagged("neck"), (0, 2.1, 4.95), lambda t: mv([(X, 3 * S(t, 2, .2))]))
    m.add("head", tagged("head"), (0, 3.2, 5.55), lambda t: mv([(X, -3 * S(t, 2, .2)), (Z, 7 * S(t, 1, .1))]), "neck"); jaw(m, r, 14)
    m.add("tail", tagged("tail"), (0, -2.6, 4.3), lambda t: mv([(Z, 16 * S(t, 2, .1)), (X, 5 * S(t))]))
    turning(m, "galaxy", r.middle, r.axis, 1 / 3); m.restart = ("galaxy",)  # 3 equal arms: a third of a turn looks the same
    return m


def galaxolotl(r):
    m = Moves("Swim", 2.6, (0, 4.0)); p = r.path
    m.body(lambda t: mv([(Z, 4 * S(t)), (X, 3 * S(t, 1, .25))], (0, 0, 1.0 + .35 * S(t))), (0, 1, 3))
    m.add("head", tagged("head"), (0, 2.3, 3.2), lambda t: mv([(Z, -6 * S(t, 1, .05)), (Y, 4 * S(t, 1, .3))])); jaw(m, r, 16, 2)
    for s in (-1, 1):
        for i in range(3):
            m.add(f"gill{s}{i}", tagged(f"gill{s}{i}"), r.gills[s, i], lambda t, s=s, i=i: mv([(Z, s * 7 * S(t, 2, i * .12)), (Y, s * 6 * S(t, 1, i * .15))]), "head")
        for n, y, ph in (("front", 1.35, 0), ("back", -1.35, .5)):
            m.add(f"{n}{s}", tagged(f"{n}{s}"), (s * .8, y, 2.65), lambda t, s=s, ph=ph: mv([(X, 17 * S(t, 2, ph + (s > 0) * .5)), (Y, s * 6 * S(t))]))
    for i in range(3):
        m.add(f"tail{i}", tagged(f"tail{i}"), p[i], lambda t, i=i: mv([(Z, 15 * S(t, 1, -.12 - i * .14))]), f"tail{i - 1}" if i else "body")
    return m


def orbitoise(r):
    reach, duty = .38, .68; m = Moves("Crawl", 2.8, (0, 2 * reach / duty))
    m.body(lambda t: mv([(Y, 2 * S(t)), (X, 1 * S(t, 2))], (0, 0, -.08 + .05 * S(t, 2))), (0, 0, 2.2)); walk(m, r, reach, .4, duty)
    m.add("neck", tagged("neck"), (0, 2.5, 2.6), lambda t: mv([(X, 3 * S(t, 1, .1))]))
    m.add("head", tagged("head"), (0, 3.9, 3.3), lambda t: mv([(X, -5 * S(t, 1, .1)), (Z, 9 * S(t, 1, .3))]), "neck"); jaw(m, r, 16)
    m.add("tail", tagged("tail"), (0, -2.6, 2.3), lambda t: mv([(Z, 14 * S(t, 2))]))
    turning(m, "sun", r.middle, (0, 0, 1))
    for i, n in enumerate((2, 1, 1)):
        turning(m, f"planet{i}", r.middle, r.axis, n)
    return m


def umbrachnid(r):
    reach, duty = .6, .55; m = Moves("Crawl", 1.5, (0, 2 * reach / duty))
    m.body(lambda t: mv([(Y, 1.5 * S(t)), (X, 1.5 * S(t, 2))], (0, 0, -.1 + .08 * S(t, 2))), (0, 1, 3.4)); walk(m, r, reach, .8, duty)
    m.add("head", tagged("head"), (0, 2.0, 3.35), lambda t: mv([(Z, 6 * S(t)), (X, 3 * S(t, 2))]))
    for s in (-1, 1):
        m.add(f"fang{s}", tagged(f"fang{s}"), (s * .36, 3.05, 3.0), lambda t, s=s: mv([(Y, s * 8 * S(t, 2)), (X, 8 * up(S(t, 1, .2)))]), "head")
    m.add("hole", tagged("hole"), (0, -.75, 3.95), lambda t: mv([(X, 3 * S(t, 1, .2))]))
    turning(m, "disc", r.middle, r.axis); m.parts["disc"] = (tagged("disc"), "hole", r.middle, spin(r.axis, 1))
    return m


def gravitaur(r):
    reach, duty = .9, .65; m = Moves("Walk", 2.0, (0, 2 * reach / duty))
    m.body(lambda t: mv([(Y, 2 * S(t)), (X, 1.5 * S(t, 2))], (0, 0, -.18 + .08 * S(t, 2, .1))), (0, 0, 4.4)); stride(m, r, reach, .65, duty, fold=(60, 35))
    m.add("neck", tagged("neck"), (0, 2.2, 5.4), lambda t: mv([(X, 4 * S(t, 2, .15)), (Z, 4 * S(t))]))
    m.add("head", tagged("head"), (0, 3.3, 5.5), lambda t: mv([(X, -5 * up(S(t, 1, .1))), (Z, 4 * S(t))]), "neck")
    m.add("tail", tagged("tail"), (0, -3.0, 4.5), lambda t: mv([(Z, 15 * S(t)), (Y, 18 * S(t, 2, .2))]))
    turning(m, "rocks", r.middle, (0, 0, 1))
    return m


def voidwyrm(r):
    m = Moves("Slither", 2.2, (0, 3.6)); n = len(r.path) - 3
    m.body(lambda t: mv([(Z, 5 * S(t))]), (0, 2.6, .9))
    for k in range(n, -1, -1):
        m.add(f"tail{k}", tagged(f"tail{k}"), r.path[k + 1], lambda t, k=k: mv([(Z, 12 * S(t, 1, (k - n - 1) * .12))]), f"tail{k + 1}" if k < n else "body")
    m.add("neck", tagged("neck"), r.neck, lambda t: mv([(Z, -7 * S(t)), (X, 4 * S(t, 2, .1)), (Y, 4 * S(t, 1, .2))]))
    m.add("head", tagged("head"), r.top, lambda t: mv([(Z, -8 * S(t, 1, -.06)), (X, -5 * S(t, 2, .1))]), "neck")
    m.add("jaw", tagged("jaw"), r.top + V((0, .3, .0)), lambda t: mv([(X, -16 * up(S(t, 1, .1)))]), "head")
    m.sliding = {"jaw"}; turning(m, "disc", r.middle, r.axis); m.parts["disc"] = (tagged("disc"), "neck", r.middle, spin(r.axis, 1))
    return m


def infinicorn(r):
    reach, duty = 1.0, .62; m = Moves("Walk", 1.6, (0, 2 * reach / duty))
    m.body(lambda t: mv([(X, 2 * S(t, 2))], (0, 0, -.28 + .1 * S(t, 2, .1))), (0, 0, 4.9)); stride(m, r, reach, .85, duty, fold=(70, 40))
    m.add("neck", tagged("neck"), (0, 1.9, 5.8), lambda t: mv([(X, 4 * S(t, 2, .2))]))
    m.add("head", tagged("head"), (0, 3.2, 7.5), lambda t: mv([(X, -5 * S(t, 2, .15)), (Z, 5 * S(t))]), "neck"); jaw(m, r, 16)
    m.add("tail0", tagged("tail0"), r.path[0], lambda t: mv([(Z, 9 * S(t)), (X, 5 * S(t, 2))]))
    m.add("tail1", tagged("tail1"), r.path[1] + V((0, 0, .1)), lambda t: mv([(Z, 12 * S(t, 1, -.15)), (X, 7 * S(t, 2, -.2))]), "tail0")
    return m


def eternadragon(r):
    m = Moves("Fly", 2.4)
    m.body(lambda t: mv([(X, 3 * S(t, 1, .1))], (0, 0, 1.2 + .55 * S(t, 1, -.1))), (0, 0, 5.2))
    for s in (-1, 1):
        a, b = r.wings[s]
        m.add(f"wing{s}", tagged(f"wing{s}"), a, lambda t, s=s: mv([(Y, -s * (20 * S(t, 1, .25) - 4))]))
        m.add(f"tip{s}", tagged(f"tip{s}"), b, lambda t, s=s: mv([(Y, -s * 18 * S(t, 1, .08))]), f"wing{s}")
        for n in ("front", "back"):
            m.add(f"{n}{s}", tagged(f"{n}{s}"), r.joints[f"{n}{s}"], lambda t, s=s, n=n: mv([(X, 9 * S(t, 1, .1 * s + (n == "back") * .3))]))
    m.add("neck0", tagged("neck0"), r.neck[0], lambda t: mv([(X, -5 * S(t, 1, .2)), (Z, 4 * S(t))]))
    m.add("neck1", tagged("neck1"), r.neck[1], lambda t: mv([(X, -4 * S(t, 1, .1)), (Z, 6 * S(t, 1, -.08))]), "neck0")
    m.add("head", tagged("head"), r.neck[2], lambda t: mv([(X, 8 * S(t, 1, .12)), (Z, 7 * S(t, 1, -.15))]), "neck1")
    m.add("jaw", tagged("jaw"), r.neck[2] + V((0, .4, -.2)), lambda t: mv([(X, -15 * up(S(t, 1, .4)))]), "head"); m.sliding = {"jaw"}
    for i in range(4):
        m.add(f"tail{i}", tagged(f"tail{i}"), r.tails[i], lambda t, i=i: mv([(Z, 9 * S(t, 1, -.1 - i * .13)), (X, 5 * S(t, 1, -.2 - i * .12))]), f"tail{i - 1}" if i else "body")
    return m


def omegatron(r):
    reach, duty = .85, .6; m = Moves("Walk", 2.4, (0, 2 * reach / duty))
    m.body(lambda t: mv([(Y, 2.5 * S(t)), (Z, 4 * S(t, 1, .25))], (0, 0, -.22 + .1 * S(t, 2, .1))), (0, 0, 4.9)); walk(m, r, reach, .7, duty)
    for s in (-1, 1):
        a, b = r.arms[s]
        m.add(f"arm{s}", tagged(f"arm{s}"), a, lambda t, s=s: mv([(X, -s * 17 * S(t, 1, .25)), (Y, -s * 3)]))
        m.add(f"hand{s}", tagged(f"hand{s}"), b, lambda t, s=s: mv([(X, 10 - s * 9 * S(t, 1, .18))]), f"arm{s}")
    m.add("head", tagged("head"), (0, 0, 9.5), lambda t: mv([(Z, 10 * S(t, 1, .1))]))
    m.add("omega", tagged("omega"), r.middle, lambda t: mv([(Y, 5 * S(t))], (0, 0, .12 * S(t, 2)))); m.sliding = {"omega"}
    return m


from motion_giants_more import *  # noqa: E402,F401,F403
from designs_giants import ROSTER  # noqa: E402
from eyes import blinking  # noqa: E402

for _robot in ROSTER:
    globals()[_robot["id"]] = blinking(globals()[_robot["id"]])

from motion_living import eternadragon  # noqa: E402,F401 (the smooth one replaces the one above)
