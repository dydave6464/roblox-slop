"""Star Carbine: a short bullpup that fires bursts of three. Three barrels in a triangle, star window over the energy cell, gold trims."""
import math

from lance import both, box, carve, hull, rail, section

NAME = "Star Carbine"
BORE = 0.69
STAR = (-0.93, 0.46)


def star(long, waist, grow=0.0):
    """Compass star with four long and sharp points around STAR."""
    return [(STAR[0] + math.cos(math.radians(45 * i)) * (waist + grow if i % 2 else long + grow * 2.2),
             STAR[1] + math.sin(math.radians(45 * i)) * (waist + grow if i % 2 else long + grow * 2.2)) for i in range(8)]


def inset(outline, d):
    """The outline (anticlockwise or clockwise, convex) moved inwards by d."""
    n = len(outline)
    area = sum(a[0] * b[1] - b[0] * a[1] for a, b in zip(outline, outline[1:] + outline[:1]))
    lines = []
    for i in range(n):
        (ax, az), (bx, bz) = outline[i], outline[(i + 1) % n]
        size = math.hypot(bx - ax, bz - az) * (1 if area > 0 else -1)
        nx, nz = -(bz - az) / size, (bx - ax) / size
        lines.append((nx, nz, nx * ax + nz * az + d))
    out = []
    for i in range(n):
        (a, b, c), (e, f, g) = lines[i - 1], lines[i]
        det = a * f - b * e
        out.append(((c * f - b * g) / det, (a * g - c * e) / det))
    return out


