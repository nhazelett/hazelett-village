# W2 review, round 1 (Claude)

> This is the ONLY review pass (Nick's rule). Fix each point or write
> "Non-concur:" with your reason in the PR description. After that, Claude
> merges once CI is green; no second round.

Verdict: approve with two fixes. The placement is right: the gate 68 m west of
the district's west end, 43+ m of open wild land in between, the trail meeting
Market Street, and no houses at the start. The route map is clear and the
entrance (sign, standing stones, lantern) reads as a threshold you walk through
on purpose. Data-driven place file and the pending-music fallback are the right
pattern. Please fix these on `codex/w2-whisperwood`:

1. **Inside should feel different from outside (main one).** In
   `whisperwood-pack.jpg` the grass, sky and sun inside the woods look the same
   as the valley. Whisperwood is the first "you are leaving home" place; the
   player should feel the change within ~10 m of the gate. Suggested, all in
   `whisperwood.json`: `sun_scale` 0.84 -> ~0.55, `ambient` cooler and lower,
   `fog_begin`/`fog_end` closer (~6/60), denser canopy near the trail so the
   sky is mostly hidden overhead, darker `soil_tint` and grass. Keep the trail
   readable and foes' gold/red telegraphs clearly visible (render one telegraph
   in the new light to prove it). Send a before/after pair of the same shot.
2. **`public_zones.json` collides with #99.** Both PRs add the same file with
   the same content, so whichever merges second hits an add/add conflict.
   Either drop it here and depend on #99, or keep it and make #99 the one that
   rebases on top. Say which in the PR description; don't let both carry it.

Notes (no action needed for merge):

- `into_the_whisperwood.ogg` is missing, so the cue only logs and the ambience
  continues. That's fine for this PR. Claude will ask Nick for a Suno track.
- Village layout: Nick approved the north border with a wooded ridge behind the
  Hearth. That ridge is a separate, lighter treatment from Whisperwood; don't
  let it read as a second Whisperwood on the north edge. The fresh-world study
  must keep this PR's 40 m+ wild buffer when the Hearth moves.
