"""Robot eyes in place of a glowing ball with a black dot. Every robot has the eye that fits it, never a circle."""
from math import radians

from mathutils import Matrix, Vector as V

Z = V((0, 0, 1))


def _at(c, R, d, x=1):
    """Places on an eye: a = outwards, b = up, o = forward, in sizes of the eye."""
    d = V(d).normalized(); side = d.cross(Z).normalized(); up = side.cross(d)
    return lambda a, b, o=0: V(c) + side * a * x * R + up * b * R + d * o * R


def light(r, at, R, side, d, plate):
    """The shapes drawn after this are the light of one eye: a part of its own, so that it can blink."""
    r.blinks = getattr(r, "blinks", []); name = f"blink{len(r.blinks)}"
    r.blinks.append((name, V(at), V(side).normalized(), V(d).normalized() * R, plate, *([r.tag] if r.tag and r.tag != "eyes" else []))); r.tag = name


def shut(side, d, how):
    """An eye that is shut for a part (0 to 1): the light folds flat while it sinks into its dark plate."""
    return Matrix.Translation(d * -1.05 * how) @ Matrix.Rotation(radians(85 * how), 4, side)


def blinking(movement):
    """The same movement, with the eyes as parts. Moves.closed says how far they are shut: only films use it,
    in the game every robot blinks at its own moments (Motion.blink)."""
    def make(r):
        m = movement(r); moving = dict(m.parts); m.closed, m.blinks, eyes = (lambda t: 0), {}, {}
        for name, at, side, d, plate, *part in getattr(r, "blinks", []):
            if part: on = part[0]  # a living machine knows which part its eye is on
            else: plate.measure(); on = next((n for n, (pick, *_) in moving.items() if pick and pick(plate)), "body")
            m.blinks[name] = (side, d); eyes[name] = (lambda p, name=name: p.tag == name, on, at, lambda t, side=side, d=d: shut(side, d, m.closed(t)))
        m.parts = {**eyes, **moving}; m.sliding = set(m.sliding) | set(eyes)
        return m
    return make


def slit(r, c, R, d, x, brow="p", core=True, glow="g", k=1, lift=1.25):
    """An angry eye cut in a dark plate, under a heavy brow."""
    p = _at(c, R * k, d, x); R *= k
    r.slab("d", [p(1.45, .8, .1), p(1.2, -.5, .1), p(-.5, -.9, .1), p(-1.3, -.45, .1), p(-1.15, .2, .1)], R * 1.3)
    keep = r.tag; light(r, p(0, 0, .6), R, p(1, 0) - p(0, 0), d, r.shapes[-1])
    r.slab(glow, [p(1.15, .55, .62), p(.9, -.18, .62), p(-.4, -.55, .62), p(-1.0, -.28, .62)], R * .5)
    if core: r.slab("w", [p(.55, .22, .8), p(.45, -.1, .8), p(.0, -.24, .8), p(-.1, .02, .8)], R * .25)
    r.tag = keep; r.slab(brow, [p(1.7, .75, .5), p(1.5, lift, .4), p(-1.3, .55, .4), p(-1.4, .0, .6)], R * 1.35)


def hexagon(q, a=0, b=0):
    return [(a + q * x, b + q * y) for x, y in ((1, 0), (.5, .87), (-.5, .87), (-1, 0), (-.5, -.87), (.5, -.87))]


