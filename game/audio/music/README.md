# Campfire music stems

Made on Nick's paid Suno Pro plan (commercial use OK). One file per musician; play all parts of a song in sync from a shared clock, each from its musician's position (see docs/milestones/M4.5-first-evening.md, Audio).

| File | Song | Part | Plays from | Suno stem id |
| --- | --- | --- | --- | --- |
| first_embers_banjo.ogg | [Campfire - Quiet] First Embers (v2), take B (5d510577-3f5c-4755-bc73-5b19df2d604f) | banjo (guitar stem) | Bramble | ed4562d9-de97-434e-a744-c4bad01b9fba |
| two_old_friends_banjo.ogg | [Campfire - Warm] Two Old Friends, take 2 (539fc753-e386-4c05-bab2-f16ea0c3c324) | banjo (guitar stem) | Bramble | 7e79800a-ce47-45b8-9786-07305a774944 |
| two_old_friends_fiddle.ogg | same | fiddle (strings stem) | Clem | b2334817-82dc-4ecf-beaf-c2ed60ab68a2 |

Night one (Bramble alone): first_embers_banjo loops. After the wagon: two_old_friends banjo + fiddle together, then alternate both songs (First Embers stays banjo-only until more parts are added). Other parts (drums, bass, whistle) exist in Suno and get added as those musicians arrive.

## Area music

| File | Song | Suno id | Notes |
| --- | --- | --- | --- |
| into_the_whisperwood.ogg | Into the Whisperwood, take A | 2b881ed4-2a7f-4c9c-902d-8b2c653cee7e | 6/8, 72 bpm |
| into_the_whisperwood_b.ogg | Into the Whisperwood, take B | 89f5e5de-042b-4b41-a8ed-d863b6e5670a | 6/8, 72 bpm |
| into_the_whisperwood_c.ogg | Into the Whisperwood II, take C | 813f266a-a7a9-4ecb-8969-fe0a18dcf019 | 6/8, 78 bpm |
| into_the_whisperwood_d.ogg | Into the Whisperwood II, take D | d3907494-3744-4786-ab35-e92d6a826373 | 6/8, 78 bpm |
| thorns_in_the_dark.ogg | Thorns in the Dark, take 2 (Nick picked 2026-12-27) | d07967bc-ab1e-4803-8de8-6147576df722 | small fights, 155 bpm (two per 77.5 bpm beat), Unreal only |
| bramble_and_blade.ogg | Bramble and Blade, take 2 (Nick picked 2026-12-27) | bcc58c8f-234c-4ead-a70a-4c6cf27592f9 | big fights and Mossbacks, about 146 bpm, Unreal only |
| one_more_log.ogg | One More Log, take 2 (Nick picked 2026-12-27) | a68c8dde-58d6-4301-b587-220545f2be66 | the lit campfire on a Deep Wood trip, -20 LUFS, Unreal only |
| under_the_ringed_moon.ogg | Under the Ringed Moon, take 2 (Nick picked 2026-12-27) | 051e2914-6bdf-49d6-aa33-45977f2149ac | village nights away from the fire, -20 LUFS, Unreal only |
| the_long_way_home.ogg | The Long Way Home, take 2 (Nick picked 2026-12-27) | a98cc171-ebb3-4432-983b-ede9dea4ad43 | the way back from a won Deep Wood trip, -20 LUFS, Unreal only |

Whisperwood shuffles these (`whisperwood.json` music.streams): every track once per round, never the same twice in a row, a 6-16 s quiet rest between, 2 s fade when you leave. Nick approved all four (2026-12-12). Converted from WAV with a 1.5 s fade in, 4 s fade out, loudness -18 LUFS, Vorbis q5. Add a track = drop the .ogg here and list it.

## Daytime valley music

| File | Song | Suno id |
| --- | --- | --- |
| morning_over_hazelett.ogg | Morning Over Hazelett, take A | dc8e8b01-ac75-45bd-946b-ad03d45c97da |
| morning_over_hazelett_b.ogg | Morning Over Hazelett, take B | 5093ae61-17a2-466e-9908-a4c72bd900fa |
| long_afternoon.ogg | Long Afternoon, take C | 5974ef65-4e0e-4983-be57-813aa5800f5b |
| long_afternoon_b.ogg | Long Afternoon, take D | ce73deaa-9c02-4b5c-aa18-f8ae7b78acfd |
| open_country.ogg | [Village - Adventure] Open Country, take A (Nick picked 2026-12-20) | 041aaf83-aac0-4eea-8694-49137d07a03c |
| timber_and_stone.ogg | [Village - Adventure] Timber and Stone, take A (Nick picked both 2026-12-20) | 25374400-e5a9-4d6c-a0a1-461e2b5ca057 |
| timber_and_stone_b.ogg | [Village - Adventure] Timber and Stone, take B | 4cb85f89-80d8-43f7-b503-2776fe5a3d35 |
| over_the_next_hill.ogg | [Village - Adventure] Over the Next Hill, take B (Nick picked 2026-12-20) | 49c1a9dc-1b07-4aa7-9bc3-f6ca3b2ada90 |
| barley_wind.ogg | [Village - Adventure] Barley Wind, take 1 (Nick kept both 2026-12-27) | bbead810-6897-44b4-94db-00124f7b86d8 |
| hearth_of_hazelett.ogg | Hearth of Hazelett, take 1, title screen theme (Nick kept both 2026-12-27) | 476db1c6-4ed7-4fd7-ad03-55166672347f |
| hearth_of_hazelett_b.ogg | Hearth of Hazelett, take 2 | 7fddf21b-b99e-4d3a-bedf-2a7da37d797a |
| barley_wind_b.ogg | [Village - Adventure] Barley Wind, take 2 | 95b04f57-55c5-4273-838a-557fc4c66bae |

`game/world/sky/day_music.gd` + `game/world/data/valley_music.json`: plays only by day after the Mayor's morning, softly (-9 dB under the band, -20 LUFS files), shuffled with 20-45 s quiet gaps, no new song late in the day, 7 s fade out at dusk before the band gathers, first song a few seconds after dawn, dips 10 dB while someone talks or a scene plays, silent inside Whisperwood.
