# W2 · Whisperwood, the place

Follow the lane south from the Hearth. At the entrance to Market Street, turn right (west) and follow the dirt trail along the front of the district. It leaves the west end, crests the ridge and turns north toward two leaning stones, a lantern and the **Whisperwood** sign. Allow about 86 seconds on foot from the street entrance, or 40 seconds from the last lots. Beyond the gate, older trees crowd the trail, ground mist drifts between the trunks, and the light cools over the next 10 m.

Thornlings appear in packs of two or three. Farther along, look for a Mossback and aggressive boars. Gold wind-ups mark the future sword parry window. Dodge red wind-ups. F11 remains available in Testing in clear spots beyond the village and plots.

[View the route and all four encounter sites](../../screens/w2/market-route.png)

## Map and atmosphere

- `game/world/data/areas.json` defines the 120 m square, its display name, and the safe-side entrance at (-244, 35). The woods lie west of town, from (-312, -88) to (-192, 32). The gate faces south at (-244, 32). Turning the approach keeps the full forest and the whole district inside the map.
- The route meets the west edge at (-176, 102), using the same `public_zones.json` as #99. The gate is 68 m farther west. Even the entire forest stays over 40 m from a rectangle enclosing the district. The 11 m chase corridor runs south, with its nearest side 63 m west of the last lots. The open stretch belongs to the wilds. No new restriction on homesteads was added.
- `game/world/data/whisperwood.json` defines the trail, standing stones, sign, lantern, forest treatment, mist, and light blend. Entry asks the local music player for `Run - Whisperwood Explore`. While the track is pending, it logs the cue and the existing ambience continues.
- `game/world/data/critters.json` supplies four marked encounter zones, an eleven-foe cap, and individual respawns after 190–260 seconds. The wilds generator adds forest density and resolves encounter zones into the shipped `wilds.json`. Existing resource IDs remain stable along the trail.

## Leash, reset and recovery

The host starts encounters inside Whisperwood. A creature can pursue through the gate. It gives up beyond the 11 m entrance leash, walks home, and heals. After 70 seconds with the woods empty, remaining encounters reset at their spawn locations. The host logs each crossing as `area_entered` or `area_left` and saves the resident roster through the existing critter save.

Respawn takes players back to the Hearth. With dropped items enabled, a defeat inside Whisperwood puts the owner's satchel outside the gate on the valley side. A downed player can still be helped up in the forest.

## Checks

#99 owns the public land file. The boundary test checks the agreed dimensions before #99 lands and reads the current district data whenever present. High branches widen across the trail, with a ten-metre blend to cool grass, subdued sun and a 6–55 m fog range. The capture run stages both gold and red warnings at the first pack.

The headless suite covers the map, protected plots, natural spawn bounds, pursuit and healing, the empty-area reset, crossing events, and dropped satchels. The four-player run verifies live movement into the woods, a fight, a pursuit broken beyond the gate, and a saved satchel after a restart.

Earlier site, for comparison only. [Entrance](../../screens/w2/whisperwood-entrance.jpg) · [Forest trail](../../screens/w2/whisperwood-trail.jpg) · [Thornling pack](../../screens/w2/whisperwood-pack.jpg) · [Verification logs](../../screens/w2/verification.zip)
