"""How each robot moves: which shapes form a moving part, and what that part does.

Coordinates are those of designs.py (forward +Y, right +X, up +Z). A part is picked by
the place of its shapes. t runs from 0 to 1 over one loop, and every motion must loop."""
from math import cos, hypot, pi, radians, sin, sqrt

from mathutils import Matrix, Vector as V

X, Y, Z = V((1, 0, 0)), V((0, 1, 0)), V((0, 0, 1))


def S(t, n=1, ph=0):
    """Sine with n waves per loop; ph is a part of a wave."""
    return sin(2 * pi * (n * t + ph))


def up(v):
    return max(0, v)


def mv(rot=(), off=(0, 0, 0)):
    """rot: list of (axis, degrees)."""
    m = Matrix.Translation(V(off))
    for ax, a in rot:
        m = m @ Matrix.Rotation(radians(a), 4, ax)
    return m


class Moves:
    """kind: shown on the live page. secs: length of a loop. go: studs the floor passes by per loop (x, y)."""

    def __init__(self, kind, secs, go=(0, 0)):
        self.kind, self.secs, self.go = kind, secs, go
        self.parts = {"body": (None, None, V((0, 0, 0)), lambda t: mv())}
        self.standing = ()   # parts that must touch the ground: the body's height follows from them
        self.sliding = set()  # parts meant to slide in and out of what they are joined to
        self.steps = {}      # leg: its path
        self.stretched = 0   # how far a leg was too short
        self._height, self._cache = {}, {}

    def body(self, fn, pivot=(0, 0, 0), parent=None):
        self.parts["body"] = (None, parent, V(pivot), fn)

    def add(self, name, pick, pivot, fn, parent="body"):
        """parent=None: stays with the ground. pick=None: only carries other parts."""
        self.parts[name] = (pick, parent, V(pivot), fn)

    def assign(self, shapes):
        """Decides which part every shape belongs to."""
        for s in shapes:
            s.measure()
            s.part = next((n for n, (pick, *_) in self.parts.items() if pick and pick(s)), "body")
        empty = [n for n, (pick, *_) in self.parts.items() if pick and all(s.part != n for s in shapes)]
        if empty:
            raise ValueError(f"no shapes in {empty}")
        self._feet = {n: [v.co.copy() for s in shapes if s.part == n for v in s.verts] for n in self.standing}
        self._ground = min(s.lo.z for s in shapes)
        self._height, self._cache = {}, {}

    def world(self, name, t):
        """Where a part is at time t, as a movement from its place in the design."""
        t = round(t, 6)
        if self.standing and t not in self._height:
            self._height[t] = 0
            self._height[t] = self._ground - min((self.world(n, t) @ p).z for n, ps in self._feet.items() for p in ps)
            self._cache = {}
        if (name, t) not in self._cache:
            _, parent, pivot, fn = self.parts[name]
            w = Matrix.Translation(pivot) @ fn(t) @ Matrix.Translation(-pivot)
            if parent:
                w = self.world(parent, t) @ w
            if name == "body" and self.standing:
                w = Matrix.Translation((0, 0, self._height[t])) @ w
            self._cache[name, t] = w
        return self._cache[name, t]

    def flat(self, name, pick, ankle, parent):
        """A foot that stays level however its leg turns."""
        self.add(name, pick, ankle, lambda t: self.world(parent, t).to_3x3().inverted().to_4x4(), parent)

    def leg(self, name, upper, lower, hip, knee, foot, path, bend=None, sole=None):
        """A leg with a hip on the body and a knee. path(t): how far the foot is from its place.
        bend: which way the knee points, for legs that are straight in the design."""
        hip, knee, foot = V(hip), V(knee), V(foot)
        bend = V(bend) if bend else knee - hip
        # Only the part across the leg: otherwise the knee flips when the leg swings past the bend
        rest = (foot - hip).normalized()
        bend = (bend - rest * bend.dot(rest)).normalized()
        a, b = (knee - hip).length, (foot - knee).length
        self.steps[name] = path

        def frame(along, across):
            x = along.normalized()
            z = (across - x * across.dot(x)).normalized()
            return Matrix((x, z.cross(x), z)).transposed()

        normal = (foot - hip).cross(bend)

        def solve(t):
            want = self.world("body", t).inverted() @ (foot + V(path(t)))
            way = want - hip
            d = way.length
            most = (a + b) * .998
            self.stretched = max(self.stretched, d - most)
            d = max(min(d, most), abs(a - b) * 1.002)
            u = way.normalized()
            out = (bend - u * bend.dot(u)).normalized()
            q = (a * a - b * b + d * d) / (2 * d)
            k = hip + u * q + out * sqrt(max(0, a * a - q * q))
            n = u.cross(out)
            one = frame(k - hip, n) @ frame(knee - hip, normal).transposed()
            two = frame(hip + u * d - k, n) @ frame(foot - knee, normal).transposed()
            return one, two

        self.add(name, upper, hip, lambda t: solve(t)[0].to_4x4())
        self.add(name + "_low", lower, knee, lambda t: (solve(t)[0].transposed() @ solve(t)[1]).to_4x4(), name)
        if sole:
            self.flat(name + "_foot", sole, foot, name + "_low")


def step(t, ph=0, duty=.5):
    """One step: (1 = fully forward, -1 = fully back; 0 to 1 = height in the air)."""
    u = (t + ph) % 1
    if u < duty:
        return 1 - 2 * u / duty, 0
    v = (u - duty) / (1 - duty)
    return -cos(pi * v), sin(pi * v)


def path(reach, lift, ph=0, duty=.5, way=(0, 1, 0)):
    def f(t):
        far, high = step(t, ph, duty)
        return V(way) * reach * far + V((0, 0, lift * high))
    return f


def spin(ax, turns):
    f = lambda t: mv([(ax, 360 * turns * t)])
    f.spins = True
    return f


def side(p, s):
    return p.c.x * s > 0


# ---------------------------------------------------------------- Walk
def kettlebop(r):
    m = Moves("Walk", 1.5, (0, 1.5))
    # Leans away from the leg that steps, round and round
    m.body(lambda t: mv([(V((sin(2 * pi * t + 1.05), -cos(2 * pi * t + 1.05), 0)), 5)]), (0, 0, .9))
    for i, a in enumerate((90, 210, 330)):
        x, y = cos(radians(a)), sin(radians(a))
        near = lambda p, x=x, y=y: p.c.x * x + p.c.y * y > .4
        m.add(f"leg{i}", lambda p, near=near: p.c.z < .62 and p.hi.z > .5 and near(p), (x * .7, y * .7, .95), lambda t, i=i: mv([(X, 22 * step(t, 1 - i / 3, 2 / 3)[0])]))
        m.flat(f"foot{i}", lambda p, near=near: p.c.z < .3 and near(p), (x * 1.02, y * 1.02, .1), f"leg{i}")
    m.standing = ("foot0", "foot1", "foot2")
    return m


def binjamin(r):
    m = Moves("Walk", 1.2, (0, 2.2))
    m.body(lambda t: mv([(Y, 8 * S(t))]), (0, 0, 1.2))
    m.add("lid", lambda p: p.c.z > 4.7, (0, -1.3, 4.3), lambda t: mv([(X, 4 + 4 * S(t, 2))]))
    for s in (-1, 1):
        ph = 0 if s > 0 else .5
        m.add(f"leg{s}", lambda p, s=s: side(p, s) and p.hi.z < 1.4 and p.c.z > .5 and .3 < abs(p.c.x) < .6, (s * .42, 0, 1.25), lambda t, ph=ph: mv([(X, 27 * step(t, ph)[0])]))
        m.flat(f"foot{s}", lambda p, s=s: side(p, s) and p.c.z < .3, (s * .42, 0, .3), f"leg{s}")
        m.add(f"arm{s}", lambda p, s=s: side(p, s) and abs(p.c.x) > 1.3 and p.c.z < 3.5, (s * 1.15, 0, 3.6), lambda t, ph=ph: mv([(X, -24 * step(t, ph)[0])]))
    m.standing = ("foot-1", "foot1")
    return m


