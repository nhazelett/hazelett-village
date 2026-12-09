# World event log v1

The host appends one UTF-8 JSON object followed by a newline to `user://worlds/hazelett/events.jsonl` and flushes it immediately. The same file continues across restarts and save recovery. File order is event order. Multiple events can share a timestamp.

| Field | Type | Meaning |
| --- | --- | --- |
| `v` | integer | Event format version, currently 1. Independent of the save schema. |
| `ts` | string | UTC time in ISO 8601 form, for example `2026-12-08T22:00:00Z`. |
| `game_day` | integer | In-world day. M1 writes 0. |
| `actor` | string | Local player ID such as `local-3`, the exact decimal SteamID64 string online, or `world` for world events. Older online entries retain their original `online-slot-N` actor. |
| `verb` | string | One of the actions below. |
| `target` | string | World name for session events, or the stable object ID for placement events. |
| `pos` | array or null | Position in metres in Godot x, y, z order. Player events use the body centre. Object events use the placement position (the previous position on removal). World lifecycle events use null. |
| `details` | object | Additional fields for the verb. May be empty. |

| Verb | When written | Details |
| --- | --- | --- |
| `world_created` | A new world starts, including after both saves fail recovery. | Empty object. |
| `world_loaded` | The host accepts a supported saved world. | `source` is `world.json` or `world.json.bak`. `bytes` is the size of that file. |
| `player_joined` | The host spawns a player, including its own character. | Current `name` and numbered `slot`. |
| `player_left` | A character leaves or the host closes the world. | Current `name` and `slot`. Position is the host's last accepted pose. |
| `world_saved` | The host successfully publishes a snapshot. | `bytes` is its size. `reason` is `created`, `migration`, `autosave`, `host_quit`, or `shutdown`. |
| `object_added` | Host places an object. | `sector` number and resolved placement in `object`. |
| `object_changed` | Host changes a placement. | Destination sector and complete resulting placement. |
| `object_removed` | Host removes a placement. | Previous sector and an empty `object`. |

New rows include milliseconds in their UTC timestamps. Existing second-resolution rows remain valid. Placement events are delivered to guests exactly as logged. [World layer format](world-layers.md)

```json
{"v":1,"ts":"2026-12-08T22:00:00Z","game_day":0,"actor":"local-3","verb":"player_joined","target":"hazelett","pos":[2.5,0.94,-3.0],"details":{"name":"Player 3","slot":3}}
```

Readers should tolerate additional detail fields and skip unfamiliar verbs. A change to an existing field's type or meaning requires a new format version. Failed saves and refused loads appear in the host's instance log.
