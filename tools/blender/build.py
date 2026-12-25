"""Blender -b --python tools/blender/build.py -- [--keep-atlas] <character> [...]"""
import importlib
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
sys.dont_write_bytecode = True

import bpy  # noqa: E402

import rig  # noqa: E402

args = sys.argv[sys.argv.index("--") + 1:]
rig.KEEP_ATLAS = "--keep-atlas" in args
for name in (a for a in args if a != "--keep-atlas"):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    importlib.import_module(name).main()
