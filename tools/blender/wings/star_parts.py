"""Shared shapes of the Celestial Planet wings: broken rocks with fire inside, silver rods between stars, rings, planets, eyes,
and the six palettes (until they are in guns/kit.py). Call start(w, style) first."""
import math

import bmesh
from mathutils import Vector, noise

from bird_parts import star
from kit import BACK, PALETTES, key, lerp, line, smooth, square, times, way

V = Vector
STARS = {  # body, second, light: the same three as in guns/kit.py
    "comet": ((82, 80, 98), (228, 194, 134), (96, 172, 204)),
    "starlight": ((212, 218, 232), (62, 68, 124), (166, 176, 204)),
    "supernova": ((222, 226, 240), (178, 44, 122), (204, 160, 108)),
    "eclipse": ((26, 23, 33), (70, 52, 60), (204, 122, 44)),
    "seraph": ((250, 243, 228), (216, 156, 58), (204, 52, 38)),
    "ancient_star": ((198, 144, 70), (36, 50, 118), (134, 184, 204)),
}
for _name, _colours in STARS.items():
    PALETTES.setdefault(_name, _colours)


def start(w, style):
    w.style = style
    w.notes["palette"] = [list(c) for c in PALETTES[w.name]]


def ball(level):
    """Points and triangles of a round body made of triangles: 20, 80, 320."""
    bm = bmesh.new()
    bmesh.ops.create_icosphere(bm, subdivisions=level, radius=1)
    bm.verts.index_update()
    result = [v.co.copy() for v in bm.verts], [tuple(v.index for v in f.verts) for f in bm.faces]
    bm.free()
    return result


def rock(w, slot, centre, radius, weights, rough=0.22, level=2, stretch=(1, 1, 1), shade=(0.5, 1.0), light=V((-0.2, -0.7, 0.7))):
    """A lump of stone with hard facets; shade: at the side away from `light` and at the lit side."""
    points, faces = ball(level)
    seed = V((w.rng.uniform(0, 50), w.rng.uniform(0, 50), w.rng.uniform(0, 50)))
    s = V(stretch)
    verts = [V(centre) + p * s * radius * (1 + rough * 1.6 * noise.noise(p * 1.7 + seed)) for p in points]
    w.add(slot, verts, faces, [lerp(shade[0], shade[1], 0.5 + 0.5 * p.dot(light.normalized())) for p in points], weights, 5)


def crust(w, slot, centre, radius, pieces, weights, gap=0.06, deep=0.62, rough=0.2, level=2, stretch=(1, 1, 1), shade=(0.45, 1.0), leave=(), light=V((-0.2, -0.7, 0.7))):
    """The shell of a rock broken into pieces; between them one looks inside. leave: numbers of pieces that are missing;
    weights: as usual, or a function(number, direction) that gives them."""
    points, faces = ball(level)
    seed = V((w.rng.uniform(0, 50), w.rng.uniform(0, 50), w.rng.uniform(0, 50)))
    size = [radius * (1 + rough * 1.6 * noise.noise(p * 1.7 + seed)) for p in points]
    turn = w.rng.random() * 6
    seeds = []
    for i in range(pieces):  # spread evenly over the ball
        h = 1 - 2 * (i + 0.5) / pieces
        a = turn + i * 2.399963
        r = math.sqrt(1 - h * h)
        seeds.append(V((r * math.cos(a), h, r * math.sin(a))))
    s, c = V(stretch), V(centre)
    for i, d in enumerate(seeds):
        if i in leave:
            continue
        mine = [f for f in faces if max(range(pieces), key=lambda k: seeds[k].dot(sum((points[v] for v in f), V())) + 0.05 * math.sin(7 * k)) == i]
        if not mine:
            continue
        used = sorted({v for f in mine for v in f})
        at = {v: k for k, v in enumerate(used)}
        n = len(used)
        middle = sum((points[v] for v in used), V()) / n
        rim = {}
        for f in mine:
            for a, b in zip(f, f[1:] + f[:1]):
                rim[(a, b)] = (b, a) not in rim
                if (b, a) in rim:
                    rim[(b, a)] = False
        edges = [e for e, open_ in rim.items() if open_]
        border = {v for e in edges for v in e}

        def put(v, share):
            p = points[v] * size[v] * share
            if v in border:
                p = p.lerp(middle * radius * share, gap)
            return c + (p + d * radius * gap * 0.6) * s
        verts = [put(v, 1.0) for v in used] + [put(v, deep) for v in used]
        tris = [tuple(at[v] for v in f) for f in mine] + [tuple(n + at[v] for v in reversed(f)) for f in mine]
        tris += [(at[b], at[a], n + at[a], n + at[b]) for a, b in edges]
        tones = [lerp(shade[0], shade[1], 0.5 + 0.5 * points[v].dot(light.normalized())) for v in used]
        w.add(slot, verts, tris, tones + [t * 0.5 for t in tones], weights(i, d) if callable(weights) and not isinstance(weights, str) else weights, 5)


