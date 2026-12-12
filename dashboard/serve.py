#!/usr/bin/env python3
"""Shows the live progress page at http://127.0.0.1:8777 (this computer only).

It only reads the project, except for one file it may write: status/plot_choice.json,
when you press "Choose this design".

Start:  python3 dashboard/serve.py
Stop:   press Ctrl+C
"""
import argparse
import base64
import datetime
import errno
import hashlib
import json
import os
import pathlib
import re
import socket
import sys
import tempfile
import threading
import time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import unquote

HERE = pathlib.Path(__file__).resolve().parent
NAME = r"[A-Za-z0-9][A-Za-z0-9_-]*"

PAGE_FILES = {"/": "index.html"}
PAGE_FILES.update({"/" + name: name for name in (
    "index.html", "style.css", "app.js", "viewer.js", "moves.js",
    "vendor/three/build/three.module.min.js",
    "vendor/three/build/three.core.min.js",
    "vendor/three/addons/loaders/GLTFLoader.js",
    "vendor/three/addons/controls/OrbitControls.js",
    "vendor/three/addons/utils/BufferGeometryUtils.js",
    "vendor/three/addons/environments/RoomEnvironment.js",
)})

# The only project files that can ever be served.
PROJECT_FILES = re.compile(
    r"/(?:(?:robots|status)/%s\.json|plots/plots\.json|cores/cores\.json|biomes/biomes\.json|guards/guards\.json"
    r"|(?:robots|plots|cores|biomes|guards)/models/%s\.glb|(?:robots|plots|cores|biomes|guards)/renders/%s\.png)" % (NAME, NAME, NAME))

CONTENT_TYPES = {
    ".html": "text/html; charset=utf-8", ".css": "text/css; charset=utf-8",
    ".js": "text/javascript; charset=utf-8", ".json": "application/json; charset=utf-8",
    ".glb": "model/gltf-binary", ".png": "image/png",
}

DATA_FILES = {
    "rarities": ("robots/rarities.json", list),
    "robots": ("robots/robots.json", list),
    "model_status": ("status/models.json", dict),
    "tasks": ("status/tasks.json", list),
    "plots": ("plots/plots.json", list),
    "plot_status": ("status/plots.json", dict),
    "plot_choice": ("status/plot_choice.json", dict),
    "cores": ("cores/cores.json", list),
    "core_status": ("status/cores.json", dict),
    "biomes": ("biomes/biomes.json", list),
    "biome_status": ("status/biomes.json", dict),
    "guards": ("guards/guards.json", list),
}
CHOICE_URL = "/api/plot-choice"
MAX_CHOICE_BYTES = 1024


class Refused(Exception):
    """A request that was turned down, with a plain explanation for the person using the page."""

    def __init__(self, status, message):
        super().__init__(message)
        self.status = status


def project_file(root, relative):
    """The path if it is a real file exactly where it claims to be, else None (no symlinks)."""
    path = root / relative
    try:
        return path if path.is_file() and path.resolve() == path else None
    except (OSError, RuntimeError, ValueError):
        return None


def find_file(root, url_path):
    """Map a request path to an allowed file, or None."""
    path = unquote(url_path)
    if path in PAGE_FILES:
        return HERE / PAGE_FILES[path]
    if PROJECT_FILES.fullmatch(path):
        return project_file(root, path[1:])
    return None


def reject_constant(value):
    raise ValueError("not valid JSON: " + value)


