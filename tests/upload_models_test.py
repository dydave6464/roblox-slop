"""tools/upload_models.py against a stand-in Studio: nothing is sent twice, and no file with
personal data is sent at all. Run by tools/test.sh."""
import io, json, os, subprocess, sys, tempfile, unittest, zlib, shutil, struct
from contextlib import redirect_stdout
from unittest import mock

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(ROOT, "tools"))
sys.dont_write_bytecode = True
import upload_models as up  # noqa: E402
import import_models  # noqa: E402

NAME = "alien_merchant"


def reply(value, error=False):
    text = value if isinstance(value, str) else json.dumps(value)
    return {"content": [{"type": "text", "text": text}], "isError": error}


CREATED = {"statusCode": 200, "body": json.dumps({"path": "operations/op-1"})}
DONE = {"path": "operations/op-1", "done": True,
        "response": {"assetId": "4242", "moderationResult": {"moderationState": "Approved"}}}


class FakeStudio:
    """Answers open_cloud_invoke from `posts` and `gets`; an exception stands for a lost reply."""

    def __init__(self, posts=(), gets=(), permissions=None):
        self.posts, self.gets, self.sent = list(posts), list(gets), 0
        self.permissions = permissions

    def __call__(self):
        return self

    def call(self, tool, args, timeout=300):
        if tool == "execute_luau":
            return reply("user:1234567")
        if tool == "get_permissions":
            return reply(self.permissions if self.permissions is not None else "unreadable")
        queue = self.posts if args["method"] == "POST" else self.gets
        if args["method"] == "POST":
            self.sent += 1
        answer = queue.pop(0)
        if isinstance(answer, BaseException):
            raise answer
        return answer if isinstance(answer, dict) and "content" in answer else reply(answer)

    def close(self):
        pass


