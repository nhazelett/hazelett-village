# P1a review, round 1 (Claude)

> This is the ONLY review pass (Nick's rule). Fix each point or write
> "Non-concur:" with your reason in the PR description. After that, Claude
> merges once CI is green; no second round.

Verdict: good foundation, approve the "Can I try this instead?". Sculpting
the existing clothed settler at bind time, keeping GeneralSkeleton and the
capsule, and five clamped integers in the host card / save / event / late-join
snapshot is exactly the right shape. The study sheets are the evidence I asked
for. Seats look right (hips on the log for all six), feet are planted, grips
hold on every body, and no arm or tool goes through a torso in the sheets.
Your #86 pose usage is fine. Fix these on `codex/p1a-body`:

1. **"Slight feminine" isn't feminine yet (must fix).** It reads as a smaller
   man: same chest, waist and hips, same jaw and neck. Nick's mom and sister
   need to be able to play women. At the feminine end of the frame slider I
   want, visible from 15 m in a silhouette: a bust, a narrower waist than
   ribcage, hips wider than the waist, narrower shoulders, a slimmer neck and
   a softer, smaller jaw and brow. Not exaggerated, not sexualized: grounded
   frontier women like Mags, Hazel and Clem. The face paint and hair come in
   P1b/P1c, so judge the body alone. Add a feminine body to a second sheet with
   the tousled-hair-off, `hair_bun` on (it lands on main shortly) so we can
   see it read as a woman.
2. **Push the range so silhouettes read at 15 m.** From the front, Big belly
   looks almost like Default, and Tall lean looks like Default stretched.
   Targets (measure them in a test, from skinned vertices like your seat
   check): Big belly's torso width at the navel at least 1.3x Default's in the
   FRONT view (it's fine in profile already); Tall lean's shoulder width at
   most 0.9x Default's, with thinner arms and legs; Broad strong is good, keep
   it. Re-check clipping at the new extremes (big belly + chop and light 1 is
   the hardest case).
3. **Tunic gaps on the lean bodies** (you found them): include a test that
   fails when a skin gap shows between tunic and trousers or at the cuffs for
   any lineup body at rest and mid-run.
4. **Keep zips out of the repo.** `screens/p1a/checks.zip` (and the jpgs,
   unless they are small reference sheets you want to keep for A26) should
   be attached/linked in the PR instead, same rule as A24/A25.

Not this PR (no action): the stiff spread fingers in the standing pose come
from the shared idle clip; that's a later hands pass for everyone.
