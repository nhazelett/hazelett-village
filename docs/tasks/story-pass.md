# S1. Story pass: a reason for every mission (days 1 to 6)

Dec 21, 2026 · Fable · For Codex, in Unreal. Comes from Nick's playtest of days 1 to 6 on Dec 21 (notes and screenshots: `/mnt/project-files/playtests/2026-12-21/`, outside the repo). He marked this one **Blocker**:

> A lot of stuff seemingly just "happens" and I don't understand why. We need missions, we need people to tell us why we're on them, and we need to know why it's important we're doing it. [...] For every job, it should seem like an actual tutorial, explained by the NPC while developing their character arc. And then at the end, the player gets an explanation of what they can do.

This job reworks days 1 to 6, which are already built. It doesn't add a day. Do [FX1](playtest-fixes-2026-12-21.md) first, because some of its fixes touch the same scenes.

## The new rules (apply to every day from now on, T10 to T14 included)

1. **Every mission has a giver who says what and why.** A mission starts only when a player talks to its giver. The giver gives a short briefing of 2 to 4 lines: what we're doing, and why it matters to the village or to them. No mission starts on its own, and no step appears without someone having asked for it.
2. **The tracker says why.** Under the mission name, the tracker shows one short "why" line, written for the player. Example: *Something to hit. Tobin needs iron to make your first real tools.*
3. **Each job is a real lesson.** The teacher shows each new action before the player does it, in a line or two at the moment it matters ("Hold F and lean into it. The bellows want weight, not speed."). Each lesson builds on the one before it.
4. **The teacher has a small arc across the day.** By the night scene, something has changed for them: they've decided to stay, they've let someone help, or they've played music for the first time in years. The briefings carry that arc a line at a time.
5. **Each job ends with a job card.** When a teacher's last mission finishes, a pop-up card opens for each player: what this job does in the full game, in 3 or 4 short lines, plus a closing line. It closes with F or a click. It never takes control for more than that, and it can be read again later from the journal.
6. **Villagers' buildings are picked, not built.** When a villager needs a house, shop or workshop, the players pick one of three looks in a pop-up, and the village builds it: it goes up overnight or while the players do the next mission. Nobody carries 40 planks for someone else's house. The village grows by itself and should never feel like a chore. Players' own buildings are a separate thing and will work more like Palworld's free building later.
7. **Choices are pop-ups.** Every `choose` step, and any other pick (a colour, a look, a school), opens a pop-up with a picture or swatch for each option. Never number keys on the tracker.

## How talking looks (Nick: "zoom in on their face, like a mini cut-scene")

- Talking to a villager eases the camera to a close shot of the speaker's face and upper body, over the listener's shoulder. One line at a time. F, a click or Space shows the next line, and Esc skips the rest. When it's done the camera eases back. No more "talk and dash".
- It's local. Only the player who is talking gets the close shot, and nobody else's game stops. Several players can hear the same briefing at once, each with their own camera.
- Shared missions: the briefing plays for each player the first time they talk to the giver. A player can start the mission after the first player has heard it, and late joiners get the briefing when they first walk up.
- Passing remarks (a villager reacting to a felled tree) stay as short lines over the head or in the corner, with no camera move.
- The speaker turns to face the listener. If the speaker is carrying an instrument and not playing, it is away (see FX1).

## How it looks (Nick: "fantasy-like, maybe some leather cards")

- One look for the mission tracker, the speech box, the choice pop-up and the job card: stitched leather or worn parchment on leather, a warm serif heading, dark ink for body text. Keep body text in the current readable font size. Replace the plain green boxes.
- **Far fewer signs.** Remove every sign that the tracker, the pennant or the M map already covers. Keep at most one sign at the village entrance. The path and the village layout are part of the real-village track and aren't covered here.

## Data (for the implementer)

Additions to the day files in `unreal/World/story/`. Old saves load with safe defaults.

