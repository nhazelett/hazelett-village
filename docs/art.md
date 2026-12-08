# Art track

Runs alongside the gameplay milestones. Visual standard: `docs/concept.png`. Original assets only (no ripped or third-party packs unless Nick approves).

## Sources
- **Buildings, props, nature:** scripted Blender (Python). Chunky low-poly, flat colors. Scripts live in the repo so sets can be rebuilt.
- **Characters, animals, monsters:** AI 3D generation (Meshy or Tripo, chosen after a test) from our own concept art and prompts, cleaned up in Blender to the style.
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
