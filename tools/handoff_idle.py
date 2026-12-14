"""Run by Claude Code (hooks in .claude/settings.local.json): updates HANDOFF.md when a chat is left alone.

`arm` runs in the background each time Claude finishes an answer. It waits 55 minutes and then wakes
the chat (exit code 2 with asyncRewake). `cancel` runs when the user sends a message and stops the wait.
A chat is woken once per message of the user, so an idle chat does not keep waking itself.
"""
import json
import os
import pathlib
import sys
import tempfile
import time

IDLE = float(os.environ.get("HANDOFF_IDLE_SECONDS", 55 * 60))
MESSAGE = """Automatic, not from the user: this chat has been idle for about 55 minutes. Save its progress in HANDOFF.md.
- Details go in this chat's topic file in docs/handoff/ (table at the top of HANDOFF.md). In HANDOFF.md only change this chat's row, the questions and the lists: every new chat reads it, so keep it short.
- Read the files again first: other chats edit them too. Change only what belongs to this chat, with small edits.
- Add what is missing: decisions of the user, what is finished, what is half done and the next step, what was and was not tested, open questions.
- They are public: no personal details. If nothing is missing, change nothing.
- Do nothing else: no other work, no Studio, no Blender, no commit. Answer in one line."""

data = json.load(sys.stdin)
session = data.get("session_id", "")
if not session:
    sys.exit(0)
folder = pathlib.Path(tempfile.gettempdir()) / "claude-handoff-idle"
folder.mkdir(exist_ok=True)
state = folder / pathlib.Path(session).name  # holds the id of the running wait, or "woken"


def read():
    try:
        return state.read_text()
    except FileNotFoundError:
        return ""


if sys.argv[1] == "cancel":
    # The wake-up passes through here as a message too; counting it would wake the chat every hour
    if MESSAGE.splitlines()[0] not in data.get("prompt", ""):
        state.unlink(missing_ok=True)
    sys.exit(0)

if read() == "woken":  # this answer was the update itself: wait for the user
    sys.exit(0)

me, parent = str(os.getpid()), os.getppid()
state.write_text(me)
end = time.time() + IDLE  # clock time, so time the Mac sleeps counts too
while time.time() < end:
    time.sleep(min(15, max(0.1, end - time.time())))
    if read() != me or os.getppid() != parent:  # the chat went on, or was closed
        sys.exit(0)
state.write_text("woken")
print(MESSAGE, file=sys.stderr)
sys.exit(2)
