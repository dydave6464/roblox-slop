#!/usr/bin/env python3
"""Turn the numbers of the Blender wings into src/shared/WingModels.luau.

Usage: python3 -I tools/wing_data.py <folder with phoenix.json, mechanical.json, ...> [<another folder> ...]

The files are written by tools/blender/wings/build.py; every one in the folders is taken. Run it again whenever a
wing changes. Roblox takes no script of 200,000 characters: what is too much for one file goes on in WingModels2.luau. The places and sizes of uploaded meshes come from assets/models/wing_meshes.json. Also writes
tests/helpers/wing_numbers.luau: angles from tools/blender/wings/motion.py, to compare WingMotion with.
Nothing is written unless all wings are complete.
"""
import glob, json, math, os, re, sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.dont_write_bytecode = True
sys.path.insert(0, os.path.join(ROOT, "tools", "blender", "wings"))
import motion  # noqa: E402

OUT = os.path.join(ROOT, "src", "shared", "WingModels.luau")
LONGEST = 199000
NUMBERS = os.path.join(ROOT, "tests", "helpers", "wing_numbers.luau")
MESHES = os.path.join(ROOT, "assets", "models", "wing_meshes.json")
SLOTS = ("body", "second", "metal", "light", "glass")
POSES = ("settle", "up", "down", "fold", "open")
NEEDED = POSES[:4]


def number(v, digits=4):
    if type(v) not in (int, float) or not math.isfinite(v):
        raise ValueError("%r is no number" % (v,))
    text = "%.*f" % (digits, v)
    text = text.rstrip("0").rstrip(".") if "." in text else text
    return "0" if text in ("-0", "") else text


def row(values, digits=4):
    return "{ %s }" % ", ".join(number(v, digits) for v in values)


def host(bones, place):
    """The bone whose end is nearest to a point: it carries the point."""
    def away(b):
        c, y = b["cframe"], (4, 7, 10)
        return math.dist([c[i] + b["length"] * c[y[i]] for i in range(3)], place)
    return min(bones, key=away)["name"]


def wing_lines(name, data, meshes):
    if data["name"] != name or not re.fullmatch(r"[a-z]\w*", name):
        raise ValueError("%s.json holds the wing %r" % (name, data["name"]))
    missing = [p for p in NEEDED if p not in data["poses"]] + [p for p in ("Tip", "Aura") if p not in data["points"]]
    if missing or data["style"] not in motion.STYLES:
        raise ValueError("%s: missing %s, style %r" % (name, ", ".join(missing), data["style"]))
    order = [b["name"] for b in data["bones"]]
    if len(set(order)) != len(order):
        raise ValueError(name + ": two bones have the same name")
    lines = ["\t%s = {" % name, '\t\tstyle = "%s",' % data["style"], "\t\tspan = %s," % number(data["span"])]
    lines.append("\t\tslots = { %s }," % ", ".join('"%s"' % s for s in data["slots"]))
    if not set(data["slots"]) <= set(SLOTS):
        raise ValueError("%s: slots %r" % (name, data["slots"]))
    if meshes:
        wanted = {"%s_%s" % (s, side) for s in data["slots"] for side in "RL"}
        if set(meshes) != wanted:
            raise ValueError("%s: meshes %s" % (name, sorted(set(meshes) ^ wanted)))
        lines.append("\t\tmeshes = {")
        lines += ["\t\t\t%s = { centre = %s, size = %s }," % (m, row(meshes[m]["centre"]), row(meshes[m]["size"])) for m in sorted(meshes)]
        lines.append("\t\t},")
    lines.append("\t\tpoints = {")
    for point, place in sorted(data["points"].items()):
        # what is in the middle belongs to the back, not to one wing
        bone = "root" if abs(place[0]) < 1e-3 else host(data["bones"], place)
        lines.append('\t\t\t%s = { bone = "%s", at = %s },' % (point, bone, row(place)))
    lines += ["\t\t},", "\t\tbones = {"]
    for b in motion.bones(data).values():
        if b["parent"] != "root" and order.index(b["parent"]) >= order.index(b["name"]):
            raise ValueError("%s: %s comes before its parent" % (name, b["name"]))
        poses = ["%s = %s" % (p, row(data["poses"][p][b["name"]], 2)) for p in POSES
                 if any(data["poses"].get(p, {}).get(b["name"], ()))]
        lines.append('\t\t\t{ name = "%s", parent = "%s", kind = "%s", length = %s, stiffness = %s, delay = %s, before = %s, link = %d, order = %d, place = %s, along = %s, rest = %s, poses = { %s } },' % (
            b["name"], b["parent"], b["kind"], number(b["length"], 3), number(b["stiffness"], 3), number(b["delay"], 3), number(b["before"], 3), b["link"], b["order"],
            number(b["place"]), number(b["along"]), row(b["cframe"], 5), ", ".join(poses)))
    lines.append("\t\t},")
    if data["pistons"]:
        lines.append("\t\tpistons = { %s }," % ", ".join('{ "%s", "%s" }' % tuple(p) for p in data["pistons"]))
    return lines + ["\t},"]


