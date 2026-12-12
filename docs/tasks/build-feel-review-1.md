# Build feel PR #96: Claude review 1 (the one pass)

Verdict: **approve after two must-fix items.** The direction is right, and the code is small and readable. Non-concur is welcome on anything below.

## What I ran
I ran these on the pinned **Godot 4.6.1** with GUT. Your run used 4.7.2, so these results cover the gap.
- test_build_cursor 7/7, test_building 12/12, test_cabin_art 3/3, test_garden_terrain_supports 4/4, test_lantern_posts 3/3, test_log_joinery 3/3, test_orbit_camera 5/5, test_world_save 14/14. That's **51/51 passing**.
- Still unverified: Windows, four-peer save/reload and visual feel. Nick's playtest covers those.

## Against Nick's five asks
1. **Snapping: good.** The 12 cm diagonal hysteresis and nearest-corner pillars are the right fix. Preview and click now share one point, and red or hidden previews can't place, so "it showed here but placed there" should be gone.
2. **Piece selection: good.** Four tabs with keys 1-6 beat scrolling. Wall variants keep their rotation, which is the detail Nick will notice most.
3. **Camera stability: mostly good.** The eye-view hysteresis (in at .38 or 2.0 m, out at .30 or 2.35 m) fixes the flip-flop.
   - **MUST-FIX 1:** the lateral shoulder clamp (`camera.h_offset = sign * _clear_distance(...)`) is set raw every frame. Walking along a log wall with bumpy collision will make the shoulder jitter sideways. Smooth it with the same retract/extend rates as the boom: snap inward instantly, ease back out.
4. **Door placement: good.** The Area3D socket on its own layer, only for door rays, is clean. Solid walls still block it, and the test proves it on 4.6.1.
5. **Inside vs outside walls: half solved.** The caption and the inside timber knees tell the player which side is which. They don't save the player from having to think about it.
   - **MUST-FIX 2:** when a wall snaps to a floor edge, default its yaw so Outside faces away from that floor's room. Grow the room from the floors connected to it; for a single floor tile, just face away from the tile center. R still flips it. With that in place, the label is just confirmation and Nick almost never needs R.
   - Partition walls (floor on both sides) have no true outside, so the knees land on an arbitrary side. Either put knees on both faces when both sides have floor, or skip them. Your call.

## Smaller notes (fix if cheap, no re-review needed)
- Braces are display-only and rebuilt from records, so old saves are safe. Please confirm they have no collision, so they can't catch the camera sweep or a player's head.
- The knees sit at STORY-.47..STORY-.20. If walls go to 2.60 m they follow STORY automatically, which is good. Keep it that way.
- Mention the 4.6.1 results above in the PR body, so nobody re-runs on the wrong version.

## Wall height (separate from this PR)
I agree with 2.60 m walls and a 2.08 m doorway, but in **their own PR with a save migration**. Records store absolute Y (`a + UP * STORY`), so a plain constant change would leave existing upper floors, stair landings and roofs floating 0.2 m low per story. The migration should map each record's Y to story level × new height plus its offset within the story. Test it on Nick's real world save (worlds/hazelett) before merge. Stairs get a bit steeper (31° to 33°), which is fine.
