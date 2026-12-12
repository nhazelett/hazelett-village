# Smoke Memories

A family can watch an old moment together or catch up later. Each viewer directs their own camera. Time, animals and everyone else's play continue in the live village.

## Nick's five-minute test

1. Gather at the Hearth. Press **H** within 4.6 metres of the fire. The prompt follows the player's key binding.
2. Choose **Keep this moment**. Walk around, jump, and let someone else join. Give it 30 seconds to finish. The first snapshot is available right away.
3. Return to the fire and choose **Watch**. Use **Space** or **Pause**, drag the timeline, then choose **Moment** to return to the instant the memory was made.
4. Drag the view to turn the camera. Use the wheel to zoom. Choose **Postcard**. Return to the album and choose **Postcards** to open the folder of pictures on this computer.
5. As host, **Pin** a favorite. Everyone should see it at the top of the album. Leave the world and reopen it with a guest. Check the same favorite and play it again. The players' clothes, names and builds belong to that moment. The village looks as it does today.
6. **Escape** goes back one step. **H** closes the viewer. The camera, HUD and controls return to the live player.

## What makes a memory

**When the fireflies joined in** happens once per village. After the Mayor's welcome, the first time at least two of the same players spend eight continuous seconds by the fire at night while Bramble and Clem play *Two Old Friends*, a flight of fireflies rises around the band. The host records that gathering. Playback brings the musicians, song and lights back at the original point in the music. The album still accepts moments the family chooses by hand.

The welcome scene, the solo tune, passing through the clearing, completing a routine mission, selecting gear, defeating ordinary creatures and seeing everyday fireflies all leave the album alone. Old saves start with an empty album. There is no retroactive capture.

### Whales above the valley

The first person to watch the mother or calf crossing the open sky earns one memory for the whole village. It includes the time along the flight, so both bodies and their voices follow the recording through a seek. See [Sky whales](Sky-Whales.md) for the encounter and camera tests.

### Hooks for upcoming features

The duet and sky whales have live producers. The remaining rules are tested against example events for future systems. When a feature is ready, the host should write the event once the deed is complete or the player has seen the wonder. Include the player's stable actor ID, a three-coordinate position and the stable content ID as the target. Use the display name in `details.name` when needed. Keep testing and debug events marked as such. For future visual wonders the owning system will also need to supply the replayable effect.

| Host event | What qualifies | How often |
| --- | --- | --- |
| `boss_defeated` | A real boss victory. A `critter_killed` row with an explicit boss flag and species also works. | First defeat of that boss in the village |
| `weapon_found` | The family actually obtains a weapon whose rarity is rare, epic or legendary | First discovery of that weapon in the village |
| `profession_awarded` | A player officially receives their profession | First calling per player |
| `magic_awakened` | A player gains their first magic ability | First awakening per player |
| `wonder_witnessed` | A player witnesses `sky_whales`, `glowing_deer` or `firefly_swarm` | Once per wonder per village |

A boss respawning, a rare drop repeated under a new loot ID, changing a player name, or changing jobs cannot make a second copy of the same first. The host hashes personal keys with the world's creation stamp. Full account IDs stay out of the clips and album.

## From the Family test

This frame is from a saved test village. Three players heard the duet and a fourth arrived later. The full-resolution album, late arrival, four-player portrait and postcard are in the Smoke Memories test artifact.

![When the fireflies joined in](screens/smoke/song-bloom.jpg)

## Recording and ownership

The host samples poses on the existing 20 Hz movement tick. A rolling buffer holds up to 30 seconds before a mark. The host writes a playable snapshot immediately and adds up to 30 seconds after the mark. The host compresses completed recordings on a worker thread. A normal early shutdown waits for that work and saves the available ending. An abrupt exit can lose the ending. Players arriving or leaving appear only in frames where they were present.

- Each world has its own `smoke/` folder alongside `world.json`. The save schema and the event row format stay the same. A fresh world starts with an empty album.
- The first pass allows 64 manual memories. Automatic firsts have their own slots. The family shares a 30-second interval between manual captures. The Keep button waits until the current recording finishes. The host enforces the same rule for simultaneous requests. A full album keeps the old pictures and clips. There is no automatic eviction.
- `favorites.json` records the host's picks for the family independently of each clip. A future Chronicle can read these picks. This pass shows them in the album.
- Each `.smoke` file has an HSM1 header, a small card, a Zstandard-compressed record and a SHA-256 checksum. Reads are bounded to 2 MiB packed and 8 MiB expanded. A broken clip can be skipped without affecting the world. Writes use a temporary file and rename.
- Clips contain display names, colors, appearance, positions, facing, animation clocks, tool motion and selected world effects. Cast numbers replace account identifiers. Voice, chat, raw input and screen video are never recorded.
- Guests get the catalog on join. The host checks position and player state before accepting Keep or Watch. Guests fetch only the requested recording over paced reliable messages. Pins are host-only.
- Host event logs include `hearth_song`, `memory_marked`, `memory_saved`, `memory_opened` and `memory_favorite`. Local controls and PNGs in `user://Memories` stay on the viewer's machine.

## Playback limits

Ghosts have no player identity, collision, input or gameplay callbacks. They replay animation clips and two-handed tool poses with event-timed sparks and drifting mist. The village keeps its current terrain, structures, animals and lighting. For a recorded duet the viewer hears the saved part of the song in place of the live band. Leaving restores live sound. The viewer does not recreate every procedural combat pose, particle or old world state. A player downed during playback exits the album.

## Verification

- GUT covers which moments qualify, the recording window, overlapping marks, rejoin, capture-time appearance, aliases, early close, an eight-person minute, invalid paths, damaged records, versions, favorites and world isolation.
- `tools/verify_smoke.py` uses the Family harness with separate host and guest processes. Three players finish the first firewood request without generating an entry. A separate fixture starts after Clem arrives. Daytime and solo listening create no entries. The group stays together for a nighttime duet and the village saves exactly one. The live fireflies appear on all three screens. A guest tries to save the same moment, and the album stays at one entry. A fourth joins late. The host closes early, reopens, and all four compare the same recording. After the restart a guest keeps a separate moment for the full minute. One guest watches while a different guest changes their live player card. The saved cast stays the same. The test checks the stockpile, reward flags, mission count, album, permissions and event log.
- The **Smoke Memories** check uses Godot 4.6.1 with an isolated profile and renders the saved clips in the game. Its artifact contains test logs, the Hearth album, real replay frames and a postcard. See `.github/workflows/smoke-memories.yml` for the exact setup.
