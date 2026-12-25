"""Procedural materials and the texture atlas bake."""
import math
import os

import bpy
import numpy as np
from mathutils import Vector, kdtree


# pixels a baked patch is spread past its edge; more than the gap between patches paints over neighbours
BAKE_MARGIN = 6


class Tree:
    """Tiny node graph helper."""

    def __init__(self, mat):
        mat.use_nodes = True
        self.t = mat.node_tree
        self.t.nodes.clear()

    def node(self, kind, **props):
        n = self.t.nodes.new(kind)
        for k, v in props.items():
            setattr(n, k, v)
        return n

    def feed(self, socket, value):
        if isinstance(value, bpy.types.NodeSocket):
            self.t.links.new(value, socket)
        else:
            socket.default_value = value

    def math(self, op, a, b=0.0, clamp=False):
        n = self.node("ShaderNodeMath", operation=op, use_clamp=clamp)
        self.feed(n.inputs[0], a)
        self.feed(n.inputs[1], b)
        return n.outputs[0]

    def vmath(self, op, a, b=(0, 0, 0)):
        n = self.node("ShaderNodeVectorMath", operation=op)
        self.feed(n.inputs[0], a)
        self.feed(n.inputs[1], b)
        return n.outputs["Value" if op in ("DOT_PRODUCT", "LENGTH", "DISTANCE") else "Vector"]

    def ramp(self, value, lo, hi, out_lo=0.0, out_hi=1.0):
        n = self.node("ShaderNodeMapRange", clamp=True, interpolation_type="SMOOTHSTEP")
        for i, v in enumerate((value, lo, hi, out_lo, out_hi)):
            self.feed(n.inputs[i], v)
        return n.outputs[0]

    def mix(self, fac, a, b, blend="MIX"):
        n = self.node("ShaderNodeMix", data_type="RGBA", blend_type=blend, clamp_factor=True)
        self.feed(n.inputs[0], fac)
        self.feed(n.inputs[6], a)
        self.feed(n.inputs[7], b)
        return n.outputs[2]

    def noise(self, vec, scale, detail=3.0, rough=0.6):
        n = self.node("ShaderNodeTexNoise")
        self.feed(n.inputs["Vector"], vec)
        self.feed(n.inputs["Scale"], scale)
        self.feed(n.inputs["Detail"], detail)
        self.feed(n.inputs["Roughness"], rough)
        return n.outputs["Fac"]

    def voronoi(self, vec, scale, feature="DISTANCE_TO_EDGE"):
        n = self.node("ShaderNodeTexVoronoi", feature=feature)
        self.feed(n.inputs["Vector"], vec)
        self.feed(n.inputs["Scale"], scale)
        return n.outputs["Distance"] if feature != "COLOR" else n.outputs["Color"]


def lin(hexcol):
    def c(v):
        v /= 255
        return v / 12.92 if v <= 0.04045 else ((v + 0.055) / 1.055) ** 2.4
    return (c((hexcol >> 16) & 255), c((hexcol >> 8) & 255), c(hexcol & 255), 1.0)


