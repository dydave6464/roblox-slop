"""usage: set_task.py id status [note] [title group owner]  -- updates status/tasks.json safely"""
import datetime, json, os, pathlib, sys
f = pathlib.Path(__file__).with_name("tasks.json")
tasks = json.loads(f.read_text()) if f.exists() else []
a = sys.argv[1:] + [""] * 6
assert a[1] in ("pending", "in_progress", "blocked", "done"), a[1]
t = next((x for x in tasks if x["id"] == a[0]), None)
if t is None:
    t = {"id": a[0], "title": a[3] or a[0], "group": a[4], "owner": a[5]}
    tasks.append(t)
t.update(status=a[1], note=a[2], updated=datetime.datetime.now().astimezone().isoformat(timespec="seconds"))
tmp = f.with_suffix(".tmp"); tmp.write_text(json.dumps(tasks, indent=2)); os.replace(tmp, f)
