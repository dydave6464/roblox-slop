"""Pieces that the feather wings share: standing poses, burnt or frayed tips, a star."""
import math

from mathutils import Vector

from kit import key, square, way

V = Vector


def stand(w, name, arm, fan, back=18, normal=(0.6, -1, 0), trail=None):
    """A pose by directions seen from behind. arm: {bone: (angle, back)}; fan: keys of the feathers' angles, outermost first;
    back: keys too; trail: {chain of a ribbon: [(angle, back) of each link]}."""
    pose = w.poses[name] = {}
    for bone in ("arm1", "arm2", "hand"):
        w.aim(pose, bone, way(*arm[bone]), V((0.5, -1, 0)))
    chains = [c for c in w.chains if c[0] == "f" and c[1:].isdigit()]
    for i, c in enumerate(chains):
        u = i / (len(chains) - 1)
        w.aim(pose, w.chains[c][0], way(key(fan, u), key(back, u)), V(normal))
    return hang(w, pose, trail or {})


def hang(w, pose, trail):
    """Points the links of ribbons in directions, whatever the arm does."""
    for chain, ways in trail.items():
        for bone, d in zip(w.chains[chain], ways):
            w.aim(pose, bone, way(*d), V((0, -1, 0.6)))
    return pose


def down_on(w, bones, n, slots, length, width, angle, lift, u=(0.0, 1.0), back=10, **feather):
    """Small feathers in two staggered lines that dress the bare arm. bones: points of the arm; angle, length, width: keys along it."""
    for i in range(n):
        t = i / (n - 1)
        p = key(bones, u[0] + (u[1] - u[0]) * t) + V((0, -key(lift, t) - 0.025 * (i % 2), 0.07 * (i % 2)))
        w.feather(slots[i % len(slots)], p, way(key(angle, t) + w.rng.uniform(-4, 4), back), key(length, t) * w.rng.uniform(0.92, 1.08), key(width, t),
                  weights=w.follow("arm"), steps=3, tip=0.4, curl=16, **feather)


def star(w, slot, centre, normal, up, points, inner, thick, weights, shade=1.0, dark=0.6):
    """Faceted star. points: radius of each point in turn; inner: radius between them. One half of every point is darker."""
    x, y, z = square(up, normal)
    c, n = V(centre), len(points)
    verts, shades, faces = [c + z * thick, c - z * thick], [shade, shade * dark], []
    for i in range(2 * n):
        r, a = points[i // 2] if i % 2 == 0 else inner, math.pi * i / n
        verts.append(c + (y * math.cos(a) + x * math.sin(a)) * r)
        shades.append(shade if i % 2 == 0 else shade * dark)
    for i in range(2 * n):
        a, b = 2 + i, 2 + (i + 1) % (2 * n)
        faces += [(0, a, b), (1, b, a)]
    w.add(slot, verts, faces, shades, weights, 12)
