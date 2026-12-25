"""Shard (common): a dragonfly of splintered crystal. Two long narrow blades a side, crossed in a thin X: a thick dark vein in front,
few big cells, a glowing spot near each tip, splinters on the trailing edge and one pane that broke out."""
import math

from mathutils import Vector

from crystal_parts import cut, install, lattice, pane, spike, wire
from kit import BACK, key, square, way

V = Vector


def blade(w, name, hub, angle, back, long, wide, bow, missing, names=None):
    """One insect wing: rays along it, cells between them. Returns the place of its tip."""
    d = way(angle, back)
    t = square(d, BACK)[0]  # towards the trailing edge

    def axis(s):
        return hub + d * long * s - t * bow * math.sin(math.pi * s) + BACK * 0.5 * s * s
    points = [axis(i / 3) for i in range(4)]
    w.chain(name, points, None, "arm" if names else "plate", stiffness=(0.95, 0.75), delay=(0.0, 0.16), names=names)
    skin = w.follow(name)
    front = [0.05, 0.14, 0.18, 0.22, 0.28, 0.27, 0.16, 0.0]
    rear = [0.06, 0.28, 0.46, 0.6, 0.74, 0.74, 0.46, 0.0]

    def ray(share):
        def at(s):
            side = key(front, s) * -(1 - share) + key(rear, s) * share if share < 1 else key(rear, s) * (1.13 if round(s * 100) % 2 == 0 else 0.86)
            return axis(s) + t * wide * side + BACK * 0.16 * wide * math.sin(math.pi * min(1, share * 1.1)) * math.sin(math.pi * min(1, s * 1.2))
        return at
    rays = [ray(0.0), ray(0.3), ray(0.62), ray(1.0)]
    strips = [[(0.03, 0.03), (0.24, 0.21), (0.5, 0.45), (0.78, 0.72), (0.92, 0.88), (1, 1)],
              [(0.03, 0.03), (0.15, 0.17), (0.36, 0.33), (0.56, 0.6), (0.76, 0.82), (1, 1)],
              [(0.03, 0.04), (0.13, 0.16), (0.25, 0.32), (0.42, 0.5), (0.6, 0.68), (0.76, 0.84), (1, 1)]]
    cells, long_lines, cross = lattice(rays, strips, {3: [0.11, 0.23, 0.41, 0.59, 0.77, 0.93]})
    for c in cells:
        if (c["strip"], c["step"]) == missing:
            continue
        s = c["s"]
        spot = c["strip"] == 0 and c["step"] == 3
        if spot:
            pane(w, "light", c["loop"], skin, 0.09, 0.02, 1.0, 0.8, (0.3, 0.1), low=0.75)
            continue
        clear = c["strip"] == 2 and c["step"] in (3, 5) or c["strip"] == 1 and c["step"] == 3
        slot = "glass" if clear else ("second" if s < 0.3 and c["strip"] != 1 else "body")
        pane(w, slot, c["loop"], skin, 0.13, 0.02, 1.0, 1.0 if clear else 0.45 + 0.4 * s, (0.35 * w.rng.uniform(-1, 1), 0.3), low=0.42, jitter=0.2)
    wire(w, "second", long_lines[0], [0.15, 0.13, 0.11, 0.085, 0.06, 0.02], skin, 1.0, shade=[0.32, 0.42, 0.55])
    for k, r in ((1, [0.09, 0.06, 0.045, 0.02]), (2, [0.07, 0.05, 0.04, 0.015])):
        wire(w, "light", long_lines[k], r, skin, 1.3, shade=[0.7, 1.0])
    edge = long_lines[3]
    gap = [i for i, p in enumerate(edge) if missing and any((p - q).length < 0.01 for c in cells if (c["strip"], c["step"]) == missing for q in c["loop"])]
    for part in ([edge[:gap[0] + 1], edge[gap[-1]:]] if gap else [edge]):
        wire(w, "second", part, 0.036, skin, 1.0, shade=0.5)
    for k, (s, size) in enumerate(((0.5, 0.75), (0.68, 0.95), (0.82, 0.9))):  # splinters grown out of the edge
        p = rays[3](s)
        spike(w, "body", p - t * 0.26 - d * 0.3, t * 0.55 + d * (0.8 + 0.25 * k), size, 0.3, skin, 5, 0.45, 0.6, shade=(0.55, 1.0), low=0.5)
    spike(w, "body", axis(0.87), axis(1) - axis(0.88), long * 0.23, 0.3, skin, 5, 0.3, 0.6, shade=(0.6, 1.0), low=0.5)  # the point
    node = rays[0](0.5)
    spike(w, "second", node - d * 0.3 + t * 0.03, d - t * 0.42, 1.0, 0.26, skin, 5, 0.4, 0.8, shade=(0.5, 1.0))
    for line, c, one in cross:
        if one[0] < 1:
            wire(w, "second", line, 0.042, skin, 1.0, shade=0.45)
    return axis(1)


def build(w):
    install(w)
    tip = blade(w, "arm", V((0.42, -0.42, 0.25)), 36, 16, 6.0, 1.45, 0.3, None, ["arm1", "arm2", "hand"])
    blade(w, "low", V((0.4, -0.3, -0.08)), -15, 22, 5.3, 1.35, 0.22, (2, 3))
    # the joint: a cluster of crystals that holds both blades
    for i, (x, z, a, b, long, wide) in enumerate(((0.3, 0.1, 62, 30, 0.95, 0.4), (0.42, 0.12, 24, 40, 1.15, 0.42), (0.4, 0.0, -20, 34, 0.95, 0.4), (0.28, -0.1, -70, 30, 1.05, 0.36),
                                                  (0.3, 0.05, 100, 24, 0.7, 0.28), (0.36, 0.02, 4, 72, 0.6, 0.36))):
        spike(w, "body" if i % 2 else "second", V((x, -0.12, z)), way(a, b), long, wide, "root", 5, shade=(0.4, 1.0), low=0.45)
    w.point("Tip", tip)
    w.point("Aura", (0, -0.6, 0.4))
    w.poses["up"] = {"arm1": (6, 0, 30), "arm2": (4, 0, 3), "hand": (4, 0, 3), "low_1": (6, 0, 26), "low_2": (4, 0, 3), "low_3": (4, 0, 3)}
    w.poses["down"] = {"arm1": (-8, 0, -34), "arm2": (-4, 0, -3), "hand": (-4, 0, -3), "low_1": (-6, 0, -24), "low_2": (-4, 0, -3), "low_3": (-4, 0, -3)}
    fold = w.poses["fold"] = {}
    w.aim(fold, "arm1", way(-58, 53), V((0.8, -1, 0)))
    w.aim(fold, "low_1", way(-76, 54), V((0.8, -1, 0)))
    settle = w.poses["settle"] = {}
    w.aim(settle, "arm1", way(15, 55), V((-0.7, -0.64, 0.25)))
    w.aim(settle, "low_1", way(-34, 50), V((-0.5, -0.7, 0.1)))
