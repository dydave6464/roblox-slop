"""blender -b --factory-startup --python robots/build/mutation.py -- OUT stills|film storm|freeze|dark|gold|meteor ...

What an event does to a robot (chosen by the user): it gets its skin, things grow on it, it wears a
crown, it gets bigger with every tier, and it has the Aura: glowing edge, mist, sparks, flames."""
import json
import pathlib
import sys
from math import cos, pi, radians, sin
from random import Random

import bmesh
import bpy
from mathutils import Euler, Matrix, Vector as V

ROOT = pathlib.Path(__file__).resolve().parents[2]
sys.path[:0] = [str(ROOT / "robots/build"), str(ROOT / "cores/build")]
import build as rb
import designs
import motion
from parts import FPS, Robot, lin

X, Y, Z = V((1, 0, 0)), V((0, 1, 0)), V((0, 0, 1))
LR = (-1, 1)
ROSTER = {r["id"]: r for r in json.loads((ROOT / "robots/robots.json").read_text())}
SHOWN = {"storm": "springhopper", "freeze": "snipsnap", "dark": "bobbert", "gold": "kettlebop", "meteor": "prickleplug"}
SKIN = {"storm": ("#3d4f8f", "#ffcf2e", "#fff3a0"), "freeze": ("#a9e2ff", "#5fb2e6", "#d9fbff"), "dark": ("#15111f", "#ff3df0", "#2affd5"),
        "gold": ("#ffc21a", "#d08a10", "#fff2a6"), "meteor": ("#4a3734", "#2a1f20", "#ff8a24")}


def stage(size):
    cam = rb.studio(); sc = bpy.context.scene
    sc.render.resolution_x, sc.render.resolution_y = size; sc.render.film_transparent = False
    n = sc.world.node_tree.nodes["Background"]; n.inputs[0].default_value = (.20, .27, .42, 1); n.inputs[1].default_value = .8
    tree = bpy.data.node_groups.new("Glow", "CompositorNodeTree"); sc.compositing_node_group = tree
    tree.interface.new_socket("Image", in_out="OUTPUT", socket_type="NodeSocketColor")
    a, g, b = tree.nodes.new("CompositorNodeRLayers"), tree.nodes.new("CompositorNodeGlare"), tree.nodes.new("NodeGroupOutput")
    for k, v in (("Type", "Bloom"), ("Threshold", 1.1), ("Strength", .3), ("Size", .45), ("Smoothness", .3)):
        if k in g.inputs: g.inputs[k].default_value = v
    tree.links.new(a.outputs["Image"], g.inputs["Image"]); tree.links.new(g.outputs[0], b.inputs[0])
    bpy.ops.mesh.primitive_plane_add(size=200); f = bpy.context.object; mt = bpy.data.materials.new("Floor"); mt.use_nodes = True
    mt.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (.30, .36, .47, 1); mt.node_tree.nodes["Principled BSDF"].inputs["Roughness"].default_value = .95; f.data.materials.append(mt)
    return cam


