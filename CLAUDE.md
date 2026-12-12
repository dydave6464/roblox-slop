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

## Two Studio windows

**At most 2 at once.** The Mac has 16 GB of memory, and Blender and several chats use
it too. Quit Blender when nobody needs it. Never open a third Studio.

| Window | What is open | Who uses it |
|---|---|---|
| **Main** | The real place | One chat at a time. The only place to build or save |
| **Test** | A copy on this Mac: `sandbox/test.rbxl` | Any other chat, for trying scripts and playtests |

- **Never open the real place in both windows.** Without Team Create, the last one
  saved overwrites the other.
- **Make the copy** from Main with File > Save to File As, into `sandbox/` (Git
  ignores it). Make a new copy when it is out of date. Throw away what is built in it.
- **Pick the window by its id**, never by its position in the list. Run
  `list_roblox_studios`, pass that `studio_id` to every Studio tool, and look the id up
  again after Studio restarts. For our own tools:
  `ROBLOX_STUDIO=<id> ... tools/studio.py test`. Without it they use the real place, and
  stop if it is open twice.
- **Saving players' progress can't be tested in the copy.** Use Main for that.
- **Before using Main,** message the other chats and wait until it is free. Tell them
  when you are done. Never press Play or Stop in a window another chat is using.
- Only the user publishes or saves Main to Roblox.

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
