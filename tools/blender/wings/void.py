"""Void (legendary): two torn cloaks of shadow. Black rags hang from a hooked arm, each with a violet light on one side only and tears that
show the light behind; the hem breaks into long teeth, smoke and loose shreds."""
import math

from mathutils import Vector

from cloth_parts import along, bow, by, even, rag, sheet, silk_place, slit
from kit import BACK, key, lerp, smooth, way

V = Vector

# parent, path, width, twist, length of every column of the hem (notch, tip, notch ...)
RAGS = {
    "a": ("hand", [(5.0, -1.55, 4.3), (7.0, -1.9, 5.5), (8.9, -2.2, 5.4), (10.0, -2.4, 3.9), (10.3, -2.3, 1.7)], [1.0, 1.8, 1.9, 1.6, 1.0], [0, -8, 6, 14, 24],
          [0.86, 1.0, 0.62, 0.8, 0.5, 0.66, 0.4, 0.5, 0.3]),
    "b": ("hand", [(4.3, -1.42, 4.0), (6.0, -1.75, 3.5), (7.5, -2.0, 2.1), (8.5, -2.2, 0.0), (8.9, -2.1, -2.5)], [1.3, 2.2, 2.5, 2.2, 1.6], [0, 8, -8, 6, 16],
          [0.8, 1.0, 0.56, 0.74, 0.5, 0.84, 0.46, 0.6, 0.36]),
    "c": ("arm2", [(3.4, -1.25, 3.2), (4.7, -1.5, 1.9), (5.6, -1.75, 0.0), (6.1, -1.95, -2.3), (6.3, -2.0, -4.9)], [1.5, 2.2, 2.5, 2.3, 1.7], [0, -8, 8, -6, 10],
          [0.6, 0.78, 0.5, 1.0, 0.54, 0.7, 0.42, 0.82, 0.4]),
    "d": ("arm2", [(2.4, -1.0, 2.0), (3.2, -1.3, 0.7), (3.7, -1.55, -1.0), (3.9, -1.75, -2.9), (3.7, -1.8, -4.8)], [1.5, 2.0, 2.2, 2.0, 1.5], [0, 8, -6, 8, -8],
          [0.7, 1.0, 0.52, 0.72, 0.46, 0.88, 0.5, 0.62, 0.38]),
    "e": ("arm1", [(1.15, -0.55, 0.85), (1.6, -0.95, -0.5), (1.85, -1.2, -2.0), (1.9, -1.4, -3.6), (1.6, -1.45, -5.2)], [1.2, 1.6, 1.7, 1.5, 1.1], [0, -6, 8, -6, 10],
          [0.6, 0.84, 0.5, 1.0, 0.52, 0.7, 0.4]),
}


def glow(t):
    return key([(0.2, 0.14, 0.24), (0.5, 0.42, 0.56), (0.95, 0.9, 1.0), 1.0], t)


