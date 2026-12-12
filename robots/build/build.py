"""blender -b --factory-startup --python robots/build/build.py -- [robot ids]

Builds each robot, writes models/<id>.glb and renders/<id>.png, and records
progress in status/models.json."""
import datetime
import json
import math
import os
import pathlib
import sys
import traceback

import bpy
from mathutils import Vector as V

HERE = pathlib.Path(__file__).resolve().parent
ROBOTS, STATUS = HERE.parent, HERE.parent.parent / "status" / "models.json"
sys.path.insert(0, str(HERE))
import designs
import motion
from parts import FPS, Robot, lin


def mark(rid, status, tris=0, note=""):
    d = json.loads(STATUS.read_text()) if STATUS.exists() else {}
    d[rid] = {"status": status, "triangles": tris, "updated": datetime.datetime.now().astimezone().isoformat(timespec="seconds"), "note": note}
    t = STATUS.with_suffix(".tmp")
    t.write_text(json.dumps(d, indent=2))
    os.replace(t, STATUS)


def studio():
    sc = bpy.context.scene
    sc.render.engine = "BLENDER_EEVEE"
    sc.render.resolution_x = sc.render.resolution_y = 640
    sc.render.film_transparent = True
    sc.view_settings.view_transform = "Standard"
    w = bpy.data.worlds.new("W")
    w.use_nodes = True
    w.node_tree.nodes["Background"].inputs[0].default_value = (.75, .82, 1, 1)
    w.node_tree.nodes["Background"].inputs[1].default_value = .55
    sc.world = w
    for rot, e in (((50, 0, 35), 2.6), ((60, 0, -60), 1.0), ((-50, 0, 170), 1.6)):
        l = bpy.data.lights.new("Sun", "SUN")
        l.energy = e
        o = bpy.data.objects.new("Sun", l)
        o.rotation_euler = [math.radians(x) for x in rot]
        sc.collection.objects.link(o)
    cam = bpy.data.objects.new("Cam", bpy.data.cameras.new("Cam"))
    cam.data.lens = 70
    sc.collection.objects.link(cam)
    sc.camera = cam
    return cam


def shoot(cam, root, path, d=(.62, -1, .38), aspect=1):
    pts = [c.matrix_world @ v.co for c in root.children_recursive if c.type == "MESH" for v in c.data.vertices]
    mid = V([(min(p[i] for p in pts) + max(p[i] for p in pts)) / 2 for i in range(3)])
    d = V(d).normalized()
    cam.rotation_euler = (-d).to_track_quat("-Z", "Y").to_euler()
    bpy.context.view_layer.update()
    q = cam.matrix_world.to_3x3().inverted()
    f = 2 * 70 / 36 * 1.06
    cam.location = mid + d * max(max(abs(v.x), abs(v.y) * aspect) * f + v.z for v in (q @ (p - mid) for p in pts))
    bpy.context.scene.render.filepath = str(path)
    bpy.ops.render.render(write_still=True)


def check_clip(path, moves):
    """Every part must move in one clip: the page plays one, and parts outside it would stand still."""
    data = path.read_bytes()
    gltf = json.loads(data[20:20 + int.from_bytes(data[12:16], "little")])
    clips = gltf.get("animations", [])
    if len(clips) != 1:
        raise ValueError(f"{len(clips)} clips in the file instead of 1")
    moving = {gltf["nodes"][c["target"]["node"]].get("extras", {}).get("part") for c in clips[0]["channels"]}
    start = {n: moves.world(n, 0) for n in moves.parts}
    still = [n for n in moves.parts if n not in moving and any(
        max(abs(a - b) for x, y in zip(moves.world(n, k / 8), start[n]) for a, b in zip(x, y)) > .01 for k in range(1, 8))]
    if still:
        raise ValueError(f"parts that do not move in the file: {still}")


def main():
    roster = json.loads((ROBOTS / "robots.json").read_text())
    want = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    bpy.ops.wm.read_factory_settings(use_empty=True)
    cam, bad = studio(), 0
    for r in roster:
        if want and r["id"] not in want:
            continue
        mark(r["id"], "building")
        try:
            rb = Robot(r["colors"])
            getattr(designs, r["id"].replace("-", "_"))(rb)
            moves = getattr(motion, r["id"])(rb)
            root, tris, size = rb.finish(r["id"], r["height_studs"], motion=moves)
            sc = bpy.context.scene
            sc.render.fps, sc.frame_start, sc.frame_end = FPS, 0, round(moves.secs * FPS)
            root["go"] = [x * size.z / rb.height for x in moves.go]
            sc.frame_set(0)
            bpy.context.view_layer.update()
            tmp = ROBOTS / "renders" / f".{r['id']}.png"
            shoot(cam, root, tmp)
            os.replace(tmp, ROBOTS / "renders" / f"{r['id']}.png")
            bpy.ops.object.select_all(action="DESELECT")
            for o in (root, *root.children_recursive):
                o.select_set(True)
            tmp = ROBOTS / "models" / f".{r['id']}.glb"
            bpy.ops.export_scene.gltf(filepath=str(tmp), export_format="GLB", use_selection=True, export_yup=True, export_extras=True, export_animations=True, export_animation_mode="SCENE", export_anim_scene_split_object=False, export_force_sampling=True, export_optimize_animation_size=False)
            check_clip(tmp, moves)
            os.replace(tmp, ROBOTS / "models" / f"{r['id']}.glb")
            over = "OVER BUDGET " if tris > 5000 else ""
            print(f"OK {r['id']:13} {moves.kind:8} parts={len(moves.parts)} {over}tris={tris} size={size.x:.1f}x{size.y:.1f}x{size.z:.1f} want_h={r['height_studs']}")
            mark(r["id"], "done", tris)
            r["moves"] = moves.kind
            for o in (*root.children_recursive, root):
                bpy.data.objects.remove(o, do_unlink=True)
        except Exception as e:
            bad += 1
            traceback.print_exc()
            mark(r["id"], "failed", 0, str(e)[:200])
    (ROBOTS / "moves.json").write_text(json.dumps({r["id"]: r["moves"] for r in roster if "moves" in r} if not want else {**json.loads((ROBOTS / "moves.json").read_text()), **{r["id"]: r["moves"] for r in roster if "moves" in r}}, indent=1) + "\n")
    print("FAILED", bad)


if __name__ == "__main__":
    main()
