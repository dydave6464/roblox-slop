"""Runs the rule tests in Roblox Studio, or copies src/ into the open place.

  ~/.local/share/uv/tools/blender-mcp/bin/python tools/studio.py {test|sync}

Needs Studio open in Edit mode with its MCP server on. With two Studio windows open,
set ROBLOX_STUDIO to the id of the one to use (see CLAUDE.md)."""
import asyncio
import json
import os
import pathlib
import sys

from mcp import ClientSession, StdioServerParameters
from mcp.client.stdio import stdio_client

ROOT = pathlib.Path(__file__).resolve().parents[1]
PLACE = 99347022143294
STUDIO = "/Applications/RobloxStudio.app/Contents/MacOS/StudioMCP"
# file -> (service path, folder, name, class)
FILES = {
    "src/shared/Config.luau": ('game:GetService("ReplicatedStorage")', "Game", "Config", "ModuleScript"),
    "src/shared/Motion.luau": ('game:GetService("ReplicatedStorage")', "Game", "Motion", "ModuleScript"),
    "src/shared/Roam.luau": ('game:GetService("ReplicatedStorage")', "Game", "Roam", "ModuleScript"),
    "src/shared/EventClock.luau": ('game:GetService("ReplicatedStorage")', "Game", "EventClock", "ModuleScript"),
    "src/shared/DayClock.luau": ('game:GetService("ReplicatedStorage")', "Game", "DayClock", "ModuleScript"),
    "src/client/NightView.client.luau": ('game:GetService("StarterPlayer").StarterPlayerScripts', None, "NightView", "LocalScript"),
    "src/shared/Traits.luau": ('game:GetService("ReplicatedStorage")', "Game", "Traits", "ModuleScript"),
    "src/server/Events.luau": ('game:GetService("ServerScriptService")', "Game", "Events", "ModuleScript"),
    "src/shared/EventPieces.luau": ('game:GetService("ReplicatedStorage")', "Game", "EventPieces", "ModuleScript"),
    "src/shared/MutationSpots.luau": ('game:GetService("ReplicatedStorage")', "Game", "MutationSpots", "ModuleScript"),
    "src/shared/Skins.luau": ('game:GetService("ReplicatedStorage")', "Game", "Skins", "ModuleScript"),
    "src/client/RobotLooks.client.luau": ('game:GetService("StarterPlayer").StarterPlayerScripts', None, "RobotLooks", "LocalScript"),
    "src/shared/TraitLooks.luau": ('game:GetService("ReplicatedStorage")', "Game", "TraitLooks", "ModuleScript"),
    "src/client/EventView.client.luau": ('game:GetService("StarterPlayer").StarterPlayerScripts', None, "EventView", "LocalScript"),
    "src/client/RobotRoam.client.luau": ('game:GetService("StarterPlayer").StarterPlayerScripts', None, "RobotRoam", "LocalScript"),
    "src/client/RobotMenu.client.luau": ('game:GetService("StarterPlayer").StarterPlayerScripts', None, "RobotMenu", "LocalScript"),
    "src/shared/Hatch.luau": ('game:GetService("ReplicatedStorage")', "Game", "Hatch", "ModuleScript"),
    "src/client/HatchShow.client.luau": ('game:GetService("StarterPlayer").StarterPlayerScripts', None, "HatchShow", "LocalScript"),
    "src/client/Hatching.client.luau": ('game:GetService("StarterPlayer").StarterPlayerScripts', None, "Hatching", "LocalScript"),
    "src/shared/Sizes.luau": ('game:GetService("ReplicatedStorage")', "Game", "Sizes", "ModuleScript"),
    "src/shared/Aura.luau": ('game:GetService("ReplicatedStorage")', "Game", "Aura", "ModuleScript"),
    "src/shared/Ui.luau": ('game:GetService("ReplicatedStorage")', "Game", "Ui", "ModuleScript"),
    "src/shared/SleepPoses.luau": ('game:GetService("ReplicatedStorage")', "Game", "SleepPoses", "ModuleScript"),
    "src/shared/Eggs.luau": ('game:GetService("ReplicatedStorage")', "Game", "Eggs", "ModuleScript"),
    "src/server/Guard.luau": ('game:GetService("ServerScriptService")', "Game", "Guard", "ModuleScript"),
    "src/shared/Places.luau": ('game:GetService("ReplicatedStorage")', "Game", "Places", "ModuleScript"),
    "src/client/BiomeName.client.luau": ('game:GetService("StarterPlayer").StarterPlayerScripts', None, "BiomeName", "LocalScript"),
    "src/shared/Short.luau": ('game:GetService("ReplicatedStorage")', "Game", "Short", "ModuleScript"),
    "src/shared/CoreEffects.luau": ('game:GetService("ReplicatedStorage")', "Game", "CoreEffects", "ModuleScript"),
    "src/client/CoreEffects.client.luau": ('game:GetService("StarterPlayer").StarterPlayerScripts', None, "CoreEffects", "LocalScript"),
    "src/client/RobotMotion.client.luau": ('game:GetService("StarterPlayer").StarterPlayerScripts', None, "RobotMotion", "LocalScript"),
    "src/server/Session.luau": ('game:GetService("ServerScriptService")', "Game", "Session", "ModuleScript"),
    "src/server/CoreSlots.luau": ('game:GetService("ServerScriptService")', "Game", "CoreSlots", "ModuleScript"),
    "src/server/Store.luau": ('game:GetService("ServerScriptService")', "Game", "Store", "ModuleScript"),
    "src/server/Admin.luau": ('game:GetService("ServerScriptService")', "Game", "Admin", "ModuleScript"),
    "src/client/AdminPanel.client.luau": ('game:GetService("StarterPlayer").StarterPlayerScripts', None, "AdminPanel", "LocalScript"),
    "src/server/Main.server.luau": ('game:GetService("ServerScriptService")', "Game", "Main", "Script"),
    "src/client/Hud.client.luau": ('game:GetService("StarterPlayer").StarterPlayerScripts', None, "Hud", "LocalScript"),
}


