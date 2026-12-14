"""Uploads .glb files to Roblox, once each. Uploads are permanent: ask the user first.

  ~/.local/share/uv/tools/blender-mcp/bin/python tools/upload_models.py biomes <user id> jungle swamp ...

Reads <folder>/roblox/<id>.glb and writes the list of assets of that folder after every step. An id that
is already in there is never uploaded again; its state is only checked.
With --again as the last word, an id whose file has changed since its upload is uploaded as a new asset. The old
asset ids stay in "before", so a robot can go back to its old shape."""
import asyncio
import hashlib
import json
import os
import re
import sys

from mcp import ClientSession, StdioServerParameters
from mcp.client.stdio import stdio_client

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from studio import ROOT, STUDIO, pick, run

SCOPES = ["asset:read", "asset:write"]


async def main(folder, user, ids, again=False):
    book = ROOT / folder / "roblox_assets.json"
    if (ROOT / folder / "roblox/assets.json").exists():  # robots and guards keep their list here
        book = ROOT / folder / "roblox/assets.json"
    done = json.loads(book.read_text()) if book.exists() else {}
    files = {i: ROOT / folder / "roblox" / f"{i}.glb" for i in ids}
    missing = [i for i, f in files.items() if not f.exists()]
    if missing:
        raise SystemExit(f"no file for: {missing}")
    async with stdio_client(StdioServerParameters(command=STUDIO), errlog=open(os.devnull, "w")) as (r, w):
        async with ClientSession(r, w) as s:
            await s.initialize()
            await s.list_tools()
            studios = json.loads((await s.call_tool("list_roblox_studios", {})).content[0].text)["studios"]
            place = pick([{**x, "mode": "Edit"} for x in studios], os.environ.get("ROBLOX_STUDIO"))  # Play is fine: the place is not used

            async def call(method, endpoint, **more):
                text = (await s.call_tool("open_cloud_invoke", {"method": method, "endpoint": endpoint, "scopes": SCOPES, "studio_id": place["id"], **more})).content[0].text
                found = re.search(r"-> 200[^\n]*\s*(\{.*\})", text, re.S)
                if not found:
                    raise SystemExit(f"Stopped. {endpoint}: {text[:400]}")
                return json.loads(found[1])

            for i in ids:
                mark = hashlib.sha256(files[i].read_bytes()).hexdigest()[:16]
                old = done.get(i, {})
                if again and old.get("assetId") and old.get("file") != mark:
                    before = old.get("before", []) + [old["assetId"]]
                else:
                    before = None
                if i not in done or before:
                    body = {"request": {"assetType": "Model", "displayName": f"{folder}-{i}", "description": "Scenery" if folder == "biomes" else folder, "creationContext": {"creator": {"userId": user}}}}
                    op = await call("POST", "/assets/v1/assets", body=json.dumps(body), files=[{"name": "fileContent", "path": str(files[i])}])
                    done[i] = {"operation": op["operationId"], "file": mark, **({"before": before} if before else {})}
                    book.write_text(json.dumps(done, indent=2) + "\n")
                for _ in range(40):
                    if done[i].get("moderation") == "Approved":
                        break
                    op = await call("GET", f"/assets/v1/operations/{done[i]['operation']}")
                    if op.get("done"):
                        if "response" not in op:
                            raise SystemExit(f"Stopped. {i}: {json.dumps(op)[:400]}")
                        done[i] |= {"assetId": op["response"]["assetId"], "moderation": op["response"].get("moderationResult", {}).get("moderationState", "unknown")}
                        book.write_text(json.dumps(done, indent=2) + "\n")
                        break
                    await asyncio.sleep(3)
                print(i, done[i], flush=True)


if __name__ == "__main__":
    if len(sys.argv) < 4:
        sys.exit(__doc__)
    again = sys.argv[-1] == "--again"
    run(main(sys.argv[1], sys.argv[2], sys.argv[3:-1] if again else sys.argv[3:], again))
