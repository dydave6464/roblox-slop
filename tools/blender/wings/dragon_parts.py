"""Parts of the dragon family: horns, bony fingers, skin with folds, holes, burning hems and veins, chains, columns of basalt."""
import math

from mathutils import Vector

from kit import BACK, arc, key, lerp, smooth, square, times, way

V = Vector
SCORCHED = (1.0, 0.72, 0.56)  # turns the cool grey of METAL to a burnt brown iron that belongs to red and black


# ---- bones and horns
def horn(w, slot, base, points, radius, weights, sides=5, steps=4, shade=(0.55, 1.0), flat=1.0, tint=None):
    """A curved spike from base through base + points, thick at the foot. tint: colour that the slot is multiplied with (METAL alone is a cool grey)."""
    base = V(base)
    w.tube(slot, [base] + [base + V(p) for p in points], lambda t: radius * (1 - t) ** 0.8 + 0.004, sides, steps=steps, flat=flat,
           shade=lambda t: times(tint or (1, 1, 1), lerp(shade[0], shade[1], t)), weights=weights, crease=60)


def knots(at, thick, thin, swell=1.4, wide=0.07):
    """Radius of a bone along t: thinner to the end, with a swelling at every joint."""
    def radius(t):
        r = lerp(thick, thin, t ** 0.8)
        return r * (1 + (swell - 1) * max([max(0.0, 1 - abs(t - a) / wide) for a in at] or [0]))
    return radius


def finger(w, name, points, parent, thick, thin, slot="second", claw=None, claw_slot="metal", links=3, sides=6, steps=11, stiffness=(0.8, 0.45),
           delay=(0.12, 0.28), swell=1.4, shade=(0.6, 0.95), spurs=(), hook=(0.0, -0.4), tint=None):
    """Bones and a knotted tube through points; claw: length of the claw at the end; spurs: [(t, length), ...] thorns on the leading side."""
    pts = [V(p) for p in points]
    w.chain(name, [key(pts, i / links) for i in range(links + 1)], parent, "skin", stiffness=stiffness, delay=delay)
    joints = [i / links for i in range(1, links)]
    w.tube(slot, pts, knots(joints, thick, thin, swell), sides, steps=steps, shade=lambda t: lerp(shade[0], shade[1], t), weights=name)
    d = (key(pts, 1.0) - key(pts, 0.94)).normalized()
    if claw:
        x, _, z = square(d, BACK)
        bend, back = hook
        horn(w, claw_slot, pts[-1] - d * 0.06, [d * claw * 0.5 + x * bend * claw * 0.2, d * claw + x * bend * claw + z * back * claw * 0.4], thin * 1.55,
             w.chains[name][-1], tint=tint)
    for t, long in spurs:
        d = (key(pts, min(1, t + 0.02)) - key(pts, t - 0.02)).normalized()
        x, _, z = square(d, BACK)
        r = knots(joints, thick, thin, swell)(t)
        horn(w, slot, key(pts, t) - x * r * 0.6, [-x * long * 0.6 + d * long * 0.25 + z * r * 0.4, -x * long * 0.9 + d * long * 0.75], r * 0.75, name, 4, 2)
    return pts


# ---- skin
def between(w, one, two, reach, sag=0.2, folds=0, deep=0.05, start=0.06, spread=None):
    """Skin between two fingers from one wrist: (place(u, t), weights(u, t)). reach(u): where the free edge is, 1 = on the line of the tips."""
    a, b = ([w.bones[w.chains[c][0]]["head"]] + [w.bones[n]["tail"] for n in w.chains[c]] for c in (one, two))
    a, b = (spread or {}).get(one, a), (spread or {}).get(two, b)
    fa, fb = w.follow(one), w.follow(two)

    def at(u, t):
        return start + (reach(u) - start) * t

    def place(u, t):
        s = at(u, t)
        hollow = math.sin(math.pi * u)
        wave = deep * math.sin(math.pi * u * (2 * folds + 1)) * smooth(t * 1.3) if folds else 0
        return key(a, s).lerp(key(b, s), u) - BACK * (sag * hollow * smooth(t * 1.5) + wave)

    def weights(u, t):
        s = at(u, t)
        return blend((fa(key(a, s), s), 1 - u), (fb(key(b, s), s), u))
    return place, weights