def cuckoolegs(r):
    m = Moves("Walk", 1.1, (0, 2.8))
    m.body(lambda t: mv([(Y, 3 * S(t)), (X, 2 * S(t, 2))], (0, 0, -.08 + .1 * S(t, 2, -.1))), (0, 0, 2.6))
    for s in (-1, 1):
        on = lambda p, s=s: side(p, s) and abs(p.c.x) > .4
        m.leg(f"leg{s}", lambda p, on=on: on(p) and p.c.z < 2.1 and p.hi.z > 1.55 and p.lo.z > 1, lambda p, on=on: on(p) and p.c.z < 1.1 and p.hi.z > .5,
              (s * .65, 0, 2.6), (s * .65, -.95, 1.45), (s * .65, 0, .15), path(.7, .55, 0 if s > 0 else .5), sole=lambda p, on=on: on(p) and p.c.z < .3)
    m.add("weights", lambda p: abs(p.c.x) < .3 and p.c.z < 2.4, (0, .1, 2.6), lambda t: mv([(Y, 10 * S(t, 1, .1))]))
    m.add("bird", lambda p: p.c.y > 1.4 and p.c.z > 4.9, (0, 1, 5.2), lambda t: mv([], (0, -.3 + .3 * S(t, 1), 0)))
    m.sliding = {"bird"}
    m.add("key", lambda p: p.c.z > 6.5 and p.m == "w", (0, 0, 6.4), spin(Z, 1))
    return m


def yetiblade(r):
    m = Moves("Walk", 1.8, (0, 3.4))
    m.body(lambda t: mv([(Y, 6 * S(t)), (Z, 3 * S(t, 1, .25))]), (0, 0, 2.3))
    m.add("chest", lambda p: p.m == "w" and abs(p.c.x) < 1.62 and p.c.y > .7 and p.c.z > 3, (0, 0, 4), lambda t: mv())
    for s in (-1, 1):
        ph = 0 if s > 0 else .5
        c, d = V((s * 1.45, -1.55, 5.5)), V((s * .45, -.75, .35)).normalized()
        m.add(f"fan{s}", lambda p, s=s: side(p, s) and p.m == "w" and p.c.y < -.9 and p.c.z > 4.2, c, spin(d, 3))
        m.add(f"leg{s}", lambda p, s=s: side(p, s) and abs(p.c.x) < 1.75 and .8 < p.c.z < 1.7, (s * .95, -.4, 2.3), lambda t, ph=ph: mv([(X, 23 * step(t, ph)[0])]))
        m.flat(f"foot{s}", lambda p, s=s: side(p, s) and abs(p.c.x) < 1.75 and p.c.z < .5, (s * .95, -.5, .4), f"leg{s}")
        m.add(f"arm{s}", lambda p, s=s: side(p, s) and abs(p.c.x) > 1.3 and p.c.z < 5.1 and p.c.y > -1.1, (s * 2.4, .3, 4.6), lambda t, ph=ph: mv([(X, 12 - 15 * step(t, ph)[0])]))
    m.standing = ("foot-1", "foot1")
    return m


def calderox(r):
    m = Moves("Walk", 2.2, (0, 2.4))
    m.body(lambda t: mv([(Y, 5 * S(t))]), (0, 0, 2.4))
    for s in (-1, 1):
        ph = 0 if s > 0 else .5
        m.add(f"leg{s}", lambda p, s=s: side(p, s) and p.c.z < 1.9 and abs(p.c.x) < 2.3, (s * 1.35, 0, 2.3), lambda t, ph=ph: mv([(X, 15 * step(t, ph)[0])]))
        m.add(f"fist{s}", lambda p, s=s: side(p, s) and abs(p.c.x) > 2.9 and p.c.z < 5.3, (s * 4.1, .6, 3.4), lambda t, ph=ph: mv([], (0, -1.0 * step(t, ph)[0], .4 * step(t, ph + .5)[1])))
    m.standing = ("leg-1", "leg1")
    m.add("sparks", lambda p: p.m == "g" and p.c.z > 7.6, (0, 0, 7.3), lambda t: mv([(Z, 14 * S(t, 1))], (0, 0, .15 * S(t, 2))))
    return m


def glaciostag(r):
    m = Moves("Walk", 1.6, (0, 4.4))
    m.body(lambda t: mv([(X, 1.5 * S(t, 2))], (0, 0, -.42 + .1 * S(t, 2, .1))), (0, 0, 4.5))
    for s in (-1, 1):
        for y, n in ((1.5, "front"), (-1.9, "back")):
            on = lambda p, s=s, y=y: side(p, s) and abs(p.c.x) > .3 and p.c.z < 3.9 and (p.c.y - .1) * y > 0
            m.leg(f"{n}{s}", lambda p, on=on: on(p) and p.c.z > 1.9, lambda p, on=on: on(p) and p.c.z < 1.9 and p.m in "sg",
                  (s * .85, y, 4.5), (s * .95, y + .05, 2.1), (s * .95, y, .3), path(1.1, .8, 0 if (s > 0) == (y > 0) else .5), (0, 1 if y > 0 else -1, 0), lambda p, on=on: on(p) and p.c.z < 1.4)
    m.add("head", lambda p: p.c.z > 6.4 and p.c.y > 1.7, (0, 2.3, 6.5), lambda t: mv([(X, 4 * S(t, 2, .2))]))
    return m


# ---------------------------------------------------------------- Crawl: many legs
def snipsnap(r):
    m = Moves("Crawl", .9, (1.6, 0))
    m.body(lambda t: mv([(Y, 2 * S(t, 2))], (0, 0, .05 * S(t, 2))), (0, 0, 1.4))
    for s in (-1, 1):
        m.add(f"claw{s}", lambda p, s=s: side(p, s) and ((p.c.y > 1.6 and abs(p.c.x) > 1.3) or (p.c.y > 1.2 and 1.3 < abs(p.c.x) < 2.5)), (s * 1.4, .8, 1.4), lambda t, s=s: mv([(Z, s * 5 * S(t, 1)), (X, 6 + 6 * S(t, 1, .25 * s))]))
        for i, a in enumerate((25, -5, -35)):
            cx, cy = cos(radians(a)) * s, sin(radians(a))
            hip, knee, foot = V((cx * 1.6, cy * 1.1, 1.3)), V((cx * 2.9, cy * 2.9, 1.9)), V((cx * 3.55, cy * 3.6, 0))
            m.leg(f"leg{s}{i}", lambda p, h=hip, k=knee: (p.c - (h + k) / 2).length < .25 or (p.c - k).length < .1, lambda p, f=foot, k=knee: (p.c - (f + k) / 2).length < .25,
                  hip, knee, foot, path(.4, .6, ((i + (s > 0)) % 2) / 2, way=(1, 0, 0)))
    return m


def stingjet(r):
    m = Moves("Crawl", .9, (0, 2.0))
    m.body(lambda t: mv([(Z, 1.5 * S(t, 1))], (0, 0, .05 * S(t, 2))))
    j, d = V((0, -1.1, 6.1)), V((0, 1, -.22)).normalized()
    m.add("turbine", lambda p: p.m == "w", j, spin(d, 2), "tail")
    m.add("tail", lambda p: abs(p.c.x) < 1 and (p.c.y < -2.2 or p.c.z > 3.2), (0, -2.1, 1.9), lambda t: mv([(X, 4 * S(t, 1)), (Z, 5 * S(t, 1, .25))]))
    for s in (-1, 1):
        m.add(f"claw{s}", lambda p, s=s: side(p, s) and p.c.y > 1.85 and 1.2 < abs(p.c.x) < 3.3 and p.hi.z < 2.3, (s * 1.3, 1.6, 1.6), lambda t, s=s: mv([(Z, s * 6 * S(t, 1)), (X, 4 + 4 * S(t, 1, .25 * s))]))
        for i in range(4):
            y, f = 1.3 - i * .85, .5 - i * .42
            hip, knee, foot = V((s * 1.1, y, 1.5)), V((s * 3.2, y + f * 1.4, 1.6)), V((s * 3.7, y + f * 1.9, 0))
            m.leg(f"leg{s}{i}", lambda p, a=hip, k=knee: hypot(p.c.x - (a.x + k.x) / 2, p.c.y - (a.y + k.y) / 2) < .25 and p.c.z > 1.5, lambda p, f=foot, k=knee: (p.c - (f + k) / 2).length < .25,
                  hip, knee, foot, path(.5, .7, ((i + (s > 0)) % 2) / 2))
    return m