# ------------------------------------------------------------ materials the game has too
def skin(mt, event, dark, mix=1):
    nt = mt.node_tree; b = nt.nodes["Principled BSDF"]; main, trim, _ = SKIN[event]
    old = V(b.inputs["Base Color"].default_value[:3]); col = V(lin(trim if dark else main)); col = old.lerp(col, mix)
    b.inputs["Base Color"].default_value = (*col, 1)
    if mix < .7: return
    if event == "gold":
        b.inputs["Metallic"].default_value, b.inputs["Roughness"].default_value = .55, .22
        b.inputs["Emission Color"].default_value, b.inputs["Emission Strength"].default_value = (*col, 1), .12
    elif event == "storm":
        b.inputs["Metallic"].default_value, b.inputs["Roughness"].default_value = (.1, .5) if dark else (.6, .32)
    elif event == "dark":
        b.inputs["Roughness"].default_value = .25
        if dark: b.inputs["Emission Color"].default_value, b.inputs["Emission Strength"].default_value = (*col, 1), 1.1
    else:  # ice with white frost, or stone with lava in its cracks
        c = nt.nodes.new("ShaderNodeTexCoord"); r = nt.nodes.new("ShaderNodeValToRGB")
        t = nt.nodes.new("ShaderNodeTexNoise" if event == "freeze" else "ShaderNodeTexVoronoi"); nt.links.new(c.outputs["Object"], t.inputs["Vector"])
        e = r.color_ramp.elements
        if event == "freeze":
            t.inputs["Scale"].default_value = 2.2; e[0].position, e[1].position = .42, .62
            e[0].color, e[1].color = (*col, 1), (.86, .97, 1, 1); nt.links.new(t.outputs[0], r.inputs[0]); nt.links.new(r.outputs[0], b.inputs["Base Color"]); b.inputs["Roughness"].default_value = .12
        else:
            t.feature = "DISTANCE_TO_EDGE"; t.inputs["Scale"].default_value = 2.1; e[0].position, e[1].position = .03, .075
            e[0].color, e[1].color = (1, .22, .02, 1), (0, 0, 0, 1); nt.links.new(t.outputs["Distance"], r.inputs[0]); nt.links.new(r.outputs[0], b.inputs["Emission Color"]); b.inputs["Emission Strength"].default_value = 2.4; b.inputs["Roughness"].default_value = .9


def recolour(root, event, how):
    """how: "all", "trim" (only the darker, smaller parts) or a number for a light tint."""
    area = {}
    for o in root.children_recursive:
        if o.type == "MESH": area[o.data.materials[0]] = area.get(o.data.materials[0], 0) + sum(p.area for p in o.data.polygons)
    plain = [m for m in area if m.node_tree.nodes["Principled BSDF"].inputs["Emission Strength"].default_value == 0]
    biggest = max(plain, key=area.get)
    for m in area:
        b = m.node_tree.nodes["Principled BSDF"]
        if m not in plain:
            if how != "none": b.inputs["Emission Color"].default_value = b.inputs["Base Color"].default_value = (*lin(SKIN[event][2]), 1)
            continue
        c = b.inputs["Base Color"].default_value; bright = max(c[:3])
        if bright < .03 and event != "gold": continue  # eyes and tyres
        if bright < .03: continue
        if how == "all": skin(m, event, m is not biggest if event == "dark" else bright < .12 or area[m] < area[biggest] * (.45 if event == "storm" else .25))
        elif how == "trim" and m is not biggest: skin(m, event, event in ("storm", "dark"))
        elif isinstance(how, float): skin(m, event, False, how)


# ------------------------------------------------------------ things that grow on it
def turned(r, d): return r.basis(d)


