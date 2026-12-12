# Walk from the Hearth to Market Street

The study opens in a separate scene with a new in-memory registry, no saved claims, no placed buildings and no host connection. The Mayor's cue uses the game's welcome transition and public ground overlay. The fire stands on a removable 2.5 m deck with an 8 m wide ramp. Both are temporary solids above the unmodified valley. No sculpting, terrain pins, art generation or moves to the live village.

## Try it

Extract **Village-Walk-Preview-x64.zip** into its own folder. The preview ZIP has a distinct name so Update Game skips it. Double-click **Market Walk.bat** beside the normal launchers. It starts the same **Hazelett Village.exe** with the optional `--market-walk` flag. Direct launches open the usual title screen. Press **Enter** to unveil the plan. Walk with **WASD** and look with the mouse. **M** toggles the overlook, **L** switches the light, **R** returns to the fire, **Esc** exits. Everything resets when the preview closes.

If Windows blocks the batch file, right-click the extracted **Hazelett Village.exe** and choose **Copy as path**. Press **Win + R**, paste the quoted path, add a space followed by `-- --market-walk` and press Enter. This selects the same scene directly. Leave Windows security settings on.

Walk south along the lanterns to the request board. Six storefronts face inward in three pairs. Town Hall frames the far end. Follow the side lanes to the first twelve cottages and a well. Turn around at dusk and look for the fire. The block figures and wagon show scale. The shops and houses have no interiors or gameplay.

## What to review

- The measured trip from the lip of the gathering area to the hall forecourt and back is 220.2 m, about 58 s at the default walking speed. The Mayor's longer route through the stalls measures 269.1 m. This is a staged tour, not a change to his live schedule.
- The check uses 1,301 ground samples, player capsule clearance, a 2.4 × 6.2 m cart envelope and three eye-height rays. The widest gap to the nearest lamp or fire was 8.1 m. That measures spacing, not perceived brightness.
- The steepest sampled rise was 0.667 m per horizontal metre, about 34 degrees. The steep bank is between shop pairs at z 82–87, where a future lower and upper market could meet with broad stairs and a wagon ramp. The temporary Hearth ramp is about 8°. Review the streets and sightline before considering grading. A clear physics check alone cannot establish that an incline feels right.
- **The unmodified lane has obstacles.** Nine pines and three boulders occupy the 10 m wide test corridor. The stand-in view leaves them out and draws a simplified tree line. No resources were removed from any world. A live rollout needs a route or scenery decision. The existing cabin and bed also rule out blindly extending a straight road into the old Hearth.
- The walk is single-player. A separate network check puts eight real peers on the same temporary deck in a fresh isolated profile and compares their positions. It never opens the family save.

## Reproduce

In a disposable checkout with the project's Godot 4.6.1 dependencies installed, copy the tests directory into game as in CI. Run the scene by itself, or use the second command for the measured walk. Set HV_MARKET_FRAMES to an existing folder when running with a display for the five PNG views.

```sh
godot --path game -- --market-walk
godot --headless --path game -- --market-walk --verify-walk
python3 tests/market/check_family.py /tmp/market-study-new-directory
```

The preview workflow uses a disposable checkout with the regular game name, entry scene and Windows export preset. The optional scene lives in the game’s studies folder. The normal Windows export still excludes the tests directory.
