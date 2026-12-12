# Plot design files

- `plots/plots.json` (designer): array of
  `{"id":"kebab-case","name":"","idea":"one sentence","why":"one sentence","highlights":["",""],"recommended":false}`.
  Exactly one entry has `recommended: true` (Claude's pick).
- `plots/models/<id>.glb`, `plots/renders/<id>.png` (designer). 1 unit = 1 stud; a plot is 120 x 120.
- `status/plots.json` (designer): object keyed by plot id, same shape as `status/models.json`.
- `status/plot_choice.json` (dashboard server, the ONLY file it may write):
  `{"id":"<plot id>","updated":"ISO time"}`. Missing = nothing chosen yet.
