# Night: sleeping guards, surprise cores, day and night

Moved out of `HANDOFF.md` on 2026-12-14. START HERE in `HANDOFF.md` wins when something here says something else.

## CONTINUE HERE (2026-12-14)

The design is **approved by the user** (2026-12-14): egg size is a hint of luck, a robot from a mutated egg earns a random x1.1 to x3 for ever (low ones often; changed by the user later that day), and **not every
thief gets chased** (their change): the guard chases one thief at a time. While it is anywhere in its biome, a new thief becomes
the target and the old one gets away; once it has left the biome, others steal free.

**Being built (2026-12-14):** step 1, in the worktree `.worktrees/nests`, branch `nests`. **In the place and played with one player on 2026-12-14** (committed on the branch `nests`, not merged; the place now has the scripts of the worktree, so never sync from the main folder before the merge).
The user said yes to building it, and to publishing only when day and night (step 2) are in too: nests alone make players about twice as rich after 5 hours.

| Task of the plan | State |
|---|---|
| 1 to 4: eggs, guard, weight, money | Done, tests pass |
| 5: the egg | Done without Blender or upload: 3 looks per rarity (`Config.EggShapes`, `Eggs.look`, `Eggs.shape`, attribute `Shape` on the core), picked by chance, kept while carried, on the land and in the save. Tested and seen in Studio |
| 6: sleeping poses | 10 poses in `tools/sleep/` (this replaced `tools/sleep_poses.py` of the plan) and `src/shared/SleepPoses.luau`. **All approved by the user on 2026-12-14,** with breathing (the chest swells, head and fins move along, 4.2 s a breath) and Z's above the head. Written, tested and seen in Studio. Page: `python3 tools/sleep/build.py page OUT.html` |
| 7: nests in `Main` | Written, compiles; `Chase.luau` is deleted. Reviewed (2 small visual problems, fixed). Played |
| 8: play, review, notes | Played alone: 5 nests, caught, home ("Safe!"), placing, the look and size in the save, guard speed 0, a Thunderstorm with 4 cores and guards. Reviewed; 2 visual problems fixed (aura on a breathing guard, sleep left on a guard that streams out). **Not tested:** two players, a phone, real frame rate (Studio ran at 15 in the background; about 8 ms of work a frame), leaving and coming back in play, guard speed 2. The user played it and said yes; committed on the branch `nests`. To do: merge, `docs/roadmap.md`, `docs/handoff/gameplay.md` |

1. **Finish step 1:** `docs/superpowers/plans/2026-12-14-nests.md` (nests, plain eggs, weight, sleeping guards). Tasks 1 to 4 are rules and money,
   without Blender or uploads. Task 5 needs nothing new.
2. Then a plan for step 2 (day, night, wall), and one for step 3 (mutations).

`tools/economy_nests.py` made the money table of the design. If question 1 (events worth more) gets a yes, measure again with both.

**When nests is done,** tell the shops chat where it lives: its trail shop changes `Config`, `Session`, `Main`, `Hud` and the save data on top of it. Keep its
"Trail shop" section in the main folder's `gameplay.md` when merging. It knows the code is in the worktree until then.

## Sleeping guards, new cores, day and night (2026-12-14, looks chosen, nothing in the game)

**Decided by the user:** the rarest robot of a biome sleeps beside every core and wakes and chases when it is stolen; what is
inside is a surprise; the cores get a new look; day and night change every 5 minutes; at night all players go back to the lobby
and a gate with a countdown closes the road; every night some cores at random places on the map mutate (not in every biome),
separate from events. Rules: `gameplay.md`, "Sleeping guards, surprise cores, day and night".

- **In the place:** nothing. No scripts changed, nothing uploaded.
- **Page for choosing:** `preview/night/` (`page.html`, `app.js`; `python3 preview/night/build.py` makes `index.html`), online and
  private: https://claude.ai/artifact/49r2EBkPk5TqFPrCoupxGT. 5 cores, 5 night mutations, 5 gates, and 5 robots that sleep,
  wake and chase. Checked in a desktop browser and at phone width, not on a real phone.
- **Chosen by the user on 2026-12-14:**
  - **Eggs:** 5 eggs beside every guard, each small, medium or large by chance (no fixed mix). **Decided by the user (2026-12-14):** each of the 7 cores by the spawn in 3 looks, in the colours of that core: the core itself and 2 of the biome shapes that are in the game. No painted egg (refused twice), no upload. Every look can lie in every biome; it is only for looks. Scrap: acorn, mushroom jar. Wind-Up: snail shell, acorn. Battery: mushroom jar, totem. Turbo: snail shell, totem. Laser: clam, mushroom jar. Fusion: clam, acorn. Starcore: totem, snail shell (`Config.EggShapes`). All standing still. Only mutated eggs are animated.
  - **Night mutation:** all 5 designs in turn (Moonstruck, Constellation, Night eyes, Night bloom, Nightmare).
  - **Gate:** a plain white wall with a countdown. None of the 5 gates on the page.
  - **Time:** 5 minutes of day, 5 minutes of night.
  - **Rules:** 1 guard per biome, one constant speed per biome, bigger eggs a little heavier, 3 mutated eggs a night, home without the egg at nightfall.
- **Design approved:** `docs/superpowers/specs/2026-12-14-nests-and-night-design.md`. The money was measured with
  `tools/economy_nests.py`; `tools/economy.py` doesn't know nests and night yet.
- **Next:** building in 3 steps: nests and guards, day and night, mutations.
- **After the choice:** first move the sleeping poses (`SLEEP` in `app.js`: how far each part moves and turns) and the shapes of the
  5 night mutations out of the preview. Then delete `preview/night/` and the online page.
