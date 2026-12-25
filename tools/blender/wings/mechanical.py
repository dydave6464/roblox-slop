"""Mechanical (common): robot wings. Shoulder block, armoured upper arm, forearm on two rails, pistons that really slide,
six two-part blades that fold like a fan, forearm flaps, one jet engine with a turning fan a side. The light lives in the gaps."""
import math

from mathutils import Vector

from kit import BACK, square, way

V = Vector


def spot(origin, along, normal=BACK):
    """(x to the trailing side, y along, z to the back) of a piece -> place."""
    x, y, z = square(along, normal)
    return lambda a, b, c=0.0: Vector(origin) + x * a + y * b + z * c


def joint(w, place, radius, depth, bone, sides=12):
    """Hinge: drum, glowing groove, cap with a bolt, on both faces."""
    p = Vector(place)
    r, d = radius, depth / 2
    w.lathe("second", [(-d, r * 0.72), (-d * 0.86, r), (d * 0.86, r), (d, r * 0.72)], p, BACK, sides, [1.0, 0.8, 0.8, 1.0], bone)
    for s in (1, -1):
        w.lathe("light", [(0, r * 0.6), (d * 0.1, r * 0.6)], p + BACK * d * s * 0.97, BACK * s, sides, 1.0, bone)
        w.lathe("metal", [(0, r * 0.47), (d * 0.22, r * 0.47), (d * 0.3, r * 0.38)], p + BACK * d * s * 0.97, BACK * s, 6, [0.7, 1, 1], bone)


def blade(w, base, along, length, width, inner, outer, normal=BACK):
    """Two hinged halves: main plate, lower side plate, light in the slot between them."""
    def cut(points):
        return [(x * width, y * length) for x, y in points]

    def put(slot, points, thick, cham, bone, shade, lift=0.0, side=0.6):
        w.plate(slot, cut(points), base, along, normal, thick, cham, shade, side, bone, lift)
    put("body", [(-0.12, 0.02), (-0.34, 0.15), (-0.36, 0.5), (0.05, 0.435), (0.05, 0.06)], 0.13, 0.03, inner, (0.8, 0.95), side=1.0)
    put("body", [(-0.36, 0.53), (-0.3, 0.8), (-0.06, 1.0), (0.05, 0.93), (0.05, 0.465)], 0.1, 0.025, outer, (0.88, 1.0), side=1.0)
    put("light", [(-0.33, 0.55), (-0.27, 0.8), (-0.05, 0.985), (-0.32, 0.815), (-0.44, 0.55)], 0.05, 0, outer, (0.75, 1.0))  # rim against the dark sky
    put("second", [(0.13, 0.13), (0.42, 0.21), (0.48, 0.38), (0.13, 0.42)], 0.09, 0.02, inner, (0.7, 1.0))
    put("second", [(0.13, 0.45), (0.48, 0.41), (0.46, 0.66), (0.33, 0.7), (0.31, 0.8), (0.13, 0.88)], 0.07, 0.02, outer, (0.8, 1.0))
    put("light", [(0.02, 0.11), (0.16, 0.13), (0.16, 0.43), (0.02, 0.44)], 0.045, 0, inner, (0.6, 0.9))
    put("light", [(0.02, 0.47), (0.16, 0.45), (0.16, 0.87), (0.02, 0.92)], 0.045, 0, outer, (0.8, 1.0))
    put("second", [(-0.26, 0.18), (-0.27, 0.42), (-0.04, 0.38), (-0.04, 0.14)], 0.17, 0.02, inner, 0.95)  # raised step
    at = spot(base, along, normal)
    w.tube("metal", [at(-0.39 * width, 0.518 * length), at(0.08 * width, 0.449 * length), at(0.52 * width, 0.4 * length)], 0.06, 6, weights=inner, shade=1.0)
    w.lathe("metal", [(-0.12, 0.1), (0.12, 0.1)], at(0, 0), normal, 8, 0.9, inner)


