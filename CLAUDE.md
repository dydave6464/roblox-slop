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

- Read `HANDOFF.md` when starting. Update it whenever something is decided, finished
  or left half done. It is public: no personal details.
- Changes made in Studio do not reach Git by themselves. Work is only saved to
  the repository once the scripts or place file are in this folder and committed.
- Test gameplay changes with a Studio playtest and check the console output.
- Save the place before large changes. Never publish it unless asked.
- The repository is public: never commit API keys, `.env` files or a
  `ROBLOSECURITY` cookie, and never ask for that cookie.
- Work on a feature branch. Commit or push only when asked.
