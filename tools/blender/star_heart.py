"""Star Heart: a giant crystal for everybody. A burning star in a broken shell of thick facets, with long shards
whose ends have come loose; the light holds the parts together.

Parts: Heart (what stays to the end), Piece1, Piece2, Piece3 (break off one after another), and the light in three
tones, for Roblox shows a Neon mesh in one colour: Crack_Deep (amber, the root), Crack (gold), Crack_Tip (pale).
"""
import math
import random

from mathutils import Vector as V

import geo
import rig
import shade

SIDES = 8
# the shell: height, half width; it leans a little
SHELL = ((0.5, 4.4), (5.0, 7.4), (11.5, 8.8), (18.5, 7.2), (24.5, 4.4), (29.0, 1.2))
LIGHT = ("Crack", "Crack_Deep", "Crack_Tip")
LEAN = V((1.6, -0.8, 0))
# facets that are gone, so that the star shows: (row, side); side 0 looks to the front
GONE = {(1, 0), (2, 1), (2, 5), (3, 7), (1, 4), (3, 3), (4, 0)}


def specs():
    shell = dict(a=0x3f62d8, b=0x1a2678, grain=0.22, crack=0.95, crack_col=0xffe9b4, crack_size=0.3, crack_width=1.2, rim=0.5, rim_col=0x8a6ae0,
                 edge=1.0, edge_col=0xcfe6ff, strata=0.0, speckle=0.35, speckle_col=0xb8d0ff, ao=0.8, top=0.4, detail=0.9,
                 low_col=0x4a1c82, low_z=20, low_mix=0.8)
    return {
        "shell": shell,
        "facet": dict(shell, a=0x7fb4f6, b=0x3c66d0, crack=0.5, speckle=0.1, low_col=0x8a50cc),
        "deep": dict(shell, a=0x1c2468, b=0x0e1138, crack=0.4, edge=0.6),
        "amber": dict(a=0xff7a14, b=0xff7010, grain=0.05, ao=0.0, top=0.0, glow=1.0),
        "star": dict(a=0xffb636, b=0xffae2e, grain=0.05, ao=0.0, top=0.0, glow=1.2),
        "pale": dict(a=0xffe9a0, b=0xffe594, grain=0.05, ao=0.0, top=0.0, glow=1.5),
    }


def corner(row, side, k=1.0):
    z, r = SHELL[row]
    rng = random.Random(row * 31 + side % SIDES)
    a = 2 * math.pi * (side + 0.5 * (row % 2)) / SIDES - math.pi / 2 - math.pi / SIDES + rng.uniform(-0.1, 0.1)
    r *= k * rng.uniform(0.9, 1.1)
    return V((math.cos(a) * r, math.sin(a) * r, z + rng.uniform(-0.9, 0.9) * (0 < row < len(SHELL) - 1))) + LEAN * (z / 35)


def owner(row, side):
    """Which part a facet belongs to: the pieces are a shoulder, a flank and a cap."""
    if row >= 3 and side in (0, 1, 2, 7):
        return "Piece1"
    if row in (1, 2, 3) and side in (4, 5, 6):
        return "Piece2"
    if row in (0, 1, 2) and side in (1, 2, 3):
        return "Piece3"
    return "Heart"


def facet(piece, pts, lift, kind):
    """A thick cut stone in place of a face of the shell: bevelled outside, narrower inside."""
    c = sum(pts, V()) / len(pts)
    n = (pts[1] - pts[0]).cross(pts[-1] - pts[0]).normalized()
    if n.dot(c - V((c.x * 0.1, c.y * 0.1, c.z))) < 0:
        n = -n
    ring = []
    up = V((0, 0, 1)) - n * n.z
    for k, h, u in ((0.4, 2.2, 1.7), (0.95, 0.0, 0.0), (0.8, -2.6, 0.0)):  # the cut face is thrust up and out, like a thorn
        ring += [c + (p - c) * k + n * (h + lift) + up * u for p in pts]
    m = len(piece.faces)
    geo.hull(piece, ring, "shell")
    for i in range(m, len(piece.faces)):  # the cut face in front is lighter
        f = piece.faces[i]
        a, b, d = (piece.verts[q] for q in f[:3])
        if (b - a).cross(d - a).normalized().dot(n) > 0.96:
            piece.kinds[i] = kind


TONES = ("amber", "star", "pale")


