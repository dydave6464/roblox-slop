"""Plate Gatling: six real barrels in clamps, motor housing in armour plates, ammunition drum, carry handle on top for the left hand.

The cluster turns around the X axis through y = 0, z = AXIS: spin every piece whose name starts with "barrel" together
(they are all centred exactly on that axis). The point Spin holds the axis too.
"""
import math

from rifle import across, inset, loft, rail, slab, solid, strip

NAME = "Plate Gatling"
AXIS = 0.92
RING = 0.27  # barrel centres from the axis


def disc(kit, name, slot, x, thick, outline, cham=0.03, holes=()):
    """A plate across the barrel axis; outline [(y, z), ...] around the axis."""
    ob = slab(kit, name, slot, outline, thick, cham, holes=holes)
    return kit.move(ob, offset=(x, 0, AXIS), turn=(0, 0, 90))


def lobes(high, low, half=0.30):
    """Clamp outline: six lobes over the barrels, waists between them."""
    points = []
    for i in range(6):
        a = math.pi / 3 * i
        points += [(math.cos(a - half) * high, math.sin(a - half) * high), (math.cos(a + half) * high, math.sin(a + half) * high),
                   (math.cos(a + math.pi / 6) * low, math.sin(a + math.pi / 6) * low)]
    return points


def half_clamp(kit, name, x, out):
    """Clamp plate from x to x + out, chamfered only on its far face (the near one lies against the glowing layer)."""
    outline, cham = lobes(0.43, 0.35), math.copysign(0.03, out)
    ob = solid(kit, name, "body", [(0, [outline]), (out - cham, [outline]), (out, [inset(outline, abs(cham))])])
    return kit.move(ob, offset=(x, 0, AXIS), turn=(0, 0, -90))


def around(kit, name, slot, outline, width, angles, cham=0.03):
    """The same plate several times around the axis; outline [(x, distance from the axis), ...]."""
    return [kit.move(slab(kit, f"{name}{i}", slot, outline, width, cham), turn=(a, 0, 0), offset=(0, 0, AXIS)) for i, a in enumerate(angles)]