def grow(g, event, p, d, q, seed):
    rnd = Random(seed); _, u, v = g.basis(d); lean = (d + u * rnd.uniform(-.35, .35) + v * rnd.uniform(-.35, .35)).normalized()
    if event == "freeze":
        for k in range(3):
            e = (lean + (u * cos(k * 2.1) + v * sin(k * 2.1)) * (.55 if k else 0)).normalized(); h = q * (1.5 if k == 0 else .85); w = q * (.26 if k == 0 else .17)
            a = p - d * q * .1; col = ("#7fcfff", "#d4f4ff", "*#9af0ff")[k]; g.cyl(col, a, a + e * h * .62, w * .85, w, 6); g.cyl(col, a + e * h * .62, a + e * h, w, 0, 6)
    elif event == "gold":
        for k in range(3):
            c = p + (u * cos(k * 2.1 + seed) + v * sin(k * 2.1 + seed)) * q * .42 + d * q * (.02 + .09 * k); ax = (d + u * rnd.uniform(-.5, .5) + v * rnd.uniform(-.5, .5)).normalized()
            g.cyl("#f5b51c", c - ax * .05 * q, c + ax * .09 * q, q * .42, n=12); g.cyl("*#ffe27a", c + ax * .09 * q, c + ax * .12 * q, q * .28, n=10)
        if seed % 2: g.gem(("*#ff4d6d", "*#4dd2ff", "*#7dff8a")[seed % 3], p + d * q * .4, q * .26, q * .7, lean, 6)
    elif event == "meteor":
        g.ball("*#ff7a1f", p, q * .46, n=8, k=5)
        for k in range(5):
            e = (d * .8 + (u * cos(k * 1.257) + v * sin(k * 1.257))).normalized(); c = p + e * q * .42
            g.slab(("#3d2d2a", "#2a1f20")[k % 2], [c + V((rnd.uniform(-1, 1), rnd.uniform(-1, 1), rnd.uniform(-1, 1))) * .05 * q + (turned(g, e)[1] * cos(i * 1.257) + turned(g, e)[2] * sin(i * 1.257)) * q * .34 for i in range(5)], q * .2)
        g.cyl("#3d2d2a", p + d * q * .3, p + lean * q * 1.05, q * .24, .02, 5)
    elif event == "storm":
        g.cyl("#26304f", p - d * q * .1, p + d * q * .14, q * .34, q * .28, 10); g.cyl("#26304f", p, p + d * q * .95, q * .1, n=6)
        for k in range(3): g.ring("#c98245", p + d * q * (.28 + k * .2), q * (.22 - k * .02), q * .065, d, n=10, k=4)
        g.ball("*#ffe94a", p + d * q * 1.08, q * .19, n=9, k=6)
    else:
        g.slab("#14101f", [p + d * .04 + (u * cos(k * pi / 3) + v * sin(k * pi / 3)) * q * .6 for k in range(6)], q * .16)
        pts = [p + d * q * .13 + (u * cos(k * pi / 3) + v * sin(k * pi / 3)) * q * .52 for k in range(7)]; col = ("*#2affd5", "*#ff3df0")[seed % 2]
        g.tube(col, pts, q * .05, 4); g.cyl(col, p + d * q * .1, p + d * q * .16, q * .16, n=6)
        for k in (0, 2, 4): g.cyl(col, p + d * q * .12, pts[k], q * .03, n=4)