def tone(light, since, base, d, b, length, steps):
    """Colour the faces from `since` on by how far out they lie; one flank is a tone brighter, so each ridge shows."""
    for i in range(since, len(light.faces)):
        f = light.faces[i]
        c = sum((light.verts[q] for q in f), V()) / len(f) - base
        k = sum(c.dot(d) / length > t for t in steps) + ((c - d * c.dot(d)).dot(b) > 0)
        light.kinds[i] = TONES[min(2, k)]


def shard(piece, light, base, way, length, radius, seed, short=0.7, snap=0.62):
    """A long thorn split down its length, one half shorter than the other, with a blade of light in the split. The
    point of the longer half has snapped off with a slanting break and hangs a little askew."""
    rng = random.Random(seed)
    d, a, b = geo.frame(way)
    turn = rng.uniform(0, math.pi)
    a, b = a * math.cos(turn) + b * math.sin(turn), b * math.cos(turn) - a * math.sin(turn)
    base = V(base)
    gap = 0.16 * radius

    def width(t):
        return radius * (0.85 + 0.3 * min(1, t / 0.22) - 1.15 * max(0, t - 0.22) / 0.78)

    def cut(t, side, skew=0.0, slip=V()):
        """Half a ring: four points, the flat side toward the split."""
        w = width(t)
        out = []
        for q in (-1.5, -0.55, 0.5, 1.5):
            x, y = math.cos(q) * w, math.sin(q) * w
            out.append(base + d * (length * t + skew * y) + slip + a * side * (gap + x) + b * y)
        return out

    def half(rows, tip=None):
        pts = [q for r in rows for q in r] + ([tip] if tip else [])
        m = len(piece.kinds)
        geo.hull(piece, pts, "shell")
        for k in range(m, len(piece.kinds)):
            f = piece.faces[k]
            c = sum((piece.verts[q] for q in f), V()) / len(f)
            if (c - base - d * (c - base).dot(d)).dot(b) > 0.2 * radius:  # one flank catches the light
                piece.kinds[k] = "facet"

    skew = rng.choice((-1, 1)) * rng.uniform(0.55, 0.9)
    half([cut(0, 1), cut(0.22, 1), cut(snap, 1, skew)])
    slip = d * 1.2 + a * radius * 0.28 + b * radius * rng.uniform(-0.2, 0.2)
    half([cut(snap, 1, skew, slip)], base + d * length + slip - b * radius * 0.2)
    half([cut(0, -1), cut(0.22, -1)], base + d * length * short - a * radius * 0.5 + b * radius * rng.uniform(-0.4, 0.4))
    # the light: a thin blade in the split, thicker where the point has snapped off
    k = width(snap) * 0.5
    at = base + d * length * snap + a * (gap + k * 0.6)
    rows = [[base + d * length * t + a * x * gap * 0.9 + b * y * width(t) * 0.92 for x, y in ((1, 0), (0, 1), (-1, 0), (0, -1))] for t in (0.05, 0.22, 0.42, snap)]
    m = len(light.faces)
    geo.loft(light, rows + [[base + d * length * 0.86]], "star")
    geo.crystal(light, at - d * k * 2.2, d, k * 6.5, k * 0.75, "star", sides=4, seed=seed)
    tone(light, m, base, d, b, length, (0.4, 0.66))


