# Approved player motions for beta integration

This package contains 92 body clips in 12 Godot 4.6.1 AnimationLibrary resources. It targets the current settler model's Rig/GeneralSkeleton. No character art, private study archives, props, enemy content or combat clips are included. The player controller and default animations are unchanged.

## Preview and verify

Run from the repository root after importing game with Godot 4.6.1. The preview instantiates the existing settler and plays body motion in place. It omits terrain, targets, props, facial performance and scene translation. Use Left and Right to select clips, A and D to orbit, Space to pause and Esc to close.

```sh
godot --path game -s res://motions/preview.gd
godot --headless --path game -s res://motions/preview.gd -- --verify
```

## First beta hookup

Use bank.gd to attach one library to the existing model AnimationPlayer during setup. It preserves the current libraries and does not start playback. Keep one shared library per group and avoid loading the entire catalog for each actor. Use clip names like approved_stride/walk. The 4 looping stride clips are idle, walk, jog and sprint. The right-side motion shown in the separate December 15 walk revision is still under review and is excluded here.

```gdscript
const Approved = preload("res://motions/bank.gd")
# In the visual setup, with the current model loaded
var result := Approved.attach(animation, "stride")
if result != OK:
    push_warning("Approved stride unavailable. Keeping existing clips.")
```

After successful registration, the game team can select approved_stride/idle, approved_stride/walk, approved_stride/jog and approved_stride/sprint for the corresponding Feel slots. Use the native speeds in bank.gd multiplied by the existing height scale for these keys only. Keep the current fallback, action priority and hit reactions. At 3.8 m/s the ordinary input is a jog. Test below the configured walk threshold as well. A gait switch alone does not reproduce the start, brake, pivot or traversal sequences.

The host remains responsible for travel, obstacle checks and action outcomes. Use existing replicated state and synchronize action IDs and timing when necessary. Never send bones each frame. Keep current event and save contracts. Test held input, interruption, remote playback, four-client join and reload in the integration PR. Do not enable object-specific actions without their prop and contact setup.

## Catalog

| Group | Count | Approved source |
| --- | ---: | --- |
| stride | 10 | Stride 04, loops and transition excerpts |
| leap | 7 | Leap 01 |
| quiet | 7 | Quiet 01 |
| trail | 7 | Trail 01, including the existing village Walk foundation |
| hands | 7 | Hands 01 |
| social | 7 | Social 01 |
| daily | 7 | Daily activities including Carry 02 |
| jobs | 8 | Occupations including Forge 02 |
| work | 7 | Gathering and construction including the corrected Pine 03 |
| ambient | 8 | Ambient 01 |
| weather | 8 | Weather 01 |
| traversal | 9 | Traverse 01 actions 1 through 8 and Dock 02 exit |

Dash 01 approval chose the embedded village clips. Those are already on the model. The rejected procedural Dash variants are omitted. The 28-second review circuit is a test route. Its timing is not a player controller.

index.json lists each key as [seconds, loops, [start, end]]. Each endpoint is [x, y, z, yaw] in study metres and radians. These are reference endpoints, not root motion curves. The study faces +Z. Apply translation and yaw outside the AnimationPlayer. The traversal pass removes forward travel from the hips except while treading, and removes ladder ascent. Vertical offsets for ledge and dock support remain in the pose. Reconcile those against runtime elevation before enabling those states.

The native clips were sampled from the approved Godot poses near 30 Hz, using local bone rotations and hips translation. The looping selections close at their endpoints. The bake uses Godot optimization and lossless file compression. Sharing a rig does not guarantee a perfect fit on every outfit. The game team's gameplay pass should check both standard characters, supported heights, hands and boot contact.

The Quaternius CC0 settler and source animation credits remain in art/CREDITS.md. No new third-party assets were added.
