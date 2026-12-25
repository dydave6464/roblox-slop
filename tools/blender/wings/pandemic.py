"""Pandemic (evolution of Venom): the veins have burst. Four torn wings; glass is left only in some cells, the veins end in the air as barbs,
and out of their joints swell glowing sacs that hang and drip."""
from toxic_parts import BACK, Net, V, curve, hang, horn, key, lerp, pustule, slime, smooth, square, start, sting, swing, way

FORE = ([(0.4, -0.15, 0.35), (1.5, -0.95, 2.7), (3.5, -1.45, 5.0), (6.0, -1.7, 6.3), (8.5, -1.7, 6.2), (10.0, -1.5, 4.7)],
        [(0.4, -0.15, 0.0), (1.9, -0.85, 1.3), (3.9, -1.25, 2.2), (6.2, -1.45, 2.7), (8.3, -1.5, 3.2), (10.0, -1.5, 4.7)])
REAR = ([(0.4, -0.2, -0.1), (2.2, -1.2, 0.75), (4.6, -1.75, 0.65), (6.9, -1.9, -0.4), (8.3, -1.8, -2.4)],
        [(0.4, -0.2, -0.4), (1.6, -1.05, -1.1), (3.5, -1.5, -2.0), (5.6, -1.7, -2.3), (8.3, -1.8, -2.4)])
ROWS = [0.0, 0.18, 0.42, 0.7, 1.0]


def glass(u, t):
    c = lerp(0.12, 0.85, smooth(u) * smooth(t * 1.5))
    return c * 0.62, c * 0.95, c


def torn(w, name, edges, steps, links, gone, stings, thick, delay, parent):
    r = w.rng
    net = Net(w, *edges, ROWS, steps, lambda i: (0.0, 0.2, 0.08, 0.26)[i % 4] if 0 < i < steps else 0.0, name=name, links=links, wild=0.32, delay=delay, parent=parent)
    skip = {c for c in gone if c[0] == 3 and r.random() < 0.6}
    net.veins("body", 0.27, 0.13, skip=skip)
    net.holes |= gone
    net.draw("glass", glass, under=0.9)
    one, two = net.names
    points = net.lead

    def radius(t):
        near = max(0.0, 1 - min(abs(t - u) for u, _ in stings) / 0.035)
        return lerp(thick, 0.05, t ** 0.9) * (1 + 0.5 * near)
    w.tube("body", curve(points, 2 * steps), radius, 5, steps=2 * steps, shade=[0.55, 0.85, 1.0], weights=one, crease=35)
    for u, size in stings:
        p = key(points, u)
        d = (key(points, u + 0.02) - p).normalized()
        sting(w, "second", p, -square(d, BACK)[0], d, size, 0.09 + 0.07 * size, one)
    # veins that stick out of the hind edge
    for i in range(2, steps):
        n = 4 if {(3, i), (3, i - 1)} - gone else 3 if {(2, i), (2, i - 1)} - gone else 2  # from the last vein that still holds
        a, b = net.at(ROWS[n - 1], net.ts[i])[0], net.at(ROWS[n], net.ts[i])[0]
        out = (b - a).normalized()
        along = (net.at(1.0, net.ts[i])[0] - net.at(1.0, net.ts[i - 1])[0]).normalized()
        size = (1.0, 0.55, 1.35, 0.7)[i % 4] * lerp(0.8, 1.0, i / steps) * (1.5 if n < 4 else 1)
        if size > 0.6:
            sting(w, "body", b - out * 0.1, out, along, size, 0.1, two, (0.8, 1.0), 3)
    return net


def build(w):
    start(w, "insect")
    w.arm(*(key([V(p) for p in FORE[0]], u) for u in (0, 0.09, 0.18, 0.27)))
    w.chain("hips", [V(REAR[0][0]), key([V(p) for p in REAR[0]], 0.1)], None, "arm", stiffness=(0.95, 0.95), delay=(0.04, 0.04), names=["hip"])  # carries the hind wing
    fore = torn(w, "fore", FORE, 14, 4, {(3, 4), (3, 5), (2, 5), (3, 8), (3, 9), (2, 9), (1, 9), (3, 11), (3, 12), (2, 12), (0, 7), (1, 7), (0, 11)},
                ((0.16, 0.8), (0.27, 1.1), (0.38, 1.5), (0.5, 1.1), (0.62, 1.8), (0.74, 1.2), (0.86, 1.4)), 0.27, 0.0, "arm1")
    rear = torn(w, "rear", REAR, 10, 3, {(3, 3), (2, 3), (3, 6), (3, 7), (2, 7), (1, 5), (0, 8)}, ((0.3, 0.7), (0.48, 1.0), (0.66, 0.8), (0.82, 1.1)), 0.2, 0.05, "hip")
    for edges, chain in ((FORE, "forelead"), (REAR, "rearlead")):
        p = V(edges[0][-1])
        d = (p - V(edges[0][-2])).normalized()
        horn(w, "second", p - d * 0.2, [d * 0.8, d * 1.5 + way(-120) * 0.5, d * 1.5 + way(-125) * 1.4], 0.16, w.chains[chain][-1], 5, 5, (0.6, 1.0))
    # ---- sacs
    spots = ((fore, 2, 3, 0.42), (fore, 3, 6, 0.55), (fore, 1, 8, 0.36), (fore, 3, 10, 0.44), (rear, 2, 2, 0.36), (rear, 3, 5, 0.46), (rear, 2, 7, 0.32))
    for k, (net, n, i, size) in enumerate(spots):
        p, q, _ = net.at(net.us[n], net.ts[i])
        chain = w.chains[net.names[1 if n > 1 else 0]]
        name = w.bone(f"sac{k + 1}", p, p + V((0, 0, -size * 2)), chain[min(len(chain) - 1, int(i / net.steps * len(chain)))], "ribbon", stiffness=0.5, delay=0.25)
        middle = p + BACK * size * 0.45 - V((0, 0, size * 0.8))
        pustule(w, middle, size, name)
        if k % 2:
            slime(w, middle - V((0, 0, size)), size * 2.4, size * 0.26, name)
    # ---- shoulder
    for i, (long, up, out, r) in enumerate(((1.9, 1.2, 0.2, 0.26), (1.5, 0.4, 1.0, 0.24))):
        horn(w, "second", V((0.45 + 0.1 * i, -0.4 - 0.05 * i, 0.35 - 0.3 * i)), [V((out, -0.5, up)) * long * 0.55, V((out * 1.1, -0.6, up * 1.5)) * long * 0.9], r, "arm1", 5, 4, (0.5, 1.0))
    w.point("Tip", FORE[0][-1])
    w.point("Edge", REAR[0][-1])
    w.point("Drip", fore.at(0.7, fore.ts[6])[0] - V((0, 0.2, 1.6)))
    w.point("Aura", (0, -0.6, 0.6))
    w.poses["up"], w.poses["down"] = w.flap(1, arm=(20, 6, 4), lag=6, bend=5), w.flap(-1, arm=(36, 8, 6), lag=6, bend=5)
    w.poses["up"]["hip"], w.poses["down"]["hip"] = (0, 0, 16), (0, 0, -12)
    w.poses["settle"] = swing(w, {}, [("arm1", 53, 60), ("hip", 46, 62)])
    w.poses["fold"] = swing(w, {}, [("arm1", 46, 71), ("hip", 44, 72)])
    for pose in w.poses.values():
        hang(w, pose, [f"sac{k + 1}" for k in range(len(spots))])
