"""blender -b --factory-startup --python robots/build/wolf.py -- still|film|face OUT [style]

Trial of a smooth, furry Lunawolf and Cerbervoid (asked by the user on 2026-12-13). Nothing for the game yet."""
import pathlib
import sys
from math import atan2, cos, degrees, pi, radians, sin

import bpy
import numpy as np
from mathutils import Matrix, Vector as V

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
from giants_preview import floor, player, stage
from motion import X, Y, Z, Moves, S, mv, tagged, up
from motion_giants import stride
from parts import FPS, lin
from machine import tube
from smooth import Beast, Fur, bind, mix, paint, pose, scatter, skeleton

COATS = {"luna": [lin(c) for c in ("#161f30", "#42557a", "#a9bcd6", "#f2f6ff", "#2ee6c8")], "cerber": [lin(c) for c in ("#0c0a0d", "#2a2023", "#43292a", "#74403a", "#ff7a18")]}
DARK, MID, LIGHT, WHITE, GLOW = COATS["luna"]
STYLES = {  # fur: how long. gap: how close together. flow: how much it waves. heads: turned and moved from the middle
    "sleek": dict(fur=.6, gap=.25, flow=3), "furry": dict(fur=1.0, gap=.25, flow=5), "flowing": dict(fur=1.6, gap=.26, flow=8),
    "cerber": dict(fur=1.05, gap=.27, flow=6, coat="cerber", heads=((0, 0, 0, .25), (-36, .52, -.15, -.25), (36, -.52, -.15, -.25)))}

LEGS = {"front": ((.66, 1.35, 3.95), (.74, .85, 2.85), (.66, 1.3, 1.25), (.66, 1.38, .36)), "back": ((.58, -2.0, 4.15), (.78, -1.3, 2.95), (.62, -2.75, 1.7), (.62, -2.4, .34))}
TAIL = [V((0, -2.75, 4.55)), V((0, -3.45, 4.35)), V((0, -4.2, 4.0)), V((0, -5.0, 3.8)), V((0, -5.8, 3.95)), V((0, -6.5, 4.4))]
NECK, HEAD, JAW = V((0, 1.9, 4.8)), V((0, 3.2, 5.85)), V((0, 3.75, 5.72))


class Bones:
    """What stride() needs to know."""
    long = []


def heads_of(st):
    """Per head: its name and how it is moved from the middle one."""
    out = []
    for i, (yaw, x, y, z) in enumerate(st.get("heads", ((0, 0, 0, 0),))):
        o = V((0, 1.5, 4.6)); out.append(("" if i == 0 else str(i), Matrix.Translation(o + V((x, y, z))) @ Matrix.Rotation(radians(yaw), 4, "Z") @ Matrix.Translation(-o)))
    return out


