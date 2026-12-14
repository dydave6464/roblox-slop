"""How the other 15 giants move. Helpers: motion_giants.py."""
from motion import V, X, Y, Z, Moves, S, mv, tagged, up
from motion_giants import stride, turning, walk


def jaws(m, r, wide, n=1, ph=0, pairs=(("jaw", "head"),)):
    """Mouths that open wider and snap."""
    for i, (jaw, head) in enumerate(pairs):
        m.add(jaw, tagged(jaw), r.jaws[jaw], lambda t, i=i: mv([(X, 5 - wide * up(S(t, n, ph + i * .3)))]), head); m.sliding = set(m.sliding) | {jaw}


def neck_and_head(m, r, nod=3, look=7, n=2):
    m.add("neck", tagged("neck"), r.neck[0], lambda t: mv([(X, nod * S(t, n, .2))]))
    m.add("head", tagged("head"), r.neck[1], lambda t: mv([(X, -nod * S(t, n, .2)), (Z, look * S(t, 1, .1))]), "neck")


def hover(m, name, r, high=.18):
    """Floats above the robot without touching it."""
    m.add(name, tagged(name), r.middle, lambda t: mv([(Y, 6 * S(t))], (0, 0, high * S(t, 1, .2)))); m.sliding = set(m.sliding) | {name}


def flap(m, r, wing=20, tip=18, rest=4):
    for s in (-1, 1):
        a, b = r.wings[s]
        m.add(f"wing{s}", tagged(f"wing{s}"), a, lambda t, s=s: mv([(Y, -s * (wing * S(t, 1, .25) - rest))]))
        m.add(f"tip{s}", tagged(f"tip{s}"), b, lambda t, s=s: mv([(Y, -s * tip * S(t, 1, .08))]), f"wing{s}")


def tails(m, r, side=10, rise=4):
    for i in range(len(r.tails) - 1):
        m.add(f"tail{i}", tagged(f"tail{i}"), r.tails[i], lambda t, i=i: mv([(Z, side * S(t, 1, -.1 - i * .14)), (X, rise * S(t, 1, -.2 - i * .12))]), f"tail{i - 1}" if i else "body")


def lunawolf(r):
    reach, duty = 1.0, .62; m = Moves("Walk", 1.6, (0, 2 * reach / duty))
    m.body(lambda t: mv([(X, 1.5 * S(t, 2)), (Z, 2 * S(t))], (0, 0, -.34 + .07 * S(t, 2, .1))), (0, 0, 4.4)); stride(m, r, reach, .65, duty)
    neck_and_head(m, r); jaws(m, r, 14); hover(m, "moon", r)
    m.add("tail", tagged("tail"), r.hang, lambda t: mv([(Z, 14 * S(t, 1, .1)), (X, 5 * S(t, 2))]))
    return m


def gorillaxy(r):
    reach, duty = .64, .64; m = Moves("Walk", 1.8, (0, 2 * reach / duty))
    m.body(lambda t: mv([(Y, 2.5 * S(t)), (X, 1.5 * S(t, 2))], (0, 0, -.2 + .08 * S(t, 2, .1))), (0, 0, 4.2)); walk(m, r, reach, .65, duty)
    m.add("head", tagged("head"), r.neck, lambda t: mv([(X, 4 * S(t, 2, .2)), (Z, 8 * S(t, 1, .1))])); jaws(m, r, 14)
    turning(m, "galaxy", r.middle, r.axis, 1 / 3); m.restart = ("galaxy",)
    return m


def cometaw(r):
    m = Moves("Fly", 1.7)
    m.body(lambda t: mv([(X, 4 * S(t, 1, .1))], (0, 0, 3.4 + .5 * S(t, 1, -.1))), (0, 0, 5.2)); flap(m, r, 20, 14, 12); tails(m, r, 5, 8)
    for s in (-1, 1):
        m.add(f"foot{s}", tagged(f"foot{s}"), r.joints[s], lambda t, s=s: mv([(X, 8 * S(t, 1, .1 * s))]))
    m.add("head", tagged("head"), r.neck, lambda t: mv([(X, -5 * S(t, 1, .1)), (Z, 9 * S(t, 1, -.1))])); jaws(m, r, 16, 2)
    return m


