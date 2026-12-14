"""blender -b --factory-startup --python robots/build/giants_preview.py -- check|still|film OUT [ids]

Pictures of the new rarities, to choose from. Nothing for the game."""
import json
import pathlib
import sys
from math import radians

import bpy
from mathutils import Vector as V

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
import build
import check_motion
import designs
import designs_giants
import motion
import motion_giants
from parts import FPS, Robot, lin


def paint(name, col):
    m = bpy.data.materials.new(name); m.use_nodes = True; b = m.node_tree.nodes["Principled BSDF"]; b.inputs["Base Color"].default_value = (*lin(col), 1); b.inputs["Roughness"].default_value = .8
    return m


def stage(w, h):
    bpy.ops.wm.read_factory_settings(use_empty=True); cam = build.studio(); sc = bpy.context.scene
    sc.render.resolution_x, sc.render.resolution_y, sc.render.film_transparent = w, h, False
    n = sc.world.node_tree.nodes["Background"]; n.inputs[0].default_value = (*lin("#7d93bd"), 1); n.inputs[1].default_value = .75
    return cam


def player(at):
    """A Roblox player, 5 studs tall."""
    for c, s, col in (((0, 0, 1), (1.9, 1, 2), "#2b4c8c"), ((0, 0, 3), (2, 1, 2), "#e8503a"), ((-1.5, 0, 3), (.95, 1, 2), "#f2c9a0"), ((1.5, 0, 3), (.95, 1, 2), "#f2c9a0"), ((0, 0, 4.6), (1.2, 1.2, 1.2), "#f2c9a0")):
        bpy.ops.mesh.primitive_cube_add(size=1, location=V(at) + V(c)); o = bpy.context.object; o.scale = s; o.data.materials.append(paint("player", col))


def floor(go, frames):
    """A floor of squares that passes by as fast as the robot walks."""
    bpy.ops.mesh.primitive_plane_add(size=2000); o = bpy.context.object; m = paint("floor", "#5f7396"); o.data.materials.append(m)
    t = m.node_tree; square = go / max(2, 2 * round(go / 20)) if go else 10
    k, c = t.nodes.new("ShaderNodeTexChecker"), t.nodes.new("ShaderNodeTexCoord"); k.inputs["Scale"].default_value = 1 / square
    k.inputs[1].default_value, k.inputs[2].default_value = (*lin("#5f7396"), 1), (*lin("#697da0"), 1)
    t.links.new(c.outputs["Object"], k.inputs[0]); t.links.new(k.outputs[0], t.nodes["Principled BSDF"].inputs["Base Color"])
    o.location.z = -.01
    if go:
        for f in range(frames + 1):
            o.location.y = go * f / frames; o.keyframe_insert("location", frame=f)


def main():
    what, out, *want = sys.argv[sys.argv.index("--") + 1:]; out = pathlib.Path(out); out.mkdir(parents=True, exist_ok=True)
    facts = {}; living = "living" in want; want = [w for w in want if w != "living"]  # living: the new smooth shapes
    old = [x for x in json.loads((pathlib.Path(__file__).resolve().parent.parent / "robots.json").read_text()) if x["id"] in want]
    for info in designs_giants.ROSTER + old:
        i = info["id"]
        if want and i not in want: continue
        if living:
            import designs_living, motion_living
            setattr(designs, i, getattr(designs_living, i)); setattr(motion, i, getattr(motion_living, i)); info["longest_studs"] = info.get("longest_studs") or {"kettlebop": 10, "cheetorque": 20}[i]
        elif info in old: info["longest_studs"] = 2 * info["height_studs"]  # as big as in the game now
        else: setattr(designs, i, getattr(designs_giants, i)); setattr(motion, i, getattr(motion_giants, i))
        if what == "check":
            problems = check_motion.check(info); print("CHECK", i, "ok" if not problems else "")
            for (kind, a, b), (size, t) in problems: print(f"CHECK   {kind:5} {a} / {b}: {size:.2f} at {t:.2f}")
            continue
        cam = stage(960, 720); r = Robot(info["colors"]); getattr(designs, i)(r); m = getattr(motion, i)(r)
        if what == "film": m.closed = lambda t, T=m.secs: (lambda q: 0 if q <= 0 or q >= 1 else min(1, 3 * min(q, 1 - q)))((t - .45) * T / .26)  # one blink in every loop
        root, tris, size = r.finish(i, info["longest_studs"], 22 if info in old and not living else info["longest_studs"], m); k = size.z / r.height; frames = round(m.secs * FPS)
        sc = bpy.context.scene; sc.render.fps = FPS; go = m.go[1] * k
        floor(go, frames); player((-size.x / 2 - 5, -size.y * .12, 0)); bpy.context.view_layer.update()
        print(f"OK {i:13} {m.kind:8} parts={len(m.parts)} tris={tris} studs={size.x:.1f} wide, {size.y:.1f} long, {size.z:.1f} high")
        facts[i] = {"tris": tris, "size": [round(x, 1) for x in size], "moves": m.kind, "parts": len(m.parts)}
        d = V((-1, -.72, .34)).normalized(); cam.data.clip_end = 3000; cam.rotation_euler = (-d).to_track_quat("-Z", "Y").to_euler(); bpy.context.view_layer.update()
        q, pts = cam.matrix_world.to_3x3().inverted(), [V((-size.x / 2 - 4, 0, 0)), V((-size.x / 2 - 7, 0, 5))]; low = []
        for f in range(0, frames, max(1, frames // 8)):
            sc.frame_set(f); bpy.context.view_layer.update()
            for o in root.children_recursive:
                if o.type == "MESH":
                    ps = [o.matrix_world @ v.co for v in o.data.vertices]; pts += ps[::7]; low += [p.x for p in ps if p.z < 8]
        print(f"   {i}: {max(low) - min(low):.1f} studs wide where players run"); pts = [q @ p for p in pts]
        box = [[g(p[a] for p in pts) for g in (min, max)] for a in (0, 1)]; mid = V([sum(b) / 2 for b in box] + [0]); far = max((box[0][1] - box[0][0]) / 36, (box[1][1] - box[1][0]) / 27) * 70 * 1.2 + max(p.z for p in pts) * .7
        cam.location = cam.matrix_world.to_3x3() @ (mid + V((0, 0, far)))
        for f in ([0, frames // 4] if what == "still" else range(frames)):
            sc.frame_set(f); sc.render.filepath = str(out / i / f"{f:03}.png") if what == "film" else str(out / f"{i}-{f:03}.png"); bpy.ops.render.render(write_still=True)
    if facts:
        p = out / "facts.json"; old = json.loads(p.read_text()) if p.exists() else {}; p.write_text(json.dumps({**old, **facts}, indent=1))


if __name__ == "__main__":
    main()
