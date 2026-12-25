"""blender -b --factory-startup --python tools/blender/wings/preview.py -- <wing> <out folder> [idle,walk,fly] [gesture=stretch] [frames=0,20,40]
Makes <wing>-idle.gif, -walk.gif and -fly.gif from motion.py, with a simple stand-in for the aura (AURAS). With frames= only
those pictures. Needs ffmpeg."""
import importlib
import json
import math
import os
import random
import shutil
import subprocess
import sys
import tempfile

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
sys.dont_write_bytecode = True

import bpy  # noqa: E402
from mathutils import Matrix, Vector  # noqa: E402

import kit as kitlib  # noqa: E402
import motion  # noqa: E402

SIZE, TAU, FLOOR = (800, 600), 2 * math.pi, -3.35
EYE = {"idle": (-0.42, -1, 0.24), "walk": (-0.66, -0.85, 0.2), "fly": (-0.42, -1, 0.24)}  # walking: more from the side, to see the legs


# ---- things made of light
def glow(solid=False):
    """Light that adds to what is behind it; its strength is the object's colour times the painted shade."""
    m = bpy.data.materials.new("glow")
    m.use_nodes = True
    t = m.node_tree
    t.nodes.clear()
    out, info, col, mul, e = (t.nodes.new("ShaderNode" + n) for n in ("OutputMaterial", "ObjectInfo", "VertexColor", "Mix", "Emission"))
    col.layer_name, mul.data_type, mul.blend_type = "Col", "RGBA", "MULTIPLY"
    mul.inputs[0].default_value = 1
    t.links.new(info.outputs["Color"], mul.inputs[6])
    t.links.new(col.outputs[0], mul.inputs[7])
    t.links.new(mul.outputs[2], e.inputs[0])
    if solid:
        t.links.new(e.outputs[0], out.inputs[0])
        return m
    clear, add = t.nodes.new("ShaderNodeBsdfTransparent"), t.nodes.new("ShaderNodeAddShader")
    t.links.new(e.outputs[0], add.inputs[0])
    t.links.new(clear.outputs[0], add.inputs[1])
    t.links.new(add.outputs[0], out.inputs[0])
    m.surface_render_method = "BLENDED"
    return m


def shape(name, verts, faces, tones, material):
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(verts, [], faces)
    paint = mesh.color_attributes.new("Col", "FLOAT_COLOR", "POINT")
    paint.data.foreach_set("color", [c for v in tones for c in (v, v, v, 1)])
    mesh.materials.append(material)
    ob = bpy.data.objects.new(name, mesh)
    ob.visible_shadow = False
    bpy.context.scene.collection.objects.link(ob)
    return ob


def rings(name, profile, material, sides=48):
    """Flat round light in the plane x, z: profile [(radius, tone), ...] from the middle outward."""
    verts, tones, faces = [], [], []
    for r, v in profile:
        for k in range(sides):
            a = TAU * k / sides
            verts.append((math.cos(a) * r, 0, math.sin(a) * r))
            tones.append(v)
    for i in range(len(profile) - 1):
        for k in range(sides):
            m = (k + 1) % sides
            faces.append((i * sides + k, i * sides + m, (i + 1) * sides + m, (i + 1) * sides + k))
    return shape(name, verts, faces, tones, material)


def tint(ob, rgb, strength):
    ob.color = (*(c * strength for c in kitlib._linear(rgb)[:3]), 1)


