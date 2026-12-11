extends GutTest
## Feel lab (F7): overrides sit on top of feel.json, save and load again, and
## the game reads them live (speeds, clips, camera).

const Feel = preload("res://world/feel.gd")
const Movement = preload("res://world/movement.gd")
const Lab = preload("res://ui/feel_lab.gd")
const Player = preload("res://world/player.tscn")
const Slots = preload("res://network/player_slots.gd")
const PATH := "user://test_feel_lab.json"


func before_each() -> void:
	if FileAccess.file_exists(PATH):
		DirAccess.remove_absolute(PATH)
	Feel.reload_from(PATH)


func after_all() -> void:
	if FileAccess.file_exists(PATH):
		DirAccess.remove_absolute(PATH)
	Feel.reload_from("user://test_feel_lab_none.json")


func test_overrides_change_values_and_reset_to_the_file() -> void:
	assert_eq(Movement.jog_speed(), Movement.WALK, "feel.json ships the old constants")
	assert_eq(Movement.sprint_speed(), Movement.RUN)
	Feel.set_value("move", "sprint_speed", 7.4)
	Feel.set_value("turn_speed", "", 20.0)
	Feel.set_value("clips", "roll", "move/RollB")
	assert_eq(Movement.sprint_speed(), 7.4)
	assert_eq(float(Feel.get_value("turn_speed")), 20.0)
	assert_eq(Feel.clip("roll"), &"move/RollB")
	assert_eq(float(Feel.get_value("move")["jog_speed"]), Movement.WALK, "A whole group merges overrides over the file")
	assert_true(Feel.is_changed("move", "sprint_speed"))
	Feel.set_value("move", "sprint_speed", Movement.RUN)
	assert_false(Feel.is_changed("move", "sprint_speed"), "Dragging back to the file's value is no change")
	Feel.reset_all()
	assert_eq(Feel.clip("roll"), &"move/Roll")
	assert_true(Feel.changes().is_empty())


func test_saved_changes_load_next_launch() -> void:
	Feel.set_value("roll", "metres", 4.5)
	Feel.set_value("clips", "fall", "move/Down2")
	var dated := Feel.save_overrides("9.9.9")
	assert_true(FileAccess.file_exists(PATH))
	assert_true(FileAccess.file_exists(dated), "A dated copy is kept too")
	var saved: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	assert_eq(saved.version, "9.9.9")
	assert_eq(saved.values, {"roll": {"metres": 4.5}, "clips": {"fall": "move/Down2"}}, "Only changed numbers are written")
	Feel.reload_from(PATH)
	assert_eq(float(Feel.get_value("roll", "metres")), 4.5)
	assert_eq(Feel.clip("fall"), &"move/Down2")
	DirAccess.remove_absolute(dated)


func test_picked_clips_play_and_every_choice_exists() -> void:
	var body = Player.instantiate()
	body.configure({"slot": 1, "peer": 11, "display_name": "P", "color": Slots.color_for(1).to_html(false), "start": Vector3.ZERO, "yaw": 0.0})
	add_child_autofree(body)
	var visual = body.get_node("Settler")
	var lab = Lab.new()
	add_child_autofree(lab)
	for entry in Lab.SLOTS:
		var options: Array[String] = lab.choices(entry[0])
		assert_gt(options.size(), 1, "%s offers more than one move" % entry[0])
		assert_eq(options[0], String(Feel.default_value("clips", entry[0])), "The game's pick comes first")
		for clip in options:
			assert_true(clip in ["random", "two_hand"] or visual.has_clip(StringName(clip)), "%s can play %s" % [entry[0], clip])
	assert_eq(visual.locomotion_clip(Movement.WALK, true, false), &"move/Jog")
	Feel.set_value("clips", "jog", "move/JogB")
	assert_eq(visual.locomotion_clip(Movement.WALK, true, false), &"move/JogB", "The picker swaps the running clip")
	assert_eq(visual.locomotion_clip(5.5, true, false), &"move/SprintB")
	Feel.set_value("move", "sprint_speed", 8.5)
	assert_eq(visual.locomotion_clip(5.5, true, false), &"move/JogB", "A faster sprint moves the sprint threshold up")
	body.show_dodge("roll")
	Feel.set_value("clips", "roll", "move/RollC")
	body.show_dodge("roll")
	assert_eq(visual.action, &"move/RollC")
	assert_eq(body.get_up_clip("move/Down3"), Feel.clip("get_up_front"))
	assert_eq(body.get_up_clip("move/Down1"), Feel.clip("get_up"))


func test_every_slider_points_at_a_number_in_feel_json() -> void:
	for section in Lab.SECTIONS:
		for spec in section[1]:
			var value: Variant = Feel.default_value(spec[0], spec[1])
			assert_true(value is float or value is int, "%s/%s is a number in feel.json" % [spec[0], spec[1]])
			assert_between(float(value), float(spec[3]), float(spec[4]), "%s/%s default fits its slider" % [spec[0], spec[1]])


func test_lab_sliders_write_overrides() -> void:
	var lab = Lab.new()
	add_child_autofree(lab)
	lab.toggle(true)
	var row: Dictionary = lab._rows["camera/distance"]
	row.slider.value = 6.5
	assert_eq(Feel.number("camera", "distance"), 6.5)
	assert_true(row.reset.visible, "A changed row shows its reset arrow")
	row.reset.pressed.emit()
	assert_eq(Feel.number("camera", "distance"), 4.0)