def pick(studios, wanted):
    """The Studio to work in: the one named by its id, or else the only one with the real place."""
    found = [x for x in studios if (x["id"] == wanted if wanted else x.get("placeId") == PLACE)]
    seen = "".join(f"\n  {x['id']}  {x['name']}  {x['mode']}" for x in studios) or " none"
    if not found:
        raise SystemExit(f"That Studio or place is not open. Open now:{seen}")
    if len(found) > 1:
        raise SystemExit(f"The place is open in more than one Studio. Set ROBLOX_STUDIO to an id:{seen}")
    if found[0]["mode"] != "Edit":
        raise SystemExit("Stop Play in Studio first.")
    return found[0]


def run(work):
    """Runs async work, and shows only the message when it stopped on purpose."""
    stopped = None
    try:
        return asyncio.run(work)
    except* SystemExit as group:
        while isinstance(group, BaseExceptionGroup):
            group = group.exceptions[0]
        stopped = str(group)
    sys.exit(stopped)


def quote(text):
    n = 1
    while "]" + "=" * n + "]" in text:
        n += 1
    return f"[{'=' * n}[\n{text}]{'=' * n}]"


def test_code():
    out = ["local function load(n, src) local m = Instance.new('ModuleScript') m.Name = n m.Source = src m.Parent = game:GetService('ServerStorage') local ok, r = pcall(require, m) m:Destroy() if not ok then error(n .. ' did not load: ' .. tostring(r), 0) end return r end"]
    for name, path in (("Config", "src/shared/Config.luau"), ("Skins", "src/shared/Skins.luau"), ("SkinsSpec", "tests/skins.spec.luau"), ("Session", "src/server/Session.luau"), ("SessionSpec", "tests/session.spec.luau"), ("Store", "src/server/Store.luau"), ("SaveSpec", "tests/save.spec.luau"), ("Motion", "src/shared/Motion.luau"), ("MotionSpec", "tests/motion.spec.luau"), ("CoreEffects", "src/shared/CoreEffects.luau"), ("CoreFxSpec", "tests/corefx.spec.luau"), ("LevelsSpec", "tests/levels.spec.luau"), ("SpacesSpec", "tests/spaces.spec.luau"), ("Roam", "src/shared/Roam.luau"), ("RoamSpec", "tests/roam.spec.luau"), ("EventClock", "src/shared/EventClock.luau"), ("Traits", "src/shared/Traits.luau"), ("Events", "src/server/Events.luau"), ("TraitLooks", "src/shared/TraitLooks.luau"), ("EventsSpec", "tests/events.spec.luau"), ("Admin", "src/server/Admin.luau"), ("AdminSpec", "tests/admin.spec.luau"), ("CoreSlots", "src/server/CoreSlots.luau"), ("RunsSpec", "tests/runs.spec.luau"), ("Hatch", "src/shared/Hatch.luau"), ("HatchSpec", "tests/hatch.spec.luau"), ("Sizes", "src/shared/Sizes.luau"), ("Aura", "src/shared/Aura.luau"), ("AuraSpec", "tests/aura.spec.luau"), ("Ui", "src/shared/Ui.luau"), ("UiSpec", "tests/ui.spec.luau"), ("Short", "src/shared/Short.luau"), ("MoneySpec", "tests/money.spec.luau"), ("Places", "src/shared/Places.luau"), ("PlacesSpec", "tests/places.spec.luau"), ("Eggs", "src/shared/Eggs.luau"), ("EggsSpec", "tests/eggs.spec.luau"), ("Guard", "src/server/Guard.luau"), ("SleepPoses", "src/shared/SleepPoses.luau"), ("GuardSpec", "tests/guard.spec.luau"), ("DayClock", "src/shared/DayClock.luau"), ("DayClockSpec", "tests/dayclock.spec.luau")):
        f = ROOT / path
        out.append(f"local {name} = load('{name}', {quote(f.read_text() if f.exists() else 'return {}')})")
    # The rule tests use fixed numbers, so a new price doesn't break them. tests/money.spec.luau checks the real ones.
    out.append("""local FIXED = setmetatable({
    StartSpaces = 5, SpacePrices = { 500, 2500, 10000, 50000, 250000, 1000000, 5000000 },
    Income = { scrap = 1, ["wind-up"] = 3, battery = 10, turbo = 30, laser = 100, fusion = 400, starcore = 2000 },
    SpeedPrices = { 25, 40, 64, 100, 160, 260, 420, 670, 1100, 1700, 2700, 4400, 7000, 11000, 18000,
        50000, 110000, 240000, 530000, 1200000, 2500000, 5600000, 12000000, 27000000, 60000000, 130000000, 280000000, 620000000, 1400000000, 3000000000 },
}, { __index = Config })
local lines, failed = {}, 0
for _, spec in { SessionSpec, SaveSpec, MotionSpec, CoreFxSpec, LevelsSpec, SpacesSpec, RoamSpec, EventsSpec, AdminSpec, HatchSpec } do
    for _, t in spec(FIXED, Session, Guard, Store, Motion, CoreEffects, Roam, EventClock, Traits, Admin, Events, TraitLooks, Hatch, SleepPoses) do
        local ok, e = pcall(t[2])
        if not ok then failed += 1 end
        table.insert(lines, (ok and 'ok    ' or 'FAIL  ') .. t[1] .. (ok and '' or '  -- ' .. tostring(e)))
    end
end
for _, t in RunsSpec(Config, Eggs, CoreSlots) do
    local ok, e = pcall(t[2])
    if not ok then failed += 1 end
    table.insert(lines, (ok and 'ok    ' or 'FAIL  ') .. t[1] .. (ok and '' or '  -- ' .. tostring(e)))
end
for _, t in AuraSpec(Config, Sizes, Aura) do
    local ok, e = pcall(t[2])
    if not ok then failed += 1 end
    table.insert(lines, (ok and 'ok    ' or 'FAIL  ') .. t[1] .. (ok and '' or '  -- ' .. tostring(e)))
end
for _, t in MoneySpec(Config, Session, Short) do
    local ok, e = pcall(t[2])
    if not ok then failed += 1 end
    table.insert(lines, (ok and 'ok    ' or 'FAIL  ') .. t[1] .. (ok and '' or '  -- ' .. tostring(e)))
end
for _, t in UiSpec(Config, Ui, Short) do
    local ok, e = pcall(t[2])
    if not ok then failed += 1 end
    table.insert(lines, (ok and 'ok    ' or 'FAIL  ') .. t[1] .. (ok and '' or '  -- ' .. tostring(e)))
end
for _, t in PlacesSpec(Config, Places) do
    local ok, e = pcall(t[2])
    if not ok then failed += 1 end
    table.insert(lines, (ok and 'ok    ' or 'FAIL  ') .. t[1] .. (ok and '' or '  -- ' .. tostring(e)))
end
for _, t in SkinsSpec(Skins) do
    local ok, e = pcall(t[2])
    if not ok then failed += 1 end
    table.insert(lines, (ok and 'ok    ' or 'FAIL  ') .. t[1] .. (ok and '' or '  -- ' .. tostring(e)))
end
for _, t in EggsSpec(Config, Eggs) do
    local ok, e = pcall(t[2])
    if not ok then failed += 1 end
    table.insert(lines, (ok and 'ok    ' or 'FAIL  ') .. t[1] .. (ok and '' or '  -- ' .. tostring(e)))
end
for _, t in GuardSpec(Config, Guard, Eggs) do
    local ok, e = pcall(t[2])
    if not ok then failed += 1 end
    table.insert(lines, (ok and 'ok    ' or 'FAIL  ') .. t[1] .. (ok and '' or '  -- ' .. tostring(e)))
end
for _, t in DayClockSpec(Config, DayClock, EventClock) do
    local ok, e = pcall(t[2])
    if not ok then failed += 1 end
    table.insert(lines, (ok and 'ok    ' or 'FAIL  ') .. t[1] .. (ok and '' or '  -- ' .. tostring(e)))
end
table.insert(lines, #lines .. ' tests, ' .. failed .. ' failed')
return table.concat(lines, '\\n')""")
    return "\n".join(out)


