# v0.5.1 save

Godot 4.6.1 wrote these files while running Hazelett Village v0.5.1 at commit `4915aadf3f0c47256e82536f9516533bf51b6457`. Four local ENet players joined a disposable post-duet world, claimed land, placed a floor, felled four clearing pines and restarted the host. The scenario staged their positions and used the game's normal host interaction and gathering requests.

The A18 regression copies both files into an isolated profile, opens the world, saves again and reloads it. It compares deed centres, player records, buildings, stockpile, harvest state, Hearth progress and the original event-log prefix.

