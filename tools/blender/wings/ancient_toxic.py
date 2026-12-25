"""Ancient Toxic (legendary, crafted): the workshop of a poisoner, a thousand years old. Pipes of tarnished brass feed long tanks of glowing
poison; each tank ends in a notched blade. Round flasks hang below, a gauge sits on the wrist, chimneys stand on the shoulder."""
from toxic_parts import BACK, V, door, hang, key, lerp, math, slime, square, start, swing, way

ARM = [(0.5, -0.4, 0.15), (1.7, -1.0, 0.85), (2.5, -1.2, 2.5), (3.1, -1.25, 3.2)]
# place on the arm, angle, tank from/to, radius, length with the blade, share that is full, parent
TANKS = [(1.0, 72, 0.9, 3.0, 0.42, 6.6, 0.45, "hand"), (0.9, 46, 1.1, 4.1, 0.52, 8.6, 0.75, "hand"), (0.76, 21, 1.0, 4.1, 0.52, 9.0, 0.6, "hand"),
         (0.62, -4, 0.9, 3.7, 0.48, 7.9, 0.85, "arm2"), (0.48, -30, 0.8, 3.1, 0.42, 6.4, 0.65, "arm2")]
FLASKS = [((2.35, -1.3, 1.6), 3.4, 0.72, "arm2"), ((1.75, -1.35, 0.8), 3.0, 0.56, "arm1")]
OLD = [(1.0, 1.0, 1.0), (0.8, 0.9, 0.9), (0.55, 0.85, 0.95), (0.9, 0.95, 1.0)]  # brass, and brass with verdigris


def pipe(w, points, radius, weights, tint=OLD[0], steps=8, sides=6):
    w.tube("body", points, radius, sides, steps=steps, shade=[tuple(0.6 * c for c in tint), tint], weights=weights)


def collar(w, at, axis, radius, wide, weights, slot="body", tint=1.0, sides=8):
    w.lathe(slot, [(-wide / 2, radius * 0.92), (0, radius * 1.03), (wide / 2, radius * 0.92)], at, axis, sides, tint, weights)


def tank(w, p, d, low, high, radius, long, full, bone, blade_bone, tint):
    """Pipe, glass between two brass caps in a cage of rods, a level of liquid, and the blade."""
    x, y, z = square(d, BACK)
    pipe(w, [p, p + d * (low + 0.1)], 0.13, bone, tint, 2)
    w.lathe("body", [(low - 0.42, 0.14), (low - 0.2, radius * 0.75), (low - 0.08, radius * 1.18), (low + 0.1, radius * 1.18), (low + 0.12, radius * 0.9)], p, d, 8, [tint] * 5, bone)
    w.lathe("body", [(high - 0.12, radius * 0.9), (high - 0.1, radius * 1.18), (high + 0.08, radius * 1.18), (high + 0.3, radius * 0.7), (high + 0.62, 0.16)], p, d, 8, [tint] * 5, bone)
    w.lathe("glass", [(low + 0.05, radius), (high - 0.05, radius)], p, d, 9, 0.42, bone)
    top = lerp(low, high, full)
    w.lathe("light", [(low + 0.04, radius * 0.5), (lerp(low, top, 0.5), radius * 0.56), (top - 0.1, radius * 0.5), (top, radius * 0.2)], p, d, 6, [0.35, 0.65, 1.0, 1.0], bone)
    for k in range(4):  # the cage: brass bars, the one towards the player broad
        a = math.pi / 2 * k + math.pi / 2
        o = (x * math.cos(a) + z * math.sin(a)) * radius * 1.08
        w.tube("body", [p + d * low + o, p + d * high + o], 0.085 if k == 0 else 0.06, 4, steps=1, weights=bone, shade=tint)
    collar(w, p + d * lerp(low, high, 0.5), d, radius * 1.14, 0.2, bone, "body", tint)
    n, b, r = long - high - 0.45, high + 0.45, radius  # the blade: a hooked knife with a saw at its back
    blade = [(-0.3, 0.0), (-0.95, 0.12), (-1.05, 0.3), (-0.8, 0.36), (-1.0, 0.46), (-0.72, 0.52), (-0.88, 0.62), (-0.5, 0.8), (0.0, 1.0), (0.12, 0.78), (0.5, 0.55), (0.62, 0.3), (0.45, 0.12), (0.8, 0.04), (0.3, 0.0)]
    blade = [(u * r + 1.0 * v * v, v * n) for u, v in blade]
    w.plate("second", blade, p + d * b, d, BACK, 0.14, 0.05, (0.75, 1.0), 0.8, blade_bone)
    edge = [(0.12, 0.78), (0.54, 0.55), (0.68, 0.28), (0.4, 0.28), (0.26, 0.54)]
    w.plate("light", [(u * r + 1.0 * v * v + 0.03, v * n) for u, v in edge], p + d * b, d, BACK, 0.07, 0, (0.55, 0.9), weights=blade_bone)  # poison on the cutting edge
    collar(w, p + d * (b + 0.12 * n), d, 0.75 * r, 0.16, blade_bone, "body", tint, 6)


