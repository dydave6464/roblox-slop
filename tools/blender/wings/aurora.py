"""Aurora (mythical): northern light on a wing. A slim arm of ice reaches far out like a branch in the wind; from it hang curtains of
light in deep folds, green at the hem, then blue, then violet where they fade into the night, and rays shoot up out of them."""
import math

from mathutils import Vector

from crystal_parts import brilliant, gem, spike
from frost_parts import bough, start, swing
from kit import BACK, key, lerp, smooth, way

V = Vector
PAIR = 14000
# tints of the pale body colour, from the hem up
HEM, GREEN, TEAL, BLUE, VIOLET, NIGHT = (0.8, 1.0, 0.85), (0.16, 0.92, 0.52), (0.1, 0.72, 0.86), (0.2, 0.42, 1.0), (0.62, 0.26, 0.95), (0.34, 0.12, 0.55)


def hue(t):
    """t: 0 at the arm, 1 at the hem."""
    return tuple(max(0, min(1, c)) for c in key([NIGHT, VIOLET, (0.5, 0.36, 1.0), BLUE, TEAL, GREEN, GREEN], t))


def curtain(w, top, drop, folds, depth, weights, us, ts, phase=0.0, dim=1.0, hem=None, drift=0.0, thick=0.05, shift=0.0, lines=True):
    """A band of light that hangs from the curve `top`. drop: keys of its length; folds: how many waves over its width, depth: studs of
    each; the waves grow from the arm to the hem. Each fold is brighter on one side, as light is seen edge on. Closed and thin."""
    n, m = len(us), len(ts)

    def place(u, t):
        p = key(top, u)
        a = 2 * math.pi * (folds * u + phase) + 0.9 * t
        grow = 0.25 + 0.75 * smooth(t * 1.3)
        long = key(drop, u) * (1 + (hem(u) if hem else 0))
        side = (key(top, min(1, u + 0.02)) - key(top, max(0, u - 0.02))).normalized()
        return p + V((0, 0, -1)) * long * t + side * (math.cos(a) * depth * 0.42 * grow + drift * t * t) + BACK * (math.sin(a) * depth * grow)
    rows, tones, params, normals = [], [], [], []
    e = 0.004
    streak = [w.rng.uniform(0.8, 1.14) for _ in us]
    for t in ts:
        for u, own in zip(us, streak):
            p = place(u, t)
            q = (place(u + e, t) - place(u - e, t)).cross(place(u, t + e) - place(u, t - e))
            q = q.normalized() if q.length > 1e-9 else V(BACK)
            normals.append(q if q.dot(BACK) > 0 else -q)
            rows.append(p)
            a = 2 * math.pi * (folds * u + phase) + 0.9 * t
            ray = 0.74 + 0.26 * math.sin(a + 0.6)
            tones.append(tuple(min(1, c * dim * own * ray * lerp(0.75, 1.1, t)) for c in hue(min(1, max(0, t + shift)))))
            params.append((u, t))
    k = n * m
    verts = [p + q * thick / 2 for p, q in zip(rows, normals)] + [p - q * thick / 2 for p, q in zip(rows, normals)]
    faces = []
    for j in range(m - 1):
        for i in range(n - 1):
            q = (j * n + i, j * n + i + 1, (j + 1) * n + i + 1, (j + 1) * n + i)
            faces += [q, tuple(k + v for v in reversed(q))]
    rim = list(range(n)) + [j * n + n - 1 for j in range(1, m)] + [(m - 1) * n + i for i in range(n - 2, -1, -1)] + [j * n for j in range(m - 2, 0, -1)]
    for a, b in zip(rim, rim[1:] + rim[:1]):
        faces.append((b, a, k + a, k + b))
    w.add("body", verts, faces, tones + [tuple(0.96 * c for c in t) for t in tones], lambda p, q: weights(*q), 52, params + params)
    if lines:  # light: a line on the hem and one on every fold that stands towards the player
        w.tube("light", [place(u, 0.995) for u in us], [0.03, 0.05, 0.05, 0.03], 3, steps=len(us) - 1, weights=by_x(us, place, weights))
        for k in range(int(folds + phase) + 1):
            for off, first, wide in ((0.25, 0.3, 0.17), (0.12, 0.52, 0.1), (0.42, 0.6, 0.09)):
                u = (k + off - phase) / folds
                if 0.02 < u < 0.98:
                    at = [first, lerp(first, 1, 0.35), lerp(first, 1, 0.7), 1.03]
                    w.ribbon("light", [place(u, t) + BACK * 0.04 for t in at], [0.0, wide, wide * 0.8, 0.0], 5, thick=0.05, shade=[0.6, 1.0, 1.0],
                             weights=lambda p, t, u=u, first=first: weights(u, min(1, lerp(first, 1, t))))
    return place


