"""Advanced Mechanical (common): a war machine. An X of five forked sabres that slide out of their sheaths, plasma between the prongs,
a turbine hub at the shoulder that carries both beams, two engines a side one under the other, antenna fins above it all."""
import math

from mathutils import Vector

from kit import BACK, lerp, square, way

V = Vector


def spot(origin, along, normal=BACK):
    """(x to the trailing side, y along, z to the back) of a piece -> place."""
    x, y, z = square(along, normal)
    return lambda a, b, c=0.0: Vector(origin) + x * a + y * b + z * c


def sabre(w, base, d, long, wide, sheath, blade):
    """Sheath on one bone; on the other a long upper prong with a barb, a short lower prong and plasma in the fork."""
    def put(slot, points, thick, cham, bone, shade, lift=0.0, side=0.6):
        w.plate(slot, [(x * wide, y * long) for x, y in points], base, d, BACK, thick, cham, shade, side, bone, lift)
    put("body", [(-0.36, 0.2), (-0.42, 0.44), (-0.86, 0.47), (-0.52, 0.56), (-0.4, 0.82), (0.16, 1.0), (-0.04, 0.78), (-0.1, 0.22)], 0.14, 0.035, blade, (0.72, 1.0), side=1.0)
    put("second", [(0.2, 0.2), (0.2, 0.58), (0.5, 0.83), (0.54, 0.64), (0.86, 0.54), (0.54, 0.46), (0.48, 0.22)], 0.12, 0.03, blade, (0.8, 1.0), side=0.9)
    put("light", [(-0.14, 0.22), (-0.12, 0.78), (0.15, 0.985), (0.04, 0.78), (0.1, 0.62), (0.24, 0.6), (0.24, 0.22)], 0.05, 0, blade, (0.7, 1.0))
    put("light", [(0.2, 0.56), (0.17, 0.61), (0.49, 0.85), (0.42, 0.74)], 0.05, 0, blade, 1.0)  # inner edge of the lower prong
    put("glass", [(0.02, 0.62), (0.0, 0.8), (0.13, 0.95), (0.46, 0.8), (0.22, 0.6)], 0.025, 0, blade, (0.6, 1.0))  # the field in the fork
    put("light", [(-0.48, 0.58), (-0.36, 0.82), (0.16, 1.0), (-0.42, 0.85), (-0.6, 0.57)], 0.04, 0, blade, (0.8, 1.0))
    put("body", [(-0.46, 0.0), (-0.66, 0.1), (-0.6, 0.27), (-0.36, 0.37), (0.12, 0.33), (0.3, 0.25), (0.64, 0.27), (0.56, 0.06), (0.3, 0.0)], 0.27, 0.06, sheath, (0.62, 0.92), side=0.8)
    put("second", [(-0.4, 0.06), (-0.4, 0.27), (0.06, 0.27), (0.38, 0.19), (0.38, 0.06)], 0.34, 0.03, sheath, 0.95)
    put("light", [(-0.28, 0.1), (-0.28, 0.24), (-0.14, 0.24), (-0.14, 0.1)], 0.37, 0, sheath, 1.0)
    put("light", [(-0.02, 0.1), (-0.02, 0.22), (0.1, 0.2), (0.1, 0.1)], 0.37, 0, sheath, 1.0)
    at = spot(base, d)
    w.tube("metal", [at(-0.46 * wide, 0.47 * long), at(0.52 * wide, 0.44 * long)], 0.06, 6, weights=blade)


