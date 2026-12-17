# Hazelett Village for Unreal Engine 5.9

The first migration step covers the Campfire co-op rules and preservation of existing world data. Keep the original game and the Hillstead art study separate.

## Family Online 01 · awaiting two-PC testing

This separate Windows development build adds Steam friends to the Campfire menu. Start Steam before launching Village.exe. The host chooses **Host online**, presses **Esc**, and chooses **Invite friends**. The guest can accept from the overlay while at the title or choose **Find friends** and select the host. Use the same version and separate Steam accounts that are friends. No invitation goes out automatically. For offline local sessions use Play-4-Local.cmd.

The friends-only lobby uses the development App ID in DefaultEngine.ini. SteamSockets provides the online driver. Local sessions use the IP driver. The game filters friends' active lobbies by project tag, build and owner. Guests must belong to the lobby and be direct friends of its owner. The host keeps the online world in Saved/Worlds/family. Save version 2 preserves v1 local records and adds SteamID64 keys for online players. Keep these files and all logs private.

### Deferred family playtest

- [ ] Launch on two Windows PCs with separate Steam accounts. Verify that offline play remains available without Steam.
- [ ] Check discovery, invite acceptance and the refusal of unrelated lobbies, strangers and incompatible builds.
- [ ] Move both players, disconnect one guest and rejoin after changing the guest's name. Confirm saved position and color.
- [ ] Close the host, verify guest notice, restart and confirm both positions.
- [ ] Repeat with four and eight players. Check local save upgrade on copies. Keep online play unapproved until verified.

The transport, lobby and identity work does not cover impaired-network tuning, automated updates or host migration.

## Play locally on Windows

Build the VillageEditor Win64 Development target with Unreal Engine 5.9 and the components in `.vsconfig`. Set UE_59 to the engine installation folder if using a custom location. Open Village.uproject in game mode for the title screen. In a packaged Windows build, double-click Village.exe or Play-Campfire.cmd. The menu runs without Python or the editor. The separate multi-window and log scripts use Python 3.11 or newer.

Enter an optional local name (up to 16 letters, numbers, hyphens or underscores). Host camp starts the world. Open a second copy and select Join on this PC. Use a distinct name for each guest to reclaim a free saved seat. Blank names use the next available slot and its existing label. Names are for local play only. Press Esc to resume or leave. The host saves on return to the menu and guests see a closure notice.

- Open Play-2-Local.cmd or Play-4-Local.cmd to start a loopback host and guests. Each process has its own window and log. Close guests before closing the host. Join-Local.cmd requests slot 3 on a running local host and adds a separate guest log to that session. Each remaining player sees a five-second notice when a peer leaves or returns.
- Use WASD to walk, Shift to run, Space to jump, the mouse to orbit, V to change camera distance and Esc for the menu.
- The public project uses placeholder models. A developer with the private Hillstead assets can use `-CampOutfits` in game mode or `--outfits` with Tools/play.py. In solo play Tab switches dressed models locally. Each mesh loops a preview clip independent of movement. The character creator and cloth simulation are outside this test.
- Campfire keeps its own world under Saved/Worlds/campfire. Never point it at a Godot world. Open-Logs.cmd creates a local archive for the latest numbered session. Each local player logs their role, active slots, frame rate and ping every ten seconds. Headless frame rates measure the test loop only. Inspect logs for personal information before sharing.

## Standalone Windows build

Use Unreal AutomationTool BuildCookRun with the Village project, Win64 Development, build, cook, stage, pak and archive, and the /Engine/Maps/Entry map. The private Grove preview is excluded. Run `python -B Tools/prepare_package.py <Windows-folder>` against the archived Windows directory. Keep Village.exe with the Engine and Village folders. Each build uses its own Saved directory.

## Unreal network verification

Run `python -B Tools/test_menu.py` for the rendered title screen and pause check with three headless guests. It drives the same actions as the buttons, verifies that the menu leaves the world untouched, and checks host shutdown and saved names. To run these tests on the standalone game, set CAMP_PACKAGE to the archive's Windows/Village folder for the test process.

After building, run `python -B Tools/play.py 4 --test --rejoin 3 --backup` and `python -B Tools/play.py 8 --test --rejoin 8` separately. These tests create isolated local worlds under Saved/Tests. The host and guests must see the roster and agree on guest 2's movement within 5 cm. The test closes the processes, reopens the world and compares positions. The rejoin test restarts one guest on the same host and checks every other participant for exactly one departure and return. Add `--capture` to render the host and record both notices under Saved/Screenshots. The backup test uses an independent damaged save fixture. These scripted checks exercise local IP connections only.

## Verification

Run these from this folder with Python 3.11 or newer and a C++20 compiler.

- `python -B Tools/test_world_bridge.py` checks the two supported world formats, player coordinates and invalid inputs.
- `python -B Tools/test_sessions.py` checks reconnect log grouping and archive contents.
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
