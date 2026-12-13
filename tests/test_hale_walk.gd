extends GutTest

const View = preload("res://world/evening/morning_view.gd")
const Town = preload("res://world/evening/village_morning.gd")
const PARK := Vector3(6, 0, 4)
const LANDING := Vector2(6.15, 2.10)


func test_hale_lands_walks_and_addresses_the_audience_on_cue() -> void:
	var view := View.new()
	add_child_autofree(view)
	var town := Town.fresh()
	town.welcomed = true
	var mayor := view.mayor
	view._place_mayor(town, 2.3, true, PARK, LANDING)
	assert_true(mayor.position.is_equal_approx(Town.ground(LANDING)))
	assert_eq(mayor.animation.assigned_animation, &"Walk")
	assert_almost_eq(mayor.animation.speed_scale * View.WALK_SPEED, LANDING.distance_to(Town.MAYOR) / 5.7, .001)
	assert_gt(mayor.animation.get_blend_time(&"Idle", &"Walk"), 0.0)
	assert_gt(mayor.animation.get_blend_time(&"Walk", &"Idle"), 0.0)
	view._place_mayor(town, 5.15, true, PARK, LANDING)
	assert_true(mayor.position.is_equal_approx(Town.ground(LANDING.lerp(Town.MAYOR, .5))))
	var facing := mayor.rotation.y
	view._place_mayor(town, 8.0, true, PARK, LANDING)
	assert_true(mayor.position.is_equal_approx(Town.ground(Town.MAYOR)))
	assert_eq(mayor.animation.assigned_animation, &"Idle")
	assert_almost_eq(angle_difference(facing, mayor.rotation.y), 0.0, .001)
	assert_eq(mayor.animation.speed_scale, 1.0)
	assert_false(mayor.unfocused)


func test_hale_keeps_the_village_clock_and_turns_without_snapping() -> void:
	var view := View.new()
	add_child_autofree(view)
	var town := Town.fresh()
	town.welcomed = true
	var mayor := view.mayor
	var start := maxf(Town.SCENE_SECONDS, Town.speech_times(town.facts)[-1])
	# Use a daytime leg away from the dawn and dusk paths.
	var walk := start + ceilf((625.0 - start) / 30.0) * 30.0 + 26.0
	view._place_mayor(town, walk + 1.0, false, PARK, LANDING)
	var p := Town.mayor_at(town, walk + 1.0)
	assert_true(mayor.position.is_equal_approx(Town.ground(p)))
	assert_eq(mayor.animation.assigned_animation, &"Walk")
	assert_almost_eq(mayor.animation.speed_scale * View.WALK_SPEED, p.distance_to(Town.mayor_at(town, walk + 2.0)), .002)
	view._place_mayor(town, walk + 4.5, false, PARK, LANDING)
	assert_eq(mayor.animation.assigned_animation, &"Idle")
	assert_true(mayor.unfocused)
	var facing := mayor.rotation.y
	view.face_target = mayor.position + Vector3.RIGHT
	view._place_mayor(town, walk + 4.52, false, PARK, LANDING)
	assert_false(mayor.unfocused)
	assert_gt(absf(angle_difference(facing, mayor.rotation.y)), .01)
	assert_lt(absf(angle_difference(facing, mayor.rotation.y)), deg_to_rad(5.41))
	assert_gt(absf(angle_difference(PI * .5, mayor.rotation.y)), .1)
	view.face_target = Vector3.INF
	view._place_mayor(town, 950.0, false, PARK, LANDING)
	assert_eq(mayor.animation.assigned_animation, &"Sit")
	assert_true(mayor.get_meta("seated"))
	assert_true(is_finite(mayor.seat_y))
	assert_eq(mayor.animation.speed_scale, 1.0)
	assert_true(mayor.position.is_equal_approx(Town.ground(Town.mayor_at(town, 950.0))))

func test_hale_boot_and_gaze_correction_is_local_to_his_skeleton() -> void:
	var view := View.new()
	add_child_autofree(view)
	var rig := view.mayor.skeleton
	var posture := rig.get_child(-1) as View.HalePosture
	assert_true(is_instance_valid(posture))
	var head := rig.find_bone("Head")
	var leg := rig.find_bone("LeftFoot")
	var toe := rig.find_bone("LeftToes")
	var ankle := rig.get_bone_global_pose(leg).origin
	var original_toe := rig.get_bone_global_pose(toe).origin
	var original_gaze := rig.get_bone_global_pose(head).basis
	posture._process_modification()
	assert_true(ankle.is_equal_approx(rig.get_bone_global_pose(leg).origin))
	assert_lt(rig.get_bone_global_pose(toe).origin.y, original_toe.y)
	var tilt := rig.get_bone_global_pose(head).basis * original_gaze.inverse()
	assert_lt((tilt * Vector3.BACK).y, -.15)


func test_hale_rests_his_arms_only_while_standing_free() -> void:
	var view := View.new()
	add_child_autofree(view)
	var hale := view.mayor
	hale.set_process(false)
	hale.unfocused = true
	var rig := hale.skeleton
	var posture := rig.get_child(-1) as View.HalePosture
	var left := rig.find_bone("LeftHand")
	var right := rig.find_bone("RightHand")
	for i in 40:
		hale._process(1.0 / 30.0)
	var foot := rig.find_bone("RightFoot")
	var ankle := rig.get_bone_global_pose(foot).origin
	var before_l := rig.get_bone_global_pose(left).origin
	var before_r := rig.get_bone_global_pose(right).origin
	posture._process_modification()
	assert_lt(rig.get_bone_global_pose(left).origin.x, before_l.x - .02)
	assert_gt(rig.get_bone_global_pose(right).origin.x, before_r.x + .02)
	assert_true(ankle.is_equal_approx(rig.get_bone_global_pose(foot).origin))
	assert_lt(hale.guard.worst(), .001)
	# Return the outgoing idle to neutral within the clip crossfade.
	for clip in [&"Idle", &"Walk", &"Wave", &"Sit"]:
		hale.play(&"Walk") # cancels any remaining gesture
		hale.play(&"Idle")
		hale.unfocused = true
		for i in 36:
			hale._process(1.0 / 30.0)
		assert_eq(posture.rest, 1.0)
		hale.unfocused = clip != &"Idle"
		if clip == &"Wave":
			hale.gesture(clip)
		else:
			hale.play(clip)
		hale._process(1.0 / 30.0)
		if clip != &"Sit":
			assert_gt(posture.rest, .8)
			assert_lt(posture.rest, 1.0)
		for i in 6:
			hale._process(1.0 / 30.0)
		assert_eq(hale.animation.assigned_animation, clip)
		assert_eq(posture.rest, 0.0)
		before_l = rig.get_bone_global_pose(left).origin
		before_r = rig.get_bone_global_pose(right).origin
		posture._process_modification()
		assert_true(rig.get_bone_global_pose(left).origin.is_equal_approx(before_l))
		assert_true(rig.get_bone_global_pose(right).origin.is_equal_approx(before_r))