# ---- numbers to compare with
class Moments(motion.Clip):
    """A wing that does one thing for ever; waves are not bent to close a loop, as in the game."""

    def __init__(self, wing, style, shares, gesture="", start=0.0):
        self.name, self.style, self.seed, self.shares, self.gesture, self.start = wing, style, 1, shares, gesture, start

    def wave(self, t, period):
        return motion.TAU * t / period

    def at(self, t):
        x = (t - self.start) / motion.GESTURES[self.gesture] if self.gesture else 0.0
        return motion.State(steps=t / 0.42, beat=0.1 + t / motion.FLIGHT[self.style]["period"], gesture=self.gesture,
                            x=x if 0 < x < 1 else 0.0, one=1 if self.gesture else 0, **self.shares)


SHARES = (dict(idle=1.0), dict(walk=1.0), dict(run=1.0), dict(fly=1.0), dict(glide=0.6, fly=0.4), dict(idle=0.5, turn=0.8, push=0.4), dict(fold=0.6))


def number_lines(name, style, data):
    data = dict(data, style=style)
    clips = [Moments(name, style, s) for s in SHARES] + [Moments(name, style, dict(idle=1.0), g, 2.0) for g in motion.OWN[style]]
    bones, lines = motion.bones(data), []
    for n, clip in enumerate(clips):
        t, side = 2.0 + 0.37 * (n % 4 + 1), 1 if n % 2 == 0 else -1
        how, result = motion.FLIGHT[style], motion.pose(data, clip, t, side)
        for i, (bone, angles) in enumerate(result.items()):
            if (i + n) % 5 and not bone.startswith("rotor"):
                continue
            late = t - bones[bone]["delay"] - (0.05 if side < 0 and not how["step"] else 0.0)
            s = clip.at(late)
            before = motion.height(clip, how, late - bones[bone]["delay"] + bones[bone]["before"])
            shares = ", ".join("%s = %s" % (k, number(v)) for k, v in clip.shares.items())
            lines.append('\t{ wing = "%s", style = "%s", bone = "%s", side = %d, now = %s, gesture = "%s", moment = { t = %s, %s, steps = %s, x = %s, h = %s, v = %s, before = %s }, angles = %s },' % (
                name, style, bone, side, number(t), clip.gesture, number(late, 6), shares, number(s.steps, 6), number(s.x, 6),
                number(motion.height(clip, how, late), 6), number(motion.rising(clip, how, late), 6), number(before, 6), row(angles, 4)))
    return lines


def main(argv):
    if not argv:
        sys.exit(__doc__)
    with open(MESHES, encoding="utf-8") as f:
        meshes = json.load(f)
    wings = {}
    for path in [p for folder in argv for p in sorted(glob.glob(os.path.join(folder, "*.json")))]:
        with open(path, encoding="utf-8") as f:
            wings[os.path.basename(path)[:-5]] = json.load(f)
    if not wings or set(meshes) - set(wings):
        raise SystemExit("missing: " + ", ".join(sorted(set(meshes) - set(wings)) or ["every wing"]))
    head = [
        "-- Generated by tools/wing_data.py from the Blender wings: do not edit, run the tool again.",
        "-- Bones, poses and points of the wings in studs and degrees, for the RIGHT wing in Roblox axes, from the root",
        "-- between the shoulder blades (+X right, +Y up, +Z away from the back). Left: x of places negative, angles",
        "-- (x, -y, -z). rest: x, y, z and rotation rows; link: number in its chain; order: number of the chain among the",
        "-- feathers; place: -1 outermost .. 1 innermost; along: 0 shoulder .. 1 tip; before: delay of the parent. A pose",
        "-- with 6 numbers also moves the bone along its own axes. meshes: only of wings that are uploaded (Assets.wings).",
    ]
    parts = [[]]
    for name, data in wings.items():
        lines = wing_lines(name, data, meshes.get(name))
        if sum(len(line) + 1 for line in head + parts[-1] + lines) > LONGEST:
            parts.append([])
        parts[-1] += lines
        print("%s: %s, %d bones a side%s" % (name, data["style"], len(data["bones"]), "" if name in meshes else ", not uploaded"))
    files = []
    for i, lines in enumerate(parts):
        path = OUT if i == 0 else OUT.replace(".luau", "%d.luau" % (i + 1))
        if i + 1 < len(parts):  # the first file has them all, whoever asks for it
            more = os.path.basename(OUT)[:-5] + str(i + 2)
            end = ["}", 'for name, wing in require("./%s") :: any do' % more, "\twings[name] = wing", "end", "return wings", ""]
            files.append((path, head + ["local wings: any = {"] + lines + end))
        else:
            files.append((path, head + ["return {"] + lines + ["}", ""]))
    numbers = ["-- Generated by tools/wing_data.py from tools/blender/wings/motion.py: angles (and shifts) of bones at some moments.", "return {"]
    samples = [(n, wings[n]["style"]) for n in ("phoenix", "mechanical", "hellfire", "diamond", "shard", "prismatic", "geode", "ancient_shard") if n in wings]
    for name, style in samples + [("phoenix", "cloth")]:
        numbers += number_lines(name, style, wings[name])
    for path, text in files + [(NUMBERS, numbers + ["}", ""])]:
        with open(path, "w", encoding="utf-8") as f:
            f.write("\n".join(text))


if __name__ == "__main__":
    main(sys.argv[1:])
