"""Builds all biomes after each other on one road in the open place, from biomes/. Safe to run again.

  ~/.local/share/uv/tools/blender-mcp/bin/python tools/build_biomes.py [biome ids]

First it makes the parts of the road, in the order of biomes.json, and enough ground under them.
Parts that are already there keep their place and only get the right name."""
import json
import os
import sys

from mcp import ClientSession, StdioServerParameters
from mcp.client.stdio import stdio_client

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from studio import ROOT, STUDIO, pick, run

LUA = """
local HS = game:GetService("HttpService")
local D = HS:JSONDecode([==[@DATA@]==])
local road = workspace.Road[D.name]
local zNear, top = road.Position.Z + road.Size.Z / 2, road.Position.Y + road.Size.Y / 2
local source, missing = workspace:FindFirstChild("SceneryImport"), {}
local meshes = {}
for _, from in { "SharedGiants", "SharedWalls", "SceneryImport" } do
    local model = workspace:FindFirstChild(from)
    for _, m in model and model:GetDescendants() or {} do if m:IsA("MeshPart") then meshes[m.Name] = m end end
end
local all = workspace:FindFirstChild("Biomes") or Instance.new("Folder")
all.Name = "Biomes"
local old = all:FindFirstChild(D.name) if old then old:Destroy() end
local out = Instance.new("Folder") out.Name = D.name
-- x: across the road, y: away from home, z: up
local function at(x, y, z) return Vector3.new(x, top + z, zNear - y) end
local function paint(p, hex) local glow = string.sub(hex, 1, 1) == "*" and D.world >= 3 -- nothing glows in worlds 1 and 2
    p.Color = Color3.fromHex(string.gsub(hex, "[*#]", "") .. "") p.Material = glow and Enum.Material.Neon or Enum.Material.SmoothPlastic
    if glow then p.Color = p.Color:Lerp(Color3.new(), 0.2) end end -- Neon makes colours lighter
local function block(name, hex, size, pos, parent)
    local p = Instance.new("Part") p.Name, p.Size, p.Position, p.Anchored = name, size, pos, true
    p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth paint(p, hex) p.Parent = parent return p end
paint(road, D.road)
for _, s in { -1, 1 } do block("Ground", D.ground, Vector3.new(29, 0.7, 300), at(s * 54.5, 150, -0.65), out) end
if D.last then
    block("Ground", D.ground, Vector3.new(138, 0.7, 45), at(0, 322.5, -0.65), out)
    local stop = block("RoadEnd", D.ground, Vector3.new(138, 40, 2), at(0, 340, 19), out) stop.Transparency = 1
end
-- The natural walls are only to look at. These invisible boxes stop players.
local walls = Instance.new("Folder") walls.Name = "Walls" walls.Parent = out
for _, w in D.walls do
    local p = block("Wall", D.wall, Vector3.new(w.across, w.height + 20, w.along), at(w.x, w.y, w.height / 2 + 9), walls)
    p.Transparency, p.CastShadow, p.CanQuery = 1, false, false
end
local lamps = Instance.new("Folder") lamps.Name = "Lights" lamps.Parent = out
for _, l in D.lights do
    local p = block("Light", l.color, Vector3.one, at(l.at[1], l.at[2], l.at[3]), lamps)
    p.Transparency, p.CanCollide, p.CanTouch, p.CanQuery, p.CastShadow = 1, false, false, false, false
    local light = Instance.new("PointLight") light.Color, light.Range, light.Brightness, light.Shadows = Color3.fromHex(l.color), l.far, l.strength, false light.Parent = p
end
local steam = Instance.new("Folder") steam.Name = "Smoke" steam.Parent = out
for _, s in D.smoke do
    local p = block("Smoke", "#ffffff", Vector3.new(s.size[1], s.size[3], s.size[2]), at(s.at[1], s.at[2], s.at[3]), steam)
    p.Transparency, p.CanCollide, p.CanTouch, p.CanQuery, p.CastShadow = 1, false, false, false, false
    local e = Instance.new("ParticleEmitter")
    e.Texture = "rbxasset://textures/particles/smoke_main.dds"
    e.Color = ColorSequence.new(Color3.fromHex(string.gsub(s.color, "#", "") .. ""))
    e.LightEmission, e.LightInfluence = s.light, 0
    e.Rate, e.Lifetime, e.Speed = s.rate, NumberRange.new(4, 6), NumberRange.new(s.rise * 0.6, s.rise)
    e.SpreadAngle, e.Rotation, e.RotSpeed = Vector2.new(20, 20), NumberRange.new(0, 360), NumberRange.new(-12, 12)
    e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 3), NumberSequenceKeypoint.new(1, 9) })
    e.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.2, s.clear), NumberSequenceKeypoint.new(0.6, s.clear + 0.15), NumberSequenceKeypoint.new(1, 1) })
    e.Parent = p
end
local function place(piece)
    local m = Instance.new("Model") m.Name = piece.prop
    local tint = piece.tint and D.tints[piece.tint]
    local flat = not tint and (string.match(piece.prop, "_road$") or math.abs(piece.x) < 40)
    local grow = Vector3.one * piece.scale
    if piece.stretch then grow = Vector3.new(piece.stretch[1], piece.stretch[3], piece.stretch[2]) end
    local frame = CFrame.new(at(piece.x, piece.y, flat and 0 or -0.3)) * CFrame.Angles(0, math.rad(piece.turn), 0)
    for name, box in D.props[piece.prop] do
        local src = meshes[name]
        if not src then missing[name] = "missing" continue end
        local want = Vector3.new(box.size[1], box.size[3], box.size[2])
        if not missing[name] and (src.Size - want).Magnitude > 0.15 + want.Magnitude * 0.01 then missing[name] = "size " .. tostring(src.Size) .. " not " .. tostring(want) end
        local p = src:Clone() p:ClearAllChildren()
        p.Size = want * grow
        p.CFrame = frame * CFrame.new(Vector3.new(box.center[1], box.center[3], -box.center[2]) * grow)
        if tint then paint(p, tint[string.match(name, "_(%a+)$")]) else paint(p, (box.glow and "*" or "") .. box.color) end
        p.Anchored, p.CanCollide, p.CanTouch, p.CanQuery = true, false, false, false
        p.CastShadow = not (string.match(piece.prop, "_road$") or string.match(piece.prop, "^ground_"))
        p.Parent = m
    end
    m.Parent = out
end
for _, piece in D.pieces do place(piece) end
for _, piece in D.nature do place(piece) end
out.Parent = all all.Parent = workspace
source:Destroy()
game:GetService("ChangeHistoryService"):SetWaypoint("Build " .. D.name)
local bad = {} for k, v in missing do table.insert(bad, k .. ": " .. v) end
return D.name .. ": " .. #out:GetDescendants() .. " objects, problems: " .. (#bad == 0 and "none" or table.concat(bad, "; "))
"""


