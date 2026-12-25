"""Shared shapes of the crystal family: cut stones whose every facet has its own painted light, blades that are clear at the end,
and panes between lead lines. Call install(w) first; shapes made with cut() keep one tone a facet (the kit alone paints corners)."""
import math

from mathutils import Vector

from kit import BACK, arc, key, lerp, rgb, smooth, square, times

V = Vector
SUN = V((-0.42, -0.72, 0.62)).normalized()
RAINBOW = ((1.0, 0.74, 0.9), (0.8, 0.78, 1.0), (0.92, 0.84, 1.0), (0.68, 1.0, 0.97), (0.72, 0.88, 1.0))  # the fire inside a diamond, very light


def install(w):
    """From now on the meshes of this wing take the facet tones."""
    w.facets = {}
    plain = w._mesh

    def mesh(name, parts, *rest):
        ob = plain(name, parts, *rest)
        paint = ob.data.color_attributes["Col"].data
        i = 0
        for shape in parts:
            tones = w.facets.get(id(shape))
            for k in range(len(shape[2])):
                if tones:
                    for at in ob.data.polygons[i].loop_indices:
                        c = paint[at].color_srgb
                        paint[at].color_srgb = [min(1, a * b) for a, b in zip(c, (*tones[k], 1))]
                i += 1
        return ob
    w._mesh = mesh


def cut(w, slot, verts, faces, shades, weights, low=0.5, high=1.0, jitter=0.1, fire=0.0, ts=None, sun=SUN):
    """A closed solid with hard facets. low, high: tone of a facet turned away from the light and into it (the front side has a light of its own); fire: share of the
    facets with a hint of another colour."""
    w.add(slot, verts, faces, shades, weights, 1.0, ts)
    shape = w.shapes[-1]
    known, tones = {}, []
    for a, b, c in shape[2]:
        n = (shape[1][b] - shape[1][a]).cross(shape[1][c] - shape[1][a]).normalized()
        name = tuple(round(x, 1) for x in n)
        if name not in known:
            light = lerp(low, high, smooth(0.5 + 0.62 * max(n.dot(sun), 0.85 * V((n.x, -n.y, n.z)).dot(sun)))) * (1 - jitter * w.rng.random())
            known[name] = times(light, w.rng.choice(RAINBOW) if w.rng.random() < fire else 1.0)
        tones.append(known[name])
    w.facets[id(shape)] = tones
    return shape


def rings(w, slot, loops, shades, weights, hoop=False, **light):
    """Solid through loops of points; a loop of one point is a sharp end. shades: one a loop, or one a point; hoop: the last loop
    joins the first (a rim with a hole)."""
    verts, tones, faces, starts = [], [], [], []
    for loop, tone in zip(loops, shades):
        starts.append((len(verts), len(loop)))
        verts += loop
        tones += tone if isinstance(tone, list) else [tone] * len(loop)
    for (a, na), (b, nb) in zip(starts, starts[1:] + (starts[:1] if hoop else [])):
        n = max(na, nb)
        for k in range(n):
            m = (k + 1) % n
            if na == 1:
                faces.append((a, b + m, b + k))
            elif nb == 1:
                faces.append((a + k, a + m, b))
            else:
                faces.append((a + k, a + m, b + m, b + k))
    for (a, n), turn in ((starts[0], -1), (starts[-1], 1)):
        if n > 1 and not hoop:
            faces.append([a + k for k in range(n)][::turn])
    return cut(w, slot, verts, faces, tones, weights, **light)