def build(w):
    root, elbow, wrist, end = V((0.55, -0.5, 0.15)), V((1.6, -0.8, 0.85)), V((2.2, -0.9, 2.2)), V((3.0, -0.95, 2.6))
    w.arm(root, elbow, wrist, end)
    up1, up2, up3 = elbow - root, wrist - elbow, end - wrist

    # ---- shoulder block: does not move
    w.plate("body", [(-0.42, -0.5), (-0.5, -0.2), (-0.42, 0.42), (0.05, 0.5), (0.34, 0.2), (0.34, -0.3), (0.1, -0.55)], (0.55, -0.24, 0.1), (0, 0, 1), BACK, 0.4, 0.07,
            (0.7, 1.0), weights="root")
    w.plate("second", [(-0.38, -0.4), (-0.42, 0.36), (-0.02, 0.44), (0.26, 0.16), (0.26, -0.26), (0.06, -0.45)], (0.55, -0.44, 0.1), (0, 0, 1), BACK, 0.12, 0.03, 0.9, weights="root")
    for z in (0.36, 0.26, 0.16):
        w.plate("light", [(-0.34, z), (-0.34, z + 0.045), (-0.02, z + 0.045), (-0.02, z)], (0.55, -0.44, 0.1), (0, 0, 1), BACK, 0.15, 0, 1.0, weights="root")
    joint(w, root + BACK * 0.12, 0.3, 0.5, "arm1")

    # ---- upper arm: core, armour on both sides of a glowing slot
    n1, n2 = up1.length, up2.length
    at = spot(root, up1)
    w.tube("metal", [root, elbow], 0.12, 6, weights="arm1", shade=0.8)
    w.plate("body", [(-0.24, 0.28), (-0.3, 0.45), (-0.24, n1 - 0.24), (-0.03, n1 - 0.2), (-0.03, 0.24)], root, up1, BACK, 0.42, 0.06, (0.75, 1.0), weights="arm1")
    w.plate("body", [(0.03, 0.24), (0.03, n1 - 0.2), (0.2, n1 - 0.3), (0.24, 0.5), (0.18, 0.3)], root, up1, BACK, 0.36, 0.05, (0.7, 0.9), weights="arm1")
    w.plate("light", [(-0.05, 0.3), (-0.05, n1 - 0.26), (0.05, n1 - 0.26), (0.05, 0.3)], root, up1, BACK, 0.3, 0, 1.0, weights="arm1")
    joint(w, elbow, 0.29, 0.56, "arm2")

    # ---- forearm: two rails, armour shell on the leading side, vents
    at2 = spot(elbow, up2)
    for x in (-0.12, 0.13):
        w.tube("metal", [at2(x, 0.1), at2(x, n2 - 0.1)], 0.055, 6, weights="arm2", shade=1.0)
    w.plate("body", [(-0.2, 0.24), (-0.38, 0.45), (-0.34, 1.05), (-0.2, n2 - 0.2), (-0.02, n2 - 0.26), (-0.02, 0.3)], elbow, up2, BACK, 0.36, 0.06, (0.8, 1.0), weights="arm2")
    w.plate("second", [(0.0, 0.42), (0.0, n2 - 0.4), (0.2, n2 - 0.46), (0.24, 0.5)], elbow, up2, BACK, 0.26, 0.04, 0.9, weights="arm2")
    for i in range(3):
        y = 0.56 + i * 0.17
        w.plate("light", [(0.04, y), (0.04, y + 0.06), (0.17, y + 0.06), (0.17, y)], elbow, up2, BACK, 0.29, 0, 1.0, weights="arm2")
    joint(w, wrist, 0.26, 0.5, "hand")

    # ---- hand: the plate that carries the fan
    n3 = up3.length
    w.plate("second", [(-0.14, 0.0), (-0.2, 0.3), (-0.12, n3 + 0.1), (0.12, n3 + 0.14), (0.3, 0.5), (0.26, 0.05)], wrist, up3, BACK, 0.14, 0.04, (0.8, 1.0), weights="hand", lift=-0.12)
    w.plate("body", [(-0.3, 0.12), (-0.36, 0.4), (-0.2, n3 + 0.2), (0.0, n3 + 0.1), (-0.06, 0.2)], wrist, up3, BACK, 0.34, 0.06, (0.8, 1.0), weights="hand")

    # ---- the fan: each blade a little nearer to the player than the one before
    fan = ((46, 2.8, 0.74), (24, 3.0, 0.82), (2, 2.9, 0.86), (-20, 2.65, 0.84), (-42, 2.3, 0.8), (-64, 1.9, 0.72))
    for i, (angle, long, wide) in enumerate(fan):
        u = i / 5
        base = end.lerp(wrist, u) + V((0.02, -0.02 + 0.075 * (2.5 - i), 0.02 - 0.1 * u))
        d = way(angle, 10 + 2 * i)
        name = f"f{i + 1}"
        names = w.chain(name, [base, base + d * long * 0.5, base + d * long], "hand", "plate", stiffness=(0.9, 0.7), delay=(0.15 + 0.04 * i, 0.2 + 0.04 * i))
        blade(w, base, d, long, wide, *names)

    guard = [(-0.2, 0.3), (-0.12, 1.3), (0.02, 1.52), (0.1, 1.18), (0.2, 1.12), (0.42, 1.34), (0.44, 0.98), (0.54, 0.86), (0.8, 0.94), (0.72, 0.58), (0.5, 0.22), (0.2, 0.12)]
    w.plate("body", guard, wrist, up3, BACK, 0.12, 0.035, (0.7, 0.9), 1.0, "hand", 0.3)  # stepped armour over the roots of the fan
    w.plate("second", [(-0.02, 0.4), (0.02, 1.0), (0.2, 0.92), (0.42, 0.72), (0.5, 0.52), (0.34, 0.3)], wrist, up3, BACK, 0.06, 0.02, 1.0, 0.8, "hand", 0.37)
    for (x, y), (x2, y2) in (((0.06, 0.48), (0.1, 0.9)), ((0.17, 0.45), (0.26, 0.78)), ((0.27, 0.41), (0.39, 0.64))):
        w.plate("light", [(x, y), (x2, y2), (x2 + 0.05, y2 - 0.04), (x + 0.05, y - 0.02)], wrist, up3, BACK, 0.03, 0, 1.0, weights="hand", lift=0.4)

    # ---- flaps under the forearm and the upper arm
    for i, (bone, origin, angle, long, wide) in enumerate((("arm2", at2(0.2, 1.1), -76, 1.5, 0.52), ("arm2", at2(0.2, 0.62), -84, 1.3, 0.5), ("arm1", at(0.2, 0.62), -96, 1.0, 0.46))):
        d = way(angle, 14)
        name = w.bone(f"flap{i + 1}", origin, origin + d * long, bone, "plate", stiffness=0.8, delay=0.15 + 0.04 * i)
        a, b = wide, long
        w.plate("body", [(-0.4 * a, 0.0), (-0.5 * a, 0.2 * b), (-0.42 * a, 0.72 * b), (-0.06 * a, b), (0.02 * a, 0.92 * b), (0.02 * a, 0.0)], origin, d, BACK, 0.1, 0.025, (0.7, 1.0), weights=name)
        w.plate("second", [(0.1 * a, 0.03 * b), (0.1 * a, 0.86 * b), (0.4 * a, 0.62 * b), (0.46 * a, 0.12 * b)], origin, d, BACK, 0.07, 0.02, (0.7, 1.0), weights=name)
        w.plate("light", [(0.0, 0.05 * b), (0.0, 0.88 * b), (0.13 * a, 0.82 * b), (0.13 * a, 0.05 * b)], origin, d, BACK, 0.04, 0, (0.7, 1.0), weights=name)
        w.tube("metal", [origin - square(d, BACK)[0] * a * 0.5, origin + square(d, BACK)[0] * a * 0.5], 0.06, 6, weights=name)

    # ---- pistons: elbow and wrist
    w.piston("p1", "arm1", at(-0.3, 0.42, 0.16), "arm2", at2(-0.42, 0.72, 0.16), 0.085)
    w.piston("p2", "arm2", at2(-0.36, 0.55, 0.0), "hand", spot(wrist, up3)(-0.34, 0.3), 0.06)

    # ---- the jet engine under the elbow
    thrust = way(-66, 50)
    top = elbow + V((0.0, -0.42, 0.12))
    eng = w.bone("engine", top, top + thrust * 1.15, "arm1", "engine", stiffness=0.9, delay=0.05)
    turn = w.bone("rotor", top + thrust * 0.02, top + thrust * 0.3, "engine", "engine", stiffness=1.0)
    w.lathe("body", [(0.16, 0.02), (0.14, 0.27), (0.0, 0.29), (0.02, 0.35), (0.28, 0.43), (0.56, 0.42)], top, thrust, 14, [0.3, 0.35, 0.8, 0.9, 1.0, 1.0], eng)
    w.lathe("light", [(0.54, 0.4), (0.63, 0.4)], top, thrust, 14, 1.0, eng)
    w.lathe("second", [(0.61, 0.4), (0.65, 0.42), (0.93, 0.38), (0.93, 0.33), (0.86, 0.32), (0.86, 0.02)], top, thrust, 14, [0.9, 1.0, 0.9, 0.6, 0.4, 0.4], eng)
    w.lathe("light", [(0.85, 0.305), (0.885, 0.305), (0.885, 0.2), (1.0, 0.12), (1.16, 0.01)], top, thrust, 12, [(0.8, 0.6, 0.5), (0.8, 0.6, 0.5), (0.9, 0.75, 0.65), 1.0, 1.0], eng)
    ax, ay, az = square(thrust, BACK)
    for k in range(7):  # nozzle leaves
        a = 2 * math.pi * k / 7
        out = ax * math.cos(a) + az * math.sin(a)
        w.plate("metal", [(-0.13, 0), (-0.09, 0.2), (0.09, 0.2), (0.13, 0)], top + thrust * 0.9 + out * 0.37, thrust - out * 0.12, out, 0.035, 0, (0.75, 1.0), weights=eng)
    for k in range(6):  # fan
        a = 2 * math.pi * k / 6
        out = ax * math.cos(a) + az * math.sin(a)
        side = thrust.cross(out)
        w.plate("metal", [(-0.05, 0.03), (-0.07, 0.22), (0.07, 0.22), (0.05, 0.03)], top + thrust * 0.09, out, thrust + side * 0.8, 0.02, 0, 1.0, weights=turn)
    w.lathe("metal", [(-0.1, 0.01), (-0.02, 0.06), (0.12, 0.08)], top, thrust, 8, 1.0, turn)
    for k, a in enumerate((-60, 60, 180)):  # fins, and the pylon to the arm
        a = math.radians(a - 90)
        out = ax * math.cos(a) + az * math.sin(a)
        w.plate("body", [(-0.34, 0.36), (0.02, 0.72), (0.2, 0.7), (0.22, 0.36)], top + thrust * 0.4, out, thrust.cross(out), 0.06, 0.015, (0.7, 1.0), weights=eng)
    w.plate("second", [(-0.16, 0.0), (-0.12, 0.5), (0.12, 0.5), (0.2, 0.0)], top + thrust * 0.3, elbow - top - thrust * 0.1, V((1, 0, 0)), 0.16, 0.03, 0.8, weights=eng)

    w.point("Tip", end + way(22, 12) * 2.95)
    w.point("Aura", (0, -0.6, 0.6))
    w.point("Engine", top + thrust * 0.95)
    w.notes["engine"] = "flame leaves the point Engine along +Y of the bone engine; turn the bone rotor about its Y"

    w.poses["up"] = w.flap(1, arm=(16, 14, 10), lag=5, bend=9)
    w.poses["down"] = w.flap(-1, arm=(30, 20, 14), lag=5, bend=9)
    settle = w.poses["settle"] = {}  # parked: arm folded, fan closed
    for b, a, k in (("arm1", 2, 34), ("arm2", 84, 14), ("hand", -40, 16)):
        w.aim(settle, b, way(a, k), BACK)
    for i in range(6):
        w.aim(settle, f"f{i + 1}_1", way(-65 - i * 4, 14), BACK)
    for i in range(3):
        w.aim(settle, f"flap{i + 1}", way(-88, 10), BACK)
    fold = {}
    for b, a, k in (("arm1", 30, 20), ("arm2", 96, 12), ("hand", -20, 10)):
        w.aim(fold, b, way(a, k), BACK)
    for i in range(6):
        w.aim(fold, f"f{i + 1}_1", way(-70 - i * 3, 8), BACK)
    for i in range(3):
        w.aim(fold, f"flap{i + 1}", way(-92, 8), BACK)
    w.poses["fold"] = fold