def flask(w, top, long, radius, bone):
    """A round flask on a bent pipe, half full."""
    top = V(top)
    c = top - V((0, 0, long - radius))
    neck = c + V((0, 0, radius * 1.7))
    down = V((0, 0, -1))
    pipe(w, [top, top + V((0.12, -0.1, -0.2 * long)), neck + V((0, 0, 0.1))], 0.1, bone, OLD[1], 5, 5)
    collar(w, neck, down, 0.27, 0.22, bone, tint=OLD[1])
    rings = [(-1.7 * radius, 0.2), (-0.95 * radius, 0.24), (-0.62 * radius, 0.75 * radius), (0.0, radius), (0.62 * radius, 0.78 * radius), (0.98 * radius, 0.1)]
    w.lathe("glass", rings, c, down, 9, 0.45, bone, crease=50)
    w.lathe("light", [(0.12 * radius, 0.62 * radius), (0.5 * radius, 0.52 * radius), (0.8 * radius, 0.1)], c, down, 7, [1.0, 0.7, 0.4], bone, crease=50)
    collar(w, c, down, radius * 1.06, 0.16, bone, "body", OLD[1], 9)
    w.lathe("body", [(0.9 * radius, 0.3 * radius), (1.02 * radius, 0.28 * radius), (1.4 * radius, 0.03)], c, down, 6, OLD[1], bone)
    slime(w, c + down * radius * 1.3, radius * 1.3, radius * 0.17, bone)


def wheel(w, at, axis, radius, bone, slot="second"):
    x, y, z = square(axis, V((0, 0, 1)))
    w.lathe(slot, [(-0.04, radius), (0.04, radius), (0.04, radius * 0.78), (-0.04, radius * 0.78)], at, axis, 10, 1.0, bone, ring=True)
    for a in (0.3, 0.3 + math.pi / 2):
        o = x * math.cos(a) + z * math.sin(a)
        w.tube(slot, [at - o * radius * 0.85, at + o * radius * 0.85], 0.035, 4, steps=1, weights=bone)
    w.tube("body", [at, at - V(axis).normalized() * 0.25], 0.07, 5, steps=1, weights=bone)