def shard(w, slot, base, direction, length, width, weights, normal=BACK, thick=0.3, waist=0.3, lean=0.0, shade=(0.55, 1.0)):
    """A flat splinter with a ridge: 12 triangles, a point at both ends. waist: where it is widest; lean: how far the ridge lies to one side."""
    x, y, z = square(direction, normal)
    p, m, a = V(base), V(base) + y * length * waist, width / 2
    verts = [p, m - x * a, m + z * a * thick + x * a * lean, m + x * a + y * length * 0.08, m - z * a * thick + x * a * lean, p + y * length]
    tone = lerp(shade[0], shade[1], waist)
    w.add(slot, verts, [(0, 1, 2), (0, 2, 3), (0, 3, 4), (0, 4, 1), (5, 2, 1), (5, 3, 2), (5, 4, 3), (5, 1, 4)],
          [shade[0], times(tone, 0.8), tone, times(tone, 0.7), times(tone, 0.6), shade[1]], weights, 5)


def rod(w, slot, a, b, radius, weights, sides=4, shade=1.0, gap=0.0, crease=50):
    """A straight bar from a to b, shorter by `gap` at both ends."""
    a, b = V(a), V(b)
    d = (b - a).normalized() * gap
    w.tube(slot, [a + d, b - d], radius, sides, steps=1, shade=shade, weights=weights, crease=crease, turn=math.pi / 4)


def hoop(centre, axis, radius, angles, up=V((0, 0, 1)), flat=1.0):
    """Points on a circle about an axis; angles in degrees, 0 towards `up`, growing to the outside of the wing (seen from behind)."""
    x, y, z = square(up, axis)
    return [V(centre) + y * math.cos(math.radians(a)) * radius + x * math.sin(math.radians(a)) * radius * flat for a in angles]


def band(w, slot, centre, axis, radius, wide, thick, weights, n=24, a=0.0, b=360.0, up=V((0, 0, 1)), shade=1.0, side=0.7):
    """A flat ring (or a part of it, from angle a to b) that stands on edge like the hoop of a barrel: wide along the axis, thick outward."""
    x, y, z = square(up, axis)
    whole = abs(b - a) >= 359.9
    count = n if whole else n + 1
    verts, tones, faces = [], [], []
    for i in range(count):
        q = math.radians(a + (b - a) * i / n)
        d = y * math.cos(q) + x * math.sin(q)
        for r, h, t in ((radius + thick / 2, wide / 2, 1.0), (radius + thick / 2, -wide / 2, 0.8), (radius - thick / 2, -wide / 2, side), (radius - thick / 2, wide / 2, side)):
            verts.append(V(centre) + d * r + z * h)
            tones.append(times(key(shade, i / n) if isinstance(shade, list) else shade, t))
    for i in range(n):
        j = (i + 1) % count
        faces += [(i * 4 + k, i * 4 + (k + 1) % 4, j * 4 + (k + 1) % 4, j * 4 + k) for k in range(4)]
    if not whole:
        faces += [(3, 2, 1, 0), tuple(n * 4 + k for k in range(4))]
    w.add(slot, verts, faces, tones, weights, 30)


def globe(w, slot, centre, radius, weights, sides=8, rings=4, axis=V((0.25, -0.2, 1)), shade=(0.45, 1.0), light=V((-0.3, -0.7, 0.7))):
    """A smooth small planet, dark on the side away from `light`."""
    x, y, z = square(axis, BACK)
    c = V(centre)
    verts, faces = [c - y * radius], []
    for i in range(1, rings):
        h = -math.cos(math.pi * i / rings)
        r = math.sin(math.pi * i / rings)
        verts += [c + (y * h + (x * math.cos(2 * math.pi * k / sides) + z * math.sin(2 * math.pi * k / sides)) * r) * radius for k in range(sides)]
    verts.append(c + y * radius)
    end = len(verts) - 1
    for k in range(sides):
        m = (k + 1) % sides
        faces += [(0, 1 + m, 1 + k), (end, 1 + (rings - 2) * sides + k, 1 + (rings - 2) * sides + m)]
        for i in range(rings - 2):
            faces.append((1 + i * sides + k, 1 + i * sides + m, 1 + (i + 1) * sides + m, 1 + (i + 1) * sides + k))
    tones = [lerp(shade[0], shade[1], smooth(0.5 + 0.55 * (v - c).normalized().dot(light.normalized()))) for v in verts]
    w.add(slot, verts, faces, tones, weights, 80)