def meteorhino(r):
    reach, duty = .66, .64; m = Moves("Walk", 1.7, (0, 2 * reach / duty))
    m.body(lambda t: mv([(Y, 1.5 * S(t)), (X, 1.5 * S(t, 2))], (0, 0, -.16 + .07 * S(t, 2, .1))), (0, 0, 4.2)); walk(m, r, reach, .55, duty)
    neck_and_head(m, r, 3, 5); jaws(m, r, 8)
    m.add("tail", tagged("tail"), r.hang, lambda t: mv([(Z, 18 * S(t)), (Y, 12 * S(t, 2, .2))]))
    return m


def galagriff(r):
    m = Moves("Fly", 2.0)
    m.body(lambda t: mv([(X, 3 * S(t, 1, .1))], (0, 0, 1.0 + .5 * S(t, 1, -.1))), (0, 0, 5.2)); flap(m, r, 12, 20, -2); tails(m, r, 9, 7)
    for n, a in r.joints.items():
        m.add(n, tagged(n), a, lambda t, n=n: mv([(X, 9 * S(t, 1, (.1 if "-" in n else 0) + (.3 if "back" in n else 0)))]))
    m.add("neck", tagged("neck"), r.neck[0], lambda t: mv([(X, -5 * S(t, 1, .2)), (Z, 4 * S(t))]))
    m.add("head", tagged("head"), r.neck[1], lambda t: mv([(X, 5 * S(t, 1, .12)), (Z, 8 * S(t, 1, -.1))]), "neck"); jaws(m, r, 16)
    return m


def ursanova(r):
    reach, duty = .75, .65; m = Moves("Walk", 2.0, (0, 2 * reach / duty))
    m.body(lambda t: mv([(Y, 2.5 * S(t)), (Z, 2 * S(t, 1, .2))], (0, 0, -.3 + .08 * S(t, 2, .1))), (0, 0, 4.3)); stride(m, r, reach, .55, duty, fold=(45, 20))
    neck_and_head(m, r, 3, 8); jaws(m, r, 14); hover(m, "nova", r)
    m.add("tail", tagged("tail"), r.hang, lambda t: mv([(Z, 16 * S(t, 2))]))
    return m


def singolem(r):
    reach, duty = .7, .62; m = Moves("Walk", 2.5, (0, 2 * reach / duty))
    m.body(lambda t: mv([(Y, 3 * S(t)), (Z, 3 * S(t, 1, .25))], (0, 0, -.2 + .08 * S(t, 2, .1))), (0, 0, 4.3)); walk(m, r, reach, .6, duty)
    for s in (-1, 1):
        a, b = r.arms[s]
        m.add(f"arm{s}", tagged(f"arm{s}"), a, lambda t, s=s: mv([(X, -s * 9 * S(t, 1, .25))]))
        m.add(f"hand{s}", tagged(f"hand{s}"), b, lambda t, s=s: mv([(X, -s * 8 * S(t, 1, .2))], (0, s * .35 * S(t, 1, .25), .18 * S(t, 1, .1))), f"arm{s}")
    m.sliding = {"hand-1", "hand1", "arm-1", "arm1"}
    m.add("head", tagged("head"), r.neck, lambda t: mv([(Z, 9 * S(t, 1, .1)), (X, 2 * S(t, 2))])); turning(m, "disc", r.middle, r.axis)
    return m


