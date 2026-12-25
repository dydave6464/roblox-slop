"""Spore (common): shelves of a poisonous fungus. Three ragged half caps grow out of a rotten stalk, one over the other; the player sees their
undersides with the gills, the others see the warty caps. Thin sharp toadstools stand on the arm; spores come loose at the edges."""
from toxic_parts import BACK, Sheet, V, aim_all, arc, crumb, gill, key, lerp, math, smooth, square, start, way

# name, centre, first and last angle, radius keys, back, curl, parent, lobes, gills, bones
SHELVES = [("c", (2.35, -0.9, 2.45), 84, -30, [3.0, 4.6, 5.0, 3.9], 0, 50, "hand", 5, 23, (0.12, 0.5, 0.88)),
           ("d", (1.6, -1.12, 1.4), 8, -72, [3.3, 4.3, 4.0, 3.0], 10, 50, "arm2", 4, 17, (0.12, 0.5, 0.88)),
           ("e", (0.95, -1.0, 0.45), -42, -106, [2.7, 3.0, 2.7, 2.0], 18, 50, "arm1", 3, 13, (0.2, 0.8)),
           ("k", (2.2, -1.3, 2.3), 70, -64, [1.5, 1.9, 2.1, 1.6], 26, 60, "hand", 3, 11, (0.5,))]


def shelf(w, name, centre, first, last, radius, back, curl, parent, lobes, count, places):
    """Half a cap seen from below: a hollow fan with a margin that has split into rags, gills on it, light deep between them."""
    rng, centre, groups = w.rng, V(centre), []
    for k, u in enumerate(places):
        nodes = arc(centre, way(lerp(first, last, u), back), BACK, key(radius, u), curl=curl, ts=[0, 0.5, 1])
        w.chain(f"{name}{k + 1}", [n[1] for n in nodes], parent, "skin", stiffness=(0.85, 0.5), delay=(0.1 + 0.04 * k, 0.2 + 0.05 * k))
        groups.append((u, f"{name}{k + 1}"))
    # the margin: rags of different width, each with one long point, deep cracks between them
    cuts = [0.0]
    for _ in range(lobes):
        cuts.append(cuts[-1] + rng.uniform(0.7, 1.35))
    cuts = [c / cuts[-1] for c in cuts]
    rim = {0.0: 0.8, 1.0: 0.78}
    for n, (a, b) in enumerate(zip(cuts, cuts[1:])):
        g = b - a
        if a > 0:
            rim[a] = rng.uniform(0.5, 0.62) if n % 2 else rng.uniform(0.72, 0.8)
        rim[a + min(0.02, g * 0.2)] = rng.uniform(0.9, 0.97)
        rim[a + g * rng.uniform(0.4, 0.6)] = rng.uniform(0.98, 1.08)
        rim[b - min(0.015, g * 0.2)] = rng.uniform(0.88, 0.98)
    us = sorted(rim)

    def place(u, t):
        near = min(us, key=lambda x: abs(x - u))
        return arc(centre, way(lerp(first, last, u), back), BACK, key(radius, u) * t * lerp(1, rim[near], smooth(t * 2 - 0.9)), curl=(curl * 0.4, curl * 1.6), ts=[1.0])[0][1]
    ts = [0.05, 0.4, 0.75, 1.0]
    sheet = Sheet(w, (place, lambda u, t: w.between(groups, u)(place(u, t), t)), us, ts, thick=0.08)
    sheet.draw("second", lambda u, t: (lerp(0.35, 1.0, t), lerp(0.3, 0.95, t), lerp(0.35, 1.0, t)), under=0.85)
    sheet.hem("body", 0.1, over=0.05, inner=0.55)
    scale = max(radius) / 5
    for i in range(count):
        u = (i + 0.5) / count
        if min(abs(u - c) for c in cuts[1:-1]) < 0.006:
            continue
        long = i % 2 == 0  # every other gill hangs out over the margin like a tooth
        gill(w, sheet, "body", u, 0.05, rng.uniform(1.06, 1.17) if long else 0.86, [0.08, 0.42 * scale, 0.4 * scale, 0.0], [0.05, 0.13 * scale, 0.1 * scale, 0.01], ((0.26, 0.2, 0.16), 1.0), 3)
        if long and name in "cd" or i % 4 == 0 and name == "e":
            v = (i + 1.0) / count
            sheet.strip("light", [(v, 0.12), (v, 0.5), (v, 0.88)], [0.1, 0.24, 0.0], [0.6, 1.0, 0.5], rise=0.03)
    return sheet, groups