def wolf(heads):
    b = Beast(.062)
    if len(heads) > 1: b.both("ball", "body", (.45, 1.5, 4.2), (.6, 1.1, 1.15), k=.4)  # shoulders for three necks
    b.ball("body", (0, 1.05, 4.1), (.86, 1.75, 1.25), (6, 0, 0)); b.ball("body", (0, 2.0, 3.85), (.62, .8, .95), k=.3); b.ball("body", (0, -.75, 4.4), (.7, 1.6, .82), (-4, 0, 0), k=.35); b.ball("body", (0, -2.05, 4.45), (.74, .9, .82), k=.3); b.limb("body", (0, 1.5, 5.0), (0, -1.9, 4.95), .42, .4, k=.35)
    b.both("ball", "front{}", (.6, 1.4, 4.2), (.36, .68, 1.0), (14, 4, 0), k=.28); b.both("ball", "back{}", (.52, -1.95, 3.85), (.38, .82, 1.0), (-16, 4, 0), k=.3)
    for n, (hip, knee, hock, toe) in LEGS.items():
        q = (.42, .3, .2, .19) if n == "front" else (.5, .32, .195, .185)
        b.both("limb", n + "{}", hip, knee, q[0], q[1], k=.24); b.both("limb", n + "{}_low", knee, hock, q[1], q[2], k=.16); b.both("ball", n + "{}_low", hock, (.19, .2, .2), k=.12); b.both("limb", n + "{}_shin", hock, toe, q[2], q[3], k=.1)
        if n == "front": b.both("ball", n + "{}_low", (knee[0], knee[1] + .1, knee[2] - .35), (.25, .3, .5), k=.2)
        f = V(toe); b.both("ball", n + "{}_foot", f + V((0, .18, -.1)), (.31, .46, .24), k=.14)
        for x, y in ((-.17, .5), (-.06, .6), (.06, .6), (.17, .5)): b.both("ball", n + "{}_foot", f + V((x, y, -.2)), (.1, .2, .13), k=.06)
    for name, T in heads:
        first = len(b.shapes)
        b.limb("neck", (0, 1.7, 4.65), (0, 2.75, 5.45), 1.0, .78, k=.4); b.limb("neck", (0, 2.5, 5.2), (0, 3.25, 5.85), .74, .6, k=.3)
        h = HEAD + V((0, .35, .15))
        b.ball("head", h, (.56, .7, .54), k=.22); b.ball("head", h + V((0, .35, .14)), (.4, .45, .32), k=.2); b.both("ball", "head", h + V((.36, .12, -.2)), (.3, .5, .34), k=.2)
        b.limb("head", h + V((0, .5, -.05)), h + V((0, 1.62, -.26)), .37, .225, k=.22); b.limb("head", h + V((0, .55, .1)), h + V((0, 1.6, -.1)), .22, .15, k=.14); b.ball("head", h + V((0, 1.66, -.2)), (.17, .16, .15), k=.1); b.both("ball", "head", h + V((.12, 1.45, -.3)), (.13, .24, .13), k=.1)
        b.both("limb", "head", h + V((.12, .72, .26)), h + V((.42, .42, .36)), .08, .12, k=.2)  # brow
        b.both("ball", "head", h + V((.3, .68, .12)), (.14, .17, .1), k=.06, cut=True)  # room for the eyes
        b.both("ball", "head", h + V((.29, -.14, .34)), (.2, .16, .2), k=.16)  # where the ears stand
        b.turn(first, T, lambda n, name=name: n + name)
    for i in range(5): b.limb(f"tail{i}", TAIL[i], TAIL[i + 1], (.3, .36, .42, .42, .32)[i], (.36, .42, .42, .32, .05)[i], k=.2)
    return b


def movement(flow, heads):
    r = Bones(); r.long = []
    for x in (-1, 1):
        for n, ph in (("front", .5), ("back", .75)):
            r.long.append((f"{n}{x}", *(V((x * p[0], p[1], p[2])) for p in LEGS[n]), (ph + (0 if x > 0 else .5)) % 1))
    reach, duty = 1.05, .6; m = Moves("Walk", 1.5, (0, 2 * reach / duty))
    m.body(lambda t: mv([(X, 1.4 * S(t, 2)), (Z, 2.5 * S(t)), (Y, 1.5 * S(t, 1, .2))], (0, 0, -.3 + .07 * S(t, 2, .1))), (0, 0, 4.4)); stride(m, r, reach, .75, duty, fold=(60, 38))
    for q, (n, T) in enumerate(heads):
        ph = q / len(heads); calm = 1 if len(heads) == 1 else .7
        m.add("neck" + n, None, T @ NECK, lambda t, ph=ph, c=calm: mv([(X, 2.5 * c * S(t, 2 if c == 1 else 1, .2 + ph)), (Z, -2 * c * S(t, 1, ph))])); m.add("head" + n, None, T @ HEAD, lambda t, ph=ph: mv([(X, -3 * S(t, 2, .25 + ph)), (Z, 4 * S(t, 1, .1 + ph))]), "neck" + n); m.add("jaw" + n, None, T @ JAW, lambda t, ph=ph, side=T.to_3x3() @ X: mv([(side, 2 - 5 * up(S(t, 1, .1 + ph)))]), "head" + n)
    for i in range(5): m.add(f"tail{i}", None, TAIL[i], lambda t, i=i: mv([(Z, 8 * S(t, 1, -.1 - i * .13)), (X, 5 * S(t, 2, -.1 - i * .12))]), f"tail{i - 1}" if i else "body")
    for k in range(4):  # the ends of the fur follow later, like in the wind
        for on, at in (("body", V((0, 0, 4.4))), *(("neck" + n, T @ NECK) for n, T in heads), *(("head" + n, T @ HEAD) for n, T in heads)):
            m.add(f"wind_{on}{k}", None, at, lambda t, k=k: mv([(X, flow * S(t, 2, -k * .22)), (Z, flow * .8 * S(t, 1, -k * .2)), (Y, flow * .5 * S(t, 1, .3 - k * .2))]), on)
    return m


