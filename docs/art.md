# Art track

Runs alongside the gameplay milestones. Visual standard: `docs/concept.png`. No ripping from other games. Free public-domain (CC0) packs are allowed. Every asset, tool and library must allow commercial use (the game may be sold someday). Record the source and license of every third-party asset in `art/CREDITS.md`.

## Sources
- **Buildings, props, nature:** scripted Blender (Python). Chunky low-poly, flat colors. Scripts live in the repo so sets can be rebuilt.
- **Characters, animals, monsters:** start with CC0 packs that match the chunky low-poly look (e.g. Quaternius characters + Universal Animation Library, CC0, Godot-tested). A paid AI 3D tool (Meshy front-runner, ~$20/mo approved in principle) only for custom pieces like the beast, and only after M1 proves movement and controls.
- **Style kit:** one shared palette texture, flat shading, warm point lights, dusk sky and fog in Godot. Everything uses it.

## Characters
One base settler, two builds, one shared skeleton. Swappable heads, hair, beards, tops, bottoms; colors for skin, hair, clothes. First animations: idle, walk, run, jump, chop, swing, carry. "Make your settler" screen saves the look per player ID.

## Steps
1. A1 Style kit (after M1): palette, dusk lighting, fog, sky on the M1 clearing.
2. A2 Woods and camp (with M3): pines, rocks, campfire, logs, stumps.
3. A3 Settler + creator (with M3/M4).
4. A4 Cabin kit (with M4).
5. A5 The beast (with M5).
6. A6 Animals (with M9): dog, chickens, goats.

## Rules
- Source files plus the generating script or prompt committed under `art/` with exported `.glb`.
- Budgets: ~3-5k tris per character, <1k per prop.
- Each batch ships with an in-game gallery scene; Claude sends Nick screenshots for approval.
