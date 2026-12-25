"""Absolute Zero (evolution of Frozen): the ice has burst. Out on the wing burns a core of white-blue cold; the blades that flew from it
stand still around it in the air, long ones outward and up, short ones inward, and nothing touches."""
import math

from mathutils import Vector

from crystal_parts import brilliant, gem, rings, spike
from frost_parts import start, swing
from kit import BACK, lerp, square, way

V = Vector
CORE = V((3.3, -1.5, 1.7))


def splinter(w, d, foot, long, wide, bone, thick, high=None, gap=0.0):
    """A blade broken out of thick ice: deep blue at the hot end, white at the point, light burning in its lower half. high: bone of the
    outer piece, that has snapped off and stands `gap` further out."""
    p = CORE + d * foot
    shape = dict(direction=d, length=long, width=wide, profile=(0.55, 1.0, 0.8, 0.44, 0.0), at=(0.0, 0.16, 0.45, 0.76, 1.0), slant=0.1, thick=thick, zigzag=0.3, low=0.5, jitter=0.18)
    tones = ((0.2, 0.42, 0.86), (0.42, 0.68, 1.0), (0.86, 0.95, 1.0), 1.0)
    if high:
        gem(w, "body", base=p, part=(0.0, 0.5), skew=1.1, weights=bone, shade=tones, **shape)
        gem(w, "body", base=p + d * gap, part=(0.5, 1.0), skew=1.1, weights=high, shade=tones, **shape)
        x = square(d, BACK)[0]
        w.tube("light", [p + d * (long * 0.44), p + d * (long * 0.52 + gap) + x * 0.04], [0.09 * wide, 0.13 * wide], 4, weights=bone)
    else:
        gem(w, "body", base=p, weights=bone, shade=tones, **shape)
    core = dict(direction=d, length=long * 0.6, width=wide * 0.26, profile=(0.6, 1.0, 0.7, 0.4, 0.0), at=(0.0, 0.16, 0.45, 0.76, 1.0), slant=0.1, thick=thick * 1.5)
    gem(w, "light", base=p + d * 0.05, part=(0.0, 0.76 if high else 1.0), weights=bone, low=0.95, shade=(1.0, 1.0), **core)