def flow_of(p, n):
    """p in the place of the middle head. The way the fur lies on a wolf, how long it is, how much it stands off and how much it hangs. 0 long: painted fur."""
    x, y, z = p; s = abs(x)
    if z > 6.42 and s > .16 and y > 3: return V((0, -.25, 1)), 0, 0, 0                  # ears
    if y > 4.0 and z > 5: return V((x * .5, -1, .12)), 0, 0, 0                          # muzzle
    if y > 3.2 and z > 5.1: return V((x * 1.7, -1, -.4)), (.62 if z < 6.0 and s > .3 else 0), .3, .25   # cheeks
    if z < 3.1 and (abs(y - 1.15) < .95 or abs(y + 2) < 1.15):                          # legs: only behind the elbow and the thigh
        return V((0, -.45, -1)), (.42 if n.y < -.5 and z > 2.0 else 0), .3, .2
    if y > 1.35 and z > 2.9:                                                            # ruff and chest
        top = z > 4.5; return V((x * .9, -1 if top else -.5, -.5 if top else -1.15)), (1.15 if y < 3.2 else .8), .5 if top else .38, .35
    if y < -2.55: return V((x * .5, -1, (z - 4.1) * .45 - .12)), 1.1 if y < -3.1 else .8, .34, .15          # tail
    if z < 3.75 and n.z < 0: return V((0, -1, -.75)), .7, .25, .4                       # belly
    if y < -1.1 and z < 4.0: return V((0, -1, -.75)), (.62 if n.y < .2 else 0), .3, .25   # behind the thighs
    if s < .34 and z > 4.6: return V((x, -1, .05)), .6, .42, .1                         # a low mane along the spine
    return V((x * .25, -1, -.35 - .5 * s)), 0, 0, 0


def colour_at(p, n, t=0, warm=0):
    x, y, z = p
    if y < -2.7: c = mix(DARK, MID, (z - 3.9) * -1 + .3); c = mix(c, LIGHT, .35 * t)
    else:
        c = mix(MID, DARK, (z - 4.45) / .7); c = mix(LIGHT, c, (z - 3.3) / 1.0)
        if z < 2.9: c = mix(WHITE, MID, (z - 1.2) / 2.2)
        if y > 1.6 and z > 2.9: c = mix(WHITE, mix(MID, DARK, (z - 5.4) / .8), (z - 3.9) / 1.5)
        if y > 3.3 and z > 5.2: c = mix(WHITE, mix(MID, DARK, (z - 6.0) / .5), (z - 5.72 + max(0, y - 4.3) * .12) / .38)
        c = mix(c, WHITE, .42 * t * t)
    return c


