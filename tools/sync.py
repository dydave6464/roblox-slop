#!/usr/bin/env python3
"""Push src/ into a Roblox Studio window.

  src/shared/X.luau -> ReplicatedStorage.Shared.X                        (ModuleScript)
  src/server/X.luau -> ServerScriptService.Server.X                      (ModuleScript; Script for *.server.luau)
  src/client/X.luau -> StarterPlayer.StarterPlayerScripts.Client.X       (ModuleScript; LocalScript for *.client.luau)

Scripts under those three folders that no longer exist on disk are removed.
Usage: STUDIO_FILE=<name>.rbxl python3 -I tools/sync.py
The window is said by STUDIO_FILE=<name>.rbxl, or STUDIO_MAIN=1 for the owner's place (tools/studio.py);
without either nothing happens. The first line of the output names it.
"""
import json, os, sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from studio import Studio, say_window  # noqa: E402

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SRC = os.path.join(ROOT, "src")

# top-level dir -> (path of the container folder in Studio)
TARGETS = {
    "shared": ["ReplicatedStorage", "Shared"],
    "server": ["ServerScriptService", "Server"],
    "client": ["StarterPlayer", "StarterPlayerScripts", "Client"],
}

LUA = r'''
local HttpService = game:GetService("HttpService")
local data = HttpService:JSONDecode(%s)
local log = {}

local function getRoot(path)
	local inst = game
	for _, n in ipairs(path) do
		local nxt = inst:FindFirstChild(n)
		if not nxt then
			nxt = Instance.new("Folder")
			nxt.Name = n
			nxt.Parent = inst
		end
		inst = nxt
	end
	return inst
end

for _, target in ipairs(data.targets) do
	local root = getRoot(target.root)
	local wanted = {} -- Instance -> true
	for _, f in ipairs(target.files) do
		local parent = root
		for _, n in ipairs(f.dirs) do
			local nxt = parent:FindFirstChild(n)
			if not nxt then
				nxt = Instance.new("Folder")
				nxt.Name = n
				nxt.Parent = parent
			end
			parent = nxt
		end
		local inst = parent:FindFirstChild(f.name)
		if inst and inst.ClassName ~= f.class then
			inst:Destroy()
			inst = nil
		end
		if not inst then
			inst = Instance.new(f.class)
			inst.Name = f.name
			inst.Parent = parent
		end
		inst.Source = f.source
		wanted[inst] = true
		table.insert(log, "pushed " .. inst:GetFullName())
	end
	for _, d in ipairs(root:GetDescendants()) do
		if d:IsA("LuaSourceContainer") and not wanted[d] then
			table.insert(log, "removed " .. d:GetFullName())
			d:Destroy()
		end
	end
end
return table.concat(log, "\n")
'''


def long_bracket(s):
    n = 0
    while ("]" + "=" * n + "]") in s:
        n += 1
    return "[" + "=" * n + "[" + s + " ]" + "=" * n + "]"


def classify(fname):
    for suffix, cls in ((".server.luau", "Script"), (".client.luau", "LocalScript"), (".luau", "ModuleScript")):
        if fname.endswith(suffix):
            return fname[: -len(suffix)], cls
    return None, None


def collect():
    targets = []
    for key, root in TARGETS.items():
        base = os.path.join(SRC, key)
        files = []
        for dp, dns, fns in os.walk(base):
            dns.sort()
            for fn in sorted(fns):
                name, cls = classify(fn)
                if not name:
                    continue
                rel = os.path.relpath(dp, base)
                dirs = [] if rel == "." else rel.split(os.sep)
                with open(os.path.join(dp, fn), encoding="utf-8") as f:
                    files.append({"dirs": dirs, "name": name, "class": cls, "source": f.read()})
        targets.append({"root": root, "files": files})
    return {"targets": targets}


def main():
    say_window()
    payload = json.dumps(collect())  # ASCII-only, no raw newlines
    code = LUA % long_bracket(payload)
    s = Studio()
    try:
        r = s.call("execute_luau", {"code": code, "datamodel_type": "Edit"})
    finally:
        s.close()
    for c in r.get("content", []):
        if c.get("type") == "text":
            print(c["text"])
    return 1 if r.get("isError") else 0


if __name__ == "__main__":
    sys.exit(main())
