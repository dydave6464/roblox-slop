"""Shared shapes of the Toxic Planet wings, on top of dragon_parts.py: gills, sacs, floating spores, vines that twist, and the six palettes
(until they are in guns/kit.py). Call start(w, style) first."""
import math

from mathutils import Vector

from dragon_parts import Sheet, aim_all, blend, drip, horn, thorn
from kit import BACK, PALETTES, arc, key, lerp, line, smooth, square, times, way

V = Vector
DOWN = V((0, 0, -1))
TOXIC = {  # body, second, light: the same three as in guns/kit.py
    "spore": ((186, 170, 96), (74, 44, 84), (170, 204, 74)),
    "venom": ((38, 40, 46), (84, 40, 128), (112, 204, 34)),
    "pandemic": ((78, 34, 110), (34, 20, 44), (176, 204, 30)),
    "blight": ((86, 78, 70), (104, 104, 46), (204, 190, 60)),
    "hydra": ((132, 158, 62), (56, 30, 80), (204, 178, 36)),
    "ancient_toxic": ((176, 128, 56), (50, 50, 44), (88, 204, 52)),
}
for _name, _colours in TOXIC.items():
    PALETTES.setdefault(_name, _colours)


def start(w, style):
    w.style = style
    w.notes["palette"] = [list(c) for c in PALETTES[w.name]]


def gill(w, sheet, slot, u, t0, t1, high, wide, shade=(0.35, 1.0), steps=3):
    """A blade that stands on a sheet along its length, like the gills under a mushroom."""
    verts, tones, ws, faces = [], [], [], []
    ts = [lerp(t0, t1, i / steps) for i in range(steps + 1)]
    for i, t in enumerate(ts):
        p, q, weight = sheet.at(u, t)
        t_ = min(0.95, t)
        d = (sheet.at(u, t_ + 0.05)[0] - sheet.at(u, max(0, t_ - 0.05))[0]).normalized()
        side = q.cross(d).normalized()
        f = i / steps
        h = key(high, f)
        b = key(wide, f) / 2
        verts += [p - side * b - q * 0.03, p + side * b - q * 0.03, p + q * h]
        c = lerp(shade[0], shade[1], f)
        tones += [times(c, 0.6), times(c, 0.6), c]
        ws += [weight] * 3
    for i in range(steps):
        faces += [(i * 3 + k, i * 3 + (k + 1) % 3, i * 3 + 3 + (k + 1) % 3, i * 3 + 3 + k) for k in range(3)]
    faces += [(2, 1, 0), tuple(steps * 3 + k for k in range(3))]
    w.add(slot, verts, faces, tones, lambda p, i: ws[i], 30, list(range(len(verts))))


def sac(w, slot, place, radius, weights, direction=DOWN, long=1.25, sides=6, shade=(0.6, 1.0, 0.75), flat=1.0):
    """A swollen drop: 5 rings, pointed at both ends."""
    x, y, z = square(direction, BACK)
    place = V(place)
    verts, tones, faces = [place - y * radius * long], [shade[0]], []
    rings = ((-0.55, 0.72), (0.05, 1.0), (0.62, 0.7))
    for n, (h, r) in enumerate(rings):
        for k in range(sides):
            a = 2 * math.pi * (k + 0.5 * (n % 2)) / sides
            verts.append(place + y * h * radius * long + (x * math.cos(a) + z * math.sin(a) * flat) * radius * r)
            tones.append(lerp(shade[0], shade[1], 0.5 + 0.5 * math.sin(a)) if n < 2 else shade[2])
    verts.append(place + y * radius * long)
    tones.append(shade[2])
    end = len(verts) - 1
    for k in range(sides):
        m = (k + 1) % sides
        faces += [(0, 1 + m, 1 + k), (end, 1 + 2 * sides + k, 1 + 2 * sides + m)]
        for n in range(2):
            a, b = 1 + n * sides, 1 + (n + 1) * sides
            if n % 2:
                faces += [(a + k, a + m, b + m), (a + k, b + m, b + k)]
            else:
                faces += [(a + k, a + m, b + k), (a + m, b + m, b + k)]
    w.add(slot, verts, faces, tones, weights, 50)