class ProjectState:
    """Reads the project's files, remembering the last good version of each JSON file."""

    def __init__(self, root):
        self.root = root
        self.last_good = {}
        self.lock = threading.Lock()

    def read_json(self, key):
        relative, expected_type = DATA_FILES[key]
        state = "missing"
        path = project_file(self.root, relative)
        if path:
            try:
                modified = path.stat().st_mtime
                data = json.loads(path.read_text(encoding="utf-8"), parse_constant=reject_constant)
                if not isinstance(data, expected_type):
                    raise ValueError("unexpected shape")
                self.last_good[key] = (data, modified)
                state = "ok"
            except FileNotFoundError:
                pass
            except (OSError, ValueError, RecursionError):
                state = "unreadable"
        if key == "plot_choice" and state == "missing":
            self.last_good.pop(key, None)  # no file means nothing is chosen
        data, modified = self.last_good.get(key, (None, None))
        return {"file": relative, "state": state, "data": data, "modified": modified}

    def versions(self, folder, suffix):
        """{robot id: version}; the version changes whenever the file does."""
        found = {}
        for path in sorted((self.root / folder).glob("*" + suffix)):
            if re.fullmatch(NAME, path.stem) and project_file(self.root, folder + "/" + path.name):
                try:
                    info = path.stat()
                except OSError:
                    continue
                found[path.stem] = "%d-%d" % (info.st_mtime_ns, info.st_size)
        return found

    def snapshot(self):
        with self.lock:
            return {
                "time": time.time(),
                "files": {key: self.read_json(key) for key in DATA_FILES},
                "models": self.versions("robots/models", ".glb"),
                "renders": self.versions("robots/renders", ".png"),
                "plot_models": self.versions("plots/models", ".glb"),
                "plot_renders": self.versions("plots/renders", ".png"),
                "core_models": self.versions("cores/models", ".glb"),
                "core_renders": self.versions("cores/renders", ".png"),
                "biome_models": self.versions("biomes/models", ".glb"),
                "biome_renders": self.versions("biomes/renders", ".png"),
                "guard_models": self.versions("guards/models", ".glb"),
            }

    def choose_plot(self, plot_id):
        """Save the chosen plot design. This is the only thing the server ever writes."""
        with self.lock:
            plots, status = self.read_json("plots"), self.read_json("plot_status")
            if plots["state"] != "ok" or status["state"] == "unreadable":
                raise Refused(503, "The list of designs can't be read right now. Try again in a moment.")
            if not any(isinstance(plot, dict) and plot.get("id") == plot_id for plot in plots["data"]):
                raise Refused(404, "That design is not in the list.")
            progress = status["data"].get(plot_id) if status["state"] == "ok" else None
            built = isinstance(progress, dict) and progress.get("status") == "done"
            if not built or plot_id not in self.versions("plots/models", ".glb"):
                raise Refused(409, "That design is not built yet, so it can't be chosen.")
            choice = {"id": plot_id,
                      "updated": datetime.datetime.now().astimezone().isoformat(timespec="seconds")}
            try:
                self.write_choice(choice)
            except OSError as error:
                raise Refused(500, "The choice could not be written to disk.") from error
            return choice

    def write_choice(self, choice):
        folder = self.root / "status"
        if folder.resolve() != folder:
            raise OSError("status is a link to another folder")
        handle, temporary = tempfile.mkstemp(prefix=".plot_choice-", dir=str(folder))
        try:
            with os.fdopen(handle, "w", encoding="utf-8") as file:
                json.dump(choice, file)
                file.flush()
                os.fsync(file.fileno())
            os.chmod(temporary, 0o644)
            os.replace(temporary, str(folder / "plot_choice.json"))
        except BaseException:
            os.unlink(temporary)
            raise


def security_policy():
    """Only this server's own files may load. The one inline script (import map) is allowed by hash."""
    try:
        html = (HERE / "index.html").read_text(encoding="utf-8")
    except OSError:
        html = ""
    match = re.search(r'<script type="importmap">(.*?)</script>', html, re.S)
    digest = hashlib.sha256((match.group(1) if match else "").encode()).digest()
    return ("default-src 'self'; script-src 'self' 'sha256-%s'; img-src 'self' blob: data:; "
            "connect-src 'self' blob: data:; object-src 'none'; base-uri 'none'; "
            "form-action 'none'; frame-ancestors 'none'" % base64.b64encode(digest).decode())


