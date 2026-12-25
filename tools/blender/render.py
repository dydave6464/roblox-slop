"""Blender -b --python tools/blender/render.py -- <character|lineup> [views...]

Views: front quarter side back face attack. Renders the saved .blend files with
their baked atlas; glow objects get emission. `trio` puts the guardians side by
side, `black` does so as black outlines. The pictures go to the folder in $RENDER_OUT, else to
"model-pictures" in the system's temporary folder; $RENDER_PERCENT makes them smaller.
"""
import math
import os
import random
import sys
import tempfile

sys.dont_write_bytecode = True

import bmesh
import bpy
import numpy as np
from mathutils import Matrix, Vector

V = Vector
ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
OUT = os.environ.get("RENDER_OUT") or os.path.join(tempfile.gettempdir(), "model-pictures")


def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def load(name, offset=V((0, 0, 0))):
    path = os.path.join(ROOT, "assets/models", name, name + ".blend")
    with bpy.data.libraries.load(path) as (src, dst):
        dst.objects = list(src.objects)
    objs = {}
    for o in dst.objects:
        bpy.context.collection.objects.link(o)
        o.location = o.location + offset
        objs[o.name.split(".")[0]] = o
    for o in objs.values():
        if o.get("glow"):
            mat = o.data.materials[0].copy()
            o.data.materials[0] = mat
            nodes = mat.node_tree.nodes
            tex = next(n for n in nodes if n.type == "TEX_IMAGE")
            bsdf = nodes["Principled BSDF"]
            mat.node_tree.links.new(tex.outputs["Color"], bsdf.inputs["Emission Color"])
            mat.node_tree.links.remove(bsdf.inputs["Base Color"].links[0])
            bsdf.inputs["Base Color"].default_value = (0, 0, 0, 1)
            bsdf.inputs["Specular IOR Level"].default_value = 0.0
            bsdf.inputs["Emission Strength"].default_value = float(o["glow"])
    return objs


def plain(name, rgb, rough=0.9):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = (*rgb, 1)
    b.inputs["Roughness"].default_value = rough
    return m


def box(name, center, size, mat):
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1)
    for v in bm.verts:
        v.co = V((v.co.x * size[0], v.co.y * size[1], v.co.z * size[2])) + V(center)
    bmesh.ops.bevel(bm, geom=list(bm.edges), offset=0.08, affect="EDGES")
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    me.materials.append(mat)
    o = bpy.data.objects.new(name, me)
    bpy.context.collection.objects.link(o)
    return o


def dummy(x, y):
    m = plain("dummy", (0.35, 0.36, 0.4))
    return [box("d_legL", (x + 0.5, y, 1), (0.95, 1, 2), m), box("d_legR", (x - 0.5, y, 1), (0.95, 1, 2), m),
            box("d_torso", (x, y, 3), (2, 1, 2), m), box("d_armL", (x + 1.5, y, 3), (0.95, 1, 2), m),
            box("d_armR", (x - 1.5, y, 3), (0.95, 1, 2), m), box("d_head", (x, y, 4.5), (1, 1, 1), m)]


