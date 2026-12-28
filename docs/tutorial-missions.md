# The tutorial: eleven days, one teacher a day

> **Changed December 21, 2026.** The bible's *Tutorial story rulings* win over the tables below: no land claim, no letters or hints ahead of a newcomer, an introduction scene for each one, stone for the lanterns, straw for the scarecrow. The lines and steps in the game are in `unreal/World/story/`.

Dec 19, 2026 · Fable, for Nick · Status: proposed, building may start.

This fills in chapters 1 to 11 of the approved [story script](story-script.md). The order, the characters, the entrances, the nights and the mission names are unchanged. What is new is **what the family actually does in each mission**, so every one teaches a real piece of the game and none of them is "bring 20 of something". Where this page and the story script's mission table disagree about the doing, this page wins.

Read [progression.md](progression.md) and [trades.md](trades.md) for the systems the missions teach.

## The shape

- **One day, one teacher, one job.** Each morning a new villager arrives and teaches the thing they are best at. Finish their missions, spend the night at the fire, sleep, and the next one arrives.
- **Eleven days, played solo** (Nick, Dec 21). Each player does the tutorial alone in their own world, 15 to 20 minutes a day, about 3 to 4 hours in all, then joins the host's village. See [solo-tutorial.md](solo-tutorial.md). Nobody is rushed: the day waits.
- **Then the game opens.** After day 11 the clock starts, the board fills up and the family does whatever it wants. Later villagers arrive when the family is ready for them.

| Day | Teacher | What the family learns | First seen today |
| --- | --- | --- | --- |
| 1 | Bramble | Gathering, building | Skills and levels |
| 2 | The Mayor | Doing things together, a home of your own | Staged buildings |
| 3 | Tobin | Mining and smithing | Ore, the forge, tools with your name on them |
| 4 | Tobin, then Wren | Fighting, tracking | Challenges, the bestiary, the Whisperwood |
| 5 | Hazel | Farming | Garden plots, watering, better plants |
| 6 | Mags | Cooking | Recipe discovery, Well Fed, first tastes |
| 7 | Ezgi | Homes without building | Paths, villager homes |
| 8 | Wren | Putting it all together | The first boss, health for good |
| 9 | The Mayor | Choosing who you are | Specialty, title, first pet |
| 10 | Everyone | Showing off | Contests, records, selling |
| 11 | Ambrose | Magic | Schools, the first spell |

## Rules for every mission

The story script's rules stand (shared, short, building never required, the last mission of the day brings the night, the board is separate). Six more:

1. **One new toy per mission.** Each mission introduces exactly one thing the player has not done before, and lets them do it right away.
2. **Nothing is counted past ten.** If a mission needs materials, the amount is small and scales gently with the number of players. The point is the doing.
3. **Somebody reacts.** Every mission ends with a villager doing something visible about it, not just a pop-up.
4. **A personal moment each day.** At least one step per day is done by each player for themselves (their own tool, their own sword, their own pie), so nobody is carried through the whole tutorial. A player who was away can do theirs later.
5. **Every mission has a giver and a reason** (Nick, Dec 21). The giver briefs the family on what to do and why it matters, and the tracker shows the why. Each lesson ends with a job card saying what the job can do in the full game. See [S1](tasks/story-pass.md), which has the briefings for days 1 to 6.
6. **Villagers' buildings are picked, not built** (Nick, Dec 21). The family picks one of three looks and the village builds it. Missions on this page that have the family carrying materials to a villager's building now work this way.

## How missions are built (for the implementer)

Missions are data, not code. One file per day in `unreal/World/story/day-NN.json`. A day has a hint, an entrance scene, missions and a night scene. A mission has a giver, a name, steps, and what it opens. Steps come from this fixed set:

| Step | Meaning | Example |
| --- | --- | --- |
| `go` | Reach a place | Walk to the outcrop |
| `talk` | Speak to someone | Hear Tobin's lesson |
| `gather` | Collect an amount of something | 10 ore |
| `deliver` | Bring materials to a lot or person | Stone to the forge |
| `use` | Use a station or object | Light the waystone |
| `do` | Perform a named action a number of times | Water 3 plots |
| `make` | Craft or cook something | Forge a tool head |
| `together` | Several players hold the button at once. Works alone, faster with more. Never timed | Push the cart, pump the bellows |
| `study` | Get close to an animal unseen | The hare |
| `defeat` | Beat creatures | The first glade |
| `choose` | Pick one option | A home for Hazel, a school of magic |
| `place` | Put a piece down | Path stones, bunting |

