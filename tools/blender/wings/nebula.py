"""Nebula (exclusive): no arm and no feathers, only silk made of northern lights. Six ribbons run from cyan through violet into magenta,
with one edge of light, and end like scythes; thin streamers weave through them, veils of light hang between the big ones
and all of it is born from a star behind the shoulder."""
import math

from mathutils import Vector

from cloth_parts import along, bow, by, even, sheet, silk, silk_place, star
from kit import key, lerp, smooth, way

V = Vector

# path, width, twist, where cyan turns into magenta, steps
RIBBONS = {
    "a": ([(0.4, -0.35, 0.25), (1.6, -0.95, 1.6), (3.2, -1.5, 3.7), (5.3, -1.95, 5.0), (7.5, -2.3, 5.5), (9.2, -2.4, 6.9), (9.3, -2.2, 9.3)],
          [0.25, 0.8, 1.25, 1.35, 1.05, 0.68, 0.03], [0, -15, 10, 25, -5, -35, -60], 0.6, 23),
    "b": ([(0.42, -0.4, 0.15), (2.0, -1.15, 0.85), (4.2, -1.75, 2.15), (6.7, -2.15, 2.55), (9.1, -2.4, 2.75), (10.8, -2.35, 3.8), (11.0, -2.1, 5.7)],
          [0.25, 0.95, 1.6, 1.75, 1.35, 0.75, 0.03], [0, 10, -20, 5, 25, -20, -60], 0.53, 23),
    "c": ([(0.42, -0.35, 0.05), (2.0, -0.95, 0.2), (4.1, -1.35, 0.7), (6.2, -1.6, 0.4), (8.0, -1.8, 0.0), (9.8, -1.9, 0.5), (10.9, -1.8, 1.9)],
          [0.2, 0.5, 0.65, 0.7, 0.62, 0.42, 0.03], [0, -10, 25, -30, 10, 40, 60], 0.5, 19),
    "d": ([(0.4, -0.38, -0.05), (1.8, -1.05, -0.5), (3.7, -1.6, -0.85), (5.8, -1.95, -1.55), (7.6, -2.1, -1.95), (9.2, -2.1, -1.3), (9.6, -1.9, 0.1)],
          [0.22, 0.8, 1.3, 1.4, 1.1, 0.62, 0.03], [0, 10, -15, 20, -5, -35, -60], 0.42, 21),
    "e": ([(0.36, -0.35, -0.15), (1.2, -0.9, -1.0), (2.6, -1.35, -2.0), (4.2, -1.65, -3.0), (5.8, -1.8, -3.5), (7.2, -1.9, -3.1), (7.8, -1.8, -2.0)],
          [0.18, 0.4, 0.55, 0.6, 0.5, 0.34, 0.03], [0, -10, 25, -25, 20, 40, 60], 0.36, 16),
    "f": ([(0.3, -0.35, -0.25), (0.6, -0.95, -1.4), (1.1, -1.6, -2.7), (2.0, -2.1, -4.0), (3.4, -2.4, -5.0), (5.0, -2.4, -5.2), (5.9, -2.2, -4.4)],
          [0.18, 0.6, 0.9, 0.98, 0.78, 0.44, 0.03], [0, 10, -20, 10, 30, 10, -30], 0.3, 18),
}
# thin streamers: from ribbon, to ribbon (share there at the end), where it leaves
STREAMERS = (("a", "b", 0.1, 0.8, 0.42, "second"), ("b", "a", 0.2, 0.86, 0.36, "body"), ("c", "d", 0.15, 0.86, 0.4, "body"), ("d", "c", 0.25, 0.92, 0.32, "second"), ("e", "f", 0.2, 0.85, 0.34, "second"))


