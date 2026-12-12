"""blender -b --factory-startup --python biomes/build/export_roblox.py

Writes one file per biome with each kind of scenery once, and pieces.json:
for every mesh its box centre, size, colour and glow. tools/build_biomes.py uses both."""
import importlib.util
import json
import pathlib

import bpy

spec = importlib.util.spec_from_file_location("biome_build", pathlib.Path(__file__).with_name("build.py"))
b = importlib.util.module_from_spec(spec)
spec.loader.exec_module(b)
out, info = b.ROOT / "biomes/roblox", {}
for biome, d in json.loads((b.ROOT / "biomes/layout.json").read_text()).items():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    info[biome] = {}
    for prop in sorted({p["prop"] for p in d["pieces"]}):
        r = b.rb.Robot(b.COLORS)
        getattr(b.props, prop)(r)
        boxes = []
        for col, bm in r.bm.items():
            vs = [v.co for v in bm.verts]
            lo, hi = [min(v[i] for v in vs) for i in range(3)], [max(v[i] for v in vs) for i in range(3)]
            boxes.append((col, [(p + q) / 2 for p, q in zip(lo, hi)], [q - p for p, q in zip(lo, hi)]))
        lo, hi = r.bounds()
        root, _, _ = r.finish(prop, hi.z - lo.z, 1e9)
        assert len(root.children) == len(boxes)
        names = list(r.bm)
        fixed = {r.c[k]: n for k, n in (("p", "Primary"), ("s", "Secondary"), ("g", "Glow"), ("d", "Dark"), ("w", "White"))}
        info[biome][prop] = {f"{prop}_{fixed.get(c, f'Extra{names.index(c)}')}": {"center": ce, "size": si, "color": c.lstrip("*"), "glow": c.startswith("*")} for c, ce, si in boxes}
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.export_scene.gltf(filepath=str(out / f"{biome}.glb"), export_format="GLB", use_selection=True, export_yup=True)
    print("BIOME", biome, sum(len(p) for p in info[biome].values()), "meshes")
(out / "pieces.json").write_text(json.dumps(info, indent=1))
