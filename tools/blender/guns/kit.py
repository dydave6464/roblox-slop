"""Shared kit of the six guns: pieces in five colour slots, export numbers, pictures in wing colours.

Axes: +X muzzle, +Z up, Y sideways; 1 unit = 1 stud; the origin is the middle of the right hand on the grip.
A gun module has NAME, build(kit) and is run by build.py. Every piece is one mesh in one slot.
"""
import json
import math
import os

import bmesh
import bpy
from mathutils import Matrix, Vector

SLOTS = ("body", "second", "metal", "light", "glass")
METAL = (58, 62, 74)
# wing -> c1, c2, edge as the game shows them (WingVisuals LOOKS; edge after glowColor)
PALETTES = {
    "inferno": ((115, 46, 34), (58, 28, 26), (204, 64, 16)),
    "magma": ((88, 52, 42), (48, 32, 30), (204, 96, 16)),
    "nebula": ((50, 190, 225), (255, 90, 200), (204, 82, 177)),
    "mechanical": ((80, 88, 102), (50, 55, 68), (204, 136, 40)),
    "advanced_mechanical": ((90, 100, 122), (45, 50, 66), (48, 136, 204)),
    "fire": ((235, 90, 25), (150, 40, 20), (204, 176, 72)),
    "phoenix": ((235, 100, 30), (200, 40, 25), (204, 162, 76)),
    "crystal_wings": ((120, 190, 255), (70, 110, 210), (82, 163, 204)),
    "diamond": ((205, 232, 250), (130, 175, 230), (82, 155, 204)),
    "ancient_shard": ((110, 225, 205), (50, 120, 130), (204, 176, 82)),
    "void": ((14, 8, 28), (8, 5, 18), (120, 56, 204)),
    "galaxy": ((20, 12, 52), (10, 6, 30), (82, 98, 204)),
    "starter": ((78, 84, 96), (46, 50, 60), (72, 115, 180)),
    "ember": ((105, 58, 44), (55, 34, 30), (204, 88, 24)),
    "hellfire": ((130, 38, 28), (58, 24, 22), (204, 104, 24)),
    "ancient_magma": ((105, 62, 46), (45, 30, 28), (204, 136, 32)),
    "solar": ((240, 170, 40), (200, 80, 20), (204, 160, 72)),
    "shard": ((150, 215, 255), (90, 140, 200), (82, 176, 204)),
    "prismatic": ((190, 215, 255), (150, 110, 230), (128, 82, 204)),
    "geode": ((170, 110, 240), (80, 50, 150), (157, 82, 204)),
    "pathfinder": ((244, 244, 250), (214, 148, 38), (204, 146, 82)),
    "frost": ((222, 240, 250), (84, 132, 184), (82, 172, 204)),
    "frozen": ((184, 222, 246), (42, 62, 124), (72, 160, 204)),
    "absolute_zero": ((226, 242, 255), (52, 100, 204), (64, 120, 204)),
    "glacier": ((204, 232, 250), (30, 66, 124), (74, 196, 204)),
    "aurora": ((164, 255, 222), (66, 74, 138), (70, 204, 142)),
    "ancient_frost": ((196, 222, 238), (78, 88, 108), (204, 148, 64)),
    "spore": ((200, 170, 70), (74, 44, 84), (170, 204, 74)),
    "venom": ((14, 42, 66), (150, 44, 180), (112, 204, 34)),
    "pandemic": ((78, 34, 110), (34, 20, 44), (176, 204, 30)),
    "blight": ((86, 78, 70), (104, 104, 46), (204, 190, 60)),
    "hydra": ((132, 158, 62), (56, 30, 80), (204, 178, 36)),
    "ancient_toxic": ((176, 128, 56), (50, 50, 44), (88, 204, 52)),
    "comet": ((64, 86, 110), (228, 194, 134), (82, 168, 204)),
    "starlight": ((209, 218, 232), (62, 68, 124), (82, 114, 204)),
    "supernova": ((222, 229, 240), (178, 44, 122), (204, 148, 82)),
    "eclipse": ((26, 23, 33), (80, 80, 82), (204, 122, 44)),
    "ancient_star": ((198, 144, 70), (36, 50, 118), (82, 169, 204)),
    "seraph": ((250, 243, 228), (216, 156, 58), (204, 52, 38)),
    "fortune": ((250, 190, 62), (128, 14, 28), (204, 174, 82)),
}


def _linear(rgb):
    return tuple((c / 255 / 12.92) if c / 255 <= 0.04045 else ((c / 255 + 0.055) / 1.055) ** 2.4 for c in rgb) + (1.0,)


