# MAP1: valley map and wayfinding (Claude, 2026-12-12)

Nick couldn't tell where quests come from or how to reach the Whisperwood. This adds a map and light wayfinding. Nick picked "both" for on-screen helpers (compass strip and corner map).

## What the player gets
- **M: valley map.** A hand-drawn parchment map of the whole 640 m valley. It shows hill shading and contours, the river and fords, every pine, the Whisperwood, the dashed trail, the lantern road and homestead plots. It also shows you and the family as colored arrows, the Hearth, the request board, Old Bramble and the Mayor, waystones (lit ones glow), danger marks (Whisperwood critter zones) and a gold **!** on anyone with something new for you. Scroll zooms, drag pans, click an icon or a list row to follow it. "Show sectors" draws the named sector grid. M or Esc closes it. The player can't move while it's open.
- **Compass strip** (top center): N/E/S/W for the camera, a gold pin and "245 m west" for what you're following, the Hearth, and family dots.
- **Corner map** (bottom right, round, turns with the camera): trail, pins, family, and a gold wedge on the rim when the target is off the edge. **N** hides or shows it, saved per device (`[map] corner_map` in the front-door cfg).
- **Gold "!" in the world** over Bramble, the request board and the Mayor while they have something new.
- **Fingerpost** at the Whisperwood trailhead (-4, 68.5): "Whisperwood" points down the trail, "Hearth" points home.

## Rules
- **Client-side only.** Everything is built on each copy from state the host already shares (`NetTransport.evening.data`, `NetTransport.combat.lit`, the players node, the registry). No new RPCs, no save data, no events. Host authority is unchanged.
- **Goals** live in `game/ui/wayfinding.gd` (pure, unit-tested in `tests/test_wayfinding.gd`). Order: meet Bramble, or the current Bramble mission, then the homestead claim, then request-board requests, then unlit waystones. New quest systems should add their goals there, with `giver` set when an NPC should wear the "!".
- **Following**: the player's pick (local only), else the first goal with a location.
- **The parchment is painted at runtime** from real ground heights, so DM drops and world changes show up automatically (`game/ui/map_paper.gd`, worker thread, about 1 s).
- **DM-editable data**: map names in `game/world/data/map_labels.json`, fingerposts in `game/world/data/signposts.json`.
- New input actions `open_map` (M) and `corner_map` (N) can be rebound on the controls page.

## Files
`game/ui/wayfinding.gd`, `wayfinder.gd`, `map_paper.gd`, `valley_map.gd`, `compass_strip.gd`, `corner_map.gd`, `game/world/trail_signs.gd`, small hooks in `game/world/session_ui.gd`.

## Proof
`tests/network/map_capture.tscn` (same setup as `evening_capture`, set `HV_EVENING_CAPTURES`) hosts a fresh world, opens and closes the map with real M key presses, follows the waystone, toggles the corner map with N, and saves screenshots. It prints `MAP_VERIFIED ... passed=true`.