def build(kit):
    # shell: deep butt, cut away over the grip; pockets for the star, the charging handle and a seam
    shell = hull(kit, "Shell", "body", [
        section(-1.60, 0.32, -0.24, 0.88, (0.09, 0.12), (0.06, 0.06), 0.06),
        section(-1.40, 0.46, -0.20, 0.96, (0.13, 0.14), (0.10, 0.14), 0.06),
        section(-1.06, 0.50, -0.02, 1.00, (0.14, 0.15), (0.10, 0.12), 0.03),
        section(-0.56, 0.50, 0.03, 1.00, (0.14, 0.15), (0.08, 0.10), 0.03),
        section(-0.36, 0.48, 0.40, 1.00, (0.14, 0.15), (0.05, 0.06), 0.03),
        section(0.92, 0.46, 0.42, 0.98, (0.13, 0.15), (0.05, 0.06), 0.25)], bevel=0)
    cuts = both(kit, lambda s: kit.plate("c", "body", star(0.31, 0.11), 0.14, y=s * 0.25, bevel=0))
    cuts += both(kit, lambda s: kit.plate("c", "body", [(0.12, 0.70), (0.78, 0.70), (0.84, 0.82), (0.04, 0.82)], 0.10, y=s * 0.24, bevel=0))
    cuts += both(kit, lambda s: box(kit, "c", "body", (-0.36, -0.33), (s * 0.24 - 0.03, s * 0.24 + 0.03), (0.3, 1.1), lean=-0.35))
    carve(kit, shell, *cuts, bevel=0.012)
    panel = [(-1.37, 0.80), (-0.60, 0.80), (-0.50, 0.62), (-0.66, 0.14), (-1.08, 0.10), (-1.37, 0.02)]
    cuts = both(kit, lambda s: carve(kit, kit.plate("c", "body", panel, 0.08, y=s * 0.25, bevel=0), kit.plate("c", "body", inset(panel, 0.028), 0.3, y=s * 0.25, bevel=0)))
    cuts += [box(kit, "c", "body", (-1.54 + i * 0.075, -1.505 + i * 0.075), (-1, 1), (0.12, 0.62), lean=0.12) for i in range(2)]
    carve(kit, shell, *cuts)

    # star window: gold frame, glass and a glowing star behind it
    frames = both(kit, lambda s: carve(kit, kit.plate("f", "second", star(0.31, 0.11, 0.03), 0.05, y=s * 0.25, bevel=0),
                                       kit.plate("c", "second", star(0.27, 0.095), 0.3, y=s * 0.25, bevel=0), bevel=0.008))
    kit.join("StarFrame", *frames)
    kit.join("StarGlass", *both(kit, lambda s: kit.plate("g", "glass", star(0.28, 0.10), 0.03, y=s * 0.222, bevel=0)))
    kit.join("StarLight", *both(kit, lambda s: kit.plate("l", "light", star(0.21, 0.048), 0.03, y=s * 0.236, bevel=0)))

    # magazine behind the grip
    carve(kit, kit.plate("Magazine", "metal", [(-1.04, 0.05), (-0.62, 0.08), (-0.50, -0.50), (-0.92, -0.58)], 0.30, bevel=0),
          *[kit.plate("c", "metal", [(x, -0.12), (x + 0.05, -0.12), (x + 0.13, -0.46), (x + 0.08, -0.46)], 0.05, y=s * 0.15, bevel=0)
            for x in (-0.90, -0.76) for s in (-1, 1)], bevel=0.015)
    kit.plate("MagazineFoot", "second", [(-0.96, -0.52), (-0.46, -0.43), (-0.45, -0.54), (-0.93, -0.66), (-1.00, -0.62)], 0.36, bevel=0.025)

    # grip and trigger
    grip = kit.plate("Grip", "metal", [(0.30, 0.46), (0.24, 0.16), (0.18, 0.08), (0.19, -0.04), (0.12, -0.14), (0.12, -0.27), (0.05, -0.52),
                                (-0.36, -0.45), (-0.27, 0.02), (-0.24, 0.24), (-0.36, 0.46)], 0.34, bevel=0.06)
    panels = both(kit, lambda s: carve(kit, kit.plate("p", "metal", [(0.10, 0.10), (0.02, -0.38), (-0.24, -0.33), (-0.16, 0.14)], 0.06, y=s * 0.17, bevel=0),
                                       *[box(kit, "c", "metal", (-0.5, 0.5), (s * 0.20 - 0.02, s * 0.20 + 0.02), (z, z + 0.035)) for z in (-0.02, -0.12, -0.22)]))
    kit.join("Grip", grip, *panels)
    guard = carve(kit, kit.plate("g", "second", [(0.14, 0.46), (0.12, 0.02), (0.22, -0.08), (0.70, -0.08), (0.98, 0.26), (1.02, 0.46)], 0.22, bevel=0),
                  kit.plate("c", "second", [(0.24, 0.60), (0.22, 0.05), (0.27, 0.01), (0.66, 0.01), (0.86, 0.28), (0.86, 0.60)], 0.5, bevel=0), bevel=0.02)
    sides = both(kit, lambda s: kit.plate("t", "second", [(-0.52, 0.42), (-0.30, 0.46), (0.98, 0.46), (1.10, 0.60), (0.10, 0.60), (-0.02, 0.54), (-0.44, 0.54)],
                                          0.06, y=s * 0.235, bevel=0.015))
    kit.join("Trim", guard, *sides)
    kit.plate("Trigger", "metal", [(0.38, 0.46), (0.42, 0.28), (0.38, 0.12), (0.44, 0.10), (0.50, 0.26), (0.52, 0.46)], 0.09, bevel=0.012)

    # fore-end: slanted vents with gold cooling fins standing between them
    fore = hull(kit, "ForeEnd", "body", [
        section(0.90, 0.44, 0.42, 0.98, (0.13, 0.15), (0.08, 0.08), 0.25),
        section(1.32, 0.42, 0.43, 0.95, (0.12, 0.14), (0.09, 0.09), 0.25),
        section(1.58, 0.33, 0.49, 0.91, (0.09, 0.11), (0.07, 0.08), 0.25)], bevel=0)
    carve(kit, fore, *[box(kit, "c", "body", (1.00 + i * 0.14, 1.075 + i * 0.14), (-1, 1), (0.59, 0.81), lean=0.5) for i in range(3)], bevel=0.01)
    kit.join("Fins", *[box(kit, "f", "second", (1.092 + i * 0.14, 1.122 + i * 0.14), (-0.23 + i * 0.008, 0.23 - i * 0.008), (0.565, 0.825), lean=0.5) for i in range(3)])
    kit.plate("HandStop", "metal", [(1.38, 0.52), (1.44, 0.44), (1.54, 0.24), (1.62, 0.26), (1.60, 0.52)], 0.16, bevel=0.025)
    glow = kit.lathe("l", "light", [(1.0, 0.06), (1.54, 0.06)], sides=6, z=0.72)

    # three barrels
    spots = [(math.cos(math.radians(a)) * 0.115, BORE + math.sin(math.radians(a)) * 0.115) for a in (90, 210, 330)]
    kit.join("Barrels", *[kit.lathe("b", "metal", [(1.50, 0.06), (1.97, 0.06), (1.99, 0.088), (2.21, 0.088), (2.25, 0.07)], sides=8, y=y, z=z, hole=0.045) for y, z in spots])
    kit.join("Collar", hull(kit, "k", "second", [
        section(1.50, 0.36, 0.47, 0.93, (0.10, 0.12), (0.08, 0.09), 0.25), section(1.60, 0.36, 0.47, 0.93, (0.10, 0.12), (0.08, 0.09), 0.25)], bevel=0.02))
    kit.lathe("Clover", "second", [(1.84, 0.19), (1.91, 0.19)], sides=6, z=BORE, turn=math.pi / 6, bevel=0.02)
    butt_line = box(kit, "l", "light", (-1.715, -1.65), (-0.014, 0.014), (0.04, 0.79))
    kit.join("Lights", butt_line, *both(kit, lambda s: box(kit, "l", "light", (0.52, 0.74), (s * 0.205 - 0.012, s * 0.205 + 0.012), (0.74, 0.785))))
    kit.join("BarrelLights", glow, *[kit.lathe("l", "light", [(2.1, 0.046), (2.17, 0.046)], sides=8, y=y, z=z) for y, z in spots])

    # top: rail, sight, charging handle
    kit.join("TopRail", *rail(kit, -0.30, 1.30, 0.97, step=0.17),
             *both(kit, lambda s: kit.plate("i", "metal", [(0.13, 0.71), (0.77, 0.71), (0.82, 0.81), (0.06, 0.81)], 0.04, y=s * 0.195, bevel=0)),
             box(kit, "h", "metal", (0.24, 0.38), (-0.36, -0.18), (0.73, 0.80), 0.015, lean=-0.3))
    kit.join("Sight", *both(kit, lambda s: carve(kit, kit.plate("s", "second", [(0.02, 1.05), (0.66, 1.05), (0.60, 1.20), (0.40, 1.36), (0.16, 1.36)], 0.05, y=s * 0.145, bevel=0),
                                                 kit.plate("c", "second", [(0.16, 1.13), (0.52, 1.13), (0.50, 1.18), (0.37, 1.29), (0.21, 1.29)], 0.3, y=s * 0.145, bevel=0), bevel=0.01)),
             kit.plate("s", "second", [(0.14, 1.32), (0.43, 1.32), (0.39, 1.37), (0.17, 1.37)], 0.31, bevel=0.01))
    kit.plate("SightGlass", "glass", [(0.52, 1.08), (0.55, 1.08), (0.36, 1.33), (0.33, 1.33)], 0.26, bevel=0)
    kit.plate("SightBase", "metal", [(0.0, 1.03), (0.68, 1.03), (0.60, 1.11), (0.06, 1.11)], 0.26, bevel=0.015)

    # cheek piece and butt
    hull(kit, "Cheek", "second", [
        section(-1.46, 0.24, 0.92, 1.03, (0.06, 0.05), (0.03, 0.03), 0.6),
        section(-1.28, 0.32, 0.90, 1.10, (0.11, 0.08), (0.03, 0.03)),
        section(-0.50, 0.24, 0.90, 1.02, (0.08, 0.04), (0.03, 0.03), -1.2)])
    kit.plate("ButtPlate", "second", [(-1.53, 0.93), (-1.60, 0.97), (-1.60, 0.30), (-1.66, -0.24), (-1.64, -0.34), (-1.50, -0.27), (-1.53, 0.30)], 0.38, bevel=0.02)
    kit.join("Butt", kit.plate("b", "metal", [(-1.58, 0.90), (-1.68, 0.92), (-1.67, 0.30), (-1.74, -0.22), (-1.72, -0.31), (-1.62, -0.28)], 0.30, bevel=0.02),
             *[box(kit, "b", "metal", (-1.75, -1.64), (min(s * 0.035, s * 0.14), max(s * 0.035, s * 0.14)), (z, z + 0.11)) for z in (0.02, 0.19, 0.36, 0.53, 0.70) for s in (-1, 1)])

    kit.point("Muzzle", 2.25, 0, BORE)
    kit.point("LeftGrip", 1.3, 0, 0.43)
    kit.point("Cell", STAR[0], 0, STAR[1])
