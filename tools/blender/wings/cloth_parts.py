"""Cloth and light for Void, Galaxy and Nebula: surfaces from a function place(u, t), silk ribbons whose colour runs from one slot
into the other, rags with a torn hem, stars. All closed thin solids, see README.md."""
import math

from mathutils import Quaternion, Vector

from kit import BACK, key, lerp, line, smooth, times, way

V = Vector


def even(n, a=0.0, b=1.0):
    return [a + (b - a) * i / n for i in range(n + 1)]


def along(names, t):
    """Weights of a chain by the share t of its length, soft around every joint."""
    c = max(0.0, min(len(names) - 1, t * len(names) - 0.5))
    i = min(int(c), len(names) - 2) if len(names) > 1 else 0
    f = smooth(c - i)
    return {names[i]: 1.0} if f < 0.01 or len(names) == 1 else {names[i]: 1 - f, names[i + 1]: f}


def sheet(w, slot, place, us, ts, shade=1.0, weights=None, thick=0.03, lift=0.0, rim=False, crease=50.0, back=0.8, facing=BACK):
    """A thin solid on the surface place(u, t). us: list or function(t) -> list of the same length (at least 3), ts: list.
    shade(u, t); weights(u, t) or anything the kit takes; thick: number or function(u, t); lift: off the surface towards `facing`;
    rim=False: knife edge, 4 triangles a cell; rim=True: an edge as thick as the rest, for a layer that lies on another one.
    back: tone of the front side, that the player sees only when he turns round."""
    if len(ts) == 2:
        ts = [ts[0], sum(ts) / 2, ts[1]]
    rows = [us(t) if callable(us) else us for t in ts]
    m, n = len(ts), len(rows[0])
    e = 2e-3
    top, bottom, shades, at = [], [], [], []
    for j, t in enumerate(ts):
        for i, u in enumerate(rows[j]):
            p = place(u, t)
            du, dt = place(u + e, t) - place(u - e, t), place(u, min(1, t + e)) - place(u, max(0, t - e))
            z = du.cross(dt)
            z = z.normalized() if z.length > 1e-12 else V(facing)
            top.append((p, z))
            shades.append(shade(u, t) if callable(shade) else shade)
            at.append((u, t))
    middle = top[(m // 2) * n + n // 2][1]
    s = 1 if middle.dot(V(facing)) > 0 else -1
    verts, tones, params, front, behind = [], [], [], {}, {}
    for k, ((p, z), c, (u, t)) in enumerate(zip(top, shades, at)):
        j, i = divmod(k, n)
        h = (thick(u, t) if callable(thick) else thick) / 2
        border = i in (0, n - 1) or j in (0, m - 1)
        front[k] = len(verts)
        verts.append(p + z * s * (lift + (0 if border and not rim else h)))
        tones.append(c)
        params.append((u, t))
        if border and not rim:
            behind[k] = front[k]
        else:
            behind[k] = len(verts)
            verts.append(p + z * s * (lift - h))
            tones.append(times(c, back))
            params.append((u, t))
    faces = []
    for j in range(m - 1):
        for i in range(n - 1):
            q = (j * n + i, j * n + i + 1, (j + 1) * n + i + 1, (j + 1) * n + i)
            if (i == n - 2) != (j == m - 2) and (i, j) in ((n - 2, 0), (0, m - 2)):  # a cut between two points of the edge would close the solid
                parts = (q[0], q[1], q[3]), (q[1], q[2], q[3])
            elif (i, j) in ((0, 0), (n - 2, m - 2)):
                parts = (q[0], q[1], q[2]), (q[0], q[2], q[3])
            else:
                parts = (q,)
            for f in parts:
                faces += [tuple(front[a] for a in f), tuple(behind[a] for a in reversed(f))]
    if rim:
        ring = list(range(n)) + [j * n + n - 1 for j in range(1, m)] + [(m - 1) * n + i for i in range(n - 2, -1, -1)] + [j * n for j in range(m - 2, 0, -1)]
        for a, b in zip(ring, ring[1:] + ring[:1]):
            faces.append((front[b], front[a], behind[a], behind[b]))
    if callable(weights) and getattr(weights, "by_place", False):
        hang = lambda p, q: weights(*q)  # noqa: E731
    else:
        hang = weights
    w.add(slot, verts, faces, tones, hang, crease, params)


def by(function):
    """Marks weights(u, t) for sheet()."""
    def f(u, t):
        return function(u, t)
    f.by_place = True
    return f


def silk_place(points, width, normal=BACK, twist=0.0, cup=0.0, folds=0.0, waves=2.0, phase=0.0, lead=0.5):
    """The surface of a ribbon. width, twist (degrees), cup (share of the width) may be keys; folds: studs of soft waves across the run."""
    def place(u, t):
        _, p, x, y, z = line(points, [t], normal)[0]
        q = Quaternion(y, math.radians(key(twist, t)))
        x, z = q @ x, q @ z
        wide = max(0.02, key(width, t))
        a = u - lead
        return p + x * a * wide + z * (key(cup, t) * wide * (4 * (u - 0.5) ** 2 - 0.5) + key(folds, t) * math.sin(2 * math.pi * (waves * t + phase) + 2.4 * u))
    return place


def silk(w, place, names, steps=16, split=None, one="body", two="second", tone_one=1.0, tone_two=1.0, rim=0.1, rim_tone=1.0, start=0.0, end=1.0, thick=0.03,
         cells=2, weights=None):
    """A ribbon: slot `one` on the side u = 0 and `two` on the side u = 1 of the line split(t); where the line reaches a side the other slot fills the whole width.
    A thin edge of light along u = 0. tones: functions (u, t)."""
    ts = even(steps, start, end)
    hang = weights or by(lambda u, t: along(names, t))
    split = split or (lambda t: 1.0)
    rim_at = rim if callable(rim) else (lambda t: rim)

    def cut(t):
        return max(0.0, min(1.0, split(t)))
    both = [t for t in ts if cut(t) > 0.03], [t for t in ts if cut(t) < 0.97]
    for slot, own, tone, low, high in ((one, both[0], tone_one, lambda t: rim_at(t), cut), (two, both[1], tone_two, lambda t: max(rim_at(t), cut(t)), lambda t: 1.0)):
        if len(own) > 1:
            sheet(w, slot, place, lambda t: even(cells, low(t), max(high(t), low(t) + 0.02)), own, tone, hang, thick)
    if rim:
        sheet(w, "light", place, lambda t: even(2, -0.01, rim_at(t) + 0.01), ts, rim_tone, hang, thick * 1.3)


def star(w, slot, centre, size, normal=BACK, points=4, inner=0.3, thick=0.1, turn=0.0, shade=1.0, weights=None, up=V((0, 0, 1)), long=1.0):
    """A star with a raised middle on both sides: 4 * points triangles. long: the upright rays are longer."""
    z = V(normal).normalized()
    y = (V(up) - z * z.dot(V(up))).normalized()
    x = y.cross(z)
    c = V(centre)
    verts, tones, faces = [c + z * thick / 2, c - z * thick / 2], [shade, shade], []
    n = 2 * points
    for k in range(n):
        a = math.radians(turn) + 2 * math.pi * k / n
        r = size * (inner if k % 2 else (long if k % 4 == 0 else 1.0))
        verts.append(c + (y * math.cos(a) + x * math.sin(a)) * r)
        tones.append(times(shade, 0.8))
    for k in range(n):
        a, b = 2 + k, 2 + (k + 1) % n
        faces += [(0, a, b), (1, b, a)]
    w.add(slot, verts, faces, tones, weights, 5)


def bow(w, pose, chain, ways, normal=BACK):
    """Points the links of a chain: ways = [(angle, back), ...] or keys over the chain."""
    names = w.chains[chain]
    for i, b in enumerate(names):
        u = i / max(1, len(names) - 1)
        a = key([V((*q, 0)) for q in ways], u)
        w.aim(pose, b, way(a[0], a[1]), normal)


def rag(w, slot, place, names, reach, shade=1.0, steps=7, start=0.0, thick=0.04, lift=0.0, glow=None, wide=0.05, weights=None, glow_from=0.0):
    """Cloth with a torn hem: reach = the length at each of the columns (2 a tooth: notch, tip, notch, tip, notch ...).
    glow: tone(t) of a burning edge along u = 0 and along one flank of every tooth."""
    n = len(reach) - 1
    hang = weights or (lambda t: along(names, t))

    def length(u):
        x = max(0.0, min(1.0, u)) * n
        i = min(int(x), n - 1)
        return lerp(reach[i], reach[i + 1], x - i)

    def at(u, t):
        return place(u, start + (length(u) - start) * t)
    sheet(w, slot, at, even(n), even(steps), shade if callable(shade) else (lambda u, t: shade), by(lambda u, t: hang(start + (length(u) - start) * t)), thick, lift, crease=30)
    if glow:
        def side(u, t):
            return at(wide * (u - 0.25) * (1.4 - t), lerp(glow_from, 1.0, t))
        sheet(w, "light", side, even(2), even(steps), lambda u, t: glow(lerp(glow_from, 1.0, t)), by(lambda u, t: hang(start + (reach[0] - start) * lerp(glow_from, 1.0, t))), thick * 1.5, lift)
        for i in range(1, n, 2):  # from the tip of a tooth back to the notch behind it
            tip, notch = (i / n, reach[i]), ((i + 1) / n, reach[i + 1])

            def flank(u, t, tip=tip, notch=notch):
                k = lerp(notch[1], tip[1], t)
                return place(lerp(notch[0], tip[0], t) - (1 - u) * wide * 1.7 * (1.15 - t), k - 0.02 * (1 - u) * (1 - t) + 0.004 * u)
            sheet(w, "light", flank, even(2), even(3), lambda u, t: glow(lerp(0.7, 1.0, t)), by(lambda u, t, tip=tip, notch=notch: hang(lerp(notch[1], tip[1], t))), thick * 1.5, lift)


def slit(w, place, names, u, a, b, size, shade=1.0, thick=0.07, steps=5, lean=0.0, weights=None):
    """A long tear in the cloth with light behind it: from t = a to b at u, `size` (share of the width) wide in the middle."""
    def at(v, t):
        return place(u + lean * (t - 0.5) + (v - 0.5) * (0.012 + size * math.sin(math.pi * min(1, t * 1.02)) ** 1.5), lerp(a, b, t))
    hang = weights or (lambda t: along(names, t))
    sheet(w, "light", at, even(2), even(steps), shade if callable(shade) else (lambda v, t: shade), by(lambda v, t: hang(lerp(a, b, t))), thick)
