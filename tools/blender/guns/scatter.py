"""Flame Scatter: short double-barrelled pump shotgun that spits fire. 4.2 studs.

The helpers on top (hull, box, cut, shell, bolts) are also used by launcher.py.
"""
import math

import bmesh
import bpy

NAME = "Flame Scatter"


def hull(kit, name, slot, stations, bevel=0.025):
    """Body along X with an eight-sided section: stations (x, z low, z high, half width low, half width high, corner low, corner high)."""
    bm = bmesh.new()
    rings = []
    for x, z0, z1, w0, w1, c0, c1 in stations:
        half = [(w0 - c0, z0), (w0, z0 + c0), (w1, z1 - c1), (w1 - c1, z1)]
        rings.append([bm.verts.new((x, y, z)) for y, z in half + [(-y, z) for y, z in reversed(half)]])
    for a, b in zip(rings, rings[1:]):
        for i in range(8):
            bm.faces.new((a[i], a[(i + 1) % 8], b[(i + 1) % 8], b[i]))
    bm.faces.new(rings[0])
    bm.faces.new(list(reversed(rings[-1])))
    return kit._object(name, slot, bm, bevel, 1)


def box(kit, name, slot, x, y, z, bevel=0.0, lean=0.0):
    """Block from (low, high) pairs; lean shifts its top along X."""
    return kit.plate(name, slot, [(x[0], z[0]), (x[1], z[0]), (x[1] + lean, z[1]), (x[0] + lean, z[1])], y[1] - y[0], (y[0] + y[1]) / 2, bevel)


def cut(kit, ob, *cutters, bevel=0.0):
    """Takes the cutters out of a piece made without bevel, then chamfers the result."""
    for c in cutters:
        kit._apply(c)
        mod = ob.modifiers.new("cut", "BOOLEAN")
        mod.operation, mod.solver, mod.object = "DIFFERENCE", "EXACT", c
        kit._apply(ob)
        kit.objects.remove(c)
        bpy.data.objects.remove(c)
    if bevel:
        mod = ob.modifiers.new("bevel", "BEVEL")
        mod.width, mod.segments, mod.limit_method, mod.angle_limit = bevel, 1, "ANGLE", math.radians(28)
    return ob


def shell(kit, name, slot, section, xs, holes, thick, rake=0.0):
    """Bent sheet along X: section [(y, z), ...] outside line, xs the cross lines, holes {(strip, column)} left open; rake leans it."""
    bm = bmesh.new()
    mid = sum(p[1] for p in section) / len(section)
    n, m = len(section), len(xs)
    cy, cz = 0.0, min(p[1] for p in section)
    outer, inner = [], []
    for y, z in section:
        length = math.hypot(y - cy, z - cz) or 1
        iy, iz = y - (y - cy) / length * thick, z - (z - cz) / length * thick
        outer.append([bm.verts.new((x + (z - mid) * rake, y, z)) for x in xs])
        inner.append([bm.verts.new((x + (z - mid) * rake, iy, iz)) for x in xs])
    solid = {(i, j) for i in range(n - 1) for j in range(m - 1)} - set(holes)
    for i, j in solid:
        ring = [(i, j), (i, j + 1), (i + 1, j + 1), (i + 1, j)]
        bm.faces.new([outer[a][b] for a, b in ring])
        bm.faces.new([inner[a][b] for a, b in reversed(ring)])
        for (a, b), beside in zip(zip(ring, ring[1:] + ring[:1]), ((i - 1, j), (i, j + 1), (i + 1, j), (i, j - 1))):
            if beside not in solid:
                bm.faces.new((outer[a[0]][a[1]], inner[a[0]][a[1]], inner[b[0]][b[1]], outer[b[0]][b[1]]))
    return kit._object(name, slot, bm, 0, 1)


def across(kit, name, slot, x, z, radius, y, sides=6):
    """Round piece along Y (bolts, pins, drums) from y[0] to y[1]."""
    ob = kit.lathe(name, slot, [(y[0], radius), (y[1], radius)], sides)
    return kit.move(ob, (x, 0, z), (0, 0, 90))


