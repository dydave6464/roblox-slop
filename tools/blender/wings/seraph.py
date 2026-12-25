"""Seraph (mythical): the burning one. Three pairs of wings: two stand up behind the head, two spread to fly, two hang down like a robe.
White blades over gold ones, a line of embers in each; between them eyes stand open that never close."""
from star_parts import *

PAIR = 14000
WHITE = [(0.52, 0.42, 0.36), (0.86, 0.8, 0.72), 1.0, 1.0]
GOLD = [(0.6, 0.5, 0.42), 0.9, 1.0]
EMBER = [0.5, 0.8, 1.0]


def wing(w, name, joints, bones, curve, row, wide, count, places, coverts, burn=2):
    """One of the six. joints: points of the arm; row: base, angle, length, back, bend, curl; places: feather chains."""
    arm = w.follow(name)
    groups = w.row_bones(places, **row)
    blade = dict(steps=6, tip=0.42, point=1.25, lead=0.36, sweep=0.25)
    longer = dict(row, length=[x * 1.03 for x in row["length"]])

    def notch(i, u, v):
        if i % 3 == 1:
            v["notches"] = [(0.62, "trail", 0.45)]
        if i % 3:
            v["inlays"] = ()
        return v
    w.row(count - 1, "second", width=[x * 0.8 for x in wide], groups=groups, first=0.5 / count, last=1 - 0.5 / count, stack=0.012, lift=-0.1, shade=GOLD, **dict(blade, steps=4), **longer)
    made = w.row(count, "body", width=wide, groups=groups, stack=0.012, shade=WHITE, each=notch, inlays=[dict(start=0.42, end=1.0, width=0.13, steps=3, shade=EMBER, rise=0.02)], **blade, **row)

    def cover(share):
        return lambda u: w.mix(arm, w.between(groups, u), share)
    for n, k, lift, slot, width in coverts:
        w.row(n, slot, base=row["base"], angle=row["angle"], back=row["back"], bend=[b * k for b in row["bend"]], curl=row["curl"], length=[x * k for x in row["length"]], width=[x * width for x in wide],
              weights_at=cover(0.35), lift=lift, steps=3, tip=0.42, point=1.35, lead=0.4, shade=WHITE if slot == "body" else GOLD)
    w.tube("body", curve, [0.13, 0.2, 0.2, 0.16, 0.05], 6, steps=8, flat=0.8, shade=[0.8, 1.0], weights=arm)
    return made


