"""Builds the displays of all event cores and all event robots, left of the spawn. Safe to run again.

  ~/.local/share/uv/tools/blender-mcp/bin/python tools/build_event_display.py

5 rows, one per event, with tiers 1 to 4 from left to right. They are only to look at: they have no
button. CoreEffects (client) gives them their shape and event piece, as on the road. The second floor
shows what each event and tier does to a robot, and on the right the event's own robot."""
import json
import os
import sys

from mcp import ClientSession, StdioServerParameters
from mcp.client.stdio import stdio_client

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from studio import STUDIO, pick, run

LUA = """
local CollectionService = game:GetService("CollectionService")
local Config = require(game:GetService("ReplicatedStorage").Game.Config:Clone())
local Traits = require(game:GetService("ReplicatedStorage").Game.Traits:Clone())
local old = workspace:FindFirstChild("EventCoreDisplay")
if old then old:Destroy() end
local display = Instance.new("Model")
display.Name = "EventCoreDisplay"
local MIDDLE, WIDE, DEEP = Vector3.new(-175, 0.6, 525), 150, 146
local floor = Instance.new("Part")
floor.Name, floor.Size, floor.Position = "Floor", Vector3.new(WIDE, 1.2, DEEP), MIDDLE
floor.Color, floor.Material, floor.Anchored = Color3.fromRGB(225, 228, 235), Enum.Material.SmoothPlastic, true
floor.Parent = display
display:SetAttribute("Entrance", MIDDLE + Vector3.new(WIDE / 2 + 6, 5, DEEP / 2 - 12)) -- beside the floor, on the side of the spawn
-- event, the biome whose shape its row shows, the rarity whose colours it shows
local rows = { { "storm", "Forest", "turbo" }, { "freeze", "Lake", "wind-up" }, { "dark", "Swamp", "battery" }, { "gold", "Jungle", "laser" }, { "meteor", "Coral", "fusion" } }
local models = {}
for _, model in workspace.CoreDisplay:GetChildren() do
    if model:IsA("Model") then models[model:GetAttribute("Rarity")] = model end
end
local count = 0
for i, row in rows do
    local event = Config.Traits[row[1]]
    for tier = 1, #Config.Tiers do
        local core = models[row[3]]:Clone()
        CollectionService:RemoveTag(core, "Core")
        core.Name = row[1] .. tier
        core:ScaleTo(core:GetScale() * Config.Tiers[tier].size)
        core:PivotTo(CFrame.new(MIDDLE + Vector3.new((tier - 2.5) * 35, 3, (i - 3) * -27)))
        core:SetAttribute("Trait", row[1] .. tier)
        core:SetAttribute("Biome", row[2])
        for _, label in core.NameTag:GetChildren() do
            if label:IsA("TextLabel") then
                label.Text = if label.Position.Y.Scale < 0.25 then event[tier][1] else event.title .. ", tier " .. tier
            end
        end
        core.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
        CollectionService:AddTag(core, "Core")
        core.Parent = display
        count += 1
    end
end
display.Parent = workspace

local old2 = workspace:FindFirstChild("EventRobotDisplay")
if old2 then old2:Destroy() end
local show = Instance.new("Model")
show.Name = "EventRobotDisplay"
local MID = Vector3.new(-352, 0.6, 508)
local ground = floor:Clone()
ground.Size, ground.Position, ground.Parent = Vector3.new(196, 1.2, 180), MID, show
show:SetAttribute("Entrance", MID + Vector3.new(104, 5, 60))
local shown = { storm = "springhopper", freeze = "snipsnap", dark = "bobbert", gold = "kettlebop", meteor = "prickleplug" }
local robotsById = {}
for _, model in workspace.RobotDisplay:GetChildren() do
    if model:IsA("Model") then robotsById[model:GetAttribute("RobotId")] = model end
end
-- The size robots have in the game (Main does the same when it starts)
local Sizes = require(game:GetService("ReplicatedStorage").Game.Sizes:Clone())
local lengths, byRarity = {}, {}
local function lengthOf(model)
    local _, box = model:GetBoundingBox()
    return math.max(box.X, box.Y, box.Z)
end
for id, model in robotsById do
    local rarity = model:GetAttribute("Rarity")
    byRarity[rarity] = byRarity[rarity] or {}
    byRarity[rarity][id] = lengthOf(model)
end
for rarity, own in byRarity do
    for id, length in Sizes.lengths(Config.RobotLengths[rarity], own) do lengths[id] = length end
end
local middle = (Config.RobotLengths.battery[1] + Config.RobotLengths.battery[2]) / 2 -- an event's own robot, as from a Battery core
local function bigger(robot, times)
    robot:ScaleTo(robot:GetScale() * times)
    robot:SetAttribute("Scale", robot:GetAttribute("Scale") * times)
    robot.NameTag.StudsOffsetWorldSpace *= times
end
for i, row in rows do
    local event = Config.Traits[row[1]]
    for tier = 1, #Config.Tiers + 1 do
        local own = tier > #Config.Tiers
        local robot = (if own then game:GetService("ServerStorage").EventRobots[event.robot] else robotsById[shown[row[1]]]):Clone()
        CollectionService:RemoveTag(robot, "Robot")
        robot.Name = row[1] .. tier
        local at = MID + Vector3.new((tier - 3) * 38, 0.6, (i - 3) * -35)
        local home = CFrame.lookAt(at, at + Vector3.zAxis)
        bigger(robot, (if own then middle else lengths[shown[row[1]]]) / lengthOf(robot))
        local _, box = robot:GetBoundingBox()
        local trait = row[1] .. math.min(tier, 4)
        local times = Traits.growth(Config, trait, box.Y)
        bigger(robot, times)
        robot.NameTag.StudsOffsetWorldSpace *= (if tier > 2 then 1.25 else 1.1)
        robot:PivotTo(home)
        robot:SetAttribute("Home", home)
        robot:SetAttribute("Trait", row[1] .. math.min(tier, 4))
        for _, label in robot.NameTag:GetChildren() do
            if label:IsA("TextLabel") then
                if label.Position.Y.Scale >= 0.25 then
                    label.Text = if own then event.title .. " only" else event.title .. ", tier " .. tier
                elseif not own then
                    label.Text = event[tier][1] .. " " .. label.Text
                end
            end
        end
        robot.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
        CollectionService:AddTag(robot, "Robot")
        robot.Parent = show
    end
end
show.Parent = workspace
game:GetService("ChangeHistoryService"):SetWaypoint("Build the display of event cores")
return "ok " .. count .. " event cores and 25 event robots"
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