def both(kit, name, make):
    """A piece for +Y and its mirror as one piece."""
    a = make()
    return kit.join(name, a, kit.mirror(a, "mirror"))


def sharpen(kit, ob, x, y, share):
    """Narrows a piece towards the line y ahead of x, so a plate ends in a point."""
    kit._apply(ob)
    end = max(v.co.x for v in ob.data.vertices)
    for v in ob.data.vertices:
        if v.co.x > x:
            v.co.y = y + (v.co.y - y) * (1 - (1 - share) * (v.co.x - x) / (end - x))
    return ob


def build(kit):
    axis = 0.98
    # ---- receiver: narrow at the stock, widening into the trunnion that carries both barrels
    r = hull(kit, "Receiver", "body", [
        (-0.66, 0.62, 1.10, 0.20, 0.22, 0.06, 0.08), (-0.46, 0.48, 1.22, 0.29, 0.31, 0.07, 0.12), (0.52, 0.48, 1.24, 0.31, 0.34, 0.07, 0.13),
        (0.86, 0.46, 1.36, 0.42, 0.54, 0.10, 0.20), (1.10, 0.52, 1.36, 0.42, 0.56, 0.10, 0.20)], 0)
    cut(kit, r, box(kit, "c", "body", (0.60, 0.65), (-1, 1), (0.3, 2), lean=0.12), bevel=0.022)

    def side():
        p = kit.plate("p", "second", [(-0.42, 0.60), (0.30, 0.56), (0.50, 0.66), (0.62, 1.00), (0.54, 1.09), (0.08, 1.09), (-0.02, 1.02), (-0.42, 1.02)], 0.09, 0.345, 0)
        return cut(kit, p, box(kit, "c", "body", (0.10, 0.48), (0, 1), (0.80, 0.98), lean=0.05), bevel=0.02)
    both(kit, "SidePlates", side)
    both(kit, "Bolts", lambda: kit.join("b", *[across(kit, "b", "metal", x, z, 0.05, (0.34, 0.415)) for x, z in ((-0.32, 0.70), (-0.32, 0.93), (0.38, 0.68))]))

    # ---- fuel cell on the spine
    kit.lathe("FuelCell", "glass", [(-0.36, 0.17), (0.34, 0.17)], 10, z=1.37)
    caps = [kit.lathe("c", "metal", p, 10, z=1.37) for p in (
        [(-0.54, 0.12), (-0.48, 0.20), (-0.34, 0.20), (-0.32, 0.17)], [(0.32, 0.17), (0.34, 0.20), (0.46, 0.20), (0.56, 0.12)])]
    kit.join("CellCaps", *caps)
    kit.lathe("FuelCore", "light", [(-0.34, 0.07), (0.34, 0.07)], 6, z=1.37)
    cage = [kit.lathe("r", "body", [(x, 0.225), (x + 0.10, 0.225)], 10, z=1.37, hole=0.165) for x in (-0.16, 0.07)]
    cage += [box(kit, "k", "body", (-0.5, 0.5), (s * 0.19 - 0.05, s * 0.19 + 0.05), (1.14, 1.30), 0.02) for s in (-1, 1)]
    kit.join("CellCage", *cage)

    # ---- barrels, tube, heat shield, muzzle
    b = [kit.lathe("b", "metal", [(1.0, 0.235), (2.20, 0.235), (2.20, 0.13), (2.34, 0.13)], 10, s * 0.25, axis) for s in (-1, 1)]
    b.append(hull(kit, "core", "metal", [(0.40, 0.52, 1.18, 0.28, 0.30, 0.07, 0.12), (1.0, 0.52, 1.28, 0.38, 0.48, 0.10, 0.18)], 0))
    b += [box(kit, "bolt", "metal", (0.0, 0.50), (s * 0.335 - 0.02, s * 0.335 + 0.02), (0.78, 1.0)) for s in (-1, 1)]
    b += [across(kit, "h", "metal", 0.20, 0.90, 0.04, y) for y in ((0.34, 0.52), (-0.52, -0.34))]
    b.append(kit.lathe("t", "metal", [(1.0, 0.13), (2.26, 0.13), (2.32, 0.09)], 8, 0, 0.60))
    kit.join("Barrels", *b)
    xs = [1.08, 1.17, 1.29, 1.38, 1.50, 1.59, 1.71, 1.80, 1.92, 2.02]
    section = [(-0.56, 0.76), (-0.58, 0.85), (-0.58, 1.08), (-0.40, 1.29), (-0.20, 1.33), (0.20, 1.33), (0.40, 1.29), (0.58, 1.08), (0.58, 0.85), (0.56, 0.76)]
    shell(kit, "HeatShield", "body", section, xs, {(s, c) for s in (1, 2, 6, 7) for c in (1, 3, 5, 7)}, 0.05, 0.35)
    both(kit, "Embers", lambda: box(kit, "e", "light", (1.14, 1.90), (0.47, 0.50), (0.93, 1.05)))
    both(kit, "HotSeam", lambda: kit.plate("h", "light", [(0.613, 0.56), (0.673, 0.56), (0.71, 1.08), (0.65, 1.08)], 0.06, 0.345, 0))

    m = hull(kit, "MuzzleBlock", "second", [
        (2.12, 0.70, 1.26, 0.48, 0.48, 0.12, 0.14), (2.20, 0.62, 1.34, 0.55, 0.55, 0.14, 0.18), (2.32, 0.62, 1.34, 0.55, 0.55, 0.14, 0.18), (2.56, 0.54, 1.42, 0.66, 0.66, 0.18, 0.22)], 0)
    notch = [kit.plate("c", "metal", [(2.0, axis + up * 0.30), (2.8, axis + up * 0.22), (2.8, axis + up * 0.6), (2.0, axis + up * 0.6)], 0.16) for up in (1, -1)]
    cut(kit, m, *notch, bevel=0.02)
    cut(kit, m, *[kit.lathe("c", "metal", [(2.0, 0.21), (2.36, 0.21), (2.7, 0.27)], 12, s * 0.28, axis) for s in (-1, 1)])
    teeth = []
    for y in (-0.32, 0.32):  # one big hooked fang over and under each barrel, one at each side
        for up in (1, -1):
            o = [(2.26, 0.33), (2.36, 0.46), (2.56, 0.53), (2.74, 0.38), (2.60, 0.38), (2.50, 0.34)]
            teeth.append(sharpen(kit, kit.plate("t", "metal", [(x, axis + up * z) for x, z in o], 0.26, y, 0.025), 2.48, y, 0.25))
    for s in (-1, 1):
        o = kit.plate("t", "metal", [(2.26, 0.52), (2.36, 0.64), (2.56, 0.75), (2.74, 0.60), (2.60, 0.62), (2.50, 0.56)], 0.30, 0, 0.025)
        sharpen(kit, o, 2.48, 0, 0.25)
        teeth.append(kit.move(o, (0, 0, axis), (90 * s, 0, 0)))
    kit.join("MuzzleTeeth", *teeth)
    kit.join("Throats", *[kit.lathe("l", "light", [(2.22, 0.205), (2.27, 0.205)], 12, s * 0.28, axis) for s in (-1, 1)])

    # ---- pump fore-end
    p = hull(kit, "Pump", "second", [
        (1.16, 0.34, 0.76, 0.26, 0.36, 0.08, 0.05), (1.28, 0.14, 0.78, 0.29, 0.43, 0.10, 0.05), (1.88, 0.20, 0.78, 0.29, 0.43, 0.10, 0.05), (2.08, 0.42, 0.76, 0.24, 0.36, 0.08, 0.05)], 0)
    grooves = []
    for i in range(3):
        x = 1.36 + i * 0.19
        grooves += [box(kit, "g", "second", (x, x + 0.08), (0.34 * s - 0.05 + 0.05 * s, 0.34 * s + 0.05 + 0.05 * s), (0.05, 0.64), lean=0.08) for s in (-1, 1)]
    cut(kit, p, *grooves, bevel=0.018)

    # ---- grip, trigger, guard
    g = kit.plate("Grip", "second", [
        (0.32, 0.52), (0.24, 0.24), (0.27, 0.12), (0.15, -0.12), (0.17, -0.24), (0.04, -0.54), (-0.40, -0.44), (-0.27, -0.05), (-0.22, 0.22), (-0.40, 0.40), (-0.42, 0.52)], 0.38, 0, 0.06)
    panel = both(kit, "panel", lambda: kit.plate("p", "second", [
        (0.10, 0.24), (0.12, 0.12), (0.01, -0.12), (0.02, -0.24), (-0.06, -0.40), (-0.27, -0.35), (-0.16, -0.05), (-0.10, 0.18)], 0.07, 0.185, 0))
    kit.join("Grip", g, panel)
    kit.plate("GripCap", "metal", [(0.06, -0.52), (0.03, -0.64), (-0.44, -0.53), (-0.42, -0.42)], 0.44, 0, 0.03)
    kit.plate("TriggerGuard", "metal", [
        (0.18, 0.0), (0.74, 0.0), (0.98, 0.20), (0.98, 0.54), (0.86, 0.54), (0.86, 0.26), (0.70, 0.12), (0.18, 0.12)], 0.20, 0, 0.025)
    kit.plate("Trigger", "metal", [(0.40, 0.52), (0.58, 0.52), (0.55, 0.38), (0.49, 0.28), (0.55, 0.18), (0.44, 0.20), (0.38, 0.34)], 0.10, 0, 0)

    # ---- stubby stock
    s = kit.plate("Stock", "body", [(-0.50, 1.12), (-0.50, 0.62), (-0.74, 0.50), (-1.36, 0.16), (-1.42, 0.22), (-1.42, 1.18), (-0.80, 1.18)], 0.42, 0, 0)
    cut(kit, s, kit.plate("c", "body", [(-0.80, 0.72), (-1.22, 0.48), (-1.22, 0.78), (-0.86, 0.84)], 1, 0, 0), bevel=0.045)
    hull(kit, "CheekRest", "second", [(-1.37, 1.04, 1.27, 0.25, 0.17, 0.02, 0.07), (-0.86, 1.04, 1.27, 0.25, 0.17, 0.02, 0.07), (-0.70, 1.06, 1.16, 0.22, 0.17, 0.02, 0.03)], 0.015)
    pad = kit.plate("ButtPad", "metal", [(-1.36, 0.12), (-1.44, 0.12), (-1.50, 0.40), (-1.49, 1.04), (-1.44, 1.22), (-1.36, 1.22)], 0.34, 0, 0.04)
    kit._apply(pad)
    cut(kit, pad, *[box(kit, "c", "metal", (-1.7, -1.45), (-1, 1), (z, z + 0.06)) for z in (0.36, 0.52, 0.68, 0.84)])

    # ---- rail and sights
    rail = [box(kit, "r", "metal", (0.80, 1.98), (-0.11, 0.11), (1.30, 1.39))]
    rail += [box(kit, "r", "metal", (0.84 + i * 0.16, 0.92 + i * 0.16), (-0.14, 0.14), (1.37, 1.45)) for i in range(7)]
    rail += [kit.plate("r", "metal", [(0.70, 1.36), (0.92, 1.36), (0.86, 1.66), (0.76, 1.66)], 0.07, y, 0.012) for y in (-0.13, 0.13)]
    rail.append(kit.plate("r", "metal", [(1.84, 1.38), (2.10, 1.38), (2.08, 1.64), (2.00, 1.64)], 0.08, 0, 0.012))
    kit.join("RailSights", *rail)
    dots = [box(kit, "d", "light", (0.72, 0.765), (y - 0.025, y + 0.025), (1.57, 1.63)) for y in (-0.13, 0.13)]
    dots.append(box(kit, "d", "light", (1.97, 2.005), (-0.03, 0.03), (1.56, 1.63)))
    dots.append(kit.lathe("d", "light", [(-0.57, 0.07), (-0.52, 0.07)], 8, z=1.37))
    kit.join("SightDots", *dots)

    kit.point("Muzzle", 2.72, 0, axis)
    kit.point("LeftGrip", 1.62, 0, 0.46)
    kit.point("Cell", 0, 0, 1.37)