def stage(radius, size):
    sc = bpy.context.scene
    sc.render.engine = "CYCLES"
    prefs = bpy.context.preferences.addons["cycles"].preferences
    try:
        prefs.compute_device_type = "METAL"
        prefs.get_devices()
        for d in prefs.devices:
            d.use = True
        sc.cycles.device = "GPU"
    except Exception:
        pass
    sc.cycles.samples = int(os.environ.get("RENDER_SAMPLES") or 24)
    sc.cycles.use_denoising = True
    sc.view_settings.view_transform = "Standard"
    sc.render.resolution_x, sc.render.resolution_y = size
    sc.render.resolution_percentage = int(os.environ.get("RENDER_PERCENT") or 100)

    w = bpy.data.worlds.new("space")
    sc.world = w
    w.use_nodes = True
    nt = w.node_tree
    nt.nodes.clear()
    n = nt.nodes.new
    L = nt.links.new
    coord = n("ShaderNodeTexCoord")
    neb = n("ShaderNodeTexNoise")
    neb.inputs["Scale"].default_value = 1.6
    neb.inputs["Detail"].default_value = 6
    L(coord.outputs["Generated"], neb.inputs["Vector"])
    ramp = n("ShaderNodeValToRGB")
    e = ramp.color_ramp.elements
    e[0].position, e[0].color = 0.38, (0.003, 0.003, 0.010, 1)
    e[1].position, e[1].color = 0.72, (0.022, 0.010, 0.050, 1)
    mid = ramp.color_ramp.elements.new(0.55)
    mid.color = (0.006, 0.010, 0.028, 1)
    L(neb.outputs["Fac"], ramp.inputs["Fac"])
    vor = n("ShaderNodeTexVoronoi")
    vor.inputs["Scale"].default_value = 260
    L(coord.outputs["Generated"], vor.inputs["Vector"])
    star = n("ShaderNodeMapRange")
    star.inputs[1].default_value = 0.11
    star.inputs[2].default_value = 0.03
    L(vor.outputs["Distance"], star.inputs[0])
    add = n("ShaderNodeVectorMath")
    L(ramp.outputs["Color"], add.inputs[0])
    sv = n("ShaderNodeVectorMath")
    sv.operation = "SCALE"
    sv.inputs[0].default_value = (0.55, 0.65, 0.9)
    L(star.outputs[0], sv.inputs["Scale"])
    L(sv.outputs[0], add.inputs[1])
    bg_cam = n("ShaderNodeBackground")
    L(add.outputs[0], bg_cam.inputs["Color"])
    bg_amb = n("ShaderNodeBackground")
    bg_amb.inputs["Color"].default_value = (0.09, 0.09, 0.17, 1)
    path = n("ShaderNodeLightPath")
    mix = n("ShaderNodeMixShader")
    L(path.outputs["Is Camera Ray"], mix.inputs[0])
    L(bg_amb.outputs[0], mix.inputs[1])
    L(bg_cam.outputs[0], mix.inputs[2])
    out = n("ShaderNodeOutputWorld")
    L(mix.outputs[0], out.inputs["Surface"])

    # floating slab of dark ground
    bm = bmesh.new()
    rng = random.Random(5)
    ring = []
    for i in range(40):
        t = 2 * math.pi * i / 40
        r = radius * rng.uniform(0.9, 1.08)
        ring.append(bm.verts.new((math.cos(t) * r, math.sin(t) * r, -0.02)))
    low = [bm.verts.new((v.co.x * 0.82, v.co.y * 0.82, -radius * 0.09 * rng.uniform(0.6, 1.5))) for v in ring]
    bm.faces.new(ring)
    for i in range(40):
        bm.faces.new((ring[i], low[i], low[(i + 1) % 40], ring[(i + 1) % 40]))
    me = bpy.data.meshes.new("ground")
    bm.to_mesh(me)
    bm.free()
    gm = plain("ground", (0.008, 0.007, 0.016), 1.0)
    gm.node_tree.nodes["Principled BSDF"].inputs["Specular IOR Level"].default_value = 0.0
    me.materials.append(gm)
    bpy.context.collection.objects.link(bpy.data.objects.new("ground", me))


def lights(yaw):
    """Sun rig turned with the camera so every view is readable."""
    for o in [o for o in bpy.data.objects if o.type == "LIGHT"]:
        bpy.data.objects.remove(o)
    rig = ((-38, 42, 3.1, (1.0, 0.93, 0.86), 4),
           (55, 15, 0.9, (0.55, 0.65, 1.0), 20),
           (135, 28, 7.0, (0.10, 0.85, 1.0), 3),
           (-135, 24, 7.0, (0.70, 0.15, 1.0), 3),
           (180, 60, 1.6, (0.55, 0.45, 1.0), 8))
    for i, (az, el, power, col, soft) in enumerate(rig):
        sun = bpy.data.lights.new("s%d" % i, "SUN")
        sun.energy, sun.color, sun.angle = power, col, math.radians(soft)
        o = bpy.data.objects.new(sun.name, sun)
        bpy.context.collection.objects.link(o)
        a, e = math.radians(az + yaw), math.radians(el)
        to_light = V((math.sin(a) * math.cos(e), -math.cos(a) * math.cos(e), math.sin(e)))
        o.rotation_euler = to_light.to_track_quat("Z", "Y").to_euler()


def camera(points, yaw, pitch, lens=70, margin=1.07):
    sc = bpy.context.scene
    cam = bpy.data.cameras.new("cam")
    cam.lens = lens
    cam.clip_end = 5000
    o = bpy.data.objects.new("cam", cam)
    bpy.context.collection.objects.link(o)
    a, e = math.radians(yaw), math.radians(pitch)
    back = V((math.sin(a) * math.cos(e), -math.cos(a) * math.cos(e), math.sin(e)))
    q = back.to_track_quat("Z", "Y")
    right, up = q @ V((1, 0, 0)), q @ V((0, 1, 0))
    lo = V(tuple(min(p[i] for p in points) for i in range(3)))
    hi = V(tuple(max(p[i] for p in points) for i in range(3)))
    target = (lo + hi) / 2
    res = sc.render.resolution_x, sc.render.resolution_y
    tx = 18.0 / lens * min(1, res[0] / res[1]) / margin
    ty = 18.0 / lens * min(1, res[1] / res[0]) / margin
    for _ in range(3):
        dist = max(max(abs((p - target).dot(right)) / tx, abs((p - target).dot(up)) / ty) + (p - target).dot(back)
                   for p in points)
        # recentre on the projected bounds
        us, vs = [], []
        for p in points:
            depth = dist - (p - target).dot(back)
            us.append((p - target).dot(right) / depth)
            vs.append((p - target).dot(up) / depth)
        target += right * (max(us) + min(us)) / 2 * dist + up * (max(vs) + min(vs)) / 2 * dist
    o.location = target + back * dist
    o.rotation_euler = q.to_euler()
    sc.camera = o
    return o


