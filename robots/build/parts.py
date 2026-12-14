"""Simple shapes for building robots. Robots face +Y, right is +X, up is +Z."""
import math

import bmesh
import bpy
from mathutils import Euler, Matrix, Vector as V

FPS = 24
DARK, WHITE = "#1b1e25", "#f3f4f6"


def lin(h):
    c = [int(h.lstrip("#")[i:i + 2], 16) / 255 for i in (0, 2, 4)]
    return [x / 12.92 if x <= .04045 else ((x + .055) / 1.055) ** 2.4 for x in c]


class Shape:
    def __init__(self, m, verts, tag):
        self.m, self.verts, self.tag = m, verts, tag

    def measure(self):
        vs = [v.co for v in self.verts]
        self.lo, self.hi = V([min(v[i] for v in vs) for i in range(3)]), V([max(v[i] for v in vs) for i in range(3)])
        self.c = (self.lo + self.hi) / 2


class Robot:
    """Material names: p primary, s secondary, g glow, d dark, w white,
    "#rrggbb" for an extra colour, "*#rrggbb" for an extra glowing colour."""

    def __init__(self, colors):
        self.c = {"p": colors["primary"], "s": colors["secondary"], "g": "*" + colors["glow"], "d": DARK, "w": WHITE}
        self.bm = {}
        self.tag = None  # a design can name the moving part its next shapes belong to
        self.shapes = []  # every shape made: material, vertices, and (after measure) lo, hi, c

    def _bm(self, m):
        col = self.c.get(m, m)
        if col not in self.bm:
            self.bm[col] = bmesh.new()
            self.bm[col].verts.layers.int.new("part")  # adding it later would break self.shapes
        return self.bm[col]

    def _sweep(self, m, rings, cap=True, loop=False):
        bm = self._bm(m)
        rs = [[bm.verts.new(p) for p in r] for r in rings]
        self.shapes.append(Shape(m, [v for r in rs for v in r], self.tag))
        pairs = list(zip(rs, rs[1:])) + ([(rs[-1], rs[0])] if loop else [])
        for a, b in pairs:
            n = max(len(a), len(b))
            for i in range(n):
                q = []
                for v in (a[i % len(a)], a[(i + 1) % len(a)], b[(i + 1) % len(b)], b[i % len(b)]):
                    if v not in q:
                        q.append(v)
                if len(q) > 2:
                    bm.faces.new(q)
        if cap and not loop:
            for r in (rs[0], rs[-1]):
                if len(r) > 2:
                    bm.faces.new(r)

    @staticmethod
    def basis(ax, u=None):
        ax = V(ax).normalized()
        if u is None:
            u = V((0, 0, 1)) if abs(ax.z) < .9 else V((1, 0, 0))
        u = V(u)
        u = (u - ax * u.dot(ax)).normalized()
        return ax, u, ax.cross(u)

    def cyl(self, m, a, b, r, r2=None, n=14):
        """Cylinder from a to b; r2=0 gives a cone."""
        a, b = V(a), V(b)
        r2 = r if r2 is None else r2
        _, u, v = self.basis(b - a)
        ring = lambda c, q: [c] if q < 1e-4 else [c + (u * math.cos(t) + v * math.sin(t)) * q for t in (2 * math.pi * (i + .5) / n for i in range(n))]
        self._sweep(m, [ring(a, r), ring(b, r2)])

    def tube(self, m, pts, r, n=8):
        """Smooth pipe through points; r is a number or one per point."""
        pts = [V(p) for p in pts]
        rs = r if isinstance(r, (list, tuple)) else [r] * len(pts)
        rings, u = [], None
        for i, p in enumerate(pts):
            d = pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]
            _, u, v = self.basis(d, u)
            rings.append([p] if rs[i] < 1e-4 else [p + (u * math.cos(t) + v * math.sin(t)) * rs[i] for t in (2 * math.pi * k / n for k in range(n))])
        self._sweep(m, rings)

    def box(self, m, c, s, rot=(0, 0, 0), bev=None, taper=1):
        """Box with centre c, size s, rotation in degrees. taper scales the top."""
        t = bmesh.new()
        bmesh.ops.create_cube(t, size=1)
        for v in t.verts:
            k = taper if v.co.z > 0 else 1
            v.co = V((v.co.x * s[0] * k, v.co.y * s[1] * k, v.co.z * s[2]))
        b = min(s) * .16 if bev is None else bev
        if b > .03:
            bmesh.ops.bevel(t, geom=t.edges[:], offset=min(b, .22), segments=1, affect="EDGES")
        self._merge(m, t, Matrix.Translation(V(c)) @ Euler([math.radians(x) for x in rot]).to_matrix().to_4x4())

    def _merge(self, m, t, mat):
        bm = self._bm(m)
        vs = {v: bm.verts.new(mat @ v.co) for v in t.verts}
        self.shapes.append(Shape(m, list(vs.values()), self.tag))
        for f in t.faces:
            bm.faces.new([vs[v] for v in f.verts])
        t.free()

    def ball(self, m, c, r, rot=(0, 0, 0), n=14, k=8, half=0):
        """Sphere; r may be (x, y, z). half=1 keeps the top, half=-1 the bottom."""
        r = V(r) if isinstance(r, (tuple, list)) else V((r, r, r))
        if max(r) < .3:
            n, k = 8, 5
        e, c = Euler([math.radians(x) for x in rot]).to_matrix(), V(c)
        lo, hi = (0 if half == 1 else -90), (0 if half == -1 else 90)
        k = max(3, k // 2) if half else k
        rings = []
        for i in range(k + 1):
            a = math.radians(lo + (hi - lo) * i / k)
            q = math.cos(a)
            rings.append([c + e @ V((0, 0, math.sin(a) * r.z))] if q < 1e-4 else
                         [c + e @ V((math.cos(t) * q * r.x, math.sin(t) * q * r.y, math.sin(a) * r.z)) for t in (2 * math.pi * j / n for j in range(n))])
        self._sweep(m, rings)

    def ring(self, m, c, R, r, ax=(0, 0, 1), n=20, k=6, arc=360, u=None):
        """Torus round axis ax. With arc < 360 it starts at direction u."""
        ax, u, v = self.basis(ax, u)
        c, full = V(c), arc >= 360
        out = []
        for i in range(n if full else n + 1):
            t = math.radians(arc * i / n)
            d = u * math.cos(t) + v * math.sin(t)
            out.append([c + d * R + (d * math.cos(q) + ax * math.sin(q)) * r for q in (2 * math.pi * j / k for j in range(k))])
        self._sweep(m, out, loop=full)

    def slab(self, m, pts, th):
        """Flat polygon with thickness."""
        pts = [V(p) for p in pts]
        nrm = (pts[1] - pts[0]).cross(pts[2] - pts[0]).normalized() * th / 2
        self._sweep(m, [[p - nrm for p in pts], [p + nrm for p in pts]])

    def gem(self, m, c, r, h, ax=(0, 0, 1), n=4):
        c, a = V(c), V(ax).normalized() * h / 2
        self.cyl(m, c, c + a, r, 0, n)
        self.cyl(m, c, c - a, r, 0, n)

    def eye(self, c, r, d=(0, 1, 0), pupil=True, sq=1):
        d = V(d).normalized()
        self.ball("g", c, (r, r, r * sq))
        if pupil:
            self.ball("d", V(c) + d * r * .72, r * .46)

    def key(self, m, c, w, up=(0, 0, 1), side=(1, 0, 0)):
        """Winding key standing on point c."""
        c, up, side = V(c), V(up).normalized(), V(side).normalized()
        self.cyl(m, c, c + up * w * .5, w * .09, n=8)
        for s in (-1, 1):
            self.ring(m, c + up * w * .62 + side * s * w * .27, w * .22, w * .075, up.cross(side), n=12, k=5)

    def star(self, m, c, r, rays, inner=.5, seed=0):
        """Ball with cone rays spread evenly round it."""
        c = V(c)
        self.ball(m, c, r * inner, n=14, k=8)
        for i in range(rays):
            z = 1 - 2 * (i + .5) / rays
            t = i * 2.39996 + seed
            d = V((math.cos(t) * math.sqrt(1 - z * z), math.sin(t) * math.sqrt(1 - z * z), z))
            self.cyl(m, c + d * r * inner * .85, c + d * r, r * inner * .3, 0, 6)

    def bounds(self):
        vs = [v.co for b in self.bm.values() for v in b.verts]
        return V([min(v[i] for v in vs) for i in range(3)]), V([max(v[i] for v in vs) for i in range(3)])

    def finish(self, name, height, limit=11, motion=None):
        """Stand on the ground, centre, fit the size, and make Blender objects.
        With a motion, every moving part gets its own joint and is animated."""
        for s in self.shapes:
            s.measure()
        lo, hi = self.bounds()
        k0 = min(height / (hi.z - lo.z), limit / max(hi.x - lo.x, hi.y - lo.y))
        self.height = hi.z - lo.z
        # 180 degree turn: robots are authored facing +Y, Blender's front is -Y
        mat = Matrix.Rotation(math.pi, 4, "Z") @ Matrix.Scale(k0, 4) @ Matrix.Translation(-V(((lo.x + hi.x) / 2, (lo.y + hi.y) / 2, lo.z)))
        self.mat = mat
        root = bpy.data.objects.new(name, None)
        bpy.context.scene.collection.objects.link(root)
        joints = self._joints(root, motion, mat) if motion else []
        names = {"@skin": "Skin", **{self.c[k]: n for k, n in (("p", "Primary"), ("s", "Secondary"), ("g", "Glow"), ("d", "Dark"), ("w", "White"))}}
        tris = 0
        for i, (col, bm) in enumerate(self.bm.items()):
            bm.transform(mat)
            if not getattr(self, "living", False): bmesh.ops.recalc_face_normals(bm, faces=bm.faces)  # plates are open behind: their faces are right already
            tris += sum(len(f.verts) - 2 for f in bm.faces)
            part = names.get(col, f"Extra{i}")
            mt = self._material(f"{name}_{part}", col)
            if motion is None:
                self._object(f"{name}_{part}", bm, mt, root)
                bm.free()
                continue
            owner = bm.verts.layers.int["part"]
            for s in self.shapes:
                if self.c.get(s.m, s.m) == col:
                    for v in s.verts:
                        v[owner] = s.part
            for k, joint in enumerate(joints):
                piece = bm.copy()
                layer = piece.verts.layers.int["part"]
                bmesh.ops.delete(piece, geom=[v for v in piece.verts if v[layer] != k], context="VERTS")
                if piece.verts:
                    piece.transform(Matrix.Translation(-joint.location))
                    self._object(f"{name}_{joint['part']}_{part}", piece, mt, joint)
                piece.free()
            bm.free()
        return root, tris, (hi - lo) * k0

    def _material(self, name, col):
        if col == "@skin":  # a sculpted robot (sculpt.py): one texture for everything that is not a light
            from sculpt import skin_material
            return skin_material(name, self.pictures)
        glow, h = col.startswith("*"), col.lstrip("*")
        mt = bpy.data.materials.new(name)
        mt.use_nodes = True
        b = mt.node_tree.nodes["Principled BSDF"]
        b.inputs["Base Color"].default_value = (*lin(h), 1)
        b.inputs["Roughness"].default_value = .45
        b.inputs["Metallic"].default_value = .15
        if glow:
            b.inputs["Emission Color"].default_value = (*lin(h), 1)
            b.inputs["Emission Strength"].default_value = 1.1
        return mt

    def _object(self, name, bm, mt, parent):
        if bm.loops.layers.uv: bmesh.ops.triangulate(bm, faces=[f for f in bm.faces if len(f.verts) > 3])  # tangents, which bumps need, exist only for triangles
        for f in bm.faces:
            f.smooth = True
        me = bpy.data.meshes.new(name)
        bm.to_mesh(me)
        if not me.uv_layers: me.set_sharp_from_angle(angle=math.radians(38))  # a baked texture has its edges in the picture
        me.materials.append(mt)
        o = bpy.data.objects.new(name, me)
        o.parent = parent
        bpy.context.scene.collection.objects.link(o)

    def _joints(self, root, motion, mat):
        parts = list(motion.parts.items())
        number = {n: i for i, (n, _) in enumerate(parts)}
        motion.assign(self.shapes)
        for s in self.shapes:
            s.part = number[s.part]
        frames = round(motion.secs * FPS)
        turn, joints = mat.to_3x3().normalized().to_4x4(), []
        scale = mat.to_scale().x

        for name, (_, _, pivot, _) in parts:
            o = bpy.data.objects.new(f"{root.name}_{name}", None)
            o["part"] = name
            o.parent, o.rotation_mode = root, "QUATERNION"
            bpy.context.scene.collection.objects.link(o)
            o.location = mat @ pivot
            last = None
            for f in range(frames + 1):
                w = motion.world(name, f / frames)
                q = (turn @ w.to_3x3().to_4x4() @ turn.inverted()).to_quaternion()
                if last:
                    q.make_compatible(last)
                last = q
                o.rotation_quaternion, o.location = q, mat @ (w @ pivot)
                o.keyframe_insert("rotation_quaternion", frame=f)
                o.keyframe_insert("location", frame=f)
            start, end = motion.world(name, 0), motion.world(name, 1)
            if max(abs(a - b) for x, y in zip(start, end) for a, b in zip(x, y)) > .01 and name not in ("tread_low", "tread_top") and name not in getattr(motion, "restart", ()):
                raise ValueError(f"{name} does not loop")
            o.rotation_quaternion, o.location = (1, 0, 0, 0), mat @ pivot
            joints.append(o)
        return joints
