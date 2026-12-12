"""Builds the biomes in the open place from biomes/. Safe to run again.

  ~/.local/share/uv/tools/blender-mcp/bin/python tools/build_biomes.py [biome ids]"""
import asyncio
import json
import os
import sys

from mcp import ClientSession, StdioServerParameters
from mcp.client.stdio import stdio_client

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from studio import PLACE, ROOT, STUDIO

LUA = """
local HS = game:GetService("HttpService")
local D = HS:JSONDecode([==[@DATA@]==])
local road = workspace.Road[D.name]
local zNear, top = road.Position.Z + road.Size.Z / 2, road.Position.Y + road.Size.Y / 2
local source, missing = workspace:FindFirstChild("SceneryImport"), {}
local meshes = {}
for _, m in source:GetDescendants() do if m:IsA("MeshPart") then meshes[m.Name] = m end end
local all = workspace:FindFirstChild("Biomes") or Instance.new("Folder")
all.Name = "Biomes"
local old = all:FindFirstChild(D.name) if old then old:Destroy() end
local out = Instance.new("Folder") out.Name = D.name
-- x: across the road, y: away from home, z: up
local function at(x, y, z) return Vector3.new(x, top + z, zNear - y) end
local function paint(p, hex) local glow = string.sub(hex, 1, 1) == "*"
    p.Color = Color3.fromHex(string.gsub(hex, "[*#]", "") .. "") p.Material = glow and Enum.Material.Neon or Enum.Material.SmoothPlastic end
local function block(name, hex, size, pos, parent)
    local p = Instance.new("Part") p.Name, p.Size, p.Position, p.Anchored = name, size, pos, true
    p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth paint(p, hex) p.Parent = parent return p end
paint(road, D.road)
for _, s in { -1, 1 } do block("Ground", D.ground, Vector3.new(29, 0.7, 300), at(s * 54.5, 150, -0.65), out) end
if D.name == "Volcano" then
    block("Ground", D.ground, Vector3.new(138, 0.7, 45), at(0, 322.5, -0.65), out)
    local stop = block("RoadEnd", D.ground, Vector3.new(138, 40, 2), at(0, 340, 19), out) stop.Transparency = 1
end
local walls = Instance.new("Folder") walls.Name = "Walls" walls.Parent = out
for _, w in D.walls do
    block("Wall", D.wall, Vector3.new(w.across, w.height, w.along), at(w.x, w.y, w.height / 2 - 1), walls)
    block("WallTop", D.wall_top, Vector3.new(w.across + 1, 1.2, w.along), at(w.x, w.y, w.height - 0.4), walls)
end
for _, piece in D.pieces do
    local m = Instance.new("Model") m.Name = piece.prop
    local flat = string.match(piece.prop, "_road$") or math.abs(piece.x) < 40
    local frame = CFrame.new(at(piece.x, piece.y, flat and 0 or -0.3)) * CFrame.Angles(0, math.rad(piece.turn), 0)
    for name, box in D.props[piece.prop] do
        local src = meshes[name]
        if not src then missing[name] = "missing" continue end
        local want = Vector3.new(box.size[1], box.size[3], box.size[2])
        if not missing[name] and (src.Size - want).Magnitude > 0.15 + want.Magnitude * 0.01 then missing[name] = "size " .. tostring(src.Size) .. " not " .. tostring(want) end
        local p = src:Clone() p:ClearAllChildren()
        p.Size = want * piece.scale
        p.CFrame = frame * CFrame.new(Vector3.new(box.center[1], box.center[3], -box.center[2]) * piece.scale)
        paint(p, (box.glow and "*" or "") .. box.color)
        p.Anchored, p.CanCollide, p.CanTouch, p.CanQuery = true, false, false, false
        p.CastShadow = not string.match(piece.prop, "_road$")
        p.Parent = m
    end
    m.Parent = out
end
out.Parent = all all.Parent = workspace
source:Destroy()
game:GetService("ChangeHistoryService"):SetWaypoint("Build " .. D.name)
local bad = {} for k, v in missing do table.insert(bad, k .. ": " .. v) end
return D.name .. ": " .. #out:GetDescendants() .. " objects, problems: " .. (#bad == 0 and "none" or table.concat(bad, "; "))
"""


async def main(want):
    data = {k: json.loads((ROOT / f"biomes/{f}.json").read_text()) for k, f in (("biomes", "biomes"), ("layout", "layout"), ("pieces", "roblox/pieces"), ("assets", "roblox_assets"))}
    async with stdio_client(StdioServerParameters(command=STUDIO), errlog=open(os.devnull, "w")) as (r, w):
        async with ClientSession(r, w) as s:
            await s.initialize()
            await s.list_tools()
            studios = json.loads((await s.call_tool("list_roblox_studios", {})).content[0].text)["studios"]
            place = next((x for x in studios if x["placeId"] == PLACE), None)
            if not place or place["mode"] != "Edit":
                print("Open the place in Studio and stop Play first.")
                return
            for b in data["biomes"]:
                i = b["id"]
                if want and i not in want:
                    continue
                got = (await s.call_tool("insert_asset", {"assetId": data["assets"][i]["assetId"], "assetType": "Model", "assetName": "SceneryImport", "parentPath": "game.Workspace", "studio_id": place["id"]})).content[0].text
                if '"success"' not in got:
                    print(i, got[:300])
                    continue
                d = {**b, **data["layout"][i], "props": data["pieces"][i]}
                print((await s.call_tool("execute_luau", {"code": LUA.replace("@DATA@", json.dumps(d)), "datamodel_type": "Edit", "studio_id": place["id"]})).content[0].text)


asyncio.run(main(sys.argv[1:]))