def headpiece(g, event, top, w):
    """Sits on the highest point. w: half the width of the head."""
    at = lambda a, q, z: top + V((cos(radians(a)) * q, sin(radians(a)) * q, z))
    if event == "gold":
        g.ring("#d08a10", top + Z * .05, w, w * .13, n=20, k=5); g.cyl("#ffc21a", top, top + Z * w * .4, w * 1.0, w * 1.08, 20)
        for i in range(7):
            a = 360 / 7 * i; b = at(a, w, w * .35); e = at(a + 90, 1, 0) - top; t = at(a, w * 1.22, w * 1.25); g.slab("#ffc21a", [b - e * w * .42, b + e * w * .42, t], w * .14); g.ball("*#ffe27a", t + Z * w * .08, w * .14, n=8, k=5)
            g.gem(("*#ff4d6d", "*#4dd2ff", "*#7dff8a")[i % 3], at(a + 25, w * 1.1, w * .2), w * .15, w * .34, Z, 4)
    elif event == "freeze":
        g.ring("#d4f4ff", top + Z * .05, w, w * .18, n=18, k=5)
        for i in range(9):
            a = 40 * i; h = w * (1.9 if i % 2 == 0 else 1.15); b = at(a, w * .95, 0); t = at(a, w * 1.25, h); m = b.lerp(t, .6); col = ("#8fd8ff", "*#b5f4ff", "#d4f4ff")[i % 3]; g.cyl(col, b, m, w * .16, w * .2, 6); g.cyl(col, m, t, w * .2, 0, 6)
    elif event == "storm":
        g.ring("#26304f", top + Z * .05, w * .9, w * .16, n=18, k=5)
        ends = []
        for s in LR:
            b, t = top + X * s * w * .75, top + X * s * w * 1.25 + Z * w * 1.5; g.cyl("#26304f", b, t, w * .11, w * .08, 8)
            for k in range(4): g.ring("#c98245", b.lerp(t, .25 + k * .17), w * (.24 - k * .02), w * .065, (t - b), n=10, k=4)
            g.ball("*#ffe94a", t, w * .26, n=10, k=7); ends.append(t)
        rnd = Random(3); pts = [ends[0].lerp(ends[1], i / 7) + V((0, rnd.uniform(-.2, .2), rnd.uniform(-.3, .3) + .15)) * w * (0 < i < 7) for i in range(8)]
        for p, q in zip(pts, pts[1:]): g.cyl("*#fff6b0", p, q, w * .06, n=4)
    elif event == "dark":
        for s in LR:
            pts = [top + X * s * w * .6, top + X * s * w * 1.25 + Z * w * .55, top + X * s * w * 1.15 + Z * w * 1.35, top + X * s * w * .8 + Z * w * 1.85]; g.tube("#14101f", pts, [w * .26, w * .22, w * .14, .02], 8)
            for i in (0, 1, 2): g.ring(("*#2affd5", "*#ff3df0")[i % 2], pts[i].lerp(pts[i + 1], .5), w * (.27 - .06 * i), w * .05, pts[i + 1] - pts[i], n=12, k=4)
        g.ring("*#ff3df0", top + Z * w * 1.1, w * 1.0, w * .07, (0, .35, 1), n=26, k=5); g.ring("*#2affd5", top + Z * w * 1.1, w * .8, w * .045, (0, .35, 1), n=26, k=5)
    else:
        for i in range(5):
            p = top + Y * w * (-.9 + i * .45) - Z * w * .1 * abs(i - 2); h = w * (1.7 - .3 * abs(i - 2))
            for col, k in (("*#ff4a12", 1), ("*#ff9a2a", .68), ("*#fff0a0", .36)): g.tube(col, [p, p + Z * h * .3 * k, p + Z * h * .65 * k + Y * .08, p + Z * h * k + Y * .3 * w], [w * .16 * k, w * .3 * k, w * .16 * k, 0], 7)
        for s in LR:
            pts = [top + X * s * w * .6, top + X * s * w * 1.3 + Z * w * .3, top + X * s * w * 1.45 + Z * w * 1.1]; g.tube("#2a1f20", pts, [w * .3, w * .24, .02], 7); g.ring("*#ff7a1f", pts[0].lerp(pts[1], .6), w * .28, w * .05, pts[1] - pts[0], n=10, k=4)


def attach(g, joint, name):
    for i, (col, bm) in enumerate(g.bm.items()):
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces); bm.transform(Matrix.Translation(-joint.matrix_world.translation)); g._object(f"{name}_{i}", bm, g._material(f"{name}_{i}", col), joint); bm.free()


SIZES = (1, 1.2, 1.4, 1.6)  # how much bigger the robot is, for each tier
LOOKS = (("trim", 3, 0, 1.0), ("all", 6, 0, 1.15), ("all", 10, 1, 1.3), ("all", 15, 1, 1.4))  # colours, growths, crown, size of the growths


def robot_points(root):
    """Every corner of the robot and the way it faces, for each joint; and the joint of its body."""
    joints = {}
    for o in root.children_recursive:
        if o.type == "MESH" and o.parent is not root:
            joints.setdefault(o.parent, []).append(o)
    points = {j: [(o.matrix_world @ v.co, v.normal.copy()) for o in os for v in o.data.vertices] for j, os in joints.items()}
    spread = lambda ps: [max(p[0][i] for p in ps) - min(p[0][i] for p in ps) for i in range(3)]
    body = max(points, key=lambda j: spread(points[j])[0] * spread(points[j])[1] * spread(points[j])[2])
    if body["part"] in ("head", "tail") or body["part"].startswith("orbit"):  # big, but nothing should grow there
        body = next((j for j in points if j["part"] == "body"), body)
    return points, body


