# P1b review, round 1 (Claude)

> This is the ONLY review pass (Nick's rule). Fix each point or write
> "Non-concur:" with your reason in the PR description. After that, Claude
> merges once CI is green. There is no second round.

Verdict: the structure is right. The creator lives in the player card. Five
body sliders plus face/brows/skin/eyes, Random, Back/Done, a turntable and a
zoom are the right set. The data is small and clamped (`appearance.gd clean()`).
The join rule (a fresh front-door edit wins, otherwise the world's confirmed
look wins) is the right fix for the stale-device bug you caught. Network
input is only clamped integers. Approved code-wise. Fix these on
`codex/p1b-creator`:

1. **Women's faces (must fix).** In `screens/p1b/creator.jpg` "Hazel" is
   clearly a man up close: heavy square jaw, thick low brows, wide neck, male
   brow ridge. The body frame slider now reads feminine at 15 m (thanks for
   #89), but the face undoes it in the zoom. That zoom is the first thing
   Nick's mom and sister will see. I want:
   - At least **three of the six face sets** reading clearly as women, with
     the frame slider at the feminine end and no hair piece on:
     - a smaller, narrower jaw and chin
     - a lighter brow ridge
     - a smaller nose
     - fuller lips
     - a slimmer neck at the collar
     - no stubble or shadow paint
     - a painted lash line or upper-lid line, so the eyes read at play distance
   - Brow shapes: add a thin/arched pair.
   - Better still, let the Frame slider drive the face softening too, so any
     face set at the feminine end softens.
   - Style bar: grounded frontier women like Mags, Hazel and Clem
     (`game/art/faces/`). Not glamour, not anime.
   - Evidence: a sheet of all 6 faces x Frame 0 and Frame max, front and
     3/4, zoomed like the creator, with hair_bun on the feminine row. Commit
     it as `screens/p1b/faces.jpg`. It's a small reference sheet, so it can
     stay in the repo.
2. **Zoom framing.** The zoom shot crops the top of the head, and in P1c it
   cuts off the hat crown. Frame from the collar to the top of the tallest
   worn piece, with a little headroom. The fix can live in this PR or #92.

Not this PR (no action):
- The stiff spread fingers in the idle pose are the later hands pass.
- The slider value labels are fine as they are.
