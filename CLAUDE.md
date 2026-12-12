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
