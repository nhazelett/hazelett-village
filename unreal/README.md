# Hazelett Village for Unreal Engine 5.9

The first migration step covers the Campfire co-op rules and preservation of existing world data. Keep the original game and the Hillstead art study separate.

## Verification

Run these from this folder with Python 3.11 or newer and a C++20 compiler.

- `python -B Tools/test_world_bridge.py` checks the two supported world formats, player coordinates and invalid inputs.
- `python -B Tools/test_parity.py ../game` compares slot colors and movement settings against the game.
- Compile and run `Tests/CampRulesTest.cpp` to exercise the native slot and position helpers for four and eight players. These checks do not create network peers.

## Private input files

- `python -B Tools/audit.py ../game` writes an ignored inventory to `Local/asset-inventory.json`. It hashes source files and checks JSON and GLB headers. It excludes generated imports, add-ons and tests. It does not certify art approval or rights.
- `python -B Tools/world_bridge.py <world-folder>` reads world.json and events.jsonl in memory. It checks their byte-for-byte round trip and leaves both files untouched. With the game closed, an optional `--archive <new-path.zip>` writes a new private backup outside the source folder. The archive preserves the original files, checksums, a version 19 document and a separate player pose table. The tool refuses overwrites.
- Keep archives, local manifests, editor caches, debug traces and player data out of source control. A transferred data field still needs the corresponding gameplay code before it can be used in Unreal.

## Migration tracking

Preserve IDs, history, original saves, one body per sex, the eight-player cap and host ownership. Keep F8 available for reports. Use the existing design documents for decisions.

| Area | Evidence required before switching |
| --- | --- |
| Local campfire | Independent host and guests, orbit camera, run and jump, colors and names, rejoin, host exit, recovery, session logs and four-window test |
| Family sessions | Steam identity, invites, transport, eight players, latency, reconnect and updates |
| Persistent world | Terrain, authored sectors and IDs, gathering and regrowth, shared storage, building, supports, gardens and farm state |
| People and movement | Approved character assets and wardrobe, creator, animation, expression, traversal, camera and interactions |
| Story and village | Opening, encounters, dialogue, story days, quests, NPC schedules, cutscenes, save gates and replay |
| Combat and wildlife | Equipment and mastery, opponents, combos, health, respawn, wandering animals and effects |
| Presentation and support | Title, preferences, controls, world lighting, ambience, sound, memories, practice tools, reports, packaging and updates |

A port is ready only after the corresponding gameplay runs on the host and clients, survives save and reload, and passes the project's acceptance checks.
