"""Which Studio window the tools write to: never the owner's place unless it is asked for. Studio itself
is never started here, a list of windows stands in for it. Run by tools/test.sh."""
import io, json, os, sys, tempfile, unittest
from contextlib import redirect_stderr, redirect_stdout
from unittest import mock

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(ROOT, "tools"))
sys.dont_write_bytecode = True
import import_assets, import_models, studio, sync, upload_models  # noqa: E402

PLACE = 4242  # made up, as the one of the owner's place
WINDOWS = {"studios": [
    {"id": "copy-of-ours", "file": "Wings.rbxl", "placeId": PLACE + 1},
    {"id": "owner", "file": "Wings.rbxl", "placeId": PLACE},
    {"id": "test", "file": "test.rbxl", "placeId": 0},
]}
MAIN = {"STUDIO_MAIN": "1"}
FILE = {"STUDIO_FILE": "test.rbxl"}
WRITERS = {
    "sync": lambda: sync.main(),
    "import_assets": lambda: import_assets.main(),
    "import_models": lambda: import_models.main(["crystal_golem"]),
    "upload_models": lambda: upload_models.main([]),
    "place_settings": lambda: studio_main("lua", os.path.join(ROOT, "tools", "place_settings.luau")),
}


def studio_main(*argv):
    with mock.patch.object(sys, "argv", ["studio.py", *argv]):
        return studio.main()


