# The Hearth and Market Street • phase 2

Read-only check of the active village on 11 December 2026, 8:19 pm ET save (schema 15). No game load, migration, recovery, backup restore or save. A local reader checked every saved deed, projected every placed part onto X/Z using the collision dimensions, including the open door and tilted bed, and compared the bytes and modification time before and after. Both were identical. No player identifiers, event history, world file or personal paths are included.

| Area | Existing overlaps | Action |
| --- | --- | --- |
| Saved homesteads | 0 | No deeds to move. Old deeds remain authoritative in other worlds. |
| Hearth, 32 m radius | 34 pieces | Keep all 31 cabin parts, one garden bed and road lamps 1 and 2. Keep the board, seats and wagon parking. |
| Approach outside the Hearth | 0 builds | The extension of the centerline *inside* the Hearth crosses the bed and the cabin. Do not drive a new road through this save. |
| Curved district | 0 builds | No conflict with the six shop sites or the first twelve cottages. |
| Existing civic center | 3 pieces | Road lamps 3 through 5 are in the center, outside all six individual lots. Skip a conflicting outline or lot. |
| Beyond the old center | 1 piece | Keep lamp 6. |

The 38 additions comprise 9 floors, 11 walls, one doorway, one door, 9 flat roofs, one garden bed and 6 hanging lanterns. No terrain pins. The duet has happened, the welcome hasn't. The first two lamp hooks are inside the new Hearth. Only a qualifying mission lamp or the accepted, unfinished fireside bench request can use the public-ground exception. Neither can override someone else's deed.

The old suggestions first-03 through first-05 and outer-03 through outer-07 overlap the reserve. Those eight are candidate positions, not eight claimed homes. Keep nine suggestions at first, twenty after both rings open. The new H survey also works beyond either ring.

## Rechecking a world

Run the standalone audit in a checkout with Godot 4.6.1. It takes an explicit JSON path and prints counts. It does not start the village or call WorldSave.

```powershell
godot --headless --path game --script res://world/zone_audit.gd -- "C:\path\to\world.json"
```

The local audit above used an independent reader of this save's piece types. The repeatable Godot command uses the game's own collision boxes for all pieces.