def toadstool(w, foot, tip, wide, bone):
    """Thin and sharp: a bent stalk and a tall ragged hood."""
    foot, tip = V(foot), V(tip)
    d = (tip - foot).normalized()
    mid = foot.lerp(tip, 0.55) + V((-0.12, 0, 0.0)) * (tip - foot).length
    w.tube("body", [foot, mid, tip - d * wide], [0.07, 0.05, 0.045], 5, steps=4, shade=[0.5, 0.9], weights=bone)
    high, x = wide * 3.0, square(d, BACK)[0]
    o = tip - d * wide * 1.2
    verts, faces, tones, sides = [], [], [], 8
    for h, r, t in ((-0.04, 0.4, 0.3), (-0.2, 1.0, 1.0), (0.12, 0.66, 0.8), (0.55, 0.27, 0.9)):
        for k in range(sides):
            a = 2 * math.pi * k / sides
            rag = (0.16 if k % 2 else -0.05) if r == 1.0 else 0
            verts.append(o + d * high * (h - rag) + (x * math.cos(a) - BACK * math.sin(a)) * wide * r - x * high * 0.3 * max(0, h) ** 1.6)
            tones.append(t)
    verts.append(o + d * high * 0.95 - x * high * 0.42)
    tones.append(1.0)
    for n in range(3):
        faces += [(n * sides + k, n * sides + (k + 1) % sides, (n + 1) * sides + (k + 1) % sides, (n + 1) * sides + k) for k in range(sides)]
    faces += [tuple(range(sides))[::-1]] + [(3 * sides + k, 3 * sides + (k + 1) % sides, 4 * sides) for k in range(sides)]
    w.add("second", verts, faces, tones, bone, 40)
    for k in range(3):
        a = 0.9 + 1.9 * k
        crumb(w, "body", o + d * high * 0.08 + (x * math.cos(a) - BACK * math.sin(a)) * wide * 0.72, wide * 0.16, bone)


def build(w):
    start(w, "cloth")
    rng = w.rng
    root, elbow, wrist, end = V((0.4, -0.15, 0.0)), V((1.3, -0.75, 0.75)), V((1.8, -0.95, 1.9)), V((2.4, -1.0, 2.5))
    w.arm(root, elbow, wrist, end)
    arm = w.follow("arm")
    made = {s[0]: shelf(w, *s) for s in SHELVES}
    # ---- warts on the outside of the caps
    for name, n in (("c", 8), ("d", 5)):
        sheet, _ = made[name]
        for i in range(n):
            u, t = (i + 0.5) / n + rng.uniform(-0.03, 0.03), (0.42, 0.72, 0.56)[i % 3]
            p, q, weight = sheet.at(u, t)
            r = rng.uniform(0.1, 0.2)
            w.lathe("body", [(-0.05, r), (r * 0.5, r * 0.7), (r * 0.8, 0.01)], p - q * 0.02, -q, 5, [0.6, 0.9, 1.0], (lambda p_, t_, weight=weight: weight), crease=30)
    # ---- the stalk, a torn ring round it, toadstools on top
    w.tube("body", [root, elbow, wrist, end], lambda t: key([0.22, 0.3, 0.26, 0.2], t) * (1 + 0.12 * math.sin(t * 40)), 7, steps=14, shade=[0.3, 0.5, 0.7], weights=arm, crease=30)
    for i, (foot, tip, wide, bone) in enumerate((((1.1, -0.8, 0.75), (0.75, -1.1, 2.0), 0.2, "arm1"), ((1.5, -0.9, 1.35), (0.95, -1.2, 3.7), 0.3, "arm2"), ((1.75, -0.95, 1.9), (1.75, -1.2, 4.9), 0.24, "arm2"))):
        foot, tip = V(foot), V(tip)
        toadstool(w, foot, tip, wide, w.bone(f"stool{i + 1}", foot, tip, bone, "plate", stiffness=0.6, delay=0.2 + 0.05 * i))
    # ---- spores that come loose
    for j, (name, us) in enumerate((("c", (0.2, 0.34, 0.45)), ("c", (0.55, 0.68, 0.86)), ("d", (0.3, 0.55, 0.8)))):
        sheet, groups = made[name]
        spots = [sheet.at(u, rng.uniform(1.08, 1.25))[0] for u in us]
        bone = w.bone(f"loose{j + 1}", spots[1], spots[1] + (spots[1] - V(SHELVES[0][1])).normalized() * 0.5, w.chains[f"{name}{min(3, j + 2)}"][1], "plate", stiffness=0.3, delay=0.35)
        for p in spots:
            crumb(w, "light", p, rng.uniform(0.06, 0.11), bone)
            crumb(w, "light", p + V((rng.uniform(-0.3, 0.4), 0, rng.uniform(-0.3, 0.3))), 0.05, bone, 0.8)
    w.point("Tip", made["c"][0].at(0.5, 1.0)[0])
    w.point("Edge", made["d"][0].at(0.5, 1.0)[0])
    w.point("Aura", (0, -0.6, 0.6))
    poses(w)


def poses(w):
    w.poses["up"] = w.flap(1, arm=(13, 6, 4), lag=6, bend=7)
    w.poses["down"] = w.flap(-1, arm=(30, 12, 8), lag=8, bend=7)

    def laid(arm, fans, back):
        table = list(arm)
        for name, angles in fans.items():
            table += [(f"{name}{k + 1}_1", a, back) for k, a in enumerate(angles)]
        return aim_all(w, {}, table)
    w.poses["settle"] = laid([("arm1", 22, 40), ("arm2", 76, 20), ("hand", 40, 20)], {"c": (-36, -58, -78), "d": (-60, -76, -92), "e": (-76, -94), "k": (-56,)}, 34)
    w.poses["fold"] = laid([("arm1", 30, 50), ("arm2", 82, 20), ("hand", 10, 30)], {"c": (-56, -70, -84), "d": (-70, -82, -94), "e": (-80, -96), "k": (-70,)}, 34)
    for pose in w.poses.values():  # the toadstools stay upright
        for k in range(3):
            b = w.bones[f"stool{k + 1}"]
            w.aim(pose, f"stool{k + 1}", b["tail"] - b["head"], b["rest"].col[2])
    for name in ("settle", "fold"):  # the spores come nearer
        for j, near in enumerate((-1.7, -1.7, -0.9)):
            w.poses[name][f"loose{j + 1}"] = (0, 0, 0, 0, near, 0)