class WindowTest(unittest.TestCase):
    def setUp(self):
        self.sent = []  # (tool, studio_id) of every call but the list of windows
        self.windows = WINDOWS

        def req(_studio, method, params=None, timeout=300):
            if method == "tools/list":
                return {"tools": [{"name": "execute_luau"}]}
            if method != "tools/call":
                return {}
            if params["name"] == "list_roblox_studios":
                return {"content": [{"type": "text", "text": json.dumps(self.windows)}]}
            self.sent.append((params["name"], params["arguments"].get("studio_id")))
            return {"content": [{"type": "text", "text": "OK"}]}

        self.start = mock.MagicMock()
        for patch in (mock.patch.object(studio.subprocess, "Popen", self.start), mock.patch.object(studio.Studio, "req", req),
                      mock.patch.object(studio.time, "sleep", lambda s: None),
                      mock.patch.dict(os.environ, {"STUDIO_PLACE": str(PLACE)})):
            patch.start()
            self.addCleanup(patch.stop)

    def run_with(self, env, act):
        out, err = io.StringIO(), io.StringIO()
        with mock.patch.dict(os.environ, {"STUDIO_FILE": "", "STUDIO_MAIN": "", **env}), redirect_stdout(out), redirect_stderr(err):
            act()
        return out.getvalue(), err.getvalue()

    def stops(self, env, act):
        with self.assertRaises(SystemExit) as stop:
            self.run_with(env, act)
        self.assertEqual(self.sent, [])
        return str(stop.exception)

    def test_without_a_choice_nothing_even_starts(self):
        writers = dict(WRITERS, call=lambda: studio_main("call", "execute_luau", "{}"),
                       module=lambda: studio.Studio())
        for name, act in writers.items():
            for env, word in (({}, "Which Studio window"), (dict(MAIN, **FILE), "both set"), ({"STUDIO_MAIN": "yes"}, "only STUDIO_MAIN=1")):
                with self.subTest(name, env=env):
                    self.assertIn(word, self.stops(env, act))
        self.start.assert_not_called()
        self.assertIn("STUDIO_FILE=<name>.rbxl", self.stops({}, studio.Studio))
        self.assertIn("STUDIO_MAIN=1", self.stops({}, studio.Studio))

    def test_the_choice_leads_to_that_window_and_no_other(self):
        for env, wanted in ((FILE, "test"), (MAIN, "owner")):
            for name in ("sync", "import_assets", "place_settings"):
                with self.subTest(name, env=env):
                    self.sent.clear()
                    self.run_with(env, WRITERS[name])
                    self.assertEqual(self.sent, [("execute_luau", wanted)])

    def test_the_first_line_names_the_window(self):
        for env, word in ((FILE, "test.rbxl"), (MAIN, "OWNER'S PLACE")):
            for name in ("sync", "import_assets"):
                self.assertIn(word, self.run_with(env, WRITERS[name])[0].splitlines()[0])
            # studio.py says it beside the answer, which other programs read
            out, err = self.run_with(env, WRITERS["place_settings"])
            self.assertIn(word, err.splitlines()[0])
            self.assertEqual(out, "OK\n")
        for tool in (import_models, upload_models):  # before anything else, so also before they stop
            out = io.StringIO()
            missing = mock.patch.object(tool, "load_uploads", side_effect=SystemExit("stop here"))
            with mock.patch.dict(os.environ, dict(MAIN, STUDIO_FILE="")), redirect_stdout(out), missing, self.assertRaises(SystemExit):
                tool.main([])
            self.assertIn("OWNER'S PLACE", out.getvalue().splitlines()[0])

    def test_a_window_that_is_not_open_is_not_replaced_by_another(self):
        self.assertIn("other.rbxl", self.stops({"STUDIO_FILE": "other.rbxl"}, sync.main))
        self.assertIn("Wings.rbxl", self.stops({"STUDIO_FILE": "Wings.rbxl"}, sync.main))  # a published place is no local file
        self.windows = {"studios": [WINDOWS["studios"][0], WINDOWS["studios"][2]]}
        self.assertIn(str(PLACE), self.stops(MAIN, sync.main))

    def test_the_id_of_the_owners_place_is_said_or_nothing_starts(self):
        with tempfile.TemporaryDirectory() as folder, mock.patch.object(studio, "PLACE_FILE", os.path.join(folder, "id")):
            unknown = {"STUDIO_PLACE": ""}
            for name, act in WRITERS.items():
                with self.subTest(name):
                    self.assertIn("STUDIO_PLACE=<id>", self.stops(dict(MAIN, **unknown), act))
            for text in ("0", "-1", "", "4242x", "4242 4243"):
                with open(studio.PLACE_FILE, "w") as f:
                    f.write(text)
                with self.subTest(text):
                    self.assertIn("no id of a published place", self.stops(dict(MAIN, **unknown), sync.main))
                    if text:
                        self.assertIn("STUDIO_PLACE is", self.stops(dict(MAIN, STUDIO_PLACE=text), sync.main))
            self.start.assert_not_called()
            self.run_with(dict(FILE, **unknown), sync.main)  # a local file needs no id
            self.assertEqual(self.sent.pop(), ("execute_luau", "test"))
            with open(studio.PLACE_FILE, "w") as f:
                f.write("%d\n" % PLACE)
            self.run_with(dict(MAIN, **unknown), sync.main)
            self.assertEqual(self.sent.pop(), ("execute_luau", "owner"))
            self.run_with(dict(MAIN, STUDIO_PLACE=str(PLACE + 1)), sync.main)  # the environment goes first
            self.assertEqual(self.sent.pop(), ("execute_luau", "copy-of-ours"))

    def test_an_id_by_hand_does_not_get_around_the_choice(self):
        def call(window):
            return lambda: studio_main("call", "execute_luau", json.dumps({"studio_id": window}))
        self.assertIn("owner", self.stops(FILE, call("owner")))
        self.run_with(FILE, call("test"))
        self.assertEqual(self.sent, [("execute_luau", "test")])

    def test_the_lists_need_no_window(self):
        self.assertIn("execute_luau", self.run_with({}, lambda: studio_main("tools"))[0])
        self.assertIn("test.rbxl", self.run_with({}, lambda: studio_main("call", "list_roblox_studios"))[0])


if __name__ == "__main__":
    unittest.main()