def growth_spots(joints, body, count, crown):
    """Where things grow on the body: far apart, never in front of the face, and with room for a crown."""
    points = joints[body]; head = next((joints[j] for j in joints if j["part"] == "head" and j is not body), None)
    if head:  # nothing against its head, or on its chest right in front of it
        lo, hi = V([min(p[0][i] for p in head) for i in range(3)]), V([max(p[0][i] for p in head) for i in range(3)]); mid = (lo.y + hi.y) / 2
        free = [p for p in points if not (all(lo[i] - .35 < p[0][i] < hi[i] + .35 for i in range(3)) or (p[0].y < mid + .3 and p[0].z > lo.z - .4))]
        points = free if len(free) > 40 else points
    tall = max(p[0].z for p in points); hard = [p for p in points if p[1].z > -.1 and .9 < p[0].z < tall * (.82 if crown else 1)] or points
    face, xs = min(p[0].y for p in hard), [p[0].x for p in hard]; deep = max(p[0].y for p in hard) - face; mid_x, wide_x = (max(xs) + min(xs)) / 2, max(xs) - min(xs)
    ps = [p for p in hard if p[0].y > face + deep * .25 and not (p[0].y < face + deep * .6 and abs(p[0].x - mid_x) < wide_x * .34 and p[0].z > tall * .3)] or hard
    chosen = [max(ps, key=lambda p: p[0].z * .5 + p[0].y)]
    while len(chosen) < count: chosen.append(max(ps, key=lambda p: min((p[0] - c[0]).length for c in chosen)))
    return chosen


def growth_size(i): return .95 if i % 3 == 0 else .68


def body_size(points):
    """Smaller growths on a small body, so the robot stays visible: 1 for a normal body, at least .4."""
    sides = [max(p[0][i] for p in points) - min(p[0][i] for p in points) for i in range(3)]
    return max(.4, min(1, (sides[0] * sides[1] * sides[2]) ** (1 / 3) / 2.2))


def crown_spot(points, body):
    """The joint a crown sits on, its middle and half its width."""
    j = next((j for j in points if j["part"] == "head"), body); ps = [p[0] for p in points[j]]
    cx, cy = sum(p.x for p in ps) / len(ps), sum(p.y for p in ps) / len(ps); wide = min(max(p.x for p in ps) - min(p.x for p in ps), max(p.y for p in ps) - min(p.y for p in ps))
    w = max(.45, min(.85, wide * .36)); over = [p for p in ps if (p.x - cx) ** 2 + (p.y - cy) ** 2 < (w * 1.1) ** 2] or ps
    heights = sorted(p.z for p in over)  # not on the tips of a few feathers
    wide_at = [p.z for p in over if (p.x - cx) ** 2 + (p.y - cy) ** 2 > (w * .36) ** 2]  # round a thin tip, not on top of it
    return j, V((cx, cy, min(max(wide_at or [p.z for p in over]), heights[int(len(heights) * .8)] + .25) - .06)), w


def mutate(event, tier, at, rid=None):
    info = ROSTER[rid or SHOWN[event]]; r = Robot(info["colors"]); getattr(designs, info["id"])(r); m = getattr(motion, info["id"])(r)
    root, _, size = r.finish(f"{event}{tier}", 4.2, limit=5.6, motion=m); bpy.context.view_layer.update()
    points, body = robot_points(root); colours, count, crown, big = LOOKS[tier - 1]
    recolour(root, event, colours)
    g = Robot(info["colors"])
    for i, (p, n) in enumerate(growth_spots(points, body, count, crown)): grow(g, event, p, n.normalized(), growth_size(i) * big * body_size(points[body]), i)
    attach(g, body, f"g{event}{tier}")
    if crown:
        j, mid, w = crown_spot(points, body); g = Robot(info["colors"]); headpiece(g, event, mid, w); attach(g, j, f"h{event}{tier}")
    root.location, root.rotation_euler = at, Euler((0, 0, radians(-24)))
    return round(m.secs * FPS), root


def repeat(root):
    for o in root.children_recursive:
        a = o.animation_data and o.animation_data.action
        if a:
            for c in (a.fcurves if hasattr(a, "fcurves") else [c for l in a.layers for s in l.strips for b in s.channelbags for c in b.fcurves]): c.modifiers.new("CYCLES")