def sync_code():
    out = ["local made = {}"]
    for path, (service, folder, name, cls) in FILES.items():
        f = ROOT / path
        if not f.exists():
            continue
        parent = service
        out.append("do")
        if folder:
            out.append(f"local p = {service} local f = p:FindFirstChild('{folder}') or Instance.new('Folder') f.Name = '{folder}' f.Parent = p")
            parent = "f"
        out.append(f"local s = {parent}:FindFirstChild('{name}') or Instance.new('{cls}') s.Name = '{name}' s.Source = {quote(f.read_text())} s.Parent = {parent} table.insert(made, s:GetFullName()) end")
    out.append("game:GetService('ChangeHistoryService'):SetWaypoint('Sync scripts') return table.concat(made, '\\n')")
    return "\n".join(out)


async def main(what):
    code = {"test": test_code, "sync": sync_code}[what]()
    async with stdio_client(StdioServerParameters(command=STUDIO), errlog=open(os.devnull, "w")) as (r, w):
        async with ClientSession(r, w) as s:
            await s.initialize()
            await s.list_tools()
            studios = json.loads((await s.call_tool("list_roblox_studios", {})).content[0].text)["studios"]
            place = pick(studios, os.environ.get("ROBLOX_STUDIO"))
            text = (await s.call_tool("execute_luau", {"code": code, "datamodel_type": "Edit", "studio_id": place["id"]})).content[0].text
            print(text)
            return what == "sync" or ", 0 failed" in text


if __name__ == "__main__":
    if len(sys.argv) != 2 or sys.argv[1] not in ("test", "sync"):
        sys.exit(__doc__)
    sys.exit(0 if run(main(sys.argv[1])) else 1)
