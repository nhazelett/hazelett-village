extends GutTest
## A21: shared talking gestures for every Meshy villager.

const Human = preload("res://characters/meshy_humanoid.gd")
const Speech = preload("res://characters/speech.gd")
const NAMES := ["Talk","Nod","Wave","Laugh","Shrug","Point","Think","Proud"]

func _villager(id := "mayor") -> Node3D:
	var body := Human.new()
	add_child_autofree(body)
	body.setup("res://art/meshy/characters/%s.glb" % id, 1.8)
	return body

func _run(body: Node3D, seconds: float) -> void:
	for i in int(seconds * 30):
		body._process(1.0 / 30.0)

func test_library_has_every_gesture_standing_and_seated() -> void:
	var lib: AnimationLibrary = Human.CLIPS
	for name in NAMES:
		assert_true(lib.has_animation(name), name)
		assert_true(lib.has_animation(name + "Sit"), name + "Sit")
		var clip := lib.get_animation(name)
		assert_between(clip.length, 1.5, 6.0, name)
		assert_eq(clip.loop_mode, Animation.LOOP_NONE, name)

func test_gesture_plays_over_idle_and_hands_back() -> void:
	var body := _villager()
	body.play(&"Idle")
	body.gesture(&"Wave")
	assert_eq(body.animation.assigned_animation, &"Wave")
	body.play(&"Idle") # callers keep asking for their base clip every frame
	assert_eq(body.animation.assigned_animation, &"Wave", "the base clip doesn't cut the gesture short")
	_run(body, 3.5)
	assert_eq(body.animation.assigned_animation, &"Idle")

func test_seated_villagers_gesture_with_their_upper_body() -> void:
	var body := _villager()
	body.play(&"Sit")
	body.gesture(&"Laugh")
	assert_eq(body.animation.assigned_animation, &"LaughSit")
	var clip: Animation = body.animation.get_animation(&"LaughSit")
	for i in clip.get_track_count():
		var bone := String(clip.track_get_path(i).get_concatenated_subnames())
		if bone == "Hips" or bone.ends_with("Leg") or bone.ends_with("Foot"):
			assert_eq(clip.track_get_key_count(i), 1, "seated %s holds still" % bone)

func test_walking_cancels_and_ignores_gestures() -> void:
	var body := _villager()
	body.play(&"Idle")
	body.gesture(&"Think")
	body.play(&"Walk")
	assert_eq(body.animation.assigned_animation, &"Walk")
	body.gesture(&"Wave")
	assert_eq(body.animation.assigned_animation, &"Walk")

func test_musicians_nod_instead_of_waving() -> void:
	var body := _villager("bramble")
	body.arms_busy = true
	body.play(&"Idle")
	body.gesture(&"Wave")
	assert_eq(body.animation.assigned_animation, &"Nod")

func test_speech_moves_the_speaker() -> void:
	var body := _villager("clem")
	body.play(&"Idle")
	Speech.say(get_tree(), "clem", "Hello there!", "", "")
	assert_eq(body.animation.assigned_animation, &"Wave")
	Speech.say(get_tree(), "clem", "Fine.", "", "Shrug")
	assert_eq(body.animation.assigned_animation, &"Shrug", "an authored gesture wins")

func test_gesture_guesses() -> void:
	assert_eq(Speech.gesture_for("Haha! Not again.", &"happy"), &"Laugh")
	assert_eq(Speech.gesture_for("Welcome to the clearing.", &""), &"Wave")
	assert_eq(Speech.gesture_for("The well is over there.", &""), &"Point")
	assert_eq(Speech.gesture_for("Hmm. Turnips, maybe.", &""), &"Think")
	assert_eq(Speech.gesture_for("Look at this fence you built.", &""), &"Proud")
	assert_eq(Speech.gesture_for("Aye.", &""), &"Nod")
	assert_eq(Speech.gesture_for("Beans.", &""), &"", "short plain lines stay still")