- `mission.brief`: a list of `{ "speaker": "...", "line": "..." }`, played as the close-up when a player talks to the giver. Required.
- `mission.why`: one sentence, shown on the tracker. Required.
- `mission.done`: an optional list of lines, played as a close-up when the mission ends.
- `step.teach`: optional lines shown at the moment a step starts, as a passing remark from the giver.
- `mission.job_card`: on the last mission of a teacher's day. `{ "title": "...", "lines": ["...", "..."], "closing": "..." }`.
- `choose` steps take `options: [{ "id", "label", "picture" }]` and show the pop-up. With several players, everyone present taps one. When everyone has picked, the choice with the most picks wins, and a tie is settled by a coin flip that everyone sees. The pop-up says how many have picked, and a player who walks away is skipped.
- Villager building lots in `World/village.json` list three `looks`. While the art track is unfinished, each look is a block stand-in with a different roof shape, colour and trim. Stages advance by mission or overnight, never by deliveries.
- The checker fails a day where any mission lacks a giver, a brief or a why, and a teacher's day with no job card.
- Events: `briefing_heard` and `job_card_seen` (v1), listed in `docs/event-log.md`.

Player-facing text follows AGENTS.md rule 8: it never assumes how the players are related (no "family" in lines, cards or prompts). The lines below are final, not drafts. Keep `"draft": true` only on lines that Codex writes itself.

---

## Day 1: Bramble

**Arc:** an old man who has been playing to an empty road for years. By night he's written to the Mayor: "There's folks out here worth building a town for."

| Mission | Why (tracker) | Briefing | Teach lines | Done |
| --- | --- | --- | --- | --- |
| Fire's getting low | The fire is all that's keeping the dark off this road. | **Bramble:** Well now. Didn't think anyone else knew this road. / **Bramble:** That fire's about all I've got left, and it's going out. / **Bramble:** Pines over there. Cut a few, bring the wood back, and we'll have light till morning. | At the first tree: "Swing, step back, swing. Let the axe do the work." At the first level-up: "Getting the hang of that axe already." | **Bramble:** There. Haven't had company at this fire in a long while. |
| A roof over your heads | You'll need somewhere dry to sleep tonight. | **Bramble:** Somebody started a cabin up the path and never finished it. / **Bramble:** Bring the rest of the wood and we'll stand the walls up. Takes more than one pair of hands. | At the frame: "Everyone grab hold. On three." | **Bramble:** Crooked as my fingers, and it's yours. |
| Greens by spring | Food that grows means you can stay. | **Bramble:** If you're stopping a while, you'll want something growing. / **Bramble:** Knock a bed together by the cabin. And take these. Kept 'em dry for years. What grows? Beats me. | | **Bramble:** Somebody who knows plants will turn up. They always do. |
| Light the way home | Lights on the road tell travellers someone's here. | **Bramble:** This road used to have lights. People found their way by 'em. / **Bramble:** Hang a lantern on each old post. Let's see if anybody's still out there. | At the first post: "Fireflies like a lantern. Always have." | **Bramble:** ...Hear that? Wheels. |

**Job card: Building and gathering**
- Chop trees and break rocks for wood and stone. Every swing earns Building or Mining.
- Every 5 levels opens bigger trees, better rocks and new pieces to build with.
- Later you'll build your own home, piece by piece, anywhere outside the village.
- *Closing:* "Gather what you need. Build what you dream."

Night unchanged: Clem's wagon and "Two Old Friends". Add one line from Bramble before he plays: "Wrote a letter today. First one in years."

## Day 2: The Mayor

**Arc:** a man who has been dreaming of a town for years and has never built a thing. By night he knows the newcomers are staying, and he's so happy he falls asleep mid-sentence.

