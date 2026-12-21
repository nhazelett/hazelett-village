# FX1. Fixes from Nick's playtest (Dec 21)

Dec 21, 2026 · Fable · For Codex, in Unreal. Nick played days 1 to 6 on the Dec 20 build and filed 18 F8 reports. His notes and screenshots are in `/mnt/project-files/playtests/2026-12-21/`, outside the repo. On his PC they are under `%LOCALAPPDATA%\Hazelett Village\Reports\2026-12-21 *`. This job fixes the bugs and the character notes. The story and UI notes are [S1](story-pass.md), which comes next.

One PR is fine. If it gets big, split it into two: bugs first, then characters and animation.

## Bugs

1. **Cutscenes show empty ground.** Bramble's "you're building a whole village" line (day 1 dusk) shows no cabin, and the Mayor's garden line (day 2 morning) shows bare sand. The village moved in #240, but these shots still frame the old lot positions. Every scene camera that looks at a lot should frame it from `World/village.json`, so this can't happen when the layout moves again. Add a check that every story camera target is a lot or a named spot that exists.
2. **The Mayor lies flat on the bench** at night on day 2 (and any night he dozes). He should doze sitting up, head tipped, the way the story script describes it.
3. **The roll step at Tobin's post doesn't register** reliably (day 4, Important). Make sure every real roll counts for the step, including a roll that starts just before the arm arrives. Rolls must also have brief invulnerability frames, as the bible says ("dodge-roll with brief invulnerability"). Check that the post's arm can't hit a player during those frames. Put the window length in data.

## Characters and animation

4. **Instruments get put away.** Bramble and Clem carry their instrument only while playing or walking to play. While working, helping or talking, it's on their back or set down (Important). The same goes for every musician later.
5. **Mags plays no instrument.** Remove the spoon/drum part and her playing animation. ChatGPT wrote that part from scratch, and it isn't in the real songs. At night she serves stew and the band is the trio. If a real song ever needs that part, someone else plays it. Update the night scene and remove "four in the band" anywhere it appears in story data.
6. **Remove the bunting around Mayor Hale.** It floats around his body. Take it off, unless it can sit properly on his shoulders and hands with no gap. If in doubt, remove it.
7. **Bramble's face.** Nick: "Bramble's old man face hasn't made it to the game. I know we've built it." Use the approved Bramble look: the Meshy model (`game/art/meshy/characters/bramble.glb`), his face set in `game/art/faces/bramble/` and the concept sheet `docs/characters/old-bramble.png`. Rebuild or fit it to the shared body following `art/character-workflow.md`, as was done for Tobin and Wren. He's an old man: white beard, lined face, warm eyes.
8. **The doe and the boar.** Nick: "looks hideous, I swear we have better Meshy skins already built." Use the existing Meshy animals as the reference for the look and texture: `game/art/meshy/animals/deer.glb` and `boar.glb`, with their textures in `deer_0.jpg` and `boar_0.jpg` (credited in `art/CREDITS.md`). The hare stays.
9. **Axe and pickaxe swings with torque and power,** like the Godot versions. Port the Godot two-handed swing: `game/world/two_hand_swing.gd` and the key poses under `swings.<tool>` in `feel.json`. The axe swings sideways from the waist and stops dead in the trunk. The pick goes up over the head and comes straight down. The hips lead and the chest follows, so the power comes up from the legs.

## Not in this job

- Mags looking out of place next to the others (colour or style). Claude is looking at it and will send a separate note.
- The village and path looking ugly, and the number of signs. The signs are part of S1. The village look belongs to the real-village track.

## Done when

- Story cameras frame the real lots on days 1 and 2, and the new check fails if a camera target is missing.
- A roll through the post's arm never takes a hit and always counts for the step, at 1, 4 and 8 peers.
- Bramble, Clem and the Mayor look right in the day 1 and day 2 scenes, and the night shows the trio with Mags serving.
- Doe and boar use the better look, and the swings are ported. Everything passes the existing day tests at 1, 4 and 8 and survives a reload.

**Try this, Nick:** play day 1 to the dusk scene and check that the cabin is in the shot. Then jump to day 4 and roll through the post's arm. It shouldn't hit you, and the step should tick.
