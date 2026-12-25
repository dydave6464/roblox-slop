"""Ancient Magma (legendary): a closed shield of obsidian. Seven columns of pointed plates with gold rims, four rows deep, that overlap like
the scales of an armour; every plate has its own bone. Behind them lies a skin of lava with golden runes: the rows open like a temple gate."""
import math

from mathutils import Vector

from dragon_parts import Sheet, aim_all, blend
from kit import BACK, inset, key, lerp, square, way

V = Vector
ROOT, ELBOW, WRIST, END = V((0.45, -0.2, 0.2)), V((2.0, -1.0, 1.35)), V((4.2, -1.5, 4.0)), V((5.8, -1.65, 5.1))


def scale(w, base, along, normal, long, wide, bone, tone, lift, gold=0.09, slot="second", spear=0.0):
    """One plate like a pointed arch: obsidian with a ridge and cut facets, on a golden rim. spear 0..1: how much of it is point."""
    x, y, z = square(along, normal)
    o = V(base) + z * lift
    side, neck = lerp(0.46, 0.2, spear), lerp(0.76, 0.52, spear)
    arch = [(-0.4, 0.0), (-0.5, side), (-0.3, neck), (0.0, 1.0), (0.3, neck), (0.5, side), (0.4, 0.0)]
    outer = [(a * wide, b * long) for a, b in arch]
    w.plate("light", outer, o, along, normal, 0.05, 0, (0.22, 1.0), 0.8, bone)
    small = inset(outer, gold)
    n = len(small)
    ridge = [(-0.05 * wide, 0.08 * long, 0.12), (-0.03 * wide, neck * long, 0.2)]
    verts = [o + x * a + y * b - z * 0.045 for a, b in small] + [o + x * a + y * b + z * 0.06 for a, b in small]
    verts += [o + x * a + y * b + z * h for a, b, h in ridge]
    r, q = 2 * n, 2 * n + 1
    faces = [tuple(range(n))] + [(i, (i + 1) % n, n + (i + 1) % n, n + i) for i in range(n)]
    faces += [(n, n + 1, r), (n + 1, q, r), (n + 1, n + 2, q), (n + 2, n + 3, q), (n + 3, n + 4, q), (n + 4, n + 5, q), (n + 5, r, q), (n + 5, n + 6, r), (n + 6, n, r)]
    # split along the ridge: one half catches the light, the other is black glass
    shades = [0.5 * tone] * n + [k * tone for k in (0.6, 1.0, 1.0, 0.8, 0.42, 0.36, 0.32)] + [0.75 * tone, tone]
    w.add(slot, verts, faces, shades, bone, 8)


GLYPHS = (  # signs of our own, no real script; strokes in a field -0.5..0.5 wide, 0..1 high
    [[(-0.45, 0.45), (0, 0.15), (0.45, 0.45)], [(-0.45, 0.8), (0, 0.5), (0.45, 0.8)], [(0, 0.82), (0, 1.0)]],
    [[(0, 0.1), (0.42, 0.32), (0.42, 0.7), (0, 0.92), (-0.42, 0.7), (-0.42, 0.32), (0, 0.1)], [(0, 0.36), (0, 0.66)]],
    [[(-0.45, 0.9), (0.45, 0.9), (0, 0.3), (-0.45, 0.9)], [(0, 0.2), (0, -0.05)]],
    [[(0, 0.0), (0.4, 0.5), (0, 1.0), (-0.4, 0.5), (0, 0.0)], [(-0.16, 0.5), (0, 0.32), (0.16, 0.5)], [(0, 0.55), (0, 0.72)]],
    [[(-0.2, 0.0), (-0.45, 0.5), (-0.2, 1.0)], [(0.2, 0.0), (0.45, 0.5), (0.2, 1.0)], [(0, 0.35), (0, 0.65)]])