def lie(o, points, normals, flows):
    """Where every point is, counted along and across the fur: the painted strands follow it."""
    a = o.data.attributes.new("Lie", "FLOAT_VECTOR", "POINT"); out = []
    for p, n, d in zip(points, normals, flows):
        p, n, d = V(p), V(n), V(d); d = (d - n * d.dot(n)); d = d.normalized() if d.length > 1e-4 else V((0, -1, 0)); out += [p.dot(d.cross(n)), p.dot(d), p.dot(n) * .3]
    a.data.foreach_set("vector", np.array(out, np.float32))


def material(name, across=26, along=2.2, deep=.5):
    """Colour from the points, with thin strands painted over it. For Roblox this is baked into one picture."""
    m = bpy.data.materials.new(name); m.use_nodes = True; nt = m.node_tree; new = nt.nodes.new; link = nt.links.new; b = nt.nodes["Principled BSDF"]; b.inputs["Roughness"].default_value = .78
    a = new("ShaderNodeVertexColor"); a.layer_name = "Col"; l = new("ShaderNodeAttribute"); l.attribute_name = "Lie"; mp = new("ShaderNodeMapping"); mp.inputs["Scale"].default_value = (across, along, 3); link(l.outputs["Vector"], mp.inputs[0])
    no = new("ShaderNodeTexNoise"); no.inputs["Scale"].default_value = 1.0; no.inputs["Detail"].default_value = 3; no.inputs["Distortion"].default_value = .35; link(mp.outputs[0], no.inputs["Vector"])
    ra = new("ShaderNodeMapRange"); link(no.outputs[0], ra.inputs["Value"])
    for k, v in (("From Min", .32), ("From Max", .68), ("To Min", 1 - deep * .55), ("To Max", 1 + deep * .45)): ra.inputs[k].default_value = v
    mu = new("ShaderNodeVectorMath"); mu.operation = "SCALE"; link(a.outputs["Color"], mu.inputs[0]); link(ra.outputs[0], mu.inputs["Scale"]); link(mu.outputs[0], b.inputs["Base Color"])
    bu = new("ShaderNodeBump"); bu.inputs["Strength"].default_value = .5; bu.inputs["Distance"].default_value = .12; link(no.outputs[0], bu.inputs["Height"]); link(bu.outputs[0], b.inputs["Normal"]); return m


def plain(name, col, rough=.4, glow=0):
    m = bpy.data.materials.new(name); m.use_nodes = True; b = m.node_tree.nodes["Principled BSDF"]; b.inputs["Base Color"].default_value = (*col, 1); b.inputs["Roughness"].default_value = rough
    if glow: b.inputs["Emission Color"].default_value = (*col, 1); b.inputs["Emission Strength"].default_value = glow
    return m


def piece(name, verts, faces, mat, smooth=True):
    me = bpy.data.meshes.new(name); me.from_pydata([tuple(v) for v in verts], [], faces); me.update(); o = bpy.data.objects.new(name, me); bpy.context.scene.collection.objects.link(o); me.materials.append(mat)
    if smooth: me.shade_smooth()
    return o


def almond(c, side, look, w, h, bulge, n=14):
    """The shape of an eye: pointed at both ends, a little round in front."""
    upv = side.cross(look).normalized() * (1 if side.cross(look).z > 0 else -1); v = [c + look * bulge]
    for k in range(n):
        a = 2 * pi * k / n; x = cos(a); y = sin(a) * (1 - abs(x) ** 1.8) ** .5 * (1.0 if sin(a) < 0 else .62); v.append(c + side * x * w + upv * (y + x * .28) * h)
    return v, [(0, 1 + k, 1 + (k + 1) % n) for k in range(n)]


