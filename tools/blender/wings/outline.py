#!/usr/bin/env python3
"""python3 -I tools/blender/wings/outline.py <assets/models> <folder of the numbers> <out.luau>
Points of the right wing of every exported file, each in the axes of the bone that holds it most, for the tests of how
wide, deep and low a wing really stands (tests/helpers/wing_outline.luau): `out`, the outermost points round each bone,
and `some`, points spread over the whole wing to count with. Reads the FBX files itself: Blender is not needed. Wings of
<out.luau> that the folder does not have stay as they are."""
import json
import math
import os
import random
import re
import struct
import sys
import zlib

SOME = 160
WAYS = [(x, y, z) for x in (-1, 0, 1) for y in (-1, 0, 1) for z in (-1, 0, 1) if abs(x) + abs(y) + abs(z) in (1, 3)]
SIMPLE = {"Y": "h", "C": "b", "I": "i", "F": "f", "D": "d", "L": "q"}


def read_fbx(path):
    """The nodes of a binary FBX file as (name, properties, children)."""
    with open(path, "rb") as f:
        data = f.read()
    if data[:18] != b"Kaydara FBX Binary":
        raise ValueError(path + " is no binary FBX")
    head = "<QQQB" if struct.unpack_from("<I", data, 23)[0] >= 7500 else "<IIIB"

    def values(at, count):
        found = []
        for _ in range(count):
            kind, at = chr(data[at]), at + 1
            if kind in SIMPLE:
                found.append(struct.unpack_from("<" + SIMPLE[kind], data, at)[0])
                at += struct.calcsize("<" + SIMPLE[kind])
            elif kind in "SR":
                size = struct.unpack_from("<I", data, at)[0]
                found.append(data[at + 4:at + 4 + size])
                at += 4 + size
            else:
                n, packed, size = struct.unpack_from("<III", data, at)
                raw = data[at + 12:at + 12 + size]
                found.append(struct.unpack("<%d%s" % (n, {"l": "q"}.get(kind, kind)), zlib.decompress(raw) if packed else raw))
                at += 12 + size
        return found

    def nodes(at, stop):
        found = []
        while at < stop:
            end, count, size, letters = struct.unpack_from(head, data, at)
            if end == 0:
                break
            at += struct.calcsize(head)
            name, at = data[at:at + letters].decode(), at + letters
            found.append((name, values(at, count), nodes(at + size, end)))
            at = end
        return found
    return nodes(27, len(data))


def child(node, name):
    return next((k for k in node[2] if k[0] == name), None)


def meshes(path):
    """name -> (points, what holds each of them: {bone: weight}) of the meshes in a file."""
    top = {n[0]: n for n in read_fbx(path)}
    objects = {n[1][0]: n for n in top["Objects"][2]}
    above = {}  # what an object belongs to
    for link in top["Connections"][2]:
        if link[1][0] == b"OO":
            above.setdefault(link[1][1], []).append(link[1][2])
    found = {}
    for key, node in objects.items():
        if node[0] == "Geometry":
            flat = child(node, "Vertices")[1][0]
            found[key] = (node[1][1].split(b"\0")[0].decode(), [flat[i:i + 3] for i in range(0, len(flat), 3)], [{} for _ in range(len(flat) // 3)])
    for key, node in objects.items():
        if node[0] == "Deformer" and node[1][2] == b"Cluster" and child(node, "Indexes"):
            mesh = found[above[above[key][0]][0]]
            for i, weight in zip(child(node, "Indexes")[1][0], child(node, "Weights")[1][0]):
                mesh[2][i][node[1][1].split(b"\0")[0].decode()] = weight
    return {name: (points, held) for name, points, held in found.values()}


def text(points):
    rows = {}
    for bone, p in points:
        rows.setdefault(bone, []).append(", ".join("%g" % round(c, 2) for c in p))
    return "{ " + ", ".join('{ "%s", %s }' % (b, ", ".join(r)) for b, r in sorted(rows.items())) + " }"


def outline(name, path, numbers):
    rest = {b["name"]: b["cframe"] for b in numbers["bones"]}
    rest["root"] = [0, 0, 0, 1, 0, 0, 0, 1, 0, 0, 0, 1]  # what lies on the back moves with it
    held, every, reach = {}, [], 0
    for mesh, (points, holders) in sorted(meshes(path).items()):
        if not mesh.endswith("_R"):
            continue
        for at, weights in zip(points, holders):
            bone = max(weights, key=weights.get).rsplit("_", 1)[0]
            c = rest[bone]
            d = [at[i] - c[i] for i in range(3)]
            local = tuple(sum(c[3 + 3 * i + k] * d[i] for i in range(3)) for k in range(3))
            held.setdefault(bone, []).append(local)
            every.append((bone, local))
            reach = max(reach, at[0])
    if abs(reach - numbers["span"]) > 0.06:
        raise SystemExit("%s: reaches %.2f studs, its numbers say %.2f" % (name, reach, numbers["span"]))
    out = sorted({(bone, max(points, key=lambda p: math.sumprod(p, way))) for bone, points in held.items() for way in WAYS})
    some = random.Random(1).sample(every, min(SOME, len(every)))
    print("%s: %d points, reach %.2f, %d outermost" % (name, len(every), reach, len(out)))
    return ["\t%s = {" % name, "\t\tout = %s," % text(out), "\t\tsome = %s," % text(some), "\t},"]


def main(argv):
    if len(argv) != 3:
        sys.exit(__doc__)
    models, folder, target = argv
    wings = {}
    if os.path.exists(target):
        with open(target, encoding="utf-8") as f:
            wings = {w[1]: w[0].split("\n") for w in re.finditer(r"^\t(\w+) = \{\n.*?^\t\},$", f.read(), re.M | re.S)}
    for file in sorted(f for f in os.listdir(folder) if f.endswith(".json")):
        name = file[:-5]
        with open(os.path.join(folder, file), encoding="utf-8") as f:
            numbers = json.load(f)
        wings[name] = outline(name, os.path.join(models, "wing_" + name, "wing_%s.fbx" % name), numbers)
    lines = ["-- Generated by tools/blender/wings/outline.py from the exported wings: do not edit, run it again.",
             "-- [wing] = { out, some }: lists of { bone, x, y, z ... } in studs along the axes of the bone in WingModels.", "return {"]
    for name in sorted(wings):
        lines += wings[name]
    with open(target, "w", encoding="utf-8") as f:
        f.write("\n".join(lines + ["}", ""]))


if __name__ == "__main__":
    main(sys.argv[1:])
