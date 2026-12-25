"""Shared snarling head: skull, angry brow, slit eyes, fanged upper mouth, open jaw."""
from mathutils import Vector as V

import geo


def make(ch, c, s, skin, plate, tooth, mouth, teeth_parts=("Head", "Jaw"), neck=(0, 3.5, -1.0)):
    c = V(c)

    def P(x, y, z):
        return c + V((x, y, z)) * s

    def H(piece, pts, kind, side=1):
        geo.hull(piece, [P(x * side, y, z) for x, y, z in pts], kind)

    def both(pts):
        return pts + [(-x, y, z) for x, y, z in pts if x]

    head = ch.part("Head", c + V(neck) * s, "Torso")
    jaw = ch.part("Jaw", P(0, 0.6, -1.6), "Head")
    eyes = ch.glow("Eyes", "Head")

    H(head, both([(2.0, -2.7, 2.6), (3.5, -1.2, 1.9), (3.9, 1.6, 0.6), (2.4, 3.2, 2.7),
                  (0, 0.4, 4.1), (1.7, -1.2, 3.7), (3.1, -1.7, -0.9), (2.9, 2.2, -1.5),
                  (0, -3.0, 2.3), (0, 3.7, 0.2), (1.9, -2.4, -1.0)]), skin)
    for side in (1, -1):
        # brow: low and forward in the middle, high at the temples
        H(head, [(0.12, -4.5, 0.25), (0.12, -4.1, 1.55), (1.9, -4.75, 1.25), (1.9, -3.8, 2.55),
                 (4.3, -2.9, 2.15), (4.1, -2.5, 3.5), (0.2, -2.4, 2.4), (3.6, -0.8, 3.0),
                 (1.8, -3.6, 0.95)], plate, side)
        # cheekbone
        H(head, [(1.6, -3.7, -0.85), (3.9, -2.8, 0.15), (4.0, -1.0, -0.5), (2.3, -3.1, -2.0),
                 (2.2, -1.8, -0.6), (3.6, -1.4, -1.9)], plate, side)
        # eye slit, slanted
        H(eyes, [(0.55, -3.95, -0.45), (1.6, -4.15, 0.55), (3.25, -3.5, 1.6), (2.1, -4.0, -0.25),
                 (0.55, -3.0, -0.45), (1.6, -3.0, 0.55), (3.25, -2.6, 1.6), (2.1, -3.0, -0.25)], "eye", side)
        # dark socket behind the eye
        H(head, [(0.2, -3.2, -0.9), (0.3, -3.3, 0.8), (3.6, -2.7, 2.1), (3.4, -2.5, 0.2),
                 (0.3, -1.8, -0.9), (3.3, -1.5, 1.5)], mouth, side)
    H(head, both([(0, -4.55, 0.35), (0.75, -3.8, -1.3), (0, -4.95, -0.95), (0, -3.0, 1.2),
                  (0.45, -4.4, -1.35)]), skin)
    H(head, both([(2.7, -3.6, -1.55), (3.0, -1.2, -1.1), (1.3, -4.7, -1.45), (1.3, -4.5, -2.25),
                  (2.65, -3.55, -2.35), (2.8, -1.2, -2.0), (0, -4.8, -1.6), (0, -4.6, -2.1)]), skin)
    H(head, both([(2.4, -1.6, -1.6), (2.4, 0.6, -1.6), (2.2, -1.6, -4.4), (2.2, 0.8, -4.0)]), mouth)

    # jaw, hanging open
    H(jaw, both([(1.9, -4.9, -5.0), (1.5, -5.4, -6.3), (0, -5.9, -5.7), (0, -5.3, -4.7),
                 (3.4, -3.0, -6.3), (3.5, -2.8, -4.9), (2.5, -1.0, -6.6)]), plate)
    for side in (1, -1):
        H(jaw, [(3.5, 1.0, -1.3), (2.6, 1.0, -1.5), (4.1, 0.6, -3.8), (3.0, -3.4, -4.6),
                (3.9, -3.3, -4.7), (3.8, -3.2, -6.4), (2.6, -2.9, -6.3), (3.4, 0.4, -5.2),
                (2.5, 0.6, -4.2)], skin, side)
    H(jaw, both([(2.6, -4.2, -5.1), (2.9, 0.4, -4.3), (2.4, -4.2, -6.0), (2.6, 0.4, -5.6)]), mouth)

    top = ch.glow("Head_Crystals", "Head") if teeth_parts[0] != "Head" else head
    low = ch.glow("Jaw_Crystals", "Jaw") if teeth_parts[1] != "Jaw" else jaw
    for x, y, ln, r in ((0.55, -4.45, 1.1, 0.36), (1.45, -4.25, 0.95, 0.36), (2.35, -3.7, 2.4, 0.55),
                        (2.75, -2.6, 1.0, 0.36)):
        for side in (1, -1):
            jit = 0.88 if side < 0 else 1.0
            geo.spike(top, P(x * side, y, -2.0), P(x * side * 1.02, y - 0.35, -2.2 - ln * 0.55 * jit),
                      P(x * side * 0.96, y - 0.15, -2.2 - ln * jit), r * s, tooth, n=4, seg=2)
    for x, y, ln, r in ((0.6, -5.05, 1.0, 0.36), (1.45, -4.75, 0.9, 0.36), (2.75, -3.9, 3.0, 0.65),
                        (3.0, -2.4, 1.1, 0.4)):
        for side in (1, -1):
            jit = 0.82 if side > 0 and ln > 2 else 1.0
            geo.spike(low, P(x * side, y, -5.1), P(x * side * 1.14, y - 0.6, -5.0 + ln * 0.5 * jit),
                      P(x * side * 1.04, y - 0.25, -5.0 + ln * jit), r * s, tooth, n=4, seg=2)
    return P
