# A29 • contact and defense study, 12 December

Source [guide, 0:27](https://www.youtube.com/watch?v=Vi0D5fxrTho&t=27s). Times are the player's presentation clock, stepped while paused. Dust obscures the blade. The enemy meter appearing or shortening is a proxy for contact. The player advanced by 16.7 ms per step early and 33.3 ms later, with repeated pictures. Do not treat the guide as simulation ticks or assume constant speed.

| Event | Observed in guide | Interpretation |
|---|---|---|
| Approach and windup | 27.81 approaching, 27.99 arm extended | No input display. Press-to-contact is unknown for all four. |
| Light 1 | 28.32–28.49 | First visible meter and recoil |
| Light 2 | 28.66–28.82 | ~0.34 s gap, return across body |
| Light 3 | 29.57–29.64 | ~0.87 s gap, low turn through dust |
| Light 4 | 30.56–30.66 | ~1.00 s gap, longer finish |
| String | ~2.2 s first to fourth on the edit | Four contacts. No fifth observed. Use the shorter playtest target. |
| Impact | At 29.57–29.66 the background upright shifts roughly 2 px horizontally in an 873 px player while the meter changes. No clear whole-screen hold. | Combined tracking and kick ~0.23% width. Isolated kick and actor freeze unknown. Start with 0.02 m light shake at 4 m and 0.033 s actor pause, both estimates. |
| Guard and counter | 3:47.094–3:47.160 raised diagonal across torso, flash by 3:47.194 | Also at 2:04.030–2:04.130 the arms turn across the torso over ~100 ms. Gold contact visible at 2:08.197. Already raised for at least 67 ms before the later flash. No separate shield, no visible press. Use our 80 ms raise and 100 ms release. |
| Dodge and block cancels | At 3:20.76 the cue flashes, by 3:21.42 the player disappears into motion, then reappears around 3:22.09 with a strike visible by 3:22.52. No input trace or earliest legal cancel observable. | Tune from contact, 0 ms light, 67 ms heavy. No claim of measured engine windows. |

## Studio priority

Local save at 10:26:59. No combo_timing directory or cancel_after fields in that snapshot. Preserve explicit cancel_after on later saves. The three-hit preset is separate from the four light buttons.

| F6 preset | Contacts (s) | Gaps (s) | Recovery (s) |
|---|---|---|---|
| Three-hit chain | swing .22, swing .42, swing .58 | .20, .16 | .45 |
| Spinning leap (3 spins) | swing 1.21, swing 1.38, heavy 1.55 | .17, .17 | .50 |
| Swing, swing, spell | swing .22, swing .42, spell 1.18 | .20, .76 | .50 |
| Combo 19 | swing .22 | — | .45 |

The four saved individual light contacts are .16, .14, .18, .28 s from each move start. Chaining on contact gives .76 s before impact pauses, much faster than the edited guide. Keep those timings and the longer last beat. All design numbers above are tuning choices where inputs or footage are inconclusive.