# ------------------------------------------------------------ the Aura
LONG = 96  # frames of the aura before it repeats
GLOW = {"storm": ("#ffe94a", "#59c8ff"), "freeze": ("#7fe6ff", "#e8fcff"), "dark": ("#2affd5", "#ff3df0"), "gold": ("#ffd23a", "#fff6c0"), "meteor": ("#ff6a1a", "#ffc04a")}


def light_mat(col, strength=2.2, clear=0.0, edge=False, soft=False):
    mt = bpy.data.materials.new("fx"); mt.use_nodes = True; nt = mt.node_tree; nt.nodes.clear()
    e, t, m, o = nt.nodes.new("ShaderNodeEmission"), nt.nodes.new("ShaderNodeBsdfTransparent"), nt.nodes.new("ShaderNodeMixShader"), nt.nodes.new("ShaderNodeOutputMaterial")
    e.inputs[0].default_value, e.inputs[1].default_value = (*lin(col), 1), strength; m.inputs[0].default_value = 1 - clear
    if edge:  # only the rim shines, so the robot stays visible
        w, p = nt.nodes.new("ShaderNodeLayerWeight"), nt.nodes.new("ShaderNodeMath"); w.inputs[0].default_value = .35; p.operation = "MULTIPLY"; p.inputs[1].default_value = 1 - clear
        nt.links.new(w.outputs["Facing"], p.inputs[0]); nt.links.new(p.outputs[0], m.inputs[0])
    if soft:  # a cloud: thick in the middle, nothing at its rim
        w, i, q = nt.nodes.new("ShaderNodeLayerWeight"), nt.nodes.new("ShaderNodeMath"), nt.nodes.new("ShaderNodeMath"); w.inputs[0].default_value = .5; i.operation, q.operation = "SUBTRACT", "MULTIPLY"; i.inputs[0].default_value = 1; i.use_clamp = True
        pw = nt.nodes.new("ShaderNodeMath"); pw.operation = "POWER"; pw.inputs[1].default_value = 2.2; nt.links.new(w.outputs["Facing"], i.inputs[1]); nt.links.new(i.outputs[0], pw.inputs[0]); nt.links.new(pw.outputs[0], q.inputs[0]); q.inputs[1].default_value = (1 - clear) * 2.2; nt.links.new(q.outputs[0], m.inputs[0])
    nt.links.new(t.outputs[0], m.inputs[1]); nt.links.new(e.outputs[0], m.inputs[2]); nt.links.new(m.outputs[0], o.inputs[0]); mt.surface_render_method = "BLENDED"
    return mt


def mesh(make, name="fx"):
    g = Robot({"primary": "#ffffff", "secondary": "#ffffff", "glow": "#ffffff"}); make(g); bm = list(g.bm.values())[0]; me = bpy.data.meshes.new(name); bm.to_mesh(me); bm.free(); return me


def thing(me, mt, root):
    o = bpy.data.objects.new("fx", me); o.parent = root; me.materials.clear(); me.materials.append(mt); bpy.context.scene.collection.objects.link(o); o.visible_shadow = False; return o


def fly(me, mt, root, n, secs, where, seed=0, step=2):
    """n copies that each run along where(i, u) -> place, size, turn, with u from 0 to 1, over and over."""
    period = LONG // max(1, round(LONG / 24 / secs))
    for i in range(n):
        o = thing(me, mt, root); o.rotation_mode = "XYZ"; ph = Random(i * 97 + int(seed * 10)).random() if n > 4 else (i / n + seed) % 1
        for f in range(0, LONG + step, step):
            p, s, t = where(i, (f / period + ph) % 1); o.location, o.rotation_euler = p, t
            o.scale = s if isinstance(s, (tuple, V)) else (s, s, s)
            for c in ("location", "scale", "rotation_euler"): o.keyframe_insert(c, frame=f)
        a = o.animation_data.action
        for c in [c for l in a.layers for st in l.strips for b in st.channelbags for c in b.fcurves]:
            for k in c.keyframe_points: k.interpolation = "LINEAR"


