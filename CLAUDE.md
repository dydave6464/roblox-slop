# Roblox game project

Repository: https://github.com/dydave6464/roblox-slop (**public**, default branch `main`).

## How to work: Superpowers skills

Use the Superpowers skills for all development here:

| Stage | Skill |
|---|---|
| New feature or behaviour change | `brainstorming`, before any code |
| Multi-step work | `writing-plans`, then `executing-plans` or `subagent-driven-development` |
| Isolated feature work | `using-git-worktrees` |
| Writing code | `test-driven-development` |
| Bugs and unexpected behaviour | `systematic-debugging`, before proposing fixes |
| Before saying something works | `verification-before-completion` |
| Before merging | `requesting-code-review`, then `finishing-a-development-branch` |

## Tools

- **Roblox Studio:** MCP server `Roblox_Studio`. Needs Studio open with
  Assistant > ... > Manage MCP Servers > Enable Studio as MCP server turned on.
- **Blender:** MCP server `blender`. Needs Blender open.
- If either has no tools, say so and help fix the connection. Don't pretend a
  change was made or tested.

## One Studio window

The user wants **one** Roblox Studio, with the real place open. Never open a second one:
two windows of the same place can overwrite each other.

- **Chats take turns.** Before building, syncing or pressing Play, message the other chats
  and wait until it is free. Tell them when you are done.
- Never press Play or Stop while another chat is using Studio.
- Look up the Studio id again after Studio restarts (`list_roblox_studios`).
- Only the user saves to Roblox or publishes.

## Blender: one chat at a time, at most 4 renders

Decided by the user on 2026-12-13: **only one chat uses Blender at a time, and that chat runs at most 4 Blender
processes at once.** This counts everything that runs Blender: renders, checks, exports and the open window (MCP server `blender`).

- **Before starting,** message the other chats and wait until the chat that has Blender says it is done. Also count what
  runs: `pgrep -f "Blender.*(-b|--background)" | wc -l`. No answer is not a yes.
- **Check the Mac's memory** first: `sysctl -n kern.memorystatus_vm_pressure_level`. 1 is fine, 2 is busy (4 renders
  still work, measured on 2026-12-13), 4 is critical: then run one at a time.
- Start renders with `nice -n 19`, so the user's own programs go first.
- **Tell the other chats when you start and when you are done.** Meanwhile they do work that doesn't need Blender.
- If the user says the PC lags, go back to one process at a time right away.

## Every major change: think of the whole game

The user wants this done automatically, without being asked. When something new is added or
changed in a big way, go through this list **before** calling the design finished. Say for each
row that applies what you will make, or why it isn't needed.

| New or changed | Also needs |
|---|---|
| **Biome or world** | Its own **core design**, which existing robots are found there (new robots only if the user asks for them), an **event core design** for every event in that biome, scenery, sounds, a place in the road order, how fast its robots chase, its cores in `Config.Biomes`, the gate |
| **Event** | Its own core design **in every biome**, 4 tiers with their own movement, its own robot, a button in the admin panel, its line on screen |
| **Core or rarity** | Robots for it (at least 2), income and power, its look in every event, where it is found, a size that fits beside the guard |
| **Robot** | Movement, size for its rarity, guards at least 50% taller, room on a land, its look with every event trait, the admin panel's list |
| **Guard** | Movement asleep, chasing, fighting and beaten, power and speed, the gap to the biomes before and after it |
| **Upgrade, price, reward** | "Money and balance" below |

For all of them:
- **Existing things:** what must change to fit, not only what is new. Old saves must still work.
- **Other systems:** events, roaming, team fights, saving, admin panel, messages on screen, tests.
- **Players:** new and rich ones, alone and with 6, on a phone; frame rate.
- **Looks:** an event shows only on its own cores. Normal cores don't glow, and there are no
  glowing walls or other effects around them (decided by the user on 2026-12-13). Biomes
  look natural, not neon: in the side walls only lava, crystals, moss and such glow,
  never the wall itself, and nothing in the scenery of worlds 1 and 2.
- **Uploads:** count the new models, show pictures, and wait for the user's yes.
- **Notes:** `gameplay.md`, `docs/roadmap.md`, `HANDOFF.md` and its topic file. Tell the other chats it touches.

If it is more than one piece of work, propose an order and start with the part players see first.

## Showing designs, and cleaning up after a choice

When the user must choose a look, show about 5 designs, moving, in the browser, and say which one
you would pick and why. Only show what Roblox can really do. Nothing goes into the game first.

**As soon as the user has chosen, delete what was only made for choosing,** without being asked again:

- The comparison page: the folder `preview/` with its pictures and films, and the online page
  (claude.ai artifact), if there is one.
- Scripts that only made those pictures, and the designs that were not chosen.
- Temporary renders, and test models or displays in Studio that were only for choosing.

**Keep** what the game or a later change needs: the shapes, movements and export script of the chosen
design, everything that is uploaded, and its ids. First move what the chosen design needs out of the
preview script. Look at what is in a folder before deleting it, never delete another chat's files, and
tell the user in one line what was deleted. Write the choice down in `gameplay.md` or the spec.

## Money and balance

For **every** change that affects gameplay or money (income, cores, robots, levels, events,
speed, spaces, guards, rewards, anything sold for Robux), look at the whole game's upgrade
costs before calling the design finished:

1. **Work out the extra money:** how much more or less players earn, early, in the middle and
   late.
2. **Check every price** in `gameplay.md` and `src/shared/Config.luau`: speed, robot levels,
   spaces, and the planned prices of worlds 2 to 6. Also guard power and world gates, if
   the change affects power or speed.
3. **Measure it:** `python3 tools/economy.py` compares the game before and after. Add the new
   feature to it first. It only plays World 1 and knows no teams, so work out the rest by
   hand, and say so.
4. **Change the prices that no longer fit,** in the same piece of work. Leaving a price as it
   is needs a reason too.
5. **Write it down** in `gameplay.md`: the new numbers, why, and how much faster or slower
   players get.

Players' saves must not lose money, robots or upgrades because of a new price.

## Rules

- Read `HANDOFF.md` when starting, then only the topic file in `docs/handoff/` that your work needs.
  Details go in the topic file; in `HANDOFF.md` only change your row, the questions and the lists. Update them whenever something is decided, finished
  or left half done. It is public: no personal details.
- Changes made in Studio do not reach Git by themselves. Work is only saved to
  the repository once the scripts or place file are in this folder and committed.
- Test gameplay changes with a Studio playtest and check the console output.
- Save the place before large changes. Never publish it unless asked.
- The repository is public: never commit API keys, `.env` files or a
  `ROBLOSECURITY` cookie, and never ask for that cookie.
- Work on a feature branch. Commit or push only when asked.
