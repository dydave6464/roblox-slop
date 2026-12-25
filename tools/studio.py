#!/usr/bin/env python3
"""Talk to Roblox Studio through its MCP server.

  tools/studio.py call <tool> ['<json args>']   call any Studio MCP tool
  tools/studio.py lua <file.luau | ->           run Luau in Studio (Edit datamodel)
  tools/studio.py tools                         list tool names
The environment says which Studio window is meant; there is no default, so that nobody writes to the
owner's place by accident:
  STUDIO_FILE=<name>.rbxl   the window that has this local file open
  STUDIO_MAIN=1             the owner's window, with the published place. Its id is not in the repository:
                            STUDIO_PLACE=<id>, or else the file tools/place_id.local with nothing but the id
Without either of them, or with both, everything stops before Studio is asked. Only the list of tools
and the list of windows (call list_roblox_studios) need neither. studio_id is added by itself.
Image results are saved to /tmp/studio-shots/ and their paths printed.
"""
import base64, json, os, re, select, subprocess, sys, time

BIN = "/Applications/RobloxStudio.app/Contents/MacOS/StudioMCP"
PLACE_FILE = os.path.join(os.path.dirname(os.path.abspath(__file__)), "place_id.local")
ATTEMPTS = 15  # Studio takes a few seconds to attach to a fresh MCP process


def place_id(env=None):
    """The id of the owner's published place. Stops when it is not said, or is no id (a local file has the id 0)."""
    text, where = (os.environ if env is None else env).get("STUDIO_PLACE", ""), "STUDIO_PLACE"
    if not text and os.path.exists(PLACE_FILE):
        where = "tools/place_id.local"
        with open(PLACE_FILE) as f:
            text = f.read().strip()
    elif not text:
        raise SystemExit("The id of the owner's place is not known here. Nothing was done. Set STUDIO_PLACE=<id>, or "
                         "write the id into tools/place_id.local (Git ignores it).")
    if not re.fullmatch("[1-9][0-9]*", text):
        raise SystemExit("%s is %r, which is no id of a published place. Nothing was done." % (where, text))
    return int(text)


def chosen_window(env=None):
    """The local file whose window is meant, or None for the owner's place. Stops when it is not said."""
    env = os.environ if env is None else env
    name, main = env.get("STUDIO_FILE", ""), env.get("STUDIO_MAIN", "")
    if main not in ("", "1"):
        raise SystemExit("STUDIO_MAIN is %r; only STUDIO_MAIN=1 means the owner's window." % main)
    if name and main:
        raise SystemExit("STUDIO_FILE and STUDIO_MAIN are both set: say only one Studio window. Nothing was done.")
    if not name and not main:
        raise SystemExit("Which Studio window? Nothing was done. Set STUDIO_FILE=<name>.rbxl for the window that has "
                         "that file open. Only for the owner's place, and only if you may: STUDIO_MAIN=1")
    if main:
        place_id(env)  # stops here when it is not known, before Studio is asked
    return name or None


def window_name(name):
    return "the window with the local file %s" % name if name else "THE OWNER'S PLACE (%d)" % place_id()


def say_window(out=None):
    """The first line of every tool that writes to Studio; stops when no window is chosen."""
    print("Studio: " + window_name(chosen_window()), file=out or sys.stdout, flush=True)