STAR = lambda g: [g.gem("w", (0, 0, 0), .16, 1.0, Z, 4), g.gem("w", (0, 0, 0), .16, 1.0, X, 4)]
FLAKE = lambda g: [g.cyl("w", V((cos(a), 0, sin(a))) * -.5, V((cos(a), 0, sin(a))) * .5, .06, n=4) for a in (0, pi / 3, 2 * pi / 3)]
SQUARE = lambda g: g.box("w", (0, 0, 0), (.6, .1, .6), bev=0)
COIN = lambda g: g.cyl("w", (0, -.07, 0), (0, .07, 0), .5, n=12)
PUFF = lambda g: g.ball("w", (0, 0, 0), .5, n=20, k=12)
FLAME = lambda g: g.tube("w", [(0, 0, 0), (0, 0, .25), (.04, 0, .62), (0, 0, 1)], [.14, .26, .13, 0], 7)
PART = {"storm": STAR, "freeze": FLAKE, "dark": SQUARE, "gold": STAR, "meteor": PUFF}
SIZE = {"storm": .24, "freeze": .34, "dark": .26, "gold": .34, "meteor": .13}


def bolts(root, event, n, ends, th=.05, seed=0):
    """Lightning that flows: chains of small pieces that wander round the robot and never jump."""
    mt = [light_mat(c, 3) for c in GLOW[event]]; N = 7; me = mesh(lambda g: g.cyl("w", (0, 0, -.55), (0, 0, .55), 1, n=6))
    for k in range(n * 2):
        rnd = Random(seed * 100 + k); a, b = ends(rnd); zig = [(rnd.uniform(0, 6.28), rnd.uniform(.12, .24)) for _ in range(N + 1)]; turns = 1 if k % 2 else -1
        def at(i, t):
            u = i / N; p = a.lerp(b, u); g = 2 * pi * (turns * t + k / (n * 2)); p = V((p.x * cos(g) - p.y * sin(g), p.x * sin(g) + p.y * cos(g), p.z + .15 * sin(2 * pi * (2 * t + u))))
            if 0 < i < N: z, q = zig[i]; w = z * .3 + .8 * sin(2 * pi * (3 * t - u) + z); p += V((cos(w + g), sin(w + g), .4 * sin(w))) * q * (1 if i % 2 else -1)
            return p
        for i in range(N):
            o = thing(me.copy(), mt[(k + i) % 2], root); o.rotation_mode = "QUATERNION"; last = None
            for f in range(0, LONG + 2, 2):
                p, q = at(i, f / LONG), at(i + 1, f / LONG); d = q - p; r = d.to_track_quat("Z", "Y")
                if last: r.make_compatible(last)
                last = r; o.location, o.rotation_quaternion, o.scale = (p + q) / 2, r, (th * (1.1 - .08 * i), th * (1.1 - .08 * i), d.length)
                for c in ("location", "rotation_quaternion", "scale"): o.keyframe_insert(c, frame=f)
            for c in [c for l in o.animation_data.action.layers for st in l.strips for b_ in st.channelbags for c in b_.fcurves]:
                for h in c.keyframe_points: h.interpolation = "LINEAR"


def body_objects(root): return [o for o in root.children_recursive if o.type == "MESH" and not o.name.startswith("fx")]


def rim(root, event, thick=.07, strength=1.7):
    """A thin glowing shell round the whole robot."""
    mt = light_mat(GLOW[event][0], strength, .5 if event == "storm" else .35, True)
    for o in body_objects(root):
        me = o.data.copy(); bm = bmesh.new(); bm.from_mesh(me); bm.normal_update()
        for v in bm.verts: v.co += v.normal * thick
        bm.to_mesh(me); bm.free(); c = bpy.data.objects.new("fxrim", me); me.materials.clear(); me.materials.append(mt); c.parent = o.parent; bpy.context.scene.collection.objects.link(c); c.visible_shadow = False


def lamp(root, event, z=1.2, power=260):
    l = bpy.data.lights.new("fx", "POINT"); l.color, l.energy, l.shadow_soft_size = lin(GLOW[event][0]), power, 1; o = bpy.data.objects.new("fx", l); o.parent = root; o.location = (0, -.4, z * .6); bpy.context.scene.collection.objects.link(o)