class Phoenix:
    """Burning feathers that fall from the wings, embers that rise, a sun with rays between the back and the wings."""

    def __init__(self, w, clip):
        rng = random.Random(3)
        light, solid = glow(), glow(True)
        self.sun = rings("sun", [(0.0, 0.30), (0.9, 0.24), (1.9, 0.10), (3.0, 0.03), (4.2, 0.0)], light)
        self.ring = rings("ring", [(2.35, 0.0), (2.5, 0.8), (2.6, 0.8), (2.75, 0.12), (3.0, 0.0)], light, 72)
        verts, tones, n = [], [], 24
        for k in range(n):
            a, far = TAU * k / n, 4.3 if k % 2 else 3.5
            verts += [(math.cos(a + d) * r, 0, math.sin(a + d) * r) for d, r in ((-0.045, 2.85), (0.045, 2.85), (0, far))]
            tones += [0.5, 0.5, 0.0]
        self.rays = shape("rays", verts, [(3 * k, 3 * k + 1, 3 * k + 2) for k in range(n)], tones, light)
        for ob in (self.sun, self.ring, self.rays):
            ob.location = (0, 0.02, 0.9)
        tint(self.sun, (255, 120, 40), 1)
        tint(self.ring, (255, 176, 70), 1)
        tint(self.rays, (255, 140, 50), 1)
        leaf = [(0, 0, -0.5), (0.13, 0.03, -0.2), (0.15, 0.05, 0.12), (0.03, 0.02, 0.55), (-0.09, 0.05, 0.1), (-0.09, 0.03, -0.2)]
        self.feathers = []
        for i in range(26):
            ob = shape("feather", leaf, [(0, 1, 5), (1, 2, 4, 5), (2, 3, 4)], [0.45, 0.6, 0.85, 1.0, 0.9, 0.6], solid)
            tint(ob, rng.choice(((235, 100, 30), (215, 60, 28), (225, 165, 70))), 1)
            side = 1 if i % 2 else -1
            self.feathers.append((ob, side * rng.uniform(2, 10), rng.uniform(-3.5, -1), rng.uniform(1, 4.5), rng.random(), rng.uniform(0.9, 1.6), rng.random() * TAU))
        self.embers = []
        for i in range(34):
            ob = shape("ember", [(0, 0, -0.07), (0.04, 0, 0), (0, 0, 0.09), (-0.04, 0, 0)], [(0, 1, 2, 3)], [1] * 4, solid)
            tint(ob, (255, 190, 90), 1)
            self.embers.append((ob, rng.uniform(-9, 9), rng.uniform(-4, -0.5), rng.uniform(-3, 1), rng.random(), rng.random() * TAU))
        self.clip = clip

    def move(self, t, w):
        T = self.clip.length
        life = {"fly": 1.0, "idle": 0.45, "walk": 0.35}[self.clip.what]  # calm on the ground
        pulse = 1 + 0.08 * math.sin(self.clip.wave(t, 1.8))
        for ob in (self.sun, self.ring, self.rays):
            ob.scale = [pulse * (0.62 + 0.38 * life)] * 3
        self.rays.rotation_euler = (0, TAU / 12 * t / T, 0)
        for ob, x, y, z, start, size, turn in self.feathers:
            f = (max(1, round(T / 3.6)) * t / T + start) % 1
            ob.location = (x + 0.5 * math.sin(turn + TAU * 1.5 * f), y + 0.3 * math.cos(turn + TAU * f), max(FLOOR + 0.05, z - 6.0 * f))
            ob.rotation_euler = (0.9 * math.sin(turn + TAU * 2 * f), turn + 1.0 * math.sin(TAU * 1.5 * f), turn + TAU * f)
            ob.scale = [size * min(1, f * 8, (1 - f) * 4)] * 3
        for ob, x, y, z, start, turn in self.embers:
            f = (max(1, round(T / 2.5)) * t / T + start) % 1
            ob.location = (x + 0.35 * math.sin(turn + TAU * f), y, z + 5 * f)
            ob.scale = [min(1, f * 6, (1 - f) * 2)] * 3


