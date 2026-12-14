"""blender -b --factory-startup --python robots/build/check_motion.py -- [robot ids]

Finds movements that look broken. For every two moving parts of a robot:
  GAP   they touch when standing still, but the joint slides apart while moving
  CUT   they don't touch when standing still, but go through each other while moving
  SINK  a part goes below the ground
  LOST  a spinning part turns away from something it touches
  SHORT a leg cannot reach the place it must step on
  FLIP  a knee jumps to the other side of its leg (size: share of a full turn in 1/96 of a loop)
  ORDER a walk on four legs where a back foot isn't followed by the front foot on its own side
Sizes are in studs of the design."""
import json
import pathlib
import sys
from math import pi

from mathutils import Matrix, Vector as V
from mathutils.bvhtree import BVHTree

HERE = pathlib.Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
import designs
import motion
from parts import Robot

RAYS = [V(w).normalized() for w in ((.54, .31, .78), (-.8, .5, .33), (.2, -.9, -.4))]
FINE = 96  # moments in a loop to look for a knee that flips
STEPS, GAP, CUT, SINK, NEAR = 24, .22, .1, .2, .17  # NEAR: size of a joint, as a part of the robot's height


def geometry(shape):
    number = {v: i for i, v in enumerate(shape.verts)}
    faces = {f for v in shape.verts for f in v.link_faces}
    return [v.co.copy() for v in shape.verts], [[number[v] for v in f.verts] for f in faces]


def inside(tree, p):
    """How deep p is inside a closed shape (0 when outside)."""
    at, normal, _, far = tree.find_nearest(p)
    if at is None:
        return 0, 1e9
    for way in RAYS:  # inside only if every direction agrees
        hits, start = 0, p.copy()
        for _ in range(40):
            hit, _, _, _ = tree.ray_cast(start, way)
            if hit is None:
                break
            hits += 1
            start = hit + way * 1e-4
        if hits % 2 == 0:
            return 0, far
    return far, far


def flips(m):
    """Per leg: the biggest turn between two moments, as a share of a full turn."""
    for n in m.steps:
        for part in (n, n + "_low"):
            turns = [m.world(part, k / FINE).to_3x3() for k in range(FINE)]
            yield part, max((turns[(k + 1) % FINE] @ turns[k].transposed()).to_quaternion().angle for k in range(FINE)) / (2 * pi)


def lands(path):
    """When a foot comes down, from 0 to 1 (None: it never leaves the ground)."""
    z = [path(k / FINE).z for k in range(FINE)]
    return next((k / FINE for k in range(FINE) if z[k] < 1e-6 < z[k - 1]), None)


def wrong_order(m):
    """A walk with four separate steps goes: back, front on the same side, then the other side.
    Feet that land in pairs (a trot) or a gallop are fine."""
    if set(m.steps) != {"front-1", "front1", "back-1", "back1"}:
        return []
    at = {n: lands(p) for n, p in m.steps.items()}
    if None in at.values() or abs((at["front1"] - at["front-1"]) % 1 - .5) > .05:
        return []
    return [(s, gap) for s in (-1, 1) for gap in [(at[f"front{s}"] - at[f"back{s}"]) % 1] if .55 < gap < .95]