def build(w):
    start(w, "robot")
    w.arm(*ARM)
    line_, arm = [V(p) for p in ARM], w.follow("arm")
    # ---- the arm: one thick pipe, two thin ones wound along it, bands
    pipe(w, line_, 0.27, arm, OLD[0], 8, 7)
    for side, r, tint in ((1, 0.1, OLD[2]), (-1, 0.12, OLD[1])):
        pipe(w, [key(line_, t) + BACK * 0.24 * math.cos(5 * t + side) + V((side * 0.3 * math.cos(3 * t), 0, side * 0.26)) for t in (0, 0.2, 0.4, 0.6, 0.8, 1.0)], r, arm, tint, 8, 4)
    for u in (0.12, 0.34, 0.62, 0.86):
        d = key(line_, u + 0.03) - key(line_, u - 0.03)
        collar(w, key(line_, u), d, 0.38, 0.2, arm, "second")
    # ---- tanks with blades
    tips = []
    for i, (u, angle, low, high, radius, long, full, parent) in enumerate(TANKS):
        p, d = key(line_, u) + BACK * (0.12 * (i % 2)), way(angle, 9 + 3 * (i % 2))
        name = f"t{i + 1}"
        bones = w.chain(name, [p, p + d * (high + 0.45), p + d * long], parent, "plate", stiffness=(0.95, 0.85), delay=(0.08 + 0.03 * i, 0.14 + 0.03 * i))
        tank(w, p, d, low, high, radius, long, full, bones[0], bones[1], OLD[i % 4])
        tips.append(p + d * long)
    for i, (u, long, radius, parent) in enumerate(FLASKS):
        p = V(u)
        name = w.bone(f"flask{i + 1}", p, p - V((0, 0, long)), parent, "plate", stiffness=0.4, delay=0.25)
        flask(w, p, long, radius, name)
    # ---- the gauge on the wrist
    p = key(line_, 0.7) + BACK * 0.3
    w.lathe("body", [(-0.1, 0.4), (0.0, 0.58), (0.2, 0.58), (0.24, 0.46), (0.14, 0.44)], p, BACK, 10, [0.6, 0.9, 1.0, 1.0, 0.5], "hand")
    w.lathe("light", [(0.1, 0.44), (0.17, 0.44)], p, BACK, 10, 0.5, "hand")
    w.plate("second", [(-0.05, -0.12), (-0.02, 0.38), (0.02, 0.38), (0.05, -0.12)], p + BACK * 0.2, way(130), BACK, 0.04, 0, 0.3, weights="hand")
    for k in range(5):
        a = math.radians(200 - 55 * k)
        w.plate("second", [(-0.03, 0.3), (-0.03, 0.42), (0.03, 0.42), (0.03, 0.3)], p + BACK * 0.19, V((math.cos(a), 0, math.sin(a))), BACK, 0.03, 0, 0.5, weights="hand")
    # ---- chimneys and a valve on the shoulder, pipes that loop over the arm to the first tanks
    for (x, y, z), high, r, bone in (((1.0, -0.75, 0.4), 3.4, 0.21, "root"), ((1.5, -1.0, 0.7), 2.45, 0.18, "root")):  # they stay upright beside the head
        o = V((x, y, z))
        pipe(w, [o, o + V((-0.1, -0.05, 0.4 * high)), o + V((-0.28, -0.1, high))], r, bone, OLD[2], 3, 6)
        w.lathe("body", [(-0.1, r), (0.05, r * 1.5), (0.22, r * 1.5), (0.22, r * 1.1), (0.05, r * 0.9)], o + V((-0.28, -0.1, high)), V((-0.12, 0, 1)), 7, [0.8, 1, 1, 0.4, 0.3], bone, ring=True)
    wheel(w, key(line_, 0.27) + BACK * 0.62, BACK, 0.36, "arm1")
    for a, b, up, bone in ((0.36, 0, 1.3, "hand"), (0.5, 1, 0.9, "hand")):
        p, d = key(line_, a), way(TANKS[b][1], 9)
        q = key(line_, TANKS[b][0]) + d * (TANKS[b][2] - 0.25)
        lead = way(TANKS[b][1] + 90)
        pipe(w, [p, p + lead * up * 0.9 - d * 0.3, p.lerp(q, 0.6) + lead * up * 0.9, q], 0.09, bone, OLD[1], 6, 4)
    w.point("Tip", tips[1])
    w.point("Edge", tips[4])
    w.point("Smoke", V((0.72, -0.85, 4.0)))
    w.point("Aura", (0, -0.6, 0.6))

    def laid(arm, turn, back):
        pose = door(w, swing(w, {}, arm), [(f"t{i + 1}_1", a, back) for i, a in enumerate(turn)])
        return hang(w, pose, ["flask1", "flask2"])
    w.poses["up"] = laid([("arm1", 46, 24), ("arm2", 82, 12), ("hand", 62, 8)], (18, 20, 22, 22, 20), 10)
    w.poses["down"] = laid([("arm1", 4, 20), ("arm2", 38, 6), ("hand", 22, 4)], (-44, -36, -30, -24, -18), 6)
    w.poses["settle"] = laid([("arm1", 26, 34), ("arm2", 70, 26), ("hand", 56, 40)], (-24, -28, -27, -18, -4), 58)
    w.poses["fold"] = laid([("arm1", 32, 44), ("arm2", 78, 30), ("hand", 60, 40)], (-44, -46, -44, -32, -18), 70)
