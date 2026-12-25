"""blender -b --factory-startup --python tools/blender/wings/build.py -- <wing> <out folder> [palette,palette] [view,view]
views: behind, quarter, side, poses (all four by default), backquarter, top, close, black (outline), behind@Tip:1.2 (1.2 studs round a point)
or: ... -- <wing> <out folder> export=<assets/models>"""
import importlib
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
sys.dont_write_bytecode = True

import bpy  # noqa: E402

import kit as kitlib  # noqa: E402

name, out, *rest = sys.argv[sys.argv.index("--") + 1:]
bpy.ops.wm.read_factory_settings(use_empty=True)
module = importlib.import_module(name)
w = kitlib.Wing(name, getattr(module, "PAIR", 9000))
module.build(w)
w.finish(out)
if rest and rest[0].startswith("export="):
    w.export(rest[0].split("=", 1)[1])
elif rest:
    w.pictures(out, rest[0].split(","), rest[1].split(",") if len(rest) > 1 else ("behind", "quarter", "side", "poses"))