def gem(w, slot, base, direction, length, width, weights, part=(0.0, 1.0), profile=(0.3, 0.8, 1.0, 0.84, 0.0), at=(0.0, 0.2, 0.5, 0.8, 1.0),
        thick=0.14, table=0.34, zigzag=0.16, slant=0.12, normal=BACK, bend=0.0, curl=0.0, roll=0.0, shade=(0.45, 1.0), edge=1.0, grow=1.0, skew=0.0, **light):
    """A feather cut from crystal: 5 sides (two bevels and a table to the player, a keel in front). The table swings from side to
    side by `zigzag`, so neighbouring facets never have the same light. part: only this piece of it (opaque root, clear end);
    slant: how far the point sits off the middle, to the leading side; grow: makes a piece a little thicker or thinner;
    skew: the cut between two pieces runs slanted (in widths).
    Returns its loops; the first point of each lies on the leading edge."""
    ts = sorted({part[0], part[1], *(t for t in at if part[0] + 0.03 < t < part[1] - 0.03)})
    keys = list(shade)
    loops, tones = [], []

    def wide(t):
        for (a, p), (b, q) in zip(zip(at, profile), zip(at[1:], profile[1:])):
            if t <= b:
                return lerp(p, q, (t - a) / (b - a))
        return profile[-1]
    for t, p, x, y, z in arc(base, direction, normal, length, bend, curl, 0, roll, ts):
        a = wide(t) * width / 2 * grow
        off = -slant * width * smooth((t - 0.5) / 0.5)
        c = key(keys, t)
        if a < 0.012:
            loops.append([p + x * off])
            tones.append(times(c, edge))
            continue
        near = min(range(len(at)), key=lambda k: abs(at[k] - t))
        swing = zigzag * a * (1 if near % 2 else -1)
        h = thick * min(1, 0.45 + a / width) * grow
        if skew and t in part and 0 < t < 1:
            lean = [y * skew * width * k for k in (-0.5, -0.32, 0.12, 0.5, 0.0)]
        else:
            lean = [V()] * 5
        loops.append([q + l for q, l in zip([p + x * (off - a), p + x * (off + swing - a * table) + z * h * 0.55, p + x * (off + swing + a * table) + z * h * 0.5,
                      p + x * (off + a), p + x * (off - swing) - z * h * 0.5], lean)])
        tones.append([times(c, edge), c, c, times(c, edge), times(c, 0.85)])
    rings(w, slot, loops, tones, weights, **light)
    return loops


def spike(w, slot, base, direction, length, width, weights, sides=6, shoulder=0.7, flat=0.8, slant=0.25, foot=0.6, normal=BACK, turn=0.3, shade=(0.4, 1.0), **light):
    """A grown crystal: uneven sides, a slanted point."""
    x, y, z = square(direction, normal)
    o = V(base)
    turns = [turn + 2 * math.pi * (k + 0.22 * w.rng.uniform(-1, 1)) / sides for k in range(sides)]

    def loop(h, r, lean=0.0):
        return [o + y * (h + lean * math.cos(a)) * length + (x * math.cos(a) + z * math.sin(a) * flat) * width / 2 * r for a in turns]
    lean = min(0.1, 0.25 * width / length)
    return rings(w, slot, [loop(0, foot), loop(shoulder, 1.0, lean), [o + y * length + x * slant * width / 2]],
                 [shade[0], lerp(shade[0], shade[1], shoulder), shade[1]], weights, **light)


def brilliant(w, slot, centre, normal, radius, weights, sides=8, height=0.42, depth=0.5, turn=0.0, up=V((0, 0, 1)), long=1.0, shade=(0.6, 1.0), **light):
    """A round cut diamond that looks along `normal`; long: stretched along `up`."""
    z = V(normal).normalized()
    y = (V(up) - z * z.dot(V(up))).normalized()
    x = y.cross(z)

    def ring(r, h, half):
        return [V(centre) + (x * math.cos(a) + y * math.sin(a) * long) * r + z * h for a in (turn + 2 * math.pi * (k + half) / sides for k in range(sides))]
    return rings(w, slot, [[V(centre) - z * depth * radius], ring(radius, 0, 0), ring(radius * 0.88, height * radius * 0.55, 0.5), ring(radius * 0.6, height * radius, 0)],
                 [shade[0], shade[0], shade[1], 1.0], weights, **light)


