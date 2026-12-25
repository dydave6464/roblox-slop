"""Void Launcher: heavy shoulder cannon for slow energy orbs. 5.2 studs."""
from scatter import across, both, box, cut, hull, sharpen

NAME = "Void Launcher"
AXIS = 1.06  # height of the barrel


def around(kit, name, make, angles):
    """Copies of a piece built on top of the barrel, turned about its axis."""
    return kit.join(name, *[kit.move(make(), (0, 0, 0), (a, 0, 0), (0, 0, AXIS)) for a in angles])


def build(kit):
    # ---- housing: the heavy block over the hand, with the bracket down to the shoulder pad
    h = hull(kit, "h", "body", [
        (-1.02, 0.62, 1.48, 0.32, 0.34, 0.10, 0.14), (-0.82, 0.50, 1.60, 0.40, 0.46, 0.10, 0.18), (0.40, 0.50, 1.62, 0.42, 0.50, 0.10, 0.20),
        (0.72, 0.42, 1.72, 0.48, 0.62, 0.12, 0.26), (1.08, 0.46, 1.70, 0.48, 0.62, 0.12, 0.26)], 0)
    cut(kit, h, box(kit, "c", "body", (0.50, 0.56), (-1, 1), (1.42, 2)), box(kit, "c", "body", (-0.62, -0.56), (-1, 1), (1.42, 2)), bevel=0.025)
    bracket = kit.plate("b", "body", [(-1.40, 0.72), (-0.62, 0.60), (-0.72, 0.36), (-0.98, 0.22), (-1.52, 0.30)], 0.34, 0, 0.04)
    kit.join("Housing", h, bracket)

    def side():
        p = kit.plate("p", "second", [(-0.76, 0.66), (0.20, 0.62), (0.50, 0.90), (0.50, 1.00), (0.26, 1.34), (-0.76, 1.34), (-0.88, 1.20), (-0.88, 0.80)], 0.12, 0.49, 0.025)
        slots = [kit.plate("c", "second", [(x, 0.82), (x + 0.09, 0.82), (x + 0.21, 1.18), (x + 0.12, 1.18)], 1, 0.6) for x in (-0.66, -0.46, -0.26)]
        return cut(kit, p, *slots)
    both(kit, "SidePlates", side)
    both(kit, "Bolts", lambda: kit.join("b", *[across(kit, "b", "metal", x, z, 0.055, (0.50, 0.58)) for x, z in ((0.08, 0.78), (0.22, 1.16), (0.90, 1.06))]))

    # ---- back end: exhaust with a glowing throat, shoulder pad
    e = hull(kit, "Exhaust", "second", [
        (-1.74, 0.62, 1.50, 0.38, 0.38, 0.20, 0.20), (-1.62, 0.54, 1.58, 0.46, 0.46, 0.22, 0.22), (-1.34, 0.54, 1.58, 0.46, 0.46, 0.22, 0.22), (-1.20, 0.66, 1.46, 0.34, 0.34, 0.16, 0.16), (-0.98, 0.66, 1.46, 0.34, 0.34, 0.16, 0.16)], 0.025)
    kit._apply(e)
    cut(kit, e, kit.lathe("c", "second", [(-2.0, 0.345), (-1.70, 0.335), (-1.24, 0.28)], 10, z=AXIS))
    slots = []
    for x in (-1.60, -1.46):
        slots.append(box(kit, "c", "second", (x, x + 0.07), (-0.8, 0.8), (AXIS - 0.17, AXIS + 0.17), lean=0.10))
        slots.append(box(kit, "c", "second", (x, x + 0.07), (-0.16, 0.16), (AXIS, 2.0)))
    cut(kit, e, *slots)
    fins = [box(kit, "f", "metal", (-1.68, -1.58), (-w, w), (AXIS + z - 0.04, AXIS + z + 0.04), 0.012, lean=-0.05) for z, w in ((-0.17, 0.31), (0, 0.35), (0.17, 0.31))]
    kit.join("ExhaustFins", *fins)
    kit.lathe("ExhaustGlow", "light", [(-1.55, 0.24), (-1.52, 0.30), (-1.28, 0.27)], 10, z=AXIS)
    kit.plate("ShoulderPad", "metal", [(-1.70, 0.36), (-0.92, 0.28), (-0.72, 0.16), (-0.62, -0.10), (-0.76, -0.12), (-0.88, 0.04), (-1.08, 0.14), (-1.70, 0.20)], 0.62, 0, 0.04)

    # ---- energy cell in front of the trigger, like a magazine
    lean = 0.14
    kit.plate("CellGlass", "glass", [(0.98, -0.12), (1.42, -0.12), (1.42 - lean, 0.42), (0.98 - lean, 0.42)], 0.42, 0, 0.04)
    kit.plate("CellCore", "light", [(1.12, -0.12), (1.26, -0.12), (1.26 - lean, 0.42), (1.12 - lean, 0.42)], 0.12, 0, 0)
    frame = [kit.plate("f", "metal", [(0.96, -0.10), (0.98, -0.26), (1.10, -0.34), (1.44, -0.34), (1.50, -0.24), (1.48, -0.10)], 0.52, 0, 0.03),
             kit.plate("f", "metal", [(0.80, 0.36), (1.34, 0.36), (1.32, 0.52), (0.78, 0.52)], 0.54, 0, 0.03)]
    for x in (0.95, 1.40):
        frame += [kit.plate("f", "metal", [(x, -0.14), (x + 0.08, -0.14), (x + 0.08 - lean, 0.40), (x - lean, 0.40)], 0.07, y, 0) for y in (-0.205, 0.205)]
    kit.join("CellFrame", *frame)

    # ---- barrel, coils, spine and keel
    kit.lathe("Barrel", "metal", [(1.0, 0.36), (2.44, 0.36)], 12, z=AXIS)
    turn = 0.3927
    coils = [kit.lathe("c", "body", [(x, 0.50), (x + 0.05, 0.58), (x + 0.19, 0.58), (x + 0.24, 0.50)], 8, z=AXIS, hole=0.35, turn=turn) for x in (1.20, 1.60, 2.00)]
    kit.join("Coils", *coils)
    kit.join("CoilGlow", *[kit.lathe("g", "light", [(x, 0.40), (x + 0.07, 0.40)], 12, z=AXIS) for x in (1.485, 1.885)],
             *[kit.plate("g", "light", [(x, 1.70), (x + 0.20, 1.70), (x + 0.20, 1.815 - (x - 1.1) * 0.085), (x, 1.835 - (x - 1.1) * 0.085)], 0.07) for x in (1.28, 1.62, 1.96)])
    spine = kit.plate("s", "second", [(0.98, 1.50), (0.98, 1.76), (1.20, 1.80), (2.20, 1.72), (2.46, 1.60), (2.46, 1.50)], 0.34, 0, 0.04)
    keel = kit.plate("s", "second", [(1.30, 0.62), (1.38, 0.40), (2.06, 0.40), (2.40, 0.54), (2.40, 0.62)], 0.34, 0, 0.04)
    kit.join("SpineKeel", spine, keel)

    # ---- muzzle: collar, three claws, glass core
    c = kit.lathe("Collar", "second", [(2.32, 0.46), (2.40, 0.56), (2.62, 0.62), (2.68, 0.56)], 12, z=AXIS, bevel=0.0)
    cut(kit, c, kit.lathe("c", "second", [(2.50, 0.30), (2.8, 0.50)], 12, z=AXIS))
    angles = (0, 120, 240)
    around(kit, "Claws", lambda: sharpen(kit, kit.plate("c", "body", [(x, AXIS + r) for x, r in (
        (2.34, 0.50), (2.40, 0.70), (2.62, 0.88), (2.86, 0.92), (3.10, 0.82), (3.04, 0.66), (2.84, 0.72), (2.70, 0.54))], 0.36, 0, 0.035), 2.7, 0, 0.7), angles)
    around(kit, "ClawTips", lambda: sharpen(kit, kit.plate("c", "metal", [(x, AXIS + r) for x, r in (
        (2.94, 0.87), (3.12, 0.84), (3.36, 0.56), (3.32, 0.42), (3.10, 0.60), (2.94, 0.67))], 0.26, 0, 0.02), 3.05, 0, 0.12), angles)
    kit.lathe("Core", "glass", [(2.52, 0.14), (2.60, 0.27), (2.76, 0.35), (2.92, 0.35), (3.08, 0.25), (3.16, 0.10)], 12, z=AXIS)
    kit.lathe("CoreLight", "light", [(2.68, 0.08), (2.76, 0.17), (2.90, 0.17), (2.98, 0.08)], 8, z=AXIS)

    # ---- grip, trigger, side handle
    g = kit.plate("g", "second", [
        (0.32, 0.54), (0.24, 0.24), (0.27, 0.12), (0.15, -0.12), (0.17, -0.24), (0.04, -0.54), (-0.40, -0.44), (-0.27, -0.05), (-0.22, 0.22), (-0.44, 0.40), (-0.46, 0.54)], 0.40, 0, 0.06)
    kit._apply(g)
    kit.join("Grip", g, both(kit, "p", lambda: kit.plate("p", "second", [
        (0.10, 0.24), (0.12, 0.12), (0.01, -0.12), (0.02, -0.24), (-0.06, -0.40), (-0.27, -0.35), (-0.16, -0.05), (-0.10, 0.18)], 0.07, 0.195, 0)))
    kit.join("TriggerGroup",
             kit.plate("t", "metal", [(0.06, -0.52), (0.03, -0.64), (-0.44, -0.53), (-0.42, -0.42)], 0.46, 0, 0.03),
             kit.plate("t", "metal", [(0.18, 0.0), (0.66, 0.0), (0.84, 0.16), (0.80, 0.54), (0.68, 0.54), (0.72, 0.22), (0.62, 0.12), (0.18, 0.12)], 0.22, 0, 0.025),
             kit.plate("t", "metal", [(0.38, 0.54), (0.56, 0.54), (0.53, 0.38), (0.47, 0.28), (0.53, 0.18), (0.42, 0.20), (0.36, 0.34)], 0.10, 0, 0))
    handle = [kit.plate("h", "second", [(1.64, 0.44), (2.12, 0.44), (2.04, 0.30), (2.06, 0.06), (2.00, -0.14), (2.06, -0.42), (1.98, -0.50), (1.70, -0.50), (1.64, -0.42), (1.72, 0.20)], 0.36, 0, 0.06)]
    handle += [kit.plate("h", "second", [(1.70, z), (2.0, z + 0.05), (2.0, z + 0.13), (1.70, z + 0.08)], 0.42, 0, 0.015) for z in (-0.32, -0.15, 0.02)]
    kit.join("SideHandle", *[kit.move(o, (0, 0, 0), (24, 0, 0), (0, 0, 0.5)) for o in handle])

    # ---- sight box
    s = kit.plate("s", "metal", [(-0.40, 1.60), (0.46, 1.60), (0.46, 1.72), (0.34, 1.78), (0.50, 2.08), (0.44, 2.15), (-0.02, 2.10), (-0.16, 1.98), (-0.08, 1.76), (-0.40, 1.72)], 0.50, 0, 0.03)
    cut(kit, s, box(kit, "c", "metal", (-0.5, 0.8), (-0.17, 0.17), (1.79, 2.03)),
        kit.plate("c", "metal", [(0.04, 1.84), (0.24, 1.84), (0.34, 2.02), (0.02, 2.00)], 1))
    knob = across(kit, "k", "metal", -0.26, 1.72, 0.08, (-0.31, 0.31), 8)
    kit.join("Sight", s, knob)
    kit.plate("SightLens", "glass", [(0.25, 1.77), (0.29, 1.77), (0.40, 2.05), (0.36, 2.05)], 0.36, 0, 0)

    kit.point("Muzzle", 3.30, 0, AXIS)
    kit.point("LeftGrip", 1.86, 0.20, 0.04)
    kit.point("Cell", 1.16, 0, 0.14)
