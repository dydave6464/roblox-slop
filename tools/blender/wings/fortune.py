"""Fortune Wings (exclusive): the jackpot. On each side a wheel of fortune made of light turns in a golden frame, and scythe blades stand
round it like a whirl, all curved the same way, longer from blade to blade; coins and stars fly off their points."""
from kit import PALETTES, arc
from star_parts import *

PAIR = 14000
PALETTES["fortune"] = ((250, 190, 62), (128, 14, 28), (255, 226, 138))  # the light as it was painted; guns/kit.py has it as the game shows it

HUB = V((4.9, -1.45, 2.5))
AXIS = V((-0.1, -1, 0)).normalized()
R = 2.6
# angle at the rim, how far the blade leans on from there, length, width, bend: a whirl that grows until it breaks like a wave
BLADES = [(102, -2, 8.9, 1.75, 84), (75, -5, 8.7, 1.8, 72), (50, -8, 7.8, 1.75, 62), (25, -10, 6.6, 1.6, 56), (1, -12, 5.5, 1.4, 52), (-24, -14, 4.6, 1.2, 50), (-50, -16, 3.5, 1.0, 48), (-78, -18, 2.6, 0.84, 46)]
DAGGERS = [(90, 2.9), (63, 3.1), (37, 2.9), (13, 2.6), (-12, 2.2), (-37, 1.8), (-64, 1.4)]


