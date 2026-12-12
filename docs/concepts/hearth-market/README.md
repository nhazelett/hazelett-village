# From the Hearth to Market Street

Nick's sketch, scaled to the current valley for director review. This branch contains a design study only. No gameplay, saves, or Bible edits.

![Twelve village houses near the market](first-homes.jpg)

![Space study with 200 cottage footprints](full-growth.jpg)

## The walk

Stand on the Hearth's broad, flat hilltop. The lane below frames the lights of the first shops. The front doors face one another across the road, so the family passes them when leaving and coming home. Keep this sightline as the village grows.

Open a few cottages close to the shops. Grow one small neighborhood at a time along both wings. Give each an identifiable gathering place such as a shared orchard, a wash yard or a well. Vary setbacks, rooflines and paths. The regular footprints test capacity. Break up the rows in art direction, even if it costs some lots.

## Working measurements

- South (+Z) is up, +X is left. Both maps use the existing Hearth at (0, 0). Terrain and river come from Ground.height_at and Valley.channel/width at 2 m intervals, before changes to the Hearth or plots.
- The curved village strip runs from x = −176 to +176 m. The near edge is z = 72 + 30(x/176)² m and the far edge is 128 m beyond it. The nearest sampled east-west separation from the river bank is about 32 m. A north-facing mirror of the strip would cross the bank. The current ground varies by about 16 m across the proposed district. Survey build pads and grade locally.
- The 28 columns by 8 rows test 8 × 9 m cottages on 12 × 16 m spacing. Set aside 12 cells for six shops and the entrance, plus 12 for little greens, leaving 200 theoretical homes. Larger civic buildings, roads, drainage, existing deeds and slopes may reduce this total.
- Reserve a 32 m radius for the Hearth, plus a 20 m wide approach up to the village. Try an 8 m traveled way with 6 m shoulders. Study a 2–3 m rise on new worlds with benches, spawn positions, the wagon and all eight players on walkable ground.
- Gold markers suggest 24 × 24 m starts, centered at x = ±44, ±80, ±116 and ±152 m, 22 m in front of the near edge. Players can choose any valid open land outside both public zones, subject to existing ownership and physical placement checks.

## Suggested first playable test

1. Use a fresh test world and inexpensive stand-ins. Walk from the fire through the market and back. Check the sightline, evening lantern route, Bramble's wagon, the mayor's morning tour, board and shops before moving any production fixtures. Keep the cutscene in PR #98 independently reviewable.
2. Protect the whole footprint from first build. Reuse the same shape for preview, host validation and ground paint. Before the mayor arrives, use boundary stones and a clear placement reason. With his arrival, reveal a continuous edging and a change in grass texture across the reserve. Introduce packed earth along active streets and cobbles around the shops. Leave future neighborhoods green until needed.
3. Audit existing worlds without writing to them. Eight candidate positions in the old rings overlap the red area (first 03–05 and outer 03–07). Check actual saved deed rectangles and all placed builds independently. Preserve existing rights and terrain. Reroute or skip conflicting public lots. Check the old town center and any first-night exceptions separately.
4. Benchmark 12, 50, 100 and 200 homes with eight players close together and spread across the map. Measure worst frame times, memory, late join and reload. Try simplified distant buildings and local NPC activity before increasing world size.

## Director decisions

Please review how the new open homestead rule should interact with the old deed rings and progression, where the existing town hall and request board belong, and whether the Hearth should rise on new worlds only. Keep the Bible and production terrain unchanged until Nick settles these choices. No Meshy work is needed for this test.