def beamantis(r):
    m = Moves("Crawl", 1.6, (0, 2.8))
    m.body(lambda t: mv([(Y, 2 * S(t, 1)), (X, 1.5 * S(t, 2))], (0, 0, .08 * S(t, 2))), (0, 0, 3.1))
    for s in (-1, 1):
        m.add(f"arm{s}", lambda p, s=s: p.tag != "eyes" and side(p, s) and abs(p.c.x) > 1.1 and 4.3 < p.c.z < 7.6 and p.c.y > 1.9, (s * .5, 1.8, 5.7), lambda t, s=s: mv([(X, 9 * S(t, 1, .25 * s)), (Z, s * 4 * S(t, 2))]))
        for y, fy, n in ((.2, 2.4, "front"), (-1.3, -3.6, "back")):
            hip, knee, foot = V((s * .55, y, 3.1)), V((s * 2.0, (y + fy) / 2, 4.1)), V((s * 3.3, fy, 0))
            m.leg(f"{n}{s}", lambda p, a=hip, k=knee: p.m != "g" and ((p.c - (a + k) / 2).length < .25 or (p.c - k).length < .1), lambda p, f=foot, k=knee: (p.c - (f + k) / 2).length < .25,
                  hip, knee, foot, path(.7, .9, 0 if (s > 0) == (y > 0) else .5))
    return m


# ---------------------------------------------------------------- Roll
def bolts(r, c, R, q, ax=X, n=5, m="w"):
    """Round bolts, so a turning wheel can be seen to turn."""
    ax, u, v = r.basis(ax)
    for i in range(n):
        a = 2 * pi * i / n
        r.gem(m, V(c) + (u * cos(a) + v * sin(a)) * R, q * 1.3, q * 2, ax)


def rollalog(r):
    m = Moves("Roll", 3.0, (0, 2 * pi * .9 * 2))
    m.body(lambda t: mv([(X, 1.2 * S(t, 2)), (Y, 1.2 * S(t, 3))], (0, 0, .04 * S(t, 5))), (0, 0, 1.0))
    m.add("axles", lambda p: p.m == "s" and abs(p.c.x) < .1 and p.c.z < 1.1 and p.hi.x - p.lo.x > 2, (0, 0, 0), lambda t: mv(), None)
    for s in (-1, 1):
        for y, q in ((1.5, .6), (-1.5, .9)):
            bolts(r, (s * 1.5, y, q), q * .75, q * .1)
            m.add(f"wheel{s}{y}", lambda p, s=s, y=y: side(p, s) and abs(p.c.x) > 1.2 and p.c.z < 1.75 and p.c.y * y > 0 and p.hi.z < 1.95 and abs(p.c.y - y) < .95, (s * 1.2, y, q), spin(X, -2 if y < 0 else -3), None)
    return m


def tumbletread(r):
    m = Moves("Roll", 2.4, (0, 2 * pi * 1.8))
    bolts(r, (-.47, 0, 1.8), .55, .1); bolts(r, (.47, 0, 1.8), .55, .1)
    m.add("lean", None, (0, 0, 0), lambda t: mv([(Y, 5 * S(t, 1))]), None)
    m.body(lambda t: mv([(X, 3 * S(t, 2))]), (0, 0, 1.8), "lean")
    m.add("wheel", lambda p: abs(p.c.x) < .6 and p.c.z < 3.65, (0, 0, 1.8), spin(X, -1), "lean")
    for s in (-1, 1):
        m.add(f"arm{s}", lambda p, s=s: side(p, s) and abs(p.c.x) > 1.2 and p.c.z > 3.7, (s, 0, 4.2), lambda t, s=s: mv([(Y, -16 * S(t, 1) - s * 6), (X, 10 * S(t, 2))]))
    return m


def plowbert(r):
    m = Moves("Roll", 2.0, (0, 4.4))
    m.body(lambda t: mv([(X, .9 * S(t, 3))], (0, 0, .04 * S(t, 7))))
    for s in (-1, 1):
        for y in (-1, 1):
            bolts(r, (s * 2.2, y * 1.65, .78), .5, .08)
            m.add(f"wheel{s}{y}", lambda p, s=s, y=y: side(p, s) and abs(p.c.x) > 1.7 and abs(p.c.y - y * 1.65) < .6 and .1 < p.c.z < 1.45 and p.m in "pws" and p.c.x * s < 2.3 and p.hi.y - p.lo.y < 2, (s * 1.75, y * 1.65, .78), spin(X, -1), None)
    pads = lambda p: p.m == "d" and abs(abs(p.c.x) - 1.75) < .1 and p.c.y < 2
    m.add("tread_low", lambda p: pads(p) and p.c.z < .5, (0, 0, 0), lambda t: mv([], (0, -.55 * ((8 * t) % 1), 0)), None)
    m.add("tread_top", lambda p: pads(p) and p.c.z > 1, (0, 0, 0), lambda t: mv([], (0, .55 * ((8 * t) % 1), 0)), None)
    return m


def moltmole(r):
    m = Moves("Roll", 1.6, (0, 2 * pi * .34 * 2))
    b, d = V((0, 1.3, 2.9)), V((0, cos(radians(10)), sin(radians(10))))
    _, u, v = r.basis(d)
    r.tube("s", [b + d * (.7 + 2.4 * i / 30) + (u * cos(i * .75) + v * sin(i * .75)) * (.98 - .84 * i / 30) for i in range(31)], .12, 6)
    m.body(lambda t: mv([(Z, 1 * S(t, 3))], (0, .04 * S(t, 5), .03 + .03 * S(t, 4))))
    m.add("drill", lambda p: p.c.y > 1.6 and abs(p.c.x) < .3 and p.c.z < 4, b, spin(d, 2))
    for s in (-1, 1):
        for i, y in enumerate((.9, -1.5)):
            for k, (dy, z) in enumerate(((-.8, .34), (.8, .34), (0, 1.4))):
                w = V((s * 1.75, y + dy, z))
                bolts(r, w + V((s * .39, 0, 0)), .23, .06, n=3)
                m.add(f"wheel{s}{i}{k}", lambda p, w=w: p.m != "s" and hypot(p.c.y - w.y, p.c.z - w.z) < .3 and abs(p.c.x - w.x) < .45 and p.hi.y - p.lo.y < .75, w, spin(X, -2))
        m.add(f"claw{s}", lambda p, s=s: side(p, s) and abs(p.c.x) > 1.6 and 1.75 < p.c.z < 2.7 and p.c.y > .8, (s * 1.4, .7, 2.5), lambda t, s=s: mv([(X, 20 * S(t, 1, .25 * s)), (Z, s * 8 * S(t, 1, .25 * s + .25))]))
    return m


# ---------------------------------------------------------------- Slither
def snailspring(r):
    m = Moves("Slither", 2.0, (0, 1.2))
    m.body(lambda t: mv([(Z, 5 * S(t))]), (0, -.3, 0))
    m.add("key", lambda p: p.m == "w" and p.c.z > 3.8, (0, -.45, 3.8), spin(Z, 1), "shell")
    m.add("shell", lambda p: p.c.z > 1.2 and p.c.y < 1.2, (0, -.45, .7), lambda t: mv([(X, -5 * S(t, 1, .1)), (Y, 4 * S(t, 1, .2))]))
    m.add("head", lambda p: p.c.y > 1.3 and p.c.z > .9, (0, 1.5, .6), lambda t: mv([(X, -6 * S(t)), (Z, -13 * S(t, 1, -.08))]))
    m.add("tail", lambda p: p.c.y < -2.2 and p.c.z < 1, (0, -1.9, .4), lambda t: mv([(Z, 14 * S(t, 1, -.2))]))
    return m


def wattapillar(r):
    m = Moves("Slither", 1.5, (0, 1.6))
    wave = lambda i: lambda t: mv([(X, -4 * S(t, 1, -i * .15 + .25))], (0, .05 * S(t, 1, -i * .15 + .25), .16 + .16 * S(t, 1, -i * .15)))
    m.body(wave(2.8), (0, .5, 1.4))
    for i, (lo, hi, y) in enumerate(((-9, -2.75, -3.6), (-2.75, -1.05, -1.9), (-1.05, .62, -.2))):
        m.add(f"seg{i}", lambda p, lo=lo, hi=hi: lo <= p.c.y < hi and p.c.z < 2.6, (0, y, 1.4), wave(i), None)
    m.add("head", lambda p: p.c.z > 2.6 and p.c.y > 2.3, (0, 2.3, 3.2), lambda t: mv([(X, 8 * S(t, 1)), (Z, 8 * S(t, 1, .25))]))
    return m


# ---------------------------------------------------------------- Hop
def jump(height, a=.28, b=.78):
    """Crouch, fly from a to b, land. Returns height and crouch."""
    def f(t):
        if a < t < b:
            q = (t - a) / (b - a)
            return 4 * height * q * (1 - q), 0
        q = t / a if t <= a else (1 - t) / (1 - b)
        return 0, sin(pi * q) if t <= a else .6 * sin(pi * q)
    return f