def ear(c, x, high=1.0, wide=.3, rows=10, n=9):
    """A pointed ear like a bent leaf: round at the back, hollow in front."""
    lean, look = V((x * .2, -.1, 1)).normalized(), V((x * .42, 1, .12)).normalized(); side = lean.cross(look).normalized(); v, f, inside = [], [], []
    for hollow in (0, 1):
        for i in range(rows + 1):
            u = i / rows; w = wide * (1 - u ** 1.9) ** .85 * (1 + .22 * sin(pi * min(1, u * 1.6))); mid = c + lean * high * u - look * .1 * u * u
            for k in range(n):
                a = pi * k / (n - 1); v.append(mid + side * cos(a) * w * (1 - .1 * hollow) - look * sin(a) * w * (.8 if not hollow else .5)); inside.append(hollow)
    q = (rows + 1) * n
    for h in (0, 1):
        for i in range(rows):
            for k in range(n - 1):
                a = h * q + i * n + k; r = (a, a + 1, a + n + 1, a + n); f.append(r if h == 0 else r[::-1])
    for i in range(rows):
        for k in (0, n - 1): a = i * n + k; r = (a, a + n, q + a + n, q + a); f.append(r if k == 0 else r[::-1])
    return v, f, inside


def build(style):
    global DARK, MID, LIGHT, WHITE, GLOW
    st = STYLES[style]; DARK, MID, LIGHT, WHITE, GLOW = COATS[st.get("coat", "luna")]; heads = heads_of(st); b = wolf(heads); skin = b.skin(8000 if len(heads) == 1 else 12000); m = movement(st["flow"], heads); back = [T.inverted() for _, T in heads]
    necks = [[s for s in b.shapes if s[1] in ("neck" + n, "head" + n) and not s[-1]] for n, _ in heads]; base = [s for s in b.shapes if s[1] == "body"]

    def home(p):
        """The same place on the middle head, and which head it is on."""
        if len(heads) == 1: return V(p), 0
        a = np.array(p); d = [min(float(b.far(s, a)) for s in n) for n in necks]; q = int(np.argmin(d))
        return (back[q] @ V(p), q) if d[q] < min(float(b.far(s, a)) for s in base) + .05 else (V(p), 0)

    def flow_at(p, n):
        c, q = home(p); T = heads[q][1].to_3x3(); d, *rest = flow_of(c, back[q].to_3x3() @ V(n)); return (T @ d, *rest)

    def coat(p, n, t=0): return colour_at(home(p)[0], n, t)
    names = [n for n in m.parts]
    P = np.array([v.co for v in skin.data.vertices]); parts, W = b.weights(P); N = [v.normal.copy() for v in skin.data.vertices]
    paint(skin, lambda i: mix(coat(P[i], N[i]), (0, 0, 0), .12)); lie(skin, P, N, [flow_at(p, n)[0] for p, n in zip(P, N)]); skin.data.materials.append(material("coat"))
    rig = skeleton(m, names); bind(skin, rig, parts, W)
    fur, glow = Fur(), Fur(8)
    def dens(p, n):
        long = flow_at(p, n)[1]; return 0 if long == 0 else (1.25 if long > .75 else 1.0)
    rng = np.random.default_rng(5); flows = {}
    for p, n in scatter(skin, st["gap"], 2, dens):
        d, long, lift, fall = flow_at(p, n); long *= (st["fur"] if long > .5 else min(1.1, st["fur"])) * rng.uniform(.82, 1.2); d = d.normalized() + V(rng.normal(0, .1, 3)); wide = .085 + long * .075
        star = (p.y < -4.6 and rng.random() < .3) or (.9 < p.y < 3.1 and p.z > 4.9 and rng.random() < (.13 if len(heads) == 1 else .22)) or (abs(p.x) < .34 and -2.5 < p.y < .9 and p.z > 4.6 and rng.random() < .2)
        if star: glow.bunch(p, n, d, long * 1.25, wide * .5, lift + .06, fall, 2, rng.normal(0, .3))
        fur.bunch(p, n, d, long, wide, lift, fall, 3, rng.normal(0, .25))
    objs = [skin]
    for f, name in ((fur, "fur"), (glow, "glow")):
        o = f.mesh(name); pts = np.array([tuple(v) for v in f.v]); roots = np.array([tuple(v) for v in f.root]); _, w = b.weights(roots, names=parts); allw = np.zeros((len(pts), len(names)))
        for j, q in enumerate(parts): allw[:, names.index(q)] = w[:, j]
        host = {"body", *("neck" + n for n, _ in heads), *("head" + n for n, _ in heads)}
        for i in range(len(pts)):  # the end of a lock waves
            t = f.t[i] ** 1.5 * .85; j = int(np.argmax(allw[i])); on = names[j]
            if on in host:
                g = names.index(f"wind_{on}{int((roots[i][1] * .9 + roots[i][2] * .6) % 4)}"); row = np.where(np.argsort(np.argsort(-allw[i])) < 3, allw[i], 0); row = row / row.sum() * (1 - t); row[g] += t; allw[i] = row
        if name == "fur":
            paint(o, lambda i: mix(coat(f.root[i], None, f.t[i]), (0, 0, 0), .34 * (1 - f.t[i]) ** 2)); lie(o, pts, f.n, [flow_at(q, f.n[i])[0] for i, q in enumerate(f.root)]); o.data.materials.append(material("locks", 30, 1.6, .45))
        else: o.data.materials.append(plain("glow", GLOW, .5, 1.1))
        bind(o, rig, names, allw); objs.append(o)
    # Head: eyes, nose, jaw and teeth
    h = HEAD + V((0, .35, .15)); black, ivory = plain("black", lin("#0b0d14"), .25), plain("ivory", lin("#f3efe2"), .3)
    extra = []
    for name, T in heads:
        first = len(extra)
        for x in (-1, 1):
            look = V((x * .62, .72, .22)).normalized(); side = V((x * .72, -.62, .2)).normalized(); c = h + V((x * .315, .72, .12)); extra.append(("head", piece("rim", *almond(c, side, look, .25, .125, .05), black))); extra.append(("head", piece("eye", *almond(c + look * .035, side, look, .185, .078, .045), plain("eye", GLOW, .3, 2.2))))
            ev, ef, inner = ear(h + V((x * .31, -.16, .3)), x); o = piece("ear", ev, ef, material("ear", 22, 2.5, .4)); paint(o, lambda i: mix(mix(MID, LIGHT, .35), DARK, (ev[i].z - h.z - .55) / 1.0) if inner[i] else mix(MID, DARK, .45 + (ev[i].z - h.z - .3) * .7)); lie(o, ev, [V((0, 1, 0))] * len(ev), [V((0, 0, 1))] * len(ev)); extra.append(("head", o))
            for y, z, l, q in ((1.5, -.33, .42, .055), (1.28, -.36, .2, .04), (1.1, -.36, .18, .04), (.92, -.35, .2, .045)):
                a = h + V((x * (.13 + (1.5 - y) * .12), y, z)); extra.append(("head", piece("tooth", *tube([a, a + V((x * .01, .02, -l * .5)), a + V((0, -.04, -l))], [q, q * .75, .0]), ivory)))
            for y, l, q in ((1.34, .32, .05), (1.12, .15, .035), (.94, .15, .035)):
                a = h + V((x * (.11 + (1.5 - y) * .11), y, -.62 + (1.5 - y) * .1)); extra.append(("jaw", piece("tooth", *tube([a, a + V((x * .01, .02, l * .5)), a + V((0, -.03, l))], [q, q * .75, .0]), ivory)))
        nose = Beast(.035).ball("head", h + V((0, 1.78, -.1)), (.13, .1, .1)).both("ball", "head", h + V((.07, 1.76, -.15)), (.07, .08, .07), k=.05); o = nose.skin(160); o.data.materials.append(black); extra.append(("head", o))
        j = Beast(.045).limb("jaw", JAW + V((0, .05, -.1)), h + V((0, 1.36, -.64)), .2, .1, k=.1).both("limb", "jaw", JAW + V((.2, .0, 0)), h + V((.07, 1.28, -.62)), .12, .07, k=.12); o = j.skin(420); Pj = [v.co.copy() for v in o.data.vertices]; paint(o, lambda i: mix(WHITE, MID, .3 + (Pj[i].z - 5.5) * .8)); lie(o, Pj, [v.normal.copy() for v in o.data.vertices], [V((0, -1, 0))] * len(Pj)); o.data.materials.append(material("jaw")); extra.append(("jaw", o))
        o = piece("mouth", *tube([JAW + V((0, .1, .04)), h + V((0, 1.0, -.42)), h + V((0, 1.3, -.5))], [.2, .15, .06], 10), plain("mouth", lin("#5a1626"), .4)); extra.append(("jaw", o))
        for q in range(first, len(extra)):
            on, o = extra[q]; o.data.transform(T); extra[q] = (on + name, o)
    for x in (-1, 1):
        for n in LEGS:  # claws
            f = V((LEGS[n][3][0] * x, *LEGS[n][3][1:]))
            for dx, y in ((-.17, .66), (-.06, .77), (.06, .77), (.17, .66)):
                a = f + V((dx, y, -.2)); extra.append((f"{n}{x}_foot", piece("claw", *tube([a, a + V((0, .12, -.0)), a + V((0, .2, -.1))], [.045, .035, .0], 7), black)))
    for part, o in extra:
        w = np.zeros((len(o.data.vertices), 1)); w[:] = 1; bind(o, rig, [part], w); objs.append(o)
    c = V((0, -.9, 7.75)); n = 25; pts = [c + V((0, 1.45 * cos(t), 1.45 * sin(t))) for t in (radians(58 + i * 244 / (n - 1)) for i in range(n))]; moon = None
    if st.get("coat") is None:  # the moon it caught: one smooth crescent
        moon = piece("moon", *tube(pts, [.46 * sin(pi * i / (n - 1)) ** .8 for i in range(n)], 14), plain("moon", lin("#c9fff4"), .6, .9)); moon.parent = rig; objs.append(moon)
    tris = sum(sum(len(p.vertices) - 2 for p in o.data.polygons) for o in objs); print("WOLF", style, "triangles", tris, "skin", len(skin.data.polygons), "locks", len(set(tuple(v) for v in fur.root)), "bones", len(names), "objects", len(objs))
    return rig, m, objs, moon