class Net(Sheet):
    """An insect's wing: glass on two chains of bones along its edges, crossed by veins that zigzag from cell to cell.
    lead, hind: points of both edges; rows: places of the long veins, 0 front .. 1 hind edge; steps: cells along the wing;
    cut(i): how far the hind edge is drawn in at step i; wild: how uneven the cells are."""

    def __init__(self, w, lead, hind, rows, steps, cut, name="", links=4, parent="arm1", belly=0.2, wild=0.25, bones=("lead", "hind"), thick=0.035, delay=0.0):
        lead, hind = [V(p) for p in lead], [V(p) for p in hind]
        self.lead, self.hind, self.steps = lead, hind, steps
        self.names = [name + b for b in bones]
        w.chain(self.names[0], [key(lead, i / links) for i in range(links + 1)], parent, "skin", stiffness=(0.95, 0.75), delay=(0.02 + delay, 0.12 + delay))
        w.chain(self.names[1], [key(hind, i / links) for i in range(links + 1)], parent, "skin", stiffness=(0.8, 0.5), delay=(0.06 + delay, 0.2 + delay))
        fa, fb = w.follow(self.names[0]), w.follow(self.names[1])
        r = w.rng
        off = {(n, i): (r.uniform(-1, 1) * wild, r.uniform(-1, 1) * wild) for n in range(1, len(rows) - 1) for i in range(1, steps)}
        gaps = [min(rows[n] - rows[n - 1], rows[n + 1] - rows[n]) if 0 < n < len(rows) - 1 else 0 for n in range(len(rows))]

        def place(u, t):
            n, i = rows.index(u), round(t * steps)
            du, dt = off.get((n, i), (0, 0))
            u, t = u + du * gaps[n] + 0.25 * gaps[n] * (-1) ** i, t + dt / steps
            if n == len(rows) - 1:
                u = 1 - cut(i)
            return key(lead, t).lerp(key(hind, t), u) - BACK * belly * math.sin(math.pi * u) * math.sin(math.pi * min(1, t * 1.1))

        def weigh(u, t):
            return blend((fa(key(lead, t), t), 1 - u), (fb(key(hind, t), t), u))
        super().__init__(w, (place, weigh), rows, [0.3 / steps] + [i / steps for i in range(1, steps)] + [1 - 0.25 / steps], thick=thick)

    def veins(self, slot, wide, thin, rise=0.05, first=1, tone=0.9, skip=()):
        """All veins between the edges: long ones get thinner to the end and backwards; a cross vein at every cell (row, step) not in skip."""
        rows, n_ = self.us, len(self.us)
        for n in range(1, n_ - 1):
            big = lerp(wide, thin, (n - 1) / max(1, n_ - 3))
            self.strip(slot, [(rows[n], t) for t in self.ts], lambda t, big=big: lerp(big, 0.35 * big, t), tone, rise)
        for n in range(n_ - 1):
            for i in range(first + (n % 2), self.steps - 1, 2):
                if (n, i) not in skip:
                    self.strip(slot, [(rows[n], self.ts[i]), (rows[n + 1], self.ts[i])], [thin * 1.1, thin * 0.8], tone, rise * 0.7)

    def pool(self, slot, n, i, long=2, low=0.86, wide=0.22, shade=1.0):
        """What has gathered in the lower corner of a cell."""
        a, b = lerp(self.us[n], self.us[n + 1], low), self.ts
        t0, t1 = b[i], b[min(len(b) - 1, i + long)]
        self.strip(slot, [(a, lerp(t0, t1, f)) for f in (0.12, 0.35, 0.65, 0.88)], [0.0, wide, wide * 0.8, 0.0], shade, rise=0.05)


def crumb(w, slot, place, size, weights, shade=1.0):
    """A spore or a drop that floats free: 8 triangles."""
    place, r = V(place), w.rng
    axes = square(V((r.uniform(-1, 1), r.uniform(-1, 1), r.uniform(-1, 1))), BACK)
    verts = [place + a * size * s * r.uniform(0.75, 1.25) for a in axes for s in (1, -1)]
    faces = [(a, b, c) for a in (0, 1) for b in (2, 3) for c in (4, 5)]
    w.add(slot, verts, faces, [times(shade, 1.0 if i % 2 else 0.75) for i in range(6)], weights, 5)


def sting(w, slot, p, out, along, size, thick, weights, shade=(0.5, 1.0), sides=5, steps=5):
    """A hooked thorn: leaves the surface straight along `out`, then bends to `along`."""
    horn(w, slot, V(p) - out * 0.05, [out * size * 0.36, out * size * 0.7 + along * size * 0.14, out * size * 0.88 + along * size * 0.6], thick, weights, sides, steps, shade)