def blend(*parts):
    r = {}
    for w, k in parts:
        for name, v in w.items():
            r[name] = r.get(name, 0) + v * k
    return r


def body_skin(w, inner, arm_points, side, side_chain, reach, sag=0.2, folds=2, deep=0.06, arm="arm", cut=1.0):
    """The big skin from the inner finger to the body. arm_points: from the wrist to the root; side: from the root down to the hip;
    reach(u): 1 = the straight line from the finger's end (u = 0) to the hip (u = 1), less = cut in; cut: how far down the finger it goes."""
    left = [w.bones[w.chains[inner][0]]["head"]] + [w.bones[n]["tail"] for n in w.chains[inner]]
    top, side = [V(p) for p in arm_points], [V(p) for p in side]
    end = key(left, cut)
    fl, fr, ft = w.follow(inner), w.follow(side_chain), w.follow(arm)

    def place(u, t):
        q = t * reach(u)
        a, b, c = key(left, q * cut), key(side, q), key(top, u)
        d = end.lerp(side[-1], u)
        p = a.lerp(b, u) + c.lerp(d, q) - (top[0].lerp(top[-1], u)).lerp(end.lerp(side[-1], u), q)
        wave = deep * math.sin(math.pi * u * (2 * folds + 1)) * smooth(t * 1.3) if folds else 0
        return p - BACK * (sag * math.sin(math.pi * u) * math.sin(math.pi * min(1, q * 0.8)) + wave)

    def weights(u, t):
        q = t * reach(u)
        on_arm = (1 - q) * smooth(u * 4) * smooth((1 - u) * 6 + 0.3)
        return blend((ft(key(top, u), u), on_arm), (fl(key(left, q * cut), q), (1 - on_arm) * (1 - u)), (fr(key(side, q), q), (1 - on_arm) * u))
    return place, weights


