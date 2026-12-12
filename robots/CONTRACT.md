# Robot files: who writes what

- `robots/rarities.json` (rarity designer): array, commonest first:
  `{"id":"kebab-case","name":"","order":1,"color":"#rrggbb","drop_weight":0,"description":""}`
- `robots/robots.json` (rarity designer): array, commonest first:
  `{"id":"kebab-case","name":"","rarity":"<rarity id>","biome":"Forest|Lake|Desert|Snow|Volcano","concept":"one sentence","silhouette":"","body":"","head":"","arms":"","legs":"","features":["",""],"colors":{"primary":"#rrggbb","secondary":"#rrggbb","glow":"#rrggbb"},"height_studs":0}`
- `robots/models/<id>.glb` and `robots/renders/<id>.png` (model builder).
- `status/models.json` (model builder): object keyed by robot id:
  `{"status":"pending|building|done|failed","triangles":0,"updated":"ISO time","note":""}`. Missing id = pending.
- `status/tasks.json` (coordinator): array:
  `{"id":"","title":"","group":"","status":"pending|in_progress|blocked|done","owner":"","note":"","updated":"ISO time"}`
- `dashboard/` (dashboard builder) only reads these files. Any may be missing or
  half written at any moment.