def material(name, spec):
    """spec keys: a, b (hex); grain, crack, crack_col, crack_size, crack_width, rim
    and rim_col (band beside the cracks, pale if no colour is given), ao, edge, edge_col,
    low_col, low_z (gradient toward the floor), top (light on upward faces),
    strata, speckle, speckle_col, detail (size of the noise in studs), frost, frost_col (rime
    on whatever looks up and creeping in from the edges)."""
    mat = bpy.data.materials.new("bake_" + name)
    t = Tree(mat)
    geo = t.node("ShaderNodeNewGeometry")
    pos, nor = geo.outputs["Position"], geo.outputs["True Normal"]
    d = spec.get("detail", 1.0)

    col = t.mix(t.ramp(t.noise(pos, 0.16 / d, 2), 0.38, 0.62), lin(spec["a"]), lin(spec["b"]))
    tint = t.node("ShaderNodeAttribute", attribute_name="tint").outputs["Fac"]
    scale = t.node("ShaderNodeVectorMath", operation="SCALE")
    t.feed(scale.inputs[0], col)
    t.feed(scale.inputs["Scale"], tint)
    col = scale.outputs[0]

    grain = spec.get("grain", 0.5)
    if grain:
        n1 = t.ramp(t.noise(pos, 0.75 / d, 6, 0.75), 0.36, 0.64, 1 - grain, 1 + grain)
        s = t.node("ShaderNodeVectorMath", operation="SCALE")
        t.feed(s.inputs[0], col)
        t.feed(s.inputs["Scale"], n1)
        col = s.outputs[0]
    if spec.get("speckle"):
        sp = t.ramp(t.noise(pos, 1.7 / d, 2), 0.62, 0.7)
        col = t.mix(t.math("MULTIPLY", sp, spec["speckle"]), col, lin(spec["speckle_col"]))
    if spec.get("strata"):
        warp = t.math("MULTIPLY", t.noise(pos, 0.12 / d), 9 * d)
        z = t.math("ADD", t.vmath("DOT_PRODUCT", pos, (0, 0, 1)), warp)
        band = t.math("SINE", t.math("MULTIPLY", z, 2.3 / d))
        col = t.mix(t.math("MULTIPLY", t.ramp(band, 0.2, 0.75), spec["strata"]), col, (0, 0, 0, 1))
    if spec.get("crack"):
        wob = t.node("ShaderNodeTexNoise")
        t.feed(wob.inputs["Vector"], pos)
        t.feed(wob.inputs["Scale"], 0.7 / d)
        warped = t.vmath("ADD", pos, t.vmath("MULTIPLY", wob.outputs["Color"], (2.0 * d,) * 3))
        dist = t.voronoi(warped, spec.get("crack_size", 0.17) / d)
        wide = spec.get("crack_width", 1.0)
        show = t.ramp(t.noise(pos, 0.25 / d), 0.46, 0.56)
        rim = t.math("MULTIPLY", t.ramp(dist, 0.035, 0.11, 1, 0), show)
        col = t.mix(t.math("MULTIPLY", rim, spec.get("rim", 0.35)), col, lin(spec.get("rim_col", spec["edge_col"])))
        line = t.math("MULTIPLY", t.ramp(dist, 0.006 * wide, 0.022 * wide, 1, 0), show)
        col = t.mix(t.math("MULTIPLY", line, spec["crack"]), col, lin(spec.get("crack_col", 0x05030a)))
    if spec.get("low_col") is not None:
        z = t.vmath("DOT_PRODUCT", pos, (0, 0, 1))
        z = t.math("ADD", z, t.math("MULTIPLY", t.math("SUBTRACT", t.noise(pos, 0.3 / d), 0.5), 7 * d))
        col = t.mix(t.ramp(z, spec["low_z"], 0.0, 0.0, spec.get("low_mix", 0.85)), col, lin(spec["low_col"]))
    top = spec.get("top", 0.25)
    if top:
        up = t.vmath("DOT_PRODUCT", nor, (0, 0, 1))
        s = t.node("ShaderNodeVectorMath", operation="SCALE")
        t.feed(s.inputs[0], col)
        t.feed(s.inputs["Scale"], t.ramp(up, -0.8, 0.95, 1 - top * 1.4, 1 + top))
        col = s.outputs[0]
    if spec.get("edge"):
        bev = t.node("ShaderNodeBevel", samples=8)
        t.feed(bev.inputs["Radius"], 0.28 * d)
        dot = t.vmath("DOT_PRODUCT", bev.outputs["Normal"], nor)
        wear = t.ramp(dot, 0.985, 0.86)
        breakup = t.ramp(t.noise(pos, 1.1 / d, 4, 0.75), 0.38, 0.6)
        col = t.mix(t.math("MULTIPLY", t.math("MULTIPLY", wear, breakup), spec["edge"]), col, lin(spec["edge_col"]))
    if spec.get("frost"):
        rime = t.node("ShaderNodeBevel", samples=8)
        t.feed(rime.inputs["Radius"], 0.8)
        near = t.ramp(t.vmath("DOT_PRODUCT", rime.outputs["Normal"], nor), 0.99, 0.7, 0.0, 0.55)
        up = t.math("ADD", t.vmath("DOT_PRODUCT", nor, (0, 0, 1)), near)
        patch = t.math("ADD", up, t.math("MULTIPLY", t.math("SUBTRACT", t.noise(pos, 1.5, 6, 0.8), 0.5), 1.6))
        col = t.mix(t.math("MULTIPLY", t.ramp(patch, 0.6, 1.0), spec["frost"]), col, lin(spec["frost_col"]))
    ao_k = spec.get("ao", 0.8)
    if ao_k:
        ao = t.node("ShaderNodeAmbientOcclusion", samples=24)
        t.feed(ao.inputs["Distance"], 3.5 * d)
        f = t.ramp(ao.outputs["AO"], 0.15, 0.95, 1 - ao_k, 1.0)
        s = t.node("ShaderNodeVectorMath", operation="SCALE")
        t.feed(s.inputs[0], col)
        t.feed(s.inputs["Scale"], f)
        col = s.outputs[0]

    em = t.node("ShaderNodeEmission")
    t.feed(em.inputs["Color"], col)
    out = t.node("ShaderNodeOutputMaterial")
    t.t.links.new(em.outputs[0], out.inputs["Surface"])
    return mat


