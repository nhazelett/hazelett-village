extends RefCounted
## Writer notes. Keys follow the catalog, never text that can be rewritten.
const NOTES := {
	"arrival.0": "The family comes down the old road. Bramble is alone beside a dying fire. This is the first thing he says when someone speaks to him.",
	"arrival.1": "Bramble turns to the first player by name. He needs wood. The next line gives the household its target.",
	"second": "Another player speaks to Bramble for the first time after the fire task has begun. This is a separate greeting.",
	"returning": "A player speaks to Bramble again after at least two real days away. He remembers them.",
	"embers.accept.0": "Bramble asks for ten logs. Larger groups hear the alternate version with the exact count instead.",
	"embers.accept_scaled.0": "Only larger groups hear this version of the request. The game fills in the number of logs for this family.",
	"embers.half.0": "The family has gathered half the wood. Bramble calls out encouragement while they work.",
	"embers.done.0": "Someone returns to Bramble with enough wood. The fire brightens and he gets out his banjo.",
	"embers.done.1": "With the fire going, Bramble finally has an audience. He is about to ask for a cabin.",
	"cabin.accept.0": "The fire is lit. Now the family needs a shared cabin with a floor, walls, a roof and a working door.",
	"cabin.hint.0": "The cabin has stalled for three minutes. Bramble offers a starting point. Players who keep building may never hear this.",
	"cabin.roof_hint.0": "The cabin is still missing roof coverage after a minute. This hint only plays if the gap persists.",
	"cabin.done.0": "The last piece makes the cabin habitable. It becomes the shared home. Bramble turns his attention to food.",
	"garden.accept.0": "The cabin is finished. Bramble asks for a garden bed. The family can choose the spot and leave it unfenced.",
	"garden.bed_placed.0": "The first bed is down. Bramble comments on the optional fence before handing over the seeds.",
	"garden.done.0": "Bramble hands over a seed pouch. With the garden started, he can finally tell the family who he is waiting for.",
	"road.accept.0": "Bramble lets the family in on a secret. An old friend who plays fiddle is on her way. We have yet to see Clem.",
	"road.accept.1": "The family needs to light six posts on the old road so Clem can find the clearing.",
	"road.half.0": "Half the posts are lit. Bramble is watching the road and teasing his old friend.",
	"road.done.0": "The last lantern lights up. Bramble hears wheels. His voice carries over the first glimpse of the wagon.",
	"wagon.0": "The ox stops in the clearing. Bramble recognizes the driver as she climbs down. This is their first exchange in front of the family.",
	"wagon.1": "Clem is on the ground beside the wagon. She greets Bramble and takes in what the family has built.",
	"wagon.2": "Bramble answers Clem from his bench. She has just noticed the cabin the players built.",
	"wagon.3": "Clem turns her attention to the builders. She is seeing their work for the first time.",
	"wagon.4": "Clem heads for the empty bench by the fire. As soon as she sits, her fiddle joins Bramble's banjo.",
	"wagon.5": "A snore interrupts the music. The Mayor is asleep in the back of the wagon. He climbs out of it tomorrow morning.",
	"wagon.6": "Both friends are playing now. This is an on-screen tip for the player. Neither musician speaks it.",
	"wagon.7": "Bramble gets the last word over their duet. The camera pulls back and the family gets control again.",
	"welcome.0": "The morning after Clem arrives, Hale wakes up in the wagon and scrambles out. He has yet to introduce himself.",
	"welcome.1": "Hale collects himself and introduces himself to the family for the first time.",
	"welcome.2": "The Mayor explains why he came. Bramble had written to tell him about the family.",
	"welcome.3": "Hale looks around at the family's cabin, garden and lit road. These are the jobs they finished yesterday.",
	"welcome.4": "Hale thanks the players who gathered the first wood and lit the last lantern. Missing names drop out of the speech.",
	"welcome.5": "Hale tries to write down the names. The joke lands when he realizes what he is holding.",
	"welcome.6": "After the turnip joke, Hale turns serious. He is explaining why the family belongs here.",
	"welcome.7": "Hale offers to help. He is about to give everyone a place of their own.",
	"welcome.8": "Hale closes his speech. Each player can now plant a flag on a free plot outside the town center.",
	"mayor.returning": "Hale greets a returning player around town. This greeting stands alone.",
	"mayor.complete": "A player has planted a flag. Hale says whose homestead it is using that player's name.",
	"wall.ask": "Hale is trying to put up his cottage. The wall keeps tipping and he needs someone to brace it.",
	"wall.thanks": "The player has held the wall long enough for Hale to nail it in place. He celebrates with Baxter.",
	"mayor.tomorrow": "At the end of Day 2, Tobin's letter has arrived. Hale starts a grand speech as he nods off.",
	"hello.clem.bramble": "Clem passes Bramble in the village. This is a passing remark between the musicians.",
	"hello.mayor.bramble": "Hale passes Bramble on his rounds. The player overhears him.",
	"hello.mayor.clem": "Hale greets Clem in passing and mentions his dog Baxter.",
	"tobin.soot": "The player reaches the ruined forge. Soot the cat has Tobin's last good glove. The smith is talking to Soot.",
	"tobin.trio": "The forge is working again. Tobin is about to join the other musicians despite what he says.",
	"wren.gift": "At the fire on Day 4, Tobin gives this player an iron sword bearing their name. The practice post is next.",
	"wren.entrance": "At the trail sign, Pip flies to Wren. Hale realizes a visitor has appeared behind him.",
	"wren.why_tracks": "Wren explains what Pip noticed about a hare. She wants the player to check its paw, then teaches them how to follow it.",
	"wren.tracks": "Before the player follows the tracks, Wren shows how to approach quietly so the hare stays put.",
	"wren.found_hare": "The family has caught sight of the hare. Wren stops nearby and checks its paw from a distance.",
	"wren.lead_on": "The hare is safe. Wren invites the player to go with her to the waystone.",
	"wren.glade": "The first glade is clear and birdsong has returned. Wren pauses before the walk home.",
	"wren.letter": "At night after the glade, the family hears Hazel's reply. This is her letter, read aloud in the village.",
	"idle.clem.0": "A player stops to chat with Clem after her arrival. Only one greeting plays per visit. This is variation 1 of 3.",
	"idle.clem.1": "A player stops to chat with Clem after her arrival. Only one greeting plays per visit. This is variation 2 of 3.",
	"idle.clem.2": "A player stops to chat with Clem after her arrival. Only one greeting plays per visit. This is variation 3 of 3.",
	"idle.bramble.0": "A player stops to chat with Bramble. Only one greeting plays per visit. This is variation 1 of 3.",
	"idle.bramble.1": "A player stops to chat with Bramble. Only one greeting plays per visit. This is variation 2 of 3.",
	"idle.bramble.2": "A player stops to chat with Bramble. Only one greeting plays per visit. This is variation 3 of 3.",
	"mayor.idle.0": "A player stops to chat with Hale after his welcome. Only one greeting plays per visit. This is variation 1 of 2.",
	"mayor.idle.1": "A player stops to chat with Hale after his welcome. Only one greeting plays per visit. This is variation 2 of 2."
}
const RUNS := [
	["arrival.0","arrival.1","embers.accept.0"],
	["arrival.1","embers.accept_scaled.0"],
	["embers.done.0","embers.done.1","cabin.accept.0"],
	["cabin.done.0","garden.accept.0"],
	["garden.bed_placed.0","garden.done.0","road.accept.0","road.accept.1"],
	["road.done.0","wagon.0","wagon.1","wagon.2","wagon.3","wagon.4","wagon.5","wagon.6","wagon.7"],
	["welcome.0","welcome.1","welcome.2","welcome.3","welcome.4","welcome.5","welcome.6","welcome.7","welcome.8"],
	["wren.entrance","wren.why_tracks","wren.tracks"],
	["wren.found_hare","wren.lead_on"]
]

static func run_for(id: String) -> Array:
	for group: Array in RUNS:
		if id in group:
			return group
	return [id]

static func neighbor(id: String,direction: int) -> String:
	var group := run_for(id)
	var index := group.find(id)+direction
	return group[index] if index>=0 and index<group.size() else ""
