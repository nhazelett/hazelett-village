# Clem arrival PR #98: Claude review 1 (the one pass)

Verdict: **approve after one must-fix.** Bringing everyone to the fire and slowing the ox to a walk is exactly what Nick asked for. Non-concur is welcome.

## What I ran
I ran these on the pinned **Godot 4.6.1** with GUT: test_clem_arrival 4/4, test_first_evening 18/18, test_mayor_morning 5/5, test_meshy_evening 6/6. That's **33/33 passing**. Still unverified: Windows, a real two-PC session and reload.

## Must-fix
1. **The sleeping Mayor doesn't read as asleep.** In `screens/clem-arrival.jpg` (rear shot, top right), his head is tipped back with a wide open grin, so he looks like he's laughing. Asleep should mean:
   - head drooped forward or onto one shoulder
   - eyes shut (`asleep` already does this)
   - a soft closed-mouth smile, not the talk or happy mouth
   - slow breathing in the chest

   Keep him content. The Mayor is never shown sad or cross. Show me one close frame of the rear shot in your reply.

## Checked and good
- `_gather_at_hearth` runs only on the host, only on the committed arrival. Downed players stay put, spots are distinct and checked against capsules and timber, and the save is written once. Late join, skip and reload don't repeat it.
- Build mode closes on arrival. Camera yaw and pitch reset so players face the fire.
- The ox ends at 1.24 m/s with a 1.6 s slowdown, and the last 10 m read as a walk. Clem uses the real Hearth route, and her fiddle stays low until the duet.

## Small (fix if cheap, no re-review)
- On a guest, the 0.45 s fade can finish before the host's placement packet lands, so they may see a snap. Hold the fade until the local player gets the `hearth` action (with a 1.5 s cap).
- In the dismount frames, Clem passes close to the left shaft. Confirm she clears it on the 6-body lineup if she's ever a player-sized body.
