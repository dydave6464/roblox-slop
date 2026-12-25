"""Diamond (mythical): a seraph. Four wings of cut diamond: two great ones that open like a star, two small ones below. Long curved
blades, dark at the core and clear at the end, with a line of light on the leading edge; marquise stones over the roots, brilliants
set along the arms and one great stone on the back."""
from mathutils import Vector

from crystal_parts import brilliant, gem, install, rings
from kit import BACK, key, way

PAIR = 14000
V = Vector
CUT = (0.0, 0.14, 0.32, 0.5, 0.66, 0.84, 1.0)
FIRE = 0.3


def blade(w, base, angle, back, long, wide, weights, bend, curl, seam, roll=10, rim=True):
    d = way(angle, back)
    shape = dict(base=base, direction=d, length=long, width=wide, weights=weights, at=CUT, bend=bend, curl=curl, roll=roll, slant=0.1)
    outline = dict(profile=(0.35, 0.72, 0.98, 1.0, 0.86, 0.5, 0.0), thick=0.07)
    inner = [0.35, 0.72, 0.96, 0.92, 0.6, 0.28, 0.0]  # the bright stone runs out to a point inside the clear end
    shades = ((0.25, 0.36, 0.55), (0.7, 0.8, 0.95), 1.0, 1.0)
    one = gem(w, "body", profile=inner, thick=0.25, shade=shades, low=0.56, fire=FIRE, **shape)
    two = gem(w, "glass", part=(seam, 1.0), shade=(0.8, 1.0), low=0.62, **outline, **shape)
    core = dict(shape, width=wide * 0.17)
    gem(w, "second", part=(0.05, 0.84), profile=(0.4, 1.0, 1.0, 0.9, 0.7, 0.35, 0.0), thick=0.3, shade=((0.1, 0.16, 0.36), (0.2, 0.3, 0.6), (0.6, 0.75, 1.0)), low=0.6, **core)
    if rim:
        edge = [q[0] for q in one[1:3]] + [q[0] for q in two[1:]]
        w.tube("light", edge, [0.02, 0.04, 0.045, 0.04, 0.012], 3, steps=len(edge) - 1, shade=[0.6, 1.0], weights=weights)


def wing(w, base, flight, stones, groups, arm, n, seams):
    """One wing: the blades, a second row behind them, and stones[(count, lengths, width, lift, slot)] over the roots."""
    for i in range(n):
        u = i / (n - 1)
        long = key(flight["length"], u) * (1.0, 0.88)[i % 2]
        blade(w, key(base, u) + BACK * 0.014 * i, key(flight["angle"], u), key(flight["back"], u), long, key(flight["width"], u) * (1.0, 0.86)[i % 2],
              w.between(groups, u), key(flight["bend"], u), key(flight["curl"], u), seams[i % len(seams)])
    for i in range(n - 1):  # behind: short dark blades that close the fan and make the clear ends shine
        u = (i + 0.5) / (n - 1)
        gem(w, "body", key(base, u) - BACK * 0.12, way(key(flight["angle"], u), key(flight["back"], u) - 1), key(flight["length"], u) * 0.6, key(flight["width"], u) * 1.05,
            w.between(groups, u), profile=(0.5, 1.0, 0.7, 0.0), at=(0.0, 0.4, 0.75, 1.0), thick=0.12, bend=tuple(0.55 * b for b in key(flight["bend"], u)), roll=10,
            shade=((0.16, 0.26, 0.5), (0.42, 0.56, 0.84), (0.75, 0.88, 1.0)), low=0.45, fire=0.2)
    for row, (count, size, wide, lift, slot) in enumerate(stones):
        for i in range(count):
            u = (i + 0.3 * (row % 2) + 0.12) / (count - 0.58)
            follow = w.mix(arm, w.between(groups, u), (0.5, 0.25, 0.1)[row])
            gem(w, slot, key(base, u) + BACK * lift, way(key(flight["angle"], u) - 2, key(flight["back"], u) - 3 * row), key(size, u) * (1.06 if i % 2 else 0.94), key(wide, u), follow,
                profile=(0.3, 0.85, 1.0, 0.0), at=(0.0, 0.3, 0.6, 1.0), thick=0.2, table=0.3, slant=0.05, bend=(10, -20), curl=8, roll=10,
                shade=((0.35, 0.42, 0.6), (0.8, 0.86, 0.95), 1.0), low=0.48, fire=FIRE)