def main():
    what, out, *styles = sys.argv[sys.argv.index("--") + 1:]; out = pathlib.Path(out); out.mkdir(parents=True, exist_ok=True)
    for style in styles or STYLES:
        cam = stage(1100, 825); rig, m, objs, moon = build(style); k = (44 if style == "cerber" else 36) / 11.9; rig.scale = (-k, -k, k); frames = round(m.secs * FPS); bpy.context.view_layer.update()
        sc = bpy.context.scene; sc.render.fps = FPS; floor(m.go[1] * k, frames); player((-11, -4, 0)); size = V((0, -2, 9.5)); d = V((-1, -.72, .3)).normalized(); cam.data.clip_end = 3000
        mid, far = (V((0, -1 * k / 3, 3.8 * k)), 20.5 * k) if "face" not in what else (V((0, -3.9 * k, 5.75 * k)), (6 if style != "cerber" else 9.5) * k)
        if "face" in what: d = V((-.75, -1, .12)).normalized()
        cam.rotation_euler = (-d).to_track_quat("-Z", "Y").to_euler(); cam.location = mid + d * far * cam.data.lens / 36
        for f in ([0, frames // 3] if what == "still" else [0] if what == "face" else range(frames)):
            pose(rig, m, f / frames); moon and setattr(moon, "location", (0, 0, .15 * S(f / frames, 1, .2))); sc.frame_set(f); (out / style).mkdir(exist_ok=True); sc.render.filepath = str(out / style / (f"{what}-{f:03}.png" if "film" not in what else f"{what}/{f:03}.png")); bpy.ops.render.render(write_still=True)


if __name__ == "__main__":
    main()