class UploadTest(unittest.TestCase):
    def setUp(self):
        self.dir = tempfile.mkdtemp(prefix="upload-test.")
        self.addCleanup(shutil.rmtree, self.dir)
        os.makedirs(os.path.join(self.dir, NAME))
        self.write(b"a clean model")
        for target, value in (("MODELS", self.dir), ("UPLOADS", os.path.join(self.dir, "uploads.json")),
                              ("LOCK", os.path.join(self.dir, "lock"))):
            patch = mock.patch.object(up, target, value)
            patch.start()
            self.addCleanup(patch.stop)
        window = mock.patch.dict(os.environ, {"STUDIO_FILE": "test.rbxl", "STUDIO_MAIN": ""})
        window.start()
        self.addCleanup(window.stop)
        sleep = mock.patch.object(up.time, "sleep", lambda s: None)
        sleep.start()
        self.addCleanup(sleep.stop)

    def write(self, data):
        with open(os.path.join(self.dir, NAME, NAME + ".fbx"), "wb") as f:
            f.write(data)

    def run_with(self, studio, *flags):
        with mock.patch.object(up, "Studio", studio), redirect_stdout(io.StringIO()) as out:
            code = up.main([*flags, NAME])
        return code, out.getvalue()

    def entry(self):
        return up.load_uploads().get(NAME)

    def test_success_and_a_second_run_sends_nothing(self):
        studio = FakeStudio([CREATED], [{"done": False}, DONE])
        self.assertEqual(self.run_with(studio)[0], 0)
        self.assertEqual(self.entry()["assetId"], 4242)
        with open(up.UPLOADS) as f:
            self.assertNotIn("1234567", f.read())
        again = FakeStudio()
        self.assertIn("skipped", self.run_with(again)[1])
        self.assertEqual(again.sent, 0)

    def test_a_lost_reply_is_not_sent_again_without_the_flag(self):
        lost = FakeStudio([SystemExit("timeout waiting for tools/call")])
        with self.assertRaises(SystemExit):
            self.run_with(lost)
        self.assertTrue(self.entry()["started"])
        again = FakeStudio()
        with self.assertRaises(SystemExit) as stop:
            self.run_with(again)
        self.assertIn("Creator Dashboard", str(stop.exception))
        self.assertEqual(again.sent, 0)
        with self.assertRaises(SystemExit):
            self.run_with(again, "--dry-run")
        allowed = FakeStudio([CREATED], [DONE])
        self.assertEqual(self.run_with(allowed, "--retry-unknown")[0], 0)
        self.assertEqual(allowed.sent, 1)

    def test_an_unknown_success_shape_keeps_the_entry_and_shows_the_reply(self):
        odd = {"path": "operations/op-1", "done": True, "result": {"id": "surprise"}}
        with self.assertRaises(SystemExit) as stop:
            self.run_with(FakeStudio([CREATED], [odd]))
        self.assertIn("surprise", str(stop.exception))
        self.assertEqual(self.entry()["operation"], "op-1")
        later = FakeStudio(gets=[DONE])  # polled, not sent
        self.assertEqual(self.run_with(later)[0], 0)
        self.assertEqual(later.sent, 0)

    def test_a_reply_without_an_operation_keeps_the_marker(self):
        with self.assertRaises(SystemExit) as stop:
            self.run_with(FakeStudio([{"statusCode": 200, "body": "what"}]))
        self.assertIn("what", str(stop.exception))
        self.assertTrue(self.entry()["started"])

    def test_a_real_error_removes_the_entry(self):
        failed = {"path": "operations/op-1", "done": True, "error": {"code": 3, "message": "bad mesh"}}
        with self.assertRaises(SystemExit) as stop:
            self.run_with(FakeStudio([CREATED], [failed]))
        self.assertIn("bad mesh", str(stop.exception))
        self.assertIsNone(self.entry())

    def test_a_rebuild_after_an_upload_sends_nothing_without_replace(self):
        self.assertEqual(self.run_with(FakeStudio([CREATED], [DONE]))[0], 0)
        old = self.entry()
        self.write(b"the same model, exported again")
        for flags in ((), ("--retry-unknown",), ("--dry-run",)):
            again = FakeStudio()
            with self.assertRaises(SystemExit) as stop:
                self.run_with(again, *flags)
            self.assertIn("--replace", str(stop.exception))
            self.assertEqual(again.sent, 0)
        self.assertEqual(self.entry(), old)

    def test_replace_sends_once_and_keeps_the_old_id(self):
        self.run_with(FakeStudio([CREATED], [DONE]))
        first = self.entry()
        self.write(b"the same model, exported again")
        newer = dict(DONE, response={"assetId": "5555"})
        studio = FakeStudio([CREATED], [newer])
        self.assertEqual(self.run_with(studio, "--replace")[0], 0)
        self.assertEqual(studio.sent, 1)
        self.assertEqual(self.entry()["assetId"], 5555)
        self.assertEqual([(p["assetId"], p["sha256"]) for p in self.entry()["previous"]],
                         [(4242, first["sha256"])])
        again = FakeStudio()
        self.run_with(again, "--replace")
        self.assertEqual(again.sent, 0)

    def test_a_replacement_that_fails_leaves_the_old_asset(self):
        self.run_with(FakeStudio([CREATED], [DONE]))
        first = self.entry()
        self.write(b"the same model, exported again")
        failed = {"path": "operations/op-1", "done": True, "error": {"message": "bad mesh"}}
        with self.assertRaises(SystemExit):
            self.run_with(FakeStudio([CREATED], [failed]), "--replace")
        self.assertEqual(self.entry(), first)
        with self.assertRaises(SystemExit):
            self.run_with(FakeStudio([SystemExit("lost")]), "--replace")
        self.assertEqual(self.entry()["previous"][0]["assetId"], 4242)

    def test_a_repeated_name_sends_once(self):
        studio = FakeStudio([CREATED], [DONE])
        with mock.patch.object(up, "Studio", studio), redirect_stdout(io.StringIO()):
            self.assertEqual(up.main([NAME, NAME]), 0)
        self.assertEqual(studio.sent, 1)

    def test_studios_own_refusal_leaves_no_marker_and_the_next_run_sends_once(self):
        for text in ("Scope 'asset:write' has not been granted",
                     "File is not in an approved upload directory: model.fbx"):
            with self.assertRaises(SystemExit) as stop:
                self.run_with(FakeStudio([reply(text, error=True)]))
            self.assertIn("MCP Permissions", str(stop.exception))
            self.assertIsNone(self.entry())
        studio = FakeStudio([CREATED], [DONE])
        self.assertEqual(self.run_with(studio)[0], 0)
        self.assertEqual(studio.sent, 1)

    def test_any_other_refusal_keeps_the_marker(self):
        for answer in (reply("Status: 403 Scope 'asset:write' has not been granted", error=True),
                       reply("Status: 500 oops", error=True),
                       reply("something went wrong", error=True)):
            with self.assertRaises(SystemExit):
                self.run_with(FakeStudio([answer]), "--retry-unknown")
            self.assertTrue(self.entry()["started"])

    def test_a_missing_scope_stops_before_any_marker(self):
        ours = [self.dir]
        denied = {"upload_directories": [], "permissions": [{"scope": "asset:write", "allowed": False}]}
        studio = FakeStudio(permissions=denied)
        with self.assertRaises(SystemExit) as stop:
            self.run_with(studio)
        self.assertIn("asset:write", str(stop.exception))
        self.assertEqual(studio.sent, 0)
        self.assertIsNone(self.entry())
        granted = {"upload_directories": ours, "permissions": [
            {"scope": "asset:read", "allowed": True}, {"scope": "asset:write", "allowed": True}]}
        studio = FakeStudio([CREATED], [DONE], permissions=granted)
        self.assertEqual(self.run_with(studio)[0], 0)
        self.assertEqual(studio.sent, 1)

    def test_a_folder_studio_does_not_list_is_only_pointed_out(self):
        stale = {"upload_directories": [self.dir + " other"], "permissions": []}
        studio = FakeStudio([CREATED], [DONE], permissions=stale)
        code, out = self.run_with(studio)
        self.assertEqual((code, studio.sent), (0, 1))
        self.assertEqual(out.count("does not list"), 1)

    def test_one_run_at_a_time_and_a_killed_run_leaves_no_lock(self):
        holder = subprocess.Popen(
            [sys.executable, "-I", "-c", "import fcntl, sys, time\n"
             "f = open(sys.argv[1], 'a'); fcntl.flock(f, fcntl.LOCK_EX); print(flush=True); time.sleep(60)",
             up.LOCK], stdout=subprocess.PIPE)
        self.addCleanup(holder.stdout.close)
        self.addCleanup(holder.kill)
        holder.stdout.readline()
        studio = FakeStudio()
        with self.assertRaises(SystemExit) as stop:
            self.run_with(studio)
        self.assertIn("Another upload run", str(stop.exception))
        self.assertIsNone(self.entry())
        holder.kill()
        holder.wait()
        self.assertEqual(self.run_with(FakeStudio([CREATED], [DONE]))[0], 0)

    def test_a_refused_retry_keeps_the_earlier_entry(self):
        with self.assertRaises(SystemExit):
            self.run_with(FakeStudio([SystemExit("lost")]))
        marker = self.entry()
        refusal = reply("Scope 'asset:write' has not been granted", error=True)
        with self.assertRaises(SystemExit):
            self.run_with(FakeStudio([refusal]), "--retry-unknown")
        self.assertEqual(self.entry(), marker)

    def test_an_id_typed_as_text_is_read_as_a_number(self):
        digest = up.file_hash(up.fbx_path(NAME))
        up.save_uploads({NAME: {"sha256": digest, "assetId": "777"}})
        self.assertIn("already uploaded as 777", self.run_with(FakeStudio())[1])
        up.save_uploads({NAME: {"sha256": digest, "assetId": "seven"}})
        with self.assertRaises(SystemExit) as stop:
            self.run_with(FakeStudio())
        self.assertIn("not a number", str(stop.exception))

    def test_a_pending_asset_is_waited_for_and_never_sent_again(self):
        def state(value):
            return {"assetId": "4242", "moderationResult": {"moderationState": value}}

        pending = dict(DONE, response=state("Reviewing"))
        studio = FakeStudio([CREATED], [pending] + [state("Reviewing")] * 12)
        code, out = self.run_with(studio)
        self.assertEqual(code, 1)
        self.assertIn("still waiting", out)
        self.assertEqual(self.entry()["moderation"], "Reviewing")
        later = FakeStudio(gets=[state("Reviewing"), state("Approved")])
        self.assertEqual(self.run_with(later)[0], 0)
        self.assertEqual(later.sent, 0)
        self.assertEqual(self.entry()["moderation"], "Approved")

    def test_a_rejected_asset_stops_and_keeps_its_entry(self):
        rejected = dict(DONE, response={"assetId": "4242", "moderationResult": {"moderationState": "Rejected"}})
        with self.assertRaises(SystemExit) as stop:
            self.run_with(FakeStudio([CREATED], [rejected]))
        self.assertIn("rejected", str(stop.exception))
        self.assertEqual(self.entry()["assetId"], 4242)
        again = FakeStudio()
        with self.assertRaises(SystemExit):
            self.run_with(again, "--retry-unknown", "--replace")
        self.assertEqual(again.sent, 0)

    def test_a_file_with_personal_data_is_refused(self):
        home = os.path.expanduser("~")
        packed = zlib.compress(("made in " + home).encode())
        body = b"Comment\0\0" + packed
        png = b"\x89PNG\r\n\x1a\n" + struct.pack(">I4s", len(body), b"zTXt") + body + b"\0\0\0\0"
        for data in (
            b"xx /Users/someone/model.blend",
            b"xx /home/someone/model.blend",
            os.path.basename(home).upper().encode(),
            up.socket.gethostname().encode("utf-16-le"),
            b"FBX " + png,
        ):
            self.write(b"model " + data)
            for flags in (("--dry-run",), ()):
                studio = FakeStudio()
                with self.assertRaises(SystemExit) as stop:
                    self.run_with(studio, *flags)
                self.assertIn("refused", str(stop.exception))
                self.assertEqual(studio.sent, 0)
        self.assertIsNone(self.entry())


