"""The bright look of the whole game: light, sky, colours and studs on the ground. Safe to run again.

  ~/.local/share/uv/tools/blender-mcp/bin/python tools/build_look.py

Run it again after tools/build_biomes.py or tools/build_lands.py, because new ground has no studs yet.
The studs are a free picture from the Roblox store (asset 6927295857, its picture is 6927295847)."""
import json
import os
import sys

from mcp import ClientSession, StdioServerParameters
from mcp.client.stdio import stdio_client

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from studio import ROOT, STUDIO, pick, run

LUA = """
local D = game:GetService("HttpService"):JSONDecode([==[@DATA@]==])
local L, rgb = game.Lighting, Color3.fromRGB
-- Light. HatchShow changes ClockTime and Brightness for a moment and puts back what it found.
L.Brightness, L.ExposureCompensation, L.ClockTime = 2.2, 0.05, 13.6
L.Ambient, L.OutdoorAmbient, L.ColorShift_Top = rgb(165, 165, 172), rgb(175, 175, 182), rgb(20, 16, 6)
L.EnvironmentDiffuseScale, L.EnvironmentSpecularScale = 0.6, 0.2
local function have(class, name, parent)
    local found = parent:FindFirstChild(name) or Instance.new(class)
    found.Name, found.Parent = name, parent
    return found
end
local air = have("Atmosphere", "Atmosphere", L)
air.Density, air.Offset, air.Color, air.Decay, air.Glare, air.Haze = 0.22, 0, rgb(190, 225, 255), rgb(120, 180, 240), 0, 0
local colours = have("ColorCorrectionEffect", "Look", L)
colours.Saturation, colours.Contrast, colours.Brightness = 0.15, 0.08, 0
local clouds = have("Clouds", "Clouds", workspace.Terrain)
clouds.Cover, clouds.Density, clouds.Color = 0.55, 0.35, Color3.new(1, 1, 1)

-- Studs on everything players walk on
local count = 0
local function studs(part)
    local t = part:FindFirstChild("Studs") or Instance.new("Texture")
    t.Name, t.Texture, t.Face = "Studs", "rbxassetid://6927295847", Enum.NormalId.Top
    t.StudsPerTileU, t.StudsPerTileV, t.Transparency = 8, 8, 0
    t.Parent = part
    count += 1
end
local HOME = Color3.fromHex("4fc236")
for _, p in workspace:GetChildren() do
    if p:IsA("BasePart") and string.match(p.Name, "^Baseplate") then p.Color = HOME studs(p) end
end
for _, p in workspace.Road:GetChildren() do
    if p.Name == "Base" then p.Color = HOME elseif D[p.Name] then p.Color = Color3.fromHex(D[p.Name].road) end
    studs(p)
end
for _, land in workspace.Lands:GetChildren() do studs(land.Floor) end
for _, biome in workspace.Biomes:GetChildren() do
    for _, p in biome:GetChildren() do
        if p.Name == "Ground" then p.Color = Color3.fromHex(D[biome.Name].ground) studs(p) end
    end
end
game:GetService("ChangeHistoryService"):SetWaypoint("Bright look")
return "studs on " .. count .. " parts"
"""


async def main():
    colours = {b["name"]: {k: b[k].lstrip("*") for k in ("road", "ground")} for b in json.loads((ROOT / "biomes/biomes.json").read_text())}
    async with stdio_client(StdioServerParameters(command=STUDIO), errlog=open(os.devnull, "w")) as (r, w):
        async with ClientSession(r, w) as s:
            await s.initialize()
            await s.list_tools()
            studios = json.loads((await s.call_tool("list_roblox_studios", {})).content[0].text)["studios"]
            place = pick(studios, os.environ.get("ROBLOX_STUDIO"))
            print((await s.call_tool("execute_luau", {"code": LUA.replace("@DATA@", json.dumps(colours)), "datamodel_type": "Edit", "studio_id": place["id"]})).content[0].text)


run(main())
