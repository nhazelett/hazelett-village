# F1 first crops PR #113: Claude review 1 (the one pass)

Verdict: **approve after one must-fix.** Binary beds, the shared clock, seeds
in the personal bag, harvest to the stockpile, host checks (distance, real
bed, seed in the bag), event rows and the v16 migration all match the brief.
"Can I try this instead?" on wild bushes as fixed forage spots: concur.

## Must-fix
1. **Where the 24 bushes stand.** `Farm.bushes()` is a fixed ring 16 to 24 m
   around the origin. After the Hearth to Market work that ring is inside the
   big Hearth gathering area, the paths and the first homestead plots (and
   you flagged it isn't checked against builds). Bushes there will sit in
   front of benches, on the lane, or inside someone's cabin. Please:
   - place them in the meadow edges / wilds instead (outside
     `public_zones.json`, outside every claimed or claimable plot, off the
     road and Market lane, not on water), deterministic from a seed so every
     copy agrees;
   - skip any spot that a placed piece covers (registry objects), so a
     cabin built later hides the bush instead of the bush poking through;
   - one world capture from above showing all 24 against the village.

## Smaller notes (fix if cheap, no re-review)
- `_apply_object` drops the plot on `piece_removed` for guests; make sure the
  host drops it too (and the save), so a picked-up bed can't keep a crop.
- A picked bush could look picked until it refills (fewer berries/leaves or
  a slight shrink). Nice, not required.
- #114 also bumps the save schema to 16. Whoever merges second makes it 17
  with both migrations (I'll do it at merge).
- Art: I'll swap the leafy mounds for Meshy crop beds after merge (Claude
  owns Meshy).
