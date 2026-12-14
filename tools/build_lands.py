"""Gives the six lands their look: a green square with a simple steel robot fence round it. Safe to run again.
The studs on the grass come from tools/build_look.py.

  ~/.local/share/uv/tools/blender-mcp/bin/python tools/build_lands.py

Only normal parts, nothing uploaded. The Floor of every land stays where it is, because saved cores depend on it.
The fence is only to look at: the invisible Wall parts, just as high, are what players jump over."""
import json
import os
import sys

from mcp import ClientSession, StdioServerParameters
from mcp.client.stdio import stdio_client

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from studio import ROOT, STUDIO, pick, run

LUA = """
local L = game:GetService("HttpService"):JSONDecode([==[@DATA@]==])
local HALF, OPEN = L.land_size / 2, L.land_size / 2 - L.front_wall_length
local C = {
    grass = Color3.fromHex("6ccb3a"), steel = Color3.fromHex("9aa8b5"),
    dark = Color3.fromHex("4a5663"), orange = Color3.fromHex("f08a2c"), eye = Color3.fromHex("ffd23d"),
}
local made = 0
for _, land in workspace.Lands:GetChildren() do
    local floor = land.Floor
    local middle = floor.Position + Vector3.yAxis * floor.Size.Y / 2
    -- -Z looks at the entrance, as in the game
    local frame = CFrame.lookAt(middle, middle + Vector3.new(-math.sign(middle.X), 0, 0))
    for _, name in { "Fence", "Grass" } do local old = land:FindFirstChild(name) if old then old:Destroy() end end
    floor.Color, floor.Material = C.grass, Enum.Material.SmoothPlastic
    for _, p in land:GetChildren() do
        if string.match(p.Name, "^Wall") then
            p.Size = Vector3.new(p.Size.X, L.wall_height, p.Size.Z)
            p.Position = Vector3.new(p.Position.X, middle.Y + L.wall_height / 2, p.Position.Z)
            p.Transparency, p.CastShadow = 1, false
        end
    end
    local fence = Instance.new("Folder")
    fence.Name = "Fence"
    local function part(parent, name, color, size, at, material)
        local p = Instance.new("Part") p.Name, p.Size, p.CFrame, p.Color = name, size, frame * at, color
        p.Material, p.Anchored = material or Enum.Material.SmoothPlastic, true
        p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
        p.CanCollide, p.CanTouch, p.CanQuery = false, false, false
        p.Parent = parent made += 1
        return p
    end
    -- A straight piece of fence from a to b (on the ground), with a number of bays
    local function run(a, b, bays)
        local way, long = (b - a).Unit, (b - a).Magnitude
        local function on(d, y) return CFrame.lookAlong(a + way * d + Vector3.yAxis * y, way) end
        for _, y in { 1.3, 3.9 } do part(fence, "Rail", C.steel, Vector3.new(0.8, 0.8, long), on(long / 2, y)) end
        local bay = long / bays
        for i = 1, bays do
            local lean = math.atan2(2.6, bay - 2)
            for _, s in { -1, 1 } do
                part(fence, "Cross", C.steel, Vector3.new(0.5, 0.6, (bay - 2) / math.cos(lean)), on((i - 0.5) * bay, 2.6) * CFrame.Angles(s * lean, 0, 0))
            end
            part(fence, "Bolt", C.orange, Vector3.new(1.1, 1.2, 1.2), on((i - 0.5) * bay, 2.6))
        end
        for i = 0, bays do
            part(fence, "Post", C.dark, Vector3.new(2, 4.6, 2), on(i * bay, 2.3))
            part(fence, "Cap", C.orange, Vector3.new(2.5, 0.5, 2.5), on(i * bay, 4.85))
        end
    end
    local e = HALF - 1
    run(Vector3.new(-e, 0, e), Vector3.new(e, 0, e), 12)
    for _, s in { -1, 1 } do
        run(Vector3.new(s * e, 0, e), Vector3.new(s * e, 0, -e), 12)
        run(Vector3.new(s * e, 0, -e), Vector3.new(s * (OPEN + 2), 0, -e), 4)
        -- The posts of the entrance are small robots
        local g = CFrame.new(s * OPEN, 0, -e)
        part(fence, "Foot", C.dark, Vector3.new(6, 3, 6), g * CFrame.new(0, 1.5, 0))
        part(fence, "Leg", C.steel, Vector3.new(4, 13, 4), g * CFrame.new(0, 9.5, 0))
        part(fence, "Joint", C.orange, Vector3.new(5, 2, 5), g * CFrame.new(0, 9.5, 0))
        part(fence, "Head", C.steel, Vector3.new(7.4, 6, 6.4), g * CFrame.new(0, 19, 0))
        part(fence, "Visor", C.dark, Vector3.new(6, 3, 0.5), g * CFrame.new(0, 19.4, -3.3))
        for _, q in { -1, 1 } do
            part(fence, "Eye", C.eye, Vector3.new(1.5, 1.5, 0.4), g * CFrame.new(q * 1.5, 19.4, -3.5), Enum.Material.Neon)
            part(fence, "Ear", C.orange, Vector3.new(1, 2.6, 2.6), g * CFrame.new(q * 4.1, 19, 0))
        end
        part(fence, "Antenna", C.dark, Vector3.new(0.6, 3, 0.6), g * CFrame.new(0, 23.5, 0))
        part(fence, "Tip", C.orange, Vector3.new(1.5, 1.5, 1.5), g * CFrame.new(0, 25.6, 0))
    end
    fence.Parent = land
end
game:GetService("ChangeHistoryService"):SetWaypoint("Build the fences of the lands")
return "lands: " .. #workspace.Lands:GetChildren() .. ", parts: " .. made
"""


async def main():
    layout = json.loads((ROOT / "map/land_layout.json").read_text())
    async with stdio_client(StdioServerParameters(command=STUDIO), errlog=open(os.devnull, "w")) as (r, w):
        async with ClientSession(r, w) as s:
            await s.initialize()
            await s.list_tools()
            studios = json.loads((await s.call_tool("list_roblox_studios", {})).content[0].text)["studios"]
            place = pick(studios, os.environ.get("ROBLOX_STUDIO"))
            print((await s.call_tool("execute_luau", {"code": LUA.replace("@DATA@", json.dumps(layout)), "datamodel_type": "Edit", "studio_id": place["id"]})).content[0].text)


run(main())
