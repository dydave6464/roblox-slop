"""Prismatic (rare): a butterfly of stained glass. Panes between dark lead lines, small and cold at the body, three times as long and
hot at the edge, a dark border with lights in it, a blade-sharp fore wing and a long curved tail on the hind wing."""
import math

from mathutils import Matrix, Vector

from crystal_parts import install, lattice, pane, spike, wire
from kit import BACK, key, lerp, smooth, square, way

V = Vector
# from the body to the edge; the body colour is nearly white, so a tint shows almost pure
HUES = [(0.30, 0.95, 1.0), (0.16, 0.55, 1.0), (0.42, 0.28, 1.0), (0.85, 0.2, 0.95), (1.0, 0.18, 0.5), (1.0, 0.40, 0.22), (1.0, 0.68, 0.2)]


def spread(hub, spokes, back, dish):
    """Rays from a hub. spokes: [(angle, length, bow), ...]; bow: degrees by which a ray starts higher than it ends."""
    def ray(angle, long, bow, k):
        def at(s):
            d = way(angle + bow * (1 - s), back)
            return hub + d * long * s + BACK * (dish * math.sin(math.pi * min(1, s * 1.05)) + 0.75 * s * s + 0.05 * k)
        return at
    return [ray(*one, k) for k, one in enumerate(spokes)]


def glass(w, rays, strips, hub, skin, border, hot=0.0):
    cells, long_lines, cross = lattice(rays, strips)
    far = max((r(1) - hub).length for r in rays)

    def hue(s, k, strength):
        return tuple(min(1, x * strength) for x in key(HUES, max(0.0, min(1.0, s + hot + 0.07 * ((k % 3) - 1)))))
    for c in cells:
        k, loop = c["strip"], c["loop"]
        middle = sum(loop, V()) / len(loop)
        if c["step"] == len(strips[k]) - 2:  # the border: dark glass with a light in it
            pane(w, "second", loop, skin, 0.05, 0.02, 0.5, 0.34, low=0.6, jitter=0.2)
            out = (middle - hub).normalized()
            for face in (1, -1):
                spike(w, "light", middle - out * 0.42 + BACK * 0.05 * face, out, 0.56, 0.2, skin, 4, 0.6, 0.5, 0.0, 0.2, shade=(1, 1), low=0.85)
            continue

        def tone(p, strength):
            reach = lerp(far, max((r(1) - hub).length for r in rays[k:k + 2]), 0.7)
            return hue(1.3 * (p - hub).length / reach - 0.06, k, strength)
        light = tuple(lerp(x, 1.0, 0.22) for x in tone(middle, 1.0))
        pane(w, "body", loop, skin, 0.14, 0.02, light, [tone(p, 0.88) for p in loop], (0.3 * w.rng.uniform(-1, 1), 0.3), low=0.76, jitter=0.12)
    for i, line in enumerate(long_lines):
        wire(w, "second", line, [0.18, 0.16, 0.14, 0.1, 0.02] if i == 0 else [0.085, 0.07, 0.055, 0.045, 0.02], skin, 0.9, shade=[0.32, 0.42])
    for line, c, one in cross:
        rim = one[0] >= 1 and one[1] >= 1
        wire(w, "light" if rim else "second", line, border if rim else lerp(0.06, 0.045, one[0]), skin, 0.9, shade=0.85 if rim else 0.42)