def slime(w, top, long, radius, weights):
    drip(w, "light", top, long, radius, weights, ((0.5, 0.55, 0.5), (0.7, 0.75, 0.7), 1.0))


def pustule(w, place, radius, weights, direction=DOWN, shell="second", ribs=4):
    """A glowing sac that has grown out of a vein: a dark skin holds its upper half, ribs run down over it."""
    x, y, z = square(direction, BACK)
    place = V(place)
    sac(w, "light", place, radius, weights, direction, 1.2, 6, ((0.5, 0.45, 0.4), 1.0, (0.75, 0.8, 0.7)))
    top = place - y * radius * 1.3
    for k in range(ribs):  # the first lies towards the player: the sac looks like the eye of a cat
        a = 2 * math.pi * k / ribs + math.pi / 2
        side = x * math.cos(a) + z * math.sin(a)
        horn(w, shell, top, [side * radius * 0.85 + y * radius * 0.45, side * radius * 1.12 + y * radius * 1.25, side * radius * 0.6 + y * radius * 2.25], radius * 0.36, weights, 3, 4, (0.5, 0.95))


def vine(w, points, radius, weights, strands=3, turns=2.0, steps=20, sides=4, slot="body", core="light", glow=(0.0, 0.8), tone=1.0, tight=0.62, inner=4):
    """Wood twisted from strands round a core of light: it shines through the gaps between glow[0] and glow[1] of the length. radius: function of t."""
    pts = [V(p) for p in points]
    weights = w._weights(weights)
    stations = line(pts, [i / steps for i in range(steps + 1)])
    for s in range(strands):
        path = []
        for t, p, x, _, z in stations:
            a = 2 * math.pi * (turns * t + s / strands)
            path.append(p + (x * math.cos(a) + z * math.sin(a)) * radius(t) * tight * min(1.0, 6 * (1 - t)))
        k = (1.0, 0.8, 0.9)[s % 3] * tone
        w.tube(slot, path, lambda t: max(0.004, radius(t) * 0.56 * (1 - 0.95 * smooth(6 * t - 5))), sides, steps=steps, shade=lambda t, k=k: lerp(0.62, 1.0, t) * k, weights=weights,
               crease=50, turn=0.6)
    if core:
        a, b = glow
        n = max(3, round(steps * (b - a) * 0.6))
        w.tube(core, [key(pts, lerp(a, b, i / n)) for i in range(n + 1)], lambda t: max(0.004, radius(lerp(a, b, t)) * 0.52 * min(1, 8 * (1 - t))), inner, steps=n,
               shade=lambda t: lerp(1.0, 0.45, smooth(t)), weights=weights)
    return stations


def swing(w, pose, table, normal_turn=0.0):
    """Turns whole wings like a door about the upright axis: [(bone, angle, back)], parents first; what hangs down keeps hanging down."""
    for bone, angle, back in table:
        a, b, c = math.radians(angle), math.radians(back), math.radians(back + normal_turn)
        w.aim(pose, bone, V((math.cos(a) * math.cos(b), -math.cos(a) * math.sin(b), math.sin(a))), V((-math.sin(c), -math.cos(c), 0)))
    return pose


def door(w, pose, table):
    """swing() with angles counted from the rest place: [(bone, degrees up, back)]."""
    for bone, up, back in table:
        d = w.bones[bone]["tail"] - w.bones[bone]["head"]
        swing(w, pose, [(bone, math.degrees(math.atan2(d.z, math.hypot(d.x, d.y))) + up, back)])
    return pose


def hang(w, pose, names):
    """Drops and sacs point to the ground again, whatever the wing does."""
    for name in names:
        w.aim(pose, name, DOWN, BACK)
    return pose


def curve(points, n):
    return [key([V(p) for p in points], i / n) for i in range(n + 1)]


__all__ = ["BACK", "DOWN", "Net", "Sheet", "V", "aim_all", "arc", "blend", "crumb", "curve", "door", "drip", "gill", "hang", "horn", "key", "lerp", "line", "math", "pustule", "sac", "slime", "smooth", "square", "start", "sting", "swing",
           "thorn", "times", "vine", "way"]
