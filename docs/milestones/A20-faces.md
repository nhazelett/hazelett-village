# A20: Faces that show feeling (v0.5.3, coded by Claude)

Nick (2026-12-10): now that E zooms into a conversation, faces need to show
feeling. He asked us not to build villager dancing (too many villagers to
animate), so this pass is faces only.

## What players see
- The Mayor, Old Bramble and Clem **blink** every few seconds.
- While a line is on screen (talk card or speech bubble) their **mouth moves**,
  hopping between an "ah", an "oo" and closed.
- Each line can carry a **mood**: `happy`, `surprised`, `sad` or `cross` (the Mayor is always positive: `face.json` "remap" shows every mood as happy). The
  face eases into it while the line is said and eases back about 1.6 s later.
- Lines with no mood get a gentle guess from the words (`FacePaint.mood_for`):
  "!" reads happy, "Oh..." / "What..." surprised, "sorry/miss/lost..." sad,
  "Hmph/drat..." cross, anything else neutral.

## How it works (for Codex)
- Meshy bakes each face into one texture, so expressions are **painted
  pictures of the same face**: `game/art/faces/<who>/<expression>.webp`
  (512 px, alpha = soft mask around eyes, brows and mouth), plus `face.json`
  (the camera framing the pictures were rendered with).
- `game/characters/face_paint.gd` (FacePaint) copies the character mesh once
  per model with **UV2 = a straight-on projection of the head in its rest
  pose**, so the paint rides the skin through every animation. Surfaces facing
  away get UV2 outside 0..1 and are never painted.
- `face_paint.gdshader` is the `material_overlay`: mood, blink and mouth layers
  stacked over the normal material, lit like the rest of the body.
- `meshy_humanoid.gd` attaches a face automatically when `art/faces/<id>/face.json`
  exists (`setup()` → `face`). Nothing else changes for characters without one.
- Hooks: `speech_bubble.say(who, words, addressee, shade, mood)` and the talk
  card (`talk_focus._show`) both call `FacePaint.speak(tree, who, text, mood)`.
  Scene line arrays may add a 4th item for mood: `[t, "clem", "Oh!", "surprised"]`.
  Dialogue dictionaries may carry `"mood"`.
- Purely local presentation. Nothing is networked or saved.

## Rules
- **When writing lines, tag big moments with a mood.** Let the guess handle the rest.
- New villager faces: render the front view with
  `tests/network/face_probe.tscn`, make the 7 pictures with Meshy
  image_to_image (same framing, flat magenta background), cut masks with the
  region script (see `game/art/faces/README.md`), add `face.json`.
- Don't move or re-pose a character's head in its rest pose (e.g. a new rig)
  without re-rendering its face pictures: the projection would slide.

## Checks
- `tests/test_face_paint.gd`: every painted villager has all 7 pictures,
  projection covers only the face, doesn't depend on height, speaking eases a
  mood in and out, the mood guess.
- `tests/network/face_capture.tscn` (xvfb): close-up sheet per villager.