def build(w):
    install(w)
    # ---- the great wings
    root, elbow, wrist, end = V((0.4, -0.2, 0.25)), V((1.9, -0.95, 1.35)), V((3.2, -1.3, 3.6)), V((5.0, -1.55, 4.75))
    w.arm(root, elbow, wrist, end)
    base = [end, V((4.15, -1.45, 4.3)), wrist, V((2.6, -1.18, 2.4)), elbow, V((1.0, -0.5, 0.65))]
    flight = dict(angle=[37, 21, 5, -10, -24, -36], length=[9.7, 8.4, 5.6, 3.7, 2.7, 1.9], back=[13, 13, 12, 11, 11, 12], bend=[(22, -74), (30, -84), (34, -84), (32, -74), (24, -54), (16, -36)],
                  curl=[14, 15, 16, 16, 14, 12])
    groups = w.row_bones([(0.0, "f1", 2, "hand"), (0.14, "f2", 2, "hand"), (0.29, "f3", 2, "hand"), (0.45, "f4", 2, "arm2"), (0.62, "f5", 2, "arm2"), (0.8, "f6", 1, "arm1"),
                          (1.0, "f7", 1, "arm1")], base, **flight)
    flight["width"] = [0.98, 1.04, 1.0, 0.86, 0.7, 0.52]
    wing(w, base, flight, [(12, [3.5, 3.4, 2.8, 2.2, 1.7, 1.2], [0.62, 0.66, 0.64, 0.56, 0.46], 0.16, "body"), (13, [2.0, 1.9, 1.6, 1.3, 1.0, 0.8], [0.52, 0.54, 0.52, 0.46, 0.38], 0.32, "second"),
                          (14, [1.05, 1.0, 0.9, 0.8, 0.7, 0.55], [0.42, 0.44, 0.42, 0.38, 0.32], 0.44, "body")], groups, w.follow("arm"), 12, (0.4, 0.43, 0.38))

    # ---- the small wings
    root2, elbow2, end2 = V((0.42, -0.25, -0.35)), V((1.35, -0.75, -0.45)), V((2.35, -1.0, -0.2))
    w.chain("low", [root2, elbow2, end2], None, "arm", stiffness=(0.95, 0.85), delay=(0.35, 0.42))  # beats half a beat after the great wings
    base2 = [end2, V((1.85, -0.9, -0.36)), elbow2, V((0.75, -0.45, -0.42))]
    small = dict(angle=[-17, -36, -52, -68], length=[6.5, 4.3, 2.9, 2.2], back=[14, 18, 20, 20], bend=[(8, -60), (10, -56), (8, -46), (6, -30)], curl=[14, 14, 12, 10])
    groups2 = w.row_bones([(0.0, "g1", 2, "low_2"), (0.33, "g2", 2, "low_2"), (0.66, "g3", 1, "low_1"), (1.0, "g4", 1, "low_1")], base2, **small)
    for name in ("g1", "g2", "g3", "g4"):
        for b in w.chains[name]:
            w.bones[b]["delay"] = round(w.bones[b]["delay"] + 0.35, 3)
    small["width"] = [0.78, 0.76, 0.62, 0.48]
    wing(w, base2, small, [(7, [2.0, 1.7, 1.3, 1.0], [0.5, 0.5, 0.42, 0.36], 0.16, "body"), (7, [1.05, 0.95, 0.8, 0.65], [0.42, 0.42, 0.36, 0.3], 0.3, "second")],
         groups2, w.follow("low"), 7, (0.4, 0.43))

    # ---- arms: a slim setting with brilliants, larger at the joints, and a crest that points up
    arm = w.follow("arm")
    line = [root, root.lerp(elbow, 0.5) + V((0, -0.05, -0.04)), elbow, V((2.5, -1.15, 2.45)), wrist, V((4.1, -1.45, 4.3)), end]
    w.tube("second", line, [0.16, 0.18, 0.18, 0.17, 0.17, 0.12, 0.05], 6, steps=8, shade=[0.3, 0.45, 0.6], weights=arm, crease=10)
    for i, (u, r) in enumerate(((0.08, 0.2), (0.17, 0.17), (0.25, 0.19), (0.335, 0.3), (0.42, 0.18), (0.5, 0.2), (0.58, 0.22), (0.665, 0.38), (0.75, 0.22), (0.83, 0.18), (0.91, 0.14))):
        brilliant(w, "body", key(line, u) + BACK * (0.2 if r < 0.28 else 0.5), BACK + V((0, 0, 0.35)), r, arm, 6 if r < 0.28 else 8, shade=((0.4, 0.55, 0.8), (0.75, 0.88, 1.0)), low=0.45, fire=0.35)
    for i, (u, a, back, long, wide) in enumerate(((0.34, 84, 12, 1.1, 0.26), (0.46, 78, 14, 1.0, 0.24), (0.56, 80, 10, 1.5, 0.3), (0.64, 74, 14, 2.5, 0.42), (0.7, 66, 18, 1.8, 0.34), (0.78, 60, 12, 1.4, 0.28))):
        gem(w, "body" if i % 2 else "second", key(line, u) + V((0, -0.06, -0.05)), way(a, back), long, wide, arm, profile=(0.5, 1.0, 0.0), at=(0.0, 0.4, 1.0), thick=0.18, slant=0.0,
            bend=(-6, -30), shade=((0.4, 0.5, 0.7), 1.0, 1.0), low=0.5, fire=FIRE)
    low = w.follow("low")
    w.tube("second", [root2, elbow2, end2], [0.13, 0.13, 0.04], 6, steps=3, shade=[0.3, 0.55], weights=low, crease=10)
    for u, r in ((0.2, 0.14), (0.42, 0.22), (0.66, 0.15), (0.85, 0.12)):
        brilliant(w, "body", key([root2, elbow2, end2], u) + BACK * (0.2 if r < 0.2 else 0.36), BACK + V((0, 0, 0.35)), r, low, 6, shade=((0.4, 0.55, 0.8), (0.75, 0.88, 1.0)), low=0.45, fire=0.35)

    # ---- the great stone on the back, one half a side, in a star of blades
    def ring(size, y, lift, turn):
        points = [(0.0, 1.0), (0.34 - 0.12 * turn, 0.55 + 0.14 * turn), (0.52, 0.08), (0.4, -0.4 - 0.14 * turn), (0.17, -0.85), (0.0, -1.25)]
        return [V((x * size, y, z * size + lift)) for x, z in points]
    rings(w, "body", [ring(0.62, -0.12, 0.14, 0), ring(1.0, -0.32, 0.14, 0), ring(0.8, -0.52, 0.14, 1), ring(0.48, -0.7, 0.14, 0)],
          [(0.3, 0.45, 0.8), (0.4, 0.6, 0.95), (0.8, 0.92, 1.0), 1.0], "root", low=0.5, jitter=0.3)
    for a, long, wide in ((62, 1.0, 0.3), (30, 0.8, 0.26), (-6, 1.05, 0.3), (-40, 0.8, 0.26), (-72, 1.5, 0.32)):
        gem(w, "second", V((0.16, -0.24, 0.12)), way(a, 14), long, wide, "root", profile=(0.8, 1.0, 0.0), at=(0.0, 0.5, 1.0), thick=0.16, slant=0.0, shade=((0.3, 0.4, 0.7), 1.0), low=0.5, fire=0.2)

    tip = key(base, 0.07) + way(28, 24) * 8.4
    w.point("Tip", tip)
    w.point("TipLow", end2 + way(-24, 24) * 4.7)
    w.point("Aura", (0, -0.7, 1.2))
    w.point("Heart", (0, -0.7, 0.15))
    w.poses["up"] = up = w.flap(1, arm=(15, 7, 5), lag=5, bend=5)
    w.poses["down"] = down = w.flap(-1, arm=(38, 14, 8), lag=5, bend=5)
    up.update(low_1=(4, 0, 16), low_2=(3, 0, 6))
    down.update(low_1=(-6, 0, -16), low_2=(-4, 0, -6))
    fold = w.poses["fold"] = {}
    for b, a, k in (("arm1", 48, 30), ("arm2", 82, 20), ("hand", -40, 28)):
        w.aim(fold, b, way(a, k), V((0.5, -1, 0)))
    for i in range(7):
        w.aim(fold, f"f{i + 1}_1", way(-72 - i * 2.5, 60 - 6 * i), V((0.7, -1, 0)))
    w.aim(fold, "low_1", way(0, 50), V((0.5, -1, 0)))
    w.aim(fold, "low_2", way(-20, 62), V((0.5, -1, 0)))
    for i in range(4):
        w.aim(fold, f"g{i + 1}_1", way(-60 - i * 7, 62 - 7 * i), V((0.7, -1, 0)))
    settle = w.poses["settle"] = {}
    for b, a, k in (("arm1", 28, 43), ("arm2", 61, 28), ("hand", 4, 43)):
        w.aim(settle, b, way(a, k), V((0.45, -1, 0.1)))
    for i in range(7):
        w.aim(settle, f"f{i + 1}_1", way((-60, -62, -65, -69, -74, -80, -86)[i], 61 - 5 * i), V((0.45, -1, 0.1)))
    w.aim(settle, "low_1", way(-14, 48), V((0.4, -1, 0.1)))
    w.aim(settle, "low_2", way(-16, 46), V((0.4, -1, 0.1)))
    for i in range(4):
        w.aim(settle, f"g{i + 1}_1", way(-26 - 14 * i, 46 - 5 * i), V((0.4, -1, 0.1)))
