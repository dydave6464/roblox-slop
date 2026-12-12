# First playable version: plan

**Goal:** grab a core on the road, carry it home, plug it into a dock, get a random robot of that rarity, and earn money from it.

**Spec:** `gameplay.md` ("First playable version", "Income per second", "Where cores appear", "Full docks").

**Architecture:** the server owns all game state. `Session` holds the rules and touches no Roblox objects, so it can be tested without playing. `Main` connects the rules to the map. `Hud` only displays what the server publishes as player attributes and prompt attributes.

| File | Studio location | Job |
|---|---|---|
| `src/shared/Config.luau` | ReplicatedStorage.Game.Config | All numbers |
| `src/server/Session.luau` | ServerScriptService.Game.Session | Rules: lands, carrying, docks, money |
| `src/server/Main.server.luau` | ServerScriptService.Game.Main | Cores, prompts, robots, income timer |
| `src/client/Hud.client.luau` | StarterPlayerScripts.Hud | Money, messages, which buttons show |
| `tests/session.spec.luau` | not in the game | Rule tests |
| `tools/studio.py` | - | `test` runs the tests in Studio, `sync` copies `src/` into the place |

**Limits:** no guards, shop, player stealing or saving. No commits until asked.

## Tasks

- [x] 1. Rules: failing tests, then `Config` and `Session`.
- [x] 2. Server: `Main`. Check in Play: land given, cores on the road, grab, plug, income.
- [x] 3. Client: `Hud`. Check in Play: money, messages, only useful buttons show.
- [x] 4. Play the whole loop, read the console, check edge cases (second core, full dock, reset while carrying).