def engine(w, name, top, thrust, size, parent):
    """Intake with a turning fan, ribbed body, a wide nozzle with eight leaves and a ring of plasma deep inside."""
    s = size
    eng = w.bone(name, top, top + thrust * 1.2 * s, parent, "engine", stiffness=0.9, delay=0.05)
    turn = w.bone("rotor" + name[-1], top + thrust * 0.02, top + thrust * 0.3 * s, name, "engine", stiffness=1.0)
    w.lathe("body", [(0.16 * s, 0.02), (0.14 * s, 0.3 * s), (-0.04 * s, 0.32 * s), (-0.02 * s, 0.4 * s), (0.22 * s, 0.47 * s), (0.42 * s, 0.47 * s)], top, thrust, 10, [0.3, 0.35, 0.8, 0.95, 1.0, 1.0], eng)
    w.lathe("light", [(0.4 * s, 0.44 * s), (0.49 * s, 0.44 * s)], top, thrust, 10, 1.0, eng)
    w.lathe("second", [(0.47 * s, 0.45 * s), (0.52 * s, 0.5 * s), (0.74 * s, 0.49 * s), (0.92 * s, 0.4 * s), (0.92 * s, 0.34 * s), (0.78 * s, 0.32 * s), (0.78 * s, 0.02)], top, thrust, 10, [0.9, 1.0, 1.0, 0.8, 0.5, 0.35, 0.35], eng)
    w.lathe("light", [(0.76 * s, 0.31 * s), (0.82 * s, 0.31 * s), (0.82 * s, 0.17 * s), (0.98 * s, 0.1 * s), (1.18 * s, 0.01)], top, thrust, 10, [0.7, 0.7, 0.85, 1.0, 1.0], eng)
    ax, ay, az = square(thrust, BACK)
    for k in range(8):
        a = 2 * math.pi * (k + 0.5) / 8
        out = ax * math.cos(a) + az * math.sin(a)
        w.plate("metal", [(-0.16 * s, 0), (-0.1 * s, 0.3 * s), (0.1 * s, 0.3 * s), (0.16 * s, 0)], top + thrust * 0.86 * s + out * 0.43 * s, thrust - out * 0.05, out, 0.04, 0, (0.7, 1.0), weights=eng)
    for k in range(5):
        a = 2 * math.pi * k / 5
        out = ax * math.cos(a) + az * math.sin(a)
        w.plate("metal", [(-0.06 * s, 0.03), (-0.09 * s, 0.27 * s), (0.09 * s, 0.27 * s), (0.05 * s, 0.03)], top + thrust * 0.06 * s, out, thrust + thrust.cross(out) * 0.8, 0.025, 0, 1.0, weights=turn)
    return eng