Each step is either `shared` (done once for the family) or `each` (every player does their own; the mission moves on when everyone present has, and absent players get it on return). Amounts take a `per_player` number. The host owns all mission state, saves it, and writes `mission_started`, `step_done` and `mission_done` to the event log. Story days (morning, day, dusk, night, sleep) work as the story script describes.

---

## Day 1: Bramble. The first evening

**Teaches:** gathering and building. **New systems:** skills and levels.

| # | Mission | What the family does | The fun part |
| --- | --- | --- | --- |
| 1.1 | Fire's getting low | Cut trees for 10 wood. | Bramble picks along on the banjo while the family chops, and plays a little flourish each time a tree comes down. The first level-up of the game lands here, in about two minutes, and he notices: "Getting the hang of that axe already." |
| 1.2 | A roof over your heads | Carry the wood to the staked cabin. Everyone gets a hand on the first wall and lifts. | The first `together`. The cabin rises a stage with each delivery. |
| 1.3 | Greens by spring | Knock together a garden bed. Bramble hands over a small pouch of seeds he cannot identify. | The pouch is a mystery until day 5. |
| 1.4 | Light the way home | Put a lantern on each old road post. | Fireflies gather at each post as it lights. At the last one, wheels in the dark. |

**Night:** Clem's wagon, the first duet. **Opens:** Building and Mining skills (wood and stone), the journal's skills page.



## Day 2: The Mayor. A place to call your own

**Teaches:** working together, and that the village is built in stages. **New systems:** homesteads, staked lots, overnight building stages.

| # | Mission | What the family does | The fun part |
| --- | --- | --- | --- |
| 2.1 | A place to call your own | Each player heads out and plants their own stake wherever they like, as long as it is far enough from the village for the village to grow. | `each`. The map is big, so there is room to find a spot that feels like yours. A mailbox with your name appears, and the Mayor walks all the way out to admire it. |
| 2.2 | Somewhere for the music to sleep | Carry the first post to the Band House lot. Two players carry it faster than one. | Clem and Bramble argue about which way the porch faces. Whichever end the players set down first wins. |
| 2.3 | The Mayor builds a house | Hold his wall steady while he nails it. | He misses the nail, cheerfully, several times. Let go early and the wall leans, and stays leaning. His cottage is crooked for the rest of the game by exactly as much as the family let it. |
| 2.4 | Hang the bunting | Hang bunting between four posts at the fire. | First `place`. Each player picks a colour for their stretch. |

**Night:** the fire area has room. The Mayor falls asleep mid-sentence.

## Day 3: Tobin. Don't touch the cat

**Teaches:** mining and smithing. **New systems:** ore, the forge, quality, maker's tags.

| # | Mission | What the family does | The fun part |
| --- | --- | --- | --- |
| 3.1 | Four walls and a chimney | Bring stone and wood to the ruined forge. | The first restoration: the ruin rebuilds a quarter at a time as deliveries land. Soot the cat sits on whichever stone goes next. Petting the cat is possible. Tobin: "I said don't." |
| 3.2 | Something to hit | Mine 10 ore at the outcrop. | First swings of the pick. A plain lump falls out of one rock. Tobin: "Rock with a secret. Not my department. Hang on to it." Nothing more is made of it until Mort arrives. |
| 3.3 | Wake the fire | Everyone works the bellows until the forge glows. More hands, faster. Then each player hammers out their own iron axe head and pick head. | `together`, then `each`. The glow climbs from red to white as more hands join. Each tool carries its maker's name. Tobin, looking at yours: "It's ugly. It's yours. Go on." |

**Night:** the trio. The forge glows behind them and the anvil rings. **Opens:** Smithing, iron tools.

## Day 4: Tobin, then Wren. Into the Whisperwood

**Teaches:** fighting, then tracking. **New systems:** Sword skill, Wren's Mark, locking on to animals, the bestiary, the Whisperwood.

| # | Mission | What the family does | The fun part |
| --- | --- | --- | --- |
| 4.1 | Don't name it something stupid | Each player takes their sword at the fire. A pop-up asks for its name, with a list to pick from. Then they try Tobin's practice post: three hits, one block, one roll. | The post spins. Hit it and the weighted arm comes round at you, so the lesson on blocking and dodging teaches itself. Afterwards the post stays up for practice. The sword can be renamed at Tobin's anvil. |
| 4.2 | Read the ground | Wren shows prints by the trail. Follow them to a hare, lock on to it and study it. Then she hands each player a bow. | Run at it and it is gone, and Wren just waits for you to try again. Nobody takes the hare. "We're not here to take. Only to know." It becomes the first page of the bestiary, with the finder's name. The bow comes with her rule: "You'll never run out of arrows. You can run out of reasons." |
| 4.3 | The edge of the wood | Walk the trail to the gate. Everyone puts a hand on the waystone. | It lights one rune per player. |
| 4.4 | First steps in | Clear the first glade of Thornlings together and walk home. | The first real fight. The Whisperwood stays open from here on. |

