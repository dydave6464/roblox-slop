"""Blade Rifle: angular assault rifle, long barrel in a cut-out shroud, a blade under the muzzle, curved magazine, skeleton stock.

The shape helpers below (slab, loft, strip and so on) are also used by gatling.py.
"""
import math

import bmesh
from mathutils import Vector
from mathutils.geometry import delaunay_2d_cdt

NAME = "Blade Rifle"
BORE = 0.74


# ---- shape helpers
def inset(outline, d):
    """The outline moved inwards by d (outwards when negative), with mitred corners."""
    n = len(outline)
    area = sum(outline[i][0] * outline[(i + 1) % n][1] - outline[(i + 1) % n][0] * outline[i][1] for i in range(n))
    s = 1 if area > 0 else -1
    normals = []
    for i in range(n):
        (ax, az), (bx, bz) = outline[i], outline[(i + 1) % n]
        length = math.hypot(bx - ax, bz - az)
        normals.append((-(bz - az) / length * s, (bx - ax) / length * s))
    result = []
    for i in range(n):
        (ax, az), (bx, bz) = normals[i - 1], normals[i]
        k = d / max(0.35, 1 + ax * bx + az * bz)
        result.append((outline[i][0] + (ax + bx) * k, outline[i][1] + (az + bz) * k))
    return result


def _inside(x, z, loop):
    hit = False
    for (ax, az), (bx, bz) in zip(loop, loop[1:] + loop[:1]):
        if (az > z) != (bz > z) and x < ax + (z - az) / (bz - az) * (bx - ax):
            hit = not hit
    return hit


def _fill(bm, loops):
    """Triangles between the first loop and the others, which are holes."""
    verts = [v for loop in loops for v in loop]
    flat = [[(v.co.x, v.co.z) for v in loop] for loop in loops]
    edges, start = [], 0
    for loop in loops:
        edges += [(start + i, start + (i + 1) % len(loop)) for i in range(len(loop))]
        start += len(loop)
    points, _, faces, source, _, _ = delaunay_2d_cdt([Vector(p) for loop in flat for p in loop], edges, [], 0, 1e-6)
    assert len(points) == len(verts), "outline and holes touch"
    for face in faces:
        x, z = (sum(points[i][k] for i in face) / len(face) for k in (0, 1))
        if _inside(x, z, flat[0]) and not any(_inside(x, z, hole) for hole in flat[1:]):
            bm.faces.new([verts[source[i][0]] for i in face])


def solid(kit, name, slot, layers):
    """layers: [(y, [loop, ...]), ...], the first loop of each is the outside, the others are holes."""
    bm = bmesh.new()
    made = [[[bm.verts.new((x, y, z)) for x, z in loop] for loop in loops] for y, loops in layers]
    for a, b in zip(made, made[1:]):
        for la, lb in zip(a, b):
            for i in range(len(la)):
                j = (i + 1) % len(la)
                bm.faces.new((la[i], la[j], lb[j], lb[i]))
    for loops in (made[0], made[-1]):
        if len(loops) == 1:
            bm.faces.new(loops[0])
        else:
            _fill(bm, loops)
    return kit._object(name, slot, bm, 0, 1)


def slab(kit, name, slot, outline, width, cham=0.04, y=0.0, holes=()):
    """A side outline through the gun with a clear chamfer on both faces; holes: outlines cut right through."""
    loops = [outline, *holes]
    small = [inset(outline, cham)] + [inset(h, -cham * 0.7) for h in holes]
    if not cham:
        return solid(kit, name, slot, [(y - width / 2, loops), (y + width / 2, loops)])
    return solid(kit, name, slot, [(y - width / 2, small), (y - width / 2 + cham, loops),
                                    (y + width / 2 - cham, loops), (y + width / 2, small)])


def blade(kit, name, slot, outline, width, grind, y=0.0):
    """Ground to an edge all around, `width` thick in the middle."""
    flat = inset(outline, grind)
    return solid(kit, name, slot, [(y - width / 2, [flat]), (y, [outline]), (y + width / 2, [flat])])