class Machine:
    """Flame and heat behind the nozzle; a spark from the elbow on each beat, one cough of the engine at rest."""

    def __init__(self, w, clip):
        rng = random.Random(5)
        light, solid = glow(), glow(True)
        self.clip, self.sides = clip, []
        engine = w.bones["engine"]
        self.nozzle = engine["rest"].transposed() @ (w.points["Engine"] - engine["head"])
        for side in ("R", "L"):
            cones = []
            for radius, tone, colour in ((0.27, 0.55, (255, 120, 30)), (0.15, 0.9, (255, 200, 120))):
                verts, tones, faces, n = [], [], [], 14
                for h, r, v in ((0, 0.8, 1), (0.25, 1.0, 0.7), (0.6, 0.62, 0.3), (1.0, 0.05, 0.0)):
                    for k in range(n):
                        verts.append((math.cos(TAU * k / n) * r * radius, h, math.sin(TAU * k / n) * r * radius))
                        tones.append(v * tone)
                for i in range(3):
                    for k in range(n):
                        faces.append((i * n + k, i * n + (k + 1) % n, (i + 1) * n + (k + 1) % n, (i + 1) * n + k))
                ob = shape("flame", verts, faces, tones, light)
                tint(ob, colour, 1)
                cones.append(ob)
            puffs = [rings("heat", [(0.0, 0.05), (0.5, 0.03), (1.0, 0.0)], light, 20) for _ in range(5)]
            for ob in puffs:
                tint(ob, (255, 150, 90), 1)
            sparks = []
            for i in range(20):
                ob = shape("spark", [(-0.035, 0, 0), (0.035, 0, 0), (0, -0.035, 0), (0, 0.035, 0), (0, 0, -0.4)], [(0, 1, 4), (2, 3, 4)], [1, 1, 1, 1, 0.5], solid)
                tint(ob, (255, 205, 120), 1)
                sparks.append((ob, Vector((rng.uniform(-1, 1), rng.uniform(-1, 0.2), rng.uniform(-0.2, 1.3))) * rng.uniform(0.9, 1.9), rng.uniform(0.25, 0.5), i))
            self.sides.append((side, cones, puffs, sparks))

        if clip.what == "fly":
            self.bursts = [clip.begin + 0.5, clip.begin + 0.5 + clip.how["period"]]
        else:  # at rest one cough of the engine when the blades have locked, walking a spark from the elbow every 4th step
            self.bursts = [clip.start + 1.9] if clip.what == "idle" else [0.0, 4 * clip.STEP]

    def push(self, t):
        """How hard the engine works: with each down stroke, a little in the glide, hardly on the ground."""
        c = self.clip
        s = c.at(t)
        if c.what == "fly":
            return 0.35 + 0.75 * max(0.0, -motion.rising(c, c.how, t)) + 0.3 * s.glide
        if c.what == "walk":
            return 0.3 + 0.18 * motion.shock(s.steps)
        return 0.28 + 0.07 * math.sin(c.wave(t, 3.2)) + 0.7 * math.exp(-((t % c.length - self.bursts[0]) / 0.09) ** 2)

    def move(self, t, w):
        length, idle = self.clip.length, self.clip.what == "idle"
        for side, cones, puffs, sparks in self.sides:
            bone = w.rig.pose.bones["engine_" + side]
            place = bone.matrix @ Matrix.Translation(self.nozzle * Vector((1 if side == "R" else -1, 1, 1)))
            flick = 1 + 0.14 * math.sin(self.clip.wave(t, 0.17) + (side == "L"))
            power = self.push(t) * flick
            for ob, long in zip(cones, (1.5, 0.95)):
                ob.matrix_world = place @ Matrix.Diagonal((0.75 + 0.3 * power, long * power, 0.75 + 0.3 * power, 1))
            down = (place.to_3x3() @ Vector((0, 1, 0))).normalized()
            for i, ob in enumerate(puffs):
                f = (self.clip.wave(t, 0.85) / TAU + i / 5) % 1
                ob.rotation_euler = (0, 0, math.atan2(EYE[self.clip.what][0], -EYE[self.clip.what][1]))  # to the camera
                ob.location = place.translation + down * (0.15 + 2.3 * f) + Vector((0.12 * math.sin(i * 2 + TAU * f), 0, 0.5 * f * f))
                ob.scale = [(0.22 + 0.4 * f) * min(1, f * 5, (1 - f) * 3) + 0.001] * 3
            elbow = w.rig.pose.bones["arm2_" + side].head
            for ob, speed, life, i in sparks:
                age = (t - self.bursts[i % len(self.bursts)]) % length
                start = place.translation if idle else elbow + Vector((0, -0.35, 0))
                if age > life or (self.clip.what == "walk" and i > 5):
                    ob.scale = (0, 0, 0)
                    continue
                v = speed + (down * 1.6 if idle else Vector())
                now = v * 1.6 + Vector((0, 0, -5 * age))
                ob.location = start + v * 1.6 * age + Vector((0, 0, -2.5 * age * age))
                ob.rotation_euler = (-now).to_track_quat("-Z", "Y").to_euler()
                ob.scale = [1.3 * (1 - age / life)] * 3


AURAS = {"phoenix": Phoenix, "mechanical": Machine}


def ground():
    """A dark round floor with lines that pass under the feet, one a step."""
    m = bpy.data.materials.new("floor")
    m.use_nodes = True
    m.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.005, 0.006, 0.016, 1)
    m.node_tree.nodes["Principled BSDF"].inputs["Roughness"].default_value = 0.9
    bpy.ops.mesh.primitive_circle_add(vertices=64, radius=GROUND, fill_type="NGON", location=(0, 0.3, FLOOR - 0.01))
    bpy.context.object.data.materials.append(m)
    light = glow()
    lines = []
    for _ in range(int(2 * GROUND / PACE) + 1):
        ob = shape("line", [(-1, -0.03, 0), (1, -0.03, 0), (1, 0.03, 0), (-1, 0.03, 0)], [(0, 1, 2, 3)], [1] * 4, light)
        ob.color = (0.02, 0.05, 0.09, 1)
        lines.append(ob)
    return lines


