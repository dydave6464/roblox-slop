"""blender -b --factory-startup --python tools/blender/guns/build.py -- <gun> <out folder> [palette,palette] [view,view]
or: ... -- <gun> <out folder> export=<assets/models>"""
import importlib
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
sys.dont_write_bytecode = True

import bpy  # noqa: E402

import kit as kitlib  # noqa: E402

gun, out, *rest = sys.argv[sys.argv.index("--") + 1:]
bpy.ops.wm.read_factory_settings(use_empty=True)
k = kitlib.Kit(gun)
importlib.import_module(gun).build(k)
k.finish(out)
if rest and rest[0].startswith("export="):
    k.export(rest[0].split("=", 1)[1])
elif rest:
    k.pictures(out, rest[0].split(","), rest[1].split(",") if len(rest) > 1 else ("quarter", "side", "back"))