ROAD = """
local names = game:GetService("HttpService"):JSONDecode([==[@NAMES@]==])
local LONG = 300
local road, parts = workspace.Road, {}
for _, p in road:GetChildren() do if p.Name ~= "Base" then table.insert(parts, p) end end
table.sort(parts, function(a, b) return a.Position.Z > b.Position.Z end)
assert(#parts > 0 and #parts <= #names, "the road has " .. #parts .. " parts")
local first, made = parts[1], 0
for i, name in names do
    local p, z = parts[i], first.Position.Z - (i - 1) * LONG
    if not p then p = first:Clone() p.Position = Vector3.new(first.Position.X, first.Position.Y, z) p.Parent = road made += 1 end
    assert(math.abs(p.Position.Z - z) < 1, "part " .. i .. " of the road is at " .. p.Position.Z)
    p.Name = name
end
-- Ground under the whole road, in plates behind the first one
local plate, plates = workspace.Baseplate, 0
local far = first.Position.Z - #names * LONG - 400
local z = plate.Position.Z - plate.Size.Z
while z + plate.Size.Z / 2 > far do
    plates += 1
    local more = workspace:FindFirstChild("BaseplateRoad" .. plates)
    if not more then more = plate:Clone() more.Name = "BaseplateRoad" .. plates more.Parent = workspace end
    more.Position = Vector3.new(plate.Position.X, plate.Position.Y, z)
    z -= plate.Size.Z
end
local gone = {}
local all = workspace:FindFirstChild("Biomes")
for _, f in all and all:GetChildren() or {} do
    if not table.find(names, f.Name) then table.insert(gone, f.Name) f:Destroy() end
end
game:GetService("ChangeHistoryService"):SetWaypoint("Make the road")
return "road: " .. #names .. " parts, " .. made .. " new, " .. plates .. " plates of ground. Taken away: " .. (#gone == 0 and "nothing" or table.concat(gone, ", "))
"""

CLEAN = """
for _, name in { "SharedWalls", "SharedGiants", "SceneryImport" } do local m = workspace:FindFirstChild(name) if m then m:Destroy() end end
return "biomes: " .. #workspace.Biomes:GetChildren() .. ", objects: " .. #workspace.Biomes:GetDescendants()
"""


async def main(want):
    data = {k: json.loads((ROOT / f"biomes/{f}.json").read_text()) for k, f in (("biomes", "biomes"), ("layout", "layout"), ("pieces", "roblox/pieces"), ("assets", "roblox_assets"))}
    async with stdio_client(StdioServerParameters(command=STUDIO), errlog=open(os.devnull, "w")) as (r, w):
        async with ClientSession(r, w) as s:
            await s.initialize()
            await s.list_tools()
            studios = json.loads((await s.call_tool("list_roblox_studios", {})).content[0].text)["studios"]
            place = pick(studios, os.environ.get("ROBLOX_STUDIO"))
            print((await s.call_tool("execute_luau", {"code": ROAD.replace("@NAMES@", json.dumps([b["name"] for b in data["biomes"]])), "datamodel_type": "Edit", "studio_id": place["id"]})).content[0].text)

            async def insert(i, name):
                got = (await s.call_tool("insert_asset", {"assetId": data["assets"][i]["assetId"], "assetType": "Model", "assetName": name, "parentPath": "game.Workspace", "studio_id": place["id"]})).content[0].text
                if '"success"' not in got:
                    print(i, got[:300])
                return '"success"' in got

            # The shapes all biomes share. They are taken away again at the end.
            for i, name in (("walls", "SharedWalls"), ("giants", "SharedGiants")):
                if i in data["assets"] and not await insert(i, name):
                    return
            for b in data["biomes"]:
                i = b["id"]
                if want and i not in want:
                    continue
                if not await insert(i, "SceneryImport"):
                    continue
                d = {**b, **data["layout"][i], "props": {k: v for k, v in (data["pieces"][i] | data["pieces"]["walls"] | data["pieces"]["giants"]).items() if k in {p["prop"] for p in (*data["layout"][i]["pieces"], *data["layout"][i]["nature"])}}}
                print((await s.call_tool("execute_luau", {"code": LUA.replace("@DATA@", json.dumps(d)), "datamodel_type": "Edit", "studio_id": place["id"]})).content[0].text)
            print((await s.call_tool("execute_luau", {"code": CLEAN, "datamodel_type": "Edit", "studio_id": place["id"]})).content[0].text)


run(main(sys.argv[1:]))
