# Smoke Memories

A family can watch an old moment together or catch up later. Each viewer directs their own camera. Time, animals and everyone else's play continue in the live village.

## Nick's five-minute test

1. Gather at the Hearth. Press **M** within 4.6 metres of the fire. The prompt follows the player's key binding.
2. Choose **Keep this moment**. Walk around, jump, and let someone else join. Give it 30 seconds to finish. The first snapshot is available right away.
3. Return to the fire and choose **Watch**. Use **Space** or **Pause**, drag the timeline, then choose **Moment** to return to the instant the memory was made.
4. Drag the view to turn the camera. Use the wheel to zoom. Choose **Postcard**. Return to the album and choose **Postcards** to open the folder of pictures on this computer.
5. As host, **Pin** a favorite. Everyone should see it at the top of the album. Leave the world and reopen it with a guest. Check the same favorite and play it again. The players' clothes, names and builds belong to that moment. The village looks as it does today.
6. **Escape** goes back one step. **M** closes the viewer. The camera, HUD and controls return to the live player.

Bramble's firewood, cabin, garden and lantern road milestones each save automatically on first completion with this feature installed. Old accomplishments have no recorded poses. A family that already finished the missions can start with **Keep this moment**.

## From the Family test

These in-game frames come from the saved test village. The Family harness placed three players near the fire, a fourth arrived later, and a second memory caught all four together.

![A fourth player arrives at the Hearth](screens/smoke/late-arrival.jpg)

![Four players in the same memory](screens/smoke/manual-2.jpg)

![The first firewood replay](screens/smoke/embers.jpg)

## Recording and ownership

The host samples poses on the existing 20 Hz movement tick. A rolling buffer holds up to 30 seconds before a mark. The host writes a playable snapshot immediately and adds up to 30 seconds after the mark. The host compresses completed recordings on a worker thread. A normal early shutdown waits for that work and saves the available ending. An abrupt exit can lose the ending. Players arriving or leaving appear only in frames where they were present.

- Each world has its own `smoke/` folder alongside `world.json`. The save schema and the event row format stay the same. A fresh world starts with an empty album.
- The first pass allows 64 manual memories plus the four story moments. The family shares a 30-second interval between manual captures. A full album keeps the old pictures and clips. There is no automatic eviction.
- `favorites.json` records the host's picks for the family independently of each clip. A future Chronicle can read these picks. This pass shows them in the album.
- Each `.smoke` file has an HSM1 header, a small card, a Zstandard-compressed record and a SHA-256 checksum. Reads are bounded to 2 MiB packed and 8 MiB expanded. A broken clip can be skipped without affecting the world. Writes use a temporary file and rename.
- Clips contain display names, colors, appearance, positions, facing, animation clocks, tool motion and selected world effects. Cast numbers replace account identifiers. Voice, chat, raw input and screen video are never recorded.
- Guests get the catalog on join. The host checks position and player state before accepting Keep or Watch. Guests fetch only the requested recording over paced reliable messages. Pins are host-only.
- Host event logs include `memory_marked`, `memory_saved`, `memory_opened` and `memory_favorite`. Local controls and PNGs in `user://Memories` stay on the viewer's machine.

## Playback limits

Ghosts have no player identity, collision, input or gameplay callbacks. They replay animation clips and two-handed tool poses with event-timed sparks and drifting mist. The current terrain, structures, villagers, animals, lighting and ambient sound remain live. The viewer does not recreate every procedural combat pose, particle or old world state. A player downed during playback exits the album.

## Verification

- GUT covers the recording window, overlapping marks, rejoin, capture-time appearance, aliases, early close, an eight-person minute, invalid paths, damaged records, versions, favorites and world isolation.
- `tools/verify_smoke.py` uses the Family harness with separate host and guest processes. Three players finish the first firewood request. A guest keeps a memory. A fourth joins late. The host closes early, reopens, and all four compare the same recording. A second capture runs the whole minute. One guest watches while a different guest changes their live player card. The saved cast stays the same. The test checks the stockpile, reward flags, mission count, album, permissions and event log.
- The **Smoke Memories** check uses Godot 4.6.1 with an isolated profile and renders the saved clips in the game. Its artifact contains test logs, the Hearth album, real replay frames and a postcard. See `.github/workflows/smoke-memories.yml` for the exact setup.
