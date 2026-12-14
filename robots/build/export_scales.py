"""python3 robots/build/export_scales.py [robot ids]

Finds where the dragon scales of rare robots lie: flat on the skin, big ones on the body and small ones on
thin legs, none on the face. Reads robots/roblox/<id>.glb and .json and writes src/shared/ScaleSpots.luau.
Run it again when a robot changes or is added. It needs no Blender and no upload.
Sizes are in studs of the robot's design (its "Scale" is 1), in Roblox's directions (the robot looks at -Z)."""
import json, math, multiprocessing, pathlib, random, struct, sys

ROOT = pathlib.Path(__file__).resolve().parents[2]
RARE = {"laser", "fusion", "starcore", "galaxy", "black-hole", "infinity", "event"}
RADII = [0.048, 0.040, 0.032, 0.025, 0.019, 0.014]  # tried from big to small, as a part of the robot's longest side
MOST = 110
OUT = ROOT / "src/shared/ScaleSpots.luau"

sub = lambda a, b: (a[0] - b[0], a[1] - b[1], a[2] - b[2])
add = lambda a, b, k=1: (a[0] + b[0] * k, a[1] + b[1] * k, a[2] + b[2] * k)
dot = lambda a, b: a[0] * b[0] + a[1] * b[1] + a[2] * b[2]
cross = lambda a, b: (a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0])
def unit(a):
    n = math.sqrt(dot(a, a)) or 1
    return (a[0] / n, a[1] / n, a[2] / n)

def triangles(name):
    """Every triangle: corners, normal, part, and whether it already glows"""
    info = json.loads((ROOT / f"robots/roblox/{name}.json").read_text())["meshes"]
    raw = (ROOT / f"robots/roblox/{name}.glb").read_bytes()
    size = struct.unpack("<I", raw[12:16])[0]
    g, data = json.loads(raw[20:20 + size]), raw[28 + size:]
    def read(i):
        a = g["accessors"][i]; v = g["bufferViews"][a["bufferView"]]
        kind = {5126: "f", 5123: "H", 5125: "I", 5121: "B"}[a["componentType"]]; n = {"SCALAR": 1, "VEC3": 3}[a["type"]]
        step = v.get("byteStride") or struct.calcsize(kind) * n; at = v.get("byteOffset", 0) + a.get("byteOffset", 0)
        return [struct.unpack_from("<" + kind * n, data, at + step * k) for k in range(a["count"])]
    out = []
    def visit(i, move):
        node = g["nodes"][i]; assert not {"rotation", "scale", "matrix"} & node.keys(), name + " has turned parts"
        move = add(move, node.get("translation", (0, 0, 0)))
        if "mesh" in node:
            mesh = info[node["name"]]
            for p in g["meshes"][node["mesh"]]["primitives"]:
                at = [add(v, move) for v in read(p["attributes"]["POSITION"])]; at = [(-x, y, -z) for x, y, z in at]
                ix = [k[0] for k in read(p["indices"])] if "indices" in p else range(len(at))
                for k in range(0, len(ix), 3):
                    a, b, c = (at[ix[k + j]] for j in range(3)); n = cross(sub(b, a), sub(c, a)); area = math.sqrt(dot(n, n))
                    if area > 1e-9: out.append((a, sub(b, a), sub(c, a), unit(n), mesh["part"], mesh["glow"], area, node["name"]))
        for child in node.get("children", []): visit(child, move)
    for i in g["scenes"][0]["nodes"]: visit(i, (0, 0, 0))
    return out

def hit(tri, o, d):
    """How far along the ray this triangle is, or None"""
    _, e1, e2 = tri[:3]; p = cross(d, e2); det = dot(e1, p)
    if abs(det) < 1e-12: return None
    s = sub(o, tri[0]); u = dot(s, p) / det
    if u < -1e-6 or u > 1 + 1e-6: return None
    q = cross(s, e1); v = dot(d, q) / det
    return dot(e2, q) / det if v >= -1e-6 and u + v <= 1 + 1e-6 else None

def spots(name):
    rng, tris = random.Random(name), triangles(name)
    corners = [p for t in tris for p in (t[0], add(t[0], t[1]), add(t[0], t[2]))]
    lo, hi = ([f(p[i] for p in corners) for i in range(3)] for f in (min, max))
    length, height = max(h - l for l, h in zip(lo, hi)), hi[1] - lo[1]
    skin = [t for t in tris if not t[5]]; weights = [t[6] for t in skin]
    ready = []
    for t in rng.choices(skin, weights, k=1800):
        u, v = rng.random(), rng.random()
        if u + v > 1: u, v = 1 - u, 1 - v
        p, n = add(add(t[0], t[1], u), t[2], v), t[3]
        if n[2] < -0.45 and p[2] < lo[2] + (hi[2] - lo[2]) * 0.38 and p[1] > lo[1] + height * 0.3: continue  # the face
        if n[1] < -0.6: continue  # nobody sees the belly
        out = add(p, n, length * 0.002)
        if any((d := hit(x, out, n)) is not None and d > 0 and (dot(x[3], n) > 0 or d < length * 0.03) for x in tris): continue  # inside another part, or right behind one
        ready.append((p, n, t[4], t[7]))
    near = {}
    def fits(i, r):
        p, n, part, mesh = ready[i]
        if i not in near: near[i] = [t for t in skin if t[7] == mesh and dot(t[3], n) > 0.3]
        a = unit(cross(n, (0.3, 1, 0.2))); b = cross(n, a)
        for k in range(6):
            o = add(add(add(p, a, math.cos(k * math.pi / 3) * r), b, math.sin(k * math.pi / 3) * r), n, r)
            # The skin under the edge of the scale must be close to it
            if not any((d := hit(t, o, (-n[0], -n[1], -n[2]))) is not None and abs(d - r) < r * 0.16 for t in near[i]): return False
        return True
    placed = []
    for r in (length * x for x in RADII):
        for i, (p, n, part, _) in enumerate(ready):
            if len(placed) >= MOST: break
            if all(math.dist(p, q[0]) > (r + q[2]) * 0.98 for q in placed) and fits(i, r): placed.append((p, n, r, part))
    # First the ones far apart, so that any first few are spread over the whole body
    order, left = [], placed[:]
    while left:
        best = max(left, key=lambda a: min((math.dist(a[0], b[0]) for b in order), default=a[2])); left.remove(best); order.append(best)
    f = lambda v: ", ".join("%.3f" % x for x in v)
    rows = ", ".join('{ %s, %s, %.3f, "%s" }' % (f(p), f(n), r, part) for p, n, r, part in order)
    return name, len(order), f'\t{name} = {{ length = {length:.3f}, height = {height:.3f}, spots = {{ {rows} }} }},\n'

if __name__ == "__main__":
    robots = json.loads((ROOT / "robots/robots.json").read_text())
    names = sorted(r["id"] for r in robots if (r["rarity"] in RARE or r.get("event")) and (ROOT / f"robots/roblox/{r['id']}.glb").exists())
    if sys.argv[1:]: names = [n for n in names if n in sys.argv[1:]]
    with multiprocessing.Pool(4) as pool: made = pool.map(spots, names, 1)
    for name, count, _ in made: print(name, count, "scales")
    if sys.argv[1:]: sys.exit("Only a look: run it without ids to write the file")
    OUT.write_text("-- Where the dragon scales of rare robots lie. Made by robots/build/export_scales.py: don't edit.\n"
                   "-- A spot: its place, the way the skin looks there, its radius, and the part it sits on.\nreturn {\n" + "".join(m[2] for m in made) + "}\n")
