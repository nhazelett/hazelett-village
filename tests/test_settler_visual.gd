extends GutTest

const Player = preload("res://world/player.tscn")
const Movement = preload("res://world/movement.gd")
const Slots = preload("res://network/player_slots.gd")


func spawn_player(slot: int) -> CharacterBody3D:
	var body = Player.instantiate()
	body.configure({
		"slot": slot, "peer": slot + 10, "display_name": "Player %d" % slot,
		"color": Slots.color_for(slot).to_html(false), "start": Vector3.ZERO, "yaw": 0.0
	})
	add_child_autofree(body)
	return body


func test_players_have_independent_tunics_on_the_shared_mesh() -> void:
	var one := spawn_player(1)
	var two := spawn_player(2)
	var a: MeshInstance3D = one.get_node("Settler").mesh
	var b: MeshInstance3D = two.get_node("Settler").mesh
	assert_same(a.mesh, b.mesh)
	assert_eq(one.get_node("Name").text, "Player 1")
	var tunics := 0
	for i in a.mesh.get_surface_count():
		if a.mesh.surface_get_material(i).resource_name == "Tunic":
			tunics += 1
			assert_not_same(a.get_active_material(i), b.get_active_material(i))
			assert_eq(a.get_active_material(i).albedo_color, Slots.color_for(1))
			assert_eq(b.get_active_material(i).albedo_color, Slots.color_for(2))
		else:
			assert_same(a.get_active_material(i), b.get_active_material(i))
	assert_eq(tunics, 1)


func test_imported_clips_follow_motion_and_ground_contact() -> void:
	var visual = spawn_player(1).get_node("Settler")
	var player: AnimationPlayer = visual.animation
	for sample in [
		[Vector3.ZERO, true, &"Idle"], [Vector3.RIGHT * 1.5, true, &"move/Walk"],
		[Vector3.RIGHT * Movement.WALK, true, &"move/Jog"],
		[Vector3.RIGHT * Movement.RUN, true, &"move/SprintB"], [Vector3.UP * Movement.JUMP, false, &"Jump"],
		[Vector3.DOWN, false, &"Fall"], [Vector3.ZERO, true, &"Idle"]
	]:
		visual.update_motion(sample[0], sample[1])
		assert_eq(player.assigned_animation, sample[2])
		var clip := player.get_animation(sample[2])
		assert_not_null(clip)
		assert_gt(clip.get_track_count(), 1)
		if sample[2] != &"Jump":
			assert_eq(clip.loop_mode, Animation.LOOP_LINEAR)


func test_dodges_play_over_locomotion_and_hand_back() -> void:
	var body := spawn_player(1)
	var visual = body.get_node("Settler")
	visual.play_action(&"move/Roll", 0.9)
	assert_eq(visual.animation.assigned_animation, &"move/Roll")
	visual.update_motion(Vector3.RIGHT * Movement.WALK, true, 0.5)
	assert_eq(visual.animation.assigned_animation, &"move/Roll", "a roll isn't cut short by running")
	visual.update_motion(Vector3.RIGHT * Movement.WALK, true, 0.5)
	assert_eq(visual.animation.assigned_animation, &"move/Jog", "then running takes over again")
	for clip in [&"move/Sidestep", &"move/Roll", &"move/TurnLeft", &"move/TurnRight"]:
		assert_true(visual.animation.has_animation(clip), String(clip))
		assert_eq(visual.animation.get_animation(clip).loop_mode, Animation.LOOP_NONE)


func test_dodges_lift_the_body_and_land_it() -> void:
	# Nick 2026-12-11: lift the player off the ground a little when dodging.
	var body := spawn_player(1)
	var visual: Node3D = body.get_node("Settler")
	# The visual starts at the feet, below the capsule centre.
	var baseline := visual.position.y
	for kind in ["roll", "sidestep"]:
		body.show_dodge(kind)
		var peak := 0.0
		for i in 60:
			await get_tree().process_frame
			peak = maxf(peak, visual.position.y - baseline)
		assert_gt(peak, 0.15, kind + " leaves the ground")
		assert_almost_eq(visual.position.y, baseline, 0.001, kind + " lands back exactly")


func test_feel_file_holds_the_dodge_numbers() -> void:
	var Feel = load("res://world/feel.gd")
	for kind in ["sidestep", "roll"]:
		for key in ["seconds", "metres", "safe_seconds", "anim_seconds", "cooldown"]:
			assert_gt(float(Feel.get_value(kind, key)), 0.0, kind + " " + key)
	assert_gt(float(Feel.get_value("roll", "metres")), float(Feel.get_value("sidestep", "metres")), "a roll goes further")


func test_c3_hit_and_fall_clips_hold_until_released() -> void:
	var visual = spawn_player(1).get_node("Settler")
	for clip in [&"move/HitLight", &"move/HitHeavy", &"move/Down1", &"move/Down2", &"move/Down3", &"move/GetUp", &"move/GetUpFront"]:
		assert_true(visual.has_clip(clip), "missing %s" % clip)
	visual.play_action(&"move/Down2", 1.0, 0.08, true)
	for i in 300:
		visual.update_motion(Vector3.ZERO, true, 1.0 / 60.0)
	assert_eq(visual.action, &"move/Down2", "a held fall stays down")
	visual.play_action(&"move/GetUp", 0.5)
	for i in 40:
		visual.update_motion(Vector3.ZERO, true, 1.0 / 60.0)
	assert_eq(visual.action, &"", "getting up hands back to locomotion")
	visual.play_action(&"move/Nope", 1.0)
	assert_eq(visual.action, &"", "a missing clip is skipped quietly")
