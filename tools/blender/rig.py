"""Turns pieces into named objects, bakes the atlas, saves and exports."""
import json
import os
import random
import shutil
import tempfile

import bmesh
import bpy
from mathutils import Matrix, Vector

import geo
import shade

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
# build.py --keep-atlas: export with the texture already in assets/models. A Cycles bake differs
# a little from run to run, so this is how to re-export without changing the approved look. Only
# right while the shapes (and so the UVs) are unchanged.
KEEP_ATLAS = False


class Character:
    def __init__(self, name, height, size):
        self.name, self.height, self.size = name, height, size
        self.pieces = {}
        self.joints = {}
        self.parents = {}
        self.spills = []
        self.small_glow = False  # give the Neon parts less of the texture
        self.texel = {}  # [object] = how fine its texture is against the others (1)

    def part(self, name, joint=None, parent=None):
        p = self.pieces.get(name)
        if p is None:
            p = self.pieces[name] = geo.Piece()
            if joint is not None:
                self.joints[name] = Vector(joint)
            if parent:
                self.parents[name] = parent
        return p

    def glow(self, name, owner):
        """A Neon object that shares its owner's joint."""
        return self.part(name, self.joints[owner], owner)


def make_object(name, piece, mats, rng):
    me = bpy.data.meshes.new(name)
    me.from_pydata(piece.verts, [], piece.faces)
    kinds = sorted(set(piece.kinds))
    for k in kinds:
        me.materials.append(mats[k])
    for poly, k in zip(me.polygons, piece.kinds):
        poly.material_index = kinds.index(k)
        poly.use_smooth = False
    attr = me.attributes.new("tint", "FLOAT", "FACE")
    attr.data.foreach_set("value", [rng.uniform(0.86, 1.14) for _ in me.polygons])
    bm = bmesh.new()
    bm.from_mesh(me)
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
    bmesh.ops.triangulate(bm, faces=bm.faces)
    bmesh.ops.delete(bm, geom=[f for f in bm.faces if f.calc_area() < 1e-6], context="FACES_ONLY")
    bmesh.ops.delete(bm, geom=[e for e in bm.edges if not e.link_faces], context="EDGES")
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new(name, me)
    bpy.context.collection.objects.link(ob)
    return ob


def build(ch, specs):
    """Fit to the exact height, create objects, bake, save .blend/.fbx/.glb/.json.

    Blender writes the paths it works with into the .blend and .fbx, so everything is written in
    a fresh directory with a neutral name and only then copied into assets/models.
    """
    with tempfile.TemporaryDirectory(prefix="models.", dir="/tmp") as work:
        _build(ch, specs, work)
        out = os.path.join(ROOT, "assets", "models", ch.name)
        os.makedirs(out, exist_ok=True)
        for ext in ("blend", "fbx", "glb", "png", "json"):
            shutil.copyfile(os.path.join(work, ch.name + "." + ext), os.path.join(out, ch.name + "." + ext))


def _build(ch, specs, out):
    rng = random.Random(7)
    allv = [v for p in ch.pieces.values() for v in p.verts]
    zmin = min(v.z for v in allv)
    zmax = max(v.z for v in allv)
    k = ch.height / (zmax - zmin)
    shift = Vector((0, 0, -zmin))

    def fit(v):
        return (v + shift) * k

    for p in ch.pieces.values():
        p.verts = [fit(v) for v in p.verts]
    ch.joints = {n: fit(j) for n, j in ch.joints.items()}

    slots = {kind: bpy.data.materials.new(kind) for kind in specs}
    objects = [make_object(n, p, slots, rng) for n, p in ch.pieces.items() if p.faces]
    spills = []
    for points, radius, col, strength in ch.spills:
        spills.append(([fit(Vector(q)) for q in points], radius * k, col, strength))

    # read before the bake, which puts its own materials in the slots
    glow_kinds = {k: v["glow"] for k, v in specs.items() if v.get("glow")}
    for o in objects:
        strength = max((glow_kinds.get(m.name, 0) for m in o.data.materials), default=0)
        if strength:
            o["glow"] = strength

    png = os.path.join(out, ch.name + ".png")
    shade.unwrap(objects, ch.size, [o for o in objects if o.get("glow")] if ch.small_glow else (), ch.texel)
    atlas = shade.bake_atlas(objects, specs, ch.size, png, spills)
    if KEEP_ATLAS:
        # baked all the same, so that the rest of the export goes exactly as in a plain build
        shutil.copyfile(os.path.join(ROOT, "assets", "models", ch.name, ch.name + ".png"), png)
        bpy.data.images.remove(atlas)
        atlas = bpy.data.images.load(png)
        atlas.name = ch.name

    final = bpy.data.materials.new(ch.name)
    final.use_nodes = True
    bsdf = final.node_tree.nodes["Principled BSDF"]
    bsdf.inputs["Roughness"].default_value = 0.85
    tex = final.node_tree.nodes.new("ShaderNodeTexImage")
    tex.image = atlas
    final.node_tree.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
    for o in objects:
        o.data.materials.clear()
        o.data.materials.append(final)
        for poly in o.data.polygons:
            poly.material_index = 0
        o.data.attributes.remove(o.data.attributes["tint"])
    for m in list(bpy.data.materials):
        if m != final:
            bpy.data.materials.remove(m)
    for im in list(bpy.data.images):
        if im != atlas:
            bpy.data.images.remove(im)

    for o in objects:
        joint = ch.joints.get(o.name, Vector())
        o.data.transform(Matrix.Translation(-joint))
        o.location = joint
        o["parent_part"] = ch.parents.get(o.name, "")
    bpy.context.view_layer.update()

    info = {
        "name": ch.name,
        "height": ch.height,
        "units": "studs",
        "note": "roblox = (-x, z, y) of blender; positions are relative to the point between the feet",
        "joints": {},
        "triangles": {},
    }
    for o in objects:
        j = o.location
        info["joints"][o.name] = {
            "parent": ch.parents.get(o.name) or None,
            "blender": [round(c, 3) for c in j],
            "roblox": [round(-j.x, 3), round(j.z, 3), round(j.y, 3)],
            "glow": bool(o.get("glow")),
        }
        info["triangles"][o.name] = len(o.data.polygons)
    info["total_triangles"] = sum(info["triangles"].values())
    with open(os.path.join(out, ch.name + ".json"), "w") as f:
        json.dump(info, f, indent=1)

    blend = os.path.join(out, ch.name + ".blend")
    atlas.filepath = png
    bpy.context.preferences.filepaths.save_version = 0
    bpy.ops.wm.save_as_mainfile(filepath=blend, compress=True)
    atlas.filepath = "//" + ch.name + ".png"
    bpy.ops.wm.save_as_mainfile(filepath=blend, compress=True)
    atlas.filepath = png
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.export_scene.fbx(
        filepath=os.path.join(out, ch.name + ".fbx"), use_selection=True, object_types={"MESH"},
        axis_forward="Z", axis_up="Y", bake_space_transform=True, apply_unit_scale=True,
        apply_scale_options="FBX_SCALE_ALL", mesh_smooth_type="FACE", add_leaf_bones=False,
        bake_anim=False, path_mode="COPY", embed_textures=True)
    bpy.ops.export_scene.gltf(filepath=os.path.join(out, ch.name + ".glb"), export_format="GLB",
                              use_selection=True, export_extras=False)
    print("BUILT", ch.name, "tris", info["total_triangles"], info["triangles"])
