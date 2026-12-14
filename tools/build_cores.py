"""Puts the core shapes and event pieces in the open place. Safe to run again.

  ~/.local/share/uv/tools/blender-mcp/bin/python tools/build_cores.py [names]

They go to ReplicatedStorage.CoreModels, where CoreEffects (client) copies them. Every model gets
its meshes from cores/roblox/ in the right place and colour, and a StringValue "Data" with the
movement (and Data2, Data3 if it is long). A model is only changed when all its meshes are there and have the right size."""
import json
import os
import sys

from mcp import ClientSession, StdioServerParameters
from mcp.client.stdio import stdio_client

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from studio import ROOT, STUDIO, pick, quote, run

LUA = """
local D = game:GetService("HttpService"):JSONDecode(@DATA@)
local source = workspace:FindFirstChild("CoreImport")
local found, bad = {}, {}
for _, p in source:GetDescendants() do if p:IsA("MeshPart") then found[p.Name] = p end end
for name, m in D.meshes do
    local size = Vector3.new(table.unpack(m.size))
    if not found[name] then table.insert(bad, name .. " is missing")
    elseif (found[name].Size - size).Magnitude > 0.05 + size.Magnitude * 0.01 then table.insert(bad, name .. " has size " .. tostring(found[name].Size)) end
end
if #bad > 0 then source:Destroy() return "NOT CHANGED @ID@: " .. table.concat(bad, "; ") end
local R = game:GetService("ReplicatedStorage")
local folder = R:FindFirstChild("CoreModels") or Instance.new("Folder")
folder.Name, folder.Parent = "CoreModels", R
local model, count = Instance.new("Model"), 0
model.Name = "@ID@"
for name, m in D.meshes do
    local p = found[name]:Clone()
    p:ClearAllChildren()
    p.Size, p.CFrame = Vector3.new(table.unpack(m.size)), CFrame.new(Vector3.new(table.unpack(m.center)))
    p.Color, p.Material = Color3.fromHex(m.color), m.glow and Enum.Material.Neon or Enum.Material.SmoothPlastic
    p.Anchored, p.CanCollide, p.CanTouch, p.CanQuery, p.CastShadow = true, false, false, false, false
    p:SetAttribute("Part", m.part)
    p.Parent = model
    count += 1
end
model.WorldPivot = CFrame.identity
-- A StringValue holds at most 200,000 letters, so long movements go into Data, Data2, ...
local text, at, number = @DATA@, 1, 1
while at <= #text do
    local value = Instance.new("StringValue")
    value.Name, value.Value, value.Parent = number == 1 and "Data" or "Data" .. number, string.sub(text, at, at + 189999), model
    at, number = at + 190000, number + 1
end
local old = folder:FindFirstChild("@ID@")
if old then old:Destroy() end
model.Parent = folder
source:Destroy()
game:GetService("ChangeHistoryService"):SetWaypoint("Build @ID@")
return "ok @ID@ " .. count .. " meshes"
"""


async def main(want):
    assets = json.loads((ROOT / "cores/roblox/assets.json").read_text())
    async with stdio_client(StdioServerParameters(command=STUDIO), errlog=open(os.devnull, "w")) as (r, w):
        async with ClientSession(r, w) as s:
            await s.initialize()
            await s.list_tools()
            studio = pick(json.loads((await s.call_tool("list_roblox_studios", {})).content[0].text)["studios"], os.environ.get("ROBLOX_STUDIO"))["id"]

            async def call(tool, **args):
                return (await s.call_tool(tool, {"studio_id": studio, **args})).content[0].text

            for name, asset in assets.items():
                if want and name not in want:
                    continue
                text = (ROOT / f"cores/roblox/{name}.json").read_text().strip()
                got = await call("insert_asset", assetId=asset["assetId"], assetType="Model", assetName="CoreImport", parentPath="game.Workspace")
                if '"success"' not in got:
                    print("NOT CHANGED", name, got[:300])
                    continue
                print(await call("execute_luau", code=LUA.replace("@ID@", name).replace("@DATA@", quote(text)), datamodel_type="Edit"))


if __name__ == "__main__":
    run(main(sys.argv[1:]))