class Handler(BaseHTTPRequestHandler):
    timeout = 15

    def host_allowed(self):
        # Refusing other host names stops other websites reading this page's data.
        port = self.server.server_address[1]
        return self.headers.get("Host") in ("127.0.0.1:%d" % port, "localhost:%d" % port)

    def do_POST(self):
        self.close_connection = True
        if self.path != CHOICE_URL:
            return self.send_error(501, "This page is read-only")
        try:
            status, answer = 200, self.server.state.choose_plot(self.read_choice())
        except Refused as error:
            status, answer = error.status, {"error": str(error)}
        self.reply(status, json.dumps(answer).encode(), CONTENT_TYPES[".json"])

    def read_choice(self):
        length = self.headers.get("Content-Length", "")
        size = int(length) if re.fullmatch(r"[0-9]{1,12}", length) else None
        if size is not None and size <= 65536:
            body = self.rfile.read(size)  # read it even if refused, so the browser gets the answer
        if not self.host_allowed() or self.headers.get("Origin") != "http://" + self.headers["Host"]:
            raise Refused(403, "Only this page can save a choice.")
        if self.headers.get("Content-Type", "").split(";")[0].strip().lower() != "application/json":
            raise Refused(415, "The choice must be sent as JSON.")
        if size is None:
            raise Refused(400, "The request has no valid length.")
        if size > MAX_CHOICE_BYTES:
            raise Refused(413, "The request is too large.")
        try:
            choice = json.loads(body.decode("utf-8"), parse_constant=reject_constant)
        except (ValueError, RecursionError):
            raise Refused(400, "The request is not valid JSON.") from None
        if not isinstance(choice, dict) or set(choice) != {"id"} or not isinstance(choice["id"], str):
            raise Refused(400, "The request must contain only a design id.")
        return choice["id"]

    def do_GET(self):
        if not self.host_allowed():
            return self.reply(403, b"Not allowed", "text/plain")
        url_path = self.path.split("?", 1)[0]
        if url_path == "/api/state":
            body = json.dumps(self.server.state.snapshot()).encode()
            return self.reply(200, body, CONTENT_TYPES[".json"])
        path = find_file(self.server.state.root, url_path)
        try:
            body = path.read_bytes() if path else None
        except OSError:
            body = None
        if body is None:
            return self.reply(404, b"Not found", "text/plain")
        self.reply(200, body, CONTENT_TYPES[path.suffix])

    do_HEAD = do_GET

    def reply(self, status, body, content_type):
        try:
            self.send_response(status)
            self.send_header("Content-Type", content_type)
            self.send_header("Content-Length", str(len(body)))
            self.send_header("Cache-Control", "no-store")
            self.send_header("X-Content-Type-Options", "nosniff")
            self.send_header("Content-Security-Policy", security_policy())
            self.end_headers()
            if self.command != "HEAD":
                self.wfile.write(body)
        except ConnectionError:
            self.close_connection = True  # the browser went away

    def log_message(self, *args):
        pass


class Server(ThreadingHTTPServer):
    daemon_threads = True


def make_server(root, port):
    server = Server(("127.0.0.1", port), Handler)
    server.state = ProjectState(pathlib.Path(root).resolve())
    return server


def port_in_use(port):
    # macOS can allow a second bind next to a program listening on all addresses, so try connecting.
    with socket.socket() as probe:
        probe.settimeout(1)
        return probe.connect_ex(("127.0.0.1", port)) == 0


def main():
    parser = argparse.ArgumentParser(description="Live progress page for the robot game.")
    parser.add_argument("--port", type=int, default=8777)
    parser.add_argument("--root", type=pathlib.Path, default=HERE.parent,
                        help="project folder to show (default: the folder above dashboard/)")
    options = parser.parse_args()
    busy = "Port %d is already in use. The page may already be running: open http://127.0.0.1:%d\n" \
           "Otherwise choose another port, for example: --port %d" % (options.port, options.port, options.port + 1)
    if not options.root.is_dir():
        sys.exit("Project folder not found: %s" % options.root)
    if port_in_use(options.port):
        sys.exit(busy)
    try:
        server = make_server(options.root, options.port)
    except OSError as error:
        sys.exit(busy if error.errno == errno.EADDRINUSE else "Could not start: %s" % error)
    print("Progress page: http://127.0.0.1:%d  (Ctrl+C to stop)" % server.server_address[1], flush=True)
    try:
        server.serve_forever()
    except KeyboardInterrupt:
        print("\nStopped.")
    finally:
        server.server_close()


if __name__ == "__main__":
    main()
