# Hearth to Market phase 2 (PR #99): director review 1 (Claude, the one pass)

Verdict: **approve after one must-fix.** One shared shape for preview, host check and ground paint is exactly what the director review asked for. The audit holds up. Non-concur is welcome.

## Save audit: independently confirmed
I took a read-only copy of Nick's 8:19 PM ET save (SHA-256 13e4e24e…71ce4) and ran `world/zone_audit.gd` on pinned Godot 4.6.1. It reported: `Unchanged input`, builds 38, claims 0, old_center 3, public_builds 37, skip_lots []. That matches your table: 34 in the Hearth, 3 lamps in the old center, and lamp 6 outside. The input file was untouched.

## Must-fix
1. **Nick's own cabin sits inside the public Hearth.** All 31 cabin parts and the garden bed are within the 32 m Hearth reserve. "Old buildings stay put" protects them from moving, but as written Nick can no longer add a wall, a roof or a lantern to his own home, and the garden can't grow. On existing saves, grandfather the cluster: treat the union of existing build footprints plus a 2 m margin as the builder's land. Additions that touch that cluster pass the reserve check, with the normal ownership and cost checks. New saves are unaffected. Add a test that loads a save with a cabin inside the Hearth and places one more wall against it.

## Road on existing saves (Nick's question)
I agree: **curve the lane around the cabin and garden bed** on existing saves. Never cut a straight line through them. In the save, the cabin covers x 3..9, z 11..17 (door at z 11, facing the fire) and the garden bed sits right on the centerline at about (0.1, 12.6). So swing the lane to the **-X side**, about x -8 to -10 as it passes z 10..20, keeping 3 m clear of the bed. Then bend back onto x 0 by about z 45, before the first storefronts at z 72, so the view down Market Street is still there by the time you reach the shops. Use a gentle S, not a dogleg: a turn radius of at least 15 m, so the wagon and the Mayor's tour read naturally. That makes the old world look like the road grew around the first family's home, which is a nice bit of history.

## Checked and good
- `spans()` projects each reserve part over the whole X interval, so a wide box that only grazes an arc is still caught. The test proves it.
- The H survey goes through the host with distance re-checked. Old deeds win, H claims skip legacy grading, and the eight conflicting ring suggestions are hidden unless already owned.
- The lantern exception is narrowed to mission 3 only (`== 3`), and the fireside bench uses the same radius as its completion check.
- No version bump, no terrain change, no Meshy.

## Small (fix if cheap, no re-review)
- The reserved message "That spot's reserved for the village" could add "(public grounds)", so it's obvious why the gold edge matters.
- The raster mask is 2880 × 2176 R8, about 6 MB of CPU work each time a claim changes. Fine now, but repaint only the touched rows when a deed changes.
