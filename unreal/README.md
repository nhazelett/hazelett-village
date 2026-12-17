# Hazelett Village for Unreal Engine 5.9

The first migration step covers the Campfire co-op rules and preservation of existing world data. Keep the original game and the Hillstead art study separate.

## Workshop 01 · Advanced building (M4.3)

Open **B** and click Wood, Timber or Stone. **M** changes the material without leaving placement. Each tab shares the same twelve sockets and shortcuts. A stone foundation accepts timber walls, wooden panels and either roof style. Storey limits apply to the piece being placed, including the destination of stairs. Wood reaches two, timber three and stone four. All recipes use existing shared wood and stone. Reclaiming any piece returns its actual recorded cost. This build adds no claims or boundary stones.

**N** in placement mode opens the sign editor on a wall, window or entry. Give it a name of 1–24 characters. The first successful engraving crafts the shared kit for two wood and one stone. Later edits and removal are free. Any camper can change a sign. Signs face outward, attach to a specific piece, and disappear when it is reclaimed. The prototype renders plaques at their wall positions within 15 m. A world can have up to 128 signs. The server rejects stale changes and invalid text and logs carving_kit_crafted, building_named and sign_removed. A reclaim records removed_sign when applicable.

Version 5 reads earlier Campfire saves. It retains each stable ID and records the kit flag, sign text when present and the precise material recipe. Newer saves require the updated build. Keep a backup before migrating any existing world. The local network test in Tools/test_cabin.py accepts **4 --workshop** or **8 --workshop** for the mixed inn, a tower height check, contested foundation, guest sign editing, refund, door and restart. The scripted capture uses an isolated, pre-stocked village.

### Open building and flat roofs

**Owner decision, December 17, 2026.** Skip property claims. All players can build together anywhere on open land outside the designated village and bonfire reserves. There are no plot assignments, ownership gates or claim markers. This supersedes the old village-only rule and the proposed claim step for the Unreal port.

The village spans a 64 m radius around the origin. A separate 20 m bonfire radius protects future hearth upgrades even if the village moves or shrinks. World/wood.json supplies each center in saved X,Z metres. The host checks the complete horizontal footprint of every new piece on every storey with a 16 cm trim allowance. The map is now 220 m across. Existing buildings in old saves are retained, can be used or reclaimed, and grant no exemption for new construction.

Build mode displays the distance to open land inside a reserve. Walk outward until the entire preview clears the gold line. **F** selects a 2 m square flat roof (two wood in the Wood tab). Aim at a wall, pillar or another flat roof edge and press **R** to rotate the boards. Slopes and ridge caps remain available.

Launch Play-Campfire.cmd and choose **Host on this PC**. Gather wood before opening the kit with **B**. Click a piece or press **1–9**, **0**, **L** or **F**. Aim at the ground for a floor and its edge for a wall. Aim at a doorway post to fit a door. Use **R** to rotate, left click to place, the wheel to cycle and right click to reopen the kit. **B** exits. **E** uses a nearby door. Hold **X** while aiming at a piece in build mode to reclaim its original cost for the village.

- World/wood.json holds 36 prices, the kit recipe,, both protected circles and reserved green and town hall lots. The host supplies this table, validates socket, reach, height, clearance, overlap and supplies, and assigns permanent piece IDs. Grid spacing is 2 m and storey height is 2.4 m. Wood supports two storeys. The prototype caps the village at 2,048 pieces.
- Save schema 5 keeps object_changes and next_piece_id. Each placed piece records its builder and original payment. Removal erases the row and refunds the receipt. Door use persists open state. Host events include piece_placed, piece_removed, door_opened and door_closed. Builder IDs are receipts only.
- Run Tools/test_cabin.py with 4 or 8 for isolated local placement contention, all pieces, an upper landing, pickup, guest door, collision and full restart. The test upgrades a seeded version 3 world. Use 4 --budget 500 or 4 --budget 2000 for a single rendered host looking over static synthetic rows. This measures steady frame time after loading, excluding streaming, multiplayer traffic and live edits. --frames accepts an empty scratch frames directory for a scripted build.
- Temporary art uses engine shapes. Lanterns stay lit. Reclaiming a support leaves attached pieces in place. No structural collapse or automatic removal of neighbors.

## Gather 01 · Unreal M3

