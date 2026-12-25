"""Crystal Lance: a slim rail rifle for snipers. Two long rails with a glowing core between them, big scope, folded bipod.

The shape helpers at the top are also used by carbine.py.
"""
import math

import bmesh
import bpy

NAME = "Crystal Lance"
BORE = 0.77


# ---- shape helpers
def section(x, width, low, high, top=(0.08, 0.08), foot=(0.08, 0.08), lean=0.0, y=0.0):
    """Eight-sided cross-section at x with cut corners (sideways, upwards); lean slants it: x shift per stud of height."""
    h = width / 2
    side = [(h - top[0], high), (h, high - top[1]), (h, low + foot[1]), (h - foot[0], low)]
    ring = side + [(-py, pz) for py, pz in reversed(side)]
    return [(x + lean * (pz - low), y + py, pz) for py, pz in ring]


def hull(kit, name, slot, sections, bevel=0.012):
    """Skin over cross-sections that follow each other along X."""
    bm = bmesh.new()
    rings = [[bm.verts.new(p) for p in s] for s in sections]
    n = len(rings[0])
    for a, b in zip(rings, rings[1:]):
        for i in range(n):
            bm.faces.new((a[i], a[(i + 1) % n], b[(i + 1) % n], b[i]))
    bm.faces.new(rings[0])
    bm.faces.new(list(reversed(rings[-1])))
    return kit._object(name, slot, bm, bevel, 1)


def box(kit, name, slot, x, y, z, bevel=0.0, lean=0.0):
    """Box from (low, high) pairs; lean slants it along X with the height."""
    outline = [(x[0], z[0]), (x[1], z[0]), (x[1] + lean * (z[1] - z[0]), z[1]), (x[0] + lean * (z[1] - z[0]), z[1])]
    return kit.plate(name, slot, outline, y[1] - y[0], y=(y[0] + y[1]) / 2, bevel=bevel)


def pin(kit, name, slot, x, z, radius, width, y=0.0, sides=8, bevel=0.0):
    """Round piece across the gun (bolts, pivots)."""
    ob = kit.lathe(name, slot, [(-width / 2, radius), (width / 2, radius)], sides=sides, bevel=bevel, turn=math.pi / sides)
    return kit.move(ob, offset=(x, y, z), turn=(0, 0, 90))


def carve(kit, ob, *cutters, bevel=0.0):
    """Cuts the cutters out of a piece; they are used up. The bevel comes after the cut."""
    kit._apply(ob)
    for c in cutters:
        kit._apply(c)
        mod = ob.modifiers.new("cut", "BOOLEAN")
        mod.operation, mod.solver, mod.object = "DIFFERENCE", "EXACT", c
    kit._apply(ob)
    for c in cutters:
        kit.objects.remove(c)
        bpy.data.objects.remove(c)
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-4)
    bmesh.ops.dissolve_limit(bm, angle_limit=math.radians(0.3), verts=bm.verts, edges=bm.edges)
    for f in bm.faces:
        f.material_index = 0
    bm.to_mesh(ob.data)
    bm.free()
    while len(ob.data.materials) > 1:
        ob.data.materials.pop()
    if bevel:
        mod = ob.modifiers.new("bevel", "BEVEL")
        mod.width, mod.segments, mod.limit_method, mod.angle_limit = bevel, 1, "ANGLE", math.radians(28)
    return ob


def both(kit, make):
    """make(side) for the right (-1) and the left (1) side."""
    return [make(-1), make(1)]


def rail(kit, x0, x1, z, width=0.2, step=0.165):
    """Mounting rail with teeth on top."""
    parts = [box(kit, "r", "metal", (x0, x1), (-width / 2 + 0.03, width / 2 - 0.03), (z, z + 0.05))]
    n = int((x1 - x0) / step)
    for i in range(n):
        a = x0 + (x1 - x0) * (i + 0.2) / n
        parts.append(box(kit, "r", "metal", (a, a + step * 0.6), (-width / 2, width / 2), (z + 0.045, z + 0.085)))
    return parts


