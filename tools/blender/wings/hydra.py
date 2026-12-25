"""Hydra (mythical): every wing is six serpents. Long scaly necks rise from one trunk, wind past each other and end in horned heads with open
jaws and burning eyes; each neck has its own delay, so that they move one after the other."""
from toxic_parts import BACK, V, door, horn, key, lerp, line, math, slime, smooth, square, start, swing, times

PAIR = 14000
ARM = [(0.5, -0.28, 0.1), (1.45, -1.05, 0.75), (2.15, -1.4, 2.1), (2.6, -1.55, 3.2)]
# place on the arm, first and last angle, length, waves (degrees, turns, phase), depth, thickness, size of the head, jaws, parent
NECKS = [(1.0, 88, 26, 8.6, (44, 1.0, 0.2), 4, 0.53, 1.3, 34, "hand"),
         (0.86, 58, 12, 10.6, (40, 1.15, 3.2), 13, 0.56, 1.42, 22, "hand"),
         (0.7, 26, 0, 10.7, (38, 1.2, 0.3), 4, 0.56, 1.36, 40, "arm2"),
         (0.52, 0, -16, 9.4, (42, 1.15, 3.3), 13, 0.51, 1.22, 24, "arm2"),
         (0.34, -28, -24, 7.4, (42, 1.05, 0.2), 4, 0.46, 1.1, 36, "arm1"),
         (0.16, -60, -26, 5.2, (44, 0.95, 3.2), 13, 0.41, 0.98, 26, "arm1")]
BACKS = (0.33, 0.58, 0.5)  # the green of the back: the slot itself is the pale belly


def snake(base, first, last, long, wave, back, n=40):
    amp, turns, phase = wave
    pts, p = [V(base)], V(base)
    for i in range(n):
        t = (i + 0.5) / n
        a = math.radians(lerp(first, last, smooth(t)) + amp * math.sin(2 * math.pi * turns * t + phase) * smooth(3 * (1 - t) + 0.1))
        b = math.radians(back * math.cos(2.5 * t))
        p = p + V((math.cos(a) * math.cos(b), -math.sin(b), math.sin(a) * math.cos(b))) * long / n
        pts.append(p.copy())
    return pts


def body(w, pts, radius, weights, steps, spines, rng):
    """A neck: round with a flat belly, raised scales on both flanks, a crest."""
    sides = 8
    stations = line(pts, [i / steps for i in range(steps + 1)])
    verts, tones, faces, tt = [], [], [], []
    for t, p, x, y, z in stations:
        r = radius(t)
        for k in range(sides):
            a = 2 * math.pi * k / sides  # 0 = belly (trailing side), pi = crest
            up = -math.cos(a)
            verts.append(p + x * math.cos(a) * r * (0.9 if up < 0 else 1.05) + z * math.sin(a) * r * 0.86)
            tones.append(times(lerp(1.0, BACKS, smooth(up * 1.4 + 0.75)), lerp(0.55, 1.0, smooth(t * 3)) * (0.86 if k % 2 else 1.0)))
            tt.append(t)
    for i in range(steps):
        faces += [(i * sides + k, i * sides + (k + 1) % sides, (i + 1) * sides + (k + 1) % sides, (i + 1) * sides + k) for k in range(sides)]
    faces += [tuple(range(sides))[::-1], tuple(steps * sides + k for k in range(sides))]
    w.add("body", verts, faces, tones, weights, 50, tt)
    rows = int(steps * 1.25)
    for i in range(rows):  # scales: flat wedges that stand off at their ends
        t = lerp(0.04, 0.97, (i + 0.5) / rows)
        _, p, x, y, z = line(pts, [t])[0]
        r = radius(t)
        for side in (1, -1):
            for a in ((95, 150) if i % 2 else (68, 122)):
                a = math.radians(a) * side
                out = (x * math.cos(a) + z * math.sin(a) * 0.86)
                across = y.cross(out).normalized()
                c = p + out * r * 1.0
                s = r * 0.5
                tone = times(lerp(0.95, BACKS, smooth(0.8 - math.cos(a))), rng.uniform(0.85, 1.15) * lerp(0.6, 1.0, smooth(t * 3)))
                w.add("body", [c - y * s * 0.8 - out * 0.02, c + across * s - out * 0.05, c - across * s - out * 0.05, c + y * s * 1.35 + out * r * 0.24],
                      [(0, 1, 2), (0, 1, 3), (1, 2, 3), (2, 0, 3)], [times(tone, 0.55), times(tone, 0.8), times(tone, 0.8), tone], weights, 5, [t] * 4)
    for i in range(spines):  # the crest
        t = lerp(0.05, 0.98, i / (spines - 1))
        _, p, x, y, z = line(pts, [t])[0]
        r = radius(t)
        size = r * (1.5 if i % 2 else 1.0)
        b = p - x * r * 0.9
        w.add("second", [b - y * size * 0.55, b + y * size * 0.5 + z * size * 0.28, b + y * size * 0.5 - z * size * 0.28, b - x * size * 1.05 - y * size * 0.75],
              [(0, 1, 2), (0, 1, 3), (1, 2, 3), (2, 0, 3)], [0.7, 0.7, 0.7, 1.0], weights, 5, [t] * 4)


