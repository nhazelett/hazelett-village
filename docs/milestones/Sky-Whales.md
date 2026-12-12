# Whales above the valley

A mother and one calf cross the daytime valley. Listen for the long call and the higher reply. The smaller whale falls behind, beats its fins faster, climbs to the mother's shoulder and glides alongside her. The world continues. The camera stays in your hands.

## See it in a minute

1. Host a village with testing tools enabled (or launch with `--dev`). Stand under open sky by the Hearth. Daylight gives the best view.
2. Press **Shift + J** between flights. Look up and slowly turn. The pair approaches from the west, crosses the clearing and heads east. The closest pass is about twenty seconds after the shortcut. Other players can watch from their own positions.
3. This preview leaves the clock and the first sighting untouched. Joining during the preview picks up the same flight. It ends by itself. The host cannot start a preview within 65 seconds of a natural crossing.
4. For a natural crossing, play after the Mayor's welcome. In an open space, keep either whale near the centre of the screen for a moment. Once someone has seen the family, press **H** near the fire and choose **Whales above the valley**. Use **Moment** to see them up close. Try pausing, scrubbing, orbiting and saving a postcard.

## Frequency and ownership

- One 90-second pass on one of the middle three days in every five-day span. The first possible day is the day after the welcome. The start is 83–100 seconds after sunrise. The village's saved clock and the time of its welcome determine each crossing, including after a restart.
- Both animals share one path evaluation on every machine. Their transforms and the shader clock can be recovered from a single time. Neither model has collision, game AI, loot or an individual network stream.
- A player needs a clear sightline to either animal below the cloud layer, within 165 metres and within about 24 degrees of the centre of the active gameplay camera for 1.25 continuous seconds. A player who is down, watching a scene or looking away cannot record a sighting. Trees and structures with a blocking collider interrupt the sightline. The ground check uses the game's collision geometry, so decorative leaves without collision can still obscure the view.
- The camera check runs locally. Only a notification crosses the network. The host checks identity, life state, distance, the live schedule and the album before writing `wonder_witnessed` with target `sky_whales` and a `flight_time` in seconds. Camera direction stays private. A second observer, a later flight and a reload all leave the first recording intact.
- The viewer starts near the family, then floats up to the pair. The album restores the two animals and their calls on the recorded clock. The landscape, weather and time of day stay live, so a replay at night shows the current sky. Other players keep playing. A viewer watching any recording hears no second live flyover.

## Art and audio

The original [Meshy pair](../../game/art/meshy/README.md) from #53 is unchanged. The mother is 28 m long and the calf is 9.6 m. Each uses the source texture, its own shoulder and fluke proportions, a travelling tail stroke and flexible fin tips. The surface normals follow the deformation. Banking and heading use the same flight path in the game and the album. The meshes cast shadows through the existing directional light. Shadow range and quality follow the renderer.

The mother turns toward her calf as she calls. The calf answers with a smaller bank of its own. They coast for a moment before the climb. The six original call phrases use pitch curves, harmonics, breath noise and short echoes. They are synthesized on a worker, then reused as positional audio on the Effects bus. Daytime valley music dips during the passage. No online services or new art downloads are needed.

The sighting check uses the active depth fog so a distant pair hidden in Whisperwood cannot spend the first sighting. In the album the camera swings around to see both faces, settles above the valley and pans after them. The listener follows the album camera and returns to the player on close.

## Repeatable checks

- GUT tests cover timing across fifty spans, independent motion, memory round-trip and invalid replay times.
- `tools/verify_whales.py` advances a disposable world's real clock. Four Family processes test looking away, a late arrival, a guest sighting, a restart, another flight and replay pose agreement.
- `tests/network/whale_capture.tscn` checks the same save in the rendered village, including the player camera and the return from playback.
- `tests/network/whale_reel.tscn` renders 30 seconds at 24 fps with review cameras, the same whale code, real terrain, sky, clouds and mountain dressing. The review omits the ground-level village and HUD. `tools/whale_reel.py` mixes the same call stems directly into the review, without the gameplay listener's spatial attenuation. The workflow contains the exact commands.