def springhopper(r):
    m = Moves("Hop", 1.3, (0, 5.0))
    high = 2.2
    j = jump(high)
    air = lambda t: j(t)[0] / high
    m.body(lambda t: mv([(X, 8 * air(t) - 4 * j(t)[1])], (0, 0, j(t)[0] - .5 * j(t)[1])), (0, -.3, 2.3))
    # The long legs push off and trail behind; the short ones tuck in
    back = lambda t: V((0, -1.2 * air(t), max(0, j(t)[0] - 1.1 * air(t) ** .5)))
    front = lambda t: V((0, -.3 * air(t), j(t)[0] * 1.12))
    for s in (-1, 1):
        hind = lambda p, s=s: side(p, s) and abs(p.c.x) > .85 and p.c.y < .3
        m.leg(f"hind{s}", lambda p, on=hind: on(p) and (p.m == "p" or p.m == "s" and p.lo.z > 4), lambda p, on=hind: on(p) and p.c.z > .5,
              (s * .98, -.3, 2.3), (s * 1.8, -2.1, 4.75), (s * 1.9, -1.9, .25), back, sole=lambda p, on=hind: on(p) and p.c.z < .5)
        for i, y in enumerate((1.6, .95)):
            hip, knee, foot = V((s * .4, y, 2.35)), V((s * 1.15, y + .15, 1.75)), V((s * 1.35, y + .25, 0))
            m.leg(f"front{s}{i}", lambda p, a=hip, k=knee: p.m == "s" and ((p.c - (a + k) / 2).length < .2 or (p.c - k).length < .1), lambda p, f=foot, k=knee: p.m == "s" and (p.c - (f + k) / 2).length < .2, hip, knee, foot, front)
    m.add("key", lambda p: p.m == "w" and abs(p.c.x) < .3 and 3 <= p.c.z, (0, .55, 3.0), spin(Z, 1))
    return m


def prickleplug(r):
    m = Moves("Hop", 1.1, (0, 1.6))
    j = jump(.8, .3, .75)
    air = lambda t: j(t)[0] / .8
    m.body(lambda t: mv([], (0, 0, j(t)[0])))
    # The cactus bends in its pot and throws its arms out, away from the trunk
    m.add("cactus", lambda p: p.c.z > 2 and abs(p.c.x) < 1.1, (0, 0, 1.95), lambda t: mv([(X, 4 * j(t)[1] - 5 * air(t))]))
    for s in (-1, 1):
        m.add(f"arm{s}", lambda p, s=s: side(p, s) and abs(p.c.x) > 1.1 and p.c.z > 2.4, (s * .7, 0, 3.0 if s < 0 else 3.75), lambda t, s=s: mv([(Y, s * 15 * air(t))]), "cactus")
    return m


# ---------------------------------------------------------------- Fly
def prismoth(r):
    m = Moves("Fly", 1.0)
    # Every wing beat pushes it up
    m.body(lambda t: mv([(X, 5 * S(t, 1, .2))], (0, 0, 1.5 + .35 * S(t, 1, -.05))), (0, 0, 4))
    for s in (-1, 1):
        for n, top, a, ph in (("top", 1, 38, .25), ("low", 0, 28, .13)):
            m.add(f"{n}{s}", lambda p, s=s, top=top: side(p, s) and abs(p.c.x) > .95 and p.c.y < -.3 and (p.c.z > 4.55) == bool(top), (s * .5, -.3, 4.5), lambda t, s=s, a=a, ph=ph: mv([(Z, -s * (8 + a * S(t, 1, ph)))]))
    return m


def novawyrm(r):
    m = Moves("Fly", 2.4)
    joint = lambda i: r.path[i]
    tagged = lambda tag: lambda p: p.tag == tag
    m.body(lambda t: mv([(X, 2.5 * S(t, 1, .2))], (0, 0, .45 - .45 * S(t, 1, .2))), (0, 0, 7))
    m.add("star", tagged("star"), (0, 0, 3.8), spin(Z, 1))
    # A wave runs down the body, from the chest to the tip of the tail
    for k in range(7, -1, -1):
        m.add(f"tail{k}", tagged(f"tail{k}"), joint(4 * k + 4), lambda t, k=k: mv([(Z, 5 * S(t, 1, (k - 7) * .1))]), f"tail{k + 1}" if k < 7 else "body")
    # The head looks round, nods and opens its mouth
    m.add("neck", tagged("neck"), joint(34), lambda t: mv([(Z, 13 * S(t, 1)), (X, 5 * S(t, 1, .3))]))
    m.add("head", tagged("head"), joint(35), lambda t: mv([(Z, 15 * S(t, 1, -.08)), (X, 4 + 9 * S(t, 2, .1)), (Y, 6 * S(t, 1, .2))]), "neck")
    m.add("jaw", tagged("jaw"), (0, 3.0, 8.15), lambda t: mv([(X, -11 * up(S(t, 1, -.1)))]), "head")
    m.sliding = {"jaw"}  # the mouth opens
    for s in (-1, 1):
        m.add(f"wing{s}", tagged(f"wing{s}"), (s * .4, .3, 7.6), lambda t, s=s: mv([(Y, s * (-9 + 20 * S(t, 1, .25)))]))
        m.add(f"claw{s}", tagged(f"claw{s}"), (s * .35, 1.0, 7.5), lambda t, s=s: mv([(X, 12 * S(t, 1, .25 * s))]))
    return m


# ---------------------------------------------------------------- Swim
def paddlewick(r):
    m = Moves("Swim", 2.0, (0, 5.0))
    m.body(lambda t: mv([(X, 3 * S(t, 1)), (Y, 3 * S(t, 1, .25))], (0, 0, .16 + .06 * S(t, 2))), (0, 0, 1.2))
    m.add("wheels", lambda p: abs(p.c.x) > .85 and p.c.z < 2.5 and p.m in "sgw", (0, -.1, 1.3), spin(X, -1))
    m.add("key", lambda p: p.m == "s" and p.c.y < -1.4 and p.c.z > 1.85, (0, -1.75, 1.9), spin(Z, 1))
    m.add("head", lambda p: p.c.y > 1.2 and p.c.z > 3, (0, 1.5, 2.9), lambda t: mv([(X, -6 * S(t, 2))], (0, .12 * S(t, 2), 0)))
    return m


def bobbert(r):
    m = Moves("Swim", 2.2, (0, 2.5))
    k = 13
    m.body(lambda t: mv([(Y, k * S(t, 1)), (X, k * .6 * S(t, 1, .25))], (radians(k) * 1.8 * S(t, 1), -radians(k * .6) * 1.8 * S(t, 1, .25), 0)), (0, 0, 1.8))
    return m


def jellywatt(r):
    m = Moves("Swim", 2.0)
    m.body(lambda t: mv([(Y, 3 * S(t, 1, .3))], (0, 0, .5 + .5 * S(t, 1))), (0, 0, 4))
    m.add("plug", lambda p: abs(p.c.x) < .4 and p.c.y > 2.1 and p.c.z < 3.5, (0, 2.2, 3.9), lambda t: mv([(X, 14 * S(t, 1, -.2))]))
    for i in range(8):
        a = 2 * pi * i / 8 + pi / 8
        x, y = cos(a), sin(a)
        m.add(f"arm{i}", lambda p, x=x, y=y: hypot(p.c.x, p.c.y) > 1.4 and p.c.z < 3.5 and (p.c.x * x + p.c.y * y) / hypot(p.c.x, p.c.y) > .93, (x * 1.8, y * 1.8, 4.0), lambda t, x=x, y=y, i=i: mv([(V((-y, x, 0)), -(6 + 17 * S(t, 1, -.3 + .03 * (i % 2))))]))
    return m


# ---------------------------------------------------------------- Spin
def twirlina(r):
    m = Moves("Spin", 2.0)
    m.add("dancer", lambda p: p.c.z > 1.85, (0, 0, 0), lambda t: mv([(Z, 360 * t)], (0, 0, .08 + .08 * S(t, 2))))
    m.add("key", lambda p: p.m == "g" and p.c.x > 1.6 and p.c.z < 1.6, (1.6, 0, .95), spin(X, 1))
    return m


