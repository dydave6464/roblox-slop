"""blender -b --factory-startup --python cores/build/export_roblox.py -- [names]

Writes cores/roblox/<name>.glb and <name>.json for the biome shapes ("core-forest") and the event
pieces ("event-storm"), in the same form as robots/build/export_roblox.py. 1 Blender unit is 1 stud.
In a biome shape the meshes _Primary, _Secondary and _Glow get the colours of the rarity.
Extra in an event's json: "until": last tier a part is shown in; "restart": parts that must not be
smoothed from the last frame to the first."""
import importlib.util
import pathlib
import sys

import bmesh
import bpy
from mathutils import Matrix

ROOT = pathlib.Path(__file__).resolve().parents[2]
sys.path[:0] = [str(ROOT / "robots/build"), str(ROOT / "cores/build")]
import motion
from parts import Robot

BASE = motion.Moves.__init__
def init(self, *a, **k):
    BASE(self, *a, **k); self.jumps, self.restart, self.until = set(), set(), {}
motion.Moves.__init__ = init
import biome_shapes
import event_pieces
spec = importlib.util.spec_from_file_location("robot_export", ROOT / "robots/build/export_roblox.py")
rx = importlib.util.module_from_spec(spec); spec.loader.exec_module(rx)

COLOURS = {"primary": "#2b2438", "secondary": "#7a2f5c", "glow": "#ff3d81"}


def build(r, name, m):
    """Like Robot.finish, but at its own size and place: the core's middle stays the middle."""
    for s in r.shapes:
        s.measure()
    r.mat = Matrix.Rotation(3.14159265358979, 4, "Z")
    root = bpy.data.objects.new(name, None); bpy.context.scene.collection.objects.link(root)
    joints = r._joints(root, m, r.mat)
    names = {r.c[k]: n for k, n in (("p", "Primary"), ("s", "Secondary"), ("g", "Glow"), ("d", "Dark"), ("w", "White"))}
    for i, (col, bm) in enumerate(r.bm.items()):
        bm.transform(r.mat); bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        part = names.get(col, f"Extra{i}"); mt = r._material(f"{name}_{part}", col); owner = bm.verts.layers.int["part"]
        for s in r.shapes:
            if r.c.get(s.m, s.m) == col:
                for v in s.verts:
                    v[owner] = s.part
        for k, joint in enumerate(joints):
            p = bm.copy(); layer = p.verts.layers.int["part"]
            bmesh.ops.delete(p, geom=[v for v in p.verts if v[layer] != k], context="VERTS")
            if p.verts:
                p.transform(Matrix.Translation(-joint.location)); r._object(f"{name}_{joint['part']}_{part}", p, mt, joint)
            p.free()
        bm.free()
    return root


def main():
    want = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    out = ROOT / "cores/roblox"; out.mkdir(exist_ok=True)
    for kind, table in (("core", biome_shapes.SHAPES), ("event", event_pieces.EVENTS)):
        for key, make in table.items():
            name = f"{kind}-{key}"
            if want and name not in want:
                continue
            bpy.ops.wm.read_factory_settings(use_empty=True)
            r = Robot(COLOURS); m = make(r) or motion.Moves("Float", 1 / 24)
            root = build(r, name, m)
            most = max(sum(len(p.vertices) - 2 for p in o.data.polygons) for o in root.children_recursive if o.type == "MESH")
            data = rx.pack(r, m, root)
            if key == "storm":  # nothing in it jumps, so every second frame is enough: the game glides between them
                data["moves"] = {n: [x for f in range(0, data["frames"], 2) for x in v[f * 7:f * 7 + 7]] for n, v in data["moves"].items()}
                data["frames"], data["fps"] = data["frames"] // 2, data["fps"] / 2
            data["jumps"], data["restart"], data["until"] = sorted(m.jumps), sorted(m.restart - m.jumps), m.until
            rx.write_shapes(out / f"{name}.glb", root); rx.write(out / f"{name}.json", data)
            print("SIZE", name, "biggest mesh", most)


main()