def build(w):
    install(w)
    # ---- fore wing
    hub = V((0.4, -0.42, 0.3))
    spokes = [(37, 9.5, 25), (33, 8.0, 19), (25, 7.3, 15), (16, 7.0, 11), (7, 6.75, 7), (-2, 6.6, 3)]
    fore = spread(hub, spokes, 10, 0.35)
    w.arm(hub, *[(fore[1](s) + fore[2](s)) / 2 for s in (0.3, 0.55, 0.78)])
    fans = []
    for i, (k, links) in enumerate(((0, 2), (1, 1), (2, 1), (4, 2))):
        a, b = fore[k], fore[k + 1]
        points = [(a(s) + b(s)) / 2 for s in ((0.6, 0.8, 1.0) if links == 2 else (0.62, 1.0))]
        w.chain(f"f{i + 1}", points, "hand" if k < 2 else "arm2", "plate", stiffness=(0.85, 0.65), delay=(0.15, 0.24))
        fans.append((k + 0.5, f"f{i + 1}"))

    def skin_of(centre, rays, arm, groups, start):
        def weights(p, _t=0):
            r = p - centre
            a = math.degrees(math.atan2(r.z, r.x))
            table = [(math.degrees(math.atan2((q(1) - centre).z, (q(1) - centre).x)), (q(1) - centre).length) for q in rays]
            u, far = 0.0, table[0][1]
            if a <= table[-1][0]:
                u, far = len(rays) - 1, table[-1][1]
            else:
                for i, ((a0, l0), (a1, l1)) in enumerate(zip(table, table[1:])):
                    if a1 <= a <= a0:
                        f = (a0 - a) / (a0 - a1)
                        u, far = i + f, lerp(l0, l1, f)
                        break
            s = r.length / far
            return w.mix(arm, w.between(groups, u), smooth((s - start) / 0.3))(p, s)
        return weights
    skin = skin_of(hub, fore, "arm", fans, 0.52)
    strips = [[(0.0, 0.0), (0.2, 0.17), (0.42, 0.38), (0.66, 0.62), (0.86, 0.85), (1, 1, -0.05)],
              [(0.0, 0.0), (0.24, 0.27), (0.5, 0.55), (0.85, 0.84), (1, 1, -0.05)],
              [(0.0, 0.0), (0.15, 0.13), (0.38, 0.33), (0.66, 0.6), (0.84, 0.83), (1, 1, -0.05)],
              [(0.0, 0.0), (0.22, 0.26), (0.5, 0.54), (0.83, 0.83), (1, 1, -0.05)],
              [(0.0, 0.0), (0.12, 0.14), (0.36, 0.34), (0.66, 0.6), (0.83, 0.82), (1, 1, -0.05)]]
    glass(w, fore, strips, hub, skin, 0.05)

    # ---- hind wing
    low = V((0.38, -0.3, -0.1))
    spokes = [(-3, 4.9, 10), (-14, 5.1, 6), (-25, 5.15, 2), (-36, 5.0, -2), (-50, 3.7, -5), (-68, 3.0, -8)]
    hind = spread(low, spokes, 18, 0.3)
    w.chain("low", [low, (hind[2](0.4) + hind[3](0.4)) / 2, (hind[2](0.7) + hind[3](0.7)) / 2], None, "arm", stiffness=(0.95, 0.85), delay=(0.02, 0.1))
    groups = []
    for i, (k, links) in enumerate(((0, 1), (1, 1), (4, 1))):
        a, b = hind[k], hind[k + 1]
        w.chain(f"g{i + 1}", [(a(0.6) + b(0.6)) / 2, (a(1) + b(1)) / 2], "low_2" if i < 2 else "low_1", "plate", stiffness=(0.8, 0.7), delay=(0.18, 0.24))
        groups.append((k + 0.5, f"g{i + 1}"))
    tail_points = [hind[3](0.62), hind[3](1.0), V((4.75, -3.3, -3.0)), V((5.7, -3.9, -2.95)), V((6.5, -4.2, -2.5))]
    w.chain("tail", tail_points, "low_2", "ribbon", stiffness=(0.7, 0.3), delay=(0.18, 0.42))
    groups.insert(2, (3.0, "tail"))
    skin2 = skin_of(low, hind, "low", groups, 0.55)
    strips = [[(0.0, 0.0), (0.3, 0.26), (0.62, 0.58), (0.84, 0.84), (1, 1, -0.05)],
              [(0.0, 0.0), (0.18, 0.2), (0.44, 0.48), (0.84, 0.84), (1, 1, -0.05)],
              [(0.0, 0.0), (0.28, 0.25), (0.58, 0.62), (0.84, 0.84), (1, 1, -0.05)],
              [(0.0, 0.0), (0.2, 0.24), (0.48, 0.5), (0.84, 0.82), (1, 1, -0.05)],
              [(0.0, 0.0), (0.34, 0.34), (0.82, 0.8), (1, 1, -0.05)]]
    glass(w, hind, strips, low, skin2, 0.045, hot=0.04)
    # the tail: a curved blade of three more panes
    path = [hind[3](0.98), *tail_points[2:]]
    path.append(path[-1] + V((0.75, -0.1, 0.75)))
    half = [0.16, 0.24, 0.24, 0.35, 0.31, 0.0]

    def side(sign):
        def at(s):
            d = key(path, min(1, s + 0.02)) - key(path, max(0, s - 0.02))
            return key(path, s) + square(d, V((0, -1, 0.35)))[0] * sign * max(0, key(half, s))
        return at
    cells, edges, cross = lattice([side(-1), side(1)], [[(0.0, 0.0), (0.3, 0.24), (0.56, 0.62), (1, 1)]], {0: [0.15, 0.43, 0.7, 0.85], 1: [0.12, 0.43, 0.75, 0.88]})
    for i, c in enumerate(cells):
        pane(w, "body", c["loop"], "tail", 0.09, 0.02, tuple(lerp(x, 1, 0.2) for x in HUES[4 + i]), HUES[4 + i], (0.2, 0.2), low=0.76, jitter=0.12)
    for line in edges:
        wire(w, "second", line, [0.06, 0.06, 0.05, 0.015], "tail", 0.9, shade=0.42)
    for line, _, one in cross[1:]:
        wire(w, "second", line, 0.05, "tail", 0.9, shade=0.42)

    # ---- body: a jewel that carries the four wings
    for x, z, a, b, long, wide in ((0.24, 0.34, 84, 20, 0.95, 0.4), (0.4, 0.2, 40, 44, 1.0, 0.44), (0.36, -0.08, -28, 40, 0.95, 0.42), (0.22, -0.2, -86, 22, 1.35, 0.42)):
        spike(w, "second", V((x, -0.16, z)), way(a, b), long, wide, "root", 5, shade=(0.45, 0.9), low=0.5)
    spike(w, "body", V((0.27, -0.3, -0.3)), way(90, 10), 1.0, 0.4, "root", 6, shade=(HUES[1], HUES[0]), low=0.6)
    w.point("Tip", fore[0](1))
    w.point("Aura", (0, -0.7, 0.4))
    w.point("Tail", path[-1])

    w.poses["up"] = {"arm1": (34, 0, 22), "arm2": (6, 0, 2), "hand": (6, 0, 2), "low_1": (26, 0, 12), "low_2": (5, 0, 2), "tail_1": (-6, 0, -8), "tail_2": (-6, 0, -8),
                     "tail_3": (-6, 0, -8), "tail_4": (-6, 0, -8), **{f"f{i}_1": (5, 0, 0) for i in range(1, 5)}, **{f"g{i}_1": (5, 0, 0) for i in range(1, 4)}}
    w.poses["down"] = {k: tuple(-0.7 * a for a in v) for k, v in w.poses["up"].items()}
    w.poses["down"]["arm1"], w.poses["down"]["low_1"] = (-10, 0, -22), (-8, 0, -10)
    def close(angle, back, roll):
        """Turned about the backbone like the cover of a book, and rolled about its own length."""
        d, b = way(angle, back), math.radians(back)
        return d, Matrix.Rotation(math.radians(roll), 3, d) @ V((-math.sin(b), -math.cos(b), 0))
    # the rolls keep the fore wing on top of the hind wing while motion.py closes both by up to 40 degrees more
    for pose, one, two in (("fold", (38, 76, 0), (-12, 76, 0)), ("settle", (27, 62, -11), (-14, 49, 15))):
        turned = w.poses[pose] = {}
        w.aim(turned, "arm1", *close(*one))
        w.aim(turned, "low_1", *close(*two))