def world_points(objs):
    bpy.context.view_layer.update()
    return [o.matrix_world @ v.co for o in objs for v in o.data.vertices]


def bloom(path):
    img = bpy.data.images.load(path)
    w, h = img.size
    a = np.empty(w * h * 4, dtype=np.float32)
    img.pixels.foreach_get(a)
    a = a.reshape(h, w, 4)
    rgb = a[..., :3]
    sat = rgb.max(-1) - rgb.min(-1)
    bright = rgb * (np.clip((rgb.max(-1) - 0.72) / 0.28, 0, 1) * np.clip(sat * 1.6, 0, 1))[..., None]

    def blur(x, r):
        for axis in (0, 1):
            for _ in range(3):
                pad = [(r + 1, r) if i == axis else (0, 0) for i in range(3)]
                c = np.cumsum(np.pad(x, pad, mode="edge"), axis=axis, dtype=np.float64)
                n = c.shape[axis]
                x = ((np.take(c, range(2 * r + 1, n), axis) - np.take(c, range(0, n - 2 * r - 1), axis))
                     / (2 * r + 1)).astype(np.float32)
        return x

    glow = blur(bright, w // 300) * 0.55 + blur(bright, w // 70) * 0.55
    a[..., :3] = 1 - (1 - rgb) * (1 - np.clip(glow, 0, 1))
    img.pixels.foreach_set(a.ravel())
    img.filepath_raw = path
    img.file_format = "PNG"
    img.save()
    bpy.data.images.remove(img)


def shoot(path):
    bpy.context.scene.render.filepath = path
    bpy.ops.render.render(write_still=True)
    bloom(path)


def descendants(objs, name):
    out = [name]
    for n, o in objs.items():
        if o.get("parent_part") == name:
            out += descendants(objs, n)
    return out


def pose(objs, steps):
    """steps: (part, axis, degrees). Each turns the part and its children about its joint."""
    for part, axis, deg in steps:
        bpy.context.view_layer.update()
        pivot = objs[part].matrix_world.translation.copy()
        m = Matrix.Translation(pivot) @ Matrix.Rotation(math.radians(deg), 4, axis) @ Matrix.Translation(-pivot)
        for n in descendants(objs, part):
            objs[n].matrix_world = m @ objs[n].matrix_world
        bpy.context.view_layer.update()


ATTACKS = {
    # overhead slam with the left fist while the right one reaches for the player
    "crystal_golem": [("LeftArm", "Y", -30), ("LeftArm", "X", -105), ("LeftForearm", "X", -35),
                      ("RightArm", "Y", 18), ("RightArm", "X", -48), ("RightForearm", "X", -38),
                      ("Head", "X", -8), ("Jaw", "X", 20)],
    "lava_titan": [("LeftArm", "Y", -34), ("LeftArm", "X", -112), ("LeftForearm", "X", -34),
                   ("RightArm", "Y", 22), ("RightArm", "X", -42), ("RightForearm", "X", -55),
                   ("Head", "X", -6), ("Jaw", "X", 22)],
    # the blade high over its head, the free hand reaching for the player
    "frost_guardian": [("Torso", "X", -8), ("LeftLeg", "X", 8), ("RightLeg", "X", 8), ("RightArm", "Y", 24),
                       ("RightArm", "X", -152), ("RightForearm", "X", -20), ("LeftArm", "Y", -30),
                       ("LeftArm", "X", -34), ("LeftForearm", "X", -18), ("Head", "X", 6), ("Jaw", "X", 20)],
}

# all the heads thrown forward, the middle one from above
ATTACKS["blight_hydra"] = [("Torso", "X", 5), ("NeckTop", "X", 16), ("Neck", "X", 14), ("Head", "X", 6), ("Jaw", "X", 14),
                           ("Neck1", "X", 26), ("Head1", "X", 12), ("Neck2", "X", 38), ("Head2", "X", 20),
                           ("Neck3", "X", -8), ("Head3", "X", 6), ("Neck4", "X", 8), ("Head4", "X", -14)]
# the cage open, the arms flung wide and the swords drawn in to strike
ATTACKS["star_warden"] = [("Torso", "X", 6), ("Head", "X", -10), ("Jaw", "X", 16), ("Halo", "Y", -10), ("Halo2", "Y", 16),
                          ("LeftGuard", "Z", 62), ("RightGuard", "Z", -62), ("LeftArm", "Y", -46), ("LeftArm", "X", -30), ("LeftForearm", "X", -34),
                          ("RightArm", "Y", 70), ("RightArm", "X", -20), ("RightForearm", "X", -46), ("Trail", "X", -10),
                          ("Sword1", "Y", 24), ("Sword2", "Y", -24), ("Sword3", "Y", 20), ("Sword4", "Y", -20), ("Sword5", "X", -34), ("Sword6", "X", -34)]
ATTACK_YAW = {"frost_guardian": -28, "star_warden": 12}  # where the blade shows its flat side

VIEWS = {"front": (0, 6), "quarter": (34, 9), "side": (90, 6), "back": (180, 10)}


def character(name, views):
    reset()
    objs = load(name)
    pts = world_points(objs.values())
    height = max(p.z for p in pts)
    radius = max(math.hypot(p.x, p.y) for p in pts if p.z < height * 0.45) * 1.08
    stage(radius, (1200, 1200))
    for view in views:
        for o in [o for o in bpy.data.objects if o.type == "CAMERA"]:
            bpy.data.objects.remove(o)
        if view == "face":
            head = [objs[n] for n in ("Head", "Jaw", "Eyes") if n in objs]
            camera(world_points(head), 16, -3, lens=85, margin=1.45 if name != "alien_merchant" else 1.5)
            lights(10)
        elif view == "attack":
            pose(objs, ATTACKS[name])
            yaw = ATTACK_YAW.get(name, 30)
            camera(world_points(objs.values()), yaw, 0, lens=55)
            lights(yaw - 10)
        else:
            yaw, pitch = VIEWS[view]
            camera(pts, yaw, pitch)
            lights(yaw)
        shoot(os.path.join(OUT, "%s_%s.png" % (name, view)))


def lineup():
    reset()
    golem = load("crystal_golem", V((-31, 4, 0)))
    titan = load("lava_titan", V((27, 6, 0)))
    alien = load("alien_merchant", V((-6.5, -10, 0)))
    d = dummy(0.5, -10)
    objs = list(golem.values()) + list(titan.values()) + list(alien.values()) + d
    stage(56, (1920, 1200))
    camera(world_points(objs), 0, 5, lens=75, margin=1.04)
    lights(0)
    shoot(os.path.join(OUT, "lineup.png"))


def trio(ink_only):
    """The guardians next to each other: with a player at their feet, or as black outlines only."""
    reset()
    objs, x = [], 0
    for name in ("crystal_golem", "lava_titan", "frost_guardian", "blight_hydra", "star_warden"):
        model = load(name)
        pts = world_points(model.values())
        left, right = min(p.x for p in pts), max(p.x for p in pts)
        for o in model.values():
            o.location.x += x - left
        x += right - left + 8
        objs += model.values()
    for o in objs:
        o.location.x -= x / 2
    if not ink_only:
        objs += dummy(-78, -22)
        stage(190, (2400, 860))
        lights(0)
        camera(world_points(objs), 0, 4, lens=75)
        shoot(os.path.join(OUT, "guardians.png"))
        return
    sc = bpy.context.scene
    sc.render.engine = "CYCLES"
    sc.cycles.samples = 8
    sc.view_settings.view_transform = "Standard"
    sc.render.resolution_x, sc.render.resolution_y = 2400, 860
    world = bpy.data.worlds.new("white")
    sc.world = world
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs["Color"].default_value = (0.8, 0.85, 0.9, 1)
    ink = bpy.data.materials.new("ink")
    ink.use_nodes = True
    nodes = ink.node_tree.nodes
    nodes.clear()
    em, out = nodes.new("ShaderNodeEmission"), nodes.new("ShaderNodeOutputMaterial")
    em.inputs["Color"].default_value = (0, 0, 0, 1)
    ink.node_tree.links.new(em.outputs[0], out.inputs["Surface"])
    for o in objs:
        o.data.materials[0] = ink
    camera(world_points(objs), 0, 3, lens=75)
    sc.render.filepath = os.path.join(OUT, "guardians_black.png")
    bpy.ops.render.render(write_still=True)


def main():
    args = sys.argv[sys.argv.index("--") + 1:]
    os.makedirs(OUT, exist_ok=True)
    if args[0] == "lineup":
        lineup()
    elif args[0] in ("trio", "black"):
        trio(args[0] == "black")
    else:
        character(args[0], args[1:] or ["front", "quarter", "side", "back", "face"])


main()