def data_material(kind):
    mat = bpy.data.materials.new("data_" + kind)
    t = Tree(mat)
    em = t.node("ShaderNodeEmission")
    if kind == "pos":
        geo = t.node("ShaderNodeNewGeometry")
        t.feed(em.inputs["Color"], geo.outputs["Position"])
    else:
        t.feed(em.inputs["Color"], (1, 1, 1, 1) if kind == "one" else (0, 0, 0, 1))
    out = t.node("ShaderNodeOutputMaterial")
    t.t.links.new(em.outputs[0], out.inputs["Surface"])
    return mat


def unwrap(objects, size, small=(), texel=None):
    """small: objects that get only a quarter of the texture (Neon parts, which Roblox shows plain).
    texel: [object name] = scale of its texture, for what is seen from nearer or farther than the rest."""
    texel = texel or {}
    bpy.ops.object.select_all(action="DESELECT")
    for o in objects:
        o.select_set(True)
        o.data.uv_layers.new(name="UVMap")
    bpy.context.view_layer.objects.active = objects[0]
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=math.radians(70), island_margin=0.0, area_weight=0.0)
    bpy.ops.uv.select_all(action="SELECT")
    bpy.ops.uv.average_islands_scale()
    if small or texel:
        bpy.ops.object.mode_set(mode="OBJECT")
        for o in objects:
            k = 0.5 if o in small else texel.get(o.name, 1)
            for loop in o.data.uv_layers.active.data:
                loop.uv *= k
        bpy.ops.object.mode_set(mode="EDIT")
        bpy.ops.uv.select_all(action="SELECT")
    bpy.ops.uv.pack_islands(margin_method="FRACTION", margin=(2.0 if small else 3.0) / size, rotate=True, shape_method="CONCAVE")
    bpy.ops.object.mode_set(mode="OBJECT")