def abyssangler(r):
    m = Moves("Swim", 2.2, (0, 4.5))
    m.body(lambda t: mv([(Z, 5 * S(t)), (Y, 3 * S(t, 1, .2))], (0, 0, 1.9 + .4 * S(t, 1, .3))), (0, .5, 4.2)); tails(m, r, 16, 0); jaws(m, r, 17, pairs=(("jaw", "body"),))
    m.add("lure", tagged("lure"), r.lure, lambda t: mv([(X, 5 * S(t, 1, .1)), (Y, 8 * S(t, 1, .3))])); turning(m, "disc", r.middle, r.axis); m.parts["disc"] = (*m.parts["disc"][:1], "lure", *m.parts["disc"][2:])
    for s in (-1, 1):
        m.add(f"fin{s}", tagged(f"fin{s}"), r.fins[s], lambda t, s=s: mv([(Y, s * 16 * S(t, 1, .1))]))
    return m


def cerbervoid(r):
    reach, duty = .95, .62; m = Moves("Walk", 1.8, (0, 2 * reach / duty))
    m.body(lambda t: mv([(X, 1.5 * S(t, 2)), (Z, 2 * S(t))], (0, 0, -.32 + .07 * S(t, 2, .1))), (0, 0, 4.4)); stride(m, r, reach, .65, duty)
    for i, (n, (a, b)) in enumerate(r.necks.items()):  # every head does what it wants
        m.add(f"neck{n}", tagged(f"neck{n}"), a, lambda t, i=i: mv([(X, 3 * S(t, 1, i / 3)), (Z, 2 * S(t, 1, i / 3 + .2))]))
        m.add(f"head{n}", tagged(f"head{n}"), b, lambda t, i=i: mv([(X, -5 * S(t, 1, i / 3 + .1)), (Z, 6 * S(t, 1, i / 3 + .3))]), f"neck{n}")
    jaws(m, r, 15, 1, 0, tuple((f"jaw{n}", f"head{n}") for n in r.necks))
    m.add("tail", tagged("tail"), r.hang, lambda t: mv([(Z, 16 * S(t, 2, .1)), (X, 5 * S(t))]))
    return m


def eclipsatops(r):
    reach, duty = .66, .64; m = Moves("Walk", 1.9, (0, 2 * reach / duty))
    m.body(lambda t: mv([(Y, 1.5 * S(t)), (X, 1.2 * S(t, 2))], (0, 0, -.16 + .07 * S(t, 2, .1))), (0, 0, 4.2)); walk(m, r, reach, .55, duty)
    neck_and_head(m, r, 3, 5); jaws(m, r, 8); tails(m, r, 8, 2)
    return m


def nullipede(r):
    swing, lift = 17, .8; m = Moves("Crawl", 1.3, (0, 1.9))
    m.body(lambda t: mv([(Y, 1.2 * S(t))], (0, 0, .04 * S(t, 2))), (0, 0, 1.8)); tails_at = r.tails[0]
    m.add("tail0", tagged("tail0"), tails_at, lambda t: mv([(Z, 7 * S(t, 1, -.2))]))
    for name, at, tail, ph in r.crawl:  # a wave runs along its legs
        s = 1 if at.x > 0 else -1

        def leg(t, s=s, ph=ph):
            from motion import step
            far, high = step(t, ph, .55); return mv([(Z, s * swing * far), (Y, -s * 14 * high)])
        m.add(name, tagged(name), at, leg, "tail0" if tail else "body")
    m.add("neck", tagged("neck"), r.neck[0], lambda t: mv([(Z, 5 * S(t)), (X, 3 * S(t, 2, .1))]))
    m.add("head", tagged("head"), r.neck[1], lambda t: mv([(Z, -8 * S(t, 1, -.08)), (X, -3 * S(t, 2, .1))]), "neck")
    for s in (-1, 1):
        m.add(f"bite{s}", tagged(f"bite{s}"), r.bites[s], lambda t, s=s: mv([(Z, -s * 14 * up(S(t, 2, .1)))]), "head")
    return m


