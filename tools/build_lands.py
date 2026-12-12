"""Builds the six lands and the base floor in the open place. Safe to run again.

  ~/.local/share/uv/tools/blender-mcp/bin/python tools/build_lands.py

Reads map/land_layout.json and map/road_layout.json. Uses the uploaded "charging-home",
and copies the charging machine and the colours from the lands that are already there."""
import json
import os
import sys

from mcp import ClientSession, StdioServerParameters
from mcp.client.stdio import stdio_client

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from studio import ROOT, STUDIO, pick, run

sys.path.insert(0, str(ROOT / "map"))
from build_boxes import boxes

LUA = """
local D = game:GetService("HttpService"):JSONDecode([==[@DATA@]==])
local L, TOP, UP = D.layout, 1, Vector3.yAxis
local first = workspace.Lands:FindFirstChildWhichIsA("Model") or workspace.Lands:GetChildren()[1]
local colours = {}
for _, p in first.Station:GetChildren() do colours[p.Name] = { p.Color, p.Material } end
local machine = (first:FindFirstChild("Machine") or first.Docks.Dock5):Clone()
machine.Name = "Machine" machine:SetAttribute("SlotId", nil)

-- The station in its own axes, with the pivot where the design has its origin
local source, station, ref = workspace.LandImport, Instance.new("Model"), nil
station.Name = "Station"
local problems = {}
for _, d in source:GetDescendants() do
    if d:IsA("MeshPart") then
        local p = d:Clone() p:ClearAllChildren()
        p.Name = string.match(d.Name, "_(%w+)$") or d.Name
        if colours[p.Name] then p.Color, p.Material = colours[p.Name][1], colours[p.Name][2] else table.insert(problems, "no colour for " .. d.Name) end
        p.Anchored, p.CanCollide, p.CanTouch, p.CanQuery = true, false, false, false
        p.Parent = station ref = ref or p
    end
end
local rot, lo, hi = ref.CFrame.Rotation, Vector3.one * math.huge, -Vector3.one * math.huge
for _, p in station:GetChildren() do
    local c = rot:PointToObjectSpace(p.Position)
    lo, hi = lo:Min(c - p.Size / 2), hi:Max(c + p.Size / 2)
end
local want = Vector3.new(D.piece.size[1], D.piece.size[3], D.piece.size[2])
assert((hi - lo - want).Magnitude < 0.3, "station has size " .. tostring(hi - lo) .. " instead of " .. tostring(want))
station.WorldPivot = rot * CFrame.new((lo + hi) / 2 - Vector3.new(D.piece.center[1], D.piece.center[3], D.piece.center[2]))

-- The base grows away from the road
local base, front = workspace.Road.Base, workspace.Road.Base.Position.Z - workspace.Road.Base.Size.Z / 2
base.Size = Vector3.new(D.base.width, base.Size.Y, D.base.length)
base.Position = Vector3.new(0, base.Position.Y, front + D.base.length / 2)
local back = front + D.base.length
local ground = workspace:FindFirstChild("BaseplateBack")
if not ground then
    ground = workspace.Baseplate:Clone() ground.Name = "BaseplateBack" ground.Parent = workspace
end
ground.Size = Vector3.new(workspace.Baseplate.Size.X, workspace.Baseplate.Size.Y, 512)
ground.Position = workspace.Baseplate.Position + Vector3.new(0, 0, workspace.Baseplate.Size.Z / 2 + 256)

local folder = Instance.new("Folder") folder.Name = "Lands"
local lands = {}
for _, b in D.boxes do
    local land = lands[b.land]
    if not land then
        land = Instance.new(first.ClassName) land.Name = "Land" .. b.land land:SetAttribute("LandId", b.land) land.Parent = folder
        lands[b.land] = land
    end
    local p = Instance.new("Part") p.Name, p.Anchored = b.name, true
    p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
    p.Size = Vector3.new(b.size[1], b.size[3], b.size[2])
    p.Position = Vector3.new(b.center[1], TOP + b.center[3], back - b.center[2])
    if b.name == "Floor" then
        p.Color, p.Material = Color3.fromHex("39424f"), Enum.Material.SmoothPlastic
    else
        p.Transparency, p.CastShadow = 1, false -- the station shows the walls
    end
    p.Parent = land
end
local upright = CFrame.Angles(0, 0, math.rad(90))
for _, land in lands do
    local floor = land.Floor
    local middle = floor.Position + UP * floor.Size.Y / 2
    local frame = CFrame.lookAt(middle, middle + Vector3.new(-math.sign(middle.X), 0, 0))
    local s = station:Clone() s:PivotTo(frame) s.Parent = land
    local solid = Instance.new("Folder") solid.Name = "Colliders" solid.Parent = land
    local function collider(name, shape, size, cf)
        local p = Instance.new("Part") p.Name, p.Shape, p.Size, p.CFrame = name, shape, size, cf
        p.Anchored, p.Transparency, p.CastShadow = true, 1, false p.Parent = solid
    end
    for _, side in { -1, 1 } do
        collider("Battery", Enum.PartType.Cylinder, Vector3.new(42, 15, 15), frame * CFrame.new(side * 36, 21, 91) * upright)
        collider("GatePost", Enum.PartType.Block, Vector3.new(4, 28, 4), frame * CFrame.new(side * 38, 14, -97))
    end
    local at = frame * CFrame.new(0, 0, L.machine.depth - L.land_size / 2)
    local m = machine:Clone() m:PivotTo(at) m.Parent = land
    collider("MachineFloor", Enum.PartType.Cylinder, Vector3.new(1.2, 23, 23), at * CFrame.new(0, 0.6, 0) * upright)
end
workspace.Lands:Destroy()
folder.Parent = workspace
source:Destroy() station:Destroy() machine:Destroy()
game:GetService("ChangeHistoryService"):SetWaypoint("Build the 200 x 200 lands")
return "built " .. #folder:GetChildren() .. " lands, problems: " .. (#problems == 0 and "none" or table.concat(problems, "; "))
"""


async def main():
    read = lambda f: json.loads((ROOT / f).read_text())
    layout = read("map/land_layout.json")
    data = {"layout": layout, "boxes": boxes(layout), "base": read("map/road_layout.json")["sections"][0],
            "piece": read("plots/roblox/pieces.json")["charging-home"]}
    asset = read("plots/roblox_assets.json")["charging-home"]["assetId"]
    async with stdio_client(StdioServerParameters(command=STUDIO), errlog=open(os.devnull, "w")) as (r, w):
        async with ClientSession(r, w) as s:
            await s.initialize()
            await s.list_tools()
            studios = json.loads((await s.call_tool("list_roblox_studios", {})).content[0].text)["studios"]
            place = pick(studios, os.environ.get("ROBLOX_STUDIO"))
            got = (await s.call_tool("insert_asset", {"assetId": asset, "assetType": "Model", "assetName": "LandImport", "parentPath": "game.Workspace", "studio_id": place["id"]})).content[0].text
            if '"success"' not in got:
                raise SystemExit(got[:300])
            print((await s.call_tool("execute_luau", {"code": LUA.replace("@DATA@", json.dumps(data)), "datamodel_type": "Edit", "studio_id": place["id"]})).content[0].text)


run(main())
