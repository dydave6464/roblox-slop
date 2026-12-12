"""Run from the project folder: python3 -m unittest discover -s dashboard/tests"""
import datetime
import http.client
import json
import os
import pathlib
import socket
import subprocess
import sys
import tempfile
import threading
import unittest
from unittest import mock

DASHBOARD = pathlib.Path(__file__).resolve().parents[1]
sys.path.insert(0, str(DASHBOARD))
import serve  # noqa: E402


class ServerCase(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.root = pathlib.Path(tmp.name).resolve()
        for folder in ("robots/models", "robots/renders", "plots/models", "plots/renders",
                       "cores/models", "cores/renders", "biomes/models", "biomes/renders", "status", "docs"):
            (self.root / folder).mkdir(parents=True)
        (self.root / "secret.txt").write_text("SECRET")
        (self.root / ".env").write_text("SECRET")
        self.server = serve.make_server(self.root, 0)
        self.port = self.server.server_address[1]
        threading.Thread(target=self.server.serve_forever, args=(0.01,), daemon=True).start()
        self.addCleanup(self.server.server_close)
        self.addCleanup(self.server.shutdown)

    def write(self, name, text):
        (self.root / name).write_text(text)

    def request(self, path, method="GET", host=None):
        conn = http.client.HTTPConnection("127.0.0.1", self.port, timeout=5)
        self.addCleanup(conn.close)
        conn.request(method, path, headers={"Host": host or "127.0.0.1:%d" % self.port})
        response = conn.getresponse()
        return response.status, response.read(), response

    def state(self):
        status, body, _ = self.request("/api/state")
        self.assertEqual(status, 200)
        return json.loads(body)


class AllowlistTests(ServerCase):
    def test_allowed_project_files_are_served(self):
        self.write("robots/robots.json", "[]")
        self.write("status/tasks.json", "[]")
        self.write("robots/models/bolt-1.glb", "glTF")
        self.write("robots/renders/bolt-1.png", "png")
        for path in ("/robots/robots.json", "/status/tasks.json",
                     "/robots/models/bolt-1.glb?v=12", "/robots/renders/bolt-1.png"):
            with self.subTest(path):
                self.assertEqual(self.request(path)[0], 200)

    def test_dashboard_pages_are_served_with_security_headers(self):
        for path in ("/", "/app.js", "/viewer.js", "/style.css",
                     "/vendor/three/build/three.module.min.js"):
            with self.subTest(path):
                status, _, response = self.request(path)
                self.assertEqual(status, 200)
                self.assertIn("default-src 'self'", response.headers["Content-Security-Policy"])

    def test_everything_else_is_refused(self):
        self.write("robots/CONTRACT.md", "SECRET")
        self.write("status/set_task.py", "SECRET")
        self.write("robots/models/notes.txt", "SECRET")
        self.write("docs/x.json", "SECRET")
        for path in ("/secret.txt", "/.env", "/robots/CONTRACT.md", "/status/set_task.py",
                     "/robots/models/notes.txt", "/docs/x.json", "/serve.py",
                     "/tests/test_serve.py", "/robots/", "/robots/models/", "/.git/config"):
            with self.subTest(path):
                status, body, _ = self.request(path)
                self.assertEqual(status, 404)
                self.assertNotIn(b"SECRET", body)

    def test_path_traversal_is_refused(self):
        self.write("docs/x.json", "SECRET")
        self.write("secret.json", "SECRET")
        for path in ("/../secret.txt", "/robots/../secret.txt", "/robots/../secret.json",
                     "/robots/%2e%2e/secret.json", "/robots/..%2fsecret.json",
                     "/robots/%252e%252e%252fsecret.json", "/robots/..%5csecret.json",
                     "/robots/models/../../secret.json", "/vendor/../serve.py",
                     "/vendor/%2e%2e/serve.py", "//secret.txt", "/robots//robots.json",
                     "/robots/robots.json%00.png", "/robots/robots.json%0a",
                     "/robots/%2e%2e/docs/x.json"):
            with self.subTest(path):
                status, body, _ = self.request(path)
                self.assertEqual(status, 404)
                self.assertNotIn(b"SECRET", body)

    def test_symlinks_out_of_the_folder_are_refused(self):
        os.symlink(self.root / "secret.txt", self.root / "robots/models/evil.glb")
        os.symlink(self.root / "secret.txt", self.root / "robots/robots.json")
        self.assertEqual(self.request("/robots/models/evil.glb")[0], 404)
        self.assertEqual(self.request("/robots/robots.json")[0], 404)
        state = self.state()
        self.assertEqual(state["models"], {})
        self.assertEqual(state["files"]["robots"]["state"], "missing")

    def test_write_methods_do_nothing(self):
        self.write("status/tasks.json", "[]")
        for method in ("POST", "PUT", "DELETE", "PATCH"):
            with self.subTest(method):
                self.assertEqual(self.request("/status/tasks.json", method)[0], 501)
        self.assertEqual((self.root / "status/tasks.json").read_text(), "[]")

    def test_other_host_names_are_refused(self):
        self.assertEqual(self.request("/api/state", host="evil.example:%d" % self.port)[0], 403)
        self.assertEqual(self.request("/api/state", host="localhost:%d" % self.port)[0], 200)

    def test_listens_on_this_computer_only(self):
        self.assertEqual(self.server.server_address[0], "127.0.0.1")


class StateTests(ServerCase):
    def test_missing_files_are_reported_as_missing_not_invented(self):
        state = self.state()
        self.assertEqual(set(state["files"]), {"rarities", "robots", "model_status", "tasks", "guards",
                                               "plots", "plot_status", "plot_choice",
                                               "cores", "core_status", "biomes", "biome_status"})
        for entry in state["files"].values():
            self.assertEqual(entry["state"], "missing")
            self.assertIsNone(entry["data"])

    def test_good_json_is_returned(self):
        self.write("status/tasks.json", '[{"id":"a"}]')
        entry = self.state()["files"]["tasks"]
        self.assertEqual((entry["state"], entry["data"]), ("ok", [{"id": "a"}]))

    def test_bad_json_or_removed_file_keeps_last_good_data(self):
        self.write("robots/robots.json", '[{"id":"a"}]')
        self.state()
        for broken in ('[{"id":"a"', "", "{}", "[NaN]"):
            with self.subTest(broken):
                self.write("robots/robots.json", broken)
                entry = self.state()["files"]["robots"]
                self.assertEqual((entry["state"], entry["data"]), ("unreadable", [{"id": "a"}]))
        (self.root / "robots/robots.json").unlink()
        entry = self.state()["files"]["robots"]
        self.assertEqual((entry["state"], entry["data"]), ("missing", [{"id": "a"}]))
        self.write("robots/robots.json", "[]")
        entry = self.state()["files"]["robots"]
        self.assertEqual((entry["state"], entry["data"]), ("ok", []))

    def test_bad_json_with_no_good_version_has_no_data(self):
        self.write("status/tasks.json", "[")
        entry = self.state()["files"]["tasks"]
        self.assertEqual((entry["state"], entry["data"]), ("unreadable", None))

    def test_model_version_changes_when_the_file_changes(self):
        self.write("robots/models/bolt.glb", "one")
        self.write("robots/models/ignore me.glb", "x")
        first = self.state()["models"]
        self.assertEqual(list(first), ["bolt"])
        self.write("robots/models/bolt.glb", "longer")
        self.assertNotEqual(self.state()["models"]["bolt"], first["bolt"])


class PlotFileTests(ServerCase):
    def test_plot_files_are_served(self):
        self.write("plots/plots.json", "[]")
        self.write("status/plots.json", "{}")
        self.write("status/plot_choice.json", "{}")
        self.write("plots/models/fort.glb", "glTF")
        self.write("plots/renders/fort.png", "png")
        for path in ("/plots/plots.json", "/status/plots.json", "/status/plot_choice.json",
                     "/plots/models/fort.glb?v=1", "/plots/renders/fort.png"):
            with self.subTest(path):
                self.assertEqual(self.request(path)[0], 200)
        state = self.state()
        self.assertEqual(list(state["plot_models"]), ["fort"])
        self.assertEqual(list(state["plot_renders"]), ["fort"])

    def test_other_plot_files_are_refused(self):
        for name in ("plots/CONTRACT.md", "plots/other.json", "plots/models/a.json",
                     "plots/models/a.py", "plots/renders/a.glb", "secret.json"):
            self.write(name, "SECRET")
        os.symlink(self.root / "secret.txt", self.root / "plots/models/evil.glb")
        for path in ("/plots/CONTRACT.md", "/plots/other.json", "/plots/models/a.json",
                     "/plots/models/a.py", "/plots/renders/a.glb", "/plots/models/evil.glb",
                     "/plots/", "/plots/../secret.json", "/plots/models/%2e%2e/%2e%2e/secret.json"):
            with self.subTest(path):
                status, body, _ = self.request(path)
                self.assertEqual(status, 404)
                self.assertNotIn(b"SECRET", body)


class CoreFileTests(ServerCase):
    def test_core_files_are_served(self):
        self.write("cores/cores.json", '[{"id":"scrap-core"}]')
        self.write("status/cores.json", '{"scrap-core":{"status":"done"}}')
        self.write("cores/models/scrap-core.glb", "glTF")
        self.write("cores/renders/scrap-core.png", "png")
        for path in ("/cores/cores.json", "/status/cores.json",
                     "/cores/models/scrap-core.glb?v=1", "/cores/renders/scrap-core.png"):
            with self.subTest(path):
                self.assertEqual(self.request(path)[0], 200)
        state = self.state()
        self.assertEqual(state["files"]["cores"]["data"], [{"id": "scrap-core"}])
        self.assertEqual(state["files"]["core_status"]["data"], {"scrap-core": {"status": "done"}})
        self.assertEqual(list(state["core_models"]), ["scrap-core"])
        self.assertEqual(list(state["core_renders"]), ["scrap-core"])

    def test_other_core_files_are_refused(self):
        for name in ("cores/CONTRACT.md", "cores/other.json", "cores/plots.json", "plots/cores.json",
                     "cores/models/a.py", "cores/models/a.png", "cores/renders/a.glb", "secret.json"):
            self.write(name, "SECRET")
        os.symlink(self.root / "secret.txt", self.root / "cores/models/evil.glb")
        for path in ("/cores/CONTRACT.md", "/cores/other.json", "/cores/plots.json", "/plots/cores.json",
                     "/cores/models/a.py", "/cores/models/a.png", "/cores/renders/a.glb",
                     "/cores/models/evil.glb", "/cores/", "/cores/../secret.json",
                     "/cores/models/%2e%2e/%2e%2e/secret.json"):
            with self.subTest(path):
                status, body, _ = self.request(path)
                self.assertEqual(status, 404)
                self.assertNotIn(b"SECRET", body)

    def test_cores_cannot_be_written(self):
        self.write("cores/cores.json", "[]")
        for path in ("/cores/cores.json", "/status/cores.json", "/api/core-choice"):
            with self.subTest(path):
                self.assertEqual(self.request(path, "POST")[0], 501)


class BiomeFileTests(ServerCase):
    def test_biome_files_are_served(self):
        self.write("biomes/biomes.json", '[{"id":"forest"}]')
        self.write("status/biomes.json", '{"forest":{"status":"done"}}')
        self.write("biomes/models/forest.glb", "glTF")
        self.write("biomes/renders/forest.png", "png")
        for path in ("/biomes/biomes.json", "/status/biomes.json",
                     "/biomes/models/forest.glb?v=1", "/biomes/renders/forest.png"):
            with self.subTest(path):
                self.assertEqual(self.request(path)[0], 200)
        state = self.state()
        self.assertEqual(state["files"]["biomes"]["data"], [{"id": "forest"}])
        self.assertEqual(state["files"]["biome_status"]["data"], {"forest": {"status": "done"}})
        self.assertEqual(list(state["biome_models"]), ["forest"])
        self.assertEqual(list(state["biome_renders"]), ["forest"])

    def test_other_biome_files_are_refused(self):
        for name in ("biomes/CONTRACT.md", "biomes/other.json", "biomes/cores.json", "cores/biomes.json",
                     "biomes/models/a.py", "biomes/models/a.png", "biomes/renders/a.glb", "secret.json"):
            self.write(name, "SECRET")
        os.symlink(self.root / "secret.txt", self.root / "biomes/models/evil.glb")
        for path in ("/biomes/CONTRACT.md", "/biomes/other.json", "/biomes/cores.json", "/cores/biomes.json",
                     "/biomes/models/a.py", "/biomes/models/a.png", "/biomes/renders/a.glb",
                     "/biomes/models/evil.glb", "/biomes/", "/biomes/../secret.json",
                     "/biomes/models/%2e%2e/%2e%2e/secret.json"):
            with self.subTest(path):
                status, body, _ = self.request(path)
                self.assertEqual(status, 404)
                self.assertNotIn(b"SECRET", body)

    def test_biomes_cannot_be_written(self):
        self.write("biomes/biomes.json", "[]")
        for path in ("/biomes/biomes.json", "/status/biomes.json", "/api/biome-choice"):
            with self.subTest(path):
                self.assertEqual(self.request(path, "POST")[0], 501)


class PlotChoiceTests(ServerCase):
    def setUp(self):
        super().setUp()
        self.choice = self.root / "status/plot_choice.json"
        self.write("plots/plots.json", json.dumps([
            {"id": "fort", "recommended": True}, {"id": "hangar"}, {"id": "lab"}, {"id": "no-file"}]))
        self.write("status/plots.json", json.dumps({
            "fort": {"status": "done"}, "hangar": {"status": "done"}, "lab": {"status": "building"},
            "no-file": {"status": "done"}, "unlisted": {"status": "done"}}))
        for name in ("fort", "hangar", "lab", "unlisted"):
            self.write("plots/models/%s.glb" % name, "glTF")

    def choose(self, body, path="/api/plot-choice", method="POST", **changes):
        headers = {"Host": "127.0.0.1:%d" % self.port, "Origin": "http://127.0.0.1:%d" % self.port,
                   "Content-Type": "application/json"}
        headers.update({key.replace("_", "-"): value for key, value in changes.items()})
        headers = {key: value for key, value in headers.items() if value is not None}
        conn = http.client.HTTPConnection("127.0.0.1", self.port, timeout=5)
        self.addCleanup(conn.close)
        conn.request(method, path, body if isinstance(body, (str, bytes)) else json.dumps(body), headers)
        response = conn.getresponse()
        return response.status, response.read()

    def assert_refused(self, expected, body, **kwargs):
        before = sorted(str(p) for p in self.root.rglob("*"))
        status, reply = self.choose(body, **kwargs)
        self.assertEqual(status, expected, reply)
        self.assertEqual(sorted(str(p) for p in self.root.rglob("*")), before)

    def test_choice_is_saved_and_can_be_changed(self):
        files_before = {p for p in self.root.rglob("*")}
        for name in ("fort", "hangar"):
            status, body = self.choose({"id": name})
            self.assertEqual(status, 200)
            saved = json.loads(self.choice.read_text())
            self.assertEqual(saved, json.loads(body))
            self.assertEqual(set(saved), {"id", "updated"})
            self.assertEqual(saved["id"], name)
            self.assertIsNotNone(datetime.datetime.fromisoformat(saved["updated"]).tzinfo)
            self.assertEqual(self.state()["files"]["plot_choice"]["data"], saved)
        self.assertEqual({p for p in self.root.rglob("*")} - files_before, {self.choice})

    def test_localhost_page_can_choose(self):
        host = "localhost:%d" % self.port
        self.assertEqual(self.choose({"id": "fort"}, Host=host, Origin="http://" + host)[0], 200)

    def test_recommended_is_not_a_choice(self):
        entry = self.state()["files"]["plot_choice"]
        self.assertEqual((entry["state"], entry["data"]), ("missing", None))

    def test_removing_the_file_clears_the_choice(self):
        self.choose({"id": "fort"})
        self.state()
        self.choice.unlink()
        self.assertIsNone(self.state()["files"]["plot_choice"]["data"])

    def test_other_websites_are_refused(self):
        for origin in (None, "null", "http://evil.example", "https://127.0.0.1:%d" % self.port,
                       "http://127.0.0.1:1", "http://localhost:%d" % self.port):
            with self.subTest(origin):
                self.assert_refused(403, {"id": "fort"}, Origin=origin)
        evil = "evil.example:%d" % self.port
        self.assert_refused(403, {"id": "fort"}, Host=evil, Origin="http://" + evil)

    def test_only_json_content_type_is_accepted(self):
        for kind in (None, "text/plain", "application/x-www-form-urlencoded", "application/jsonp"):
            with self.subTest(kind):
                self.assert_refused(415, {"id": "fort"}, Content_Type=kind)
        self.assertEqual(self.choose({"id": "fort"}, Content_Type="application/json; charset=utf-8")[0], 200)

    def test_body_size_is_limited(self):
        self.assert_refused(413, json.dumps({"id": "fort"}) + " " * 5000)
        self.assert_refused(413, "", Content_Length="99999999999")
        self.assert_refused(400, "", Content_Length="-1")
        self.assert_refused(400, "", Content_Length="abc")

    def test_bad_bodies_are_refused(self):
        for body in ("", "{", "[]", '"fort"', "{}", '{"id":null}', '{"id":["fort"]}',
                     '{"id":"fort","extra":1}', b"\xff", "[" * 1000):
            with self.subTest(body):
                self.assert_refused(400, body)

    def test_unknown_designs_are_refused(self):
        for name in ("nope", "unlisted", "../fort", ""):
            with self.subTest(name):
                self.assert_refused(404, {"id": name})

    def test_designs_that_are_not_built_are_refused(self):
        self.assert_refused(409, {"id": "lab"})
        self.assert_refused(409, {"id": "no-file"})

    def test_half_written_lists_are_not_trusted(self):
        self.state()
        self.write("plots/plots.json", "[")
        self.assert_refused(503, {"id": "fort"})

    def test_failed_save_is_reported_and_keeps_the_old_choice(self):
        self.choose({"id": "fort"})
        with mock.patch("serve.os.replace", side_effect=OSError("disk full")):
            self.assert_refused(500, {"id": "hangar"})
        self.assertEqual(json.loads(self.choice.read_text())["id"], "fort")

    def test_symlinks_are_never_written_through(self):
        os.symlink(self.root / "secret.txt", self.choice)
        self.assertEqual(self.choose({"id": "fort"})[0], 200)
        self.assertEqual((self.root / "secret.txt").read_text(), "SECRET")
        self.assertFalse(self.choice.is_symlink())

    def test_symlinked_status_folder_is_refused(self):
        os.rename(self.root / "status", self.root / "elsewhere")
        os.symlink(self.root / "elsewhere", self.root / "status")
        self.assertGreaterEqual(self.choose({"id": "fort"})[0], 400)
        self.assertFalse((self.root / "elsewhere/plot_choice.json").exists())

    def test_nothing_else_is_writable(self):
        for method, path in (("POST", "/status/plot_choice.json"), ("POST", "/plots/plots.json"),
                             ("POST", "/api/state"), ("PUT", "/api/plot-choice"), ("DELETE", "/api/plot-choice"),
                             ("POST", "/api/plot-choice/../x")):
            with self.subTest(method + path):
                self.assert_refused(501, {"id": "fort"}, method=method, path=path)


class StartupTests(unittest.TestCase):
    def test_busy_port_fails_clearly(self):
        with socket.socket() as busy:
            busy.bind(("127.0.0.1", 0))
            busy.listen()
            port = busy.getsockname()[1]
            result = subprocess.run(
                [sys.executable, str(DASHBOARD / "serve.py"), "--port", str(port)],
                stdout=subprocess.PIPE, stderr=subprocess.PIPE, universal_newlines=True, timeout=10)
        self.assertEqual(result.returncode, 1)
        self.assertIn("Port %d is already in use" % port, result.stderr)
        self.assertNotIn("Traceback", result.stderr)


if __name__ == "__main__":
    unittest.main()
