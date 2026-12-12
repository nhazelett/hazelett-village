# G1 · Hearth gear rack and weapon mastery

Walk to the timber rack near the Hearth, at x 4.5 and z −3.6. Press E, choose a sword tier or a saved forge mix, then click Equip. Hammer takes both hands. Only a sword gets a shield. Return to the rack to change weapons. Escape, E or Close dismisses the panel.

![Gear panel](../../screens/G1/Panel.png)
![Three players at the Hearth](../../screens/G1/Hearth.png)

## How it works

- The host checks its accepted player position within 2.4 m of the rack, validates the weapon and tier or all four forge parts, logs gear_equipped, then saves. The placeholder art lives in world/gear_rack.gd. Keep world/gear.gd as the shared interaction point when replacing the art.
- Each stable player ID owns a gear record in schema 16. Older players get sword tier 1, shield and zero hits. Hammer retains the last sword selection. Spawn data covers returning guests. The current player cards cover joins after a switch. Reliable updates carry later changes.
- The F12 testing bench stores one local design. The rack offers that mix and retains the selected design in the host save. The bench has no server inventory or ownership ledger. Testing swaps with 1 and 2 are temporary.
- After the existing host damage call succeeds, each struck target adds one hit for the equipped kind. Misses, rejected hits and moves for a different weapon earn nothing. Ordinary world saves persist hits. The owner gets progress and a brief level-up message. Level 2 takes 10 hits, level 3 takes 22 total, and level 30 caps the bar. All bonuses are empty. No combat stats change.

## Verification

Run the normal GUT suite with tests copied into game/tests. Then run `python tools/verify_gear.py --output gear-check` with a new output directory. The driver uses three independent ENet processes, a fourth late join and a full host restart. It also injects the host callback for mastery to isolate notification and persistence from combat timing.

For a manual check, pick a hammer and walk into the woods. Press 1 with testing disabled, land ten hits and return to the rack. Expect Hammer mastery 2 and unchanged sword progress. Rejoin and check both values.

## Rack art and spot (Claude, 12-12)
- Nick: the placeholder was ugly and the rack does not belong at the Hearth; it goes just outside town.
- Meshy rack `game/art/meshy/decor/weapon_rack.glb` (concept text_to_image 01a26b4c-ff2a-71ab-aca3-e484bcf6120a, model 01a26b4d-8b4f-715d-968b-0f9f541fa8eb, meshy-t2 4000 faces + meshy-7 PBR, textures extracted next to the glb for CI import). Solid box collider.
- `Gear.RACK` = (74, 10.5): where the wagon road leaves town, facing back toward the village. One constant to move.
- Still image: tests/network/rack_capture.tscn (HV_RACK=<dir>), screens/weapon-rack.jpg.
