#!/usr/bin/env python3
"""Upload our own models (assets/models/<name>/<name>.fbx) to Roblox.

Goes through the Studio MCP tool open_cloud_invoke, so no API key is involved: Studio signs the
request with the permissions it has been given. It needs, in Assistant Settings -> MCP Permissions,
the scopes asset:read and asset:write and the folder assets/models shared under Local file access.
(get_permissions can lag behind a new folder grant, so a folder it does not list is only pointed
out; Studio itself decides.) One run at a time: a lock file in the project's folder sees to it.

The asset ids go to assets/models/uploads.json. A file whose hash is already there is skipped.
Uploads are permanent, so each is written down there as started before it is sent: an operation
that is known is polled again, and one whose reply was lost is never sent again unless you have
looked in the Creator Dashboard and pass --retry-unknown. Only a refusal by Studio itself, which
sends nothing, clears that note. A model that was uploaded and then rebuilt is a new file (every
export differs), so it is sent only with --replace; the old id stays listed under "previous".

Moderation: an asset still under review is waited for and, failing that, looked at again on the
next run, never sent again. A rejected one stops the run and keeps its entry.

A file that holds a home directory path, the user's folder name or the computer's name is refused.

Usage: STUDIO_FILE=<name>.rbxl python3 -I tools/upload_models.py [--dry-run] [--retry-unknown] [--replace] [name ...]
       (no name: all)
The window that sends them is said by STUDIO_FILE, or STUDIO_MAIN=1 for the owner's place (tools/studio.py); without
either nothing happens. The first line of the output names it. --dry-run needs no window.
"""
import fcntl, hashlib, json, os, platform, re, socket, struct, sys, time, zlib

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from studio import Studio, say_window  # noqa: E402

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
MODELS = os.path.join(ROOT, "assets", "models")
UPLOADS = os.path.join(MODELS, "uploads.json")
LOCK = os.path.join(ROOT, ".upload_models.lock")
NAMES = {"crystal_golem": "Crystal Golem", "lava_titan": "Lava Titan", "alien_merchant": "Alien Merchant",
         "frost_guardian": "Frost Guardian", "blight_hydra": "Blight Hydra", "star_warden": "Star Warden",
         "rift_leviathan": "Rift Leviathan", "star_heart": "Star Heart"}
GUNS = {"gun_rifle": "Blade Rifle", "gun_gatling": "Plate Gatling", "gun_scatter": "Flame Scatter",
        "gun_lance": "Crystal Lance", "gun_launcher": "Void Launcher", "gun_carbine": "Star Carbine"}
WINGS = {"wing_phoenix": "Phoenix Wings", "wing_mechanical": "Mechanical Wings", "wing_starter": "Starter Wings",
         "wing_advanced_mechanical": "Advanced Mechanical Wings", "wing_fire": "Fire Wings", "wing_solar": "Solar Wings",
         "wing_shard": "Shard Wings", "wing_crystal_wings": "Crystal Wings", "wing_prismatic": "Prismatic Wings",
         "wing_geode": "Geode Wings", "wing_diamond": "Diamond Wings", "wing_ancient_shard": "Ancient Shard Wings",
         "wing_ember": "Ember Wings", "wing_inferno": "Inferno Wings", "wing_hellfire": "Hellfire Wings",
         "wing_magma": "Magma Wings", "wing_ancient_magma": "Ancient Magma Wings", "wing_void": "Void Wings",
         "wing_galaxy": "Galaxy Wings", "wing_pathfinder": "Pathfinder Wings", "wing_nebula": "Nebula Wings",
         "wing_frost": "Frost Wings", "wing_frozen": "Frozen Wings", "wing_glacier": "Glacier Wings",
         "wing_aurora": "Aurora Wings", "wing_ancient_frost": "Ancient Frost Wings",
         "wing_absolute_zero": "Absolute Zero Wings", "wing_spore": "Spore Wings", "wing_venom": "Venom Wings",
         "wing_blight": "Blight Wings", "wing_hydra": "Hydra Wings", "wing_ancient_toxic": "Ancient Toxic Wings",
         "wing_pandemic": "Pandemic Wings", "wing_comet": "Comet Wings", "wing_starlight": "Starlight Wings",
         "wing_supernova": "Supernova Wings", "wing_eclipse": "Eclipse Wings",
         "wing_ancient_star": "Ancient Star Wings", "wing_seraph": "Seraph Wings", "wing_fortune": "Fortune Wings"}
