# Make your settler

[Creator and Windows preview build](https://github.com/nhazelett/hazelett-village/actions/runs/48939688165) · [Player card, mouse input and multiplayer tests](https://github.com/nhazelett/hazelett-village/actions/runs/48939688181/job/150521350752) · [24 silhouette checks](framing.txt) · [Windows timings](timings.txt)

## Windows on the family PC

![Ponytail in the live mirror](windows-720.png)

[Full HD Windows capture](windows-1080.png)

All shots came from the game. A second camera sees the same moving rig through a 228 × 544 viewport. [The exported study](https://github.com/nhazelett/hazelett-village/blob/546e327cd4619f9d1211fa1da9dcfce7781ecc8d/tests/network/porch_study.gd) turns the character for 240 frames per case, first with the live mirror and then with its camera stopped. Each case has a warm-up. The measurements below span three runs with VSync off on a GeForce RTX 3050, using the Windows release export with dummy audio.

| Window | Median with live mirror | Median with still mirror | 95th percentile with live mirror |
| --- | --- | --- | --- |
| 1280 × 720 | 5.40–6.16 ms | 5.26–5.87 ms | 6.24–8.84 ms |
| 1920 × 1080 | 5.85–5.97 ms | 5.32–5.58 ms | 8.09–10.24 ms |

All six live samples stayed under the 16.67 ms target at the 95th percentile. Timings cover rotation after loading on this PC only. Two of the first three runs logged audio still in use on exit. The follow-up only changes how the preview opens and quits.

## Braid and silhouettes

| Build | 1280 × 720 | 1920 × 1080 |
| --- | --- | --- |
| Balanced | [![Balanced 720](default-720.png)](default-720.png) | [![Balanced 1080](default-1080.png)](default-1080.png) |
| Full | [![Full 720](big_belly-720.png)](big_belly-720.png) | [![Full 1080](big_belly-1080.png)](big_belly-1080.png) |
| Lean | [![Lean 720](tall_lean-720.png)](tall_lean-720.png) | [![Lean 1080](tall_lean-1080.png)](tall_lean-1080.png) |
| Face | [![Face 720](face-720.png)](face-720.png) | [![Face 1080](face-1080.png)](face-1080.png) |
| Hair | [![Hair 720](hair-720.png)](hair-720.png) | [![Hair 1080](hair-1080.png)](hair-1080.png) |

The six original builds were checked in both cameras at both window sizes. Face and Hair use a closer view. The three silhouettes shown above keep the same hair style to make the fit easier to compare.