def by_x(us, place, weights):
    """Weights for a point on the hem: those of the nearest place."""
    spots = [(place(u, 1.0), u) for u in us]
    return lambda p, t: weights(min(spots, key=lambda q: (q[0] - p).length_squared)[1], 1.0)


def build(w):
    start(w, "cloth")
    root, elbow, wrist, end = V((0.45, -0.3, 0.3)), V((2.0, -1.0, 2.2)), V((4.8, -1.6, 4.3)), V((8.0, -2.0, 4.6))
    w.arm(root, elbow, wrist, end)
    line = [root, V((1.1, -0.7, 1.25)), elbow, V((3.3, -1.35, 3.5)), wrist, V((6.4, -1.85, 4.65)), end, V((9.8, -2.2, 4.4)), V((11.6, -2.3, 4.7)), V((13.0, -2.3, 5.7)), V((13.6, -2.2, 7.2))]
    w.chain("reach", [end, V((9.8, -2.2, 4.4)), V((11.6, -2.3, 4.7)), V((13.6, -2.2, 7.2))], "hand", "plate", stiffness=(0.8, 0.5), delay=(0.12, 0.24))

    def carry(p):
        """What holds a point of the arm."""
        return w.follow("arm")(p) if p.x < end.x - 0.4 else w.follow("reach")(p)
    # ---- curtains: from u0 to u1 on the arm, each on two columns of bones that hang down
    curtains = [("a", 0.52, 0.99, [5.0, 5.0, 4.2, 2.7, 0.25], 3.1, 0.62, 0.0, 0.0, 1.0), ("b", 0.25, 0.7, [4.4, 5.3, 5.8, 5.3, 4.2], 3.0, 0.66, 0.35, 0.34, 0.92), ("c", 0.04, 0.42, [2.2, 3.5, 4.4, 4.7, 4.2], 2.6, 0.5, 0.1, 0.62, 0.86)]
    for name, u0, u1, drop, folds, depth, phase, lift, dim in curtains:
        top = [key(line, lerp(u0, u1, k / 8)) + BACK * (lift - 0.1) + V((0, 0, -0.08)) for k in range(9)]
        cols = []
        for c, u in enumerate((0.22, 0.78)):
            p, long = key(top, u), key(drop, u)
            hold = max(carry(p).items(), key=lambda q: q[1])[0]
            cols.append(w.chain(f"{name}{c + 1}", [p, p + V((0, -0.05, -0.34 * long)), p + V((0, -0.1, -0.67 * long)), p + V((0, -0.12, -long))], hold, "ribbon", stiffness=(0.8, 0.3), delay=(0.14 + 0.04 * c, 0.44 + 0.04 * c)))

        def hang(u, t, top=top, cols=cols):
            r = {}
            loose = smooth(t * 3.2)
            for b, v in carry(key(top, u)).items():
                r[b] = r.get(b, 0) + v * (1 - loose)
            side = smooth((u - 0.22) / 0.56)
            c = max(0.0, min(2.0, t * 3 - 0.5))
            i = min(1, int(c))
            f = smooth(c - i)
            for col, share in ((cols[0], 1 - side), (cols[1], side)):
                r[col[i]] = r.get(col[i], 0) + loose * share * (1 - f)
                r[col[i + 1]] = r.get(col[i + 1], 0) + loose * share * f
            return r
        steps = int(folds * 9)
        us = [k / steps for k in range(steps + 1)]
        jag = [w.rng.uniform(-0.03, 0.05) for _ in range(steps + 1)]

        def hem(u, folds=folds, phase=phase, jag=jag, steps=steps):  # every fold ends in a long tongue
            f = (folds * u + phase + 0.02) % 1
            tongue = max(0.0, 1 - abs(f - 0.3) / 0.36)
            return lerp(0.42, 0.75, u if folds > 3.05 else 0) * tongue ** 1.5 + jag[min(steps, max(0, round(u * steps)))] - 0.06
        curtain(w, top, drop, folds, depth, hang, us, [0, 0.16, 0.34, 0.52, 0.7, 0.86, 1.0], phase, dim, hem, 0.5)
        # a darker one close behind, out of step: it closes the gaps between the tongues
        few = [k / (steps // 2 + 4) for k in range(steps // 2 + 5)]
        curtain(w, [p - BACK * 0.55 * (1 - (k / 8) ** 4) for k, p in enumerate(top)], [d * 0.98 for d in drop], folds, depth * 0.8, hang, few, [0, 0.3, 0.6, 0.85, 1.0], phase + 0.5, 0.92,
                lambda u, folds=folds, phase=phase: 0.4 * max(0.0, 1 - abs((folds * u + phase + 0.52) % 1 - 0.3) / 0.36) ** 1.5 - 0.06, 0.5, shift=-0.16, lines=False)
    # ---- the arm of ice
    follow = lambda p, t=0: carry(p)  # noqa: E731
    w.tube("second", line, [0.18, 0.2, 0.19, 0.17, 0.15, 0.13, 0.12, 0.1, 0.08, 0.05, 0.02], 6, steps=20, shade=[0.6, 0.8, 1.0], weights=follow, crease=10)
    for i in range(26):
        u = 0.03 + 0.9 * i / 25
        p, d = bough(line, u)
        size = lerp(0.9, 0.5, u) * (1.5 if i % 4 == 1 else 0.8)
        spike(w, "second" if i % 3 else "body", p, (d * 0.9 + V((0, -0.35, 0.8 if i % 2 else 0.3))).normalized(), size, 0.2 * size + 0.05, follow, 4, 0.35, shade=((0.5, 0.6, 0.8), 1.0), low=0.5)
    # ---- rays: thin blades of light that stand on the arm, high over the wrist
    n = 24
    for i in range(n):
        u = lerp(0.22, 0.93, i / (n - 1))
        p, d = bough(line, u)
        high = (0.7 + 3.6 * math.sin(math.pi * min(1, u / 0.9)) ** 1.4) * (1.0, 0.4, 0.75, 0.5, 0.88, 0.35)[i % 6]
        out = way(lerp(96, 66, u) + 4 * w.rng.uniform(-1, 1), 10)
        gem(w, "body", p - out * 0.1 - BACK * 0.05 * (i % 3), out, high, 0.42 + 0.07 * high, follow, profile=(1.0, 0.8, 0.42, 0.0), at=(0.0, 0.25, 0.62, 1.0), thick=0.1, slant=0, bend=(4, 40),
            shade=[VIOLET, (0.5, 0.36, 1.0), BLUE, TEAL, HEM], low=0.72, jitter=0.08)
    w.point("Tip", line[-1])
    w.point("Curtain", key(line, 0.45) + V((0, -0.8, -3.0)))
    w.point("Aura", (0, -0.6, 1.0))
    w.poses["up"] = w.flap(1, arm=(18, 9, 6), lag=8, bend=10)
    w.poses["down"] = w.flap(-1, arm=(26, 10, 6), lag=8, bend=10)
    fold, settle = {}, {}
    w.poses["fold"], w.poses["settle"] = fold, settle
    # like a door, so that the curtains hang straight; the end of the arm trails back
    swing(w, fold, [("arm1", 52, 66), ("arm2", 38, 72), ("hand", 6, 78), ("reach_1", -6, 82), ("reach_2", 2, 84), ("reach_3", 24, 84)])
    swing(w, settle, [("arm1", 54, 40), ("arm2", 40, 48), ("hand", 4, 53), ("reach_1", -8, 57), ("reach_2", 0, 60), ("reach_3", 22, 62)])