# Prepared models that are not to be uploaded yet: name -> title. For the upload the row moves up.
WAITING = {}
NAMES.update(GUNS)
NAMES.update(WINGS)
DESCRIPTION = "Original low-poly model with its texture."
GUN_DESCRIPTION = "Original low-poly model in separate pieces, without colours."
WING_DESCRIPTION = "Original low-poly pair of wings on a skeleton, shaded, without colours."
SCOPES = ["asset:read", "asset:write"]
MAX_BYTES = 20 * 1024 * 1024


def fbx_path(name):
    return os.path.join(MODELS, name, name + ".fbx")


def file_hash(path):
    with open(path, "rb") as f:
        return hashlib.sha256(f.read()).hexdigest()


def personal_marks():
    """What must not be inside an uploaded file, worked out from this machine."""
    marks = {"/users/", "/home/", os.path.basename(os.path.expanduser("~"))}
    for host in (socket.gethostname(), platform.node()):
        marks |= {host, host.split(".")[0]}
    return sorted(m.lower() for m in marks if len(m) >= 3)


def png_texts(data):
    """The compressed chunks of every PNG in data (on its own or embedded), decompressed."""
    start = data.find(b"\x89PNG\r\n\x1a\n")
    while start >= 0:
        at = start + 8
        while at + 8 <= len(data):
            length, kind = struct.unpack(">I4s", data[at:at + 8])
            body = data[at + 8:at + 8 + length]
            if kind in (b"zTXt", b"iCCP", b"iTXt"):
                key_end = body.find(b"\0")
                rest = body[key_end + 2:]
                if kind == b"iTXt":  # flag, method, language, translated keyword, text
                    rest = body[key_end + 3:].split(b"\0", 2)[-1]
                try:
                    yield zlib.decompress(rest)
                except zlib.error:
                    pass
            if kind == b"IEND":
                break
            at += 12 + length
        start = data.find(b"\x89PNG\r\n\x1a\n", start + 8)


def holds_personal_data(data):
    blobs = [data.lower()] + [t.lower() for t in png_texts(data)]
    for mark in personal_marks():
        for encoding in ("utf-8", "utf-16-le", "utf-16-be"):
            needle = mark.encode(encoding)
            if any(needle in blob for blob in blobs):
                return True
    return False


def load_uploads():
    if not os.path.exists(UPLOADS):
        return {}
    with open(UPLOADS, encoding="utf-8") as f:
        uploads = json.load(f)
    for name, entry in uploads.items():
        for record in [entry] + entry.get("previous", []):
            if "assetId" in record:
                record["assetId"] = asset_id(name, record["assetId"])
    return uploads


def save_uploads(uploads):
    with open(UPLOADS + ".tmp", "w", encoding="utf-8") as f:
        json.dump(uploads, f, indent=1, sort_keys=True)
        f.write("\n")
    os.replace(UPLOADS + ".tmp", UPLOADS)


def asset_id(name, value):
    """An id as an int, also when it was typed into the file as text."""
    text = str(value).strip()
    if isinstance(value, bool) or not re.fullmatch(r"[1-9]\d*", text):
        raise SystemExit("%s: \"assetId\" in %s is %r, not a number. Put in the digits of the asset id."
                         % (name, UPLOADS, value))
    return int(text)


def verdict(state):
    """"approved", "rejected", "pending", or None when no moderation state is on record."""
    if not state:
        return None
    low = str(state).lower()
    return "approved" if "approved" in low else "rejected" if "rejected" in low else "pending"


def rejected(name, entry):
    return ("%s: Roblox moderation rejected asset %d, so there is nothing to import. Its entry is kept and "
            "this file is not sent again." % (name, entry["assetId"]))


def take_lock():
    """Held until the file is closed, which the system also does for a killed run."""
    lock = open(LOCK, "a")
    try:
        fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
    except BlockingIOError:
        lock.close()
        raise SystemExit("Another upload run is going on (it holds %s). Wait for it to end." % LOCK)
    return lock


def description_of(name):
    return GUN_DESCRIPTION if name in GUNS else WING_DESCRIPTION if name in WINGS else DESCRIPTION


def request_args(name, creator):
    """The open_cloud_invoke arguments that create one model. creator: {"userId"|"groupId": id}."""
    request = {
        "assetType": "Model",
        "displayName": NAMES[name],
        "description": description_of(name),
        "creationContext": {"creator": creator},
    }
    return {
        "method": "POST",
        "endpoint": "/assets/v1/assets",
        "body": json.dumps({"request": request}),
        "files": [{"name": "fileContent", "path": fbx_path(name), "contentType": "model/fbx"}],
        "scopes": SCOPES,
    }


