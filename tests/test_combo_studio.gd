extends GutTest
## C4 Combo Studio: beats from tapped rhythm, poses blended on the settler,
## jumps that land, spins that end facing forward, saving for Claude.

const ComboPose = preload("res://world/combo_pose.gd")
const Studio = preload("res://ui/combo_studio.gd")
const Player = preload("res://world/player.tscn")
const Slots = preload("res://network/player_slots.gd")


func before_each() -> void:
	ComboPose.user_path = "user://test_combos.json"
	if FileAccess.file_exists(ComboPose.user_path):
		DirAccess.remove_absolute(ComboPose.user_path)


func after_all() -> void:
	ComboPose.user_path = "user://combos.json"


func leap() -> Dictionary:
	for item in ComboPose.load_all():
		if str(item.name).begins_with("Spinning leap"):
			return item
	return {}


func test_shipped_combos_load_with_every_field() -> void:
	var all := ComboPose.load_all()
	assert_gt(all.size(), 1)
	for item: Dictionary in all:
		assert_false((item.beats as Array).is_empty(), str(item.name))
		for b: Dictionary in item.beats:
			assert_true(str(b.type) in ComboPose.TYPES)
			for key in ComboPose.keys():
				assert_true(b.pose.has(key), "%s has %s" % [item.name, key])
	assert_false(leap().is_empty(), "the horizontal jump with three spins ships as an example")


func test_pose_hits_each_beat_exactly_and_lands_at_the_end() -> void:
	var item := leap()
	for b: Dictionary in item.beats:
		var pose := ComboPose.sample(item, float(b.at))
		for key in ComboPose.keys():
			assert_almost_eq(float(pose[key]), float(b.pose[key]), 0.001, "%s at %.2f" % [key, float(b.at)])
	var end := ComboPose.sample(item, ComboPose.length_of(item))
	assert_almost_eq(float(end.height), 0.0, 0.001, "jumps land")
	assert_almost_eq(float(end.spin_y), 3.0, 0.001, "three whole spins: facing forward again")
	assert_almost_eq(float(end.forward), float(item.beats[-1].pose.forward), 0.001, "travel is kept")
	var start := ComboPose.sample(item, 0.0)
	assert_almost_eq(float(start.crouch), 0.0, 0.001, "starts standing")


func test_spins_turn_at_an_even_speed_through_a_beat() -> void:
	var item := ComboPose.tidy({"name": "spin", "beats": [
		{"at": 0.2, "pose": {}}, {"at": 1.2, "pose": {"spin_y": 2.0}}]})
	assert_almost_eq(float(ComboPose.sample(item, 0.45).spin_y), 0.5, 0.001)
	assert_almost_eq(float(ComboPose.sample(item, 0.7).spin_y), 1.0, 0.001)


func test_tapped_rhythm_becomes_beats_and_keeps_poses() -> void:
	var studio := Studio.new()
	add_child_autofree(studio)
	studio._add_combo(studio._blank("Rhythm"))
	studio._beats_of()[0].pose.twist = 40.0
	studio._toggle_record()
	for t in [10.0, 10.3, 10.75]:
		studio.record_tap(t)
	studio.finish_recording()
	var beats: Array = studio._beats_of()
	assert_eq(beats.size(), 3)
	assert_almost_eq(float(beats[0].at), Studio.LEAD, 0.001)
	assert_almost_eq(float(beats[1].at), Studio.LEAD + 0.3, 0.001)
	assert_almost_eq(float(beats[2].at), Studio.LEAD + 0.75, 0.001)
	assert_eq(float(beats[0].pose.twist), 40.0, "the first hit keeps its pose")
	assert_eq(float(beats[2].pose.twist), 40.0, "new hits start from the last pose")


func test_saved_combos_come_back_and_override_by_name() -> void:
	var all := ComboPose.load_all()
	var mine: Dictionary = all[0].duplicate(true)
	mine.beats[0].pose.twist = 77.0
	assert_ne(ComboPose.save_all([mine]), "")
	var again := ComboPose.load_all()
	assert_eq(again.size(), all.size(), "same name replaces, doesn't duplicate")
	assert_eq(float(again[0].beats[0].pose.twist), 77.0)


func test_pose_moves_the_settler_body_and_model() -> void:
	var body = Player.instantiate()
	body.configure({"slot": 1, "peer": 11, "display_name": "P", "color": Slots.color_for(1).to_html(false), "start": Vector3.ZERO, "yaw": 0.0})
	add_child_autofree(body)
	await wait_physics_frames(2)
	var settler = body.get_node("Settler")
	assert_not_null(settler.combo, "the settler carries the combo modifier")
	var item := ComboPose.tidy({"name": "up", "beats": [{"at": 0.2, "pose": {"r_reach": 170.0, "height": 1.0, "spin_y": 0.25}}]})
	settler.combo.hold(item, 0.2)
	await wait_process_frames(3)
	assert_true(settler.combo.active, "the pose is held")
	var model: Node3D = settler.get_node("Model")
	assert_almost_eq(model.position.y - settler.combo.base.origin.y, 1.0, 0.05, "jump height moves the body")
	settler.combo.stop()
	assert_eq(model.transform, settler.combo.base, "stopping puts the body back")