| Mission | Why (tracker) | Briefing | Teach lines | Done |
| --- | --- | --- | --- | --- |
| A place to call your own | A town starts with people who mean to stay. | **Mayor Hale:** Bramble's letter said there were folks out here worth building a town for. He was right! / **Mayor Hale:** Before anything else, pick a spot of your own. Out past the village, anywhere you like. Put your stake in. | At the stake: "Anywhere the ground glows green. That's your land now." | **Mayor Hale:** A mailbox with your name on it! Now you're official. |
| Somewhere for the music to sleep | A town needs a heart, and ours is the music. | **Mayor Hale:** First thing a town needs is somewhere for the music to sleep. / **Mayor Hale:** Bramble and Clem can't agree what it should look like. You decide. | Pop-up: three looks for the Band House. | **Clem:** Fine. It's a good choice. Don't tell him I said so. The frame goes up that afternoon and finishes over the next two nights. |
| The Mayor builds a house | He's never built anything, and he's thrilled. | **Mayor Hale:** And I'm building my own cottage! Never built a thing in my life. How hard can it be? / **Mayor Hale:** You pick how it should look. I'll do the hammering. Mostly. | Pop-up: three looks. One is labelled "The Mayor's own design" and comes out charmingly crooked. Then he asks for a hand holding the first wall while he finds a nail (one short `together`, a few seconds). | **Mayor Hale:** Splendid! That was nearly the right nail. |
| Hang the bunting | Every good town has a party spot, and ours is the fire. | **Mayor Hale:** Now, a town square deserves a little colour. / **Mayor Hale:** Pick a colour for your stretch of bunting and help me hang it round the fire. | Pop-up: colour swatches. | **Mayor Hale:** By the powers vested in me, I hereby declare this bench... (He's asleep at night, sitting up, not lying flat: see FX1.) |

**Job card: Homes and doing things together**
- Your homestead is yours: decorate it now, build on it later.
- Some jobs go faster with more hands. Hold F together with other players.
- The village grows as new people arrive. You pick how their homes look.
- *Closing:* "Every town starts with someone deciding to stay."

## Day 3: Tobin

**Arc:** a Delven smith whose old forge went cold when his people left the valley. He says he doesn't play anymore. By night he's at the fire with a bass.

| Mission | Why (tracker) | Briefing | Teach lines | Done |
| --- | --- | --- | --- | --- |
| Four walls and a chimney | A village without a forge has no tools. | **Tobin:** That's my next stone, Soot. I need it. Don't you start purring. / **Tobin:** This was my forge. Went cold when my people left. / **Tobin:** Stone axes won't last you a week out here. Pick how the walls go back up. I'll lay them while you fetch iron. | Pop-up: three looks for the forge. The walls rise a quarter at a time while the players are at the outcrop: no deliveries. Soot sits on the next stone. Petting: "I said don't." | **Tobin:** Walls. Chimney. Cat. Good enough. |
| Something to hit | Iron makes tools that cut the big trees and break the hard rocks. | **Tobin:** A forge with nothing to hit is just a warm room. / **Tobin:** Striped rock up the hill. That's iron. Bring me ten, and you'll make your own tools out of it. | At the outcrop: "Hit the stripes, not the plain stone." When a lump drops: "Rock with a secret. Not my department. Hang on to it." | **Tobin:** That'll do. Don't drop it on the cat. |
| Wake the fire | The forge needs everyone on the bellows to get hot enough. | **Tobin:** Cold forge. Needs air, lots of it. Everyone on the bellows. / **Tobin:** Then you each make your own axe head and pick head. Your name goes on them. | At the bellows: "Hold F and lean into it. More hands, more heat." At the anvil: "Pick it, then hold F. Steady. It's not a race." | **Tobin:** It's ugly. It's yours. Go on. |

**Job card: Mining and smithing**
- Iron, and later better ores, come from rocks you can break once your Mining is high enough.
- At the forge you make tools, weapon parts and fittings. Each one carries your name and a quality.
- Better tools open tougher trees and rocks. Rare finds come from any rock, so keep swinging.
- *Closing:* "Everything strong in this village started as a rock somebody hit."

Night: the trio. Before he plays: "I don't play." (He plays.)

## Day 4: Tobin, then Wren

**Arcs:** Tobin admits the swords are because Thornlings have been coming out of the Whisperwood onto the road. Wren has watched the newcomers from the trees for days, and she doesn't trust easily. By night she listens from the Band House roof, the closest she'll come for now.

| Mission | Why (tracker) | Briefing | Teach lines | Done |
| --- | --- | --- | --- | --- |
| Don't name it something stupid | Thornlings have been creeping onto the road, and you'll need to stand your ground. | **Tobin:** Thornlings have been coming out of the wood. Bold ones. Up to the road. / **Tobin:** So you each get one of these. Don't lose it. Don't name it something stupid. / **Tobin:** Then the post. It hits back. | At the post: "Click to strike. Hold right to block when the arm comes round. Tap Shift to roll through it." On a successful roll: "Better. Roll into it, not away." | **Tobin:** You and that sack had quite a conversation. |
| Read the ground | Know the wood before you go into it. | **Wren:** You've been walking past prints all morning. / **Wren:** Follow these. Walk, don't run. Get close, stay still, and just watch. / **Wren:** We're not here to take. Only to know. | On the trail: "Slow. If it bolts, wait. It'll settle." When the hare is studied: "There. Now it's in the book, with your name." Bow handover: "You'll never run out of arrows. You can run out of reasons." | **Wren:** You've got patience. Most don't. |
| The edge of the wood | The waystone only opens the wood to people it knows. | **Wren:** The trail ends at a stone. Old as the trees. / **Wren:** Each of you puts a hand on it. It needs to know you. | | **Wren:** Now you're ready. |
| First steps in | Push the Thornlings back so the road stays safe. | **Wren:** There's a glade just inside where they nest. / **Wren:** Clear it together. Watch for the wind-up, then roll. Then we walk home. | Before the fight: "Don't swing at everything. Wait for the opening." | **Wren:** They'll be back. So will we. |

**Job card: the sword** (after Tobin's post)
- Hit, block and roll. Higher Sword levels open new moves and combos.
- Tobin's post is a challenge: beat your best for bronze, silver and gold.
- *Closing:* "Learn the rhythm, and the Whisperwood is yours."

**Job card: hunting and tracking** (after the glade)
- Study creatures to fill the village bestiary. The first to study one gets their name on its page.
- Your bow never runs out of arrows. Hunting brings meat, hides and feathers home for every job.
- The Whisperwood stays open now. Go back any time, together or alone.
- *Closing:* "Walk softly. The wood remembers."

## Day 5: Hazel

**Arc:** a farmer who has never stayed anywhere long, because the land always gave out. The grey ground going green around the new beds is the first sign she might stay.

| Mission | Why (tracker) | Briefing | Teach lines | Done |
| --- | --- | --- | --- | --- |
| Break ground | Food you grow yourself means nobody goes hungry. | **Hazel:** BUTTONS. Not the bunting. We talked about this. / **Hazel:** This valley's tired. Grey ground, no birds. But it'll grow if someone tends it. / **Hazel:** Each of you put a bed down on the field. I'll show you the rest. | At the field: "Where the square turns green, tap F. No digging. I'm not a monster." | **Hazel:** Off, Buttons. I asked for a garden bed, not a goat bed. |
| Bramble's mystery seeds | Let's find out what Bramble's been carrying around for years. | **Hazel:** Bramble says you've got seeds with no label. / **Hazel:** Plant them, give them a splash, and we'll all find out together. | Planting: "One seed per square." Watering: "One splash covers the bed. Don't drown it." | **Hazel:** No label? Bramble, I have words for you. |
| Keep the crows honest | Crows will take the lot if nobody's watching. | **Hazel:** Crows found us. They always do. / **Hazel:** We need a scarecrow. Everyone give him something from your bag. Anything at all. | | **Hazel:** That was the last straw hat, Buttons. |
| First harvest | The first food grown in this valley in years. | **Hazel:** They're up. Already! / **Hazel:** Pull them, and look for the big one. Then everything goes to the fire, where the village can see it. | | **Hazel:** Nobody eat that one. That one goes on the table. |

**Job card: Farming**
- Plant beds at your homestead or on the field. Crops grow overnight, and some take a few days.
- Higher Farming means bigger beds, better seeds and more Prize crops.
- Farming heals tired grey land, and life comes back to it.
- *Closing:* "Plant something. Watch the valley wake up."

## Day 6: Mags (cooking, as a fuller lesson)

**Arc:** a huge, gentle cook who has fed travellers on the road for years and never stayed long enough to see them come back. By night she's feeding the whole village, and she's the one who decides to stay. **She doesn't play in the band.** At night she serves the stew while the trio plays.

Nick found cooking fun but too thin to count as a lesson. The new day keeps the cart and the pie, drops the 30-wood stand and adds two real lessons: why ingredients matter and what food does for you.

| Mission | Why (tracker) | Briefing | Teach lines | Done |
| --- | --- | --- | --- | --- |
| Out of the mud | A cook's stuck in the mud on the road into the village. | **Mags:** Oh! Hello, loves. Sorry about the noise. And the cart. And the wheel. / **Mags:** If you could all give her a shove, I'll cook you something wonderful. | "Hold F together. She's heavy but she's willing." | **Mags:** Easy, old girl. Sorry about the wheel. And the other wheel. |
| A proper stand | Mags wants to stay a while, if the village will have her. | **Mags:** I've never had a proper stand. Always on the move. / **Mags:** Would you pick how it looks? I couldn't choose to save my life. | Pop-up: three looks. Bramble and Mags put it up while the players do the next mission. | **Mags:** My own stand. Look at that. |
| Into the pot | Everyone's food goes in, and the village eats together. | **Mags:** A stew's only as good as what goes in. / **Mags:** Bring me one thing each. Something you grew, something you caught, something you picked. There's room for yours, love. Right in the middle. | At the pot: "Pick it from your bag, then F to add it." While it cooks: "Every mix has a name. New ones go in the book with your name on." | **Mags:** Oh, hush. It's only soup. Have another bowl. |
| Good food, strong hands | Food makes you stronger, and a little stronger for good the first time you try a dish. | **Mags:** Feel that? That's Well Fed. Your stamina comes back quicker for a while. / **Mags:** And the first time you taste a new dish, it stays with you. A little more stamina, for good. / **Mags:** So let's try some new ones. Cook me two things nobody's made yet. One, two or three ingredients, your choice. | At the pot: "Mix things up. Even a mistake becomes Mystery Stew, and somebody likes Mystery Stew." When the book opens (P): "Everything the village has discovered, and who found it." | **Mags:** Two new dishes. You're a natural. |
| The first pie | Mags' shelf needs pies, and the village wants to buy them. | **Mags:** Last thing. A stand needs something on the shelf. / **Mags:** Pick berries from the meadow. Red, blue or gold. Taste them, then bake your own pie. Your name goes on it. | "Different berries, different pie." | **Mags:** There. Your name on the shelf. Big enough to read from the road. |

**Job card: Cooking**
- Cook with one, two or three ingredients. Every new mix is a discovery, recorded with your name.
- Meals make you Well Fed, which means faster stamina and better trips into the wood. A first taste of each dish gives stamina for good.
- Pies and dishes on Mags' shelf sell to villagers, with your name on them.
- Ingredients come from every job: farms, the wood, the meadow, and later the river and the mine.
- *Closing:* "Find good things out in the world, and bring your recipes to life."

## Done when

- Days 1 to 6 play start to finish at 1, 4 and 8 peers with every mission briefed, every tracker line showing a why, every choice in a pop-up and every job card shown once per player. Each survives a reload mid-briefing and mid-mission.
- A late joiner gets the current briefing on arrival, and their job cards for days already finished show in the journal.
- The checker rejects a mission with no brief or why.
- The talk close-up works on host and guests without moving anyone else's camera.

**Try this, Nick:** start day 3. Walk up to Tobin and click through what he says. Check that the tracker tells you why you're getting iron, then finish the day and read the card at the end.
