"""Puts the robots with moving parts in the open place. Safe to run again.

  ~/.local/share/uv/tools/blender-mcp/bin/python tools/build_robots.py [robot ids]

Every model in RobotDisplay keeps its place, name tag and attributes, and gets the meshes from
robots/roblox/. Event robots go to ServerStorage.EventRobots instead. The movement goes to ReplicatedStorage.Game.Moves, where RobotMotion reads it.
A robot is only changed when all its meshes are there and have the right size."""
import json
import os
import sys

from mcp import ClientSession, StdioServerParameters
from mcp.client.stdio import stdio_client

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from studio import ROOT, STUDIO, pick, quote, run

SCALE = 2  # the robots in the game are twice as big as their design
LUA = """
local D = game:GetService("HttpService"):JSONDecode(@INFO@)
local source, model = workspace:FindFirstChild("RobotImport"), workspace.RobotDisplay:FindFirstChild(D.id)
local found, bad = {}, {}
for _, p in source:GetDescendants() do if p:IsA("MeshPart") then found[p.Name] = p end end
for name, m in D.meshes do
    local size = Vector3.new(table.unpack(m.size))
    if not found[name] then table.insert(bad, name .. " is missing")
    elseif (found[name].Size - size).Magnitude > 0.05 + size.Magnitude * 0.01 then table.insert(bad, name .. " has size " .. tostring(found[name].Size)) end
end
for name, m in D.meshes do -- a sculpted robot without its pictures would be one grey colour
    local skin = m.skin and found[name] and found[name]:FindFirstChildWhichIsA("SurfaceAppearance")
    if m.skin and not (skin and skin.ColorMap ~= "" and skin.NormalMap ~= "") then table.insert(bad, name .. " has no texture") end
end
if D.event then -- not on display: Main makes one of these for every rarity
    local S = game:GetService("ServerStorage")
    local folder = S:FindFirstChild("EventRobots") or Instance.new("Folder")
    folder.Name, folder.Parent = "EventRobots", S
    model = folder:FindFirstChild(D.id)
    if not model and #bad == 0 then
        model = Instance.new("Model")
        model.Name = D.id
        workspace.RobotDisplay:FindFirstChildWhichIsA("Model").NameTag:Clone().Parent = model
        model:SetAttribute("RobotId", D.id)
        for _, label in model.NameTag:GetChildren() do
            if label:IsA("TextLabel") and label.Position.Y.Scale < 0.25 then label.Text = D.name end
        end
        model.Parent = folder
    end
end
if not model then table.insert(bad, "not in RobotDisplay") end
if #bad > 0 then source:Destroy() return "NOT CHANGED " .. D.id .. ": " .. table.concat(bad, "; ") end

local home = model:GetPivot()
for _, p in model:GetChildren() do if p:IsA("BasePart") then p:Destroy() end end
local root = Instance.new("Part")
root.Name, root.Size, root.CFrame, root.Transparency = "Root", Vector3.one, home, 1
root.Anchored, root.CanCollide, root.CanTouch, root.CanQuery, root.CastShadow = true, false, false, false, false
root.Parent = model
model.PrimaryPart = root
local count = 0
for name, m in D.meshes do
    local p = found[name]:Clone()
    for _, c in p:GetChildren() do if not (m.skin and c:IsA("SurfaceAppearance")) then c:Destroy() end end
    p.Size = Vector3.new(table.unpack(m.size)) * D.scale
    p.CFrame = home * CFrame.new(Vector3.new(table.unpack(m.center)) * D.scale)
    p.Color, p.Material = Color3.fromHex(m.color), m.glow and Enum.Material.Neon or Enum.Material.SmoothPlastic
    p.Anchored, p.CanCollide, p.CanTouch, p.CanQuery = true, false, false, false
    p.Parent = model
    count += 1
end
model:SetAttribute("Scale", D.scale)
model.ModelStreamingMode = Enum.ModelStreamingMode.Atomic -- its parts move together, so they must load together
model.NameTag.Adornee = root
model.NameTag.StudsOffsetWorldSpace = Vector3.new(0, D.top, 0)

local game_ = game:GetService("ReplicatedStorage").Game
local moves = game_:FindFirstChild("Moves") or Instance.new("Folder")
moves.Name, moves.Parent = "Moves", game_
local value = moves:FindFirstChild(D.id) or Instance.new("StringValue")
value.Name, value.Value, value.Parent = D.id, @DATA@, moves
source:Destroy()
game:GetService("ChangeHistoryService"):SetWaypoint("Build " .. D.id)
return "ok " .. D.id .. " " .. count .. " meshes"
"""


async def main(want):
    assets = json.loads((ROOT / "robots/roblox/assets.json").read_text())
    names = {x["id"]: x["name"] for x in json.loads((ROOT / "robots/robots.json").read_text()) if x.get("event")}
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
                text = (ROOT / f"robots/roblox/{name}.json").read_text().strip()
                data = json.loads(text)
                top = max(m["center"][1] + m["size"][1] / 2 for m in data["meshes"].values())
                if data["kind"] in ("Fly", "Swim", "Spin"):  # these rise, and their name tag must stay above them
                    top += max(data["moves"]["body"][1::7]) / 1000 - data["pivots"]["body"][1]
                info = {"id": name, "scale": SCALE, "top": top * SCALE + 2.4, "meshes": data["meshes"], "event": name in names, "name": names.get(name)}
                got = await call("insert_asset", assetId=asset["assetId"], assetType="Model", assetName="RobotImport", parentPath="game.Workspace")
                if '"success"' not in got:
                    print("NOT CHANGED", name, got[:300])
                    continue
                print(await call("execute_luau", code=LUA.replace("@INFO@", quote(json.dumps(info))).replace("@DATA@", quote(text)), datamodel_type="Edit"))


if __name__ == "__main__":
    run(main(sys.argv[1:]))