def astrolarch(r):
    m = Moves("Spin", 6.0)
    c = V((0, 0, 4.8))
    m.body(lambda t: mv([(Y, 1.5 * S(t, 1))], (0, 0, .15 + .15 * S(t, 2))), (0, 0, 4.8))
    m.add("star", lambda p: p.m == "g" and (p.c - c).length < 1.5, c, spin(Z, 1))
    a, b = radians(20), radians(60)
    near = lambda p, R: abs((p.c - c).length - R) < .25
    m.add("orbit1", lambda p: p.m in ("#e2553f", "#4f9bd9", "#59b36a") or (p.m == "s" and (near(p, 5.2) or ((p.c - c).length < .2 and p.hi.x - p.lo.x > 9))), c, spin(V((0, -sin(a), cos(a))), 1))
    m.add("orbit2", lambda p: p.m in ("#f08a24", "#b56bff") or (p.m == "s" and (p.c - c).length < .2 and p.hi.y - p.lo.y > 7), c, spin(V((sin(b), 0, cos(b))), -1))
    for s in (-1, 1):
        m.add(f"arm{s}", lambda p, s=s: side(p, s) and 1.8 < abs(p.c.x) < 3.4 and p.c.y > .9 and 3.9 < p.c.z < 6, (s * 2.2, .7, 4.6), lambda t, s=s: mv([(X, 7 * S(t, 2, .25 * s))]))
    return m


# ---------------------------------------------------------------- Scrap, second group
def tagged(tag):
    return lambda p: p.tag == tag


def drainsnake(r):
    m = Moves("Slither", 1.8, (0, 2.4))
    m.body(lambda t: mv([(Z, 6 * S(t))]), (0, 1.6, .6))
    # The wave runs from the neck to the tail
    for k in range(5, -1, -1):
        m.add(f"tail{k}", tagged(f"tail{k}"), r.path[k + 1], lambda t, k=k: mv([(Z, 15 * S(t, 1, (k - 6) * .13))]), f"tail{k + 1}" if k < 5 else "body")
    m.add("neck", tagged("neck"), (0, 2.2, 1.95), lambda t: mv([(Z, -9 * S(t)), (X, 5 * S(t, 2, .1))]))
    m.add("head", tagged("head"), (0, 2.1, 3.1), lambda t: mv([(Z, -8 * S(t, 1, -.05)), (X, -5 * S(t, 2, .1))]), "neck")
    m.add("valve", tagged("valve"), (0, 2.0, 4.2), spin(Z, 1), "head")
    m.add("tongue", tagged("tongue"), (0, 2.9, 3.0), lambda t: mv([], (0, -.6 + .6 * up(S(t, 2)), 0)), "head")
    m.sliding = {"tongue"}
    return m


def toastrich(r):
    m = Moves("Walk", 1.2, (0, 3.0))
    m.body(lambda t: mv([(Y, 3 * S(t)), (X, 2 * S(t, 2))], (0, 0, -.12 + .1 * S(t, 2, -.1))), (0, 0, 2.95))
    for s in (-1, 1):
        n = f"leg{s}"
        m.leg(n, tagged(n), tagged(n + "_low"), (s * .5, 0, 2.95), (s * .5, -.55, 1.6), (s * .5, .05, .2), path(.75, .5, 0 if s > 0 else .5), sole=tagged(n + "_foot"))
        # One slice pops up at each step
        m.add(f"toast{s}", tagged(f"toast{s}"), (s * .4, -.15, 4.4), lambda t, s=s: mv([], (0, 0, .5 * up(S(t, 1, 0 if s > 0 else .5)) ** 2)))
        m.add(f"wing{s}", tagged(f"wing{s}"), (s * .9, .1, 3.8), lambda t, s=s: mv([(Y, -s * (14 + 12 * S(t, 2, .1)))]))
    m.sliding = {"toast-1", "toast1"}
    m.add("neck", tagged("neck"), (0, 1.05, 3.7), lambda t: mv([(X, 6 * S(t, 2, .3))]))
    m.add("head", tagged("head"), (0, 1.6, 5.75), lambda t: mv([(X, -8 * S(t, 2, .25)), (Z, 7 * S(t))]), "neck")
    m.add("plug", tagged("plug"), (0, -1.2, 3.65), lambda t: mv([(Z, 16 * S(t, 1, .1))]))
    return m


def bootsy(r):
    m = Moves("Hop", 1.1, (0, 3.0))
    j = jump(1.5)
    air = lambda t: j(t)[0] / 1.5
    m.body(lambda t: mv([(X, 9 * S(t, 1, -.28) * min(1, 3 * air(t)))], (0, 0, j(t)[0])), (0, -.6, .5))
    # The loose sole opens like a mouth in the air
    m.add("sole", tagged("sole"), (0, -1.5, .3), lambda t: mv([(X, -13 * air(t))]))
    for s in (-1, 1):
        m.add(f"lace{s}", tagged(f"lace{s}"), (s * .14, .52, 1.62), lambda t, s=s: mv([(Y, -s * 12 * air(t))]))
    return m


def canfish(r):
    m = Moves("Swim", 1.6, (0, 3.0))
    m.body(lambda t: mv([(Z, 6 * S(t)), (Y, 4 * S(t, 1, .2))], (0, 0, 1.0 + .25 * S(t, 2))), (0, 0, 1.1))
    m.add("head", tagged("head"), (0, 1.5, 1.25), lambda t: mv([(Z, -10 * S(t, 1, -.05))]))
    m.add("tail", tagged("tail"), (0, -1.9, 1.2), lambda t: mv([(Z, 17 * S(t, 1, -.2))]))
    m.add("fluke", tagged("fluke"), (0, -2.9, 1.3), lambda t: mv([(Z, 24 * S(t, 1, -.35))]), "tail")
    for s in (-1, 1):
        m.add(f"fin{s}", tagged(f"fin{s}"), (s * 1.3, .9, 1.0), lambda t, s=s: mv([(Y, s * 22 * S(t, 2))]))
    m.add("key", tagged("key"), (1.15, -1.45, 1.98), spin(X, 1))
    return m


# ---------------------------------------------------------------- Wind-Up, second group
def tickadile(r):
    m = Moves("Crawl", 1.5, (0, 1.6))
    m.body(lambda t: mv([(Z, 5 * S(t)), (Y, 2 * S(t, 1, .2))]), (0, 0, 1.0))
    for s in (-1, 1):
        for n, y, ph in (("front", 1.05, 0), ("back", -.75, .5)):
            k = f"{n}{s}"
            m.leg(k, tagged(k), tagged(k + "_low"), (s * .8, y, 1.0), (s * 1.4, y - .1, 1.12), (s * 1.5, y + .1, .16), path(.4, .35, ph + (0 if s > 0 else .5)), sole=tagged(k + "_foot"))
    for k in range(3, -1, -1):
        m.add(f"tail{k}", tagged(f"tail{k}"), r.path[k + 1], lambda t, k=k: mv([(Z, 11 * S(t, 1, (k - 4) * .13))]), f"tail{k + 1}" if k < 3 else "body")
    m.add("head", tagged("head"), (0, 1.45, 1.1), lambda t: mv([(Z, -8 * S(t, 1, -.05))]))
    # The jaw snaps twice each loop, like a clock that ticks
    m.add("jaw", tagged("jaw"), (0, 1.8, .85), lambda t: mv([(X, -15 * up(S(t, 2, .1)))]), "head")
    m.sliding = {"jaw"}
    m.add("key", tagged("key"), (0, -1.0, 1.5), spin(Z, 1))
    return m


def pendulowl(r):
    m = Moves("Fly", 1.6)
    m.body(lambda t: mv([(X, 3 * S(t, 1, .1))], (0, 0, 1.0 + .3 * S(t, 1, -.1))), (0, 0, 3.4))
    for s in (-1, 1):
        m.add(f"wing{s}", tagged(f"wing{s}"), (s * 1.05, 0, 3.95), lambda t, s=s: mv([(Y, -s * (6 + 30 * S(t, 2, .2)))]))
    m.add("pendulum", tagged("pendulum"), (0, 0, 2.1), lambda t: mv([(Y, 24 * S(t))]))
    m.add("head", tagged("head"), (0, .05, 4.4), lambda t: mv([(Z, 18 * S(t)), (Y, 5 * S(t, 1, .25))]))
    m.add("key", tagged("key"), (0, -.85, 3.5), spin(Y, 1))
    return m


def coilbra(r):
    m = Moves("Slither", 2.0, (0, 1.2))
    m.body(lambda t: mv([(Z, 7 * S(t))], (.12 * S(t, 1, .25), 0, 0)))
    # The spring leans from side to side, more at the top
    for i in range(1, 4):
        m.add(f"coil{i}", tagged(f"coil{i}"), r.turns[i - 1], lambda t, i=i: mv([(Y, 2.5 * S(t, 1, -i * .08)), (Z, 3 * S(t, 1, -i * .1))]), f"coil{i - 1}" if i > 1 else "body")
    m.add("neck", tagged("neck"), r.turns[3], lambda t: mv([(Y, 6 * S(t, 1, -.35)), (X, 4 * S(t, 2))]), "coil3")
    m.add("head", tagged("head"), (0, .1, 4.4), lambda t: mv([(Z, 14 * S(t, 1, .1)), (X, -5 * S(t, 2, .1))]), "neck")
    m.add("tongue", tagged("tongue"), (0, 1.0, 4.7), lambda t: mv([], (0, -.35 + .35 * up(S(t, 3)), 0)), "head")
    m.sliding = {"tongue"}
    m.add("key", tagged("key"), (0, -.2, 3.45), spin(Y, 1), "neck")
    return m


