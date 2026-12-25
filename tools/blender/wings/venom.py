"""Venom (rare): the wing of a hunting wasp. One long blade of dark wet glass between hard black veins, broad near its end and hooked;
stingers stand along the front edge, poison gathers in the lower cells and hangs from the hind edge in heavy drops."""
from toxic_parts import Net, V, curve, hang, horn, key, lerp, slime, smooth, square, start, sting, swing

LEAD = [(0.4, -0.15, 0.3), (1.9, -0.95, 2.1), (4.0, -1.4, 3.75), (6.3, -1.6, 4.75), (8.2, -1.6, 4.55), (9.0, -1.4, 2.9)]
HIND = [(0.4, -0.15, -0.15), (1.9, -0.85, 0.15), (3.9, -1.2, 0.2), (6.0, -1.35, 0.1), (7.9, -1.35, 0.9), (9.0, -1.4, 2.9)]
ROWS = [0.0, 0.14, 0.32, 0.54, 0.77, 1.0]  # long veins across the wing: front edge .. hind edge
STEPS = 16


def build(w):
    start(w, "insect")
    # the arm lies in the front edge; both chains of the wing hang on arm1, arm2 and hand carry nothing
    w.arm(*(key([V(p) for p in LEAD], u) for u in (0, 0.09, 0.18, 0.27)))
    net = Net(w, LEAD, HIND, ROWS, STEPS, lambda i: (0.0, 0.13, 0.17, 0.1)[i % 4] if 0 < i < STEPS else 0.0)
    net.draw("glass", lambda u, t: glass(u, t), under=0.9)
    net.veins("body", 0.24, 0.11)
    net.strip("body", [(1.0, t) for t in net.ts], [0.08, 0.13, 0.12, 0.06], 0.9, rise=0.045)
    # the dark mark near the end of the front edge, as wasps have it
    net.window("second", lambda u, t: 1.0, 0, 1, 10, 12, rise=0.03)
    for i, wide in ((3, 0.32), (7, 0.4), (11, 0.32)):
        net.pool("light", 4, i, 2, 0.8, wide, [0.8, 1.0, 0.8])
    # ---- the front edge: joints like a leg, a stinger at each
    points = [V(q) for q in LEAD]
    stings = (0.2, 0.3, 0.4, 0.5, 0.6, 0.7, 0.8, 0.9)

    def radius(t):
        near = max(0.0, 1 - min(abs(t - u) for u in stings) / 0.03)
        return lerp(0.25, 0.05, t ** 0.9) * (1 + 0.45 * near)
    w.tube("body", curve(LEAD, 32), radius, 6, steps=32, shade=[0.6, 0.85, 1.0], weights="lead", crease=35)
    for i, u in enumerate(stings):
        p = key(points, u)
        d = (key(points, u + 0.02) - p).normalized()
        out = -square(d, V((0, -1, 0)))[0]
        size = (0.75, 1.0, 1.3, 0.95, 1.6, 1.1, 1.3, 0.9)[i]
        sting(w, "second", p, out, d, size, 0.08 + 0.07 * size, "lead")
    p = points[-1]
    horn(w, "second", p + V((-0.03, 0, 0.2)), [V((0.05, 0.05, -0.8)), V((-0.5, 0.15, -1.9))], 0.17, w.chains["lead"][-1], 6, 5, (0.6, 1.0))
    for i in range(2, STEPS):  # bristles where the cross veins leave the hind edge
        a, b = net.at(0.8, net.ts[i])[0], net.at(1.0, net.ts[i])[0]
        size = (1.0, 0.0, 0.45, 0.6)[i % 4]
        if size:
            sting(w, "body", b, (b - a).normalized(), V((0.6, 0, -0.8)), size, 0.08, "hind", (0.9, 1.0), 3, 4)
    # ---- shoulder: overlapping plates of chitin with bristles
    for i, (long, up, out, r) in enumerate(((1.5, 1.1, 0.35, 0.24), (1.2, 0.55, 0.9, 0.22), (0.95, -0.75, 0.6, 0.2))):
        horn(w, "second", V((0.45 + 0.1 * i, -0.35 - 0.05 * i, 0.3 - 0.22 * i)), [V((out, -0.5, up)) * long * 0.55, V((out * 1.1, -0.6, up * 1.5)) * long * 0.9], r, "arm1", 5, 3, (0.5, 1.0))
    # ---- drops
    for k, (i, long, size) in enumerate(((3, 0.9, 0.12), (4, 1.7, 0.17), (8, 1.35, 0.15), (9, 0.7, 0.1), (12, 1.1, 0.14))):
        q, _, _ = net.at(1.0, net.ts[i])
        name = w.bone(f"drop{k + 1}", q, q - V((0, 0, long)), w.chains["hind"][min(3, int(i / 4))], "ribbon", stiffness=0.3, delay=0.3)
        slime(w, q + V((0, 0, 0.05)), long, size, name)
    w.point("Tip", LEAD[-1])
    w.point("Edge", net.at(1.0, 0.75)[0])
    w.point("Drip", net.at(1.0, net.ts[4])[0] - V((0, 0, 1.6)))
    w.point("Aura", (0, -0.6, 0.6))
    w.poses["up"], w.poses["down"] = w.flap(1, arm=(24, 6, 4), lag=5, bend=5), w.flap(-1, arm=(38, 8, 6), lag=5, bend=5)
    w.poses["settle"] = swing(w, {}, [("arm1", 40, 63)])
    w.poses["fold"] = swing(w, {}, [("arm1", 32, 72)])


def glass(u, t):
    c = lerp(0.16, 0.8, smooth(u * 0.9) * smooth(t * 1.6))
    return c * lerp(0.8, 0.95, u), c, c
    for pose in w.poses.values():
        hang(w, pose, [f"drop{k + 1}" for k in range(5)])