class Sheet:
    """A skin on a grid, u = 0..1 across, t = 0..1 from the root to the free edge. Everything drawn on it keeps to its flat facets."""

    def __init__(self, w, surface, across, down, normal=BACK, thick=0.035):
        self.w, self.normal, self.thick = w, V(normal), thick
        place, weigh = surface
        self.us = across if isinstance(across, list) else [i / across for i in range(across + 1)]
        self.ts = down if isinstance(down, list) else [j / down for j in range(down + 1)]
        self.n, self.m = len(self.us), len(self.ts)
        self.points = [[place(u, t) for u in self.us] for t in self.ts]
        self.weights = [[weigh(u, t) for u in self.us] for t in self.ts]
        self.normals = [[self._normal(i, j) for i in range(self.n)] for j in range(self.m)]
        self.holes = set()

    def _normal(self, i, j):
        p = self.points
        du = p[j][min(i + 1, self.n - 1)] - p[j][max(i - 1, 0)]
        dt = p[min(j + 1, self.m - 1)][i] - p[max(j - 1, 0)][i]
        q = du.cross(dt).normalized()
        return q if q.dot(self.normal) > 0 else -q

    def _cell(self, u, t):
        def find(keys, x):
            for i in range(len(keys) - 1):
                if x <= keys[i + 1] or i == len(keys) - 2:
                    return i, (x - keys[i]) / (keys[i + 1] - keys[i])
        (i, f), (j, g) = find(self.us, u), find(self.ts, t)
        return ((j, i, (1 - f) * (1 - g)), (j, i + 1, f * (1 - g)), (j + 1, i, (1 - f) * g), (j + 1, i + 1, f * g))

    def at(self, u, t):
        """(point, normal, weights) on the sheet; t may pass 1."""
        c = self._cell(u, t)
        p = sum((self.points[j][i] * k for j, i, k in c), V())
        q = sum((self.normals[j][i] * k for j, i, k in c), V()).normalized()
        return p, q, blend(*((self.weights[j][i], max(0, k)) for j, i, k in c))

    def hole(self, i, j, long=2, wide=1, corner=0.62):
        """A hole of `wide` x `long` cells with its corners drawn in: a slit (wide = 1) or a round one (wide = 2)."""
        self.holes |= {(i + a, j + b) for a in range(wide) for b in range(long)}
        p = self.points
        for row in (j, j + long):
            mid = p[row][i].lerp(p[row][i + wide], 0.5)
            for k in range(i, i + wide + 1):
                p[row][k] = mid.lerp(p[row][k], corner)

    def _torn(self, u, t):
        i = min(self.n - 2, sum(u >= x for x in self.us[1:]))
        j = min(self.m - 2, sum(t >= x for x in self.ts[1:]))
        return (i, j) in self.holes

    def draw(self, slot, shade, under=0.8, thick=None, crease=50.0):
        """shade(u, t) -> tone."""
        h = (thick or self.thick) / 2
        n, m, k = self.n, self.m, self.n * self.m
        verts = [p + q * h * s for s in (1, -1) for ps, qs in zip(self.points, self.normals) for p, q in zip(ps, qs)]
        tones = [shade(u, t) for t in self.ts for u in self.us]
        cells = [(i, j) for j in range(m - 1) for i in range(n - 1) if (i, j) not in self.holes]
        faces, rim = [], {}
        for i, j in cells:
            q = (j * n + i, j * n + i + 1, (j + 1) * n + i + 1, (j + 1) * n + i)
            faces += [q, tuple(k + v for v in reversed(q))]
            for a, b in zip(q, q[1:] + q[:1]):
                if (b, a) in rim:
                    del rim[(b, a)]
                else:
                    rim[(a, b)] = True
        faces += [(b, a, k + a, k + b) for a, b in rim]
        ws = [x for row in self.weights for x in row] * 2
        used = sorted({v for f in faces for v in f})
        at = {v: i for i, v in enumerate(used)}
        tones = tones + [times(c, under) for c in tones]
        self.w.add(slot, [verts[v] for v in used], [tuple(at[v] for v in f) for f in faces], [tones[v] for v in used],
                   lambda p, i: ws[used[i]], crease, list(range(len(used))))

    def strip(self, slot, path, width, shade=1.0, rise=0.025, closed=False, sink=0.0):
        """A thin raised line on both faces along path [(u, t), ...] (vein, crack); width: keys in studs."""
        for i, (a, b) in enumerate(zip(path, path[1:])):  # a line ends where the skin is torn away
            if any(self._torn(lerp(a[0], b[0], k / 6), lerp(a[1], b[1], k / 6)) for k in range(7)):
                path = path[:i + 1]
                break
        if len(path) < 2:
            return
        stations = [self.at(u, t) for u, t in path]
        n = len(stations)
        verts, tones, ws, faces = [], [], [], []
        for i, (p, q, weight) in enumerate(stations):
            a = stations[(i - 1) % n if closed else max(0, i - 1)][0]
            b = stations[(i + 1) % n if closed else min(n - 1, i + 1)][0]
            side = q.cross(b - a).normalized()
            f = i / (n - 1)
            r = max(0.006, key(width, f) / 2)
            h = self.thick / 2 + rise * min(1, r * 30)
            verts += [p + side * r, p + q * h, p - side * r, p - q * h]
            c = key(shade, f)
            tones += [times(c, 0.85), c, times(c, 0.85), c]
            ws += [weight] * 4
        for i in range(n if closed else n - 1):
            m = (i + 1) % n
            faces += [(i * 4 + k, i * 4 + (k + 1) % 4, m * 4 + (k + 1) % 4, m * 4 + k) for k in range(4)]
        if not closed:
            faces += [(3, 2, 1, 0), tuple((n - 1) * 4 + k for k in range(4))]
        self.w.add(slot, verts, faces, tones, lambda p, i: ws[i], 60, list(range(len(verts))))

    def hem(self, slot, width, shade=1.0, over=0.05, inner=0.5):
        """A burning border along the free edge: from `width` studs (keys or function of u) inside, lying on the skin, to a sharp line `over`
        outside of it; inner: tone of the inside line, dark = the glow fades into the skin."""
        verts, tones, ws, faces = [], [], [], []
        for i, u in enumerate(self.us):
            p, q = self.points[-1][i], self.normals[-1][i]
            long = sum((self.points[j + 1][i] - self.points[j][i]).length for j in range(self.m - 1))
            r = max(0.02, key(width, u))
            a, n, w = self.at(u, max(0.02, 1 - r / long))
            d = (p - self.points[-2][i]).normalized()
            h = self.thick / 2 + 0.014
            verts += [a + n * h, p + q * h, p + d * over, p - q * h, a - n * h]
            c = key(shade, u)
            tones += [times(c, inner), times(c, 0.9), c, times(c, 0.9), times(c, inner)]
            ws += [w] + [self.weights[-1][i]] * 3 + [w]
        for i in range(self.n - 1):
            faces += [(i * 5 + k, i * 5 + (k + 1) % 5, i * 5 + 5 + (k + 1) % 5, i * 5 + 5 + k) for k in range(5)]
        faces += [(4, 3, 2, 1, 0), tuple((self.n - 1) * 5 + k for k in range(5))]
        self.w.add(slot, verts, faces, tones, lambda p, i: ws[i], 40, list(range(len(verts))))

    def ring(self, slot, i, j, long=2, wide=1, width=0.07, shade=1.0):
        """The burning border of a hole made with hole()."""
        loop = [(j, i + k) for k in range(wide)] + [(j + k, i + wide) for k in range(long)] + [(j + long, i + k) for k in range(wide, 0, -1)] + \
               [(j + k, i) for k in range(long, 0, -1)]
        middle = sum((self.points[a][b] for a, b in loop), V()) / len(loop)
        ends = {(a, b) for a in (j, j + long) for b in (i, i + wide)}
        verts, tones, ws, faces, n = [], [], [], [], len(loop)
        h = self.thick / 2 + 0.012
        for a, b in loop:
            p, q = self.points[a][b], self.normals[a][b]
            d = (middle - p).normalized()
            r = width * (0.5 if (a, b) in ends else 1)
            verts += [p - d * r + q * h, p + d * 0.02, p - d * r - q * h]
            tones += [times(shade, 0.5), shade, times(shade, 0.5)]
            ws += [self.weights[a][b]] * 3
        for x in range(n):
            y = (x + 1) % n
            faces += [(x * 3 + k, x * 3 + (k + 1) % 3, y * 3 + (k + 1) % 3, y * 3 + k) for k in range(3)]
        self.w.add(slot, verts, faces, tones, lambda p, i: ws[i], 60, list(range(len(verts))))

    def window(self, slot, shade, i0, i1, j0, j1, rise=0.012):
        """A second, slightly thicker skin on some cells: light that shines through. shade(u, t): dark at its border, so that no edge is seen."""
        n = i1 - i0 + 1
        verts, tones, ws, faces = [], [], [], []
        for s in (1, -1):
            for j in range(j0, j1 + 1):
                for i in range(i0, i1 + 1):
                    border = i in (i0, i1) or j in (j0, j1)
                    h = self.thick / 2 + (-0.004 if border else rise)
                    verts.append(self.points[j][i] + self.normals[j][i] * h * s)
                    tones.append(shade(self.us[i], self.ts[j]))
                    ws.append(self.weights[j][i])
        k = n * (j1 - j0 + 1)
        rim = {}
        for j in range(j1 - j0):
            for i in range(n - 1):
                if (i + i0, j + j0) in self.holes:
                    continue
                q = (j * n + i, j * n + i + 1, (j + 1) * n + i + 1, (j + 1) * n + i)
                faces += [q, tuple(k + v for v in reversed(q))]
                for a, b in zip(q, q[1:] + q[:1]):
                    if (b, a) in rim:
                        del rim[(b, a)]
                    else:
                        rim[(a, b)] = True
        faces += [(b, a, k + a, k + b) for a, b in rim]
        used = sorted({v for f in faces for v in f})
        at = {v: i for i, v in enumerate(used)}
        self.w.add(slot, [verts[v] for v in used], [tuple(at[v] for v in f) for f in faces], [tones[v] for v in used],
                   lambda p, i: ws[used[i]], 60, list(range(len(used))))


