# P1d "Make your settler" scene (Codex / Astra; Claude reviews once)

Nick's concept: ![creator concept](../concepts/character-creator.png)

Match the **mood**, not the pixels (Nick: "we don't need it to look exact, but that's the vibes").

## What it is
The P1b creator moves out of a plain card into a small dusk scene at the edge of the village:
- **Setting:** a covered timber porch (pavilion posts and beams), a hanging lantern that is the warm key light, trail signposts (mountains, forest, hiker), a barrel and crate, a split-rail fence, mist and pines, and mountains at sunset behind. Use existing kit pieces and Meshy props where they exist. Stand-ins are fine where they don't. No new Meshy work without asking Claude.
- **Character:** stands on a low log or stone step at center, three-quarter view, idle breathing. Turntable on drag stays.
- **The mirror (Nick's favorite part):** a tall wooden standing mirror to the right shows the character's **back**, live. Do it with a second camera behind the character rendered onto the glass (SubViewport texture), not a true reflection. Keep it cheap: low resolution, update every frame only while the creator is open. It exists so players can see braids, ponytails, bun and hat backs while choosing.
- **Panel:** a wood frame with a parchment inset on the left, titled "Make your settler", with arrow pickers and swatch tiles like the concept, and a big **Ready** button.

## Panel contents now
Ancestry, the body sliders (P1a), face, skin, hair, beard, hat, and colors (hair, brows and pieces matched), plus Random. **Not yet:** cloak and travel pack. Clothes come later and are not Meshy pieces. Leave room in the layout for those two rows. Any future pack choice is cosmetic only. Every ancestry is cosmetic only (bible).

## Rules
- Opens from the player card, same save data as P1b, with no new save fields except what P1b already stores.
- Works at 1280x720 and 1920x1080. The panel never covers the character's face.
- 60 fps on the family PCs. The mirror camera must not double the cost of the screen.
- Reuse the six-body lineup in a test: each body framed fully, in both the main view and the mirror.

## Done means
Screens at both resolutions of default, big_belly and tall_lean, each with a braid or ponytail visible in the mirror. Then Claude does one review pass.