def build(w):
    root, elbow, wrist, end = V((0.4, -0.2, 0.2)), V((1.9, -0.9, 1.5)), V((3.7, -1.4, 4.0)), V((5.6, -1.65, 4.8))
    w.arm(root, elbow, wrist, end)
    arm = w.follow("arm")
    for i, (name, (parent, points, width, twist, reach)) in enumerate(RAGS.items()):
        points = [V(p) for p in points]
        names = w.chain(name, points, parent, "skin", stiffness=(0.6, 0.1), delay=(0.14 + 0.03 * i, 0.5 + 0.03 * i))
        place = silk_place(points, width, twist=twist, cup=[0.12, 0.1, 0.08, 0.05], folds=[0.05, 0.12, 0.2, 0.22, 0.18], waves=1.6, phase=0.21 * i)
        rag(w, "body", place, names, reach, shade=lambda u, t: lerp(0.5, 1.0, 0.5 + 0.5 * math.sin(9 * u + 3 * t)), glow=glow, steps=9 if name in 'ab' else 7)
        for u, a, b, size in ((0.3, 0.22, 0.52, 0.06), (0.68, 0.12, 0.4, 0.04)):
            slit(w, place, names, u, a, b, size, shade=lambda v, t: lerp((0.3, 0.22, 0.36), (0.9, 0.85, 0.95), math.sin(math.pi * t)), lean=0.06)

        # the lining on the side away from the player: light that sinks into the cloth
        def lining(u, t, place=place):
            return place(0.03 + u * 1.0, t) + V((0, 0.16, 0))
        rag(w, "light", lining, names, [0.62, 0.54, 0.7, 0.5, 0.64, 0.46, 0.56], shade=lambda u, t: lerp((0.42, 0.34, 0.46), (0.05, 0.05, 0.08), smooth(t * 1.1)), steps=4, thick=0.03)

        # smoke: a thin veil that reaches farther than the cloth
        def far(u, t, place=place):
            return place(u * 1.1 - 0.05, min(1.0, t)) + V((0.06, 0.07, -0.05)) + V((0, 0, -0.5)) * max(0, t - 0.75) * 4
        rag(w, "glass", far, names, [min(1.0, r + 0.14) for r in reach[1:-1]],
            shade=lambda u, t: lerp((0.1, 0.08, 0.12), (0.55, 0.45, 0.6), smooth((t - 0.4) / 0.6)), steps=4, start=0.42, thick=0.02)

        # shreds that have come loose
        for k in range(3):
            col = (1, 3, 5)[k]
            at = place(col / (len(reach) - 1), reach[col]) + (points[-1] - points[-2]).normalized() * (0.35 + 0.25 * k) + V((0.1 * k, 0, 0))
            size = 0.34 - 0.07 * k
            d = (points[-1] - points[-2]).normalized()
            x = d.cross(BACK).normalized()
            tip, side, off = at + d * size, at - x * size * 0.45, at + x * size * 0.35
            top, z = at - d * size * 0.9, BACK * 0.05
            for slot, s, tone in (("body", V((0, 0, 0)), 1.0), ("light", -x * 0.05 - BACK * 0.02, 1.0)):
                w.add(slot, [p + s for p in (top, side, tip, off, at + z, at - z)], [(0, 1, 4), (1, 2, 4), (2, 3, 4), (3, 0, 4), (1, 0, 5), (2, 1, 5), (3, 2, 5), (0, 3, 5)],
                      [0.6 * tone, tone, tone, 0.8 * tone, tone, tone], names[-1])

    # ---- arm: black bone that shows through, with hooks
    bones = [root, root.lerp(elbow, 0.5) + V((0.05, 0, -0.12)), elbow, elbow.lerp(wrist, 0.5) + V((0.12, 0, -0.1)), wrist, wrist.lerp(end, 0.6) + V((0, 0, 0.15)), end + V((0.4, 0, 0.1))]
    w.tube("second", bones, [0.2, 0.22, 0.24, 0.22, 0.28, 0.18, 0.05], 7, steps=10, shade=1.0, weights=arm)
    for base, pts, r in ((wrist, ((-0.05, 0, -0.5), (-0.1, -0.05, 0.4), (0.15, -0.1, 1.5), (0.9, -0.15, 2.5), (2.1, -0.15, 2.9)), 0.3), (elbow, ((0.0, 0, -0.4), (-0.12, -0.05, 0.3), (-0.05, -0.1, 0.9), (0.35, -0.1, 1.5)), 0.22)):
        hook = [base + V(p) for p in pts]
        w.tube("second", hook, [r * 0.25, r, r * 0.62, r * 0.34, 0.012], 6, steps=8, weights="hand" if base is wrist else "arm2")
        w.ribbon("light", [p + V((-r * k, 0, r * 0.4 * k)) for p, k in zip(hook[1:], (0.88, 0.58, 0.2, 0.0))], [0.03, 0.07, 0.06, 0.0], steps=5, thick=0.12, shade=[(0.4, 0.3, 0.5), 1.0, 1.0], weights="hand" if base is wrist else "arm2")

    # ---- mantle: short rags over the arm, nearer to the player
    drape = [root + V((-0.02, 0, 0.1)), elbow + V((0, 0, 0.12)), wrist + V((0, 0, 0.1)), end + V((0.3, 0, 0.1))]

    def mantle(u, t):
        s = lerp(0.04, 0.97, u)
        out = way(key([-70, -48, -30, -8], s), 14)
        return key(drape, s) + BACK * (0.26 + 0.05 * math.sin(22 * u)) + out * t * key([1.3, 1.9, 1.9, 1.6], s)
    hem = [0.5, 0.9, 0.42, 0.7, 0.5, 1.0, 0.45, 0.8, 0.4, 0.95, 0.5, 0.74, 0.36, 1.0, 0.44, 0.8, 0.5]

    def hold(u, t):
        return arm(key(drape, lerp(0.04, 0.97, u)), 0)

    def reach(u):
        x = u * (len(hem) - 1)
        i = min(int(x), len(hem) - 2)
        return lerp(hem[i], hem[i + 1], x - i)
    sheet(w, "second", lambda u, t: mantle(u, t * reach(u)), even(len(hem) - 1), even(3), lambda u, t: 0.7 + 0.3 * math.sin(22 * u), by(hold), 0.05)
    for i in range(1, len(hem) - 1, 2):
        def edge(u, t, i=i):
            k = lerp(hem[i + 1], hem[i], t)
            return mantle((lerp(i + 1, i, t) - 0.28 * (1 - u) * (1.1 - t)) / (len(hem) - 1), k - 0.03 * (1 - u) * (1 - t))
        sheet(w, "light", edge, even(2), even(2), lambda u, t: lerp((0.35, 0.28, 0.4), (0.9, 0.9, 1.0), t), by(lambda u, t, i=i: hold(i / (len(hem) - 1), 0)), 0.09)
    w.point("Tip", V(RAGS["a"][1][-1]))
    w.point("Aura", (0, -0.6, 0.6))
    for name in RAGS:
        w.point("Hem_" + name, V(RAGS[name][1][-1]))
    w.poses["up"], w.poses["down"] = up, down = w.flap(1, (26, 8, 6), lag=8, bend=8), w.flap(-1, (36, 14, 10), lag=8, bend=8)
    for name, a, b in (("c", 6, 10), ("d", 12, 22), ("e", 18, 36)):  # the inner rags stay out of the legs
        for pose, more in ((up, a), (down, b)):
            x, y, z = pose[name + "_1"]
            pose[name + "_1"] = (x, y, z + more)
    settle, fold = w.poses["settle"], w.poses["fold"] = {}, {}
    for b, a, k in (("arm1", 0, 42), ("arm2", 62, 20), ("hand", -38, 40)):
        w.aim(settle, b, way(a, k), V((0.2, -1, 0)))
    for b, a, k in (("arm1", 20, 34), ("arm2", 80, 18), ("hand", -62, 30)):
        w.aim(fold, b, way(a, k), V((0.4, -1, 0)))
    for name, ways in (("a", [(-109, 23), (-79, 34), (-38, 42), (-8, 43)]),
                       ("b", [(-73, 4), (-65, 25), (-53, 57), (-44, 68)]),
                       ("c", [(-68, 14), (-60, 32), (-48, 59), (-38, 68)]),
                       ("d", [(-63, 52), (-60, 54), (-55, 57), (-49, 60)]),
                       ("e", [(-63, 53), (-60, 56), (-53, 59), (-48, 61)])):
        bow(w, settle, name, ways, V((0.3, -1, 0.2)))
    for name, ways in (("a", [(-78, -2), (-73, 24), (-59, 53), (-42, 68)]),
                       ("b", [(-89, 12), (-81, 22), (-59, 40), (-34, 53)]),
                       ("c", [(-87, 13), (-77, 26), (-57, 48), (-36, 61)]),
                       ("d", [(-78, 42), (-74, 46), (-64, 52), (-47, 56)]),
                       ("e", [(-75, 46), (-71, 50), (-60, 57), (-42, 60)])):
        bow(w, fold, name, ways, V((0.5, -1, 0.1)))
