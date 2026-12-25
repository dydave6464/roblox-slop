"""Starlight (rare): a sign of the zodiac as a wing. Silver rods run in a zigzag from star to star, thinner lines close the figure below.
Feathers of light hang from every rising rod; the fields under the falling rods stay open. A ruler of degrees, cut out of a star chart, crosses it."""
from star_parts import *

NODES = {  # place, size of its star, bones
    "a": ((0.5, -0.3, 0.0), 0.34, "arm1"), "b": ((1.75, -0.8, 2.7), 0.72, "arm1"), "c": ((2.75, -1.05, 0.65), 0.46, "c"), "d": ((4.75, -1.4, 4.45), 0.95, "arm2"),
    "e": ((5.75, -1.5, 1.95), 0.55, "e"), "f": ((7.95, -1.7, 5.7), 1.15, "hand"),
    "g": ((2.0, -0.7, -1.35), 0.4, "arm1"), "h": ((4.75, -1.2, -0.45), 0.46, "arm2"), "i": ((6.62, -1.5, 0.7), 0.5, "hand")}
P = {k: V(n[0]) for k, n in NODES.items()}
AT = {"c": {"arm1": 0.5, "arm2": 0.5}, "e": {"arm2": 0.5, "hand": 0.5}}
BLUE = [(0.32, 0.38, 0.9), (0.62, 0.7, 1.0), (0.95, 0.97, 1.0), 1.0]  # the light grows from night blue to white


def build(w):
    start(w, "crystal")
    w.arm(P["a"], P["c"], P["e"], P["f"])
    at = {k: AT.get(k, {n[2]: 1.0}) for k, n in NODES.items()}

    def tie(a, b):
        def weights(p, t):
            r = {}
            for part, s in ((at[a], 1 - t), (at[b], t)):
                for n, v in part.items():
                    r[n] = r.get(n, 0) + v * s
            return r
        return weights
    # ---- feathers of light: they hang from the rising rods, the longest at the star
    n = 0
    for a, b, count, angles, longs, bone in (("a", "b", 5, (-64, -26), (1.7, 2.8), "arm1"), ("c", "d", 8, (-56, -14), (2.1, 3.9), "arm2"), ("e", "f", 8, (-44, 2), (1.6, 2.35), "hand")):
        for part, u in ((0, 0.25), (1, 0.8)):
            n += 1
            p, d, long = P[a].lerp(P[b], u), way(lerp(*angles, u), 10), lerp(*longs, u)
            w.chain(f"f{n}", [p, p + d * long * 0.5, p + d * long], bone, "feather", stiffness=(0.8, 0.5), delay=(0.04 + 0.04 * n, 0.1 + 0.05 * n))
        groups = [(0.25, f"f{n - 1}"), (0.8, f"f{n}")]
        for i in range(count):
            t = (i + 0.75) / (count + 0.1)
            long = lerp(*longs, t) * (1.0 if i % 2 else 0.8)
            d = way(lerp(*angles, t), 9)
            base = P[a].lerp(P[b], t)
            w.feather("light", base + d * 0.12, d, long, 0.42, bend=-14, weights=w.between(groups, t), steps=5, lead=0.42, sweep=0.1, thick=0.06, profile=[0.12, 0.5, 0.95, 1.0, 0.62, 0.0], shade=BLUE)
            if i % 2:  # a silver splint along the back of every second one
                w.feather("body", base, d, long * 0.62, 0.17, bend=-8, weights=w.between(groups, t), steps=3, lead=0.5, sweep=0, thick=0.16, profile=[0.8, 1.0, 0.7, 0.0], shade=[0.7, 1.0])
    # ---- the frame
    for line_, r in (("ab", 0.1), ("bc", 0.085), ("cd", 0.1), ("de", 0.085), ("ef", 0.095)):
        a, b = line_
        rod(w, "body", P[a], P[b], r, tie(a, b), gap=0.12)
    for a, b in ("ag", "gc", "gh", "ch", "he", "hi", "ei", "if"):
        rod(w, "body", P[a], P[b], 0.045, tie(a, b), 3, 0.85, gap=0.12)
    for k, (_, size, _) in NODES.items():
        s = size
        star(w, "body", P[k] + BACK * 0.04, BACK, (0, 0, 1), [s * 1.35, s * 0.6, s, s * 0.6] if k in "bdf" else [s, s * 0.7, s, s * 0.7], s * 0.17, 0.14, at[k])
        star(w, "second", P[k] - BACK * 0.04, BACK, (0.7, 0, 0.7), [s * 0.75] * 4, s * 0.2, 0.1, at[k])
        star(w, "light", P[k] + BACK * 0.1, BACK, (0.7, 0, 0.7), [s * 0.42] * 4, s * 0.13, 0.16, at[k])
    # ---- the ruler of degrees
    centre = V((0.5, -1.32, 0.0))  # the shoulder; the arc runs through two of the stars
    r = 6.15
    pts = [centre + V((math.cos(math.radians(q)) * r, -0.1, math.sin(math.radians(q)) * r)) for q in range(-14, 77, 9)]
    w.tube("body", pts, [0.0, 0.045, 0.05, 0.045, 0.0], 4, steps=11, shade=0.75, weights="arm2")
    for i, q in enumerate(range(-9, 75, 4)):
        d = V((math.cos(math.radians(q)), 0, math.sin(math.radians(q))))
        rod(w, "body", centre + d * r + BACK * 0.1, centre + d * (r + (0.55 if i % 6 == 3 else 0.36 if i % 3 == 0 else 0.18)) + BACK * 0.1, 0.022, "arm2", 3, 0.75)
    w.point("Tip", P["f"])
    w.point("Aura", (0, -0.6, 0.6))
    for i, k in enumerate("abcdef"):
        w.point(f"Star{i + 1}", P[k])
    w.notes["stars"] = "light Star1 .. Star6 one after the other: the sign is drawn from the shoulder to the tip"
    w.poses["up"], w.poses["down"] = w.flap(1, arm=(14, 7, 6), lag=6, bend=6), w.flap(-1, arm=(26, 10, 8), lag=6, bend=6)
    fold, settle = {}, {}
    w.poses["fold"], w.poses["settle"] = fold, settle
    for p, ways in ((settle, ((14, 44), (34, 52), (48, 50))), (fold, ((20, 60), (42, 64), (56, 58)))):
        for b, (a, back) in zip(("arm1", "arm2", "hand"), ways):
            c = math.radians(back)
            w.aim(p, b, way(a, back), V((-math.sin(c), -math.cos(c), 0)))