class Studio:
    """anywhere: only for calls that go to no window."""

    def __init__(self, anywhere=False):
        self.file = None if anywhere else chosen_window()
        self.anywhere = anywhere
        self.p = subprocess.Popen([BIN], stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL)
        self.n = 0
        self.req("initialize", {"protocolVersion": "2024-11-05", "capabilities": {},
                                "clientInfo": {"name": "studio.py", "version": "1"}})
        self.send({"jsonrpc": "2.0", "method": "notifications/initialized"})
        self.studio_id = None

    def find_studio(self):
        """The id of the chosen Studio window."""
        if self.anywhere:
            raise SystemExit("this call needs a Studio window")
        for attempt in range(ATTEMPTS):
            r = self.req("tools/call", {"name": "list_roblox_studios", "arguments": {}})
            found = studio_for_file(r, self.file) if self.file else studio_for_place(r, place_id())
            if found:
                return found
            if attempt < ATTEMPTS - 1:
                time.sleep(2)
        raise SystemExit("Studio does not have %s open. Open it in Roblox Studio (with the MCP "
                         "server enabled) and try again." % (self.file or "place %d" % place_id()))

    def send(self, o):
        self.p.stdin.write((json.dumps(o) + "\n").encode())
        self.p.stdin.flush()

    def req(self, method, params=None, timeout=300):
        self.n += 1
        self.send({"jsonrpc": "2.0", "id": self.n, "method": method, "params": params or {}})
        end = time.time() + timeout
        while time.time() < end:
            r, _, _ = select.select([self.p.stdout], [], [], 1)
            if not r:
                continue
            line = self.p.stdout.readline()
            if not line:
                raise SystemExit("Studio MCP closed the connection")
            msg = json.loads(line)
            if msg.get("id") == self.n:
                if "error" in msg:
                    raise SystemExit("MCP error: " + json.dumps(msg["error"]))
                return msg["result"]
        raise SystemExit("timeout waiting for " + method)

    def call(self, tool, args=None, timeout=300):
        args = dict(args or {})
        if tool != "list_roblox_studios":
            self.studio_id = self.studio_id or self.find_studio()
            if args.setdefault("studio_id", self.studio_id) != self.studio_id:
                raise SystemExit("studio_id %s is not %s" % (args["studio_id"], window_name(self.file)))
        return self.req("tools/call", {"name": tool, "arguments": args}, timeout)

    def close(self):
        self.p.terminate()


def studios_in(result):
    """The windows of a list_roblox_studios result."""
    for c in result.get("content", []):
        if c.get("type") != "text":
            continue
        try:
            yield from json.loads(c["text"]).get("studios", [])
        except (ValueError, AttributeError):
            continue


def studio_for_place(result, place):
    """Picks the id for the published place out of a list_roblox_studios result (None if it is not listed)."""
    return next((s.get("id") for s in studios_in(result) if s.get("placeId") == place), None)


def studio_for_file(result, name):
    """The same for a window that has a local file open. Never a published place."""
    return next((s.get("id") for s in studios_in(result)
                 if s.get("file") == name and not s.get("placeId")), None)


def show(result):
    bad = result.get("isError")
    for i, c in enumerate(result.get("content", [])):
        if c.get("type") == "text":
            print(c["text"])
        elif c.get("type") == "image":
            os.makedirs("/tmp/studio-shots", exist_ok=True)
            path = "/tmp/studio-shots/%d-%d.%s" % (time.time() * 1000, i, c.get("mimeType", "image/png").split("/")[-1])
            with open(path, "wb") as f:
                f.write(base64.b64decode(c["data"]))
            print("IMAGE:", path)
    return 1 if bad else 0


def main():
    a = sys.argv[1:]
    if not a:
        raise SystemExit(__doc__)
    anywhere = a[0] == "tools" or a[:2] == ["call", "list_roblox_studios"]
    if not anywhere:
        say_window(sys.stderr)  # not among the answers, which other programs may read
    s = Studio(anywhere)
    try:
        if a[0] == "tools":
            for t in s.req("tools/list")["tools"]:
                print(t["name"])
            return 0
        if a[0] == "call":
            return show(s.call(a[1], json.loads(a[2]) if len(a) > 2 else {}))
        if a[0] == "lua":
            code = sys.stdin.read() if a[1] == "-" else open(a[1]).read()
            args = {"code": code, "datamodel_type": "Edit"}
            if len(a) > 2:
                args["datamodel_type"] = a[2]
            return show(s.call("execute_luau", args))
        raise SystemExit(__doc__)
    finally:
        s.close()


if __name__ == "__main__":
    sys.exit(main())
