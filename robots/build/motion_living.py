"""How the living machines move (shapes: designs_living.py). Same rules as motion.py."""
from designs_living import LEGS
from eyes import blinking
from motion import V, X, Y, Z, Moves, S, mv, step, stride, tagged, up


def alive(movement):
    """Every moving part is made of the shapes with its own name, and the eyes blink."""
    def make(r):
        m = movement(r); m.parts = {n: (tagged(n) if n != "body" and pick is None else pick, *rest) for n, (pick, *rest) in m.parts.items()}; m.sliding = set(m.sliding) | set(m.parts); return m
    return blinking(make)


@alive
def kettlebop(r):
    m = Moves("Walk", 1.3, (0, 1.5)); m.body(lambda t: mv([(Y, 4 * S(t)), (X, 2.5 * S(t, 2, .1)), (Z, 3 * S(t, 1, .25))], (0, 0, .05 * abs(S(t)))), (0, 0, 1.2)); m.add("lid", None, (-.75, 0, 2.85), lambda t: mv([(Y, -7 * up(S(t, 2, .2)))]))
    for i, (n, hip) in enumerate(r.hips):
        ph = (0, 1 / 3, 2 / 3)[i]; m.add(n, None, hip, lambda t, ph=ph: mv([(X, 17 * step(t, ph, .6)[0])], (0, 0, .2 * step(t, ph, .6)[1])))
    return m


@alive
def cheetorque(r):
    reach, duty = 1.15, .5; m = Moves("Walk", 1.05, (0, 2 * reach / duty)); r.long = []
    for x in (-1, 1):
        for n, ph in (("front", .5), ("back", .75)): r.long.append((f"{n}{x}", *(V((x * p[0], p[1], p[2])) for p in LEGS[n]), (ph + (0 if x > 0 else .5)) % 1))
    m.body(lambda t: mv([(X, 2 * S(t, 2)), (Z, 2.5 * S(t))], (0, 0, -.34 + .08 * S(t, 2, .1))), (0, 0, 4.4)); stride(m, r, reach, .8, duty, fold=(65, 42)); m.add("neck", None, (0, 1.9, 4.9), lambda t: mv([(X, 3 * S(t, 2, .2))])); m.add("head", None, (0, 2.85, 5.75), lambda t: mv([(X, -4 * S(t, 2, .25)), (Z, 5 * S(t, 1, .1))]), "neck")
    for i in range(5): m.add(f"tail{i}", None, r.tail[i * 2], lambda t, i=i: mv([(Z, 9 * S(t, 1, -.1 - i * .13)), (X, 6 * S(t, 2, -.1 - i * .12))]), f"tail{i - 1}" if i else "body")
    return m


@alive
def eternadragon(r):
    m = Moves("Fly", 2.4); m.body(lambda t: mv([(X, 3 * S(t, 1, .1))], (0, 0, 1.5 + .55 * S(t, 1, -.1))), (0, 0, 5.2))
    for x in (-1, 1): m.add(f"wing{x}", None, r.wings[x][0], lambda t, x=x: mv([(Y, -x * (20 * S(t, 1, .25) - 2))])); m.add(f"tip{x}", None, r.wings[x][1], lambda t, x=x: mv([(Y, -x * 22 * S(t, 1, .08))]), f"wing{x}")
    for x in (-1, 1):
        for n in r.joints: m.add(f"{n}{x}", None, V((x * r.joints[n][0].x, *r.joints[n][0][1:])), lambda t, x=x, n=n: mv([(X, 9 * S(t, 1, .1 * x + (n == "back") * .3))]))
    for i in range(2): m.add(f"neck{i}", None, r.neck[i * 3], lambda t, i=i: mv([(X, -4 * S(t, 1, .2 - i * .1)), (Z, 4 * S(t, 1, -i * .1))]), "neck0" if i else "body")
    m.add("head", None, r.neck[6], lambda t: mv([(X, 7 * S(t, 1, .1)), (Z, 6 * S(t, 1, -.15))]), "neck1"); m.add("jaw", None, r.h + V((0, .1, -.3)), lambda t: mv([(X, 1 - 13 * up(S(t, 1, .4)))]), "head")
    for i in range(4): m.add(f"tail{i}", None, r.tail[i * 3], lambda t, i=i: mv([(Z, 8 * S(t, 1, -.1 - i * .13)), (X, 5 * S(t, 1, -.2 - i * .12))]), f"tail{i - 1}" if i else "body")
    return m