Use the separate Windows build. Choose **Host on this PC** to walk around, or run Play-4-Local.cmd for a four-window camp. Try the pine next to the pair of boulders about nine metres northeast of the fire. Press **E** or **left click** once within 2.75 m. A second press, opening the menu, walking away or changing the nearest target cancels the action. The host supplies a stone axe or pick and validates each hit at least 650 ms apart. Loose sticks and stones take one interaction. Stumps, rock damage and shared supplies survive reopening the same host folder.

### Clearing layers

- The host reads World/clearing.json at startup. The original nine 32 m sector cells retain their stable IDs on the flat Campfire floor. Cabin 02 extends the grid to 49 sectors on 220 m of ground. Two additional near-camp pines use clearing-pine-east and clearing-pine-west. Each sector has a unique name, number and cell. Keep the fire at the origin.
- Optional World/Drops/*.json files run in case-sensitive filename order with format 1 and an ops array. Each operation uses add, change or remove and a stable id. Add and change take fields as in docs/world-layers.md. Data is limited to 192 placements for this clearing. The host sends the resolved layout and live damage to all peers. Clients need no local copies of drops.
- Unreal save schema 3 retains v1/v2 players. The gathering object holds play_seconds, stockpile and sparse sites keyed by ID. Each site has kind and damage or regrow_at. Removed sites remain dormant. Default delays are 1200 seconds for trees and boulders and 600 seconds for loose items. Solid resource regrowth waits for players and buildings to clear the spot.
- Host events follow docs/event-log.md for gather_hit, tree_felled, rock_mined, item_picked_up and resource_regrown. All impact sounds are original synthesized PCM. All models here are placeholders. The original game, its saves and the separate Family Online 02 build remain separate.

### Verification

On a development build set CAMP_PACKAGE to the packaged Village subdirectory. Run `python -B Tools/test_gather.py 4` and `python -B Tools/test_gather.py 8` separately. The probes use isolated schema 2 worlds, real local clients, contested final strikes, invalid requests, a restart and an accelerated clock fixture. The eight-player run also exercises four loose pickups. No Steam accounts or invitations are used.

## Family online · awaiting two-PC testing

This separate Windows development build adds Steam friends to the Campfire menu. Start Steam before launching Village.exe. The host chooses **Host online**, presses **Esc**, and chooses **Invite friends**. The guest can accept from the overlay while at the title or choose **Find friends** and select the host. Use the same version and separate Steam accounts that are friends. No invitation goes out automatically. For offline local sessions use Play-4-Local.cmd.

The friends-only lobby uses the development App ID in DefaultEngine.ini. SteamSockets provides the online driver. Local sessions use the IP driver. The game filters friends' active lobbies by project tag, build and owner. Guests must belong to the lobby and be direct friends of its owner. The host keeps the online world in Saved/Worlds/family. Save version 2 preserves v1 local records and adds SteamID64 keys for online players. Keep these files and all logs private.

### Deferred family playtest

- [ ] Launch on two Windows PCs with separate Steam accounts. Verify that offline play remains available without Steam.
- [ ] Check discovery, invite acceptance and the refusal of unrelated lobbies, strangers and incompatible builds.
- [ ] Move both players, disconnect one guest and rejoin after changing the guest's name. Confirm saved position and color.
- [ ] Close the host, verify guest notice, restart and confirm both positions.
- [ ] Repeat with four and eight players. Check local save upgrade on copies. Keep online play unapproved until verified.

After a disconnect, choose **Rejoin last camp** while the same host and lobby are available. The host may need a moment to notice the old connection has gone. If the host restarted, use **Find friends** again. Automatic updates and host migration are outside this build.

### Network stability checks

Run `python -B Tools/play.py 4 --test --impaired --rejoin 2 --backup --capture` and `python -B Tools/play.py 8 --test --impaired --rejoin 8` separately. The local relay binds only to loopback. Each direction adds 50–100 ms of variable delay and drops one packet per block of 50. Real ping includes scheduling and processing time. The relay runs only in test worlds with Steam disabled.

Player 2 walks, sprints out, reverses and stops near the fire. Each peer measures the largest horizontal change in the visible model's position between frames, in centimeters, and the farthest it went from the fire. Compare those measurements at similar frame rates. The harness checks the sprint, final positions within 5 cm, drop counters, latency and reload. The four-player run also challenges an occupied seat. Headless samples do not measure rendering performance.

Every ten seconds CAMP_LINK reports ping, jitter, packet counts, loss and corrections. On the host, the peer number identifies a guest and corrections count movement discrepancies detected by the server. On a guest, peer 0 means the server and corrections count adjustments received. Detection and receipt counts may differ. These logs contain no Steam IDs in the CAMP_LINK lines. Treat full logs as private.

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