class ImportGateTest(unittest.TestCase):
    def test_only_models_that_passed_moderation_are_imported(self):
        uploads = {"crystal_golem": {"assetId": 1, "moderation": "Approved"},
                   "lava_titan": {"assetId": 2, "moderation": "Reviewing"},
                   "alien_merchant": {"assetId": 3, "moderation": "Rejected"}}
        with redirect_stdout(io.StringIO()):
            self.assertEqual(import_models.ready(uploads, []), ["crystal_golem"])
            with self.assertRaises(SystemExit):
                import_models.ready(uploads, ["lava_titan"])
            self.assertEqual(import_models.ready(uploads, ["crystal_golem"]), ["crystal_golem"])

    def test_guns_and_wings_are_not_rigged_as_guardians(self):
        uploads = {n: {"assetId": 1, "moderation": "Approved"} for n in up.NAMES}
        self.assertEqual(import_models.ready(uploads, []), [n for n in up.NAMES if not n.startswith(("gun_", "wing_"))])

    def test_only_the_star_heart_may_lack_arms_and_eyes(self):
        for name in import_models.GLOW:
            lacks = {"LeftArm", "RightArm", "Eyes", "Torso"} - set(import_models.spec(name, 1)["parts"])
            self.assertEqual(len(lacks), 4 if name == "star_heart" else 0, name)

    def test_only_the_rift_of_the_leviathan_is_seen_through(self):
        for name in import_models.GLOW:
            clear = {part: made["clear"] for part, made in import_models.spec(name, 1)["parts"].items() if made["clear"]}
            self.assertEqual(clear, {"Rift": 0.45} if name == "rift_leviathan" else {}, name)

    def test_every_glowing_part_of_a_model_has_a_colour(self):
        for name in import_models.ready({n: {"assetId": 1, "moderation": "Approved"} for n in up.NAMES}, []):
            made = import_models.spec(name, 1)
            for part, joint in import_models.joints_of(name)["joints"].items():
                if joint.get("glow"):
                    self.assertTrue(made["parts"][part]["glow"], name + " " + part)
            self.assertLessEqual({light[0] for light in made["lights"]} | set(import_models.GLOW[name]), set(made["parts"]), name)