def drummonk(r):
    m = Moves("Walk", 1.2, (0, 1.87))
    m.body(lambda t: mv([(Y, 3 * S(t))]), (0, 0, 1.9))
    for s in (-1, 1):
        ph = 0 if s > 0 else .5
        m.add(f"leg{s}", tagged(f"leg{s}"), (s * .5, 0, 1.95), lambda t, ph=ph: mv([(X, 17 * step(t, ph)[0])]))
        m.flat(f"foot{s}", tagged(f"foot{s}"), (s * .5, 0, .35), f"leg{s}")
        # Left, right, left, right on the drum
        m.add(f"arm{s}", tagged(f"arm{s}"), (s * .95, .1, 3.3), lambda t, ph=ph: mv([(X, 26 * up(S(t, 2, ph)))]))
    m.standing = ("foot-1", "foot1")
    m.add("head", tagged("head"), (0, 0, 3.8), lambda t: mv([(Y, -7 * S(t)), (X, 4 * S(t, 2))]))
    m.add("tail", tagged("tail"), (0, -.6, 1.95), lambda t: mv([(Z, 14 * S(t, 1, .2))]))
    m.add("key", tagged("key"), (0, -.8, 2.85), spin(Y, 1))
    return m


# ---------------------------------------------------------------- Battery, second group
def eelectra(r):
    m = Moves("Swim", 1.6, (0, 4.0))
    m.body(lambda t: mv([(Z, 8 * S(t))], (0, 0, .5 + .3 * S(t, 1, .2))), r.path[7])
    for k in range(5, -1, -1):
        m.add(f"tail{k}", tagged(f"tail{k}"), r.path[k + 1], lambda t, k=k: mv([(Z, 14 * S(t, 1, (k - 6) * .13)), (X, 4 * S(t, 1, (k - 6) * .13 + .25))]), f"tail{k + 1}" if k < 5 else "body")
    m.add("head", tagged("head"), r.neck, lambda t: mv([(Z, -15 * S(t, 1, -.05))]))
    for s in (-1, 1):
        m.add(f"fin{s}", tagged(f"fin{s}"), r.path[6] + V((s * .5, .1, -.05)), lambda t, s=s: mv([(Y, s * 20 * S(t, 2))]))
    return m


def voltoad(r):
    m = Moves("Hop", 1.2, (0, 4.0))
    high = 1.8
    j = jump(high)
    air = lambda t: j(t)[0] / high
    m.body(lambda t: mv([(X, 7 * air(t) - 3 * j(t)[1])], (0, 0, j(t)[0] - .2 * j(t)[1])), (0, -.4, 1.2))
    back = lambda t: V((0, -1.0 * air(t), max(0, j(t)[0] - .7 * air(t) ** .5)))
    front = lambda t: V((0, -.15 * air(t), j(t)[0] * 1.08))
    for s in (-1, 1):
        m.leg(f"hind{s}", tagged(f"hind{s}"), tagged(f"hind{s}_low"), (s * 1.1, -.75, 1.0), (s * 1.95, .05, 1.45), (s * 1.75, -.75, .14), back, sole=tagged(f"hind{s}_foot"))
        m.leg(f"front{s}", tagged(f"front{s}"), tagged(f"front{s}_low"), (s * .95, .85, .9), (s * 1.4, .95, .7), (s * 1.25, 1.2, .12), front, sole=tagged(f"front{s}_foot"))
    m.add("throat", tagged("throat"), (0, .9, .9), lambda t: mv([(X, -9 * up(S(t, 2)))]))
    return m


def ampaca(r):
    m = Moves("Walk", 1.4, (0, 2.4))
    m.body(lambda t: mv([(X, 1.5 * S(t, 2)), (Y, 2 * S(t))], (0, 0, -.14 + .07 * S(t, 2, .1))), (0, 0, 2.6))
    for s in (-1, 1):
        for n, y, dy, ph in (("front", .85, .12, 0), ("back", -1.25, -.16, .5)):
            k = f"{n}{s}"
            m.leg(k, tagged(k), tagged(k + "_low"), (s * .62, y, 2.5), (s * .62, y + dy, 1.35), (s * .62, y, .2), path(.6, .4, ph + (0 if s > 0 else .5)), sole=tagged(k + "_foot"))
    m.add("neck", tagged("neck"), r.neck[0], lambda t: mv([(X, 5 * S(t, 2, .25))]))
    m.add("head", tagged("head"), r.neck[2], lambda t: mv([(X, -6 * S(t, 2, .2)), (Z, 9 * S(t))]), "neck")
    m.add("tail", tagged("tail"), (0, -1.6, 3.2), lambda t: mv([(Z, 15 * S(t, 2))]))
    return m


def lampguin(r):
    m = Moves("Walk", 1.0, (0, 1.2))
    m.body(lambda t: mv([(Y, 9 * S(t)), (Z, 5 * S(t, 1, .25))]), (0, 0, .95))
    for s in (-1, 1):
        ph = 0 if s > 0 else .5
        m.add(f"leg{s}", tagged(f"leg{s}"), (s * .5, 0, .95), lambda t, ph=ph: mv([(X, 20 * step(t, ph)[0])]))
        m.flat(f"foot{s}", tagged(f"foot{s}"), (s * .5, 0, .2), f"leg{s}")
        m.add(f"wing{s}", tagged(f"wing{s}"), (s * 1.08, 0, 2.8), lambda t, s=s: mv([(Y, -s * (14 + 12 * S(t, 2)))]))
    m.standing = ("foot-1", "foot1")
    m.add("head", tagged("head"), (0, 0, 3.3), lambda t: mv([(Y, -6 * S(t)), (Z, 8 * S(t, 1, .2))]))
    m.add("tail", tagged("tail"), (0, -.8, 1.1), lambda t: mv([(Z, 16 * S(t, 2))]))
    return m


def chargehog(r):
    m = Moves("Roll", 1.5, (0, 2 * pi * 1.95))
    m.body(spin(X, -1), r.middle)
    return m


# ---------------------------------------------------------------- Turbo, second group
def sharkjet(r):
    m = Moves("Swim", 1.3, (0, 6.0))
    m.body(lambda t: mv([(Z, 6 * S(t)), (Y, 5 * S(t, 1, .2))], (0, 0, .7 + .25 * S(t, 1, .3))), (0, .8, 2.0))
    m.add("tail", tagged("tail"), (0, -1.5, 2.0), lambda t: mv([(Z, 15 * S(t, 1, -.18))]))
    m.add("fluke", tagged("fluke"), (0, -3.0, 2.05), lambda t: mv([(Z, 22 * S(t, 1, -.32))]), "tail")
    m.add("jaw", tagged("jaw"), (0, 1.6, 1.6), lambda t: mv([(X, -11 * up(S(t, 1, .1)))]))
    m.sliding = {"jaw"}
    for s in (-1, 1):
        m.add(f"fin{s}", tagged(f"fin{s}"), (s * .95, .6, 1.75), lambda t, s=s: mv([(Y, s * 9 * S(t, 1, .3))]))
    return m


# Back foot, then the front foot on the same side, then the other side: how animals walk
WALK = {("front", -1): 0, ("front", 1): .5, ("back", -1): .25, ("back", 1): .75}


def prowl(r, m, hips, reach, lift, phases, duty):
    """Four legs of a cat. hips: front and back as (hip, knee, foot) on the right side."""
    for s in (-1, 1):
        for n, (hip, knee, foot) in hips.items():
            k = f"{n}{s}"
            m.leg(k, tagged(k), tagged(k + "_low"), *[(s * p[0], p[1], p[2]) for p in (hip, knee, foot)], path(reach, lift, phases[n, s], duty), sole=tagged(k + "_foot"))


