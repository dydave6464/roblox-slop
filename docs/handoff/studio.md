# Studio, tools and Git: syncing, testing, uploading, the admin panel, saving, known traps

Moved out of `HANDOFF.md` on 2026-12-14. START HERE in `HANDOFF.md` wins when something here says something else.

## How things work

- **Scripts:** `src/` is the source. `tools/studio.py sync` copies it into the open
  place, `tools/studio.py test` runs `tests/`. Run both with
  `~/.local/share/uv/tools/blender-mcp/bin/python -I`.
- **Biomes:** `biomes/build/layout.py`, then `biomes/build/build.py` (pictures) and
  `biomes/build/export_roblox.py` (files for Roblox). `tools/build_biomes.py` builds
  them in the open place and is safe to run again.
- **Robots:** shapes in `robots/build/designs.py`, moving parts and movements in
  `robots/build/motion.py`. Rebuild:
  `blender -b --factory-startup --python robots/build/build.py -- [ids]`.
- **Robots in the game:** after a change to a robot, run `robots/build/export_roblox.py -- <ids>`,
  upload `robots/roblox/<id>.glb` once (permanent, so ask first), then
  `tools/build_robots.py <ids>`. A change to the movement only needs the export and
  `build_robots.py`, not an upload. `src/client/RobotMotion.client.luau` plays it, using
  `src/shared/Motion.luau`.

- **Uploads** are permanent. Every `roblox_assets.json` lists what is already
  uploaded; never upload those again.
- **Live page:** `python3 -B dashboard/serve.py`.
- **Auto-compact:** `.claude/settings.local.json` compacts at about 85% full. Just
  before that, `tools/handoff_stamp.py` writes the list of changed files to
  `docs/handoff/changed-files.md`.
- **Idle chat:** 55 minutes after the last answer without a new message, `tools/handoff_idle.py`
  wakes the chat once to save its progress (hooks in `.claude/settings.local.json`).

## Good to know

- Roblox only shows buttons that are on screen. Automated tests must point the
  camera at a core or dock first, or the key press does nothing.
- Models from `insert_asset` are packages that undo edits: copy the parts into plain
  models instead.
- Roaming and the movements share a robot: the attribute `Home` (a CFrame: feet, looking at -Z)
  says where it stands, `Moving` = false makes it rest. Don't `PivotTo` a robot on the client.
- Playing the Studio test as a new player: Admin panel, "Start over". Automated playtests change
  the user's Studio save, so put their robots and money back afterwards.
- Every movement must be in the robot's one clip, and loading `robots/build/motion.py` under
  another name breaks it, because `motion_events.py` imports it as `motion`.
- In zsh, `$IDS` is passed as one word. Use `xargs` or an array for lists of ids.
- Screenshots right after moving the camera miss lights and particles. Hold the camera
  still for a few seconds first.
- The Studio-only test save was set back to speed 16 on the user's request. It can be reset in
  the admin panel.
- **Git:** the first version is on `main`; work goes on feature branches. The repository
  is public, so commit with the GitHub no-reply address, not the private email. Still not
  committed: the two `.blend` files (they contain a local folder path).

## Testing and publishing

**Testing in Studio:** tell the user before pressing Play, they can't see it. Copy their Studio save
first. To put it back: in Play on the server, `UpdateAsync` with `{ data, time }` without `server`; the
game then refuses to overwrite it when Play stops. Writing from Edit mode gives a 403.

- **Before publishing:** take the robot display by the spawn away. The game copies the
  robots from `workspace.RobotDisplay`, so first move them to hidden storage and change
  `Main`, `tools/build_robots.py` and the admin panel's list.

**Admin panel (2026-12-13):** the Admin button or the P key. Only the owner of the game, or
anyone in Studio; the server checks every request. Your speed, money, spaces, robots at any
level on the land or in the team, a core, guard speed, teleport, start over. The numbers are
changed in `src/server/Admin.luau` (tested), the world in `adminWorld` in `Main`. **To add a
button:** a function in `adminWorld` that returns the message, and a `section()` with
`buttons()` in `src/client/AdminPanel.client.luau`. It changes the real save of the owner.

- **One Studio window only.** The chats take turns (see `CLAUDE.md`).
- **Admin panel** for testing, only for the owner.
- **Saving the project to Git** was asked in another chat, which commits for everyone. It uses
  the GitHub no-reply address.
