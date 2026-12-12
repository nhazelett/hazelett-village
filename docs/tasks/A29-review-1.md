# A26 + A29 PR #112: Claude review (the one pass)

Verdict: **approved and merged as v0.6.27.** Big step toward the speed Nick asked for.

Checked:
- Rules in moveset.json `combat_flow` (buffer .35, light cancel 0, heavy .067, assist .45), lighter hit-stop/shake on lights. can_cancel honors Studio `cancel_after`. Buffer expires instead of firing late.
- Nick's recorded rhythms kept (reference notes table matches his F6 saves, spell finisher included).
- Guard sheet on default + big_belly: raised, rim near the chin, face toward the threat, knees bent, sword hand low. Much better than v0.6.22.
- Merged with main (waystones, crops, controls) cleanly; full suite green locally.

Follow-up for A28 (same bodies, no re-review of A29):
1. **Shield coverage from the front.** The guard still sits out at the left side; from the front it covers the left shoulder and arm, not the chest. Bring it ~10-15 cm toward the centerline so it hides most of the torso (sternum to chin) on all six bodies, without the forearm clipping the chest on big_belly/broad_strong.
2. The front and side capture angles produce the same pose sheet outside HV_SWORD_PLAY; make HV_SWORD_ANGLE apply to the stills too.

## Round 2 (a02797b, whole-body lights): approved, merged as v0.6.31
Checked light_review (side + game camera, 60 fps): real planted steps and lunges, hips lead, overhead third light, blade visibly reaches the Mossback on all four hits and it reacts each time; grip offset ~0 m.
Follow-ups (next pass, no re-review needed):
1. Step-in stops too late: on the third and fourth lights the body overlaps the Mossback's head. Stop travel at the target's body radius plus ~0.3 m.
2. light_review.gd ends with "Cannot call method 'store_line' on a null value" after the last frame (event log closed before the final write).