def loft(w, slot, at, sections, tone, weights, crease=32):
    """sections: (y, half width, top, bottom); 8 corners each."""
    verts, tones, faces, n = [], [], [], len(sections)
    for y, wide, top, low in sections:
        mid = (top + low) / 2
        for u, c in ((0.0, 1), (0.62, 0.82), (1.0, 0.1), (0.7, -0.8), (0.0, -1), (-0.7, -0.8), (-1.0, 0.1), (-0.62, 0.82)):
            verts.append(at(y, mid + c * (top - low) / 2, u * wide))
            tones.append(times(tone, lerp(1.0, 0.72, abs(u)) if c > 0 else 0.62))
    for i in range(n - 1):
        faces += [(i * 8 + k, i * 8 + (k + 1) % 8, i * 8 + 8 + (k + 1) % 8, i * 8 + 8 + k) for k in range(8)]
    faces += [tuple(range(8))[::-1], tuple((n - 1) * 8 + k for k in range(8))]
    w.add(slot, verts, faces, tones, weights, crease)


def head(w, place, forward, normal, size, open_, bone):
    x, y, z = square(forward, normal)
    place = V(place)

    def at(a, up, side):
        return place + (y * a - x * up + z * side) * size
    jaw = math.radians(open_)

    def low(a, up, side):  # the lower jaw turns about its hinge
        a0, u0 = 0.18, -0.12
        a, up = a - a0, up - u0
        return at(a0 + a * math.cos(jaw) + up * math.sin(jaw), u0 + up * math.cos(jaw) - a * math.sin(jaw), side)
    loft(w, "body", at, [(-0.28, 0.32, 0.36, -0.36), (0.12, 0.5, 0.44, -0.24), (0.48, 0.47, 0.5, -0.1), (0.78, 0.31, 0.3, -0.04), (1.25, 0.25, 0.23, -0.03), (1.6, 0.2, 0.27, -0.06),
                              (1.85, 0.08, 0.08, -0.2)], BACKS, bone)
    loft(w, "body", low, [(-0.1, 0.4, -0.08, -0.34), (0.45, 0.33, -0.12, -0.34), (1.1, 0.2, -0.12, -0.28), (1.55, 0.09, -0.06, -0.24)], (0.8, 0.9, 0.75), bone)
    # throat: the poison glows in it
    verts = [at(0.1, -0.14, 0.24), at(0.1, -0.14, -0.24), at(1.0, -0.07, 0.0), low(0.95, -0.1, 0.0)]
    w.add("light", verts, [(0, 1, 2), (1, 0, 3), (0, 2, 3), (2, 1, 3)], [0.8, 0.8, 0.4, 0.4], bone, 5)
    # teeth: two long fangs, small ones behind them
    for side in (1, -1):
        for a, long, f in ((1.6, 0.52, at), (1.3, 0.2, at), (1.05, 0.26, at), (0.8, 0.18, at), (1.4, -0.36, low), (1.12, -0.18, low), (0.85, -0.22, low)):
            wide = 0.19 - 0.06 * (a - 0.8) if a < 1.5 else 0.15
            up = -0.02 if f is at else -0.13
            s = 0.055 + 0.05 * abs(long)
            tip = f(a - 0.12, up - long, side * wide * 0.95)
            w.add("body", [f(a + s, up, side * wide), f(a - s, up, side * (wide + s)), f(a - s, up, side * (wide - s)), tip], [(0, 1, 2), (0, 1, 3), (1, 2, 3), (2, 0, 3)],
                  [0.75, 0.75, 0.75, 1.0], bone, 5)
        # eye under a heavy brow
        e = [at(0.86, 0.13, side * 0.3), at(0.52, 0.3, side * 0.44), at(0.56, 0.12, side * 0.49), at(0.66, 0.2, side * 0.3)]
        w.add("light", e, [(0, 1, 2), (0, 1, 3), (1, 2, 3), (2, 0, 3)], [1.0] * 4, bone, 5)
        base = at(0.42, 0.42, side * 0.33)
        horn(w, "second", at(0.95, 0.24, side * 0.24), [(at(0.6, 0.42, side * 0.45) - at(0.95, 0.24, side * 0.24)), (at(0.1, 0.62, side * 0.6) - at(0.95, 0.24, side * 0.24))], 0.1 * size, bone, 4, 3, (0.7, 1.0))
        horn(w, "second", base, [at(0.0, 0.8, side * 0.5) - base, at(-0.6, 0.98, side * 0.55) - base, at(-1.15, 0.8, side * 0.5) - base], 0.17 * size, bone, 5, 4, (0.5, 1.0))
        base = at(0.0, -0.1, side * 0.42)
        horn(w, "second", base, [at(-0.45, -0.2, side * 0.72) - base, at(-0.85, -0.1, side * 0.8) - base], 0.12 * size, bone, 4, 3, (0.5, 1.0))
    return at