BOX = [(1.3, .7), (1.0, 1.0), (-1.0, 1.0), (-1.3, .7), (-1.3, -.7), (-1.0, -1.0), (1.0, -1.0), (1.3, -.7)]
bar = lambda a, b, w, h: [(a - w, b - h), (a + w, b - h), (a + w, b + h), (a - w, b + h)]
# Eye: layers from back to front, each (colour, points as outwards and up, how far forward, thickness)
SHAPES = {
    "happy": [("d", BOX, .1, 1.3), ("g", [(-.95, -.45), (0, .1), (.95, -.45), (.95, .0), (0, .7), (-.95, .0)], .75, .4)],
    "heat": [("s", [(a * 1.16, b * 1.2) for a, b in BOX], 0, 1.0), ("d", BOX, .15, 1.2)] + [("g", [(a - .2, -.62), (a + .2, -.62), (a + .2, top), (a - .2, top)], .82, .25) for a, top in ((-.62, -.2), (0, .2), (.62, .62))],
    "laser": [("s", [(1.75, .3), (.9, .95), (-.9, .75), (-1.45, -.1), (-.8, -.8), (1.0, -.7)], 0, 1.0), ("d", [(1.5, .25), (.8, .75), (-.8, .57), (-1.2, -.08), (-.7, -.6), (.9, -.52)], .15, 1.1), ("g", [(1.2, .2), (.1, .36), (-.95, -.05), (.1, -.3)], .78, .25), ("w", [(.42, .08), (.12, .22), (-.18, .02), (.12, -.14)], .92, .15)],
    "sleepy": [("d", BOX, .1, 1.3), ("g", [(-1.0, .0), (1.0, .0), (.7, -.6), (-.7, -.6)], .75, .4), ("lid", [(-1.5, .0), (1.5, -.12), (1.35, 1.2), (-1.35, 1.2)], .45, 1.3)],
    "bars": [("s", [(a * 1.18, b * 1.22) for a, b in BOX], 0, 1.0), ("d", BOX, .15, 1.2)] + [("g", bar(0, b, w, .2), .78, .3) for b, w in ((.58, .5), (0, .9), (-.58, .5))],
    "camera": [("s", hexagon(1.5), -.1, 1.0), ("d", hexagon(1.25), .15, 1.1), ("g", hexagon(.95), .65, .4), ("d", hexagon(.5), .85, .2), ("w", [(.25, 0), (0, .3), (-.25, 0), (0, -.3)], .95, .2), ("lid", [(-1.4, .5), (1.4, .65), (1.0, 1.45), (-1.0, 1.4)], .5, 1.2)],
    "bubble": [("s", hexagon(1.5), -.1, 1.0), ("d", hexagon(1.25), .15, 1.1), ("g", hexagon(.62, .25, -.15), .78, .35), ("g", hexagon(.27, -.5, .5), .78, .35), ("w", hexagon(.16, .45, .1), .97, .15)],
    "facets": [("d", [(1.0, 1.35), (1.35, .3), (.7, -1.15), (-.5, -1.15), (-1.15, .0), (-.6, 1.2)], .1, 1.3)] + [("g", hexagon(.36, a, b), .75, .4) for a, b in ((.05, .05), (.1, .78), (.7, .42), (.65, -.32), (0, -.68), (-.6, -.32), (-.5, .45))],
    "drop": [("d", [(a * .95, b * 1.2) for a, b in BOX], .1, 1.3), ("g", [(0, .95), (.5, .05), (.5, -.45), (.2, -.8), (-.2, -.8), (-.5, -.45), (-.5, .05)], .75, .4), ("w", bar(-.2, -.4, .1, .18), .95, .15)],
    "clock": [("s", hexagon(1.45), -.1, 1.0), ("d", hexagon(1.25), .15, 1.1), ("g", hexagon(1.08), .75, .3), ("d", [(-.1, -.15), (.1, -.15), (.1, .75), (-.1, .75)], .92, .2), ("d", [(-.05, -.15), (.08, .05), (-.6, .38), (-.68, .2)], .92, .2)],
    "bolt": [("d", [(1.0, 1.3), (-.4, 1.3), (-1.15, -.35), (-.5, -.35), (-.75, -1.45), (1.3, .5), (.65, .5)], .1, 1.2), ("g", [(.6, 1.0), (-.2, 1.0), (-.7, -.08), (-.12, -.08), (-.38, -.95), (.7, .22), (.12, .22)], .75, .4)],
    "battery": [("s", [(a * 1.15, b * 1.2) for a, b in BOX], 0, 1.0), ("d", BOX, .15, 1.2), ("g", bar(0, 0, .75, .22), .78, .3)],
    "plug": [("s", [(a * 1.15, b * 1.2) for a, b in BOX], 0, 1.0), ("d", BOX, .15, 1.2), ("g", bar(-.45, .05, .2, .6), .78, .3), ("g", bar(.45, .05, .2, .6), .78, .3)],
    "shard": [("d", [(1.6, .35), (.5, .95), (-1.35, .15), (-.6, -.75), (.6, -.7)], .1, 1.3), ("g", [(1.3, .3), (.35, .6), (-1.05, .08), (-.2, -.42)], .75, .4), ("w", [(.6, .28), (.3, .4), (-.15, .1), (.1, .0)], .95, .15)],
    "gem": [("d", [(1.15, 0), (0, 1.5), (-1.15, 0), (0, -1.5)], .1, 1.2), ("g", [(.8, 0), (0, 1.1), (-.8, 0), (0, -1.1)], .7, .4), ("w", [(.3, .15), (0, .6), (-.3, .15), (0, -.1)], .9, .15)],
    "star": [("d", [(1.35, 0), (0, 1.35), (-1.35, 0), (0, -1.35)], .1, 1.2), ("g", [(1.1, 0), (.28, .28), (0, 1.1), (-.28, .28), (-1.1, 0), (-.28, -.28), (0, -1.1), (.28, -.28)], .72, .4)],
    "flame": [("d", [(1.75, 1.3), (1.1, -.5), (.3, -.95), (-.8, -.8), (-1.3, -.1), (-.5, .55)], .1, 1.3), ("g", [(1.4, 1.0), (.8, -.35), (.2, -.65), (-.6, -.5), (-.95, -.08), (-.1, .12), (.1, .5), (.5, .35)], .75, .4), ("w", [(.45, .05), (.3, -.3), (-.3, -.3), (-.1, -.05)], .95, .15)],
    "slot": [("s", BOX, 0, 1.2), ("d", bar(0, 0, .62, .85), .55, .5), ("g", bar(0, 0, .24, .68), .85, .25), ("lid", [(-1.4, .6), (1.4, .85), (1.2, 1.3), (-1.2, 1.2)], .4, 1.2)],
    "moon": [("d", [(1.45, .95), (1.25, -.6), (.2, -1.15), (-.9, -.7), (-1.3, .25), (-.6, .85)], .1, 1.3), ("g", [(1.15, .75), (1.05, -.3), (.3, -.85), (-.6, -.55), (-1.0, .15), (-.35, -.2), (.3, -.2), (.8, .2)], .75, .4)],
}


