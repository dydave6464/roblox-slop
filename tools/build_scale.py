"""Makes the shape of one dragon scale (a flat hexagon) in the open place: ReplicatedStorage.AuraScale.
Cut from three bars in Studio itself, so nothing is uploaded. RobotLooks copies it. Safe to run again.

  ~/.local/share/uv/tools/blender-mcp/bin/python tools/build_scale.py"""
import json
import os
import sys

from mcp import ClientSession, StdioServerParameters
from mcp.client.stdio import stdio_client

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from studio import STUDIO, pick, run

LUA = """
local RS = game:GetService("ReplicatedStorage")
local function bar(angle)
    local p = Instance.new("Part")
    p.Size, p.CFrame, p.Anchored, p.Parent = Vector3.new(1.7321, 0.2, 4), CFrame.Angles(0, math.rad(angle), 0), true, workspace
    return p
end
local shape = bar(0)
for _, angle in { 60, 120 } do -- one after the other: a list would be joined first
    local other = bar(angle)
    local cut = shape:IntersectAsync({ other }, Enum.CollisionFidelity.Box, Enum.RenderFidelity.Performance)
    shape:Destroy() other:Destroy()
    cut.Parent = workspace
    shape = cut
end
local old = RS:FindFirstChild("AuraScale")
if old then old:Destroy() end
shape.Name, shape.UsePartColor, shape.Material, shape.CastShadow = "AuraScale", true, Enum.Material.Neon, false
shape.Anchored, shape.CanCollide, shape.CanTouch, shape.CanQuery = true, false, false, false
shape.CFrame, shape.Parent = CFrame.identity, RS
return "AuraScale " .. tostring(shape.Size) .. ", " .. shape.TriangleCount .. " triangles"
"""


async def main():
    async with stdio_client(StdioServerParameters(command=STUDIO), errlog=open(os.devnull, "w")) as (r, w):
        async with ClientSession(r, w) as s:
            await s.initialize()
            await s.list_tools()
            studio = pick(json.loads((await s.call_tool("list_roblox_studios", {})).content[0].text)["studios"], os.environ.get("ROBLOX_STUDIO"))["id"]
            print((await s.call_tool("execute_luau", {"studio_id": studio, "code": LUA, "datamodel_type": "Edit"})).content[0].text)


if __name__ == "__main__":
    run(main())