**Night:** the Band House is finished. Wren listens from its roof. **Opens:** Hunting, Sword.

## Day 5: Hazel. Seeds, a goat and opinions

**Teaches:** farming. **New systems:** planting, watering, Fine and Prize plants, village displays.

| # | Mission | What the family does | The fun part |
| --- | --- | --- | --- |
| 5.1 | Bramble's mystery seeds | Hazel's garden bed is already built. Each player plants the seeds Bramble gave her and waters the bed. | Nobody knows what they are, including Hazel. Buttons stands in the bed and thinks it was built for him. |
| 5.2 | Keep the crows honest | Cut straw and build a scarecrow. Each player gives it one thing from their bag, anything at all. Buttons eats the hat. Give it another hat. | The scarecrow wears what the players gave it for the rest of the game. |
| 5.3 | First harvest | The mystery seeds are up (in story days they grow when the scarecrow is finished). Pull them and put them on the display Hazel has set up in the village. | Each seed came up as something different, and exactly one is a Prize, visibly bigger. Hazel explains that the shops will work the same way: whatever you grow or make goes out on a display. The grey ground around the bed has started to turn green. |

Players build their own beds after this, out in their own build area. The job card says so.

**Night:** the Prize vegetable on the village display like a trophy. **Opens:** Farming for everyone, forage bushes. **Hint:** something smells incredible.

## Day 6: Mags. Something smells incredible

**Teaches:** cooking. **New systems:** the pot, recipe discovery, Well Fed, first tastes.

| # | Mission | What the family does | The fun part |
| --- | --- | --- | --- |
| 6.1 | Out of the mud | Everyone pushes the cart. More hands, faster. | `together`. Mags apologises to the cart the whole time. |
| 6.2 | A proper stand | Bring wood. Mags and Bramble raise it. | The first shop on the street. |
| 6.3 | Into the pot | Each player drops one ingredient of their choice into her big pot. | Whatever went in, it becomes a stew and Mags names it after what is in it. The family's first discovered recipe, with all their names. Everyone eats: first Well Fed glow, first +1 stamina. |
| 6.4 | The first pie | Pick berries from the meadow bushes and bake a pie each at her stove. | Different berries, different pie. Each goes on the shelf with its maker's name, and villagers start buying them. |

**Night:** stew for the whole village, Mags serving while the trio plays (Nick, Dec 21: Mags plays no instrument). **Opens:** Cooking, the recipe book. **Hint:** the Mayor counting on his fingers.

## Day 7: Ezgi. Forever homes

**Teaches:** that nobody ever has to build. **New systems:** paths, villager homes, housewarming gifts.

| # | Mission | What the family does | The fun part |
| --- | --- | --- | --- |
| 7.1 | Something to step on | Lay six path stones from the road to her wagon. | She steps onto each stone the moment it lands, narrating, and never touches the mud. Paths make everyone walk a little faster from now on. |
| 7.2 | Hazel's forever home | Pick one of three homes with Hazel. Each player brings one gift, anything at all. | Hazel reacts to each gift for what it is, and it goes on display inside. |
| 7.3 | Two more front doors | Pick a home each for Mags and Wren. Tobin stays at his forge. | One appears each morning. |
| 7.4 | A home of your own (optional) | Pick a starter home for your homestead, or take a Housewarming Key and build your own. | |

**Night:** the first lit window that is not the fire. Tully is on the road, unannounced. **Hint:** something big is moving in there.

## Day 8: Wren. The Old Stump

**Teaches:** using the whole village to get ready. **New systems:** Keen, bosses, health for good.

| # | Mission | What the family does | The fun part |
| --- | --- | --- | --- |
| 8.1 | Something big | Find three sets of claw marks in the Whisperwood. | Tracking from day 4, in a dangerous place. The marks get higher on the trees each time. |
| 8.2 | The village way | Eat something from Mags. Sharpen your blade at Tobin's grindstone. | Every job the family learned this week points at one fight. Hazel hands over a turnip "for luck". It does nothing. |
| 8.3 | The Old Stump | The first real run and the first boss. | Beating it gives every player in the party +5 health for good, and each sword gets its first etched line. |

**Night:** the walk home. The whole village plays and dances ([story script](story-script.md), chapter 8). No speech. **Hint:** the Mayor rehearsing to Baxter.

## Day 9: The Mayor. Choosing Day

**Teaches:** choosing. **New systems:** specialty, titles, the first pet.

