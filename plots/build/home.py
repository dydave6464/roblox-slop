"""blender -b --factory-startup --python plots/build/home.py

Pictures of the 200 x 200 land with robots at the size they have in the game.
The robots, the red team spots and the figures are only there for the picture."""
import importlib.util
import math
import pathlib
import random
import sys

import bpy
from mathutils import Matrix, Vector as V

spec = importlib.util.spec_from_file_location("plot_build", pathlib.Path(__file__).with_name("build.py"))
b = importlib.util.module_from_spec(spec)
spec.loader.exec_module(b)
P, OUT = b.plots, b.ROOT / "plots/renders"
GAME_SIZE = 2  # robots in the game are twice as big as their models
WALKING = ["kettlebop", "cuckoolegs", "plowbert", "yetiblade", "rollalog", "stingjet",
           "glaciostag", "twirlina", "calderox", "snipsnap", "springhopper", "beamantis"]
FIGHTING = ["prismoth", "novawyrm", "astrolarch"]


def add_robot(root, rid, at, turn):
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=str(b.ROOT / f"robots/models/{rid}.glb"))
    bpy.context.view_layer.update()
    new = [o for o in bpy.data.objects if o not in before]
    for o in new:
        if o.type == "MESH":
            o.data = o.data.copy()
            m = Matrix.Translation(at) @ Matrix.Rotation(turn, 4, "Z") @ Matrix.Scale(GAME_SIZE, 4) @ o.matrix_world
            o.animation_data_clear()
            o.data.transform(m)
            o.parent, o.matrix_world = None, Matrix.Identity(4)
            o.parent = root
    for o in new:
        if o.type != "MESH":
            bpy.data.objects.remove(o, do_unlink=True)


bpy.ops.wm.read_factory_settings(use_empty=True)
cam = b.robot_build.studio()
sc = bpy.context.scene
sc.render.resolution_x, sc.render.resolution_y = 1500, 1000
sc.render.film_transparent = False
cam.data.clip_end = 5000
c = b.COLORS["charging-station"]
r = b.Robot({"primary": c[0], "secondary": c[1], "glow": c[2]})
r.box("p", (0, 0, -.5), (P.HOME, P.HOME, 1), bev=0)
P.charging_home(r)
P.charging_dock(r, P.MACHINE, (0, -1))
for x, y in P.TEAM:
    r.cyl("#ff3b5c", (x, y, 0), (x, y, .3), 10, n=40)
    r.cyl("#3a2430", (x, y, .3), (x, y, .4), 9.3, n=40)
P.person(r, 13, 82)
P.person(r, -30, 10)
lo, hi = r.bounds()
assert max(-lo.x, hi.x, -lo.y, hi.y) <= P.HOME / 2 + .5, f"outside the land: {lo} {hi}"
mid = V(((lo.x + hi.x) / 2, (lo.y + hi.y) / 2, lo.z))
root, tris, size = r.finish("charging-home", hi.z - lo.z, 1e9)


def spot(x, y, z):  # finish turns the model round and puts it on its middle
    return V((-(x - mid.x), -(y - mid.y), z - mid.z))


random.seed(5)
taken = [(V((*P.MACHINE, 0)), 24)]
for rid in WALKING:
    for _ in range(5000):
        p = V((random.uniform(-80, 80), random.uniform(-32, 82), 0))
        if all((p - q).magnitude > d + 12 for q, d in taken):
            break
    taken.append((p, 12))
    add_robot(root, rid, spot(p.x, p.y, 0), random.uniform(0, 2 * math.pi))
for (x, y), rid in zip(P.TEAM, FIGHTING):
    add_robot(root, rid, spot(x, y, .4), 0)
bpy.context.view_layer.update()
print("TRIANGLES with team spots and figures", tris)
b.robot_build.shoot(cam, root, OUT / "charging-home.png", (.5, -1, .72), 1.5)
b.robot_build.shoot(cam, root, OUT / "charging-home-top.png", (0, -.02, 1), 1.5)
