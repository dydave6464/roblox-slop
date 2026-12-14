"""The sleeping poses of the guards.

  python3 tools/sleep/build.py page OUT.html     a page with all guards; window.__poses() gives the numbers
  python3 tools/sleep/build.py write poses.json  those numbers -> src/shared/SleepPoses.luau

The page uses the shapes and movements of the game (robots/roblox). It looks along +Z and Roblox along -Z, so x and z
change sign (a half turn)."""
import base64, json, pathlib, sys

HERE = pathlib.Path(__file__).resolve().parent
ROOT = HERE.parents[1]
GUARDS = "pendulowl snailspring jellywatt eelectra moltmole stingjet lazerpent beamantis prowlaser cosmowhale".split()


def data(robot):
    d = json.loads((ROOT / f"robots/roblox/{robot}.json").read_text())
    return {"glb": base64.b64encode((ROOT / f"robots/roblox/{robot}.glb").read_bytes()).decode(),
            **{k: d[k] for k in ("fps", "frames", "moves", "pivots")}, "blinks": d.get("blinks") or {}}


def page(out):
    text = (HERE / "page.html").read_text()
    text = text.replace("/*ROBOTS*/", "const ROBOTS=" + json.dumps({r: data(r) for r in GUARDS}))
    pathlib.Path(out).write_text(text.replace("/*POSES*/", (HERE / "poses.js").read_text()))


def write(source):
    poses = json.loads(pathlib.Path(source).read_text())
    if set(poses) != set(GUARDS):
        sys.exit(f"not all guards: {sorted(set(GUARDS) ^ set(poses))}")
    out = ["-- How a guard sleeps. Made by tools/sleep/build.py: don't change it by hand.",
           "-- bed: where its parts are. full: the same with its chest full of air. chest: the parts that swell, by this much.",
           "-- zzz: the place above its head where the Z's come from.", "return {"]
    for robot, sleep in sorted(poses.items()):
        known = json.loads((ROOT / f"robots/roblox/{robot}.json").read_text())["pivots"]
        out.append(f"\t{robot} = {{")
        x, y, z = sleep["zzz"]
        out.append(f"\t\tby = {sleep['by']}, zzz = {{ {-x + 0:.3f}, {y:.3f}, {-z + 0:.3f} }},")
        out.append("\t\tchest = { " + ", ".join(f'["{n}"] = true' for n in sleep["chest"]) + " },")
        for pose in ("bed", "full"):
            parts = sleep[pose]
            if set(parts) != set(known):
                sys.exit(f"{robot}: other parts than in the game: {sorted(set(parts) ^ set(known))}")
            out.append(f"\t\t{pose} = {{")
            for name, (x, y, z, a, b, c, d) in sorted(parts.items()):
                out.append(f'\t\t\t["{name}"] = {{ ' + ", ".join(f"{n + 0:.4f}" for n in (-x, y, -z, -a, b, -c, d)) + " },")
            out.append("\t\t},")
        out.append("\t},")
    (ROOT / "src/shared/SleepPoses.luau").write_text("\n".join(out + ["}"]) + "\n")
    print(len(poses), "poses")


if __name__ == "__main__":
    {"page": page, "write": write}[sys.argv[1]](sys.argv[2])