# ---- chains
def link(w, slot, place, along, flat, long, wide, wire, weights, shade=1.0, gap=False):
    """One oval link (6 corners, 3 sided wire = 36 triangles); gap: broken open."""
    x, y, z = square(along, flat)
    middle = V(place)
    loop = [(0, 0.5), (0.5, 0.26), (0.5, -0.26), (0, -0.5), (-0.5, -0.26), (-0.5, 0.26)]
    if gap:
        loop = [(0.62, 0.42), (0.52, -0.2), (0, -0.5), (-0.5, -0.26), (-0.5, 0.26), (-0.1, 0.52)]
    verts, faces, tones, n = [], [], [], len(loop)
    for i, (a, b) in enumerate(loop):
        c = middle + x * a * wide + y * b * long
        out = (x * a * wide + y * b * long).normalized()
        for k in range(3):
            q = 2 * math.pi * k / 3
            verts.append(c + out * math.cos(q) * wire + z * math.sin(q) * wire)
            tones.append(times(shade, (1.0, 0.75, 0.6)[k]))
    for i in range(n - 1 if gap else n):
        m = (i + 1) % n
        faces += [(i * 3 + k, i * 3 + (k + 1) % 3, m * 3 + (k + 1) % 3, m * 3 + k) for k in range(3)]
    if gap:
        faces += [(2, 1, 0), tuple((n - 1) * 3 + k for k in range(3))]
    w.add(slot, verts, faces, tones, weights, 60)


