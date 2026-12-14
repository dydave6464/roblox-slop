"""Run by Claude Code just before it compacts: lists recently changed files in docs/handoff/changed-files.md."""
import pathlib
import time

ROOT = pathlib.Path(__file__).resolve().parent.parent
SKIP = {".git", "__pycache__", "node_modules", ".claude"}
path = ROOT / "docs" / "handoff" / "changed-files.md"
since = time.time() - 6 * 3600
changed = sorted(
    (p for p in ROOT.rglob("*") if p.is_file() and p != path and not SKIP & set(p.parts) and p.stat().st_mtime > since),
    key=lambda p: -p.stat().st_mtime,
)
lines = [f"- `{p.relative_to(ROOT)}` ({time.strftime('%H:%M', time.localtime(p.stat().st_mtime))})" for p in changed[:40]]
path.parent.mkdir(parents=True, exist_ok=True)
path.write_text("# Files changed recently: written by `tools/handoff_stamp.py` just before compacting\n" + f"\n## Files changed in the 6 hours before {time.strftime('%Y-%m-%d %H:%M')}\n\n" + "\n".join(lines) + "\n")
# What this prints is added to the instructions for the summary
print("HANDOFF.md and docs/handoff/ in the project record decisions and state. Keep in the summary: the user's latest request word for word, unfinished steps, and what was and was not tested.")
