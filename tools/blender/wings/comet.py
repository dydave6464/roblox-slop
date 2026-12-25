"""Comet (common): a burst rock at each shoulder and two smaller ones that broke off it. Everything streams outward: dust that is torn
to strips round a core of light. The tails start in front of the rocks, wrap round them and run to one long point."""
from star_parts import *

HEAD, HIGH, LOW = V((1.85, -1.05, 0.95)), V((3.75, -1.45, 3.15)), V((3.2, -1.3, -0.95))
DUST = [(0.62, 0.58, 0.72), (0.9, 0.88, 0.92), 1.0, (0.72, 0.62, 0.78), (0.42, 0.34, 0.66)]
TORN = [0.0, 0.55, 1.0, 0.9, 0.95, 0.7, 0.5, 0.26, 0.0]


def path(head, r, a, end, wave):
    """From the front of a rock, over its rim at angle a, to the end of the tail."""
    s = 1 if a > 0 else -1
    d = (end - head).normalized()
    side = way(math.degrees(math.atan2(d.z, d.x)) + 90, 0)
    off = math.sin(math.radians(a)) * r
    far = (end - head).length
    pts = [head + way(a + s * 62, -20) * r * 0.98, head + way(a + s * 25, 8) * r * 1.1, head + way(a - s * 8, 14) * r * 1.25]
    for t in (0.34, 0.5, 0.67, 0.84, 1.0):
        pts.append(head.lerp(end, t) + side * (off * (1 - smooth(t)) + wave * math.sin(t * 6.3 + a) * far * 0.03) + BACK * 0.35 * math.sin(math.pi * t))
    return pts


def comet(w, name, head, r, parent, strands, links, delay):
    """strands: slot, angle on the rim, end, width, wave, notches, bone chain (a new one when the name is new)."""
    for i, (slot, a, end, wide, wave, cuts, chain, back) in enumerate(strands):
        pts = path(head, r, a, V(end), wave)
        if chain not in w.chains:
            nodes = [head] + [key(pts, lerp(0.3, 1.0, k / links)) for k in range(1, links + 1)]
            w.chain(chain, nodes, parent, "skin", stiffness=(0.85, 0.3), delay=(delay + 0.03 * i, delay + 0.24 + 0.03 * i))
        light = slot[:5] == "light"
        thin = slot.endswith("-")  # a wisp: long, narrow, never torn
        slot = slot.rstrip("-")
        w.feather(slot, None, None, None, wide, path=[p + BACK * back for p in pts], steps=10 if thin else 13 if r > 0.6 else 9, notches=cuts, weights=chain, sweep=0.0, lead=0.5, droop=0.22,
                  profile=[0.0, 0.7, 1.0, 0.8, 0.62, 0.5, 0.36, 0.2, 0.0] if light or thin else TORN,
                  shade=[1.0, 1.0, (0.8, 0.9, 1.0), (0.45, 0.6, 1.0)] if light else DUST)