def chain(w, name, points, count, parent, slot="metal", long=0.42, wide=0.24, wire=0.04, broken=True, links=2, shade=1.0, hot=None):
    """A hanging chain of `count` links with its own bones; the last link is broken open. hot: slot of the last whole link."""
    pts = [V(p) for p in points]
    w.chain(name, [key(pts, i / links) for i in range(links + 1)], parent, "ribbon", stiffness=(0.4, 0.15), delay=(0.3, 0.45))
    for i in range(count):
        t = (i + 0.5) / count
        d = key(pts, min(1, t + 0.05)) - key(pts, t - 0.05)
        turn = BACK if i % 2 else BACK.cross(d).normalized() + BACK * 0.35
        last = i == count - 1
        link(w, hot if hot and last else slot, key(pts, t), d, turn, long, wide, wire, name, 1.0 if hot and last else shade, broken and last)


# ---- basalt
def basalt(w, slot, base, direction, length, width, thick, weights, rng, bend=0.0, curl=0.0, roll=0.0, tip=0.2, point=-1, tone=1.0, root=0.5,
           notch=None, rough=0.07, shade=(0.45, 0.75, 1.0), tint=None, stump=False, small=False):
    """A long split column of basalt: six hard sides that taper, broken off at a slant into a point. tip: length of the break (share),
    point: side of the point (-1 leading edge, 1 trailing); notch: t where the trailing side is chipped off;
    stump: snapped across instead of a point; small: fewer rings."""
    tint = tint or ((0.84, 1.0, 1.0) if slot == "body" else (1, 1, 1))  # brown stone looks like wood: turn it to ash
    end, sharp = (0.92, 0.94) if stump else (0.74, 0.52)
    wide = {0.0: root, 0.4: 1.0, 1 - tip: end} if small else {0.0: root, 0.08: 0.88, 0.36: 1.0, 0.64: 0.94, 1 - tip: end}
    wide = {t: v for t, v in wide.items() if t <= 1 - tip}
    ts = sorted(wide)
    if notch:
        ts = sorted(set(ts) | {notch, notch + 0.012})
    ring = [(-0.5, 0.0), (-0.16, 0.5), (0.24, 0.4), (0.5, -0.04), (0.2, -0.42), (-0.24, -0.4)]
    keys = sorted(wide)

    def broad(t):
        for a, b in zip(keys, keys[1:]):
            if t <= b:
                return lerp(wide[a], wide[b], (t - a) / (b - a))
        return wide[keys[-1]]
    verts, tones, tt = [], [], []
    stations = arc(base, direction, BACK, length, bend, curl, 0.0, roll, ts)
    for t, p, x, y, z in stations:
        cut = 0.74 if notch and t > notch + 0.005 else 1.0
        for k, (a, c) in enumerate(ring):
            r = 1 + rng.uniform(-rough, rough)
            verts.append(p + x * a * width * broad(t) * r * (cut if a > 0 else 1) + z * c * thick * r * (0.7 + 0.3 * broad(t)))
            tones.append(times(times(tint, tone * (1.0, 0.92, 0.56, 0.42, 0.45, 0.6)[k] * rng.uniform(0.85, 1.0)), key(list(shade), t)))
            tt.append(t)
    _, p, x, y, z = stations[-1]
    cut = 0.74 if notch else 1.0
    for k, (a, c) in enumerate(ring):  # the slanted break
        far = max(0.0, min(1.0, 0.5 + a * point)) ** 1.15
        along = length * tip * (far + rng.uniform(-0.05, 0.05) * (0.05 < far < 0.95))
        shrink = lerp(1.0, sharp, far)
        verts.append(p + y * along + x * (a * width * end * shrink * (cut if a > 0 else 1) - point * far * width * 0.04) + z * c * thick * lerp(0.75, 0.7 if stump else 0.12, far))
        tones.append(times(times(tint, tone * (1.0, 0.95, 0.8, 0.7, 0.6, 0.6)[k]), shade[-1]))
        tt.append(1.0)
    n = len(verts) // 6
    faces = [tuple(range(6))[::-1], tuple((n - 1) * 6 + k for k in range(6))]
    for i in range(n - 1):
        faces += [(i * 6 + k, i * 6 + (k + 1) % 6, i * 6 + 6 + (k + 1) % 6, i * 6 + 6 + k) for k in range(6)]
    w.add(slot, verts, faces, tones, weights, 12, tt)
    return stations