def build(w):
    start(w, "bird")
    # ---- the wings one flies with
    mid = [V((0.45, -0.3, 0.1)), V((2.9, -1.0, 1.15)), V((6.2, -1.5, 1.0)), V((9.2, -1.75, 2.0))]
    w.arm(*mid)
    row = dict(base=[mid[3], V((8.0, -1.65, 1.5)), mid[2], V((4.6, -1.3, 1.1)), mid[1], V((1.3, -0.6, 0.5))], angle=[13, -4, -22, -40, -56, -70], length=[5.9, 5.7, 4.9, 3.9, 3.0, 2.0],
               back=[8, 10, 12, 13, 13, 12], bend=[-10, -14, -16, -14, -10, -6], curl=[8, 10, 10, 10, 10, 10])
    made = wing(w, "arm", mid, None, mid, row, [0.95, 1.05, 1.0, 0.86, 0.72, 0.56], 15,
                [(0.0, "f1", 3, "hand"), (0.25, "f2", 3, "hand"), (0.5, "f3", 2, "arm2"), (0.75, "f4", 2, "arm2"), (1.0, "f5", 2, "arm1")],
                [(14, 0.48, 0.13, "body", 0.8), (13, 0.31, 0.24, "second", 0.62), (14, 0.2, 0.33, "body", 0.55)])
    # ---- the wings that stand behind the head
    high = [V((0.45, -0.35, 0.45)), V((1.75, -0.95, 2.9)), V((2.9, -1.25, 5.3))]
    w.chain("high", high, None, "arm", stiffness=(0.95, 0.85), delay=(0.03, 0.09))
    rowh = dict(base=[high[2], V((2.4, -1.15, 4.3)), high[1], V((0.85, -0.6, 1.25))], angle=[88, 62, 36, 8], length=[6.0, 5.6, 4.2, 2.2], back=[4, 9, 12, 12], bend=[24, 14, 6, 0], curl=[6, 8, 10, 10])
    wing(w, "high", high, None, high, rowh, [1.0, 1.1, 0.9, 0.62], 11, [(0.0, "g1", 3, "high_2"), (0.45, "g2", 2, "high_2"), (1.0, "g3", 2, "high_1")],
         [(9, 0.46, 0.13, "body", 0.8), (9, 0.27, 0.24, "second", 0.62)])
    # ---- the wings that hang
    low = [V((0.45, -0.35, -0.2)), V((1.9, -0.9, -1.35)), V((3.4, -1.2, -2.1))]
    w.chain("low", low, None, "arm", stiffness=(0.95, 0.85), delay=(0.05, 0.12))
    rowl = dict(base=[low[2], V((2.7, -1.1, -1.75)), low[1], V((1.0, -0.6, -0.7))], angle=[-24, -42, -58, -74], length=[5.2, 4.7, 3.7, 2.4], back=[8, 10, 12, 10], bend=[-20, -16, -12, -6], curl=[8, 10, 10, 10])
    wing(w, "low", low, None, low, rowl, [0.86, 0.95, 0.82, 0.62], 10, [(0.0, "h1", 3, "low_2"), (0.45, "h2", 2, "low_2"), (1.0, "h3", 2, "low_1")],
         [(9, 0.46, 0.13, "body", 0.8), (9, 0.27, 0.24, "second", 0.62)])
    # ---- the eyes
    for k, (p, along, long, high_, bone) in enumerate((((6.1, -2.03, 0.72), way(-14), 1.7, 0.8, "arm2"), ((2.6, -1.78, 4.15), way(62), 1.45, 0.66, "high_2"), ((2.75, -1.74, -1.75), way(-32), 1.3, 0.6, "low_2"),
                                                       ((8.5, -2.2, 1.2), way(8), 1.05, 0.46, "hand"), ((3.6, -1.82, 0.72), way(-8), 1.05, 0.48, "arm2"))):
        eye(w, p, along, BACK, long, high_, bone)
    eye(w, (1.0, -1.08, 0.55), way(35), BACK, 0.9, 0.42, "arm1")
    centre = V((0, -0.62, 0.3))  # the great eye in the middle of the back; both halves carry it, so that no seam shows
    eye(w, centre, (0, 0, 1), BACK, 2.1, 0.46, "root")
    for a, long in ((62, 1.5), (28, 0.95), (-28, 0.95), (-62, 1.5)):  # golden thorns round it
        shard(w, "second", centre + way(a) * 0.42 - BACK * 0.05, way(a, 12), long, 0.22, "root", thick=0.5, shade=(0.6, 1.0))
    w.point("Tip", made[0][-1][1])
    w.point("Aura", (0, -0.6, 0.6))
    w.point("Eye", (6.1, -2.2, 0.75))
    # ---- poses
    up = w.poses["up"] = w.flap(1, arm=(17, 8, 6), lag=8)
    down = w.poses["down"] = w.flap(-1, arm=(30, 12, 8), lag=9)
    for pose, s in ((up, 1), (down, -1)):
        pose.update({"high_1": (0, 0, 2 * s), "high_2": (0, 0, 3 * s), "low_1": (0, 0, 9 * s), "low_2": (0, 0, 6 * s)})
    for name, table in (("settle", (("arm1", 24, 40), ("arm2", 14, 52), ("hand", -8, 58), ("high_1", 66, 36), ("high_2", 74, 40), ("low_1", -10, 30), ("low_2", -16, 48))),
                        ("fold", (("arm1", 34, 56), ("arm2", 6, 66), ("hand", -26, 66), ("high_1", 68, 48), ("high_2", 76, 56), ("low_1", -10, 44), ("low_2", -30, 60)))):
        p = w.poses[name] = {}
        for b, a, back in table:
            c = math.radians(back)
            w.aim(p, b, way(a, back), V((-math.sin(c), -math.cos(c), 0)))