class RequestTest(unittest.TestCase):
    def test_each_kind_of_model_is_described_as_what_it_is(self):
        def sent(name):
            return json.loads(up.request_args(name, {"userId": "1"})["body"])["request"]

        self.assertEqual(sent("wing_phoenix")["displayName"], "Phoenix Wings")
        self.assertEqual(sent("wing_mechanical")["displayName"], "Mechanical Wings")
        self.assertEqual(sent("wing_phoenix")["description"], up.WING_DESCRIPTION)
        self.assertEqual(sent("gun_rifle")["description"], up.GUN_DESCRIPTION)
        self.assertEqual(sent("lava_titan")["description"], up.DESCRIPTION)


class CommittedModelsTest(unittest.TestCase):
    def test_a_model_that_waits_for_the_owner_is_never_sent(self):
        self.assertFalse(set(up.WAITING) & set(up.NAMES))
        with mock.patch.dict(up.WAITING, {"wing_later": "Later Wings"}):
            with self.assertRaises(SystemExit) as stop:
                up.run(["--dry-run", "wing_later"])
        self.assertIn("not approved", str(stop.exception))

    def test_every_uploaded_file_is_the_one_in_the_folder(self):
        uploads = up.load_uploads()
        self.assertEqual(set(uploads), set(up.NAMES))
        self.assertEqual(len({entry["assetId"] for entry in uploads.values()}), len(uploads))
        for name, entry in uploads.items():
            self.assertEqual(up.verdict(entry["moderation"]), "approved", name)
            self.assertEqual(up.file_hash(up.fbx_path(name)), entry["sha256"], name)

    def test_nothing_personal_is_in_the_model_files(self):
        checked = 0
        for folder, _, files in os.walk(os.path.join(ROOT, "assets", "models")):
            for name in files:
                path = os.path.join(folder, name)
                with open(path, "rb") as f:
                    data = f.read()
                if data[:4] == b"\x28\xb5\x2f\xfd":  # a .blend is zstd inside
                    if not shutil.which("zstd"):
                        continue
                    data = subprocess.run(["zstd", "-dc", path], capture_output=True, check=True).stdout
                self.assertFalse(up.holds_personal_data(data), path)
                checked += 1
        self.assertGreaterEqual(checked, 12)


if __name__ == "__main__":
    unittest.main()