def build(w):
    start(w, "cloth")
    w.arm(V((0.45, -0.3, 0.2)), HEAD, V((3.4, -1.35, 1.6)), V((4.6, -1.5, 2.1)))
    comet(w, "a", HEAD, 1.0, "arm1", [
        ("second", 78, (8.4, -1.7, 3.3), 0.85, 1.2, [(0.46, "lead", 0.55), (0.62, "trail", 0.5), (0.8, "lead", 0.6)], "t1", 0.0),
        ("light", 42, (8.0, -1.9, 2.75), 0.44, -1, [(0.55, "trail", 0.5), (0.76, "lead", 0.5)], "t1", 0.16),
        ("second", 12, (7.6, -1.6, 2.1), 1.05, 1, [(0.4, "trail", 0.5), (0.58, "lead", 0.6), (0.77, "trail", 0.6)], "t2", 0.0),
        ("light", -28, (7.0, -1.9, 1.35), 0.46, 1.3, [(0.5, "lead", 0.5), (0.7, "trail", 0.6)], "t2", 0.16),
        ("second", -52, (6.7, -1.6, 0.75), 0.95, -1, [(0.42, "lead", 0.5), (0.6, "trail", 0.6), (0.78, "lead", 0.6)], "t3", 0.0),
        ("light", -84, (5.4, -1.7, -0.05), 0.34, 1, [(0.6, "trail", 0.5)], "t3", 0.1),
        ("light-", 62, (8.5, -1.9, 3.7), 0.2, -2.2, [], "t1", 0.2), ("second-", 100, (6.2, -1.6, 3.0), 0.3, 1.6, [], "t1", 0.05), ("light-", 20, (8.3, -2.0, 1.75), 0.18, 2.4, [], "t2", 0.24),
        ("second-", -5, (8.0, -1.7, 2.6), 0.26, 2.2, [], "t2", 0.1), ("light-", -62, (7.3, -1.9, 0.35), 0.18, 2.2, [], "t3", 0.2), ("second-", -108, (4.7, -1.6, -0.75), 0.3, -1.4, [], "t3", 0.03)], 4, 0.06)
    w.bone("high", HIGH, HIGH + V((0.6, 0, 0.25)), "arm1", "plate", stiffness=0.7, delay=0.12)
    w.bone("low", LOW, LOW + V((0.6, 0, -0.1)), "arm1", "plate", stiffness=0.7, delay=0.16)
    comet(w, "b", HIGH, 0.46, "high", [("second", 60, (8.2, -1.7, 4.95), 0.42, 1, [(0.5, "lead", 0.5), (0.72, "trail", 0.5)], "t4", 0.0), ("light", -20, (7.6, -1.8, 4.5), 0.36, -1, [(0.6, "lead", 0.5)], "t4", 0.08),
                                       ("second", -75, (6.6, -1.7, 3.9), 0.36, 1, [(0.55, "trail", 0.5)], "t4", 0.0)], 3, 0.16)
    comet(w, "c", LOW, 0.4, "low", [("second", 70, (6.6, -1.6, -1.0), 0.36, 1, [(0.5, "lead", 0.5)], "t5", 0.0), ("light", 10, (6.9, -1.7, -1.35), 0.32, -1, [(0.6, "trail", 0.5)], "t5", 0.08),
                                    ("second", -65, (6.0, -1.6, -1.75), 0.36, 1, [(0.55, "trail", 0.5)], "t5", 0.0)], 3, 0.2)
    # ---- the rocks
    for head, r, bone, n in ((HEAD, 1.02, "arm1", 12), (HIGH, 0.5, "high", 6), (LOW, 0.44, "low", 6)):
        rock(w, "light", head, r * 0.7, bone, 0.1, 2 if r > 0.6 else 1, shade=(0.85, 1.0))
        crust(w, "body", head, r, n, bone, 0.13, 0.6, 0.42, 2, (1.12, 1, 0.95), shade=(0.4, 1.0))
    # ---- stones on their way out
    for x, z, size, bone in ((3.5, 1.95, 0.24, "t1_1"), (4.6, 1.2, 0.27, "t2_1"), (5.7, 2.5, 0.17, "t1_2"), (3.7, 0.25, 0.22, "t3_1"), (5.4, 0.75, 0.15, "t3_2"), (6.5, 1.85, 0.13, "t2_3"), (5.2, 3.45, 0.14, "t4_1"), (4.5, -1.05, 0.13, "t5_1")):
        rock(w, "body", (x, -1.95, z), size, bone, 0.4, 1, (1.6, 1, 0.9))
    w.tube("body", [V((0.4, -0.25, 0.15)), V((0.95, -0.6, 0.45)), HEAD], [0.16, 0.2, 0.3], 5, steps=3, shade=0.6, weights="arm1")
    w.point("Tip", (8.4, -1.7, 3.3))
    w.point("Aura", (0, -0.6, 0.6))
    w.point("Head", HEAD)
    w.poses["up"], w.poses["down"] = w.flap(1, arm=(16, 6, 4), lag=10, bend=8), w.flap(-1, arm=(22, 6, 4), lag=10, bend=8)
    w.poses["fold"], w.poses["settle"] = {}, {}
    for pose, arm, tails, drop in (("settle", 26, 44, 4), ("fold", 26, 66, 9)):  # the tails hang back and sink a little
        p = swing(w, w.poses[pose], {"arm1": arm, **{f"t{i}_1": tails + 2 * i for i in (1, 2, 3)}, "high": tails, "low": tails})
        for i in range(1, 6):
            p[f"t{i}_2"], p[f"t{i}_3"] = (0, 0, -drop), (0, 0, -1.5 * drop)
        p["high"], p["low"] = (*p["high"], 0.7, -0.9, 0.2), (*p["low"], -0.4, -0.6, 0.1)
