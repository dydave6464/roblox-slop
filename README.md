# Roblox Slop (working title)

A Roblox game about wings. Players fly between a space station and five planets, mine minerals, fight the guardian of each planet, and collect, evolve and trade wings. On the way there are plots to show wings on, auras from meditation, crews, events and an ascension that starts the climb again.

## Folders

| Folder | What is in it |
|---|---|
| `src/shared` | Rules, numbers and lists that server and client both use. Most of it is plain Luau without Roblox types |
| `src/server` | The game's services, saving, and the builders that make the world from parts |
| `src/client` | Interface, controls, camera, effects |
| `assets/models` | Our own models (`.blend`, `.fbx`, `.glb`), their sizes, and the asset ids of those that are uploaded |
| `tests` | One `*.spec.luau` for each subject, `helpers` with the fake Roblox world, and tests of the Python tools |
| `tools` | Test run, Studio tools, calculations about the economy; `tools/blender` builds the models |

## Tests

They need [Lune](https://github.com/lune-org/lune) (0.11) and Python 3, not Roblox Studio.

    tools/test.sh                  # everything, several minutes
    tools/test.sh trade shop_ui    # only these specs

A test also fails when an error is left in a background thread of the fake world; see `tests/helpers/left_errors.luau`.

## Into Roblox Studio

The tools talk to an open Studio window through Studio's own MCP server, which must be turned on there. The path to Studio in `tools/studio.py` is the one of a Mac. Each command must say which window it means, else nothing happens:

    STUDIO_FILE=<name>.rbxl python3 -I tools/sync.py             # the scripts of src/
    STUDIO_FILE=<name>.rbxl python3 -I tools/import_models.py    # our own models, by their uploaded ids
    STUDIO_FILE=<name>.rbxl python3 -I tools/import_assets.py    # models from the Creator Store, cleaned
    STUDIO_FILE=<name>.rbxl python3 -I tools/studio.py lua tools/place_settings.luau

`STUDIO_MAIN=1` instead of `STUDIO_FILE` means the published place. Its id is not in the repository: set `STUDIO_PLACE=<id>`, or write it into `tools/place_id.local`, which Git ignores. Save the place in Studio afterwards.

New models are made with `tools/blender` and sent to Roblox with `tools/upload_models.py`. Uploads are permanent.

## What is not included

- **Models from the Creator Store.** They belong to their makers; only their ids are here (`Assets.models` in `src/shared/Assets.luau`). Without them the game builds its own version of each thing from plain parts, so it runs all the same.
- **Products.** The ids of the coin packs and game passes in `src/shared/Monetization.luau` are 0. The game never offers one with the id 0, so nothing can be bought until real ids are filled in.

## Rights

All rights reserved.
