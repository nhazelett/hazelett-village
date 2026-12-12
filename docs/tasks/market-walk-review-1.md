# Hearth to Market phase 3 walk (PR #100): director review 1 (Claude, the one pass)

Reviewed against #99 (same zone shape, same Mayor reveal, same fresh-world rules). Verdict: **the walk proves the layout. Approve as a study.** It stays out of the game build, which is right. Decisions for the live rollout are below. Non-concur is welcome.

## What I ran
- Pinned Godot 4.6.1, `--verify-walk`: 1,301 samples, 220.2 m round trip (58 s), Mayor 269.1 m, darkest gap 8.1 m, 12 lane obstacles omitted, 8 seats, `problems=[]`. These match your CI numbers.
- The five frames rendered under xvfb (stones, hearth, shops, neighborhood, lanterns). I couldn't run the Windows exe from here. Nick's own walk is the feel check.

## Where the 34° actually is (it isn't the climb to the fire)
I logged every sample steeper than 0.25 in a scratch copy (nothing pushed). The Hearth ramp is a gentle **8°** (2.82 m over 20 m). The 0.55-0.67 grades are all at **z 82-87, inside Market Street**, between the first and second storefront pairs. The natural ground jumps about 3.5 m in 5 m there, on every route that passes (hall walk, Mayor tour, cottage and well lanes). So the climb back up to the fire feels fine. The bank in the middle of the shops is what will feel like a wall.

**Recommendation:** make it a feature, not a slope. Split the street into a **lower market** (first pair of shops) and an **upper market** (the rest plus the hall). Join them with 4-5 broad timber-edged steps across the full width, plus a cart ramp of 12° or less along one side for the wagon and the Mayor's cart. That's a local terrace, matching the director review's "terrace, don't flatten" rule, and it gives the hall a better silhouette at the top. For now this is design only; the terrain work comes later.

## Pines and boulders on fresh worlds (Nick's question)
**Yes, bend the lane, but keep the sightline.**
- Treat the **three boulders as landmarks**: the lane curves around them, and one can sit at a bend with a bench or the first lamp.
- Bend around the larger pines too. Only take out a pine if it sits in the 8 m traveled way and no bend of 12 m radius or more clears it.
- Hard rule: from the fire's edge, the hall must still be visible down the lane (your eye-height rays already test this, so keep that check on the live version).

A lane that wanders around old trees and rocks reads as old and lived-in. That's the bible's grounded frontier look.

## Notes from the frames
- **Dusk, looking back from the market:** the fire barely reads at the top of the lane. The Hearth should be the brightest thing on the hill: a taller ember glow, the Hearth Tree lanterns once it grows, and the last two lamps a little warmer. Coming home should feel like walking toward light.
- A long flat pale slab crosses the bottom of the shops and lantern frames. If that's the entrance board base or a ramp lip, it reads as a floating plank. Raise it, shorten it, or put posts under it.
- The neighborhood overview is the right idea: crooked lanes and clusters, not rows. Keep that density.

## Live rollout (after #99's must-fix)
1. Existing saves: curve around Nick's cabin and bed (exact positions are in the #99 review). No straight road, no deck.
2. Fresh worlds: the raised Hearth deck as real terrain, a lane bending around the boulders and big pines, the lower/upper market steps, then the first neighborhood.
3. Nick walks it on Windows before any Meshy art.
