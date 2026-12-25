"""Shared kit of the wings: bones, shapes in five colour slots with painted shade, poses, pictures, export.

Axes while modelling (Blender): +X right, +Z up, the character looks along +Y, so its back and the player's camera are
at -Y. The origin is the root on the back between the shoulder blades. Roblox = (x, z, -y): +X right, +Y up, +Z back.
1 unit = 1 stud. Only the RIGHT wing (+X) is modelled; the kit makes the left one.

A bone's own axes: Y along the bone, Z its normal (rest: out of the back), X = Y x Z (towards the trailing edge, which
is down for a feather that points outward). Angles are degrees, applied as CFrame.Angles(x, y, z):
z + raises a bone in the plane of the wing, x + bends its end to the back, y twists it. Left wing: (x, -y, -z).

A wing module has build(wing) and is run by build.py. README.md has the recipe.
"""
import importlib.util
import json
import math
import os
import random

import bmesh
import bpy
from mathutils import Matrix, Quaternion, Vector

_spec = importlib.util.spec_from_file_location("gun_kit", os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "guns", "kit.py"))
_guns = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(_guns)  # one list of colours for guns and wings
PALETTES, METAL, _linear = _guns.PALETTES, _guns.METAL, _guns._linear

SLOTS = ("body", "second", "metal", "light", "glass")
KINDS = ("arm", "feather", "skin", "ribbon", "plate", "engine", "piston")
BACK = Vector((0, -1, 0))
TO_ROBLOX = Matrix(((1, 0, 0, 0), (0, 0, 1, 0), (0, -1, 0, 0), (0, 0, 0, 1)))
MAX_BONES, MAX_MESH = 34, 9500
STYLES = {  # how a wing moves (motion.py); a wing may set w.style itself
    "bird": ("starter", "fire", "solar", "phoenix", "pathfinder"), "robot": ("mechanical", "advanced_mechanical"),
    "dragon": ("ember", "inferno", "hellfire", "magma", "ancient_magma"), "crystal": ("crystal", "crystal_wings", "diamond"),
    "insect": ("shard", "prismatic"), "floating": ("geode", "ancient_shard"), "cloth": ("void", "galaxy", "nebula")}


# ---- small mathematics
def roblox(v):
    return [round(v[0], 4), round(v[2], 4), round(-v[1], 4)]


def smooth(t):
    t = max(0.0, min(1.0, t))
    return t * t * (3 - 2 * t)


def lerp(a, b, t):
    if isinstance(a, (tuple, Vector)) or isinstance(b, (tuple, Vector)):
        a = a if isinstance(a, (tuple, Vector)) else (a,) * len(b)
        b = b if isinstance(b, (tuple, Vector)) else (b,) * len(a)
        r = [x + (y - x) * t for x, y in zip(a, b)]
        return Vector(r) if isinstance(a, Vector) else tuple(r)
    return a + (b - a) * t


def key(value, u):
    """A list is a set of keys spread evenly over u = 0..1 (smooth in between); anything else is a constant."""
    if callable(value):
        return value(u)
    if not isinstance(value, list):
        return value
    if len(value) == 1:
        return value[0]
    x = max(0.0, min(1.0, u)) * (len(value) - 1)
    i = min(int(x), len(value) - 2)
    f = x - i
    p = [value[max(0, min(len(value) - 1, i + k))] for k in (-1, 0, 1, 2)]

    def cubic(a, b, c, d):
        m0, m1 = (c - a) / 2, (d - b) / 2
        return b + m0 * f + (3 * (c - b) - 2 * m0 - m1) * f * f + (2 * (b - c) + m0 + m1) * f ** 3
    if any(isinstance(q, (tuple, Vector)) for q in p):
        size = max(len(q) for q in p if isinstance(q, (tuple, Vector)))
        p = [q if isinstance(q, (tuple, Vector)) else (q,) * size for q in p]
        r = [cubic(*c) for c in zip(*p)]
        return Vector(r) if isinstance(p[1], Vector) else tuple(r)
    return cubic(*p)


def way(angle, back=0.0):
    """Direction in the wing's plane: 0 outward, 90 up, -90 down; `back` degrees to the back."""
    a, b = math.radians(angle), math.radians(back)
    return Vector((math.cos(a) * math.cos(b), -math.sin(b), math.sin(a) * math.cos(b)))


def square(direction, normal):
    """x, y, z axes with y along direction and z near normal."""
    y = Vector(direction).normalized()
    z = Vector(normal) - y * y.dot(Vector(normal))
    if z.length < 1e-4:
        z = y.orthogonal()
    z.normalize()
    return y.cross(z), y, z


def arc(base, direction, normal, length, bend=0.0, curl=0.0, twist=0.0, roll=0.0, ts=(0, 1)):
    """Stations (t, point, x, y, z) of a curve. bend: degrees towards the trailing edge over the whole length, curl:
    towards the normal; a pair (first, last) changes the strength on the way: (40, -60) is an S. twist: about itself."""
    x0, y0, z0 = square(direction, normal)

    def total(v, t):
        a, b = v if isinstance(v, tuple) else (v, v)
        return math.radians(a * t + (b - a) * t * t / 2)

    def along(t):
        a, c = total(bend, t), total(curl, t)
        return (y0 * math.cos(a) + x0 * math.sin(a)) * math.cos(c) + z0 * math.sin(c)

    result, p, t, step = [], Vector(base), 0.0, 1 / 48
    for want in ts:
        while t < want - 1e-9:
            d = min(step, want - t)
            p = p + along(t + d / 2) * (d * length)
            t += d
        x, y, z = square(along(want), z0)
        turn = Quaternion(y, math.radians(roll) + total(twist, want))
        result.append((want, p.copy(), turn @ x, y, turn @ z))
    return result


def line(points, ts, normal=BACK):
    """Stations along a smooth curve through points (for ribbons)."""
    points = [Vector(p) for p in points]
    result = []
    for t in ts:
        d = key(points, min(1, t + 0.01)) - key(points, max(0, min(t, 1) - 0.01))
        x, y, z = square(d, normal)
        over = max(0, t - 1) * (points[-1] - points[-2]).length * (len(points) - 1)
        result.append((t, key(points, t) + y * over, x, y, z))
    return result


def rgb(v):
    return tuple(v) if isinstance(v, (tuple, list)) else (v, v, v)


def times(a, b):
    return tuple(x * y for x, y in zip(rgb(a), rgb(b)))