def aeonsphinx(r):
    reach, duty = .95, .64; m = Moves("Walk", 2.1, (0, 2 * reach / duty))
    m.body(lambda t: mv([(X, 1.2 * S(t, 2)), (Z, 2 * S(t))], (0, 0, -.32 + .07 * S(t, 2, .1))), (0, 0, 4.4)); stride(m, r, reach, .65, duty)
    neck_and_head(m, r, 2, 8)
    for s in (-1, 1):
        m.add(f"wing{s}", tagged(f"wing{s}"), r.wings[s][0], lambda t, s=s: mv([(Y, -s * (3 + 6 * S(t, 1, .2)))]))
    m.add("tail", tagged("tail"), r.hang, lambda t: mv([(Z, 16 * S(t, 1, .1)), (X, 4 * S(t, 2))]))
    return m


def foreversaur(r):
    reach, duty = .66, .65; m = Moves("Walk", 2.4, (0, 2 * reach / duty))
    m.body(lambda t: mv([(Y, 1.5 * S(t)), (X, 1 * S(t, 2))], (0, 0, -.16 + .07 * S(t, 2, .1))), (0, 0, 4.2)); walk(m, r, reach, .5, duty); tails(m, r, 8, 2)
    for i in range(3):
        m.add(f"neck{i}", tagged(f"neck{i}"), r.spine[i], lambda t, i=i: mv([(X, 2.5 * S(t, 2, .2 - i * .08)), (Z, 4 * S(t, 1, -i * .1))]), f"neck{i - 1}" if i else "body")
    m.add("head", tagged("head"), r.spine[3], lambda t: mv([(X, -5 * S(t, 2, 0)), (Z, 6 * S(t, 1, -.3))]), "neck2"); jaws(m, r, 16)
    turning(m, "long", r.middle, (1, 0, 0), 2); turning(m, "short", r.middle, (1, 0, 0), 1)
    return m


def infinishogun(r):
    reach, duty = .9, .6; m = Moves("Walk", 2.3, (0, 2 * reach / duty))
    m.body(lambda t: mv([(Y, 2 * S(t)), (Z, 4 * S(t, 1, .25))], (0, 0, -.24 + .09 * S(t, 2, .1))), (0, 0, 4.9)); walk(m, r, reach, .7, duty)
    for s in (-1, 1):
        a, b = r.arms[s]; k = .45 if s > 0 else 1
        m.add(f"arm{s}", tagged(f"arm{s}"), a, lambda t, s=s, k=k: mv([(X, -s * 15 * k * S(t, 1, .25)), (Y, -s * 3)]))
        m.add(f"hand{s}", tagged(f"hand{s}"), b, lambda t, s=s, k=k: mv([(X, 4 - s * 8 * k * S(t, 1, .18))]), f"arm{s}")
    m.add("head", tagged("head"), r.neck, lambda t: mv([(Z, 8 * S(t, 1, .1))]))
    return m


def starviathan(r):
    m = Moves("Swim", 2.6, (0, 6.0))
    m.body(lambda t: mv([(Z, 4 * S(t)), (X, 3 * S(t, 1, .25))], (0, 0, 2.0 + .5 * S(t))), (0, 1, 3.2))
    for i in range(5):
        m.add(f"tail{i}", tagged(f"tail{i}"), r.path[i + 2], lambda t, i=i: mv([(Z, 9 * S(t, 1, -.1 - i * .12)), (X, 4 * S(t, 1, .15 - i * .12))]), f"tail{i - 1}" if i else "body")
    m.add("neck", tagged("neck"), r.neck[0], lambda t: mv([(Z, -5 * S(t, 1, .05)), (X, 4 * S(t, 1, .1))]))
    m.add("head", tagged("head"), r.neck[1], lambda t: mv([(Z, -6 * S(t)), (X, -5 * S(t, 1, .1))]), "neck"); jaws(m, r, 17)
    for n, a in r.fins.items():
        s = -1 if "-" in n else 1
        m.add(n, tagged(n), a, lambda t, s=s, n=n: mv([(Y, s * 18 * S(t, 1, .1 if "front" in n else .3)), (X, 8 * S(t, 1, .3))]), "body" if "front" in n else "tail0")
    return m