def draw_eye(kind, r, c, R, d, x, k=1, lid="p"):
    p = _at(c, R * k, d, x)
    keep, glowing = r.tag, False
    for m, pts, o, th in SHAPES[kind]:
        if m == "g" and not glowing: light(r, p(0, 0, .6), R * k, p(1, 0) - p(0, 0), d, r.shapes[-1]); glowing = r.tag
        r.tag = keep if m == "lid" else glowing or keep
        r.slab(lid if m == "lid" else m, [p(a, b, o) for a, b in pts], R * k * th)
    r.tag = glowing
    if kind == "battery" and x > 0: r.slab("g", [p(a, b, .78) for a, b in bar(0, 0, .22, .68)], R * k * .31)  # plus on one side, minus on the other
    r.tag = keep


def ribbon(r, m, pts, low, high, th):
    """A flat band through points (place, direction it looks in)."""
    r._sweep(m, [[p + Z * low - d * th, p + Z * low + d * th, p + Z * high + d * th, p + Z * high - d * th] for p, d in pts])


def visor(r, eyes, bulge=.55, h=.62, brow="s"):
    """One dark band over the whole face, with two sharp lights in it."""
    (a, R, da), (b, _, db) = sorted(eyes, key=lambda e: e[0].x); da, db = da.normalized(), db.normalized(); dm, so = (da + db).normalized(), V((1, 0, 0))
    pts = [(a - so * R - da * R * .75, (da - so).normalized()), (a + da * R * .25, da), ((a + b) / 2 + dm * R * bulge, dm), (b + db * R * .25, db), (b + so * R - db * R * .75, (db + so).normalized())]
    ribbon(r, "d", pts, -R * h * 1.35, R * h * 1.35, R * .42); band, keep = r.shapes[-1], r.tag; out = [(p + d * R * .3, d) for p, d in pts]
    for i, j in ((0, 1), (4, 3)):
        e, n = out[i], out[j]; m = (n[0].lerp(out[2][0], .55), (n[1] + dm).normalized())
        light(r, (e[0] + n[0] + m[0]) / 3 + Z * R * h * .15, R, n[1].cross(Z), n[1], band)
        r._sweep("g", [[p - Z * R * h * lo - d * R * .2, p - Z * R * h * lo + d * R * .2, p + Z * R * h * hi + d * R * .2, p + Z * R * h * hi - d * R * .2] for (p, d), lo, hi in ((e, .1, .95), (n, .6, .75), (m, .75, .0))])
    r.tag = keep; ribbon(r, brow, out, R * h * 1.15, R * h * 1.85, R * .5)


