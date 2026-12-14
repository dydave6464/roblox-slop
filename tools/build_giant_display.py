"""Puts giants that can't be found yet on show in the open place, behind the spawn. Safe to run again.

  ~/.local/share/uv/tools/blender-mcp/bin/python tools/build_giant_display.py eternadragon ...

They stand in workspace.GiantDisplay, apart from RobotDisplay: Main reads that one and doesn't know their rarity.
Each needs robots/roblox/<id>.glb and .json and an upload. Delete this folder when the giants are in the game."""
import json
import os
import sys

from mcp import ClientSession, StdioServerParameters
from mcp.client.stdio import stdio_client

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from studio import ROOT, STUDIO, pick, quote, run

LUA = """
local D = game:GetService("HttpService"):JSONDecode(@INFO@)
local source = workspace:FindFirstChild("RobotImport")
local folder = workspace:FindFirstChild("GiantDisplay") or Instance.new("Folder")
folder.Name, folder.Parent = "GiantDisplay", workspace
local found, bad = {}, {}
for _, p in source:GetDescendants() do if p:IsA("MeshPart") then found[p.Name] = p end end
for name, m in D.meshes do
    local size = Vector3.new(table.unpack(m.size))
    if not found[name] then table.insert(bad, name .. " is missing")
    elseif (found[name].Size - size).Magnitude > 0.05 + size.Magnitude * 0.01 then table.insert(bad, name .. " has size " .. tostring(found[name].Size)) end
end
if #bad > 0 then source:Destroy() return "NOT CHANGED " .. D.id .. ": " .. table.concat(bad, "; ") end
if folder:FindFirstChild(D.id) then folder[D.id]:Destroy() end
local home = CFrame.lookAlong(Vector3.new(table.unpack(D.at)), Vector3.new(0, 0, -1)) -- looks at the spawn
local model = Instance.new("Model")
model.Name = D.id
local root = Instance.new("Part")
root.Name, root.Size, root.CFrame, root.Transparency = "Root", Vector3.one, home, 1
root.Anchored, root.CanCollide, root.CanTouch, root.CanQuery, root.CastShadow = true, false, false, false, false
root.Parent = model
model.PrimaryPart = root
for name, m in D.meshes do
    local p = found[name]:Clone()
    p:ClearAllChildren()
    p.Size = Vector3.new(table.unpack(m.size)) * 2
    p.CFrame = home * CFrame.new(Vector3.new(table.unpack(m.center)) * 2)
    p.Color, p.Material = Color3.fromHex(m.color), m.glow and Enum.Material.Neon or Enum.Material.SmoothPlastic
    p.Anchored, p.CanCollide, p.CanTouch, p.CanQuery = true, false, false, false
    p.Parent = model
end
model:SetAttribute("RobotId", D.id)
model:SetAttribute("Scale", 2)
model:SetAttribute("Home", home)
model.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
model.Parent = folder
game:GetService("CollectionService"):AddTag(model, "Robot")
local moves = game:GetService("ReplicatedStorage").Game.Moves
local value = moves:FindFirstChild(D.id) or Instance.new("StringValue")
value.Name, value.Value, value.Parent = D.id, @DATA@, moves
source:Destroy()
return "ok " .. D.id .. " at " .. tostring(home.Position)
"""
FIRST, STEP = (0, 1.2, 650), 70  # studs: behind the spawn, the next one further back


async def main(want):
    assets = json.loads((ROOT / "robots/roblox/assets.json").read_text())
    async with stdio_client(StdioServerParameters(command=STUDIO), errlog=open(os.devnull, "w")) as (r, w):
        async with ClientSession(r, w) as s:
            await s.initialize()
            await s.list_tools()
            studio = pick(json.loads((await s.call_tool("list_roblox_studios", {})).content[0].text)["studios"], os.environ.get("ROBLOX_STUDIO"))["id"]
            for i, name in enumerate(want):
                text = (ROOT / f"robots/roblox/{name}.json").read_text().strip()
                got = (await s.call_tool("insert_asset", {"studio_id": studio, "assetId": assets[name]["assetId"], "assetType": "Model", "assetName": "RobotImport", "parentPath": "game.Workspace"})).content[0].text
                if '"success"' not in got:
                    print("NOT CHANGED", name, got[:300]); continue
                info = {"id": name, "meshes": json.loads(text)["meshes"], "at": [FIRST[0], FIRST[1], FIRST[2] + STEP * i]}
                print((await s.call_tool("execute_luau", {"studio_id": studio, "code": LUA.replace("@INFO@", quote(json.dumps(info))).replace("@DATA@", quote(text)), "datamodel_type": "Edit"})).content[0].text)


if __name__ == "__main__":
    if len(sys.argv) < 2:
        sys.exit(__doc__)
    run(main(sys.argv[1:]))