def build(w):
    start(w, "bird")
    root, elbow, wrist = V((0.45, -0.3, 0.1)), V((1.7, -0.9, 0.9)), V((3.1, -1.25, 1.7))
    w.arm(root, elbow, wrist, HUB)
    w.tube("second", [root, elbow + V((0, 0.05, 0)), wrist + V((0, 0.6, 0)), HUB - AXIS * 0.5], [0.3, 0.4, 0.36, 0.3], 6, steps=6, shade=0.9, weights="arm")
    w.lathe("body", [(-0.62, 0.3), (-0.6, 0.62), (-0.44, 0.74), (-0.3, 0.6), (-0.3, 0.3)], HUB, AXIS, 12, [0.8, 1.0, 1.0, 0.7, 0.6], "hand")  # seen from the front: the boss of the axle
    for p, d, size in ((elbow + V((0, 0.05, 0)), wrist - elbow, 0.5), (wrist + V((0, 0.6, 0)), HUB - wrist, 0.46)):
        w.lathe("body", [(-0.16, size * 0.7), (-0.12, size), (0.12, size), (0.16, size * 0.7)], p, d.normalized(), 8, [0.7, 1.0, 1.0, 0.7], "arm")
    # ---- a golden claw comes from the shoulder and grips the wheel: one horn over it, one under it
    arm = w.follow("arm")
    for angles, spread, wide in (((196, 172, 148, 126, 108), (0.75, 0.7, 0.85, 1.35, 2.6), 1.3), ((212, 230, 248, 264), (0.45, 0.45, 0.75, 1.9), 1.15)):
        path = [root + V((0, -0.3, 0)), elbow + V((0, -0.45, -0.3 if angles[0] > 200 else 0.2))] + [HUB + way(q) * (R + e) - BACK * 0.02 for q, e in zip(angles, spread)]
        w.feather("body", None, None, None, wide, path=path, profile=[0.42, 0.7, 0.95, 1.0, 0.8, 0.45, 0.0], steps=11, lead=0.5, sweep=0, droop=0.2, thick=0.3, shade=[0.6, 0.8, 1.0, 1.0], weights=arm,
                  inlays=[dict(slot="second", start=0.34, end=0.86, width=0.34, sweep=0, steps=8, shade=1.0, rise=0.09)])
    # ---- the frame that carries the blades: thin below, heavy where it runs out into the great scythe
    rim = hoop(HUB, AXIS, R + 0.36, [-240 + 25 * k for k in range(9)])
    a, lean, long, wide, bend = BLADES[0]
    rim += [q[1] - V((0, 0.12, 0)) for q in arc(HUB + way(a, 6) * (R + 0.1), way(a - lean, 8), BACK, long, bend, ts=(0.09, 0.2, 0.32))]
    w.tube("body", rim, [0.06, 0.14, 0.2, 0.25, 0.3, 0.34, 0.38, 0.4, 0.4, 0.34, 0.2, 0.0], 6, steps=28, shade=1.0, weights="hand")
    band(w, "body", HUB, AXIS, R + 0.22, 0.5, 0.2, "hand", 36, side=0.6)
    for k in range(9):  # a row of old coins lies over the roots of the blades
        q = hoop(HUB, AXIS, R + 0.42, [22 + 19 * k])[0]
        coin(w, q + BACK * (0.4 + 0.1 * (k % 2)), 0.64 - 0.03 * k, "hand", (AXIS + V((0.12, 0, 0.2 * (-1) ** k))).normalized())
    # ---- the wheel of light
    ring = w.bone("ring", HUB, HUB + AXIS * 0.8, "hand", "engine", stiffness=1.0)
    band(w, "light", HUB, AXIS, R, 0.2, 0.16, ring, 32)
    x, y, z = square((0, 0, 1), AXIS)
    for k in range(8):  # curved like the blades, so that one sees it turn even when it stands still
        for slot, turn, long, wide, rise in (("light", 0, 2.5, 0.4, 0.09), ("second", 20, 2.05, 0.95, 0.0)):
            a = math.radians(45 * k + turn)
            d = y * math.cos(a) + x * math.sin(a)
            side = x * math.cos(a) - y * math.sin(a)
            o = HUB + d * (R - 0.02 if slot == "light" else R + 0.1) + AXIS * rise
            inlays = [] if slot == "light" else [dict(slot="body", start=0.0, end=1.02, width=0.3, lead=0.5, sweep=0, steps=5, shade=1.0, rise=0.08, point=2.0)]
            w.feather(slot, o, (-d - side * 0.55).normalized(), long, wide, normal=AXIS, bend=-46, steps=5, lead=0.5, sweep=0, droop=0.1, thick=0.2, profile=[1.0, 0.95, 0.75, 0.42, 0.0], shade=[1.0, 1.0], weights=ring, inlays=inlays)
    ring2 = w.bone("ring2", HUB, HUB + AXIS * 0.9, "hand", "engine", stiffness=1.0)
    c = HUB + AXIS * 0.12
    w.lathe("body", [(-0.2, 0.6), (0.02, 0.78), (0.16, 0.7), (0.14, 0.56), (0.2, 0.0)], c, AXIS, 16, [0.6, 1.0, 1.0, 0.6, 0.7], ring2)
    for k in range(4):
        a = math.radians(90 * k)
        d = y * math.cos(a) + x * math.sin(a)
        shard(w, "light", c + AXIS * 0.2 - d * 0.1, d, 0.98, 0.34, ring2, AXIS, 0.5, 0.25, shade=(1.0, 1.0))
    # ---- blades
    tips = []
    for i, (a, lean, long, wide, bend) in enumerate(BLADES):
        o = HUB + way(a, 6) * (R + 0.1) - BACK * (0.04 + 0.05 * (i % 2))
        d = way(a - lean, 8)
        two_parts = i < 7
        nodes = [q[1] for q in arc(o, d, BACK, long, bend, ts=(0, 0.45, 1) if two_parts else (0, 1))]
        name = f"f{i + 1}"
        w.chain(name, nodes, "hand", "plate", stiffness=(0.8, 0.6), delay=(0.05 + 0.015 * i, 0.12 + 0.015 * i))
        st = w.feather("second", o, d, long, wide, bend=bend, steps=9 if i < 5 else 6, lead=0.46, sweep=0.0, droop=0.14, thick=0.2,
                       profile=[0.5, 0.8, 0.97, 1.0, 0.92, 0.76, 0.56, 0.3, 0.0], shade=[0.5, 0.8, 1.0, 1.0], weights=name,
                       inlays=[dict(slot="body", start=0.0, end=1.03, width=0.62, lead=0.86, sweep=0, steps=7, point=2.2, shade=[0.6, 0.85, 1.0, 1.0], rise=0.03, grow=lambda q: 0.6 + 0.4 * smooth(q * 2.5)),
                               dict(slot="light", start=0.03, end=0.9, width=0.13, lead=0.2, sweep=0, steps=6, shade=1.0, rise=0.085)])
        tips.append((st[-1][1], st[-1][3]))
    for a, long in DAGGERS:  # short golden teeth between them
        w.feather("body", HUB + way(a, 4) * (R + 0.02) + BACK * 0.12, way(a + 8, 4), long, 0.62, bend=40, steps=4, lead=0.5, sweep=0, droop=0.14, thick=0.16, profile=[0.7, 1.0, 0.8, 0.45, 0.0], shade=[0.6, 1.0, 1.0], weights="hand")
    w.point("Tip", tips[1][0])
    w.point("Tip2", tips[2][0])
    w.point("Tip3", tips[3][0])
    w.point("Aura", (0, -0.6, 0.6))
    w.point("Wheel", HUB)
    # ---- coins and stars that fly off the points, on along the whirl
    n = 0
    for i, pieces in ((0, 2), (1, 1), (2, 2), (3, 1), (4, 1)):
        p, d = tips[i]
        x = square(d, BACK)[0]
        for k in range(pieces):
            n += 1
            q = p + d * (0.7 + 0.95 * k) + x * (0.1 + 0.4 * k)
            name = w.bone(f"loose{n}", q, q + d * 0.5, f"f{i + 1}_2", "plate", stiffness=0.4, delay=0.3)
            if (i + k) % 2:
                coin(w, q, 0.36 - 0.1 * k, name)
            else:
                sparkle(w, q, 0.52 - 0.14 * k, name)
    w.notes["rings"] = "ring (the wheel, 12 s a turn or faster) and ring2 (hub star, the other way) turn about their Y: the blades trail behind the turn"
    w.notes["aura"] = [  # as in WingAuras.LOOKS
        dict(kind="motes", at=["Tip", "Tip2", "Tip3"], rate=16, life=[0.6, 1.3], speed=[2, 5], size=0.3, rise=-1.2, long=0, colors=["body", "edge"]),
        dict(kind="fall", count=6, fall=2.2, size=[0.08, 0.3, 0.3], colors=["body", "edge"], glow=True),
        dict(kind="ring", count=14, **{"from": 2.1, "to": 2.9}, width=0.18, rays=True, spin=12),
        dict(kind="pulse", amount=0.2)]
    w.poses["up"], w.poses["down"] = w.flap(1, arm=(9, 4, 2), lag=6, bend=6), w.flap(-1, arm=(26, 8, 6), lag=6, bend=6)
    for name, ways in (("settle", ((46, 44), (44, 52), (24, 58))), ("fold", ((40, 62), (30, 68), (10, 72)))):
        for b, (a, back) in zip(("arm1", "arm2", "hand"), ways):
            w.aim(w.poses.setdefault(name, {}), b, way(a, back), flat(back))
        closer, back = (0.86, 60) if name == "settle" else (0.72, 76)
        for i, (a, lean, *_) in enumerate(BLADES):  # the whirl draws together a little
            w.aim(w.poses[name], f"f{i + 1}_1", way((a - lean) * closer + 4, back - 2 * (i % 2)), flat(back))


def coin(w, at, r, weights, axis=V((0.35, -1, 0.25)).normalized()):
    w.lathe("body", [(-0.06, r * 0.8), (-0.07, r), (0.07, r), (0.06, r * 0.8)], at, axis, 12, [0.7, 0.8, 1.0, 0.8], weights)
    w.lathe("light", [(-0.075, r * 0.36), (0.075, r * 0.36)], at, axis, 4, 1.0, weights)


def sparkle(w, at, r, weights):
    for a in (90, 0, 180, 270):
        shard(w, "light", at - way(a) * 0.08, way(a), r * (1.3 if a in (90, 270) else 0.9), r * 0.42, weights, thick=0.7, waist=0.15, shade=(1.0, 1.0))