def thorn(w, slot, base, points, radius, weights, rng, tone=1.0, sides=5, steps=5):
    """A horn of split stone: flat hard facets, curved, sharp."""
    pts = [V(base)] + [V(base) + V(p) for p in points]
    verts, tones, faces = [], [], []
    for i in range(steps):
        t = i / steps
        p = key(pts, t)
        x, _, z = square(key(pts, t + 0.03) - key(pts, max(0, t - 0.03)), BACK)
        for k in range(sides):
            a = 2 * math.pi * k / sides + 0.3
            r = radius * (1 - t) ** 0.85 * rng.uniform(0.88, 1.1)
            verts.append(p + x * math.cos(a) * r + z * math.sin(a) * r)
            tones.append(tone * rng.uniform(0.75, 1.0) * lerp(0.6, 1.0, t))
    verts.append(pts[-1])
    tones.append(tone)
    for i in range(steps - 1):
        faces += [(i * sides + k, i * sides + (k + 1) % sides, (i + 1) * sides + (k + 1) % sides, (i + 1) * sides + k) for k in range(sides)]
    faces += [((steps - 1) * sides + k, (steps - 1) * sides + (k + 1) % sides, steps * sides) for k in range(sides)] + [tuple(range(sides))[::-1]]
    w.add(slot, verts, faces, tones, weights, 12)


def drip(w, slot, top, long, radius, weights, shade=((0.6, 0.35, 0.3), (0.7, 0.5, 0.4), 1.0)):
    """Lava that froze while it dropped: thin thread, heavy end, a point; dark above, hot below."""
    top = V(top)
    w.tube(slot, [top, top - V((0, 0, long))], [0.8 * radius, 0.4 * radius, 0.45 * radius, radius, 0.0], 4, steps=5,
           shade=list(shade), weights=weights, crease=25)


# ---- movement
def fingers(angles, backs=(18, 8, -2)):
    """Lines for aim_all that lay whole fingers: angles {chain: (link 1, 2, 3)}."""
    return [(f"{name}_{i + 1}", a, backs[i]) for name, turns in angles.items() for i, a in enumerate(turns)]


def aim_all(w, pose, table):
    """table: [(bone, angle, back) or (bone, angle, back, normal), ...], parents first."""
    for bone, angle, back, *normal in table:
        w.aim(pose, bone, way(angle, back), normal[0] if normal else BACK)
    return pose
