# A16: Hearth nights (v0.4.9, coded by Claude)

Nick picked "Villagers fill the Hearth at night". After the Mayor's welcome the village keeps a daily rhythm.

## Behavior
- Day: Bramble stands beside the family's garden bed nearest the fire (the one built for his mission 3), or by the request board if there is none. Clem stays by her parked wagon. The Mayor makes his rounds (old route, now `village_morning.gd mayor_route`). Baxter: unchanged.
- Dusk: in the last 24 s of each day (`hearth_nights.gd WALK`) they walk to the fire. Paths come in from just outside each seat and go around the circle when the straight line would pass the pit (`route()`); a test checks nobody gets within 1.85 m of the fire.
- Night: Bramble and Clem sit on their own benches and the band plays; the Mayor sits on the level 2 log bench `bench_e`; Baxter lies by a player at the fire (unchanged).
- Dawn: the same walk in reverse during the first 24 s of the day.
- Day one: everyone stays at the fire for the Mayor's speech, then heads off 6 s after it ends.
- The band now plays only while everyone is gathered (`gather() >= 1`) once the village is welcomed. Before the welcome (first evening) nothing changed.

## Code
- `game/world/evening/hearth_nights.gd`: pure functions of the shared play clock and synced state (`gather`, `seat`, `garden_spot`, `day_spot`, `villager`, `live`, `route`, `along`). No new network messages: host and clients compute the same spots.
- `village_morning.gd`: `mayor_at()` now goes through `mayor_state()`, which blends the day route with the night seat. `net_transport.gd nearby_speaker()` uses the live Bramble/Clem spots, so talking works wherever they are.
- `morning_view.gd`: the Mayor sits (seat drop from his hips) and plays one clip per frame (switching Idle/Walk every frame restarted the clip).
- `evening_view.gd _nightly()`: moves Bramble and Clem and switches sit/walk poses.
- Tests: `tests/test_hearth_nights.gd`. Shots: seed with `seed_mayor.tscn` into a disposable profile, then `tests/network/nights_capture.tscn -- --autojoin --instance=1` under xvfb.

## Rules for later work
- New villagers join the nightly gathering by adding their id with a day spot and a seat (musicians use the level 6 seats `seat_mags`, `seat_tobin`, `seat_wren`).
- Keep it deterministic from the clock; never sync per-frame villager positions.
- Night is `village_morning.night()`; the sky, Baxter and this all agree.
