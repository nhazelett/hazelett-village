# Painted faces (A20)

One folder per character: `face.json` + 7 pictures (`blink`, `talk_a`,
`talk_o`, `happy`, `surprised`, `sad`, `cross`), 512 px WebP with alpha.

Made by Claude, 2026-12-10:
1. `tests/network/face_probe.tscn` renders the head straight on, unshaded,
   orthographic, 0.26 m square (`face.json`: model height used, centre height,
   size), magenta background.
2. Meshy image_to_image (nano-banana-pro, nano-banana-2 or default when Pro
   refused) edits only the expression, keeping framing and style.
3. Alpha = soft ellipses around eyes / brows / mouth (pixel regions per
   character, `tools/face_regions.json`) times a soft "changed from neutral"
   mask (`tools/face_masks.py`); blink uses eyes only,
   talk mouths use the mouth only.
Original work generated for this project (Meshy paid plan), commercial-safe.
