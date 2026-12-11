extends RefCounted
## A20/A21: whoever says something, their face and body follow: the painted
## face moves its mouth and wears the line's mood, the body makes a gesture.
## Lines may carry "mood" and "gesture"; untagged lines get a gentle guess.
const FacePaint = preload("res://characters/face_paint.gd")

static func say(tree: SceneTree, id: String, text: String, mood := "", gesture := "") -> void:
	if tree == null:
		return
	FacePaint.speak(tree, id, text, mood)
	var move := StringName(gesture) if not gesture.is_empty() else gesture_for(text, StringName(mood) if not mood.is_empty() else FacePaint.mood_for(text))
	if move == &"":
		return
	for body in tree.get_nodes_in_group("speaker_" + id):
		body.gesture(move)

## A gentle guess from the words and mood. Short plain lines often get no
## gesture at all, so villagers don't flap through every sentence.
static func gesture_for(text: String, mood: StringName) -> StringName:
	var t := " " + text.to_lower() + " "
	if t.contains(" ha") and (t.contains("haha") or t.contains(" ha!") or t.contains(" ha,")):
		return &"Laugh"
	for word in [" hello", " welcome", " howdy", " hi ", " hi!", " evening,", " morning!", " goodbye", " bye"]:
		if t.contains(word):
			return &"Wave"
	for word in [" over there", " that way", " look over", " out past", " down the road", " just there", " this way"]:
		if t.contains(word):
			return &"Point"
	for word in [" hmm", " let me think", " i wonder", " wonder ", " maybe "]:
		if t.contains(word):
			return &"Think"
	for word in [" you did", " look at this", " proud", " we did", " not bad", " well done"]:
		if t.contains(word):
			return &"Proud"
	if t.contains("?") and (t.contains(" who knows") or t.contains(" what do") or t.contains(" isn't it") or t.contains(" eh?")):
		return &"Shrug"
	if mood == &"happy" and t.contains("!") and text.length() < 40:
		return &"Laugh"
	for word in [" yes", " aye", " right", " good.", " indeed", " of course", " sure"]:
		if t.contains(word):
			return &"Nod"
	if text.length() > 45:
		return &"Talk"
	return &""
