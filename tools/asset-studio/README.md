# Hazelett Village Asset Studio

A developer preview for the same GLBs the native game imports. Everything runs locally after the build. Players need only the regular Godot game.

## Open the preview

Open **Village-Asset-Studio.html** in a current Chrome or Edge browser with WebGL 2. Select the settler or an individual cabin part. Drag to orbit, scroll or pinch to zoom. Select a motion and pause it to inspect the rig or use the wireframe. Select **Open a local GLB** to inspect a new export. Only open your own or trusted models. The preview keeps one extra model until you reload or replace it.

The stand centers each model for viewing and reports its initial height in metres. Use self-contained, uncompressed GLB 2.0 files up to 100 MB with embedded textures. The light presets are for comparison. Final material appearance, animation blending, fit, collision and scale in the world still need a Godot check. This viewer never writes back to a game file.

## Build and verify

From this directory in a checkout with the two game GLBs, use Node 24 and npm.

```sh
npm ci --ignore-scripts
npm run build
npx --no-install playwright install chromium --only-shell
npm test
```

The build writes `dist/Village-Asset-Studio.html`. Run the build again after updating a model. For just the model checks, run `node check.mjs` after building. The headless check uses placeholder image decoding. Playwright opens the resulting file in an offline Chromium context and exercises the controls, native texture loader, local import and narrow layout. Set CHROMIUM_PATH to test an existing Chromium installation.

## Why these tools

| Post entries | Project decision |
| --- | --- |
| 1–3 · Codex CLI, Plugins, Skills | Keep agent tooling separate. The plugins repository is a catalog of examples. The skills repository is deprecated. |
| 4 · Three.js | Pin 0.185.1 with its GLTFLoader, OrbitControls and animation mixer for the local viewer. |
| 5–6 · React Three Fiber, Drei | This tool uses native controls and Three directly. Adding React brings a second UI layer. |
| 7–9 · PlayCanvas, Babylon.js, Godot | Keep the existing Godot 4.6.1 game. Extra engines would need their own scene and material pipelines. |
| 10–11 · Phaser, PixiJS | The 3D asset check has no separate 2D game or sprite rendering requirement. |
| 12 · Rapier.js | Keep collision tests in Godot. A separate web simulation could disagree with the host. Rapier now maintains its JS bindings in its main repo. |
| 13–14 · Postprocessing, UIKit | Extra web effects and spatial menus add work and could hide mesh defects. The preview uses plain lighting and HTML controls. |
| 15 · MCP for Blender | Keep the existing scripted exports. Revisit for live Blender editing if needed. Its bridge can execute arbitrary Python. |
| 16 · Colyseus | The game already has host authority and Steam support. This preview is local. |
| 17–18 · Tone.js, ZzFX | The game uses Godot audio and the model viewer has no audio requirement. |
| 19 · Playwright | Pin as a development dependency for browser checks. Native multiplayer and save tests remain in the existing game suite. |
| 20 · Zustand | The viewer keeps only the current selections. Player state stays in the game. |

Three.js is MIT licensed. Its license is included in the generated viewer. Playwright is Apache-2.0 and used only during testing. See [art credits](../../art/CREDITS.md) for the project models.