def text_of(result):
    return "\n".join(c.get("text", "") for c in result.get("content", []) if c.get("type") == "text")


def objects(value):
    """Every JSON object in a tool reply, however it is wrapped (text, or a body inside a string)."""
    if isinstance(value, dict):
        yield value
        for v in value.values():
            yield from objects(v)
    elif isinstance(value, list):
        for v in value:
            yield from objects(v)
    elif isinstance(value, str):
        decoder, at = json.JSONDecoder(), 0
        while True:
            at = value.find("{", at)
            if at < 0:
                return
            try:
                found, end = decoder.raw_decode(value, at)
            except ValueError:
                at += 1
                continue
            yield from objects(found)
            at = end


def operation_of(text):
    for o in objects(text):
        path = o.get("path")
        if isinstance(path, str) and path.startswith("operations/"):
            return path.split("/", 1)[1]
        if isinstance(o.get("operationId"), str):
            return o["operationId"]
    return None


def finished(text):
    """(done, asset id or None, moderation state or None) of an operation reply."""
    done, asset, state = False, None, None
    for o in objects(text):
        done = done or o.get("done") is True
        if o.get("assetId"):
            asset = int(o["assetId"])
        if o.get("moderationState"):
            state = o["moderationState"]
    return done, asset, state


def explain(text, secrets):
    """A clear reason for a refused request, with the account's ids taken out."""
    for secret in secrets:
        text = text.replace(secret, "<id>")
    low = text.lower()
    if re.search(r"not (been )?shared|local file access|upload (folder|director)|approved .*(folder|director)", low):
        why = ("The file is not shared with Studio. In Studio: Assistant Settings -> MCP Permissions -> "
               "Local file access, add the folder " + MODELS + " and run this again.")
    elif re.search(r"scope|not been granted|permission|\b40[13]\b|forbidden", low):
        why = ("A permission is missing. In Studio: Assistant Settings -> MCP Permissions, enable "
               + " and ".join(SCOPES) + " (Publish & manage assets) and run this again.")
    else:
        why = "Roblox refused the request."
    return why + "\nReply: " + text[:600]


class Refused(SystemExit):
    """A refused request. nothing_sent: Studio turned it down itself, before anything left."""

    def __init__(self, message, nothing_sent=False):
        super().__init__(message)
        self.nothing_sent = nothing_sent


# Studio's own wording for what it checks before sending anything.
LOCAL_REFUSALS = (
    r"scope '[^']+' has not been granted",
    r"not in an approved upload (directory|folder)",
    r"(not|n't) (been )?shared with the assistant",
)


def call(studio, args, secrets):
    result = studio.call("open_cloud_invoke", args, timeout=600)
    text = text_of(result)
    status = re.search(r'(?i)status(?:\s*code)?["\']?\s*[:=]\s*(\d{3})', text)
    if result.get("isError") or (status and int(status.group(1)) >= 400):
        # a reply with an HTTP status came from Roblox: the request had left
        local = not status and any(re.search(p, text, re.I) for p in LOCAL_REFUSALS)
        raise Refused(explain(text, secrets), local)
    return text


def preflight(studio, paths):
    """Stops before anything is noted or sent when a scope is switched off. A folder missing from
    the list, or a reply that cannot be read, is not a reason to stop."""
    result = studio.call("get_permissions", {})
    if result.get("isError"):
        return
    folders, denied = None, set()
    for o in objects(text_of(result)):
        if isinstance(o.get("upload_directories"), list):
            folders = [os.path.realpath(f) for f in o["upload_directories"] if isinstance(f, str)]
        if o.get("scope") in SCOPES and o.get("allowed") is False:
            denied.add(o["scope"])
    if denied:
        raise SystemExit("Nothing was sent. In Studio: Assistant Settings -> MCP Permissions, enable "
                         + " and ".join(sorted(denied)) + " (Publish & manage assets), then run this again.")
    if folders is not None:
        def shared(path):
            path = os.path.realpath(path)
            return any(os.path.commonpath([path, f]) == f for f in folders)

        if not all(shared(p) for p in paths):
            print("note: Studio does not list %s among its shared folders (the list can lag behind); "
                  "sending, and Studio decides." % MODELS)


