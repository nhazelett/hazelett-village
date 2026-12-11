extends GutTest
## A19: focused conversations and seen-once scene skipping.

const Talk = preload("res://world/evening/talk_focus.gd")

class FakeBody extends Node3D:
	var controls_enabled := true
	var orbit = null

func _talk() -> Array:
	var root := Node3D.new()
	add_child_autofree(root)
	var hud := CanvasLayer.new()
	root.add_child(hud)
	var talk := Talk.new()
	root.add_child(talk)
	talk.setup(hud, root)
	var body := FakeBody.new()
	root.add_child(body)
	return [talk, body]

func test_two_shot_frames_both_faces_from_behind_the_player() -> void:
	var me := Vector3(0, 0, 0)
	var them := Vector3(0, 0, -3)
	var shot := Talk.two_shot(me, them)
	assert_gt(shot.origin.z, me.z, "camera stands behind the player")
	assert_gt(shot.origin.x, me.x, "and over their right shoulder")
	var forward := -shot.basis.z
	assert_gt(forward.dot((them + Vector3.UP*1.55 - shot.origin).normalized()), 0.9, "the villager's face is in view")
	assert_lt(shot.origin.distance_to(me + Vector3.UP*1.55), 2.5, "close in, not the wide orbit camera")

func test_conversation_freezes_player_shows_lines_and_steps_out() -> void:
	var pair := _talk()
	var talk = pair[0]
	var body = pair[1]
	talk.begin("bramble", body, Vector3(0, 0, -2))
	assert_true(talk.active)
	assert_false(body.controls_enabled, "the player stands still while talking")
	assert_true(talk.camera.current)
	talk.say({"speaker":"bramble", "text":"First."})
	talk.say({"speaker":"bramble", "text":"Second."})
	assert_true(talk.card.visible)
	assert_eq(talk.shown.text, "First.")
	assert_eq(talk.hint.text, "E  ·  Next")
	assert_true(talk.advance())
	assert_eq(talk.shown.text, "Second.")
	assert_eq(talk.hint.text, "E  ·  Goodbye")
	assert_false(talk.advance(), "E on the last line says goodbye")
	assert_false(talk.active)
	assert_true(body.controls_enabled, "controls come back")
	assert_false(talk.card.visible)

func test_nothing_to_say_ends_quietly() -> void:
	var pair := _talk()
	var talk = pair[0]
	talk.begin("clem", pair[1], Vector3(1, 0, 1))
	assert_true(talk.advance(), "waits a moment for the host's reply")
	talk._process(Talk.WAIT + 0.1)
	assert_false(talk.active)
	assert_true(pair[1].controls_enabled)

func test_scenes_are_skippable_only_once_seen() -> void:
	var prefs = preload("res://ui/preferences.gd").new()
	add_child_autofree(prefs)
	prefs.load_file("user://a19-scenes-test.cfg")
	if prefs.config.has_section("scenes"):
		prefs.config.erase_section("scenes")
	assert_false(prefs.seen("mayor_welcome"))
	prefs.mark_seen("mayor_welcome")
	assert_true(prefs.seen("mayor_welcome"))
	assert_false(prefs.seen("wagon_arrival"))
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://a19-scenes-test.cfg"))