def main():
    ch = rig.Character("star_heart", 40, 1024)
    ch.small_glow = True
    shade.BAKE_MARGIN = 1
    heart = ch.part("Heart", (0, 0, 0))
    centres = {"Piece1": (1, -3, 29), "Piece2": (-3, 9, 18), "Piece3": (9, 0, 10)}
    for name, at in centres.items():
        ch.part(name, at, "Heart")
    light = geo.Piece()  # all the light, given to its three meshes at the end

    # the star: the shell's shape, smaller, and rays where facets are gone
    rows = [[corner(r, s, 0.78) for s in range(SIDES)] for r in range(len(SHELL))]
    geo.loft(light, rows, "amber")
    for i in range(0, len(light.kinds), 3):  # some facets of the star shine through
        light.kinds[i] = "star"
    for row, side in GONE:
        c = sum((corner(r, s) for r, s in ((row, side), (row, side + 1), (row + 1, side), (row + 1, side + 1))), V()) / 4
        o = V((c.x, c.y, 0)).normalized()
        way, m = (o + V((0, 0, 0.35))).normalized(), len(light.faces)
        geo.crystal(light, c - o * 4, way, 8.0, 1.6, "star", sides=4, seed=row * 9 + side)
        tone(light, m, c - o * 4, way, V((-o.y, o.x, 0)), 8.0, (0.3, 0.75))
    rng = random.Random(6)
    for row in range(len(SHELL) - 1):
        for side in range(SIDES):
            if (row, side) in GONE:
                continue
            shift = 1 if row % 2 else 0
            low, high = (corner(row, side), corner(row, side + 1)), (corner(row + 1, side + shift), corner(row + 1, side + shift + 1))
            part = ch.pieces[owner(row, side)]
            lift = rng.uniform(-0.2, 1.3)
            if shift:
                facet(part, [low[0], low[1], high[0]], lift, "facet")
                facet(part, [low[1], high[1], high[0]], rng.uniform(-0.2, 1.3), "facet")
            else:
                facet(part, [low[0], low[1], high[1]], lift, "facet")
                facet(part, [low[0], high[1], high[0]], rng.uniform(-0.2, 1.3), "facet")

    # shards: five long ones that make the star's outline, each of a length of its own
    P1, P2, P3 = (ch.pieces[n] for n in ("Piece1", "Piece2", "Piece3"))
    shard(P1, light, (1.0, -0.6, 17), (0.08, -0.06, 1), 24, 4.4, 1, 0.66, 0.6)
    shard(P1, light, (3.0, -1.5, 18), (1, -0.25, 1.05), 24, 3.5, 2, 0.72, 0.62)
    shard(P2, light, (-3.0, 1.0, 14), (-1, 0.1, 0.62), 28, 3.9, 3, 0.62, 0.6)
    shard(P2, light, (-1.5, 4.0, 16), (-0.35, 1, 0.95), 21, 3.1, 4)
    shard(P3, light, (4.0, 0.0, 9), (1, 0.1, 0.24), 25, 3.6, 5, 0.6, 0.64)
    shard(P3, light, (3.0, 4.0, 9), (0.75, 0.9, 0.5), 18, 2.9, 6)
    shard(heart, light, (-3, -3.0, 9), (-0.8, -0.75, 0.32), 21, 3.2, 7, 0.68, 0.58)
    shard(heart, light, (-1.8, -2.2, 19), (-0.75, -0.45, 1), 19, 2.7, 8, 0.6, 0.64)
    shard(heart, light, (2.0, -3.6, 13), (0.45, -1, 0.42), 15, 2.4, 9)
    # thorns between them, so the middle is no barrel
    for i in range(16):
        a = 2.399 * i + 0.4
        z = 6 + 17 * ((i * 0.618) % 1)
        o = V((math.cos(a), math.sin(a), 0))
        name = min(centres, key=lambda n: (V(centres[n]) - o * 8 - V((0, 0, z))).length)
        part = ch.pieces[name] if (V(centres[name]) - o * 8 - V((0, 0, z))).length < 9 else heart
        geo.crystal(part, o * 3.6 + V((0, 0, z)) + LEAN * (z / 35), o + V((0, 0, 0.75)), rng.uniform(9.5, 14), rng.uniform(1.2, 1.9), ("facet", "shell")[i % 2], sides=5, seed=70 + i)
    # it has broken through the floor: roots all round
    for i in range(11):
        a = 2 * math.pi * i / 11 + rng.uniform(-0.2, 0.2)
        o = V((math.cos(a), math.sin(a), 0))
        geo.crystal(heart, o * rng.uniform(3.5, 5.5) + V((0, 0, 0.6)), o + V((0, 0, rng.uniform(0.25, 1.1))), rng.uniform(8, 14), rng.uniform(1.3, 2.2),
                    ("deep", "shell", "facet")[i % 3], sides=5, seed=40 + i)
    base = [V((math.cos(2 * math.pi * i / 11) * q, math.sin(2 * math.pi * i / 11) * q, h)) for i in range(11) for q, h in ((6.4 + i % 2, 0), (5.2, 1.6))]
    geo.hull(heart, base, "deep")
    for name, kind, parent in (("Crack", "star", "Heart"), ("Crack_Deep", "amber", "Crack"), ("Crack_Tip", "pale", "Crack")):
        part = ch.part(name, (0.8, -0.4, 17), parent)
        for f, k in zip(light.faces, light.kinds):
            if k == kind:
                part.add([light.verts[i] for i in f], [list(range(len(f)))], kind)
    for p in ch.pieces.values():
        for v in p.verts:
            v.z = max(0.0, v.z)
    ch.texel = {n: 0.5 for n in LIGHT}

    def pts(names):
        return [sum((p.verts[i] for i in f), V()) / len(f) for n, p in ch.pieces.items() if n in names for f in p.faces]

    ch.spills = [(pts(LIGHT), 2.6, 0xffcf70, 0.65)]
    rig.build(ch, specs())
