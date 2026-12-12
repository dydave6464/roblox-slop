"""Puts the guards in ServerStorage.GuardModels of the open place. Safe to run again.

  ~/.local/share/uv/tools/blender-mcp/bin/python tools/build_guards.py [guard ids]

The shapes come from guards/roblox/assets.json, the movements go to ReplicatedStorage.Game.Moves.
A guard is only changed when all its meshes are there and have the right size."""
import json
import os
import sys

from mcp import ClientSession, StdioServerParameters
from mcp.client.stdio import stdio_client

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from studio import ROOT, STUDIO, pick, quote, run

SCALE = 2
ROOT_HEIGHT = .35  # of the guard's height: the middle of its body
LUA = """
local D = game:GetService("HttpService"):JSONDecode(@INFO@)
local source, found, bad = workspace:FindFirstChild("GuardImport"), {}, {}
for _, p in source:GetDescendants() do if p:IsA("MeshPart") then found[p.Name] = p end end
for name, m in D.meshes do
    local size = Vector3.new(table.unpack(m.size))
    if not found[name] then table.insert(bad, name .. " is missing")
    elseif (found[name].Size - size).Magnitude > 0.05 + size.Magnitude * 0.01 then table.insert(bad, name .. " has size " .. tostring(found[name].Size)) end
end
if #bad > 0 then source:Destroy() return "NOT CHANGED " .. D.id .. ": " .. table.concat(bad, "; ") end

local store = game:GetService("ServerStorage")
local all = store:FindFirstChild("GuardModels") or Instance.new("Folder")
all.Name, all.Parent = "GuardModels", store
if all:FindFirstChild(D.biome) then all[D.biome]:Destroy() end
local model = Instance.new("Model")
model.Name = D.biome
local root = Instance.new("Part")
root.Name, root.Size, root.Transparency = "Root", Vector3.one * 4, 1
root.Anchored, root.CanCollide, root.CanTouch, root.CanQuery, root.CastShadow = true, false, false, false, false
root.CFrame = CFrame.new(0, D.root, 0)
root.Parent = model
model.PrimaryPart = root
local count = 0
for name, m in D.meshes do
    local p = found[name]:Clone()
    p:ClearAllChildren()
    p.Size, p.CFrame = Vector3.new(table.unpack(m.size)) * D.scale, CFrame.new(Vector3.new(table.unpack(m.center)) * D.scale)
    p.Color, p.Material = Color3.fromHex(m.color), m.glow and Enum.Material.Neon or Enum.Material.SmoothPlastic
    p.Anchored, p.CanCollide, p.CanTouch, p.CanQuery = true, false, false, false
    p.Parent = model
    count += 1
end
for key, value in { GuardId = D.id, Title = D.title, Scale = D.scale, RootHeight = D.root, Eyes = D.eyes } do model:SetAttribute(key, value) end
model.Parent = all

local moves = game:GetService("ReplicatedStorage").Game.Moves
for name, text in { [D.id] = @CHASE@, [D.id .. "-sleep"] = @SLEEP@ } do
    local value = moves:FindFirstChild(name) or Instance.new("StringValue")
    value.Name, value.Value, value.Parent = name, text, moves
end
source:Destroy()
game:GetService("ChangeHistoryService"):SetWaypoint("Build " .. D.id)
return "ok " .. D.id .. " " .. count .. " meshes"
"""


async def main(want):
    folder = ROOT / "guards/roblox"
    assets = json.loads((folder / "assets.json").read_text())
    async with stdio_client(StdioServerParameters(command=STUDIO), errlog=open(os.devnull, "w")) as (r, w):
        async with ClientSession(r, w) as s:
            await s.initialize()
            await s.list_tools()
            studio = pick(json.loads((await s.call_tool("list_roblox_studios", {})).content[0].text)["studios"], os.environ.get("ROBLOX_STUDIO"))["id"]

            async def call(tool, **args):
                return (await s.call_tool(tool, {"studio_id": studio, **args})).content[0].text

            for guard in json.loads((ROOT / "guards/guards.json").read_text()):
                name = guard["id"]
                if want and name not in want:
                    continue
                chase, sleep = ((folder / f"{name}{x}.json").read_text().strip() for x in ("", "-sleep"))
                data = json.loads(chase)
                info = {"id": name, "title": guard["name"], "biome": guard["biome"], "scale": SCALE, "root": guard["height_studs"] * ROOT_HEIGHT,
                        "eyes": data["eyes"][0], "meshes": data["meshes"]}
                got = await call("insert_asset", assetId=assets[name]["assetId"], assetType="Model", assetName="GuardImport", parentPath="game.Workspace")
                if '"success"' not in got:
                    print("NOT CHANGED", name, got[:300])
                    continue
                code = LUA.replace("@INFO@", quote(json.dumps(info))).replace("@CHASE@", quote(chase)).replace("@SLEEP@", quote(sleep))
                print(await call("execute_luau", code=code, datamodel_type="Edit"))


if __name__ == "__main__":
    run(main(sys.argv[1:]))
