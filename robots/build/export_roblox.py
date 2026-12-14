"""blender -b --factory-startup --python robots/build/export_roblox.py -- [robot ids]

Writes for every robot robots/roblox/<id>.glb (each moving part as its own meshes, standing
still) and <id>.json: where every mesh belongs, its colour, and the movement of every part.
tools/build_robots.py puts both in the place. Everything is in Roblox space: the feet are the
centre, up is +Y and the robot looks at -Z.

In "moves" every part has 7 whole numbers a frame: where its joint ("pivots") is x 1000, then
how it is turned, a quaternion x 10000. "blinks": how a part that is the light of an eye moves from its
joint when the eye is shut, in the same 7 numbers. Parts in "jumps" must not be smoothed between frames."""
import json
import pathlib
import sys

import bpy
from mathutils import Matrix

HERE = pathlib.Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
import designs
import motion
from eyes import shut
from parts import FPS, Robot

# Blender's axes to Roblox's, as the Roblox importer turns them
TO_ROBLOX = Matrix(((-1, 0, 0, 0), (0, 0, 1, 0), (0, 1, 0, 0), (0, 0, 0, 1)))


def pack(r, m, root):
    """The finished robot r with movement m, as the numbers the game needs."""
    for o in root.children_recursive:
        o.animation_data_clear()
    bpy.context.view_layer.update()

    colours = {}
    for i, col in enumerate(r.bm):
        fixed = {"@skin": "Skin"} | {r.c[k]: n for k, n in (("p", "Primary"), ("s", "Secondary"), ("g", "Glow"), ("d", "Dark"), ("w", "White"))}
        colours[fixed.get(col, f"Extra{i}")] = col
    meshes = {}
    for o in root.children_recursive:
        if o.type != "MESH":
            continue
        points = [TO_ROBLOX @ (o.matrix_world @ v.co) for v in o.data.vertices]
        lo, hi = [min(p[i] for p in points) for i in range(3)], [max(p[i] for p in points) for i in range(3)]
        col = colours[o.name.rsplit("_", 1)[1]]
        meshes[o.name] = {"part": o.parent["part"], "center": [round((a + b) / 2, 4) for a, b in zip(lo, hi)],
                          "size": [round(b - a, 4) for a, b in zip(lo, hi)], "color": (r.c["p"] if col == "@skin" else col).lstrip("*#"), "glow": col.startswith("*"), **({"skin": True} if col == "@skin" else {})}

    change = TO_ROBLOX @ r.mat
    back, frames, moves, pivots = change.inverted(), round(m.secs * FPS), {}, {}
    for name in sorted({x["part"] for x in meshes.values()}):
        numbers, last = [], None
        pivot = change @ m.parts[name][2]
        pivots[name] = [round(x, 4) for x in pivot]
        for f in range(frames):
            place = change @ m.world(name, f / frames) @ back
            at, turn = place @ pivot, place.to_quaternion()
            if last:
                turn.make_compatible(last)
            last = turn
            numbers += [round(x * 1000) for x in at] + [round(x * 10000) for x in (turn.x, turn.y, turn.z, turn.w)]
        moves[name] = numbers

    blinks, axes = {}, change.to_3x3().to_4x4()
    for name, (side, d) in getattr(m, "blinks", {}).items():
        closed = axes @ shut(side, d, 1) @ axes.inverted(); q = closed.to_quaternion()
        blinks[name] = [round(x * 1000) for x in closed.to_translation()] + [round(x * 10000) for x in (q.x, q.y, q.z, q.w)]

    return {"kind": m.kind, "fps": FPS, "frames": frames, "go": [round(x * change.to_scale().x, 3) for x in m.go], "meshes": meshes,
            "pivots": pivots, "blinks": blinks, "jumps": [n for n in moves if n.startswith("tread")], "moves": moves}


def write(path, data):
    path.write_text(json.dumps(data, separators=(",", ":")) + "\n")
    print("EXPORT", path.stem, len(data["meshes"]), "meshes", len(data["moves"]), "parts", data["frames"], "frames", sum(map(len, data["moves"].values())), "numbers")


def write_shapes(path, root):
    for o in (root, *root.children_recursive):
        o.select_set(True)
    bpy.ops.export_scene.gltf(filepath=str(path), export_format="GLB", use_selection=True, export_yup=True, export_animations=False, export_tangents=True)


def export(robot, out):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    r = Robot(robot["colors"])
    giant = "longest_studs" in robot  # not in robots.json yet; the game shows every robot twice as big as its file
    if giant:
        import designs_giants, motion_giants
    getattr(designs_giants if giant else designs, robot["id"])(r)
    m = getattr(motion_giants if giant else motion, robot["id"])(r)
    half = robot["longest_studs"] / 2 if giant else None
    root, _, _ = r.finish(robot["id"], half, half, m) if giant else r.finish(robot["id"], robot["height_studs"], motion=m)
    data = pack(r, m, root)
    write_shapes(out / f"{robot['id']}.glb", root)
    write(out / f"{robot['id']}.json", data)


def main():
    want = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    out = HERE.parent / "roblox"
    out.mkdir(exist_ok=True)
    for robot in json.loads((HERE.parent / "robots.json").read_text()):
        if not want or robot["id"] in want:
            export(robot, out)
    import designs_giants
    for robot in designs_giants.ROSTER:  # the giants only by name
        if robot["id"] in want:
            export(robot, out)


if __name__ == "__main__":
    main()