def build(kit):
    J = kit.join

    # ---- the spinning cluster: barrels, clamps with a glowing layer inside
    tubes = []
    for i in range(6):
        a = math.pi / 3 * i
        tubes.append(kit.lathe(f"b{i}", "metal", [(1.42, 0.085), (3.42, 0.085), (3.45, 0.105), (3.70, 0.105), (3.75, 0.085)], 8,
                               y=math.cos(a) * RING, z=AXIS + math.sin(a) * RING, hole=0.055, turn=math.pi / 8))
    tubes.append(kit.lathe("bc", "metal", [(1.35, 0.13), (3.40, 0.13), (3.52, 0.04)], 6, z=AXIS))
    J("barrels", *tubes)
    J("barrel_clamps", disc(kit, "c0", "body", 1.98, 0.10, lobes(0.43, 0.35)),
      *[half_clamp(kit, f"c{i}", x, out) for i, (x, out) in enumerate(((2.64, -0.09), (2.68, 0.09), (3.265, -0.10), (3.305, 0.11)), 1)])
    J("barrel_glow", *[disc(kit, f"g{i}", "light", x, 0.05, lobes(0.445, 0.365), 0) for i, x in enumerate((2.66, 3.285))])

    # ---- housing in the second colour, armour plates of the main colour over it
    loft(kit, "housing", "second", [(-0.74, 0.34, 0.56, 1.28, 0.14, 0.14), (-0.62, 0.41, 0.50, 1.34, 0.15, 0.16), (1.02, 0.41, 0.50, 1.34, 0.15, 0.16),
                                    (1.14, 0.36, 0.54, 1.29, 0.14, 0.15)], bevel=0.015)
    for name, side in (("armour_right", -1), ("armour_left", 1)):
        J(name, slab(kit, "a1", "body", [(-0.70, 0.74), (-0.58, 1.20), (-0.18, 1.22), (-0.34, 0.60), (-0.60, 0.60)], 0.14, 0.05, y=side * 0.42),
          slab(kit, "a2", "body", [(-0.25, 0.58), (-0.08, 1.24), (0.52, 1.24), (0.60, 1.12), (0.72, 1.12), (0.58, 0.58)], 0.16, 0.05, y=side * 0.43,
               holes=[[(0.00, 0.76), (0.08, 1.04), (0.48, 1.04), (0.40, 0.76)]]),
          slab(kit, "a3", "body", [(0.67, 0.56), (0.81, 1.12), (0.92, 1.22), (1.10, 1.18), (1.42, 0.96), (1.26, 0.86), (1.10, 0.58)], 0.18, 0.05, y=side * 0.45))
    J("top_plate", loft(kit, "u1", "body", [(-0.70, 0.18, 1.26, 1.36, 0.02, 0.04), (-0.54, 0.27, 1.26, 1.44, 0.02, 0.08), (-0.36, 0.27, 1.26, 1.44, 0.02, 0.08), (-0.28, 0.22, 1.26, 1.38, 0.02, 0.05)]),
      loft(kit, "u2", "body", [(0.06, 0.22, 1.24, 1.34, 0.02, 0.04), (0.14, 0.27, 1.24, 1.38, 0.02, 0.05), (1.10, 0.27, 1.24, 1.38, 0.02, 0.05), (1.44, 0.17, 1.29, 1.38, 0.02, 0.03), (1.84, 0.08, 1.31, 1.37, 0.02, 0.02)]))

    # ---- collar before the barrels, electric motor behind with four guard claws
    J("collar", kit.lathe("k1", "metal", [(1.08, 0.38), (1.14, 0.45), (1.36, 0.45), (1.42, 0.41), (1.42, 0.37), (1.34, 0.34)], 12, z=AXIS, turn=math.pi / 12))
    J("claws", *around(kit, "k", "body", [(1.04, 0.38), (1.10, 0.52), (1.36, 0.53), (1.66, 0.45), (1.40, 0.40)], 0.20, (45, 135, 225, 315)))
    J("motor", kit.lathe("m1", "metal", [(-1.18, 0.10), (-1.17, 0.25), (-1.08, 0.31), (-0.70, 0.31)], 12, z=AXIS),
      *[kit.lathe(f"m{i}", "metal", [(x, 0.36), (x + 0.05, 0.36)], 12, z=AXIS) for i, x in enumerate((-1.02, -0.92, -0.82), 2)])
    J("motor_guard", *around(kit, "q", "body", [(-1.25, 0.20), (-1.22, 0.36), (-1.02, 0.46), (-0.64, 0.47), (-0.64, 0.34), (-1.10, 0.30)], 0.18, (45, 135, 225, 315)))
    kit.lathe("motor_light", "light", [(-1.20, 0.16), (-1.16, 0.18)], 10, z=AXIS, hole=0.12)

    # ---- grip and trigger
    slab(kit, "grip", "second", [(-0.40, 0.54), (0.30, 0.54), (0.23, 0.22), (0.15, 0.08), (0.14, -0.10), (0.00, -0.50), (-0.06, -0.56), (-0.36, -0.58), (-0.42, -0.48),
                                 (-0.27, -0.05), (-0.21, 0.20), (-0.36, 0.36)], 0.36, 0.08)
    J("trigger", strip(kit, "t1", "metal", [(0.17, 0.02), (0.32, -0.06), (0.50, -0.04), (0.60, 0.08), (0.62, 0.52)], 0.07, 0.18, cham=0.015),
      strip(kit, "t2", "metal", [(0.40, 0.52), (0.45, 0.32), (0.43, 0.20), (0.36, 0.10)], 0.07, 0.12, cham=0.01),
      slab(kit, "t0", "metal", [(-0.43, -0.50), (0.01, -0.48), (0.00, -0.58), (-0.40, -0.61)], 0.32, 0.03),
      *[slab(kit, f"t{i}", "metal", [(-0.19 - i * 0.04, 0.15 - i * 0.12), (0.09 - i * 0.035, 0.19 - i * 0.12), (0.075 - i * 0.035, 0.12 - i * 0.12),
                                     (-0.20 - i * 0.04, 0.08 - i * 0.12)], 0.38, 0.01) for i in range(1, 5)])

    # ---- drum magazine hanging in its feed neck; the energy cell is the hub
    cx, cz = 1.17, -0.04

    def turned(ob):
        return kit.move(ob, turn=(0, 0, 90), offset=(cx, 0, cz))

    bowl = [(cx + math.cos(math.radians(a)) * 0.50, cz + math.sin(math.radians(a)) * 0.50) for a in range(140, 401, 26)]
    slab(kit, "drum", "body", [(0.84, 0.54), *bowl, (1.50, 0.54)], 0.56, 0.09)
    J("drum_face", *[turned(kit.lathe(f"d{s}", "second", [(s * 0.26, 0.37), (s * 0.31, 0.37), (s * 0.35, 0.31), (s * 0.35, 0.20), (s * 0.30, 0.17)], 12, turn=math.pi / 12)) for s in (-1, 1)])
    J("drum_metal", slab(kit, "e0", "metal", [(0.80, 0.56), (0.82, 0.42), (1.52, 0.42), (1.54, 0.56)], 0.62, 0.04),
      slab(kit, "e1", "metal", [(cx + (x - cx) * 1.06, cz + (z - cz) * 1.06) for x, z in bowl[1:-1]] + [(x, z) for x, z in bowl[-2:0:-1]], 0.20, 0),
      *[across(kit, f"e{i}", "metal", cx + math.cos(math.radians(a)) * 0.27, cz + math.sin(math.radians(a)) * 0.27, 0.035, 0.75) for i, a in enumerate(range(30, 390, 120), 2)])
    J("cell", *[turned(kit.lathe(f"c{s}", "glass", [(s * 0.28, 0.17), (s * 0.36, 0.17), (s * 0.40, 0.11)], 10)) for s in (-1, 1)])

    # ---- glowing lines: window of the armour, shoulders of the housing, core of the cell
    J("lines", *[strip(kit, f"l{s}{i}", "light", [(0.03 + i * 0.13, 0.78), (0.10 + i * 0.13, 1.02)], 0.045, 0.03, y=s * 0.43) for s in (-1, 1) for i in (1, 2)],
      *[strip(kit, f"m{s}", "light", [(-0.40, 1.265), (0.86, 1.265)], 0.035, 0.035, y=s * 0.335) for s in (-1, 1)],
      *[turned(kit.lathe(f"n{s}", "light", [(s * 0.30, 0.09), (s * 0.385, 0.09)], 8)) for s in (-1, 1)])

    # ---- carry handle on top: room for a whole hand under the bar (0.93 long, 0.66 high); louvres behind it, bolts
    slab(kit, "handle", "metal", [(0.08, 1.34), (0.28, 2.02), (0.44, 2.22), (1.62, 2.22), (1.94, 2.30), (1.80, 2.02), (1.72, 1.34), (1.43, 1.34), (1.53, 2.06), (0.50, 2.06), (0.36, 1.34)], 0.20, 0.05)
    J("handle_armour", slab(kit, "h1", "body", [(0.07, 1.37), (0.24, 1.96), (0.38, 1.92), (0.40, 1.80), (0.28, 1.37)], 0.29, 0.05),
      slab(kit, "h2", "body", [(1.50, 1.37), (1.59, 1.90), (1.72, 2.02), (1.84, 2.02), (1.74, 1.37)], 0.29, 0.05))
    slab(kit, "handle_grip", "second", [(0.56, 2.04), (0.50, 2.20), (0.58, 2.27), (1.40, 2.27), (1.50, 2.20), (1.46, 2.04)], 0.27, 0.06)
    J("fittings", rail(kit, "f0", "metal", -0.30, 0.08, 1.33, 0.36, step=0.12, high=0.08),
      *[across(kit, f"f{i}", "metal", x, z, 0.045, w) for i, (x, z, w) in enumerate(((-0.50, 0.70, 1.02), (0.62, 1.05, 1.06), (0.94, 1.08, 1.12), (0.86, 0.66, 1.12), (1.08, 0.72, 1.12)), 1)])

    kit.point("Muzzle", 3.75, 0, AXIS)
    kit.point("Spin", 0, 0, AXIS)
    kit.point("LeftGrip", 1.0, 0, 2.15)
    kit.point("Cell", cx, 0, cz)