GROUND, PACE = 9.0, 2.4  # radius of the floor, studs a step


def walk_floor(lines, steps):
    for i, ob in enumerate(lines):
        y = ((i - steps) * PACE) % (len(lines) * PACE) - GROUND
        ob.location = (0, y + 0.3, FLOOR)
        ob.scale = (math.sqrt(max(0.0, GROUND ** 2 - y * y)), 1, 1)


def stride(avatar, home, lift, state):
    """Legs and arms of the grey avatar swing about hip and shoulder; the feet meet the ground at whole steps."""
    swing = math.cos(math.pi * state.steps) * state.walk
    for i, (ob, place) in enumerate(zip(avatar, home)):  # torso, legs left and right, arms left and right, head
        angle = (0, 30, -30, -24, 24, 0)[i] * swing
        joint = Vector((0, 0.5, -1.37 if i in (1, 2) else 0.45))
        ob.matrix_world = Matrix.Translation(joint + lift) @ Matrix.Rotation(math.radians(angle), 4, "X") @ Matrix.Translation(-joint) @ place


def body(clip, how, t):
    """Where the body goes: against the wings in the air, down with each footfall on the ground."""
    s = clip.at(t)
    return Vector((0, 0, -0.16 * motion.height(clip, dict(how, step=0), t - 0.1) * (s.fly + s.glide) - 0.12 * motion.dip(s.steps) * s.walk))


def main():
    name, out, *rest = sys.argv[sys.argv.index("--") + 1:]
    options = dict(a.split("=", 1) for a in rest if "=" in a)
    clips = next((a.split(",") for a in rest if "=" not in a), ["idle", "walk", "fly"])
    chosen = [int(f) for f in options.get("frames", "").split(",") if f]
    for what in clips:
        film(name, out, what, options.get("gesture"), chosen)


def film(name, out, what, gesture, chosen):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    module = importlib.import_module(name)
    w = kitlib.Wing(name, getattr(module, "PAIR", 9000))
    module.build(w)
    work = tempfile.mkdtemp(prefix="wing-")
    w.finish(work)
    data = json.load(open(os.path.join(work, name + ".json")))
    clip = motion.Clip(name, w.style, what, gesture)
    eye, _, avatar = w.studio(8)
    w.paint(name)
    scene = bpy.context.scene
    scene.render.resolution_x, scene.render.resolution_y = SIZE
    count = round(clip.length / clip.frame)

    def move(t):
        w.set_pose(motion.pose(data, clip, t), motion.pose(data, clip, t, -1))
        w.rig.location = body(clip, clip.how, t)
    pts = []
    for i in range(0, count, 2 if what == "fly" else 4):
        move(i * clip.frame)
        pts += [p + w.rig.location for p in w._cloud()[::7]]
    w._look(eye, EYE[what], pts + [Vector((x, 0, FLOOR - 0.3)) for x in (-3, 3)] * (what != "fly"), SIZE, 1.07)
    home = [ob.matrix_world.copy() for ob in avatar]
    lines = ground() if what != "fly" else []
    aura = AURAS[name](w, clip) if name in AURAS else None
    for i in chosen or range(count):
        t = i * clip.frame
        move(t)
        stride(avatar, home, w.rig.location, clip.at(t))
        walk_floor(lines, clip.at(t).steps)
        bpy.context.view_layer.update()
        if aura:
            aura.move(t, w)
        scene.render.filepath = os.path.join(out if chosen else work, f"{name}-{what}-{i:03d}.png")
        bpy.ops.render.render(write_still=True)
    if not chosen:
        gif = os.path.join(out, f"{name}-{what}.gif")
        for colours in (160, 112, 80, 56):  # under 5 MB
            look = (f"split[a][b];[a]palettegen=max_colors={colours}:stats_mode=full[p];"
                    "[b][p]paletteuse=dither=bayer:bayer_scale=5:diff_mode=rectangle")
            subprocess.run(["ffmpeg", "-v", "error", "-y", "-framerate", str(1 / clip.frame), "-i", os.path.join(work, f"{name}-{what}-%03d.png"),
                            "-vf", look, "-loop", "0", gif], check=True)
            if os.path.getsize(gif) < 4.9e6:
                break
        print("EXPORTED", os.path.basename(gif), count, "frames", round(clip.length, 2), "s", colours, "colours", round(os.path.getsize(gif) / 1e6, 2), "MB")
    shutil.rmtree(work)


main()
