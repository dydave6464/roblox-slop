# Night: sleeping guards, surprise cores, day and night

Moved out of `HANDOFF.md` on 2026-12-14. START HERE in `HANDOFF.md` wins when something here says something else.

## Sleeping guards, new cores, day and night (2026-12-14, looks being chosen, nothing in the game)

**Decided by the user:** the rarest robot of a biome sleeps beside every core and wakes and chases when it is stolen; what is
inside is a surprise; the cores get a new look; day and night change every 5 minutes; at night all players go back to the lobby
and a gate with a countdown closes the road; every night some cores at random places on the map mutate (not in every biome),
separate from events. Rules: `gameplay.md`, "Sleeping guards, surprise cores, day and night".

- **In the place:** nothing. No scripts changed, nothing uploaded.
- **Page for choosing:** `preview/night/` (`page.html`, `app.js`; `python3 preview/night/build.py` makes `index.html`), online and
  private: https://claude.ai/artifact/49r2EBkPk5TqFPrCoupxGT. 5 cores, 5 night mutations, 5 gates, and 5 robots that sleep,
  wake and chase. Checked in a desktop browser and at phone width, not on a real phone.
- **Waiting for the user** (the answers in brackets are only suggestions):
  1. Which core (Window egg), night mutation (Moonstruck) and gate (Robot mouth)?
  2. How many cores mutate each night (3 of the 10 in World 1, in 3 random biomes, without saying which)?
  3. How long is the night (1 minute, after 5 minutes of day)? With 5 and 5 nobody can steal for half the time.
  4. When can players take mutated cores (they wait behind the gate until it opens)?
  5. What happens to a core someone carries at nightfall (warning 30 seconds before, then home without it)?
  6. How fast does the guard run (by the rarity of the stolen core, as now)?
- **Next:** the choices, a spec, what a night mutation earns and the money (`tools/economy.py`), a plan, then building. Every robot
  that guards needs a sleeping pose; 5 have a first version. Events start every 10 minutes: fit day and night to that.
- **After the choice:** first move the sleeping poses (`SLEEP` in `app.js`: how far each part moves and turns) and the chosen shapes
  out of the preview. Then delete `preview/night/` and the online page.