def build(w):
    w.arm(ROOT, ELBOW, WRIST, END)
    arm = w.follow("arm")
    base = [END, V((4.9, -1.6, 4.7)), V((4.0, -1.5, 3.75)), V((3.05, -1.3, 2.6)), V((2.0, -1.0, 1.35)), V((1.12, -0.6, 0.6))]
    angle, length = [30, -2, -26, -46, -63, -78], [4.3, 4.6, 4.9, 4.7, 3.8, 2.6]
    parents = ["hand", "hand", "arm2", "arm2", "arm1", "arm1"]
    n, rows, cut = 6, 4, (0.2, 0.22, 0.25, 0.33)
    lines = []
    for i in range(n):
        pts = [base[i] + BACK * 0.05 * i]
        for r in range(rows):
            pts.append(pts[-1] + way(angle[i] - 4 * r, 14 - 4 * r) * length[i] * cut[r])
        lines.append(pts)
        w.chain(f"f{i + 1}", pts, parents[i], "plate", stiffness=(0.9, 0.7), delay=(0.12, 0.26))
    # ---- the shield: each plate as wide as the way to its neighbours, the last row are spear heads
    for i, pts in enumerate(lines):
        for r in range(rows):
            mid = pts[r].lerp(pts[r + 1], 0.4)
            near = [(mid - lines[k][r].lerp(lines[k][r + 1], 0.4)).length for k in (i - 1, i + 1) if 0 <= k < n]
            d = pts[r + 1] - pts[r]
            wide = min(near) if i == 0 else sum(near) / len(near)
            high = 0.42 - 0.1 * r + 0.035 * (i % 2)
            scale(w, pts[r] - d * 0.12, d, BACK, d.length * (1.6 if r < rows - 1 else 1.42), wide * (1.16, 1.16, 1.16, 1.12)[r] * ((1, 0.95, 0.85, 0.62)[r] if i == 0 else 1), f"f{i + 1}_{r + 1}",
                  w.rng.uniform(0.85, 1.0), high, 0.08, "metal" if r == 3 else "second", (0.1, 0.15, 0.25, 0.8)[r])
    # ---- the skin of lava in front of them, with golden signs: seen from the front, and from behind when the rows open
    # three chains of its own, so that it stays when the gate opens
    for name, i, parent in (("s1", 0, "hand"), ("s2", 2.5, "arm2"), ("s3", 5, "arm1")):
        a, b = lines[int(i)], lines[math.ceil(i)]
        w.chain(name, [a[r].lerp(b[r], 0.5) - BACK * 0.1 for r in (0, 2, 4)], parent, "plate", stiffness=(0.9, 0.75), delay=(0.12, 0.22))
    follow = [w.follow(k) for k in ("s1", "s2", "s3")]
    cols = [[p - BACK * 0.1 for p in pts] for pts in lines]

    def place(u, t):
        return key([key(c, t * 0.84) for c in cols], u)

    def weights(u, t):
        x = u * 2
        i = min(int(x), 1)
        return blend((follow[i](place(i / 2, t), t), 1 - x + i), (follow[i + 1](place((i + 1) / 2, t), t), x - i))
    lava = Sheet(w, (place, weights), 10, 5)
    lava.draw("light", lambda u, t: tuple(c * (0.75 + 0.25 * math.sin(u * 23 + t * 9)) for c in (lerp(0.62, 0.34, t), lerp(0.3, 0.12, t), 0.1)), under=1.0)
    lava.hem("light", 0.1, 0.9, inner=0.4)
    signs = [(0.1, 0.62, 0.075), (0.3, 0.66, 0.1), (0.5, 0.7, 0.12), (0.7, 0.66, 0.1), (0.89, 0.6, 0.075), (0.2, 0.3, 0.08), (0.41, 0.3, 0.1), (0.6, 0.3, 0.1), (0.78, 0.28, 0.08)]
    for k, (u, t, size) in enumerate(signs):  # the largest in the middle, where the gate opens
        for stroke in GLYPHS[(k + 4) % 5]:
            lava.strip("light", [(u + a * size * 1.15, t + (c - 0.5) * size * 2.6) for a, c in stroke], 0.1, 1.0, rise=0.04)
    bones = [ROOT, V((1.1, -0.65, 0.5)), ELBOW, V((3.1, -1.35, 2.6)), WRIST, END]
    w.tube("second", bones, [0.26, 0.26, 0.32, 0.28, 0.32, 0.16], 6, steps=9, shade=0.9, weights=arm)
    # ---- the crown: spires on the arm
    for u, a, long, wide, bone in ((0.28, 122, 1.1, 0.45, "arm1"), (0.45, 114, 2.0, 0.62, "arm2"), (0.61, 102, 2.8, 0.74, "arm2"), (0.78, 86, 3.7, 0.9, "hand"), (0.95, 62, 3.2, 0.85, "hand")):
        d = way(a, 6)
        scale(w, key(bones, u) - d * 0.3, d, BACK, long, wide, bone, w.rng.uniform(0.9, 1.0), 0.14, 0.07, "metal", 0.8)
    w.point("Tip", w.bones["f1_4"]["tail"])
    w.point("Edge", w.bones["f4_4"]["tail"])
    w.point("Aura", (0, -0.6, 0.8))
    w.notes["open"] = "pose open: the gate of plates parts and shows the runes; a turn on top of any other pose (bones f*_1 only)"
    poses(w)


def poses(w):
    def laid(arm, columns, back):
        """The columns at their angles, the skin of runes with them."""
        c = columns
        skin = (("s1", c[0]), ("s2", (c[2] + c[3]) / 2), ("s3", c[5]))
        return aim_all(w, {}, arm + [(f"f{i + 1}_1", a, back) for i, a in enumerate(c)] + [(name + "_1", a, back) for name, a in skin])
    w.poses["up"] = laid([("arm1", 48, 28), ("arm2", 72, 14), ("hand", 56, 10)], (40, 20, 0, -22, -46, -72), 16)
    w.poses["down"] = laid([("arm1", 6, 24), ("arm2", 20, 8), ("hand", 4, 4)], (-24, -42, -58, -74, -88, -94), 8)
    w.poses["settle"] = laid([("arm1", 34, 40), ("arm2", 68, 14), ("hand", 30, 22)], (-52, -58, -64, -70, -77, -83), 20)
    w.poses["fold"] = laid([("arm1", 42, 44), ("arm2", 82, 8), ("hand", 10, 14)], (-72, -74, -76, -78, -80, -83), 16)
    # the gate: the upper three columns swing up, the lower three down, all lift off the skin a little; the runes stand free in the gap
    w.poses["open"] = {f"f{i + 1}_1": (x, 0, z) for i, (x, z) in enumerate(((6, 10), (10, 22), (14, 31), (14, -27), (10, -19), (6, -8)))}