def build(w):
    start(w, "floating")
    root, elbow, wrist = V((0.4, -0.25, 0.2)), V((1.3, -0.9, 0.7)), V((2.3, -1.35, 1.4))
    w.arm(root, elbow, wrist, CORE)
    # ---- the core: a white star with a shell in pieces round it
    w.bone("core", CORE, CORE + way(35) * 0.8, "hand", "plate", stiffness=0.9, delay=0.1)
    brilliant(w, "light", CORE, BACK, 0.33, "core", 6, 1.2, 1.2, shade=(1.0, 1.0), low=0.85)
    for i in range(8):  # rays of it reach between the blades
        a = 32 + 45 * i
        gem(w, "light", CORE, way(a, 6), 1.25 if i % 2 else 1.75, 0.3, "core", profile=(1.0, 0.5, 0.0), at=(0.0, 0.4, 1.0), thick=0.22, slant=0, shade=(1.0, 1.0), low=0.9)
    for a, far, long, wide in ((-150, 0.5, 0.95, 0.6), (-105, 0.58, 0.7, 0.42), (165, 0.55, 0.8, 0.5), (118, 0.62, 0.55, 0.36), (-52, 0.66, 0.5, 0.34), (64, 0.66, 0.45, 0.3)):  # what is left of the shell, on the inner side
        spike(w, "body", CORE + way(a) * far + BACK * 0.22, way(a + 24, 24), long, wide, "core", 5, 0.4, shade=((0.45, 0.7, 1.0), 1.0), low=0.5, jitter=0.2)
    # ---- blades: angle, foot, length, width; the wing's shape is in the lengths
    blades = [(32, 1.0, 6.3, 1.1), (53, 1.05, 5.2, 0.94), (12, 1.05, 5.6, 1.0), (76, 1.0, 4.0, 0.8), (-9, 1.05, 4.5, 0.9), (102, 1.0, 2.7, 0.64), (-33, 1.0, 3.8, 0.82), (-60, 1.0, 3.1, 0.7), (-88, 1.0, 2.5, 0.6),
              (136, 0.95, 1.7, 0.5), (-122, 0.95, 1.7, 0.5)]
    tips = []
    for i, (a, foot, long, wide) in enumerate(blades):
        back = 10 + 5 * math.sin(i * 2.4)
        d = way(a, back)
        gap = 0.32 if i < 5 else 0.0
        name = w.bone(f"f{i + 1}", CORE + d * foot, CORE + d * (foot + long * (0.5 if gap else 1)), "hand", "plate", stiffness=0.6, delay=0.1 + 0.02 * i)
        high = w.bone(f"top{i + 1}", CORE + d * (foot + long * 0.5 + gap), CORE + d * (foot + long + gap), name, "plate", stiffness=0.4, delay=0.2 + 0.02 * i) if gap else None
        splinter(w, d, foot, long, wide, name, 0.2 + 0.14 * wide, high, gap)
        for k, (turn, size) in enumerate(((9, 0.42), (-10, 0.34))):
            e = way(a + turn, back + 6)
            spike(w, "second" if k else "body", CORE + d * (foot + 0.2 + 0.25 * k) + (e - d) * 1.5, e, long * size, wide * 0.4, name, 5, 0.35, shade=((0.4, 0.6, 0.9), 1.0), low=0.45, jitter=0.2)
        tips.append(CORE + d * (foot + long + gap))
    # ---- second circle: dark blue blades behind, in the gaps
    for a, long in ((42, 3.0), (22, 3.1), (64, 2.4), (1, 2.5), (-22, 2.2), (-47, 1.9), (-74, 1.6), (89, 1.7)):
        d = way(a, -4)
        gem(w, "second", CORE + d * 0.85 - BACK * 0.22, d, long, 0.62, "core", profile=(0.4, 1.0, 0.7, 0.0), at=(0.0, 0.2, 0.6, 1.0), thick=0.22, shade=((0.5, 0.6, 0.8), 0.9, 1.0), low=0.45)
    # ---- crumbs that fly outward
    for i, (a, far, size) in enumerate(((42, 5.8, 0.5), (22, 5.2, 0.42), (64, 4.6, 0.4), (0, 4.6, 0.45), (-22, 4.1, 0.4), (-48, 3.7, 0.36))):
        d = way(a, 14)
        p = CORE + d * far
        name = w.bone(f"bit{i + 1}", p, p + d * size, "hand", "plate", stiffness=0.3, delay=0.32)
        spike(w, "body", p, way(a + 25 * (-1) ** i, 10), size * 1.7, size * 0.6, name, 4, 0.4, shade=((0.5, 0.7, 1.0), 1.0), low=0.5)
    # ---- the arm: loose stones of ice on a line of cold light
    for i, (p, size) in enumerate(((V((0.55, -0.4, 0.3)), 0.8), (V((1.2, -0.85, 0.65)), 0.95), (V((1.95, -1.2, 1.15)), 0.85))):
        bone = ("arm1", "arm1", "arm2")[i]
        for k in range(3):
            spike(w, "second" if k == 1 else "body", p, way(40 + (0, 50, -55)[k], 25 + 10 * k), size * (1.3, 0.95, 0.75)[k], size * 0.46, bone, 5, 0.45, shade=((0.4, 0.55, 0.85), 1.0), low=0.45)
    w.tube("light", [root, elbow, wrist, CORE], [0.03, 0.06, 0.07, 0.05], 4, steps=6, weights=w.follow("arm"))
    w.point("Tip", tips[0])
    w.point("Aura", (0, -0.6, 0.8))
    w.point("Core", CORE)
    for i, k in enumerate((1, 2, 7)):
        w.point(f"Mist{i + 1}", CORE + (tips[k] - CORE) * 0.7)
    w.poses["up"] = w.flap(1, arm=(16, 8, 6), lag=6, bend=6)
    w.poses["down"] = w.flap(-1, arm=(30, 12, 8), lag=6, bend=6)
    fold, settle = {}, {}
    w.poses["fold"], w.poses["settle"] = fold, settle
    angles = [b[0] for b in blades]
    swing(w, fold, [("arm1", 24, 58), ("arm2", 30, 62), ("hand", 6, 66), ("core", 35, 66), *((f"f{i + 1}", a * 0.8 - 14 if abs(a) < 110 else a, 72) for i, a in enumerate(angles))])
    swing(w, settle, [("arm1", 14, 44), ("arm2", 24, 46), ("hand", 0, 52), ("core", 35, 54), *((f"f{i + 1}", a * 0.9 - 10 if abs(a) < 110 else a, 55 - abs(a) * 0.06) for i, a in enumerate(angles))])
    for i in range(5):  # at rest the broken ends have drifted off
        settle[f"top{i + 1}"] = (0, 14 * (-1) ** i, 6 * (-1) ** (i // 2), 0.04 * (-1) ** i, 0.12, 0.05)