def build(w):
    w.arm(V((0.0, -0.2, 0.1)), V((0.5, -0.4, 0.15)))
    paths, places = {}, {}
    for i, (name, (points, width, twist, middle, steps)) in enumerate(RIBBONS.items()):
        points = paths[name] = [V(p) for p in points]
        names = w.chain(name, [key(points, k / 5) for k in range(6)], "arm1", "skin", stiffness=(0.6, 0.1), delay=(0.12 + 0.02 * i, 0.5 + 0.03 * i))
        place = places[name] = silk_place(points, width, twist=twist, cup=[0.05, 0.16, 0.2, 0.2, 0.15, 0.1, 0.0], folds=[0, 0.05, 0.12, 0.16, 0.12, 0.05, 0],
                                          waves=2.5, phase=0.17 * i)

        def split(t, m=middle):
            return 1 - smooth((t - m + 0.24) / 0.48)

        def cyan(u, t, s=split):
            near = max(0.0, 1 - (max(s(t), 0.02) - u) / 0.45) * smooth(t / 0.3) if s(t) < 0.98 else 0
            base = lerp((0.36, 0.3, 0.55), (1.0, 1.0, 1.0), smooth(t / 0.4))
            deep = lerp(1.0, 0.6, u)
            return tuple(deep * c * lerp(1, k, near) for c, k in zip(base, (1.0, 0.5, 0.95)))

        def pink(u, t, s=split):
            near = max(0.0, 1 - (u - s(t)) / 0.55) * (1 - smooth((t - 0.55) / 0.35))
            deep = lerp(1.0, 0.66, u)
            return tuple(deep * lerp(1, k, near) for k in (0.5, 0.85, 1.0))
        silk(w, place, names, steps, split, tone_one=cyan, tone_two=pink, rim=lambda t: 0.06 + 0.03 * t,
             rim_tone=lambda u, t: key([(0.4, 0.4, 0.7), (0.8, 0.8, 1.0), 1.0, 1.0], t))
        # the end parts: a narrow strand leaves the trailing side and curls less
        first = 0.5 + 0.03 * (i % 3)

        def leave(q, place=place, first=first, i=i):
            return place(0.84, lerp(first, 0.94, q)) + V((0.25, -0.1, -1.0)) * (1.25 + 0.15 * (i % 3)) * smooth(q * 0.9) - V((0.5, 0, 0)) * q * q
        loose = silk_place([leave(k / 8) for k in range(9)], [0.05, 0.3, 0.38, 0.34, 0.2, 0.02], twist=[0, 15, -10, 20, 60], cup=0.12)
        sheet(w, "second", loose, even(2), even(12), lambda u, t: lerp((0.5, 0.7, 1.0), (1.0, 1.0, 1.0), smooth(t * 1.4)),
              by(lambda u, t, n=names, first=first: along(n, lerp(first, 0.97, t))))

    # ---- veils between the big ribbons, on the side away from the player
    for one, two, a, b, sag in (("a", "b", 0.12, 0.66, 0.3), ("b", "d", 0.12, 0.56, 0.45), ("d", "f", 0.16, 0.54, 0.35)):
        pa, pb = places[one], places[two]

        def veil(u, t, pa=pa, pb=pb, sag=sag):
            return pa(0.5, t).lerp(pb(0.5, t), u) + V((0, 1, 0)) * (0.12 + sag * math.sin(math.pi * u) * t)

        def hang(u, t, one=one, two=two):
            r = {}
            for n, k in ((one, 1 - u), (two, u)):
                for bone, v in along(w.chains[n], t).items():
                    r[bone] = r.get(bone, 0) + v * k
            return r
        us = even(8)
        reach = [1.0, 0.8, 0.96, 0.74, 0.9, 0.72, 0.94, 0.8, 1.0]

        def place(u, t, veil=veil, a=a, b=b):
            return veil(u, lerp(a, lerp(a, b, key(reach, u)), t))
        sheet(w, "glass", place, us, even(5), lambda u, t: tuple(c * (0.95 if round(u * 8) % 2 else 0.6) for c in lerp((0.35, 0.6, 1.0), (0.95, 0.8, 1.0), t)),
              by(lambda u, t, hang=hang, a=a, b=b: hang(u, lerp(a, lerp(a, b, key(reach, u)), t))), thick=0.02)

    # ---- streamers that weave from one ribbon to the next
    for i, (one, two, a, b, wide, slot) in enumerate(STREAMERS):
        def share(t):
            return 0.5 - 0.5 * math.cos(math.pi * (2 * t + 0.15)) if i % 2 else smooth(t * 1.3)

        def middle(t, one=one, two=two, a=a, b=b, share=share):
            s = lerp(a, b, t)
            return places[one](0.5, s).lerp(places[two](0.5, s), share(t)) + V((0, -1, 0)) * (0.42 + 0.2 * math.sin(7 * t + i))
        points = [middle(k / 9) for k in range(10)]
        place = silk_place(points, [0.04, wide * 0.7, wide, wide * 0.8, 0.03], twist=[0, 60, 150, 200, 260], cup=0.1)
        sheet(w, slot, place, even(2), even(15), lambda u, t: lerp((0.55, 0.6, 0.85), (1.0, 1.0, 1.0), smooth(t * 2)),
              by(lambda u, t, one=one, two=two, a=a, b=b, share=share: {n: v for c, k in ((one, 1 - share(t)), (two, share(t))) for n, v in ((x, y * k) for x, y in along(w.chains[c], lerp(a, b, t)).items())}))

    # ---- the star the ribbons are born from
    core = V((0.5, -0.62, 0.12))
    star(w, "body", core + V((0, 0.06, 0)), 0.62, points=8, inner=0.55, thick=0.12, turn=22, shade=(0.6, 0.6, 0.9), weights="arm1")
    star(w, "light", core, 0.56, points=4, inner=0.26, thick=0.24, weights="arm1", long=1.6)
    # drops of light that have left the ribbons
    for name, t, off, size in (("a", 1.0, (0.35, 0, 0.55), 0.2), ("a", 0.86, (-0.3, 0, 1.15), 0.13), ("b", 1.0, (0.3, 0, 0.65), 0.22), ("b", 0.62, (0.6, 0, -1.6), 0.15), ("c", 1.0, (0.4, 0, 0.5), 0.15),
                               ("d", 1.0, (0.35, 0, 0.5), 0.18), ("d", 0.62, (0.6, 0, -1.2), 0.12), ("e", 1.0, (0.3, 0, 0.45), 0.14), ("f", 1.0, (0.35, 0, 0.5), 0.16)):
        star(w, "light", places[name](0.5, t) + V(off), size, points=4, inner=0.32, thick=0.08, long=1.7, weights=w.chains[name][-1])

    w.point("Tip", paths["b"][-1])
    w.point("Aura", (0, -0.6, 0.6))
    w.point("Star", core)
    for name, points in paths.items():
        w.point("End_" + name, points[-1])

    up, down = w.poses["up"], w.poses["down"] = w.flap(1, (34, 0, 0), lag=8, bend=8), w.flap(-1, (40, 0, 0), lag=8, bend=8)
    for name, a, b in (("a", 4, -6), ("b", 2, -2), ("c", -4, 6), ("d", -10, 14), ("e", -16, 24), ("f", -20, 32)):  # the fan opens on the way up, closes below
        for pose, more in ((up, a), (down, b)):
            x, y, z = pose[name + "_1"]
            pose[name + "_1"] = (x, y, z + more)
    # standing: a cape that falls from the shoulders and curls up before the floor
    settle, fold = w.poses["settle"], w.poses["fold"] = {}, {}
    for name, ways in (("a", [(47, 10), (12, 23), (-42, 40), (-76, 49), (-88, 53)]),
                       ("b", [(25, -8), (-12, 17), (-51, 61), (-65, 68), (-69, 68)]),
                       ("c", [(-18, 8), (-22, 31), (-22, 62), (-18, 68), (-12, 68)]),
                       ("d", [(-24, 27), (-23, 34), (-17, 51), (-9, 64), (-4, 68)]),
                       ("e", [(-31, 53), (-29, 54), (-23, 55), (-15, 57), (-10, 57)]),
                       ("f", [(-37, 56), (-32, 57), (-24, 58), (-14, 59), (-7, 59)])):
        bow(w, settle, name, ways)
    for name, ways in (("a", [(68, -8), (11, 24), (-46, 60), (-90, 42), (-93, 34)]),
                       ("b", [(47, -8), (-15, 2), (-76, 59), (-102, 66), (-102, 68)]),
                       ("c", [(36, -4), (-13, 22), (-66, 54), (-87, 65), (-90, 68)]),
                       ("d", [(19, -8), (-18, 28), (-57, 68), (-77, 68), (-80, 68)]),
                       ("e", [(-21, 13), (-26, 40), (-28, 68), (-24, 68), (-20, 68)]),
                       ("f", [(-48, 60), (-43, 64), (-29, 58), (-10, 40), (-1, 29)])):
        bow(w, fold, name, ways)
