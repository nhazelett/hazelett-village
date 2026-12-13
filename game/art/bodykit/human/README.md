# Human body kit (P2 step 1)

One smooth skinned body for every player. The eight body presets are blend shapes on the same mesh:
`m_lean m_muscular m_large m_petite f_lean f_muscular f_large f_petite` (see `kit.json`).

- **Built by:** `python3 tools/bodykit/build_body.py <cache_dir> game/art/bodykit/human` (needs the `bpy` package; no Blender window).
- **Source:** the MakeHuman base mesh, body targets and "game engine" rig and weights from the
  [MPFB repository](https://github.com/makehumancommunity/mpfb2) (`src/mpfb/data`).
- **Licence:** MakeHuman's core assets and characters exported from them are CC0
  ([licence page](https://static.makehumancommunity.org/about/license.html),
  [FAQ: closed-source games](https://static.makehumancommunity.org/oldsite/faq/can_i_sell_models_created_with_makehuman.html)).
  MPFB's GPL code is only run offline to read the data; none of it ships in the game.
- **Skeleton:** the same 53 bone names as `game/characters/settler.glb` (`Root` renamed `root`, `head` renamed `Head`).
  The import uses the same humanoid bone map plus the rest-pose silhouette fix, so `player_clips.res` and the
  settler's own clips play on it unchanged.
- **Size:** 13,524 vertices, 27,036 triangles, 8 blend shapes.
- **Surfaces:** Skin, EyeWhite, Iris, Underwear, Top. Underwear and Top are placeholders until real clothes (step 4).
  Show Top as skin on male bodies (`kit.json` bodies[].top).

Preview: `tests/network/bodykit_capture.gd` renders all eight standing, walking, swinging and jogging.