# ---- the gun
def build(kit):
    # receiver: upper half in the main colour, with a pocket for the bolt on the right and an inlay on both sides
    receiver = hull(kit, "Receiver", "body", [
        section(-0.66, 0.30, 0.56, 0.92, (0.1, 0.08), (0.05, 0.05), 0.25),
        section(-0.30, 0.46, 0.48, 1.00, (0.13, 0.15), (0.04, 0.04), 0.0),
        section(1.10, 0.48, 0.48, 1.00, (0.14, 0.16), (0.04, 0.04), 0.0),
        section(1.42, 0.42, 0.48, 0.97, (0.12, 0.16), (0.04, 0.04), 0.35)], bevel=0)
    pocket = lambda s: kit.plate("c", "body", [(0.02, 0.70), (0.86, 0.70), (0.94, 0.86), (-0.06, 0.86)], 0.12, y=s * 0.24, bevel=0)
    seam = lambda s: box(kit, "c", "body", (1.06, 1.09), (s * 0.25 - 0.04, s * 0.25 + 0.04), (0.4, 1.1), lean=0.35)
    carve(kit, receiver, *both(kit, pocket), *both(kit, seam), bevel=0.012)

    lower = kit.plate("Lower", "second", [(-0.52, 0.60), (-0.44, 0.38), (0.28, 0.38), (0.80, 0.38), (0.86, 0.16), (1.36, 0.22),
                                          (1.44, 0.44), (1.30, 0.58), (0.98, 0.58), (0.92, 0.64), (0.0, 0.64), (-0.06, 0.60)], 0.54, bevel=0.03)

    grip = kit.plate("Grip", "second", [(0.34, 0.42), (0.27, 0.16), (0.21, 0.08), (0.22, -0.04), (0.15, -0.14), (0.15, -0.27), (0.08, -0.52),
                                        (-0.38, -0.44), (-0.26, 0.02), (-0.24, 0.22), (-0.36, 0.42)], 0.34, bevel=0.06)
    panels = both(kit, lambda s: kit.plate("p", "metal", [(0.13, 0.08), (0.05, -0.38), (-0.24, -0.33), (-0.15, 0.08)], 0.05, y=s * 0.165, bevel=0.015))
    guard = carve(kit, kit.plate("g", "metal", [(0.20, 0.42), (0.17, 0.02), (0.26, -0.06), (0.72, -0.06), (0.86, 0.10), (0.86, 0.42)], 0.18, bevel=0),
                  kit.plate("c", "metal", [(0.24, 0.50), (0.24, 0.05), (0.30, 0.01), (0.69, 0.01), (0.79, 0.12), (0.79, 0.50)], 0.4, bevel=0), bevel=0.012)
    trigger = kit.plate("t", "metal", [(0.40, 0.42), (0.44, 0.26), (0.40, 0.10), (0.46, 0.08), (0.52, 0.24), (0.54, 0.42)], 0.09, bevel=0.012)
    kit.join("Trigger", guard, trigger, *panels)

    # crystal cell in the magazine well
    kit.join("CellFrame", *[kit.plate("f", "metal", o, w, bevel=0.015) for o, w in (
        ([(0.90, 0.20), (0.93, -0.26), (1.01, -0.26), (0.98, 0.20)], 0.36),
        ([(1.24, 0.22), (1.28, -0.22), (1.36, -0.18), (1.33, 0.24)], 0.36),
        ([(0.91, -0.18), (0.91, -0.30), (1.32, -0.25), (1.37, -0.15)], 0.40))])
    kit.plate("Cell", "glass", [(0.96, 0.22), (0.99, -0.21), (1.30, -0.17), (1.27, 0.22)], 0.27, bevel=0.05)
    cell_core = kit.plate("l", "light", [(1.08, 0.18), (1.08, -0.06), (1.14, -0.17), (1.20, -0.06), (1.18, 0.18)], 0.09, bevel=0.02)

    # inlays and bolt
    inlays = both(kit, lambda s: kit.plate("i", "metal", [(0.03, 0.71), (0.85, 0.71), (0.92, 0.85), (-0.04, 0.85)], 0.05, y=s * 0.195, bevel=0))
    pins = [pin(kit, "p", "metal", x, z, 0.035, 0.57, sides=6) for x, z in ((-0.32, 0.50), (0.66, 0.51), (1.22, 0.46))]
    kit.join("TopRail", *rail(kit, -0.28, 1.34, 0.99), *inlays, *pins)
    kit.join("Bolt", box(kit, "b", "metal", (0.30, 0.52), (-0.31, -0.2), (0.73, 0.83), 0.015),
             kit.move(kit.lathe("b", "metal", [(0, 0.035), (0.20, 0.035), (0.21, 0.065), (0.34, 0.075), (0.38, 0.05)], sides=8), offset=(0.38, -0.27, 0.78), turn=(0, 28, -78)))
    marks = both(kit, lambda s: box(kit, "l", "light", (0.62, 0.82), (s * 0.225 - 0.012, s * 0.225 + 0.012), (0.755, 0.80)))

    # short fore-end with slanted windows and a light line on its back
    fore = hull(kit, "ForeEnd", "body", [
        section(1.40, 0.42, 0.45, 0.97, (0.13, 0.16), (0.08, 0.10), 0.35),
        section(1.86, 0.37, 0.47, 0.96, (0.12, 0.15), (0.09, 0.10), 0.0),
        section(2.20, 0.30, 0.53, 0.96, (0.09, 0.12), (0.06, 0.06), -0.5)], bevel=0)
    windows = [box(kit, "c", "body", (1.52 + i * 0.20, 1.63 + i * 0.20), (-1, 1), (0.67, 0.84), lean=0.6) for i in range(2)]
    carve(kit, fore, *windows, box(kit, "c", "body", (1.62, 1.96), (-0.03, 0.03), (0.93, 1.1)), bevel=0.012)
    top_line = box(kit, "l", "light", (1.62, 1.96), (-0.028, 0.028), (0.92, 0.95))

    # the two rails run through clamps and brake and end as chisels over and under the muzzle
    hull(kit, "UpperRail", "body", [
        section(1.90, 0.24, 0.85, 1.00, (0.08, 0.09), (0.02, 0.02)),
        section(3.40, 0.20, 0.85, 0.98, (0.07, 0.08), (0.02, 0.02)),
        section(3.80, 0.20, 0.85, 1.00, (0.07, 0.08), (0.02, 0.02)),
        section(4.25, 0.12, 0.85, 0.97, (0.04, 0.03), (0.02, 0.02), -2.6)])
    hull(kit, "LowerRail", "body", [
        section(1.90, 0.24, 0.53, 0.69, (0.02, 0.02), (0.07, 0.08)),
        section(3.40, 0.20, 0.56, 0.69, (0.02, 0.02), (0.06, 0.07)),
        section(3.74, 0.20, 0.54, 0.69, (0.02, 0.02), (0.06, 0.07)),
        section(3.82, 0.12, 0.57, 0.69, (0.02, 0.02), (0.04, 0.03), 2.2)])
    kit.join("Clamps", *[hull(kit, "k", "second", [
        section(x, 0.28, 0.49, 1.03, (0.08, 0.10), (0.08, 0.10), 0.3), section(x + w, 0.28, 0.49, 1.03, (0.08, 0.10), (0.08, 0.10), 0.3)])
        for x, w in ((2.30, 0.18), (2.62, 0.08), (2.94, 0.08))])
    core = kit.lathe("l", "light", [(1.5, 0.042), (3.90, 0.042), (4.02, 0.01)], sides=6, z=BORE)
    stock_lines = both(kit, lambda s: box(kit, "l", "light", (-1.34, -0.80), (s * 0.14 - 0.008, s * 0.14 + 0.008), (0.785, 0.82)))
    kit.join("Core", core, top_line)
    kit.join("Marks", *marks, *stock_lines, cell_core)
    kit.lathe("CoreGlass", "glass", [(2.0, 0.075), (3.46, 0.075)], sides=6, z=BORE)

    brake = hull(kit, "Brake", "metal", [
        section(3.38, 0.24, 0.52, 1.02, (0.06, 0.08), (0.06, 0.08), 0.3),
        section(3.44, 0.29, 0.50, 1.04, (0.09, 0.12), (0.09, 0.12), 0.3),
        section(3.72, 0.28, 0.51, 1.03, (0.09, 0.12), (0.09, 0.12), 0.3)], bevel=0)
    slots = [box(kit, "c", "metal", (3.52 + i * 0.11, 3.57 + i * 0.11), (s * 0.15 - 0.03, s * 0.15 + 0.03), (0.60, 0.94), lean=0.3)
             for i in range(2) for s in (-1, 1)]
    carve(kit, brake, *slots, bevel=0.01)

    # folded bipod
    legs = both(kit, lambda s: kit.lathe("b", "metal", [(2.2, 0.034), (2.85, 0.034), (2.86, 0.022), (3.2, 0.022), (3.21, 0.040), (3.32, 0.025)], sides=6, y=s * 0.12, z=0.43))
    kit.join("Bipod", *legs, box(kit, "b", "metal", (2.12, 2.32), (-0.17, 0.17), (0.38, 0.56), 0.02, lean=0.3))

    # scope
    z = 1.32
    kit.join("Scope", kit.lathe("s", "metal", [(-0.52, 0.14), (-0.50, 0.17), (-0.26, 0.17), (-0.14, 0.11), (0.92, 0.11)], sides=10, z=z, hole=0.095),
             pin(kit, "s", "metal", 0.36, z, 0.075, 0.42, sides=8),
             kit.move(kit.lathe("s", "metal", [(0, 0.085), (0.10, 0.085), (0.12, 0.07)], sides=6), offset=(0.36, 0, z + 0.09), turn=(0, -90, 0)),
             *[box(kit, "s", "metal", (x, x + 0.13), (-0.09, 0.09), (1.04, z - 0.06), 0.012) for x in (0.02, 0.70)])
    kit.join("ScopeShell", kit.lathe("s", "second", [(0.84, 0.12), (1.04, 0.20), (1.46, 0.22), (1.62, 0.19)], sides=8, z=z, hole=0.16, turn=math.pi / 8, bevel=0.01),
             *[kit.lathe("s", "second", [(x, 0.145), (x + 0.13, 0.145)], sides=8, z=z, turn=math.pi / 8) for x in (0.02, 0.70)])
    kit.join("Lenses", kit.lathe("g", "glass", [(1.46, 0.16), (1.52, 0.10)], sides=8, z=z, turn=math.pi / 8),
             kit.lathe("g", "glass", [(-0.48, 0.08), (-0.44, 0.11)], sides=10, z=z))

    # skeleton stock with cheek rest, butt hook and ribbed pad
    stock = kit.plate("Stock", "body", [(-0.40, 0.90), (-1.56, 0.90), (-1.60, 0.10), (-1.50, -0.12), (-1.30, -0.12), (-1.20, 0.06), (-0.84, 0.42), (-0.42, 0.46)], 0.28, bevel=0)
    carve(kit, stock, kit.plate("c", "body", [(-0.70, 0.70), (-1.38, 0.70), (-1.41, 0.24), (-1.26, 0.20), (-0.84, 0.58)], 1, bevel=0), bevel=0.03)
    hull(kit, "Cheek", "second", [
        section(-1.44, 0.24, 0.87, 1.03, (0.06, 0.05), (0.03, 0.03), 0.5),
        section(-1.30, 0.34, 0.83, 1.09, (0.11, 0.08), (0.03, 0.03)),
        section(-0.62, 0.30, 0.83, 1.02, (0.10, 0.06), (0.03, 0.03), -1.2)])
    ribs = [box(kit, "b", "metal", (-1.75, -1.64), (-0.15, 0.15), (zz, zz + 0.09)) for zz in (0.02, 0.16, 0.30, 0.44, 0.58, 0.72)]
    kit.join("Butt", kit.plate("b", "metal", [(-1.55, 0.95), (-1.70, 0.98), (-1.71, 0.84), (-1.68, 0.80), (-1.68, 0.02), (-1.74, -0.06), (-1.72, -0.16), (-1.56, -0.12)], 0.32, bevel=0.02),
             *ribs, *[pin(kit, "b", "metal", x, 0.80, 0.045, 0.31, sides=6) for x in (-1.48, -0.66)])

    kit.point("Muzzle", 4.25, 0, BORE)
    kit.point("LeftGrip", 1.75, 0, 0.45)
    kit.point("Cell", 1.14, 0, -0.04)