# Robot: its eye and how it is drawn. Robots that did not use r.eye also have: the size of the old light and of its
# pupil, where it looks (right side), and if needed the size of the new eye and how far it comes forward.
# look and move: another direction, and a step from the old place (both for the right side).
EYES = {
    "kettlebop": ("heat", {"k": .82, "look": (.36, 1, .5), "move": (.02, .06, .1)}),
    "snipsnap": ("camera", {}),
    "springhopper": ("facets", {}, (.22, .34, .46), (.08, .14, .2), (.8, 1, 0)),
    "rollalog": ("happy", {}),
    "binjamin": ("slit", {"k": 0.92, "brow": "s"}),
    "drainsnake": ("drop", {"k": 0.68}),
    "toastrich": ("camera", {"k": 0.82}),
    "bootsy": ("sleepy", {"k": 0.72}),
    "canfish": ("bubble", {}),
    "snailspring": ("sleepy", {"k": 0.85}),
    "paddlewick": ("visor", {"bulge": 1.45}),
    "tickadile": ("slit", {}),
    "coilbra": ("slit", {}),
    "drummonk": ("bars", {"k": 0.85}),
    "pendulowl": ("clock", {}, (.3, .16, .3), .13, (.2, 1, 0)),
    "wattapillar": ("bars", {"k": 0.78}),
    "eelectra": ("bolt", {"k": 1.0}),
    "voltoad": ("battery", {}),
    "ampaca": ("sleepy", {}),
    "chargehog": ("plug", {}),
    "lampguin": ("happy", {"k": 0.85}, (.36, .42, .42), (.12, .07, .15), (.4, 1, .1), .3, .3),
    "jellywatt": ("battery", {}, (.27, .18, .36), (.11, .06, .16), (.3, 1, 0)),
    "sharkjet": ("slit", {}),
    "cheetorque": ("visor", {"bulge": 1.15}),
    "rotorhawk": ("slit", {"brow": "d"}),
    "dunebuggle": ("camera", {}),
    "raybit": ("laser", {"k": .92, "look": (.62, 1, .22), "move": (.04, .04, .13)}),
    "photonray": ("shard", {}),
    "beamantis": ("facets", {"k": 0.72}, (.36, .4, .46), (.12, .08, .18), (.5, 1, 0)),
    "prismoth": ("gem", {}, (.3, .28, .4), (.1, .08, .16), (.5, 1, 0)),
    "krakenium": ("slit", {}),
    "plasmastodon": ("sleepy", {}),
    "cosmowhale": ("star", {}),
    "supernovix": ("flame", {}),
    "thunderam": ("bolt", {"k": 0.95}),
    "frostusk": ("shard", {}),
    "goldoink": ("slot", {}),
    "meteordillo": ("flame", {}),
    "bobbert": ("flame", {}),
    "tumbletread": ("camera", {}),
    "cuckoolegs": ("drop", {"k": 1.3}),
    "twirlina": ("moon", {}),
    "prickleplug": ("bolt", {}),
    "plowbert": ("bars", {}),
    "stingjet": ("shard", {}),
    "yetiblade": ("slit", {}),
    "moltmole": ("camera", {}),
    "glaciostag": ("gem", {}),
    "calderox": ("heat", {}),
    "reactosaur": ("slit", {"brow": "s"}),
    "novawyrm": ("flame", {}),
    "glimmerbat": ("moon", {}, (.34, .28, .34), (.12, .06, .2), (.35, 1, 0)),
}
# Eyebrows of the old eyes (the size of the box): the new eyes have their own
BROWS = {(.6, .22, .13), (.5, .22, .16), (.5, .42, .08), (.42, .3, .1), (.42, .3, .09), (.95, .45, .24)}


def fitted(name, design):
    """The same design with the new eyes."""
    kind, how, *own = EYES[name]; how = dict(how); look, move = how.pop("look", None), V(how.pop("move", (0, 0, 0)))

    def make(r):
        found, ball, box, eye = [], r.ball, r.box, r.eye; done = getattr(r, "eye_done", lambda n, b: None)  # remake.py: one eye is drawn

        def draw(m, c, q, *a, **k):
            size = tuple(q) if isinstance(q, (tuple, list)) else q
            if own and size == own[0]:
                way = V((own[2][0] * (1 if c[0] > 0 else -1), own[2][1], own[2][2])); more = own[3:]
                found.append((V(c) + way * (more[1] if more else 0), more[0] if more else (max(q) + sorted(q)[1]) * .45, way, r.tag))
            elif not (own and m == "d" and size == own[1]):
                ball(m, c, q, *a, **k)

        r.eye = lambda c, q, d=(0, 1, 0), pupil=True, sq=1: found.append((V(c), q, V(d), r.tag))
        r.ball, r.box = draw, lambda m, c, q, *a, **k: None if tuple(q) in BROWS else box(m, c, q, *a, **k)
        design(r)
        r.ball, r.box, r.eye, tag = ball, box, eye, r.tag
        assert found, f"{name} has no eyes"
        if kind == "visor":
            n, b = len(r.shapes), len(getattr(r, "blinks", [])); r.tag = found[0][3]; visor(r, [f[:3] for f in found], **how); found = []; done(n, b)
        for c, q, d, part in found:
            n, b = len(r.shapes), len(getattr(r, "blinks", []))
            r.tag, x = part or "eyes", 1 if c.x > 0 else -1
            c = c + V((move.x * x, move.y, move.z)); d = V((look[0] * x, look[1], look[2])) if look else d
            if kind == "slit": slit(r, c, q, d, x, **how)
            else: draw_eye(kind, r, c, q, d, x, **how)
            done(n, b)
        r.tag = tag
    return make
