# Archive: replaced or finished things: big guards, team fights, the charging machine. Only read this to look something up

Moved out of `HANDOFF.md` on 2026-12-14. START HERE in `HANDOFF.md` wins when something here says something else.

**Order now:** the user tries it and saves. Then the biomes chat adds the scenery of the other 25 biomes.
Then the events chat adds event looks for robots. After that: the Wrench (stealing a carried core).

- **Save in Studio** with **File > Save to Roblox** (not Publish), after every change to the
  place. Not saved yet: the new World 1, the new cores and the models.

- **Solved for now:** the road no longer stays the same once nobody wants its cores, because
  cores move after about 90 seconds (see "Cores move").

All from 2026-12-13.

- **Team:** 3 spots, team robots fight and don't earn. A fight must be short (2 seconds at most)
  and the player keeps running.
- **Guards:** at least 50% bigger than the tallest robot. They attack the moment a player walks
  off with a core; the team steps in between. "Much faster" was asked at speed 40; at the
  starting speed it still has to be tried.

**Guards attack at once (2026-12-13, asked by the user):** they wake when a player walks 2
studs with a core, charge, and the team steps in the way (`MeetStuds`, `FightSeconds` in
`Config`). Even the weakest team holds a guard for half a second (`FightLeast`). Speeds now:
30 / 36 / 42 / 48 / 54, and never slower than 95% of the player's own speed (`GuardKeepsUp`).
Checked in Studio: a win in the Desert, a weak team in the Forest and the Snow, and an escape
at speed 16 from the near part of the Forest with guards twice as fast.

**Cores move (2026-12-13):** a core nobody takes for about 90 seconds (`CoreStaySeconds`) makes
room for a new one elsewhere in its biome, never while a player is within 60 studs. Without it,
fast guards leave the road full of cores nobody can reach, and players stay poor: $1,500 a
second instead of $14,400 after 5 hours in the simulation. Checked: after 2 minutes none of the
30 cores was in its old place.

**The 5 guards (2026-12-13):** Timberjaw, Bulkhead, Sphinxor, Rhinoberg and Cinderlord
replace the blocks. Checked in Studio: all 5 asleep, a won fight in the Forest (wakes,
fights, falls over), a lost one in the Snow (chases at 36 studs a second, catches, sleeps
again). The speeds were raised later, see above. Not checked: Lake, Desert and Volcano awake, phones, two players.

Cores, random robots, income, speed shop, saving, guards, 5 biomes with
walls, team spots, team fights, guards 30 to 40 studs tall.

Checked by playing in Studio on 2026-12-13: adding to the team, winning in the
Forest, losing in the Snow (guard held, then caught), plugging in and replacing,
the "docks are full" message, the side wall, team saved across a restart.
64 tests pass.

**Not checked:** two players, a phone, walking all the way to the Volcano, moving a
team robot back to a free dock by hand (only in tests).

## Guards: how they were built

- **Guards:** `guards/guards.json`, shapes in `guards/build/designs.py`, movements in
  `guards/build/motion.py`. Each has two: chasing (`<id>.glb`, red eyes) and sleeping
  (`<id>-sleep.glb`, dark eyes). Rebuild: `blender -b --factory-startup --python
  guards/build/build.py -- [ids]`; `--check` only looks for parts that clash. It still lists
  14 small ones at necks, knees and shoulders, which were looked at and don't show.
  All 5 are uploaded (`guards/roblox/assets.json`; never again) and in the game. After a
  change to a movement: `guards/build/export_roblox.py`, then `tools/build_guards.py`, which
  fills `ServerStorage.GuardModels`. The server moves only the invisible root of a guard and
  sets its `State`; `src/client/GuardMotion.client.luau` moves the parts.
