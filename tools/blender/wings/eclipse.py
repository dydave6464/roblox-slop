"""Eclipse (legendary): a black sun behind the back and a crescent round it. The wings run out low and curve up again until their points
lean back over the disc; every black feather hides a burning one, so that only its rim is seen."""
from star_parts import *

SUN = V((0, -1.05, -0.15))  # low and small enough that the upper half of the head shows from behind
SIZE = 0.75


def build(w):
    start(w, "bird")
    bones = [V((0.4, -0.3, -0.1)), V((3.6, -0.95, -0.6)), V((7.4, -1.45, 1.1)), V((9.0, -1.5, 4.7))]
    w.arm(*bones)
    arm = w.follow("arm")
    curve = [bones[0], V((2.0, -0.7, -0.6)), bones[1], V((5.7, -1.25, 0.0)), bones[2], V((8.65, -1.5, 2.8)), bones[3]]
    # ---- feathers: u = 0 the point of the crescent
    base = [bones[3], V((8.7, -1.5, 2.9)), V((7.6, -1.45, 1.3)), V((5.7, -1.25, 0.0)), V((3.5, -0.95, -0.6)), V((1.2, -0.55, -0.4))]
    row = dict(base=base, angle=[104, 58, 14, -22, -50, -76], length=[5.0, 4.4, 4.1, 3.8, 3.1, 1.9], back=[4, 10, 13, 13, 12, 10], bend=[-46, -40, -34, -28, -20, -10], curl=[-4, 6, 10, 10, 10, 10])
    groups = w.row_bones([(0.0, "f1", 3, "hand"), (0.2, "f2", 3, "hand"), (0.4, "f3", 3, "hand"), (0.6, "f4", 2, "arm2"), (0.8, "f5", 2, "arm2"), (1.0, "f6", 2, "arm1")], **row)
    wide = [0.86, 1.14, 1.2, 1.08, 0.9, 0.6]
    blade = dict(steps=6, tip=0.35, point=1.35, lead=0.4, sweep=0.2)
    burning = dict(row, length=[x * 1.055 + 0.05 for x in row["length"]])
    w.row(17, "light", width=[x * 1.17 for x in wide], groups=groups, stack=0.012, thick=0.012, shade=[(0.6, 0.3, 0.3), (0.9, 0.6, 0.45), (1.0, 0.85, 0.7), 1.0], under=1.0, **blade, **burning)
    made = w.row(17, "body", width=wide, groups=groups, stack=0.012, thick=0.12, shade=[0.6, 0.8, 1.0, (1.0, 0.7, 0.6)], **blade, **row)

    def cover(share):
        return lambda u: w.mix(arm, w.between(groups, u), share)
    for n, k, lift, slot in ((15, 0.5, 0.15, "second"), (17, 0.3, 0.27, "body")):
        short = dict(base=base, angle=row["angle"], back=row["back"], bend=[b * k for b in row["bend"]], curl=8, weights_at=cover(0.35))
        w.row(n, "light", length=[x * k * 1.07 + 0.04 for x in row["length"]], width=[x * 0.8 for x in wide], lift=lift, thick=0.012, steps=3, tip=0.35, point=1.5, lead=0.42, shade=[(0.6, 0.3, 0.3), (0.9, 0.6, 0.45), (1.0, 0.85, 0.7)], **short)
        w.row(n, slot, length=[x * k for x in row["length"]], width=[x * 0.72 for x in wide], lift=lift, thick=0.1, steps=3, tip=0.35, point=1.5, lead=0.42, shade=(0.5, 1.0), **short)
    # ---- the bow: a black sickle with a burning inner edge
    w.tube("body", curve, [0.12, 0.26, 0.3, 0.3, 0.26, 0.2, 0.05], 6, steps=11, flat=0.8, shade=[0.7, 1.0], weights=arm)
    inner = [p + V((0, -0.16, 0)) + way(a) * 0.24 for p, a in zip(curve, (90, 90, 95, 110, 130, 155, 170))]
    w.tube("light", inner, [0.02, 0.06, 0.08, 0.09, 0.08, 0.06, 0.01], 4, steps=11, shade=1.0, weights=arm)
    # ---- the black sun
    disc(w, "body", SUN, BACK, 1.5 * SIZE, 0.34 * SIZE, "root", 12, True, 0.36 * SIZE, (0.55, 0.8))
    disc(w, "light", SUN - BACK * 0.02, BACK, 1.64 * SIZE, 0.02, "root", 14, True, 0.04 * SIZE, (0.8, 1.0))
    for k in range(21):  # the corona: long streamers at the poles, short flames between
        a = 90 - 9 * k
        long = SIZE * (2.5 if k == 0 else 1.5 if k == 20 else (0.5, 0.95, 0.45, 1.5)[k % 4] * (1.15 - 0.02 * k))
        p = SUN - BACK * (0.03 + 0.02 * (k % 2)) + way(a) * 1.45 * SIZE
        lean = 0 if k in (0, 20) else 0.22 * long
        pts = [p + way(a) * long * t + way(a + 90) * lean * t * t for t in (0, 0.25, 0.5, 0.75, 1.0)]
        w.feather("light", None, None, None, SIZE * (0.36 if long > 0.9 * SIZE else 0.3), path=pts, profile=[1.0, 0.8, 0.45, 0.22, 0.0], steps=4, lead=0.5, sweep=0, shade=[1.0, (1.0, 0.8, 0.65), (0.8, 0.4, 0.35)], weights="root")
    w.point("Tip", made[0][-1][1])
    w.point("Aura", SUN + V((0, -0.5, 0)))
    w.point("Sun", SUN)
    w.poses["up"], w.poses["down"] = w.flap(1, arm=(14, 6, 6), lag=6), w.flap(-1, arm=(22, 10, 8), lag=7)
    for name, ways in (("settle", ((0, 48), (36, 54), (76, 44))), ("fold", ((6, 64), (50, 68), (84, 46)))):  # the crescent stays a crescent, both halves swing back like doors
        for b, (a, back) in zip(("arm1", "arm2", "hand"), ways):
            c = math.radians(back)
            w.aim(w.poses.setdefault(name, {}), b, way(a, back), V((-math.sin(c), -math.cos(c), 0)))