def puffs(root, event, n, where, secs=2, clear=.86):
    fly(mesh(PUFF), light_mat(GLOW[event][1] if event != "dark" else "#7a3dff", 1.0, .94 if event == "meteor" else clear, soft=True), root, n, secs, where)


def aura(root, event, t=4):
    if t >= 1: rim(root, event, .03 + .012 * t)
    lamp(root, event, power=60 * t); a, b = (light_mat(c, 2.6) for c in GLOW[event]); fall = event in ("freeze", "gold")
    def up(i, u):
        g = radians(i * 137.5 + 60 * u); q = 1.9 + .55 * sin(i * 2.3); z = 4.9 * (1 - u if fall else u) + .1
        return V((cos(g) * q, sin(g) * q * .8, z)), SIZE[event] * (1 + .5 * (i % 3) / 2) * sin(pi * u) ** .6 + .001, (u * 5 + i, u * 4, i)
    fly(mesh(PART[event]), a, root, round(7 * t), 2.2, up); fly(mesh(PART[event]), b, root, round(4 * t), 1.7, lambda i, u: up(i + 40, u), 3)
    puffs(root, event, round(2 * t), lambda i, u: (V((cos(i * .9) * 1.4, sin(i * .9) * 1.1, 4.4 * u + .2)), (1.3 + 1.3 * u) * sin(pi * u) + .001, (0, 0, 0)))
    if event == "storm": bolts(root, event, 2, lambda r: (V((r.uniform(-1.7, 1.7), r.uniform(-1.3, .5), r.uniform(.4, 1.6))), V((r.uniform(-1.7, 1.7), r.uniform(-1.3, .5), r.uniform(2.4, 4.4)))))
    if event == "meteor" and t > 2: flames(root, 9, 1.7, 1.2 if t > 3 else .8)


def flames(root, n, R, h, cols=("#ff4a12", "#ff9a2a", "#fff0a0"), clear=.35):
    for col, k, s in zip(cols, (1, .68, .36), (2.0, 2.6, 3)):
        fly(mesh(FLAME), light_mat(col, s, clear), root, n, 4 / 5, lambda i, u: (V((cos(2 * pi * i / n) * R, sin(2 * pi * i / n) * R * .85 - .08 * (1 - k), 0)), (h * .8 * k, h * .8 * k, h * k * (.75 + .45 * sin(2 * pi * u) + .25 * (i % 3))), (0, .12 * sin(2 * pi * u), i)), step=4)


def main():
    out, what, *want = sys.argv[sys.argv.index("--") + 1:]; out = pathlib.Path(out)
    for event in want or SHOWN:
        bpy.ops.wm.read_factory_settings(use_empty=True); sc = bpy.context.scene; cam = stage((1280, 400))
        n = sc.world.node_tree.nodes["Background"]; n.inputs[0].default_value = (.10, .14, .26, 1); n.inputs[1].default_value = .7
        for o in bpy.data.objects:
            if o.type == "LIGHT": o.data.energy *= .62
        for t, x in zip((1, 2, 3, 4), (-14.6, -7.0, 1.6, 11.6)):
            _, root = mutate(event, t, (x, 0, 0)); repeat(root); aura(root, event, t); root.scale = (SIZES[t - 1],) * 3
        v = V((0, -1, .27)).normalized(); cam.rotation_euler = (-v).to_track_quat("-Z", "Y").to_euler(); cam.location = V((0, 0, 4.1)) + v * 61; cam.data.lens = 57; cam.data.clip_end = 500; sc.render.fps = 24
        if what == "stills": sc.frame_set(34); sc.render.filepath = str(out / f"{event}.png"); bpy.ops.render.render(write_still=True)
        else:
            (out / event).mkdir(exist_ok=True)
            for f in range(LONG): sc.frame_set(f); sc.render.filepath = str(out / event / f"{f:03}.png"); bpy.ops.render.render(write_still=True)
        print("OK", event)


if __name__ == "__main__":
    main()
