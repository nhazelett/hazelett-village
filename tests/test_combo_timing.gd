extends GutTest
## Combo Studio timing (Nick, 2026-12-12): Tap it while the combo plays and the
## hits move to your clicks; a cancel point the sword honours; a sheet for Chat.

const ComboPose = preload("res://world/combo_pose.gd")
const Studio = preload("res://ui/combo_studio.gd")
const Timeline = preload("res://ui/combo_timeline.gd")
const SwordPlay = preload("res://world/sword_play.gd")


func before_each() -> void:
	ComboPose.user_path = "user://test_combos.json"
	if FileAccess.file_exists(ComboPose.user_path):
		DirAccess.remove_absolute(ComboPose.user_path)


func after_all() -> void:
	ComboPose.user_path = "user://combos.json"
	SwordPlay.reload()


func _studio() -> Studio:
	var studio := Studio.new()
	add_child_autofree(studio)
	studio.combos = [ComboPose.tidy({"name": "Timing test", "recover": 0.3, "beats": [ComboPose.new_beat(0.2), ComboPose.new_beat(0.5), ComboPose.new_beat(0.8)]})]
	studio._select_combo(0)
	return studio


func test_tap_it_moves_the_hits_to_your_clicks() -> void:
	var studio := _studio()
	studio.start_take(100.0)
	studio.take_tap(100.15)
	studio.take_tap(100.33)
	studio.finish_take()
	var at: Array = studio.combos[0].beats.map(func(b): return float(b.at))
	assert_almost_eq(at[0], 0.15, 0.001)
	assert_almost_eq(at[1], 0.33, 0.001)
	assert_almost_eq(at[2], 0.8, 0.001, "a hit you didn't click keeps its time")
	assert_false(studio._tapping)


func test_extra_clicks_add_hits_and_dragging_keeps_order() -> void:
	var studio := _studio()
	studio.apply_times([0.1, 0.25, 0.4, 0.55])
	assert_eq((studio.combos[0].beats as Array).size(), 4)
	studio._drag_beat(0, 0.3)
	var at: Array = studio.combos[0].beats.map(func(b): return float(b.at))
	assert_eq(at, [0.25, 0.3, 0.4, 0.55], "beats stay in time order")
	assert_eq(studio.beat, 1, "the dragged hit stays selected")
	studio._set_timing("cancel_after", 0.62)
	assert_almost_eq(Timeline.cancel_point(studio.combos[0]), 0.62, 0.001)


func test_the_sword_honours_the_cancel_point() -> void:
	var play := SwordPlay.new()
	play.combo = {"beats": [{"at": 0.15, "hit": true}], "recover": 0.4}
	play.current = "test"
	play.started = 0.0
	play.length = 0.55
	assert_false(play.can_cancel(0.1))
	assert_true(play.can_cancel(0.21), "default: just after the hit lands")
	play.combo["cancel_after"] = 0.35
	assert_false(play.can_cancel(0.3), "the green edge moved later")
	assert_true(play.can_cancel(0.36))


func test_timing_sheet_for_chat() -> void:
	var studio := _studio()
	studio.combos[0]["cancel_after"] = 0.85
	var path := studio.save_timing(studio.combos[0])
	assert_ne(path, "")
	var sheet: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("user://combo_timing/timing_test.json"))
	assert_eq((sheet.hits as Array).size(), 3)
	assert_eq(sheet.gaps_between_hits, [0.3, 0.3])
	assert_almost_eq(float(sheet.cancel_after), 0.85, 0.001)
	assert_almost_eq(float(sheet.total), 1.1, 0.001)


func test_record_rhythm_logs_swing_swing_spell_from_the_buttons() -> void:
	var studio := _studio()
	studio._toggle_record()
	studio.record_tap(5.0, "swing")
	studio.record_tap(5.25, "swing")
	studio.record_tap(5.6, "spell")
	studio.finish_recording()
	var types: Array = studio.combos[0].beats.map(func(b): return str(b.type))
	assert_eq(types, ["swing", "swing", "spell"])
	assert_almost_eq(float(studio.combos[0].beats[0].at), Studio.LEAD, 0.001, "the first tap starts the combo, however long you waited")