# ---- stained glass and insect wings
def lattice(rays, strips, extra=None):
    """Cells between rays. rays: functions s (0..1) -> point; strips: for each gap the cross lines [(s on this ray, s on the next, bulge), ...]
    in order; extra: {ray: more points on it}. Returns (cells, long lines, cross lines); a cell is {loop, strip, step, s}."""
    marks = [set((extra or {}).get(i, ())) for i in range(len(rays))]
    for c, lines in enumerate(strips):
        for one in lines:
            marks[c].add(one[0])
            marks[c + 1].add(one[1])
    cells, cross = [], []

    def bow(c, one):
        a, b = rays[c](one[0]), rays[c + 1](one[1])
        if len(one) < 3 or not one[2]:
            return []
        middle = (one[0] + one[1]) / 2 + one[2]
        return [(rays[c](middle) + rays[c + 1](middle)) / 2] if (a - b).length > 0.05 else []
    for c, lines in enumerate(strips):
        for i, (one, two) in enumerate(zip(lines, lines[1:])):
            loop = [rays[c](s) for s in sorted(m for m in marks[c] if one[0] <= m <= two[0])] + bow(c, two) + \
                   [rays[c + 1](s) for s in sorted((m for m in marks[c + 1] if one[1] <= m <= two[1]), reverse=True)] + bow(c, one)
            clean = [p for k, p in enumerate(loop) if (p - loop[k - 1]).length > 0.02]
            if len(clean) > 2:
                cells.append({"loop": clean, "strip": c, "step": i, "s": (one[0] + one[1] + two[0] + two[1]) / 4})
        for one in lines:
            a, b = rays[c](one[0]), rays[c + 1](one[1])
            if (a - b).length > 0.05:
                cross.append(([a, *bow(c, one), b], c, one))
    return cells, [[r(s) for s in sorted(m)] for r, m in zip(rays, marks)], cross


def pane(w, slot, loop, weights, rise=0.08, shrink=0.02, middle=1.0, rim=0.7, apex=(0.0, 0.0), normal=BACK, **light):
    """One pane of cut glass: facets from its rim to a point on each face. rim: one tone or a list with one a corner."""
    c = sum(loop, V()) / len(loop)
    long = max((p - c).length for p in loop)
    n = V(normal).normalized()
    top = c + (loop[0] - c) * apex[0] + (loop[len(loop) // 2] - c) * apex[1]
    ring = [p + (c - p) * min(0.3, shrink / max(0.01, (p - c).length)) for p in loop]
    rise = min(rise, long * 0.4)
    verts = [top + n * rise, *ring, top - n * rise]
    faces = []
    m = len(ring)
    for k in range(m):
        a, b = 1 + k, 1 + (k + 1) % m
        faces += [(0, a, b), (m + 1, b, a)]
    return cut(w, slot, verts, faces, [middle] + (rim if isinstance(rim, list) else [rim] * m) + [times(middle, 0.9)], weights, **light)


def wire(w, slot, points, radius, weights, flat=0.8, normal=BACK, shade=1.0, sides=4):
    """A straight-edged line through points: lead, vein."""
    w.tube(slot, points, radius, sides, normal, len(points) - 1, flat, shade, weights=weights, crease=30)


def tint(*c):
    """0..255 colour as a tint."""
    return rgb(tuple(x / 255 for x in c))


def rock(w, slot, centre, along, size, weights, sides=7, normal=BACK, rough=0.16, shade=(0.6, 1.0), **light):
    """A broken stone. size: (across, along, deep) from side to side."""
    x, y, z = square(along, normal)
    turn = w.rng.random() * 6
    loops = []
    for h, r in ((-0.5, 0.42), (-0.2, 0.96), (0.22, 1.0), (0.5, 0.5)):
        loop = []
        for k in range(sides):
            a = turn + 2 * math.pi * k / sides
            q = r * (1 + rough * w.rng.uniform(-1, 1))
            loop.append(V(centre) + x * math.cos(a) * size[0] / 2 * q + z * math.sin(a) * size[2] / 2 * q + y * size[1] * (h + 0.1 * rough * w.rng.uniform(-4, 4)))
        loops.append(loop)
    return rings(w, slot, loops, [lerp(shade[0], shade[1], i / 3) for i in range(4)], weights, **light)