class Wing:
    def __init__(self, name, pair=9000):
        self.name, self.limit = name, pair
        self.bones, self.chains, self.points = {}, {}, {}
        self.shapes, self.poses, self.pistons = [], {}, []
        self.notes = {}
        self.style = next((k for k, names in STYLES.items() if name in names), "bird")
        self.rng = random.Random(name)
        self.objects = []

    # ---- bones
    def bone(self, name, head, tail, parent=None, kind="arm", normal=BACK, stiffness=0.5, delay=0.0):
        assert kind in KINDS, kind
        assert parent is None or parent in self.bones, parent
        x, y, z = square(Vector(tail) - Vector(head), normal)
        self.bones[name] = {"head": Vector(head), "tail": Vector(tail), "parent": parent, "kind": kind,
                            "rest": Matrix((x, y, z)).transposed(), "stiffness": stiffness, "delay": delay}
        return name

    def chain(self, name, points, parent=None, kind="feather", normal=BACK, stiffness=(0.7, 0.3), delay=(0.15, 0.3), names=None):
        """Bones name_1, name_2 ... through the points; stiffness and delay (seconds behind the shoulder) go from first to last."""
        n = len(points) - 1
        names = names or [f"{name}_{i + 1}" for i in range(n)]
        for i, b in enumerate(names):
            f = i / max(1, n - 1)
            self.bone(b, points[i], points[i + 1], parent, kind, normal,
                      round(lerp(stiffness[0], stiffness[1], f), 3), round(lerp(delay[0], delay[1], f), 3))
            parent = b
        self.chains[name] = names
        return names

    def arm(self, *points, normal=BACK):
        """arm1, arm2, hand through four points: root, elbow, wrist, end of the hand."""
        return self.chain("arm", points, None, "arm", normal, (0.95, 0.8), (0, 0.1), ["arm1", "arm2", "hand"][:len(points) - 1])

    # ---- weights: every shape takes a bone name, a chain name, {bone: weight} or a function(point, t)
    def follow(self, chain, soft=0.8):
        """Along a chain: each point belongs to the link beside it, blended around the joints (at most 2 bones)."""
        names = self.chains[chain]
        nodes = [self.bones[names[0]]["head"]] + [self.bones[b]["tail"] for b in names]

        def weights(p, _t=0):
            best = None
            for i, (a, b) in enumerate(zip(nodes, nodes[1:])):
                d = b - a
                f = max(0.0, min(1.0, (p - a).dot(d) / d.length_squared))
                far = (p - a - d * f).length
                if best is None or far < best[0] - 1e-6:
                    best = (far, i, f)
            _, i, f = best
            if f > 0.5 and i + 1 < len(names):
                w = smooth((f - 1) / soft + 0.5) if f < 1 else 0.5
                return {names[i]: 1 - w, names[i + 1]: w}
            if f < 0.5 and i > 0:
                w = smooth(f / soft + 0.5)
                return {names[i - 1]: 1 - w, names[i]: w}
            return {names[i]: 1.0}
        return weights

    def _weights(self, w):
        if callable(w):
            return w
        if isinstance(w, dict):
            return lambda p, t: w
        if w in self.chains:
            return self.follow(w)
        assert w in self.bones or w == "root", w  # root: stays on the back
        return lambda p, t: {w: 1.0}

    def mix(self, a, b, share):
        """share (number or function of t) of b, the rest of a."""
        a, b = self._weights(a), self._weights(b)

        def weights(p, t):
            s = share(t) if callable(share) else share
            r = {}
            for w, k in ((a(p, t), 1 - s), (b(p, t), s)):
                for name, v in w.items():
                    r[name] = r.get(name, 0) + v * k
            return r
        return weights

    def between(self, groups, u):
        """groups: [(u, chain or bone), ...]; a feather at u hangs on the two nearest."""
        if u <= groups[0][0]:
            return self._weights(groups[0][1])
        for (a, one), (b, two) in zip(groups, groups[1:]):
            if u <= b:
                return self.mix(one, two, smooth((u - a) / (b - a)))
        return self._weights(groups[-1][1])

    # ---- shapes
    def add(self, slot, verts, faces, shades, weights, crease=40.0, ts=None):
        """A closed solid. shades: grey or (r, g, b) a vertex, never above 1; crease: sharper edges stay hard."""
        assert slot in SLOTS, slot
        weights = self._weights(weights)
        bm = bmesh.new()
        vs = [bm.verts.new(v) for v in verts]
        for f in faces:
            bm.faces.new([vs[i] for i in f])
        bm.verts.index_update()
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        if sum(f.calc_area() * f.normal.dot(f.calc_center_median()) for f in bm.faces) < 0:
            bmesh.ops.reverse_faces(bm, faces=bm.faces)
        bmesh.ops.triangulate(bm, faces=bm.faces)
        assert all(len(e.link_faces) == 2 for e in bm.edges), "open shape in " + slot
        sharp = {tuple(sorted((e.verts[0].index, e.verts[1].index))) for e in bm.edges
                 if e.calc_face_angle(4) > math.radians(crease)}
        tris = [tuple(v.index for v in f.verts) for f in bm.faces]
        co = [v.co.copy() for v in bm.verts]
        bm.free()
        ws = []
        for i, p in enumerate(co):
            w = sorted(weights(p, ts[i] if ts else 0).items(), key=lambda x: -x[1])[:4]
            w = [(b, v) for b, v in w if v > 0.01]
            s = sum(v for _, v in w)
            ws.append({b: v / s for b, v in w})
        self.shapes.append((slot, co, tris, [tuple(max(0.0, min(1.0, c)) for c in rgb(s)) for s in shades], ws, sharp))

    def vane(self, slot, stations, lead, trail, thick=0.03, droop=0.1, sweep=0.35, shade=0.8, edge=1.0, under=0.8, weights=None,
             lift=0.0, crease=40.0, middle=None):
        """The thin solid behind feathers, ribbons and inlays: 4 points a station (leading edge, ridge, trailing edge, underside),
        8 triangles a step, both sides visible. lead/trail: width on each side at t (functions). shade: function of t or value."""
        tone = shade if callable(shade) else (lambda t: shade)
        verts, shades, ts, faces = [], [], [], []
        n = len(stations)
        for i, (t, p, x, y, z) in enumerate(stations):
            a, b = lead(t), trail(t)
            if i in (0, n - 1) and max(a, b) < 0.012:  # end in a point
                verts.append(p + z * lift)
                shades.append(times(tone(t), edge))
                ts.append([t])
                continue
            th = thick * (1 if n < 3 else min(1, 4 * (1 - t) + 0.25))
            top, bottom = middle(t) if middle else (th / 2, -th / 2)
            verts += [p + z * (lift - droop * a) - x * a + y * a * sweep, p + z * (lift + top),
                      p + z * (lift - droop * b) + x * b + y * b * sweep, p + z * (lift + bottom)]
            c = tone(t)
            shades += [times(c, edge), c, times(c, edge * 0.86), times(c, under)]
            ts.append([t] * 4)
        starts, at = [], 0
        for g in ts:
            starts.append((at, len(g)))
            at += len(g)
        for (a, na), (b, nb) in zip(starts, starts[1:]):
            for k in range(4):
                m = (k + 1) % 4
                if na == 1:
                    faces.append((a, b + m, b + k))
                elif nb == 1:
                    faces.append((a + k, a + m, b))
                else:
                    faces.append((a + k, a + m, b + m, b + k))
        for (a, m), turn in ((starts[0], 1), (starts[-1], -1)):
            if m == 4:
                faces.append([a + k for k in range(4)][::turn])
        self.add(slot, verts, faces, shades, weights, crease, [t for g in ts for t in g])

    def feather(self, slot, base, direction, length, width, normal=BACK, bend=0.0, curl=0.0, twist=0.0, roll=0.0, steps=6, lead=0.36,
                tip=0.55, point=1.6, root=0.3, notches=(), thick=0.035, droop=0.12, sweep=0.35, shade=(0.45, 1.0), edge=1.0, under=0.8,
                weights=None, inlays=(), path=None, profile=None, tone=1.0):
        """One feather. lead: share of the width before the quill; tip: where the vane starts to close, point: 1 sharp .. 3 round;
        notches: [(t, "lead" or "trail", depth 0..1), ...]; shade: (at the quill, at the tip) or a list of keys;
        path: points to run through instead of base, direction, length and bends (plumes); profile: keys of the width (shares)
        instead of root, tip and point; tone: makes the whole feather darker;
        inlays: dicts for thinner feathers inside it, seen from both sides: slot, start, end (may pass 1), width (share), shade, point,
        grow (function of 0..1: opening), steps (at least), rise (above the feather; more for an inlay on an inlay)."""
        def body(t):
            if profile:
                return width * max(0, key(profile, t))
            opening = lerp(root, 1.0, smooth(t / 0.4))
            q = max(0.0, (t - tip) / (1 - tip))
            return width * opening * max(0.0, 1 - q ** point) ** 0.8

        ts = [i / steps for i in range(steps + 1)]
        ts = plain = [t ** 0.9 for t in ts]
        cuts = {"lead": [], "trail": []}
        for t, side, depth in notches:
            cuts[side].append((t, depth))
            ts = [s for s in ts if not (t - 0.035 < s < t + 0.04) or s in (0, 1)] + [t - 0.004, t, t + 0.05]
        ts = sorted(set(ts))

        def half(share, side):
            def f(t):
                w = body(t) * share
                for at, depth in cuts[side]:
                    if abs(t - at) < 1e-6:
                        w *= 1 - depth
                return w
            return f
        keys = list(shade) if isinstance(shade, tuple) else shade

        def place(at):
            return line(path, at, normal) if path else arc(base, direction, normal, length, bend, curl, twist, roll, at)
        stations = place(ts)
        weights = self._weights(weights)
        lead_w, trail_w = half(lead, "lead"), half(1 - lead, "trail")
        self.vane(slot, stations, lead_w, trail_w, thick, droop, sweep, lambda t: times(key(keys, t), tone), edge, under, weights)
        for one in inlays:
            self._inlay(one, place, plain, body, lead, thick, droop, weights)
        return stations

    def _inlay(self, one, place, plain, body, lead, thick, droop, weights):
        a, b, share = one.get("start", 0.1), one.get("end", 0.95), one.get("width", 0.15)
        point = one.get("point", 1.4)
        near = 0.3 * (b - a) / max(1, sum(a < t < b for t in plain))
        ts = [a] + [t for t in plain if a + near < t < b - near] + [b]  # the feather's own stations, so that it cannot dip under
        while len(ts) < one.get("steps", 3) + 1:
            i = max(range(len(ts) - 1), key=lambda k: ts[k + 1] - ts[k])
            ts.insert(i + 1, (ts[i] + ts[i + 1]) / 2)
        stations = place(ts)
        most = max(body(t / 40) for t in range(41))

        def span(t):
            q = (t - a) / (b - a)
            grow = one["grow"](q) if "grow" in one else min(1, q * 3 + 0.25)
            return most * share * grow * max(0.0, 1 - q ** point)
        keys = one.get("shade", 1.0)
        rise = one.get("rise", 0.014)

        def middle(t):
            th = thick * min(1, 4 * max(0, 1 - t) + 0.25)
            return th / 2 + rise, -th / 2 - rise
        self.vane(one.get("slot", "light"), stations, lambda t: span(t) * one.get("lead", lead), lambda t: span(t) * (1 - one.get("lead", lead)),
                  thick, droop, one.get("sweep", 0.35), lambda t: key(keys, (t - a) / (b - a)), one.get("edge", 1.0), 1.0, weights,
                  middle=middle)

    def row(self, n, slot, base, angle, length, width, groups=None, weights=None, weights_at=None, back=0.0, lift=0.0, stack=0.0, jitter=0.0, first=0.0,
            last=1.0, each=None, **feather):
        """n feathers along a curve. Every value may be a list of keys over the row (u = 0..1). base: points; angle: way() degrees;
        lift: towards the back, stack: more of it for every next feather; hangs on groups (see between()), or weights as usual, or weights_at: function(u) giving them;
        each: function(i, u, values) that may change one feather (return None to leave it out)."""
        made = []
        for i in range(n):
            u = first + (last - first) * (i / max(1, n - 1))
            r = self.rng.uniform(-1, 1)
            v = {k: key(x, u) if k not in ("shade", "inlays", "notches") else x for k, x in feather.items()}
            v["tone"] = 1 - 0.05 * (1 + self.rng.uniform(-1, 1))
            v.update(slot=slot, base=Vector(key([Vector(b) for b in base], u)) + BACK * (key(lift, u) + stack * i),
                     angle=key(angle, u) + r * jitter, back=key(back, u), length=key(length, u) * (1 + r * jitter * 0.012), width=key(width, u))
            if each:
                v = each(i, u, v)
                if v is None:
                    continue
            d = way(v.pop("angle"), v.pop("back"))
            w = self.between(groups, u) if groups else (weights_at(u) if weights_at else weights)
            v.setdefault("weights", w)
            base_, slot_, long, wide = v.pop("base"), v.pop("slot"), v.pop("length"), v.pop("width")
            made.append(self.feather(slot_, base_, d, long, wide, **v))
        return made

    def row_bones(self, places, base, angle, length, back=0.0, lift=0.0, **feather):
        """Feather bones that lie exactly in a row's own curve: places [(u, name, links, parent), ...] with the row's values.
        Returns the groups for row(groups=...)."""
        groups = []
        for u, name, links, parent in places:
            v = {k: key(feather[k], u) for k in ("bend", "curl", "twist", "roll") if k in feather}
            p = Vector(key([Vector(b) for b in base], u)) + BACK * key(lift, u)
            nodes = arc(p, way(key(angle, u), key(back, u)), BACK, key(length, u), ts=[i / links for i in range(links + 1)], **v)
            self.chain(name, [q[1] for q in nodes], parent, "feather", nodes[0][4])
            groups.append((u, name))
        return groups

    def ribbon(self, slot, points, width, steps=10, normal=BACK, thick=0.03, droop=0.05, shade=1.0, edge=1.0, weights=None, lead=0.5, wave=0.0):
        """A band through points; width: number or keys (0 at an end makes a point)."""
        ts = [i / steps for i in range(steps + 1)]
        stations = line(points, ts, normal)
        if wave:
            stations = [(t, p, *(Quaternion(y, math.radians(wave) * math.sin(t * 7)) @ a for a in (x, y, z))) for t, p, x, y, z in stations]
        self.vane(slot, stations, lambda t: max(0, key(width, t)) * lead, lambda t: max(0, key(width, t)) * (1 - lead), thick, droop, 0.0,
                  lambda t: key(shade, t), edge, 0.85, weights)
        return stations

    def tube(self, slot, points, radius, sides=8, normal=BACK, steps=None, flat=1.0, shade=1.0, top=1.0, weights=None, crease=50.0, turn=0.0):
        """Round piece along points (arm, horn, bone, hose). radius: number or keys; flat: depth / height; top: tone of the back side."""
        steps = steps or len(points) - 1
        ts = [i / steps for i in range(steps + 1)]
        verts, shades, faces, tt = [], [], [], []
        for t, p, x, y, z in line(points, ts, normal):
            r = max(0.004, key(radius, t))
            for k in range(sides):
                a = turn + 2 * math.pi * k / sides
                verts.append(p + x * math.cos(a) * r + z * math.sin(a) * r * flat)
                shades.append(times(key(shade, t), lerp(0.72, top, math.sin(a) / 2 + 0.5)))
                tt.append(t)
        for i in range(steps):
            for k in range(sides):
                m = (k + 1) % sides
                faces.append((i * sides + k, i * sides + m, (i + 1) * sides + m, (i + 1) * sides + k))
        faces.append(list(range(sides))[::-1])
        faces.append([steps * sides + k for k in range(sides)])
        self.add(slot, verts, faces, shades, weights, crease, tt)

    def plate(self, slot, outline, origin, along, normal=BACK, thick=0.12, cham=0.03, shade=(0.75, 1.0), side=0.6, weights=None, lift=0.0):
        """Flat plate with a chamfer on both faces. outline: [(x, y), ...] with y along `along` and x to the trailing side;
        shade: at the smallest and largest y; side: tone of the rim."""
        x, y, z = square(along, normal)
        o = Vector(origin) + z * lift
        n = len(outline)
        small = inset(outline, cham) if cham else outline
        lo, hi = min(p[1] for p in outline), max(p[1] for p in outline)
        layers = [(small, thick / 2)] + ([(outline, thick / 2 - cham), (outline, cham - thick / 2)] if cham else []) + [(small, -thick / 2)]
        verts, shades, faces = [], [], []
        for k, (loop, h) in enumerate(layers):
            for px, py in loop:
                verts.append(o + x * px + y * py + z * h)
                c = lerp(shade[0], shade[1], (py - lo) / (hi - lo)) if isinstance(shade, tuple) and len(shade) == 2 else shade
                shades.append(times(c, 1.0 if k in (0, len(layers) - 1) else side))
        for k in range(len(layers) - 1):
            for i in range(n):
                j = (i + 1) % n
                faces.append((k * n + i, k * n + j, (k + 1) * n + j, (k + 1) * n + i))
        faces.append(list(range(n))[::-1])
        faces.append([(len(layers) - 1) * n + i for i in range(n)])
        self.add(slot, verts, faces, shades, weights, 25)

    def lathe(self, slot, profile, origin, axis, sides=12, shade=1.0, weights=None, ring=False, crease=30.0, turn=0.0):
        """Round piece about an axis. profile: [(along, radius), ...]; ring: the profile is a closed loop (tubes, nozzles);
        shade: value or one for every profile point."""
        x, y, z = square(axis, BACK if abs(Vector(axis).normalized().y) < 0.9 else Vector((0, 0, 1)))
        o = Vector(origin)
        verts, shades, faces = [], [], []
        for i, (h, r) in enumerate(profile):
            for k in range(sides):
                a = turn + 2 * math.pi * k / sides
                verts.append(o + y * h + (x * math.cos(a) + z * math.sin(a)) * max(r, 0.003))
                shades.append(shade[i] if isinstance(shade, list) else shade)
        m = len(profile)
        for i in range(m if ring else m - 1):
            j = (i + 1) % m
            for k in range(sides):
                q = (k + 1) % sides
                faces.append((i * sides + k, i * sides + q, j * sides + q, j * sides + k))
        if not ring:
            faces.append(list(range(sides))[::-1])
            faces.append([(m - 1) * sides + k for k in range(sides)])
        self.add(slot, verts, faces, shades, weights, crease)

    def crystal(self, slot, base, direction, length, width, sides=5, shoulder=0.7, normal=BACK, flat=0.7, shade=(0.55, 1.0), weights=None, turn=0.0):
        """Cut crystal: narrow foot, widest at `shoulder`, a point; hard facets."""
        x, y, z = square(direction, normal)
        o = Vector(base)
        verts, shades, faces = [o - y * length * 0.02], [shade[0]], []
        for h, r in ((0.06, 0.62), (shoulder, 1.0)):
            for k in range(sides):
                a = turn + 2 * math.pi * k / sides
                verts.append(o + y * h * length + (x * math.cos(a) + z * math.sin(a) * flat) * width / 2 * r)
                shades.append(times(lerp(shade[0], shade[1], h), 1.0 if k % 2 else 0.82))
        verts.append(o + y * length)
        shades.append(shade[1])
        for k in range(sides):
            m = (k + 1) % sides
            faces += [(0, 1 + m, 1 + k), (1 + k, 1 + m, 1 + sides + m, 1 + sides + k), (1 + sides + k, 1 + sides + m, 1 + 2 * sides)]
        self.add(slot, verts, faces, shades, weights, 5)

    def skin(self, slot, one, two, across=4, down=5, sag=0.15, scallop=0.18, thick=0.02, shade=(0.55, 1.0), start=0.0, end=(1.0, 1.0),
             normal=BACK, weights=None, tears=None, crease=60.0):
        """Skin between two chains (or lists of points): hollow by `sag` studs towards the front, the free edge cut in by `scallop`;
        weights by default from both chains. tears: function(u) -> extra cut 0..1 at the free edge. Triangles: 4 * across * down + rim."""
        def nodes(c):
            if isinstance(c, str):
                return [self.bones[self.chains[c][0]]["head"]] + [self.bones[b]["tail"] for b in self.chains[c]]
            return [Vector(p) for p in c]
        a, b = nodes(one), nodes(two)
        if (key(a, start) - key(b, start)).length < 0.02:
            start += 0.08  # fingers from one wrist: begin where they part, or the first triangles are empty
        fa, fb = (self._weights(one), self._weights(two)) if weights is None else (None, None)
        weights = None if weights is None else self._weights(weights)
        rows, ws, shades = [], [], []
        for j in range(down + 1):
            for i in range(across + 1):
                u, t = i / across, j / down
                hollow = math.sin(math.pi * u)
                reach = lerp(end[0], end[1], u) * (1 - scallop * hollow - (tears(u) if tears else 0))
                s = start + (reach - start) * t
                pa, pb = key(a, s), key(b, s)
                rows.append(pa.lerp(pb, u) - Vector(normal) * sag * hollow * smooth(t * 1.6))
                shades.append(times(key(list(shade), t), 1 - 0.18 * hollow))
                if weights is None:
                    w = {}
                    for part, k in ((fa(pa, s), 1 - u), (fb(pb, s), u)):
                        for name, v in part.items():
                            w[name] = w.get(name, 0) + v * k
                    ws.append(w)
        n, m = across + 1, down + 1
        normals = []
        for j in range(m):
            for i in range(n):
                du = rows[j * n + min(i + 1, across)] - rows[j * n + max(i - 1, 0)]
                dt = rows[min(j + 1, down) * n + i] - rows[max(j - 1, 0) * n + i]
                q = du.cross(dt).normalized()
                normals.append(q if q.dot(Vector(normal)) > 0 else -q)
        verts = [p + q * thick / 2 for p, q in zip(rows, normals)] + [p - q * thick / 2 for p, q in zip(rows, normals)]
        faces, k = [], n * m
        for j in range(down):
            for i in range(across):
                q = (j * n + i, j * n + i + 1, (j + 1) * n + i + 1, (j + 1) * n + i)
                faces += [q, tuple(k + v for v in reversed(q))]
        rim = [i for i in range(n)] + [j * n + across for j in range(1, m)] + [down * n + i for i in range(across - 1, -1, -1)] + \
              [j * n for j in range(down - 1, 0, -1)]
        for p, q in zip(rim, rim[1:] + rim[:1]):
            faces.append((q, p, k + p, k + q))
        if weights is None:
            table = {tuple(round(c, 5) for c in v): ws[i % k] for i, v in enumerate(verts)}
            weights = lambda p, t: table[tuple(round(c, 5) for c in p)]  # noqa: E731
        self.add(slot, verts, faces, shades + [times(s, 0.8) for s in shades], weights, crease)

    def piston(self, name, one, start, two, end, radius=0.07, slots=("metal", "metal"), reach=0.62):
        """Two bones that always look at each other: the sleeve on bone `one`, the rod on bone `two`."""
        start, end = Vector(start), Vector(end)
        a = self.bone(name + "_a", start, end, one, "piston", stiffness=1.0)
        b = self.bone(name + "_b", end, start, two, "piston", stiffness=1.0)
        self.pistons.append([a, b])
        d = (end - start).length
        r = radius
        self.lathe(slots[0], [(-0.03, r * 0.6), (0, r), (d * reach - 0.05, r), (d * reach - 0.05, r * 1.25), (d * reach, r * 1.25), (d * reach, r * 0.6)],
                   start, end - start, 8, [0.6, 0.7, 0.95, 1, 1, 0.5], a)
        self.lathe(slots[1], [(-0.02, r * 0.5), (0, r * 0.52), (d * 0.8, r * 0.52)], end, start - end, 6, 1.0, b)
        for p, w in ((start, a), (end, b)):
            self.lathe(slots[0], [(-r * 1.3, r * 1.25), (r * 1.3, r * 1.25)], p, BACK, 8, 0.7, w)

    def point(self, name, position):
        """Tip, Aura, Engine ... of the right wing."""
        self.points[name] = Vector(position)

    # ---- poses: {bone: (x, y, z) degrees}
    def _solve(self, pose):
        """Places of all bones in a pose: name -> (head, 3x3)."""
        result = {}
        for name, b in self.bones.items():
            turn = Matrix.Identity(3)
            if name in pose:
                turn = _angles(pose[name][:3])
            if b["parent"]:
                p = self.bones[b["parent"]]
                head, place = result[b["parent"]]
                back = p["rest"].transposed()
                result[name] = (head + place @ (back @ (b["head"] - p["head"])), place @ back @ b["rest"] @ turn)
            else:
                result[name] = (b["head"], b["rest"] @ turn)
        return result

    def aim(self, pose, bone, direction, normal=None):
        """Adds to the pose the turn that points a bone in a direction (way(...)) with its flat side to `normal`; parents first."""
        b = self.bones[bone]
        pose.pop(bone, None)
        place = self._solve(pose)[bone][1]
        local = place.transposed() @ Vector(direction).normalized()
        if normal is None:
            turn = Vector((0, 1, 0)).rotation_difference(local).to_matrix()
        else:
            turn = place.transposed() @ Matrix(square(direction, normal)).transposed()
        e = turn.to_euler("ZYX")
        pose[bone] = tuple(round(math.degrees(a), 2) for a in e)
        return b

    def flap(self, amount, arm=(24, 10, 6), lag=9.0, bend=9.0, sweep=0.0):
        """A pose in the beat: amount 1 up, -1 down. Feathers and ribbons stay behind and bend, more to their ends."""
        pose = {}
        for i, b in enumerate(self.chains["arm"]):
            pose[b] = (sweep * amount, 0, key(list(arm), i / 2) * amount)
        for chain, names in self.chains.items():
            if chain == "arm":
                continue
            for i, b in enumerate(names):
                k = (1 - self.bones[b]["stiffness"] * 0.6) * (0.4 if self.bones[b]["kind"] == "ribbon" else 1)
                pose[b] = (bend * amount * k * (0.5 + i * 0.5), 0, -lag * amount * k)
        return pose

    def _full(self, pose):
        pose = dict(pose)
        for a, b in self.pistons:
            pose.pop(a, None), pose.pop(b, None)
        for a, b in self.pistons:
            place = self._solve(pose)
            pa, pb = place[a][0], place[b][0]
            self.aim(pose, a, pb - pa)
            self.aim(pose, b, pa - pb)
        return pose

    # ---- results
    def assemble(self):
        """Meshes of both sides on one armature."""
        data = bpy.data.armatures.new("bones")
        rig = self.rig = bpy.data.objects.new("wing_" + self.name, data)
        bpy.context.scene.collection.objects.link(rig)
        bpy.context.view_layer.objects.active = rig
        bpy.ops.object.mode_set(mode="EDIT")
        root = data.edit_bones.new("root")
        root.head, root.tail = (0, 0, 0), (0, 0, 0.4)
        root.align_roll(BACK)
        for side, sign in (("R", 1), ("L", -1)):
            for name, b in self.bones.items():
                e = data.edit_bones.new(f"{name}_{side}")
                flip = Vector((sign, 1, 1))
                e.head, e.tail = b["head"] * flip, b["tail"] * flip
                e.align_roll(b["rest"].col[2] * flip)
                e.parent = data.edit_bones[f"{b['parent']}_{side}"] if b["parent"] else root
        bpy.ops.object.mode_set(mode="OBJECT")
        self.materials = {}
        for slot in SLOTS:
            parts = [s for s in self.shapes if s[0] == slot]
            if not parts:
                continue
            m = self.materials[slot] = bpy.data.materials.new(slot)
            m.use_nodes = True
            for side, sign in (("R", 1), ("L", -1)):
                self.objects.append(self._mesh(f"{slot}_{side}", parts, sign, side, m))
        tris = {o.name: len(o.data.polygons) for o in self.objects}
        self.tris = tris
        print("WING", self.name, "pair", sum(tris.values()), "meshes", len(tris), "bones a side", len(self.bones),
              " ".join(f"{k[:-2]}={v}" for k, v in tris.items() if k.endswith("_R")))

    def _mesh(self, name, parts, sign, side, material):
        verts, faces, shades, weights, sharp = [], [], [], [], set()
        for _, co, tris, tones, ws, hard in parts:
            k = len(verts)
            verts += [(v.x * sign, v.y, v.z) for v in co]
            faces += [tuple(k + i for i in (t if sign > 0 else reversed(t))) for t in tris]
            shades += tones
            weights += ws
            sharp |= {(a + k, b + k) for a, b in hard}
        mesh = bpy.data.meshes.new(name)
        mesh.from_pydata(verts, [], faces)
        mesh.polygons.foreach_set("use_smooth", [True] * len(faces))
        mesh.edges.foreach_set("use_edge_sharp", [tuple(sorted(e.vertices)) in sharp for e in mesh.edges])
        paint = mesh.color_attributes.new("Col", "BYTE_COLOR", "CORNER")
        paint.data.foreach_set("color_srgb", [c for l in mesh.loops for c in (*shades[l.vertex_index], 1.0)])
        mesh.color_attributes.active_color = paint
        mesh.materials.append(material)
        ob = bpy.data.objects.new(name, mesh)
        bpy.context.scene.collection.objects.link(ob)
        groups = {}
        for i, w in enumerate(weights):
            for b, v in w.items():
                groups.setdefault(b, []).append((i, v))
        for b, entries in groups.items():
            g = ob.vertex_groups.new(name=b if b == "root" else f"{b}_{side}")
            for i, v in entries:
                g.add([i], v, "REPLACE")
        ob.parent = self.rig
        ob.modifiers.new("bones", "ARMATURE").object = self.rig
        return ob

    def finish(self, out):
        self.assemble()
        total = sum(self.tris.values())
        co = [v for s in self.shapes for v in s[1]]
        bones = []
        for name, b in self.bones.items():
            m = TO_ROBLOX.to_3x3() @ b["rest"]
            bones.append({"name": name, "parent": b["parent"] or "root", "kind": b["kind"], "length": round((b["tail"] - b["head"]).length, 4),
                          "cframe": roblox(b["head"]) + [round(m[i][j], 5) for i in range(3) for j in range(3)],
                          "stiffness": b["stiffness"], "delay": b["delay"]})
        if "settle" not in self.poses and "fold" in self.poses:
            self.poses["settle"] = {b: tuple(0.55 * a for a in v) for b, v in self.poses["fold"].items()}
            print("NOTE no pose settle (standing, see README): made from fold")
        poses = {k: {b: list(a) for b, a in self._full(p).items()} for k, p in self.poses.items() if k != "rest"}
        data = {"name": self.name, "style": self.style, "span": round(max(v.x for v in co), 2), "triangles": total, "meshes": self.tris,
                "slots": sorted({s[0] for s in self.shapes}), "points": {k: roblox(v) for k, v in self.points.items()},
                "bones": bones, "chains": self.chains, "pistons": self.pistons, "poses": poses,
                "size": roblox([max(v[i] for v in co) for i in range(3)])[:2] + [round(max(-v.y for v in co), 4)],
                "low": roblox([min(v[i] for v in co) for i in range(3)])[:2] + [round(min(-v.y for v in co), 4)], "notes": self.notes,
                "about": "Roblox axes, studs, from the root between the shoulder blades; right wing. Left: names _L instead of _R, x of places "
                         "negative, angles (x, -y, -z). cframe: rest place x y z and rotation rows. poses: CFrame.Angles degrees a bone."}
        os.makedirs(out, exist_ok=True)
        with open(os.path.join(out, self.name + ".json"), "w") as f:
            json.dump(data, f, indent=1)
        self.faults = [text for good, text in (
            ({"Tip", "Aura"} <= set(self.points), "points missing"), (total <= self.limit, f"too heavy: {total} of {self.limit}"),
            (len(self.bones) <= MAX_BONES, f"{len(self.bones)} bones a side"), (max(self.tris.values()) <= MAX_MESH, "one mesh too heavy"),
            ({"up", "down", "fold"} <= set(poses), "poses missing")) if not good]
        if self.poses.get("settle"):
            self.set_pose(self.poses["settle"])
            pts = self._cloud()[:-3]
            self.set_pose({})
            wide, low, high = max(p.x for p in pts), min(p.z for p in pts), max(p.z for p in pts if abs(p.x) < 1) if any(abs(p.x) < 1 for p in pts) else 0
            print(f"settle: {wide / data['span']:.0%} of the span (at most 70), lowest {low:.2f} (floor -3.35), highest {max(p.z for p in pts):.2f}, "
                  f"above the player {high:.2f} (head 1.85)")
        for f in self.faults:
            print("FAULT", f)  # pictures are still made, an export is not

    def export(self, folder):
        """<folder>/wing_<name>/wing_<name>.fbx: the numbers inside are Roblox axes (Y up), no turned nodes, no materials."""
        from io_scene_fbx import export_fbx_bin

        class Quiet:
            def report(self, kind, text):
                print("FBX", kind, text)
        assert not self.faults, self.faults
        out = os.path.join(folder, "wing_" + self.name)
        os.makedirs(out, exist_ok=True)
        self.set_pose({})
        for ob in self.objects:
            ob.data.materials.clear()
            ob.data.transform(TO_ROBLOX)
        self.rig.data.transform(TO_ROBLOX)
        bpy.context.view_layer.update()
        bpy.ops.object.select_all(action="SELECT")
        export_fbx_bin.save(
            Quiet(), bpy.context, filepath=os.path.join(out, "wing_" + self.name + ".fbx"), use_selection=True,
            object_types={"MESH", "ARMATURE"}, global_matrix=Matrix.Identity(4), axis_up="Y", axis_forward="-Z", apply_unit_scale=True,
            global_scale=1.0, apply_scale_options="FBX_SCALE_ALL", mesh_smooth_type="OFF", use_mesh_modifiers=False, use_tspace=False,
            add_leaf_bones=False, bake_anim=False, colors_type="SRGB", path_mode="STRIP", embed_textures=False)
        print("EXPORTED", self.name)

    # ---- pictures
    def set_pose(self, pose, left=None):
        """The pose on both sides, or another one (also in right-hand angles) on the left."""
        for pb in self.rig.pose.bones:
            pb.rotation_mode = "ZYX"
            pb.rotation_euler = pb.location = (0, 0, 0)
        for side, s, angles in (("R", 1, pose), ("L", -1, pose if left is None else left)):
            for name, (x, y, z, *shift) in self._full(angles).items():
                pb = self.rig.pose.bones[f"{name}_{side}"]
                pb.rotation_euler = [math.radians(a) for a in (x, y * s, z * s)]
                if shift:  # loose pieces: studs along the bone's own axes
                    pb.location = (shift[0] * s, shift[1], shift[2])
        bpy.context.view_layer.update()

    def paint(self, palette):
        c1, c2, edge = PALETTES[palette]
        for slot, colour, metallic, rough, glow, alpha in (
                ("body", c1, 0.0, 0.5, 0, 1), ("second", c2, 0.0, 0.5, 0, 1), ("metal", METAL, 0.75, 0.36, 0, 1),
                ("light", edge, 0, 1, 1.25, 1), ("glass", edge, 0, 0.1, 0.18, 0.5)):
            if slot not in self.materials:
                continue
            m = self.materials[slot]
            t = m.node_tree
            t.nodes.clear()
            out, col, mul = t.nodes.new("ShaderNodeOutputMaterial"), t.nodes.new("ShaderNodeVertexColor"), t.nodes.new("ShaderNodeMix")
            col.layer_name = "Col"
            mul.data_type, mul.blend_type = "RGBA", "MULTIPLY"
            mul.inputs[0].default_value = 1
            t.links.new(col.outputs[0], mul.inputs[6])
            mul.inputs[7].default_value = _linear(colour)
            if slot == "light":
                e = t.nodes.new("ShaderNodeEmission")
                e.inputs["Strength"].default_value = glow
                t.links.new(mul.outputs[2], e.inputs["Color"])
                t.links.new(e.outputs[0], out.inputs[0])
                continue
            b = t.nodes.new("ShaderNodeBsdfPrincipled")
            t.links.new(mul.outputs[2], b.inputs["Base Color"])
            t.links.new(mul.outputs[2], b.inputs["Emission Color"])
            for k, v in (("Metallic", metallic), ("Roughness", rough), ("Emission Strength", glow), ("Alpha", alpha), ("Specular IOR Level", 0.25)):
                b.inputs[k].default_value = v
            t.links.new(b.outputs[0], out.inputs[0])
            if alpha < 1:
                m.surface_render_method = "BLENDED"

    def _avatar(self):
        m = bpy.data.materials.new("avatar")
        m.use_nodes = True
        m.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.13, 0.14, 0.16, 1)
        m.node_tree.nodes["Principled BSDF"].inputs["Roughness"].default_value = 0.7
        made = []
        for lo, hi in (((-1, 0, -1.35), (1, 1, 0.65)), ((-1, 0, -3.35), (-0.04, 1, -1.37)), ((0.04, 0, -3.35), (1, 1, -1.37)),
                       ((-1.98, 0, -1.35), (-1.03, 1, 0.65)), ((1.03, 0, -1.35), (1.98, 1, 0.65)), ((-0.6, -0.1, 0.68), (0.6, 1.1, 1.85))):
            bpy.ops.mesh.primitive_cube_add(size=1, location=[(a + b) / 2 for a, b in zip(lo, hi)])
            ob = bpy.context.object
            ob.scale = [b - a for a, b in zip(lo, hi)]
            mod = ob.modifiers.new("b", "BEVEL")
            mod.width, mod.segments = 0.08, 3
            ob.data.materials.append(m)
            made.append(ob)
        return made

    def _cloud(self):
        dg = bpy.context.evaluated_depsgraph_get()
        pts = []
        for ob in self.objects:
            mesh = ob.evaluated_get(dg).data
            pts += [v.co.copy() for v in mesh.vertices]
        return pts + [Vector(p) for p in ((-2, 0, -3.4), (2, 1, -3.4), (0, 1, 1.9))]

    def _look(self, eye, direction, pts, size, margin=1.06):
        """Camera from a direction, just far enough for all points."""
        back = Vector(direction).normalized()
        eye.rotation_euler = back.to_track_quat("Z", "Y").to_euler()
        r = eye.rotation_euler.to_matrix()
        right, up = r.col[0], r.col[1]
        tan_x = 18 / eye.data.lens
        tan_y = tan_x * size[1] / size[0]
        mid, far = sum(pts, Vector()) / len(pts), 1.0
        for _ in range(12):
            far = max(max(abs((p - mid).dot(right)) / tan_x, abs((p - mid).dot(up)) / tan_y) * margin + (p - mid).dot(back) for p in pts)
            for axis in (right, up):
                a = [(p - mid).dot(axis) / (far - (p - mid).dot(back)) for p in pts]
                mid = mid + axis * (max(a) + min(a)) / 2 * far
        eye.location = mid + back * far

    def studio(self, samples=32):
        """Light, dark sky, grey avatar and a camera; returns (camera, world, parts of the avatar)."""
        scene = bpy.context.scene
        engines = {i.identifier for i in bpy.types.RenderSettings.bl_rna.properties["engine"].enum_items}
        scene.render.engine = "BLENDER_EEVEE_NEXT" if "BLENDER_EEVEE_NEXT" in engines else "BLENDER_EEVEE"
        scene.view_settings.view_transform = "Standard"
        scene.eevee.taa_render_samples = samples
        world = scene.world = bpy.data.worlds.new("w")
        world.use_nodes = True
        t = world.node_tree
        t.nodes.clear()
        end, mix, ray = t.nodes.new("ShaderNodeOutputWorld"), t.nodes.new("ShaderNodeMixShader"), t.nodes.new("ShaderNodeLightPath")
        for i, (colour, power) in enumerate((((0.30, 0.33, 0.46, 1), 1.0), ((0.011, 0.011, 0.032, 1), 1.0))):
            bg = t.nodes.new("ShaderNodeBackground")
            bg.inputs[0].default_value, bg.inputs[1].default_value = colour, power
            t.links.new(bg.outputs[0], mix.inputs[1 + i])
        t.links.new(ray.outputs["Is Camera Ray"], mix.inputs[0])
        t.links.new(mix.outputs[0], end.inputs[0])
        for d, power, colour in (((-0.5, -0.8, 1.0), 3.2, (1, 0.96, 0.9)), ((0.7, 0.8, 0.5), 1.5, (0.8, 0.86, 1)), ((0.4, -0.7, -0.5), 0.5, (0.75, 0.65, 1))):
            sun = bpy.data.lights.new("s", "SUN")
            sun.energy, sun.color, sun.angle = power, colour, 0.05
            ob = bpy.data.objects.new("s", sun)
            ob.rotation_euler = Vector(d).to_track_quat("Z", "Y").to_euler()
            scene.collection.objects.link(ob)
        avatar = self._avatar()
        cam = bpy.data.cameras.new("c")
        cam.lens, cam.sensor_width, cam.clip_end = 40, 36, 500
        eye = bpy.data.objects.new("c", cam)
        scene.collection.objects.link(eye)
        scene.camera = eye
        return eye, world, avatar

    def pictures(self, out, palettes, views=("behind", "quarter", "side", "poses"), size=(1100, 800)):
        scene = bpy.context.scene
        eye, world, _ = self.studio()
        ways = {"behind": (0, -1, 0.24), "quarter": (0.75, 1, 0.12), "side": (1, -0.02, 0.08), "backquarter": (-0.9, -1, 0.35), "top": (0, -0.35, 1),
                "close": (0.25, -1, 0.2)}
        for palette in palettes:
            self.paint(palette)
            for view in views:
                stem = os.path.join(out, f"{self.name}-{palette}-{view.replace('@', '-').replace(':', '-')}.png")
                if view == "poses":
                    self._strip(stem, eye, ways["behind"])
                    continue
                self.set_pose({})
                scene.render.resolution_x, scene.render.resolution_y = size
                pts = self._cloud()
                if view == "black":  # the outline alone, as a player sees it from afar
                    self._black(stem, eye, ways["behind"], world)
                    continue
                direction, _, spot = view.partition("@")  # behind@Engine:1.2 = 1.2 studs round a point
                if spot:
                    spot, _, reach = spot.partition(":")
                    pts = [self.points[spot] + Vector(d) * float(reach or 1.5) for d in ((1, 0, 0), (-1, 0, 0), (0, 0, 1), (0, 0, -1), (0, 1, 0), (0, -1, 0))]
                elif view == "close":
                    pts = [p for p in pts if p.x > 0]
                self._look(eye, ways[direction], pts, size)
                scene.render.filepath = stem
                bpy.ops.render.render(write_still=True)

    def _black(self, stem, eye, direction, world, size=(440, 320)):
        scene, layer = bpy.context.scene, bpy.context.view_layer
        ink = bpy.data.materials.new("ink")
        ink.use_nodes = True
        ink.node_tree.nodes.clear()
        flat, out = ink.node_tree.nodes.new("ShaderNodeEmission"), ink.node_tree.nodes.new("ShaderNodeOutputMaterial")
        flat.inputs[0].default_value = (0, 0, 0, 1)
        ink.node_tree.links.new(flat.outputs[0], out.inputs[0])
        sky = [n for n in world.node_tree.nodes if n.type == "BACKGROUND"][1].inputs[0]
        before = tuple(sky.default_value)
        sky.default_value, layer.material_override = (1, 1, 1, 1), ink
        scene.render.resolution_x, scene.render.resolution_y = size
        self._look(eye, direction, self._cloud(), size)
        scene.render.filepath = stem
        bpy.ops.render.render(write_still=True)
        sky.default_value, layer.material_override = before, None

    def _strip(self, stem, eye, direction, size=(640, 480)):
        """rest, up, settle above, down, fold below and settle from the side, one camera for all."""
        import numpy as np
        scene = bpy.context.scene
        scene.render.resolution_x, scene.render.resolution_y = size
        poses = [("rest", {})] + [(n, self.poses[n]) for n in ("up", "settle", "down", "fold", "settle")]
        aside = Vector((-0.9, -0.75, 0.3))
        pts = []
        for _, p in poses:
            self.set_pose(p)
            pts += self._cloud()
        self._look(eye, direction, pts, size)
        parts, front = [], (eye.location.copy(), eye.rotation_euler.copy())
        for i, (name, p) in enumerate(poses):
            self.set_pose(p)
            if i == 5:
                self._look(eye, aside, self._cloud(), size)
            else:
                eye.location, eye.rotation_euler = front
            scene.render.filepath = stem + "." + name + ".png"
            bpy.ops.render.render(write_still=True)
            im = bpy.data.images.load(scene.render.filepath)
            a = np.empty(size[0] * size[1] * 4, np.float32)
            im.pixels.foreach_get(a)
            parts.append(a.reshape(size[1], size[0], 4))
            bpy.data.images.remove(im)
            os.remove(scene.render.filepath)
        whole = np.vstack([np.hstack(parts[3:]), np.hstack(parts[:3])])  # the first row of an image is the lowest
        im = bpy.data.images.new("strip", size[0] * 3, size[1] * 2)
        im.pixels.foreach_set(whole.ravel())
        im.filepath_raw, im.file_format = stem, "PNG"
        im.save()
        self.set_pose({})


def _angles(a):
    x, y, z = (math.radians(v) for v in a)
    return Matrix.Rotation(x, 3, "X") @ Matrix.Rotation(y, 3, "Y") @ Matrix.Rotation(z, 3, "Z")


def inset(outline, d):
    """The outline moved inwards by d, with mitred corners."""
    n = len(outline)
    area = sum(outline[i][0] * outline[(i + 1) % n][1] - outline[(i + 1) % n][0] * outline[i][1] for i in range(n))
    s = 1 if area > 0 else -1
    normals = []
    for i in range(n):
        (ax, ay), (bx, by) = outline[i], outline[(i + 1) % n]
        length = math.hypot(bx - ax, by - ay)
        normals.append((-(by - ay) / length * s, (bx - ax) / length * s))
    result = []
    for i in range(n):
        (ax, ay), (bx, by) = normals[i - 1], normals[i]
        k = d / max(0.35, 1 + ax * bx + ay * by)
        result.append((outline[i][0] + (ax + bx) * k, outline[i][1] + (ay + by) * k))
    return result