def creator_of(studio):
    """{"userId": id} of the signed-in owner, or {"groupId": id} for a group's place."""
    code = ('local s = game:GetService("StudioService")\n'
            'if game.CreatorType == Enum.CreatorType.Group then return "group:" .. game.CreatorId end\n'
            'return "user:" .. s:GetUserId()')
    text = text_of(studio.call("execute_luau", {"code": code, "datamodel_type": "Edit"}))
    found = re.search(r"(group|user):([1-9]\d*)", text)
    if not found:
        raise SystemExit("Studio gave no signed-in user id. Sign in to Studio and run this again.")
    return {found.group(1) + "Id": found.group(2)}


def operation_error(text):
    """The `error` of the operation in a reply, if it failed."""
    for o in objects(text):
        path = o.get("path")
        if o.get("error") and (o.get("done") is True or (isinstance(path, str) and path.startswith("operations/"))):
            return o["error"]
    return None


def redact(text, secrets):
    for secret in secrets:
        text = text.replace(secret, "<id>")
    return text[:2000]


def poll(studio, name, operation, secrets):
    """("ok", asset id, moderation) or ("error", reply, None). Anything else stops the run and
    leaves the entry as it is."""
    text = ""
    for _ in range(60):
        text = call(studio, {"method": "GET", "endpoint": "/assets/v1/operations/" + operation,
                             "scopes": SCOPES[:1]}, secrets)
        if operation_error(text):
            return "error", redact(text, secrets), None
        done, asset, state = finished(text)
        if done and asset:
            return "ok", asset, state
        if done:
            raise SystemExit("%s: the operation is finished, but the reply names no asset. Its entry in "
                             "uploads.json is kept; check the Creator Dashboard.\nReply: %s"
                             % (name, redact(text, secrets)))
        time.sleep(3)
    raise SystemExit("%s: still being processed. Run this again to poll it (nothing is sent twice)."
                     "\nLast reply: %s" % (name, redact(text, secrets)))


def await_moderation(studio, asset, secrets):
    """The moderation state of an asset under review, looked at for a few minutes."""
    state = None
    for _ in range(12):
        text = call(studio, {"method": "GET", "endpoint": "/assets/v1/assets/%d" % asset,
                             "scopes": SCOPES[:1]}, secrets)
        state = finished(text)[2] or state
        if verdict(state) in ("approved", "rejected"):
            break
        time.sleep(15)
    return state


def unknown_upload(name):
    return ("%s: an upload was started and its reply never arrived, so the asset may already exist. "
            "Look in the Creator Dashboard (Creations -> Development Items -> Models) for \"%s\". "
            "If it is there, put its id into assets/models/uploads.json as \"assetId\" (and drop "
            "\"started\"); only if it is not, run this again with --retry-unknown." % (name, NAMES[name]))


def next_step(name, entry, digest, retry, replace):
    """What to do about a file, given its entry: "skip", "poll" or "post". Stops when unsure."""
    if entry.get("assetId"):
        if entry.get("sha256") == digest:
            return "skip"
        if not replace:
            raise SystemExit("%s: already uploaded as %d, and the file has changed since (a rebuild changes "
                             "it). Nothing was sent. To upload it as another permanent asset, run this "
                             "with --replace." % (name, entry["assetId"]))
        return "post"
    if entry.get("operation"):
        if entry.get("sha256") == digest:
            return "poll"
        if not retry:
            raise SystemExit("%s: the file changed while an earlier upload of it is unfinished. Check the "
                             "Creator Dashboard, then run with --retry-unknown to send the new file." % name)
    elif entry.get("started") and not retry:
        raise SystemExit(unknown_upload(name))
    return "post"


def earlier(entry):
    """The assets this model already has, oldest first: an entry never drops one."""
    listed = list(entry.get("previous", []))
    if entry.get("assetId"):
        listed.append({k: entry[k] for k in ("assetId", "sha256", "moderation") if k in entry})
    return listed


def entry_with(fields, previous):
    return dict(fields, previous=previous) if previous else fields


def forget(uploads, name):
    """Drops an upload that made nothing: back to the last asset the model has, if any."""
    previous = uploads[name].get("previous", [])
    if previous:
        uploads[name] = entry_with(previous[-1], previous[:-1])
    else:
        del uploads[name]
    save_uploads(uploads)


def main(argv):
    if "--dry-run" not in argv:
        say_window()
    lock = take_lock()
    try:
        return run(argv)
    finally:
        lock.close()