def check(robot):
    r = Robot(robot["colors"])
    design = getattr(designs, robot["id"]); getattr(design, "raw", design)(r)  # raw: a living machine is checked as it was before remake.py
    m = getattr(motion, robot["id"])(r)
    m.assign(r.shapes)
    for s in r.shapes:
        s.points, faces = geometry(s)
        s.faces, s.tree = faces, BVHTree.FromPolygons(s.points, faces)

    times = [i / STEPS for i in range(STEPS)]
    place = {n: [m.world(n, t) for t in times] for n in m.parts}
    ground = min(s.lo.z for s in r.shapes)
    tall = max(s.hi.z for s in r.shapes) - ground
    found = {}

    def note(kind, a, b, size, t):
        key = (kind, *sorted((a, b)))
        if size > found.get(key, (0,))[0]:
            found[key] = (size, t)

    for s in r.shapes:
        for k, t in enumerate(times):
            low = min((place[s.part][k] @ p).z for p in s.points)
            if ground - low > SINK:
                note("SINK", s.part, "ground", ground - low, t)
    for i, a in enumerate(r.shapes):
        for b in r.shapes[i + 1:]:
            if a.part == b.part:
                continue
            reach = all(a.lo[q] - .06 < b.hi[q] and b.lo[q] - .06 < a.hi[q] for q in range(3))
            joint, deep = [], 0
            if reach:
                for one, two in ((a, b), (b, a)):
                    for p in one.points:
                        d, far = inside(two.tree, p)
                        deep = max(deep, d)
                        if d or far < .06:
                            joint.append(p)
                if not joint and a.tree.overlap(b.tree):
                    joint = [(a.c + b.c) / 2]
            names = {a.part, b.part}
            joined = any(m.parts[x][1] == y or (m.parts[x][1] is None and y == "body") for x, y in ((a.part, b.part), (b.part, a.part)))
            spins = any(getattr(m.parts[n][3], "spins", False) for n in names) or any(n.startswith("tread") for n in names)
            if joint and joined and not spins and not names & m.sliding:
                # A turning joint is fine: the point nearest the turning place must stay together
                for n, shape in ((a.part, a), (b.part, b)):
                    if inside(shape.tree, m.parts[n][2])[0] or inside(shape.tree, m.parts[n][2])[1] < .06:
                        joint.append(m.parts[n][2])
                for k, t in enumerate(times):
                    note("GAP", a.part, b.part, min((place[a.part][k] @ p - place[b.part][k] @ p).length for p in joint), t)
            # Bolts and small spikes may brush past things
            turning = a if getattr(m.parts[a.part][3], "spins", False) else b
            if joint and spins and max(turning.hi - turning.lo) > .7 and not any(n.startswith("tread") for n in names):
                for k, t in enumerate(times):
                    rel = place[b.part][k].inverted() @ place[a.part][k]
                    back = rel.inverted()
                    if not a.tree.overlap(BVHTree.FromPolygons([back @ p for p in b.points], b.faces)):
                        note("LOST", a.part, b.part, min(min(b.tree.find_nearest(rel @ p)[3] for p in a.points), min(a.tree.find_nearest(back @ p)[3] for p in b.points)), t)
            # Right at a joint parts may overlap, so there only look at what is further away
            pivot = None
            if joined and not spins:
                child = a if m.parts[a.part][1] == b.part or b.part == "body" else b
                pivot = m.parts[child.part][2]
            away = lambda p: pivot is None or (p - pivot).length > NEAR * tall
            if joined and names & m.sliding:
                continue
            for k, t in enumerate(times):
                rel = place[b.part][k].inverted() @ place[a.part][k]
                pts = [rel @ p for p in a.points]
                if any(max(p[q] for p in pts) < b.lo[q] or min(p[q] for p in pts) > b.hi[q] for q in range(3)):
                    continue
                d = max((inside(b.tree, q)[0] for p, q in zip(a.points, pts) if away(p)), default=0)
                back = rel.inverted()
                ta = a.tree
                d = max(d, max((inside(ta, back @ p)[0] for p in b.points if away(p)), default=0))
                if d:
                    note("CUT", a.part, b.part, d - deep, t)  # deeper than when standing still
    for part, turn in flips(m):
        note("FLIP", part, "its leg", turn, 0)
    for s, gap in wrong_order(m):
        note("ORDER", f"front{s}", f"back{s}", gap, 0)
    if m.stretched > .02:
        note("SHORT", "a leg", "its step", m.stretched, 0)
    limits = {"FLIP": .07, "ORDER": .55, "LOST": .1, "SHORT": .02, "GAP": GAP, "CUT": CUT, "SINK": SINK}
    return sorted(((k, v) for k, v in found.items() if v[0] > limits[k[0]]), key=lambda x: -x[1][0])


def main():
    want = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    bad = 0
    for robot in json.loads((HERE.parent / "robots.json").read_text()):
        if want and robot["id"] not in want:
            continue
        problems = check(robot)
        bad += len(problems)
        print("CHECK", robot["id"], "ok" if not problems else "")
        for (kind, a, b), (size, t) in problems:
            print(f"CHECK     {kind:4} {a} / {b}: {size:.2f} at {t:.2f}")
    print("CHECK total problems", bad)


if __name__ == "__main__":
    main()