def build(w):
    root, hub, wrist, end = V((0.72, -0.5, 0.2)), V((1.72, -0.92, 0.5)), V((2.35, -1.05, 1.75)), V((2.95, -1.1, 2.15))
    w.arm(root, hub, wrist, end)
    up1, up2, up3 = hub - root, wrist - hub, end - wrist
    n1, n2, n3 = up1.length, up2.length, up3.length
    foot = V((2.5, -1.0, -0.42))
    down = foot - hub
    w.bone("boom", hub, foot, "arm1", "arm", stiffness=0.95, delay=0.05)  # kind arm: it takes part in the beat

    # ---- the reactor on the back: does not move
    w.plate("body", [(-0.52, -0.75), (-0.58, -0.3), (-0.5, 0.62), (-0.1, 0.8), (0.4, 0.42), (0.46, -0.1), (0.2, -0.62), (-0.1, -0.95)], (0.62, -0.26, 0.05), (0, 0, 1), BACK, 0.46, 0.08, (0.6, 1.0), weights="root")
    w.plate("second", [(-0.44, -0.6), (-0.44, 0.52), (-0.12, 0.66), (0.28, 0.34), (0.32, -0.08), (0.1, -0.52)], (0.62, -0.5, 0.05), (0, 0, 1), BACK, 0.16, 0.04, 0.9, weights="root")
    w.plate("light", [(-0.36, -0.52), (-0.36, 0.46), (-0.27, 0.5), (-0.27, -0.56)], (0.62, -0.5, 0.05), (0, 0, 1), BACK, 0.2, 0, (0.75, 1.0), weights="root")
    for z in (-0.44, 0.44):
        w.plate("light", [(-0.2, z), (-0.2, z + 0.06), (0.04, z + 0.04), (0.04, z - 0.02)], (0.62, -0.5, 0.05), (0, 0, 1), BACK, 0.2, 0, 1.0, weights="root")

    # ---- arm and turbine hub
    w.plate("body", [(-0.36, 0.0), (-0.42, 0.4), (-0.3, n1 - 0.1), (0.3, n1 - 0.1), (0.36, 0.3), (0.26, 0.0)], root, up1, BACK, 0.5, 0.08, (0.7, 0.95), weights="arm1")
    w.plate("light", [(-0.18, 0.16), (-0.12, n1 - 0.45), (0.0, n1 - 0.45), (-0.06, 0.16)], root, up1, BACK, 0.54, 0, 1.0, weights="arm1")
    w.lathe("second", [(-0.36, 0.42), (-0.3, 0.56), (0.3, 0.56), (0.38, 0.44)], hub, BACK, 12, [0.8, 0.8, 0.9, 1.0], "arm1")
    for s in (1, -1):
        w.lathe("light", [(0.0, 0.41), (0.05, 0.41)], hub + BACK * 0.355 * s, BACK * s, 12, 1.0, "arm1")
        w.lathe("body", [(0.0, 0.32), (0.09, 0.32), (0.14, 0.22)], hub + BACK * 0.36 * s, BACK * s, 8, [0.6, 0.95, 1.0], "arm1")
    w.lathe("light", [(0.0, 0.12), (0.05, 0.1)], hub + BACK * 0.49, BACK, 6, 1.0, "arm1")

    # ---- upper beam
    at2 = spot(hub, up2)
    w.plate("body", [(-0.3, 0.36), (-0.44, 0.6), (-0.36, n2 + 0.05), (-0.1, n2 + 0.12), (-0.03, 0.42)], hub, up2, BACK, 0.42, 0.07, (0.75, 1.0), weights="arm2")
    w.plate("second", [(0.06, 0.4), (0.06, n2 + 0.04), (0.3, n2 - 0.1), (0.36, 0.62), (0.28, 0.42)], hub, up2, BACK, 0.34, 0.05, (0.75, 1.0), weights="arm2")
    w.plate("light", [(-0.06, 0.45), (-0.06, n2), (0.09, n2), (0.09, 0.45)], hub, up2, BACK, 0.24, 0, 1.0, weights="arm2")
    w.lathe("second", [(-0.27, 0.22), (-0.22, 0.3), (0.24, 0.3), (0.3, 0.22)], wrist, BACK, 10, [0.8, 0.8, 0.9, 1.0], "hand")
    w.lathe("light", [(0, 0.17), (0.05, 0.15)], wrist + BACK * 0.29, BACK, 6, 1.0, "hand")

    # ---- three sabres above, two below
    fans = [("f1", "hand", end + V((0.05, 0.03, 0.12)), 44, 3.5, 0.7), ("f2", "hand", end + V((0.0, -0.13, -0.18)), 27, 4.2, 0.82), ("f3", "hand", end + V((-0.25, -0.29, -0.5)), 9, 3.2, 0.7),
            ("f4", "boom", foot + V((0.05, -0.1, 0.1)), -33, 3.8, 0.78), ("f5", "boom", foot + V((-0.25, -0.26, -0.1)), -54, 3.0, 0.7)]
    for i, (name, parent, base, angle, long, wide) in enumerate(fans):
        d = way(angle, 11 + 2 * i)
        a, b = w.chain(name, [base, base + d * long * 0.4, base + d * long], parent, "plate", stiffness=(0.95, 1.0), delay=(0.14 + 0.04 * i, 0.14 + 0.04 * i))
        sabre(w, base, d, long, wide, a, b)
        w.point("Arc" + name[1], base + d * long * 0.7)

    # ---- guards over the roots of both groups
    w.plate("body", [(-0.42, -0.1), (-0.5, 0.5), (-0.24, 1.15), (0.0, 1.3), (0.12, 0.98), (0.46, 0.9), (0.72, 0.56), (0.62, 0.1), (0.2, -0.24)], wrist, up3, BACK, 0.16, 0.05, (0.65, 1.0), 0.9, "hand", 0.4)
    w.plate("second", [(-0.2, 0.36), (-0.1, 0.96), (0.12, 0.8), (0.38, 0.68), (0.46, 0.4), (0.2, 0.22)], wrist, up3, BACK, 0.07, 0.02, 1.0, 0.8, "hand", 0.5)
    w.plate("light", [(-0.1, 0.38), (-0.05, 0.88), (0.05, 0.8), (0.02, 0.36)], wrist, up3, BACK, 0.05, 0, 1.0, weights="hand", lift=0.54)
    nb = down.length
    w.plate("body", [(-0.34, 0.3), (-0.42, 0.8), (-0.2, nb + 0.4), (0.12, nb + 0.55), (0.34, nb + 0.1), (0.36, 0.5), (0.24, 0.3)], hub, down, BACK, 0.4, 0.07, (0.65, 1.0), weights="boom")
    w.plate("second", [(-0.24, 0.55), (-0.2, nb + 0.2), (0.08, nb + 0.32), (0.2, nb), (0.2, 0.6)], hub, down, BACK, 0.48, 0.03, 0.9, weights="boom")
    w.plate("light", [(-0.04, 0.62), (-0.04, nb + 0.16), (0.06, nb + 0.16), (0.06, 0.62)], hub, down, BACK, 0.52, 0, 1.0, weights="boom")

    # ---- pistons
    w.piston("p1", "arm1", spot(root, up1)(-0.36, 0.45, 0.12), "arm2", at2(-0.44, 0.95, 0.1), 0.09)
    w.piston("p2", "arm1", spot(root, up1)(0.4, 0.55, 0.2), "boom", spot(hub, down)(0.36, 0.85, 0.16), 0.08)

    # ---- antenna fins
    for i, (angle, long, base) in enumerate(((60, 3.5, wrist + V((-0.1, 0.05, 0.3))), (72, 2.2, wrist + V((-0.28, 0.12, 0.2))))):
        d = way(angle, 16)
        name = w.bone(f"fin{i + 1}", base, base + d * long, "hand", "plate", stiffness=0.7, delay=0.12)
        w.plate("body", [(-0.1, 0.0), (-0.15, 0.3 * long), (-0.04, long), (0.03, 0.96 * long), (0.03, 0.42 * long), (0.13, 0.32 * long), (0.12, 0.0)], base, d, BACK, 0.09, 0.02, (0.7, 1.0), weights=name)
        w.plate("light", [(-0.02, 0.36 * long), (0.0, 0.99 * long), (0.07, 0.9 * long), (0.1, 0.4 * long)], base, d, BACK, 0.05, 0, (0.7, 1.0), weights=name)

    # ---- engines
    thrust = way(-72, 52)
    e1 = V((0.98, -1.05, -0.2))
    e2 = V((1.78, -1.32, -0.42))
    engine(w, "engine1", e1, thrust, 1.0, "arm1")
    engine(w, "engine2", e2, way(-62, 48), 0.82, "boom")
    w.plate("second", [(-0.2, 0.0), (-0.16, 0.7), (0.16, 0.7), (0.24, 0.0)], e1 + thrust * 0.3, hub - e1, V((1, 0, 0)), 0.2, 0.04, 0.8, weights="arm1")

    w.point("Tip", fans[1][2] + way(27, 13) * 4.2)
    w.point("Aura", (0, -0.7, 0.4))
    w.point("Engine1", e1 + thrust)
    w.point("Engine2", e2 + way(-62, 48) * 0.82)
    w.point("Hub", hub + BACK * 0.55)
    w.notes["engine"] = "flames leave Engine1 and Engine2 along +Y of the bones engine1 and engine2; turn rotor1 and rotor2 about their Y"
    w.notes["arcs"] = "plasma arcs jump Arc1 -> Arc2 -> Arc3 -> Arc4 -> Arc5 (points on the blades f1_2 ... f5_2)"
    # ---- poses. The boom opens the X on the way up; parked, the sabres slide into their sheaths and all points hang down
    up, down_ = w.poses["up"], w.poses["down"] = w.flap(1, arm=(14, 13, 10), lag=5, bend=8), w.flap(-1, arm=(24, 18, 14), lag=5, bend=8)
    up["boom"], down_["boom"] = (0, 0, -20), (0, 0, 22)
    up["fin1"], up["fin2"], down_["fin1"], down_["fin2"] = (0, 0, 8), (0, 0, 4), (0, 0, -18), (0, 0, -26)
    settle, fold = w.poses["settle"], w.poses["fold"] = {}, {}
    for pose, limbs, blades, slide in (
            (settle, (("arm1", 6, 34), ("arm2", 78, 14), ("hand", -30, 18), ("boom", -62, 34)), ((-58, 16), (-65, 20), (-72, 24), (-76, 34), (-88, 38)), 0.3),
            (fold, (("arm1", 26, 26), ("arm2", 94, 12), ("hand", -10, 12), ("boom", -84, 26)), ((-72, 12), (-77, 15), (-82, 18), (-86, 24), (-92, 28)), 0.32)):
        for bone, a, k in limbs:
            w.aim(pose, bone, way(a, k), BACK)
        for i, ((a, k), fan) in enumerate(zip(blades, fans)):
            w.aim(pose, f"f{i + 1}_1", way(a, k), BACK)
            pose[f"f{i + 1}_2"] = (0, 0, 0, 0, round(-slide * fan[4], 3), 0)
        w.aim(pose, "fin1", way(28, 52), BACK)
        w.aim(pose, "fin2", way(44, 50), BACK)
    for pose in (up, down_):
        for i in range(5):
            pose[f"f{i + 1}_2"] = (0, 0, 0)
