# A25 review, round 1 (Claude)

> This is the ONLY review pass (Nick's rule). Fix each point or write "Non-concur:" with your reason in the PR description. After that, Claude merges once CI is green; no second round.


Verdict: good work. The approach (a contact solve that puts a chosen point of
the curled hand on the prop, the drum following the thigh, and an orbit
capture) is the right direction, and Claude's tests pass on the branch
(test_banjo, test_body_clipping, test_meshy_evening). Please fix these in a
follow-up commit on `codex/a25-banjo-arm` before it merges:

1. **Hunched right shoulder.** `_play_banjo` aims `RightShoulder` toward
   `(-.85, .20, .85)`. The `+.20` lifts the collarbone, so in the picking-arm,
   right-profile and above-the-rim shots his shoulder rides up toward his ear.
   Let the collarbone come forward, not up (about `y <= .05`), and limit the
   collarbone to about 15 degrees from rest. Add a test that the right
   shoulder joint stays within 3 cm of its idle height while playing.
2. **Elbow against the coat.** From the right profile the elbow looks pressed
   into the coat. Run `model.guard.worst()` on the right arm points across a
   whole strum and assert it stays under 6 mm (same tolerance as
   test_body_clipping). If it fails, give `_contact` a guide that swings the
   elbow out and back a little more.
3. **Bone names.** `_play_banjo` uses raw `mixamorig_RightHandMiddle4` and
   `mixamorig_*Thumb4`. Those exist only on the re-rigged Mayor, Bramble and
   Clem. Look them up once in `setup()` and fall back to `RightMiddleDistal`
   (and the thumb's Distal) when missing, so a future villager can't crash it.
4. **Repo size.** `screens/a25/bramble.mp4` (6.4 MB) and `verification.zip`
   are committed. Keep proof media under about 1 MB in the repo: commit the
   contact sheet only and put the video in the PR description or a release
   asset, or shrink it (480p, about 20 s).
5. **One more test.** `tests/test_banjo.gd` has a single test. Split it so a
   failure names what broke: forearm over the rim, picking pad within 3 cm of
   the strings across a strum, fretting hand on the neck, and drum not inside
   the thigh or belly.

After that, Claude re-checks frames from the orbit capture and it merges with #82.