class Kit:
    def __init__(self, name):
        self.name = name
        self.objects = []
        self.points = {}
        self.materials = {}
        for slot in SLOTS:
            m = bpy.data.materials.new(slot)
            m.use_nodes = True
            self.materials[slot] = m

    # ---- making pieces
    def _object(self, name, slot, bm, bevel, segments):
        assert slot in SLOTS, slot
        bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        mesh = bpy.data.meshes.new(name)
        bm.to_mesh(mesh)
        bm.free()
        ob = bpy.data.objects.new(name, mesh)
        ob["slot"] = slot
        bpy.context.scene.collection.objects.link(ob)
        mesh.materials.append(self.materials[slot])
        if bevel > 0:
            mod = ob.modifiers.new("bevel", "BEVEL")
            mod.width, mod.segments, mod.limit_method, mod.angle_limit = bevel, segments, "ANGLE", math.radians(28)
            mod.harden_normals = True
        self.objects.append(ob)
        return ob

    def plate(self, name, slot, outline, width, y=0.0, bevel=0.03, segments=1, taper=1.0):
        """A side outline [(x, z), ...] pushed out to `width` along Y, centred on y; taper < 1 narrows the outer faces."""
        bm = bmesh.new()
        cx = sum(p[0] for p in outline) / len(outline)
        cz = sum(p[1] for p in outline) / len(outline)
        rings = []
        for side in (-1, 1):
            rings.append([bm.verts.new((cx + (x - cx) * taper, y + side * width / 2, cz + (z - cz) * taper)) for x, z in outline])
        n = len(outline)
        bm.faces.new(rings[0])
        bm.faces.new(list(reversed(rings[1])))
        for i in range(n):
            bm.faces.new((rings[0][i], rings[1][i], rings[1][(i + 1) % n], rings[0][(i + 1) % n]))
        return self._object(name, slot, bm, bevel, segments)

    def lathe(self, name, slot, profile, sides=12, y=0.0, z=0.0, bevel=0.0, hole=0.0, turn=0.0, squash=1.0):
        """Round piece along X: profile [(x, radius), ...]; hole: radius of a bore through it; squash: height / width."""
        bm = bmesh.new()

        def ring(x, r):
            return [bm.verts.new((x, y + math.cos(turn + 2 * math.pi * i / sides) * r,
                                  z + math.sin(turn + 2 * math.pi * i / sides) * r * squash)) for i in range(sides)]

        rings = [ring(x, r) for x, r in profile]
        if hole:
            rings += [ring(x, hole) for x, _ in (profile[-1], profile[0])]
            rings.append(rings[0])
        for a, b in zip(rings, rings[1:]):
            for i in range(sides):
                bm.faces.new((a[i], a[(i + 1) % sides], b[(i + 1) % sides], b[i]))
        if not hole:
            bm.faces.new(rings[0])
            bm.faces.new(list(reversed(rings[-1])))
        return self._object(name, slot, bm, bevel, 1)

    def join(self, name, *objects):
        """Several pieces of one slot become one."""
        assert len({o["slot"] for o in objects}) == 1
        for o in objects:
            self._apply(o)
        bm = bmesh.new()
        for o in objects:
            bm.from_mesh(o.data)
        slot = objects[0]["slot"]
        for o in objects:
            self.objects.remove(o)
            bpy.data.objects.remove(o)
        mesh = bpy.data.meshes.new(name)
        bm.to_mesh(mesh)
        bm.free()
        ob = bpy.data.objects.new(name, mesh)
        ob["slot"] = slot
        mesh.materials.append(self.materials[slot])
        bpy.context.scene.collection.objects.link(ob)
        self.objects.append(ob)
        return ob

    def move(self, ob, offset=(0, 0, 0), turn=(0, 0, 0), about=(0, 0, 0)):
        """Turns (degrees about X, Y, Z through `about`) and shifts a piece."""
        self._apply(ob)
        m = Matrix.Translation(Vector(offset) + Vector(about))
        for axis, deg in zip("XYZ", turn):
            m = m @ Matrix.Rotation(math.radians(deg), 4, axis)
        ob.data.transform(m @ Matrix.Translation(-Vector(about)))
        return ob

    def mirror(self, ob, name):
        """The same piece on the other side (Y)."""
        self._apply(ob)
        bm = bmesh.new()
        bm.from_mesh(ob.data)
        bmesh.ops.scale(bm, vec=(1, -1, 1), verts=bm.verts)
        return self._object(name, ob["slot"], bm, 0, 1)

    def point(self, name, x, y, z):
        """Muzzle, LeftGrip, Cell (where the mutation sits)."""
        self.points[name] = (x, y, z)

    def _apply(self, ob):
        if ob.modifiers:
            dg = bpy.context.evaluated_depsgraph_get()
            mesh = bpy.data.meshes.new_from_object(ob.evaluated_get(dg))
            ob.modifiers.clear()
            ob.data = mesh

    # ---- results
    def finish(self, out):
        assert {"Muzzle", "LeftGrip", "Cell"} <= set(self.points), "points missing"
        pieces, total = [], 0
        for ob in self.objects:
            self._apply(ob)
            ob.data.calc_loop_triangles()
            tris = len(ob.data.loop_triangles)
            total += tris
            co = [v.co for v in ob.data.vertices]
            lo = [min(c[i] for c in co) for i in range(3)]
            hi = [max(c[i] for c in co) for i in range(3)]
            pieces.append({"name": ob.name, "slot": ob["slot"], "tris": tris,
                           "centre": [round((a + b) / 2, 4) for a, b in zip(lo, hi)],
                           "size": [round(b - a, 4) for a, b in zip(lo, hi)]})
        data = {"name": self.name, "tris": total, "points": self.points, "pieces": pieces}
        os.makedirs(out, exist_ok=True)
        with open(os.path.join(out, self.name + ".json"), "w") as f:
            json.dump(data, f, indent=1)
        print("GUN", self.name, "pieces", len(pieces), "tris", total)
        assert total <= 6000 and len(pieces) <= 24, "too heavy"

    def export(self, folder):
        """<folder>/gun_<name>/gun_<name>.fbx, pieces as separate meshes, no materials or pictures inside."""
        out = os.path.join(folder, "gun_" + self.name)
        os.makedirs(out, exist_ok=True)
        bpy.ops.object.select_all(action="DESELECT")
        for ob in self.objects:
            self._apply(ob)
            ob.data.materials.clear()
            bm = bmesh.new()
            bm.from_mesh(ob.data)
            bmesh.ops.triangulate(bm, faces=bm.faces)  # here, where hollow outlines are cut right
            bm.to_mesh(ob.data)
            bm.free()
            ob.select_set(True)
        bpy.ops.export_scene.fbx(
            filepath=os.path.join(out, "gun_" + self.name + ".fbx"), use_selection=True, object_types={"MESH"},
            axis_forward="Z", axis_up="Y", bake_space_transform=True, apply_unit_scale=True,
            apply_scale_options="FBX_SCALE_ALL", mesh_smooth_type="FACE", add_leaf_bones=False,
            bake_anim=False, path_mode="STRIP", embed_textures=False)
        print("EXPORTED", self.name)

    # ---- pictures
    def paint(self, palette):
        c1, c2, edge = PALETTES[palette]
        for slot, rgb, metallic, rough, glow, alpha in (
            ("body", c1, 0.35, 0.42, 0, 1), ("second", c2, 0.45, 0.4, 0, 1), ("metal", METAL, 0.8, 0.36, 0, 1),
            ("light", edge, 0, 0.5, 2.6, 1), ("glass", edge, 0, 0.12, 0.5, 0.45)):
            bsdf = self.materials[slot].node_tree.nodes["Principled BSDF"]
            bsdf.inputs["Base Color"].default_value = _linear(rgb)
            bsdf.inputs["Metallic"].default_value = metallic
            bsdf.inputs["Roughness"].default_value = rough
            bsdf.inputs["Emission Color"].default_value = _linear(rgb)
            bsdf.inputs["Emission Strength"].default_value = glow
            bsdf.inputs["Alpha"].default_value = alpha

    def pictures(self, out, palettes, views=("quarter", "side", "back"), size=(1100, 620)):
        scene = bpy.context.scene
        scene.render.engine = "BLENDER_EEVEE_NEXT" if "BLENDER_EEVEE_NEXT" in {
            i.identifier for i in bpy.types.RenderSettings.bl_rna.properties["engine"].enum_items} else "BLENDER_EEVEE"
        scene.render.resolution_x, scene.render.resolution_y = size
        scene.view_settings.view_transform = "Standard"
        world = bpy.data.worlds.new("w")
        scene.world = world
        world.use_nodes = True
        world.node_tree.nodes["Background"].inputs[0].default_value = (0.10, 0.12, 0.2, 1)
        world.node_tree.nodes["Background"].inputs[1].default_value = 1.1
        for loc, power, colour in (((3, -6, 6), 700, (1, 0.96, 0.9)), ((-5, 5, 4), 500, (0.55, 0.7, 1)), ((1, -4, -4), 160, (0.7, 0.6, 1))):
            light = bpy.data.lights.new("l", "AREA")
            light.energy, light.size, light.color = power, 4, colour
            ob = bpy.data.objects.new("l", light)
            ob.location = loc
            ob.rotation_euler = (-Vector(loc)).to_track_quat("-Z", "Y").to_euler()
            scene.collection.objects.link(ob)
        co = [ob.matrix_world @ v.co for ob in self.objects for v in ob.data.vertices]
        lo = Vector([min(c[i] for c in co) for i in range(3)])
        hi = Vector([max(c[i] for c in co) for i in range(3)])
        mid, reach = (lo + hi) / 2, (hi - lo).length
        cam = bpy.data.cameras.new("c")
        cam.lens = 60
        eye = bpy.data.objects.new("c", cam)
        scene.collection.objects.link(eye)
        scene.camera = eye
        ways = {"quarter": (0.62, -1, 0.42), "side": (0, -1, 0.02), "back": (-1, -0.45, 0.5), "front": (1, -0.55, 0.2), "top": (0, -0.3, 1)}
        for palette in palettes:
            self.paint(palette)
            for view in views:
                way = Vector(ways[view]).normalized()
                eye.location = mid + way * reach * 1.95
                eye.rotation_euler = (-way).to_track_quat("-Z", "Y").to_euler()
                scene.render.filepath = os.path.join(out, f"{self.name}-{palette}-{view}.png")
                bpy.ops.render.render(write_still=True)
