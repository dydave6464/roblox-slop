# Night: sleeping guards, surprise cores, day and night

Moved out of `HANDOFF.md` on 2026-12-14. START HERE in `HANDOFF.md` wins when something here says something else.

## CONTINUE HERE (2026-12-14)

The design is **approved by the user** (2026-12-14): egg size is a hint of luck, a robot from a mutated egg earns x1.5, x1.7 or x2 for ever (by chance), and **not every
thief gets chased** (their change): the guard chases one thief at a time. While it is anywhere in its biome, a new thief becomes
the target and the old one gets away; once it has left the biome, others steal free. Nothing is built: no scripts, no Studio, no uploads.

1. **Build step 1:** `docs/superpowers/plans/2026-12-14-nests.md` (nests, plain eggs, weight, sleeping guards). Tasks 1 to 4 are rules and money,
   without Blender or uploads. Task 5 needs the user's yes to 1 upload (the egg), Task 6 to 5 new sleeping poses.
2. Then a plan for step 2 (day, night, wall), and one for step 3 (mutations).

`tools/economy_nests.py` made the money table of the design. If question 1 (events worth more) gets a yes, measure again with both.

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
  - **Eggs:** 5 plain eggs beside every guard, without animation, each small, medium or large by chance (no fixed mix). None of the 5 egg
    designs on the page. Only mutated eggs are animated.
  - **Night mutation:** all 5 designs in turn (Moonstruck, Constellation, Night eyes, Night bloom, Nightmare).
  - **Gate:** a plain white wall with a countdown. None of the 5 gates on the page.
  - **Time:** 5 minutes of day, 5 minutes of night.
  - **Rules:** 1 guard per biome, one constant speed per biome, bigger eggs a little heavier, 3 mutated eggs a night, home without the egg at nightfall.
- **Design approved:** `docs/superpowers/specs/2026-12-14-nests-and-night-design.md`. The money was measured with
  `tools/economy_nests.py`; `tools/economy.py` doesn't know nests and night yet.
- **Next:** building in 3 steps: nests and guards, day and night, mutations.
- **After the choice:** first move the sleeping poses (`SLEEP` in `app.js`: how far each part moves and turns) and the shapes of the
  5 night mutations out of the preview. Then delete `preview/night/` and the online page.