def bake_pass(objects, image, mats_for, samples):
    """Assign mats_for(obj) to each slot, add the image node, bake EMIT."""
    for o in objects:
        mats = mats_for(o)
        for i, m in enumerate(mats):
            o.data.materials[i] = m
            node = m.node_tree.nodes.get("target") or m.node_tree.nodes.new("ShaderNodeTexImage")
            node.name = "target"
            node.image = image
            m.node_tree.nodes.active = node
    bpy.context.scene.cycles.samples = samples
    bpy.ops.object.select_all(action="DESELECT")
    for o in objects:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objects[0]
    bpy.ops.object.bake(type="EMIT", margin=BAKE_MARGIN, margin_type="EXTEND", use_clear=True)


def to_array(image):
    a = np.empty(image.size[0] * image.size[1] * 4, dtype=np.float32)
    image.pixels.foreach_get(a)
    return a.reshape(image.size[1], image.size[0], 4)


def bake_atlas(objects, specs, size, path, spills):
    """objects: meshes whose material slots are named by kind.

    spills: list of (points, radius, hexcolour, strength) light painted onto
    every surface that is not itself a glow kind.
    """
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    prefs = bpy.context.preferences.addons["cycles"].preferences
    try:
        prefs.compute_device_type = "METAL"
        prefs.get_devices()
        for dev in prefs.devices:
            dev.use = True
        scene.cycles.device = "GPU"
    except Exception:
        scene.cycles.device = "CPU"
    kinds = [[s.name for s in o.material_slots] for o in objects]
    names = {o.name: [m.name.split(".")[0] for m in o.data.materials] for o in objects}
    mats = {k: material(k, v) for k, v in specs.items()}

    colour = bpy.data.images.new("colour", size, size, alpha=True, float_buffer=True)
    bake_pass(objects, colour, lambda o: [mats[k] for k in names[o.name]], 24)
    rgb = to_array(colour)[..., :3].copy()

    pos = bpy.data.images.new("pos", size, size, alpha=True, float_buffer=True)
    pos.colorspace_settings.name = "Non-Color"
    pm = data_material("pos")
    bake_pass(objects, pos, lambda o: [pm for _ in names[o.name]], 1)
    positions = to_array(pos)[..., :3].copy()

    mask = bpy.data.images.new("mask", size, size, alpha=True, float_buffer=True)
    one, zero = data_material("one"), data_material("zero")
    bake_pass(objects, mask, lambda o: [zero if specs[k].get("glow") else one for k in names[o.name]], 1)
    lit = to_array(mask)[..., 0]

    ys, xs = np.nonzero(lit > 0.5)
    pts = positions[ys, xs]
    for points, radius, hexcol, strength in spills:
        if not points:
            continue
        src = np.array([tuple(p) for p in points], dtype=np.float32)
        best = np.full(len(pts), 1e9, dtype=np.float32)
        for chunk in range(0, len(src), 64):
            s = src[chunk:chunk + 64]
            lo, hi = s.min(0) - radius, s.max(0) + radius
            near = np.nonzero(np.all((pts >= lo) & (pts <= hi), axis=1))[0]
            if not len(near):
                continue
            d = np.sqrt(((pts[near, None, :] - s[None, :, :]) ** 2).sum(-1)).min(1)
            best[near] = np.minimum(best[near], d)
        f = np.clip(1 - best / radius, 0, 1) ** 2 * strength
        col = np.array(lin(hexcol)[:3], dtype=np.float32)
        rgb[ys, xs] = rgb[ys, xs] * (1 - f[:, None]) + col * f[:, None]

    srgb = np.where(rgb <= 0.0031308, rgb * 12.92, 1.055 * np.power(np.clip(rgb, 0.0031308, None), 1 / 2.4) - 0.055)
    out = bpy.data.images.new(os.path.splitext(os.path.basename(path))[0], size, size, alpha=False)
    rgba = np.ones((size, size, 4), dtype=np.float32)
    rgba[..., :3] = np.clip(srgb, 0, 1)
    out.pixels.foreach_set(rgba.ravel())
    out.filepath_raw = path
    out.file_format = "PNG"
    out.save()
    for im in (colour, pos, mask):
        bpy.data.images.remove(im)
    return out