def two(a, b):
    """Weights of a bar whose ends belong to two bones."""
    return a if a == b else (lambda p, t: {a: 1 - t, b: t})


def disc(w, slot, centre, axis, radius, dome, weights, n=12, half=False, thick=0.08, shade=(1.0, 0.7)):
    """A round lens; shade: middle and edge. half: only the right half, with a flat wall on the middle plane (the left wing brings the other)."""
    x, y, z = square((0, 0, 1), axis)
    c = V(centre)
    out = -x if x.x < 0 else x
    span = math.pi if half else 2 * math.pi
    count = n + 1 if half else n
    rim = [c + (y * math.cos(span * i / n) + out * math.sin(span * i / n)) * radius for i in range(count)]
    verts = [c + z * dome, c - z * thick] + [p + z * thick / 2 for p in rim] + [p - z * thick / 2 for p in rim]
    a, b = 2, 2 + count
    faces = []
    for i in range(n):
        j = (i + 1) % count
        faces += [(0, a + i, a + j), (1, b + j, b + i), (a + i, b + i, b + j, a + j)]
    if half:
        faces.append((0, a + n, b + n, 1, b, a))
    w.add(slot, verts, faces, [shade[0], shade[1] * 0.6] + [shade[1]] * count + [shade[1] * 0.6] * count, weights, 40)


def eye(w, centre, along, normal, long, high, weights, lid="second", n=6, brow=0.0):
    """An open eye: a heavy lid round a white-hot ball, a dark ring and a dark pupil in it. along: from corner to corner."""
    x, y, z = square(along, normal)
    c = V(centre)

    def edge(k, share, h):
        """Loop round an almond; k: 0 .. 2n - 1."""
        q = math.pi * k / n
        s = math.cos(q)
        up = math.sin(q) * high / 2 * (1 - 0.25 * s * s)
        return c + y * s * long / 2 * share - x * up * (share if share < 1 else share * 1.05) * (1.0 + brow * (math.sin(q) > 0)) + z * h
    m = 2 * n
    loops = [[edge(k, 1.22, -0.03) for k in range(m)], [edge(k, 1.2, 0.05) for k in range(m)], [edge(k, 0.98, 0.17) for k in range(m)], [edge(k, 0.84, 0.05) for k in range(m)], [edge(k, 0.84, -0.03) for k in range(m)]]
    verts = [p for loop in loops for p in loop]
    faces = [(i * m + k, i * m + (k + 1) % m, ((i + 1) % 5) * m + (k + 1) % m, ((i + 1) % 5) * m + k) for i in range(5) for k in range(m)]
    w.add(lid, verts, faces, [t for t in (0.5, 0.75, 1.0, 0.45, 0.3) for _ in range(m)], weights, 30)
    ball_ = [edge(k, 0.9, 0.02) for k in range(m)]
    w.add("light", [c + z * (0.05 + 0.16 * high), c - z * 0.02] + ball_, [f for k in range(m) for f in ((0, 2 + k, 2 + (k + 1) % m), (1, 2 + (k + 1) % m, 2 + k))], [1.0, 0.6] + [0.75] * m, weights, 60)
    r = high * 0.36
    top = c + z * (0.05 + 0.16 * high)
    for slot, size, h, tone in ((lid, 1.0, 0.0, 0.28), ("light", 0.72, 0.03, 1.0), (lid, 0.42, 0.06, 0.06)):
        w.lathe(slot, [(-0.08, r * size), (h, r * size * 0.94)], top, z, 8, tone, weights)


def swing(w, pose, turns):
    """Turns bones to the back like doors, counted from their rest place: {bone: degrees}, parents first. All keeps its height and its face."""
    for bone, a in turns.items():
        c, s = math.cos(math.radians(a)), math.sin(math.radians(a))
        rest = w.bones[bone]["rest"]
        w.aim(pose, bone, *(V((v.x * c + v.y * s, v.y * c - v.x * s, v.z)) for v in (rest.col[1], rest.col[2])))
    return pose


def flat(back):
    """The normal of a blade that points `back` degrees to the back and still shows its face behind the player."""
    b = math.radians(back)
    return V((-math.sin(b), -math.cos(b), 0))


def near(w, chain, place):
    """The weights that a place has on a chain, for a whole stiff piece."""
    mine = w.follow(chain)(V(place), 0)
    return lambda p, t: mine


__all__ = ["BACK", "V", "band", "ball", "crust", "disc", "eye", "flat", "globe", "hoop", "key", "lerp", "line", "math", "near", "rock", "rod", "shard", "smooth", "square", "star", "start", "swing", "times", "two", "way"]