def cheetorque(r):
    reach, duty = .95, .4
    m = Moves("Walk", .8, (0, 2 * reach / duty))
    m.body(lambda t: mv([(X, 4 * S(t, 1, .1))], (0, 0, -.42 + .14 * S(t, 1, .3))), (0, 0, 2.9))
    prowl(r, m, {"front": ((.55, 1.35, 2.7), (.6, 1.15, 1.45), (.6, 1.4, .2)), "back": ((.52, -1.45, 2.85), (.6, -1.2, 1.55), (.6, -1.7, .2))},
          reach, .7, {("front", -1): 0, ("front", 1): .14, ("back", -1): .5, ("back", 1): .64}, duty)
    m.add("neck", tagged("neck"), (0, 1.6, 3.2), lambda t: mv([(X, -5 * S(t, 1, .1))]))
    m.add("head", tagged("head"), (0, 2.25, 4.05), lambda t: mv([(X, 4 * S(t, 1, .25))]), "neck")
    for i in range(3):
        m.add(f"tail{i}", tagged(f"tail{i}"), r.path[i], lambda t, i=i: mv([(X, 8 * S(t, 1, -i * .15)), (Z, 9 * S(t, 1, .3 - i * .15))]), f"tail{i - 1}" if i else "body")
    return m


def rotorhawk(r):
    m = Moves("Fly", 1.2)
    m.body(lambda t: mv([(Y, 5 * S(t)), (X, 3 * S(t, 1, .25))], (0, 0, 1.0 + .25 * S(t, 2))), (0, 0, 3.2))
    for s in (-1, 1):
        m.add(f"wing{s}", tagged(f"wing{s}"), (s * .85, .25, 3.55), lambda t, s=s: mv([(Y, -s * 6 * S(t, 2, .2))]))
        m.add(f"rotor{s}", tagged(f"rotor{s}"), (s * 3.05, .45, 3.9), spin(Z, 3 * s), f"wing{s}")
        m.add(f"foot{s}", tagged(f"foot{s}"), (s * .4, .1, 2.4), lambda t, s=s: mv([(X, -8 + 9 * S(t, 1, .25 * s))]))
    m.add("tailrotor", tagged("tailrotor"), (.34, -2.3, 3.52), spin(X, 3))
    m.add("head", tagged("head"), (0, 1.0, 3.8), lambda t: mv([(Z, 14 * S(t)), (Y, -4 * S(t))]))
    return m


def dunebuggle(r):
    m = Moves("Roll", 1.8, (0, 2 * pi * .98 * 2))
    # It bounces over the sand; the wheels stay on the ground
    m.body(lambda t: mv([(X, 2 * S(t, 2)), (Y, 1.5 * S(t, 1))], (0, 0, .06 * S(t, 4))), (0, 0, 1.2))
    m.add("head", tagged("head"), (0, 1.5, 1.7), lambda t: mv([(X, -4 * S(t, 2, .1)), (Z, 6 * S(t, 1))]))
    for s in (-1, 1):
        for y, q, n in ((1.35, .85, -2), (-1.35, .98, -2)):
            m.add(f"wheel{s}{y}", tagged(f"wheel{s}{y}"), (s * 1.55, y, q), spin(X, n), None)
    return m


# ---------------------------------------------------------------- Laser, second group
def lazerpent(r):
    m = Moves("Slither", 1.7, (0, 2.8))
    m.body(lambda t: mv([(Z, 6 * S(t))]), (0, 2.2, .8))
    for k in range(5, -1, -1):
        m.add(f"tail{k}", tagged(f"tail{k}"), r.path[k + 1], lambda t, k=k: mv([(Z, 15 * S(t, 1, (k - 6) * .13))]), f"tail{k + 1}" if k < 5 else "body")
    m.add("neck", tagged("neck"), (0, 2.6, 1.75), lambda t: mv([(Z, -8 * S(t)), (X, 5 * S(t, 2, .1))]))
    m.add("head", tagged("head"), (0, 2.6, 3.1), lambda t: mv([(Z, -8 * S(t, 1, -.05)), (X, -5 * S(t, 2, .1))]), "neck")
    m.add("jaw", tagged("jaw"), (0, 2.4, 3.1), lambda t: mv([(X, -13 * up(S(t, 1, .1)))]), "head")
    m.sliding = {"jaw"}
    return m


def raybit(r):
    m = Moves("Hop", 1.0, (0, 4.6))
    high = 1.7
    j = jump(high)
    air = lambda t: j(t)[0] / high
    m.body(lambda t: mv([(X, 8 * S(t, 1, -.28) * min(1, 3 * air(t)) - 3 * j(t)[1])], (0, 0, j(t)[0] - .3 * j(t)[1])), (0, -.3, 2.0))
    back = lambda t: V((0, -1.0 * air(t), max(0, j(t)[0] - .6 * air(t) ** .5)))
    front = lambda t: V((0, .25 * air(t), j(t)[0] * 1.1))
    for s in (-1, 1):
        m.leg(f"hind{s}", tagged(f"hind{s}"), tagged(f"hind{s}_low"), (s * .95, -.75, 1.75), (s * 1.5, .25, 1.75), (s * 1.35, -.7, .2), back, sole=tagged(f"hind{s}_foot"))
        m.leg(f"front{s}", tagged(f"front{s}"), tagged(f"front{s}_low"), (s * .6, .75, 1.55), (s * .78, 1.35, 1.0), (s * .7, 1.15, .18), front, sole=tagged(f"front{s}_foot"))
        # The ears fold back in the air
        m.add(f"ear{s}", tagged(f"ear{s}"), (s * .38, .85, 4.15), lambda t, s=s: mv([(X, 20 * air(t)), (Y, s * 4 * S(t, 2))]), "head")
    m.add("head", tagged("head"), (0, .7, 3.1), lambda t: mv([(X, -5 * air(t))]))
    m.add("tail", tagged("tail"), (0, -1.5, 2.35), lambda t: mv([(X, 10 * S(t, 2))]))
    return m


def photonray(r):
    m = Moves("Swim", 2.0, (0, 5.0))
    m.body(lambda t: mv([(X, 3 * S(t, 1, .3))], (0, 0, 1.1 + .3 * S(t, 1, -.05))), (0, 0, 2.2))
    # The beat runs out to the tips of the wings
    for s in (-1, 1):
        m.add(f"wing{s}", tagged(f"wing{s}"), (s * .9, -.1, 2.2), lambda t, s=s: mv([(Y, -s * 17 * S(t, 1, .25))]))
        m.add(f"tip{s}", tagged(f"tip{s}"), (s * 2.4, -.275, 2.28), lambda t, s=s: mv([(Y, -s * 20 * S(t, 1, .1))]), f"wing{s}")
    for i in range(3):
        m.add(f"tail{i}", tagged(f"tail{i}"), r.path[i], lambda t, i=i: mv([(X, 6 * S(t, 1, -i * .15)), (Z, 7 * S(t, 1, .25 - i * .15))]), f"tail{i - 1}" if i else "body")
    return m


def prowlaser(r):
    reach = .85
    m = Moves("Walk", 1.7, (0, 2 * reach / .6))
    m.body(lambda t: mv([(X, 1.5 * S(t, 2)), (Z, 2 * S(t))], (0, 0, -.4 + .06 * S(t, 2, .1))), (0, 0, 3.2))
    prowl(r, m, {"front": ((.72, 1.5, 2.95), (.82, 1.2, 1.6), (.8, 1.55, .22)), "back": ((.68, -1.75, 3.05), (.8, -1.35, 1.7), (.78, -2.0, .22))},
          reach, .55, WALK, .6)
    m.add("neck", tagged("neck"), (0, 1.9, 3.35), lambda t: mv([(X, -6 + 3 * S(t, 2, .3)), (Z, 5 * S(t))]))
    m.add("head", tagged("head"), (0, 2.75, 3.85), lambda t: mv([(X, 5 - 3 * S(t, 2, .25)), (Z, 12 * S(t, 1, .1))]), "neck")
    m.add("jaw", tagged("jaw"), (0, 3.3, 3.5), lambda t: mv([(X, -10 * up(S(t, 1, .2)))]), "head")
    m.sliding = {"jaw"}
    for i in range(3):
        m.add(f"tail{i}", tagged(f"tail{i}"), r.path[i], lambda t, i=i: mv([(Z, 13 * S(t, 1, -i * .16)), (X, 4 * S(t, 2, -i * .16))]), f"tail{i - 1}" if i else "body")
    return m