def ribbon(points, thick):
    """Outline of a band along the points."""
    left, right = [], []
    for i, (x, z) in enumerate(points):
        ax, az = points[max(0, i - 1)]
        bx, bz = points[min(len(points) - 1, i + 1)]
        length = math.hypot(bx - ax, bz - az)
        nx, nz = -(bz - az) / length * thick / 2, (bx - ax) / length * thick / 2
        left.append((x + nx, z + nz))
        right.append((x - nx, z - nz))
    return left + right[::-1]


def strip(kit, name, slot, points, thick, width, y=0.0, cham=0.0):
    return slab(kit, name, slot, ribbon(points, thick), width, cham, y)


def loft(kit, name, slot, stations, y=0.0, bevel=0.0):
    """Eight-sided body along X; stations: (x, half width, bottom, top, chamfer below, chamfer above)."""
    bm = bmesh.new()
    rings = []
    for x, w, lo, hi, cb, ct in stations:
        section = ((w, lo + cb), (w, hi - ct), (w - ct, hi), (-w + ct, hi), (-w, hi - ct), (-w, lo + cb), (-w + cb, lo), (w - cb, lo))
        rings.append([bm.verts.new((x, y + a, b)) for a, b in section])
    for a, b in zip(rings, rings[1:]):
        for i in range(8):
            bm.faces.new((a[i], a[(i + 1) % 8], b[(i + 1) % 8], b[i]))
    bm.faces.new(rings[0])
    bm.faces.new(rings[-1][::-1])
    return kit._object(name, slot, bm, bevel, 1)


def across(kit, name, slot, x, z, radius, width, sides=6, y=0.0):
    """A round pin or bolt across the gun."""
    ob = kit.lathe(name, slot, [(-width / 2, radius * 0.75), (-width / 2 + 0.02, radius), (width / 2 - 0.02, radius), (width / 2, radius * 0.75)], sides)
    return kit.move(ob, offset=(x, y, z), turn=(0, 0, 90))


def rail(kit, name, slot, x0, x1, z, width, step=0.15, high=0.07):
    """Toothed mounting rail."""
    outline = [(x0, z)]
    x = x0
    while x + step * 0.6 <= x1 + 1e-6:
        outline += [(x, z + high), (x + step * 0.55, z + high), (x + step * 0.55, z + high * 0.45), (x + step, z + high * 0.45)]
        x += step
    outline[-1] = (outline[-2][0] + 0.01, z + high * 0.45)
    outline.append((outline[-1][0], z))
    return slab(kit, name, slot, outline, width, 0)