| # | Mission | What the family does | The fun part |
| --- | --- | --- | --- |
| 9.1 | Try your hand | Each player does one small job for any four villagers. | A lap of everything learned so far, chosen by the player. This is where players find out which job they liked. |
| 9.2 | Raise the pavilion | Carry beams, then lift it together. Set two big lanterns by the steps. | A barn-raising, and a stage big enough for everybody to stand on. |
| 9.3 | A bell worth ringing | Bring ore. Everyone on the bellows. Tobin casts the bell. | Each player presses a thumbprint into the mould. The prints are on the bell for good. |
| 9.4 | Take your oath | Each player picks their specialty. The game asks twice, because it is forever. | Title on the name tag, first pet, a line in the Chronicle. |

**Night:** the bell rings for the first time. The Mayor announces a festival.

## Day 10: Everyone. The first festival

**Teaches:** that what you made is worth showing. **New systems:** contests, records, selling.

| # | Mission | What the family does | The fun part |
| --- | --- | --- | --- |
| 10.1 | Raise the Town Hall | The second barn-raising. | The family board goes up inside, already holding every record so far. |
| 10.2 | Something to be proud of | Each player enters one thing: heaviest vegetable, best pie, finest blade, best score at Wren's Mark. | Judged on the real numbers the game has been keeping. Ribbons, and the Chronicle remembers. |
| 10.3 | The wish list | Sell the Balloonist one thing you made. | He reads the maker's tag out loud and pays more for a good one. |
| 10.4 | String the lanterns | Hang lantern strings down the street. | Night falls on the last one. |

**Night:** the ring dance, and the odd little signs around the players. **Hint:** a lit window on a dark hillside, moving.

## Day 11: Ambrose. The tortoise at the edge of town

**Teaches:** magic. **New systems:** schools, the spell button.

| # | Mission | What the family does | The fun part |
| --- | --- | --- | --- |
| 11.1 | A cold stove | Visit the tower. | He never says the word. |
| 11.2 | Only one, mind | Each player picks one of four ordinary objects. The game asks twice. | Each player's own scene, with the others watching. "...I KNEW it." |
| 11.3 | Now on purpose | In the Whisperwood, each player uses their spell on the thing only it can answer: a dead brazier, a far ledge, a gap with no bridge, a gate with the lever on the wrong side. | Four problems that were in the wood since day 4 and never made sense until now. |

**Night:** every school shows at the fire. **Then the clock starts.**

---

## Day 12 and after: the open game

The morning after Ambrose, the Mayor's line is the handover: "Well. I've run out of people to introduce you to for the moment. What would you like to do?"

What is waiting, with nothing required:

- Every job has more to unlock every 5 levels, a collection page to fill and a record to set.
- Wren's Mark, with your own best score to beat.
- The Whisperwood climbs a level each run. Red boxes start at level 25.
- The board posts two or three small requests a day from villagers, scaled to what the family is good at.
- Gus, Fen, Mort and Hamish each arrive when the family is ready: their hint appears after the family has done enough of the thing they teach (Mort after enough ore, Hamish after enough hunting and farming), and never two at once.

## What the village outline has to leave room for

For whoever lays out the village: these are the lots the first eleven days use, in the order they are needed. Relationships matter more than exact sizes.

| Day | Lot | How it arrives | Must be |
| --- | --- | --- | --- |
| 1 | Players' cabin, garden bed | Raised from materials | By the fire |
| 2 | Homestead plots, one per player (8) | Staked by each player, anywhere they like | Outside a keep-clear ring around the village, wide enough for the village to grow into |
| 2 | Band House | Staged over days 2 to 4 | First building inside the entrance, door looking straight down the street at the fire |
| 2 | Mayor's cottage | Staged over days 2 to 7 | Across the road from the Band House |
| 3 | Forge, with room for a rack and a grindstone | Restored from a ruin | Village edge |
| 3 | Ore outcrop | Already there | Two minutes' walk from the forge |
| 4 | Practice post | Tobin sets it up | Open ground beside the forge |
| 4 | Trail marker and waystone | Wren | Where the road meets the wood |
| 5 | Hazel's field, on grey ground | Garden plots placed by the family | Village edge, a different side from the forge |
| 6 | Mags' stand | Raised | First lot on the street |
| 7 | Ezgi's wagon spot, six path stones from the road | She parks | At the street entrance |
| 7 to 10 | Three homes: Hazel, Mags, Wren | Ezgi | Home district. Wren's nearest the wood |
| 9 | Village Pavilion | Barn-raising | In sight of the fire |
| 10 | Town Hall | Barn-raising | Beside the Mayor's cottage |
| 11 | Ambrose's tortoise | Walks in | Village edge, on grass |