def run(argv):
    flags = {"--dry-run", "--retry-unknown", "--replace"}
    dry, retry, replace = "--dry-run" in argv, "--retry-unknown" in argv, "--replace" in argv
    names = list(dict.fromkeys(a for a in argv if a not in flags)) or list(NAMES)
    for name in names:
        if name in WAITING:
            raise SystemExit("%s is not approved for upload yet, or its file is not here (WAITING)" % name)
        if name not in NAMES:
            raise SystemExit("unknown model or option %r; one of: %s" % (name, ", ".join(NAMES)))
    uploads = load_uploads()
    todo, waiting = [], []
    for name in names:
        path = fbx_path(name)
        if not os.path.isfile(path):
            raise SystemExit("missing file " + path)
        size, digest = os.path.getsize(path), file_hash(path)
        if size > MAX_BYTES:
            raise SystemExit("%s is %d bytes; the Assets API takes 20 MB" % (path, size))
        entry = uploads.get(name, {})
        step = next_step(name, entry, digest, retry, replace)
        if step == "skip":
            moderation = verdict(entry.get("moderation"))
            if moderation == "rejected":
                raise SystemExit(rejected(name, entry))
            if moderation == "pending":
                waiting.append(name)
            print("%s: already uploaded as %d, skipped%s"
                  % (name, entry["assetId"], " (moderation pending)" if moderation == "pending" else ""))
            continue
        with open(path, "rb") as f:
            if holds_personal_data(f.read()):
                raise SystemExit("%s refused: it holds a home directory path, a user folder name or this "
                                 "computer's name. Rebuild it with tools/blender/run.sh build." % path)
        todo.append((name, size, digest, step))
        if dry:
            args = request_args(name, {"userId": "<signed-in user id>"})
            print("%s: would send %d bytes, sha256 %s" % (name, size, digest))
            print(json.dumps(args, indent=1))
    if dry or not (todo or waiting):
        return 0
    studio = Studio()
    try:
        to_post = [fbx_path(name) for name, _, _, step in todo if step == "post"]
        if to_post:
            preflight(studio, to_post)
        creator = creator_of(studio) if todo else {}
        secrets = list(creator.values())
        for name, _, digest, _ in todo:
            uploads = load_uploads()  # as it is on disk now, directly before anything is sent
            entry = uploads.get(name, {})
            step = next_step(name, entry, digest, retry, replace)
            if step == "skip":
                continue
            previous, before = earlier(entry), uploads.get(name)
            operation = entry.get("operation") if step == "poll" else None
            if not operation:
                uploads[name] = entry_with({"sha256": digest, "started": True}, previous)
                save_uploads(uploads)  # before the request: its reply may never arrive
                try:
                    reply = call(studio, request_args(name, creator), secrets)
                except Refused as refusal:
                    if refusal.nothing_sent:  # as it was before this run
                        if before is None:
                            del uploads[name]
                        else:
                            uploads[name] = before
                        save_uploads(uploads)
                    raise
                operation = operation_of(reply)
                if not operation:
                    raise SystemExit("%s\nReply: %s" % (unknown_upload(name), redact(reply, secrets)))
                uploads[name] = entry_with({"sha256": digest, "operation": operation}, previous)
                save_uploads(uploads)
            outcome, value, state = poll(studio, name, operation, secrets)
            if outcome == "error":
                forget(uploads, name)
                raise SystemExit(name + ": upload failed\n" + explain(value, secrets))
            done = {"sha256": digest, "assetId": value}
            if state:
                done["moderation"] = state
            uploads[name] = entry_with(done, previous)
            save_uploads(uploads)
            print("%s: uploaded as %d (moderation: %s)" % (name, value, state or "not reported"))
            if verdict(state) == "rejected":
                raise SystemExit(rejected(name, uploads[name]))
            if verdict(state) == "pending":
                waiting.append(name)
        pending = False
        for name in waiting:
            uploads = load_uploads()
            entry = uploads[name]
            entry["moderation"] = await_moderation(studio, entry["assetId"], secrets) or entry["moderation"]
            save_uploads(uploads)
            if verdict(entry["moderation"]) == "rejected":
                raise SystemExit(rejected(name, entry))
            if verdict(entry["moderation"]) == "pending":
                pending = True
                print("%s: asset %d is still waiting for moderation. Run this again later; it is not sent "
                      "again." % (name, entry["assetId"]))
            else:
                print("%s: asset %d is approved" % (name, entry["assetId"]))
    finally:
        studio.close()
    return 1 if pending else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