# ---------------------------------------------------------------- Fusion, second group
def reactosaur(r):
    reach, duty = 1.1, .55
    m = Moves("Walk", 1.7, (0, 2 * reach / duty))
    m.body(lambda t: mv([(Y, 3 * S(t)), (X, 2 * S(t, 2)), (Z, 3 * S(t, 1, .25))], (0, 0, -.35 + .14 * S(t, 2, .1))), (0, -.2, 4.5))
    for s in (-1, 1):
        n = f"leg{s}"
        m.leg(n, tagged(n), tagged(n + "_low"), (s * 1.15, -.2, 4.5), (s * 1.35, .85, 2.7), (s * 1.3, -.25, .5), path(reach, .9, 0 if s > 0 else .5, duty), sole=tagged(n + "_foot"))
        m.add(f"arm{s}", tagged(f"arm{s}"), (s * 1.0, 2.2, 5.6), lambda t, s=s: mv([(X, 4 + 7 * S(t, 2, .1 * s))]))
    m.add("neck", tagged("neck"), (0, 2.2, 6.3), lambda t: mv([(X, -4 * S(t, 2, .1)), (Z, -4 * S(t, 1, .25))]))
    m.add("head", tagged("head"), (0, 2.75, 7.45), lambda t: mv([(X, 4 * S(t, 2, .2)), (Z, 7 * S(t, 1, .1))]), "neck")
    m.add("jaw", tagged("jaw"), (0, 2.9, 7.05), lambda t: mv([(X, -15 * up(S(t, 1, .1)))]), "head")
    m.sliding = {"jaw"}
    for i in range(3):
        m.add(f"tail{i}", tagged(f"tail{i}"), r.path[i], lambda t, i=i: mv([(Z, 8 * S(t, 1, -.1 - i * .12)), (X, 2 * S(t, 2, -i * .1))]), f"tail{i - 1}" if i else "body")
    return m


def krakenium(r):
    m = Moves("Swim", 2.4, (0, 3.0))
    # The arms close and push it up, then open again
    m.body(lambda t: mv([(X, 3 * S(t, 1, .2)), (Y, 2 * S(t))], (0, 0, .7 + .55 * S(t, 1, -.15))), (0, 0, 5.6))
    m.parts["ring"] = (tagged("ring"), "body", V((0, 0, 6.7)), spin(Z, 1))
    m.sliding = {"ring"}
    for i, (hip, knee, d) in enumerate(r.path):
        ax = V((-d.y, d.x, 0))
        m.add(f"arm{i}", tagged(f"arm{i}"), hip, lambda t, ax=ax, i=i: mv([(ax, -(4 + 15 * S(t, 1, .03 * (i % 2))))]))
        m.add(f"tip{i}", tagged(f"tip{i}"), knee, lambda t, ax=ax, i=i: mv([(ax, -17 * S(t, 1, -.18 + .03 * (i % 2)))]), f"arm{i}")
    return m


def plasmastodon(r):
    reach = .8
    m = Moves("Walk", 2.2, (0, 2 * reach / .6))
    m.body(lambda t: mv([(Y, 1.5 * S(t)), (X, 1 * S(t, 2))], (0, 0, -.3 + .07 * S(t, 2, .1))), (0, -.5, 4.8))
    prowl(r, m, {"front": ((1.15, 1.15, 4.2), (1.25, 1.29, 2.2), (1.25, 1.15, .4)), "back": ((1.15, -2.0, 4.2), (1.25, -2.18, 2.2), (1.25, -2.0, .4))},
          reach, .6, WALK, .6)
    # The plates float above its back
    m.add("plates", tagged("plates"), r.middle, lambda t: mv([], (0, 0, .14 + .14 * S(t, 1, .2))))
    m.sliding = {"plates"}
    m.add("head", tagged("head"), (0, 1.9, 6.1), lambda t: mv([(X, 3 * S(t, 2, .2)), (Z, 5 * S(t))]))
    for s in (-1, 1):
        m.add(f"ear{s}", tagged(f"ear{s}"), (s * 1.15, 2.4, 6.6), lambda t, s=s: mv([(Z, -s * (9 + 9 * S(t, 2)))]), "head")
    for i in range(4):
        m.add(f"trunk{i}", tagged(f"trunk{i}"), r.path[i], lambda t, i=i: mv([(X, 5 * S(t, 1, -i * .1)), (Y, 5 * S(t, 1, .25 - i * .1))]), f"trunk{i - 1}" if i else "head")
    m.add("tail", tagged("tail"), (0, -3.0, 5.2), lambda t: mv([(Y, 13 * S(t, 2))]))
    return m


# ---------------------------------------------------------------- Starcore, second group
def cosmowhale(r):
    m = Moves("Swim", 3.0, (0, 6.0))
    m.body(lambda t: mv([(X, 4 * S(t, 1, .25))], (0, 0, .5 + .5 * S(t))), (0, .6, 4.2))
    # Planets circle round it
    m.parts["halo"] = (tagged("halo"), "body", r.middle, spin(r.axis, 1))
    m.sliding = {"halo"}
    for s in (-1, 1):
        m.add(f"fin{s}", tagged(f"fin{s}"), r.path[0] + V((s * 1.75, 3.1, -.85)), lambda t, s=s: mv([(Y, s * 16 * S(t, 1, .1))]))
    m.add("tail0", tagged("tail0"), r.path[0], lambda t: mv([(X, 9 * S(t, 1, .05))]))
    m.add("tail1", tagged("tail1"), r.path[1], lambda t: mv([(X, 15 * S(t, 1, -.1))]), "tail0")
    return m


def supernovix(r):
    c = V((0, 0, 5.4))
    m = Moves("Fly", 1.8)
    m.body(lambda t: mv([(X, 3 * S(t, 1, .1))], (0, 0, .5 + .45 * S(t, 1, -.1))), c)
    for s in (-1, 1):
        sh = c + V((s * .85, -.1, .75)); el = sh + V((s * 1.9, -.25, 1.0))
        m.add(f"wing{s}", tagged(f"wing{s}"), sh, lambda t, s=s: mv([(Y, -s * 19 * S(t, 1, .25))]))
        m.add(f"tip{s}", tagged(f"tip{s}"), el, lambda t, s=s: mv([(Y, -s * 17 * S(t, 1, .1))]), f"wing{s}")
        m.add(f"claw{s}", tagged(f"claw{s}"), c + V((s * .42, .1, -1.35)), lambda t, s=s: mv([(X, -9 + 8 * S(t, 1, .2 * s))]))
    m.add("neck", tagged("neck"), c + V((0, .25, 1.1)), lambda t: mv([(X, -4 * S(t, 1, .2)), (Z, 6 * S(t))]))
    m.add("head", tagged("head"), c + V((0, .75, 2.25)), lambda t: mv([(X, 5 * S(t, 1, .1)), (Z, 9 * S(t, 1, -.08))]), "neck")
    m.parts["halo"] = (tagged("halo"), "body", r.middle, spin(Y, 1))
    for i in range(3):
        a = r.path[i]; x = i - 1; b = a + V((x * .55, -.9, -1.2))
        m.add(f"tail{i}", tagged(f"tail{i}"), a, lambda t, i=i: mv([(X, 7 * S(t, 1, -.1)), (Y, 4 * S(t, 1, .1 * i))]))
        m.add(f"plume{i}", tagged(f"plume{i}"), b, lambda t, i=i: mv([(X, 12 * S(t, 1, -.25)), (Y, 6 * S(t, 1, .1 * i - .1))]), f"tail{i}")
    return m


# ---------------------------------------------------------------- Four legs with a wrist or a hock
def stride(m, r, reach, lift, duty, lean=14, fold=(50, 35), droop=30):
    """Legs of beast(): the wrist and the hock roll over the standing foot, and fold when it is lifted.
    lean, fold (front, back), droop: degrees."""
    for name, hip, knee, hock, toe, ph in r.long:
        shin, bend, go = hock - toe, fold[name.startswith("back")], path(reach, lift, ph, duty)

        def roll(t, ph=ph, bend=bend):
            far, high = step(t, ph, duty)
            return mv([(X, lean * far - bend * high)])

        def foot(t, ph=ph):
            return mv([(X, -droop * step(t, ph, duty)[1])])

        m.leg(name, tagged(name), tagged(name + "_low"), hip, knee, hock, lambda t, go=go, roll=roll, shin=shin: go(t) + roll(t) @ shin - shin)
        m.steps[name] = go
        for part, at, turn, parent in ((name + "_shin", hock, roll, name + "_low"), (name + "_foot", toe, foot, name + "_shin")):
            m.add(part, tagged(part), at, lambda t, turn=turn, parent=parent: m.world(parent, t).to_3x3().inverted().to_4x4() @ turn(t), parent)


# ---------------------------------------------------------------- Events
from motion_events import frostusk, glimmerbat, goldoink, meteordillo, thunderam  # noqa: E402,F401
from eyes import EYES, blinking  # noqa: E402

for _name in EYES:
    globals()[_name] = blinking(globals()[_name])


# ---------------------------------------------------------------- Living machines: the new smooth shapes replace the old ones
import motion_living  # noqa: E402
from designs_living import LIVING  # noqa: E402

for _name in LIVING:
    globals()[_name] = getattr(motion_living, _name)
