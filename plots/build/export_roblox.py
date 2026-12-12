"""blender -b --factory-startup --python plots/build/export_roblox.py

Writes the pieces for Roblox, without the ground and the sample robots, and
pieces.json: centre of each piece's box in design coordinates."""
import json
import pathlib
import sys

import bpy

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
import importlib.util
spec = importlib.util.spec_from_file_location("plot_build", pathlib.Path(__file__).with_name("build.py"))
b = importlib.util.module_from_spec(spec)
spec.loader.exec_module(b)

out, info = b.ROOT / "plots/roblox", {}
bpy.ops.wm.read_factory_settings(use_empty=True)
c = b.COLORS["charging-station"]
for name, fn in (("charging-base", b.plots.charging_base), ("charging-dock", b.plots.charging_dock), ("charging-home", b.plots.charging_home)):
    r = b.Robot({"primary": c[0], "secondary": c[1], "glow": c[2]})
    fn(r)
    lo, hi = r.bounds()
    root, tris, size = r.finish(name, hi.z - lo.z, 1e9)
    info[name] = {"center": [(lo.x + hi.x) / 2, (lo.y + hi.y) / 2, (lo.z + hi.z) / 2], "size": list(size), "triangles": tris, "meshes": len(root.children)}
    bpy.ops.object.select_all(action="DESELECT")
    for o in (root, *root.children):
        o.select_set(True)
    bpy.ops.export_scene.gltf(filepath=str(out / f"{name}.glb"), export_format="GLB", use_selection=True, export_yup=True)
(out / "pieces.json").write_text(json.dumps(info, indent=2))
print("PIECES", json.dumps(info))