def build(w):
    start(w, "cloth")
    rng = w.rng
    w.arm(*ARM)
    arm = [V(p) for p in ARM]
    body(w, [key(arm, i / 12) for i in range(13)], lambda t: lerp(0.57, 0.65, math.sin(math.pi * t)), w.follow("arm"), 9, 7, rng)
    tips = []
    for i, (u, first, last, long, wave, back, thick, size, open_, parent) in enumerate(NECKS):
        pts = snake(key(arm, u) + BACK * (0.1 if i % 2 else -0.15), first, last, long, wave, back)
        name = f"n{i + 1}"
        forward = (pts[-1] - pts[-4]).normalized()
        nodes = [key(pts, k / 4) for k in range(5)] + [pts[-1] + forward * 1.8 * size]
        w.chain(name, nodes, parent, "skin", stiffness=(0.75, 0.35), delay=(0.06 + 0.1 * i, 0.26 + 0.1 * i))
        body(w, pts, lambda t, thick=thick: thick * lerp(1.0, 0.62, smooth(t * 1.1)), name, 16 if i < 4 else 12, 11 if i < 4 else 8, rng)
        for k in range(5):  # glands behind the jaws: the poison shines through slits between the scales
            t = 0.97 - 0.055 * k
            _, p, x, y, z = line(pts, [t])[0]
            r = thick * lerp(1.0, 0.62, smooth(t * 1.1))
            for side in (1, -1):
                o, long = p + z * side * r * 0.84 + x * r * 0.1, r * (1.25 - 0.14 * k)
                w.add("light", [o - x * long * 0.62 - y * long * 0.25 - z * side * r * 0.3, o + x * long * 0.62 + y * long * 0.1 - z * side * r * 0.3, o + y * r * 0.2 + z * side * 0.02, o - y * r * 0.1 + z * side * r * 0.16],
                      [(0, 1, 2), (0, 1, 3), (1, 2, 3), (2, 0, 3)], [0.7, 0.7, 0.9, 1.0 - 0.12 * k], name, 5, [t] * 4)
        at = head(w, pts[-1] + forward * 0.15, forward, BACK, size, open_, w.chains[name][-1])
        if i in (0, 2, 4):
            slime(w, at(1.5, -0.45, 0.14), 0.75 * size, 0.09 * size, w.chains[name][-1])
        tips.append(at(1.8, 0, 0))
    w.point("Tip", tips[1])
    w.point("Edge", tips[4])
    w.point("Jaw", tips[2])
    w.point("Aura", (0, -0.6, 0.6))
    poses(w)


def poses(w):
    def laid(arm, turn, back):
        return door(w, swing(w, {}, arm), [(f"n{i + 1}_1", a, back) for i, a in enumerate(turn)])
    w.poses["up"] = laid([("arm1", 46, 26), ("arm2", 74, 14), ("hand", 68, 10)], (-8, 10, 22, 26, 24, 18), 10)
    w.poses["down"] = laid([("arm1", 10, 26), ("arm2", 44, 12), ("hand", 52, 10)], (-46, -34, -26, -16, -8, 0), 6)
    w.poses["settle"] = laid([("arm1", 28, 50), ("arm2", 62, 40), ("hand", 66, 46)], (-6, -12, -6, 6, 14, 18), 64)
    w.poses["fold"] = laid([("arm1", 34, 60), ("arm2", 66, 56), ("hand", 72, 60)], (-4, -8, -6, 0, 6, 12), 74)