# ---- the gun
def build(kit):
    J = kit.join

    # receiver: slim angular body, armour in two plates with a slanted gap, window of the energy cell in the front one
    loft(kit, "receiver", "body", [(-0.60, 0.13, 0.58, 0.88, 0.04, 0.05), (-0.36, 0.22, 0.48, 0.99, 0.06, 0.10),
                                   (0.90, 0.23, 0.48, 1.00, 0.06, 0.10), (1.18, 0.17, 0.54, 0.96, 0.05, 0.07)], bevel=0.015)
    J("armour", slab(kit, "a1", "body", [(-0.01, 0.48), (0.17, 0.92), (0.60, 0.92), (0.66, 0.86), (0.94, 0.86), (1.12, 0.74), (0.96, 0.48)],
                     0.60, 0.05, holes=[[(0.18, 0.58), (0.26, 0.75), (0.84, 0.75), (0.76, 0.58)]]),
      slab(kit, "a2", "body", [(-0.36, 0.56), (-0.24, 0.90), (0.10, 0.90), (-0.08, 0.47), (-0.28, 0.47)], 0.56, 0.04))
    J("lower", slab(kit, "w1", "second", [(-0.52, 0.62), (-0.44, 0.42), (0.60, 0.40), (0.68, 0.18), (1.24, 0.25), (1.34, 0.44), (1.22, 0.60)], 0.42, 0.05),
      slab(kit, "w2", "second", [(0.80, 0.42), (0.78, 0.26), (1.14, 0.30), (1.20, 0.42)], 0.48, 0.03))

    # grip, trigger
    slab(kit, "grip", "second", [(-0.42, 0.46), (0.34, 0.46), (0.22, 0.24), (0.12, 0.10), (0.10, -0.10), (-0.03, -0.46), (-0.09, -0.52), (-0.36, -0.54), (-0.42, -0.44),
                                 (-0.27, -0.05), (-0.21, 0.20), (-0.36, 0.36)], 0.30, 0.07)
    J("grip_panels", slab(kit, "g0", "metal", [(-0.43, -0.47), (-0.02, -0.45), (-0.03, -0.54), (-0.40, -0.57)], 0.27, 0.03),
      *[slab(kit, f"g{i}", "metal", [(-0.19 - i * 0.04, 0.15 - i * 0.12), (0.09 - i * 0.035, 0.19 - i * 0.12), (0.075 - i * 0.035, 0.12 - i * 0.12),
                                     (-0.20 - i * 0.04, 0.08 - i * 0.12)], 0.32, 0.01) for i in range(1, 5)])
    J("trigger", strip(kit, "t1", "metal", [(0.17, 0.06), (0.32, -0.03), (0.58, -0.01), (0.71, 0.10), (0.73, 0.30)], 0.06, 0.16, cham=0.015),
      strip(kit, "t2", "metal", [(0.42, 0.44), (0.47, 0.28), (0.45, 0.18), (0.38, 0.09)], 0.07, 0.10, cham=0.01))

    # magazine: curved, ribbed, with a metal floor plate
    arc = [(0.0, 0.34), (0.03, 0.12), (0.09, -0.10), (0.18, -0.32), (0.30, -0.54)]
    front, back = [(1.13 + x, z + 0.03) for x, z in arc], [(0.79 + x * 1.12, z - 0.02) for x, z in arc]
    slab(kit, "magazine", "second", [(0.84, 0.20), (1.08, 0.22), (1.15, -0.08), (1.24, -0.28), (1.35, -0.47), (1.13, -0.53), (1.01, -0.32), (0.92, -0.12)], 0.33, 0.04)
    J("mag_metal", slab(kit, "m0", "metal", back + front[::-1], 0.26, 0.05), slab(kit, "m1", "metal", [(1.08, -0.53), (1.42, -0.45), (1.50, -0.56), (1.46, -0.61), (1.10, -0.68)], 0.34, 0.04),
      *[slab(kit, f"m{i}", "metal", [(x, z), (x + 0.10, z + 0.02), (x + 0.12, z - 0.04), (x + 0.02, z - 0.06)], 0.30, 0.01)
        for i, (x, z) in enumerate([(1.10, 0.10), (1.15, -0.04), (1.21, -0.18), (1.28, -0.32)], 2)])

    # energy cell and the glowing lines of the back half
    J("cell", *[kit.lathe(f"e{s}", "glass", [(0.25, 0.05), (0.29, 0.075), (0.74, 0.075), (0.78, 0.05)], 8, z=0.665, y=s * 0.225) for s in (-1, 1)])
    lines = [kit.lathe(f"l{s}", "light", [(0.29, 0.025), (0.74, 0.025)], 6, z=0.665, y=s * 0.262) for s in (-1, 1)]
    lines += [strip(kit, f"n{s}", "light", [(-0.045, 0.50), (0.125, 0.89)], 0.05, 0.03, y=s * 0.232) for s in (-1, 1)]
    lines.append(loft(kit, "n0", "light", [(-0.40, 0.232, 0.55, 0.995, 0.04, 0.10), (-0.355, 0.238, 0.55, 1.002, 0.04, 0.10)]))
    lines.append(slab(kit, "lb", "light", [(-1.575, 0.52), (-1.575, 0.75), (-1.54, 0.75), (-1.54, 0.52)], 0.06, 0))
    J("cell_light", *lines)

    # long barrel with gas block, front sight and the lug of the blade; muzzle brake
    J("barrel", kit.lathe("b1", "metal", [(1.10, 0.09), (2.00, 0.09), (2.06, 0.07), (2.95, 0.07)], 10, z=BORE),
      kit.lathe("b2", "metal", [(1.15, 0.03), (2.56, 0.03)], 6, z=BORE + 0.14),
      loft(kit, "b3", "metal", [(2.50, 0.09, 0.62, 0.94, 0.03, 0.03), (2.64, 0.09, 0.62, 0.92, 0.03, 0.03), (2.74, 0.07, 0.65, 0.82, 0.02, 0.02)]),
      slab(kit, "b4", "metal", [(2.04, 0.58), (2.56, 0.66), (2.66, 0.50), (2.52, 0.34), (2.10, 0.30), (1.96, 0.44)], 0.26, 0.05))
    kit.lathe("muzzle", "metal", [(2.80, 0.09), (2.84, 0.115), (3.04, 0.115), (3.05, 0.085), (3.09, 0.085), (3.10, 0.12), (3.14, 0.12), (3.15, 0.085),
                                  (3.19, 0.085), (3.20, 0.13), (3.28, 0.13), (3.34, 0.10)], 8, z=BORE, hole=0.055, turn=math.pi / 8)

    # long shroud with slanted openings
    starts = (1.24, 1.50, 1.76, 2.02)
    holes = [[(x, 0.63), (x + 0.09, 0.84), (x + 0.24, 0.84), (x + 0.15, 0.63)] for x in starts]
    for side, y in (("shroud_right", -0.17), ("shroud_left", 0.17)):
        slab(kit, side, "body", [(1.06, 0.52), (1.14, 0.93), (2.42, 0.91), (2.78, 0.80), (2.50, 0.72), (2.42, 0.56)], 0.09, 0.03, y=y, holes=holes)
    loft(kit, "shroud_top", "second", [(1.06, 0.155, 0.88, 1.00, 0.02, 0.05), (2.36, 0.14, 0.88, 0.98, 0.02, 0.05), (2.64, 0.07, 0.86, 0.91, 0.01, 0.02)])
    J("fore_end", loft(kit, "f1", "second", [(1.26, 0.16, 0.46, 0.60, 0.05, 0.02), (1.42, 0.19, 0.38, 0.60, 0.08, 0.02), (2.26, 0.17, 0.42, 0.60, 0.08, 0.02), (2.56, 0.09, 0.54, 0.62, 0.03, 0.02)]),
      *[slab(kit, f"f{i}", "second", [(x, 0.54), (x + 0.10, 0.54), (x + 0.05, 0.39), (x - 0.05, 0.39)], 0.38, 0.03) for i, x in enumerate((1.52, 1.70, 1.88, 2.06), 2)])
    J("coils", *[kit.lathe(f"c{i}", "light", [(x + 0.12, 0.105), (x + 0.165, 0.105)], 8, z=BORE) for i, x in enumerate(starts)])

    # the blade: long bayonet under the lug, saw notches in the back, needle point, hooked heel, glowing edge and fullers
    blade(kit, "blade", "body", [(2.02, 0.38), (2.60, 0.43), (2.65, 0.37), (2.70, 0.43), (2.75, 0.37), (2.80, 0.42), (3.38, 0.20), (2.84, 0.04), (2.26, -0.01), (2.02, -0.14), (2.10, 0.10)], 0.20, 0.085)
    J("blade_edge", strip(kit, "k1", "light", [(2.02, -0.14), (2.26, -0.01), (2.84, 0.04), (3.38, 0.20)], 0.035, 0.045),
      slab(kit, "k2", "light", [(2.26, 0.19), (2.32, 0.225), (2.92, 0.225), (3.02, 0.205), (2.88, 0.185)], 0.215, 0))

    # skeleton stock
    slab(kit, "stock", "body", [(-0.52, 0.86), (-1.30, 0.90), (-1.48, 0.90), (-1.48, 0.00), (-1.36, 0.00), (-1.22, 0.20), (-0.98, 0.33), (-0.52, 0.50)], 0.22, 0.05,
         holes=[[(-0.74, 0.68), (-1.02, 0.68), (-1.02, 0.48), (-0.86, 0.54)], [(-1.12, 0.68), (-1.35, 0.68), (-1.35, 0.24), (-1.12, 0.40)]])
    J("butt", loft(kit, "s1", "second", [(-1.55, 0.16, -0.14, 0.94, 0.08, 0.08), (-1.46, 0.18, -0.08, 0.96, 0.08, 0.08), (-1.34, 0.13, 0.08, 0.92, 0.05, 0.05)]),
      loft(kit, "s2", "second", [(-1.40, 0.13, 0.84, 0.97, 0.02, 0.05), (-0.86, 0.13, 0.84, 0.97, 0.02, 0.05), (-0.70, 0.07, 0.84, 0.89, 0.02, 0.02)]))

    # rails, bolts, bolt carrier in the port, charging handle, butt pad, sling loop
    pad = [slab(kit, "d0", "metal", [(-1.58, -0.03), (-1.50, -0.06), (-1.50, 0.46), (-1.58, 0.46)], 0.27, 0.02),
           *[slab(kit, f"d{i}", "metal", [(-1.61, z), (-1.55, z), (-1.55, z + 0.08), (-1.61, z + 0.05)], 0.23, 0.02) for i, z in enumerate((0.02, 0.14, 0.26, 0.38), 1)],
           slab(kit, "d5", "metal", [(-1.58, 0.80), (-1.50, 0.80), (-1.50, 0.89), (-1.58, 0.86)], 0.25, 0.02)]
    J("rail", rail(kit, "r1", "metal", -0.28, 0.24, 0.98, 0.17), rail(kit, "r2", "metal", 0.88, 2.34, 0.98, 0.17),
      across(kit, "p1", "metal", -0.13, 0.62, 0.045, 0.60), across(kit, "p2", "metal", 0.93, 0.66, 0.045, 0.64),
      across(kit, "p3", "metal", -0.62, 0.70, 0.045, 0.26), across(kit, "p4", "metal", 1.02, 0.36, 0.035, 0.52),
      slab(kit, "p5", "metal", [(0.66, 0.85), (0.63, 0.92), (0.92, 0.92), (0.95, 0.85)], 0.47, 0.01),
      slab(kit, "p6", "metal", [(-0.44, 0.93), (-0.44, 0.99), (-0.30, 1.03), (-0.26, 0.96)], 0.38, 0.02), *pad)

    # low sight
    sight = slab(kit, "x1", "second", [(-0.18, 0.0), (-0.18, 0.17), (-0.11, 0.26), (0.11, 0.26), (0.18, 0.17), (0.18, 0.0)], 0.18, 0.03,
                 holes=[[(-0.135, 0.05), (-0.135, 0.155), (-0.09, 0.215), (0.09, 0.215), (0.135, 0.155), (0.135, 0.05)]])
    kit.move(sight, offset=(0.62, 0, 1.01), turn=(0, 0, 90))
    kit.move(sight, turn=(0, 14, 0), about=(0.62, 0, 1.05))
    J("sight", sight, slab(kit, "x2", "second", [(0.26, 0.97), (0.31, 1.05), (0.80, 1.05), (0.86, 0.97)], 0.30, 0.03))
    # the window's walls stand a hair off the bevelled faces: close that
    bm = bmesh.new()
    joined = next(o for o in kit.objects if o.name == "sight")
    bm.from_mesh(joined.data)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=0.012)
    bm.to_mesh(joined.data)
    bm.free()
    lens = slab(kit, "lens", "glass", [(-0.135, 0.05), (-0.135, 0.155), (-0.09, 0.215), (0.09, 0.215), (0.135, 0.155), (0.135, 0.05)], 0.03, 0)
    kit.move(lens, offset=(0.64, 0, 1.01), turn=(0, 0, 90))
    kit.move(lens, turn=(0, 14, 0), about=(0.62, 0, 1.05))

    kit.point("Muzzle", 3.34, 0, BORE)
    kit.point("LeftGrip", 1.80, 0, 0.42)
    kit.point("Cell", 0.50, 0, 0.665)
