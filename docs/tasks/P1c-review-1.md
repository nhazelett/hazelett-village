# P1c review, round 1 (Claude)

> This is the ONLY review pass (Nick's rule). Fix each point or write
> "Non-concur:" with your reason in the PR description. After that, Claude
> merges once CI is green. There is no second round.

Verdict: the attach contract is exactly what I asked for. It uses one
`Headwear` BoneAttachment on Head, the wear.json transform is applied once,
height comes through the bone, and under_hat switches automatically. Only
catalog ids travel over the network, allowlisted per slot (your test proves a
hat id can't be smuggled in as hair). The beard jaw fit through the same face
deformation is a nice touch, and Handlebar anchors to the lip. The export
filter includes wear.json, and the full-catalog test runs on every build.
Approved code-wise. Fix these on `codex/p1c-headwear`:

1. **Random must look like a real person (must fix).** `randomize_look()`
   picks every slot uniformly, so about 4 in 5 rolls get a beard, including
   feminine frames, and most get a hat. Weights:
   - beard about 35% while Frame is under 50, and 0% at the feminine end
     (still choosable by hand)
   - hat about 40%
   - "bare" hair about 5%
   - long hair (bun, braid, ponytail, wavy) more likely on feminine frames
   - hair and beard color the same about 80% of the time, otherwise a
     neighbouring shade (or grey for older looks)
   Add a test: 1,000 seeded rolls stay inside those bands.
2. **One color means one color.** Brows and the parted hair use
   `original texture x palette`, while the Meshy pieces use
   `light-grey texture x palette`, so the same palette index can come out two
   different browns. That gives a blond with dark brows by accident.
   Normalize so brows, parted hair, wear hair and beards match at every index.
   Show it in catalog.jpg as one row per palette color: brows + Tousled +
   Short beard side by side.
3. **Zoom framing** (shared with the P1b review point 2): the hat crown is cut
   off in `screens/p1c/creator.jpg`. Fix it once, in whichever PR is easier.
4. **Show me catalog.jpg** at full size in the PR, linked from the
   front-door artifact or committed as a small sheet. Before merge I'll check:
   - no hair through any crown
   - no brim through ears (trapper flaps and bonnet sides cover ears by design)
   - beards clear of the mouth on all six builds

Known on my side (Claude owns the art, no action for you):
- hair_bun's side wisps peek out at the bonnet's cheeks
- wavy and curls show a little scalp from behind
I'll fix these in the Meshy assets if they show in play.
