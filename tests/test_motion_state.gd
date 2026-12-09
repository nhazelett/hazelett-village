extends GutTest

const MotionState = preload("res://network/motion_state.gd")


func test_host_limits_distance_using_elapsed_time() -> void:
	var motion := MotionState.new(Vector3(0, 1, 0), 1000)
	assert_true(motion.accept(Vector3(0.2, 1, 0), 0.1, 1050))
	assert_false(motion.accept(Vector3(9, 1, 0), 0.1, 1051))
	assert_eq(motion.position, Vector3(0.2, 1, 0))
	assert_false(motion.accept(Vector3(0.2, INF, 0), 0.1, 1100))
	assert_true(motion.accept(Vector3(0.4, 1.2, 0), 0.1, 1100))


func test_repeated_packets_do_not_refill_movement_allowance() -> void:
	var motion := MotionState.new(Vector3(0, 1, 0), 1000)
	var increment := MotionState.HORIZONTAL_LIMIT * MotionState.JITTER_WINDOW / 6.1
	for step in range(1, 7):
		assert_true(motion.accept(Vector3(step * increment, 1, 0), 0.0, 1000))
	assert_false(motion.accept(Vector3(7 * increment, 1, 0), 0.0, 1000))


func test_run_speed_client_crosses_uneven_ground_after_half_second_gap() -> void:
	var start := Vector3(-18, 0, 5)
	start.y = MotionState.Ground.height_at(start.x, start.z) + MotionState.Movement.HALF_HEIGHT
	var motion := MotionState.new(start, 0)
	var now := 0
	for interval: int in [50, 50, 500, 50, 50]:
		now += interval
		var x := start.x + now * 0.001 * MotionState.Movement.RUN
		var y := MotionState.Ground.height_at(x, start.z) + MotionState.Movement.HALF_HEIGHT
		assert_true(motion.accept(Vector3(x, y, start.z), 0.0, now))


func test_teleporting_client_is_rejected_even_after_idle() -> void:
	var start := MotionState.Movement.spawn_position(2)
	var motion := MotionState.new(start, 0)
	assert_false(motion.accept(start + Vector3.RIGHT * 14.0, 0.0, 20000))
	assert_eq(motion.position, start)


func test_ground_height_and_clearing_edges_bound_positions() -> void:
	var x := MotionState.Movement.EDGE - 0.2
	var start := Vector3(x, MotionState.Ground.height_at(x, 2.0) + 0.9, 2)
	var motion := MotionState.new(start, 0)
	assert_false(motion.accept(start + Vector3.RIGHT * 0.5, 0.0, 1000))
	assert_false(motion.accept(start - Vector3.UP * 0.6, 0.0, 1000))


func test_lost_updates_allow_elapsed_run_distance_only_on_the_host_clock() -> void:
	var start := MotionState.Movement.spawn_position(2)
	var motion := MotionState.new(start, 0)
	var end := start + Vector3.LEFT * MotionState.Movement.RUN * 0.85
	end.y = MotionState.Ground.height_at(end.x, end.z) + MotionState.Movement.HALF_HEIGHT
	assert_false(motion.accept(end, 0, 1, 16))
	assert_true(motion.accept(end, 0, 851, 16))


func test_honest_movement_in_a_one_second_packet_burst_is_never_corrected() -> void:
	var start := MotionState.Movement.spawn_position(2)
	var motion := MotionState.new(start, 1000)
	assert_true(motion.accept(start, 0, 1000, 0, 7000))
	for step in range(1, 22):
		var point := start + Vector3.LEFT * MotionState.Movement.RUN * step * MotionState.SEND_INTERVAL
		point.y = MotionState.Ground.height_at(point.x, point.z) + MotionState.Movement.HALF_HEIGHT
		assert_true(motion.accept(point, 0, 2100, 0, 7000 + step * 50))

func test_jump_from_a_roof_can_clear_the_footprint_before_landing() -> void:
	var start := Vector3(10,6,0)
	var motion := MotionState.new(start,0)
	assert_true(motion.accept(start,0,50,0,-1,5.1))
	var point := start+Vector3(1.0,0.6,0)
	assert_true(motion.accept(point,0,250,0,-1,-1.0))
	assert_false(motion.accept(point,0,2500,0,-1,-1.0),"Air time cannot permanently raise the ceiling")

func test_a_long_hole_in_updates_cannot_buy_the_archived_four_player_jump() -> void:
	var start := Vector3(1.313694, 1.022908, -7.261410)
	var motion := MotionState.new(start, 1000)
	assert_true(motion.accept(start, 0, 1000, 0, 1000))
	var bad := Vector3(15.554229, 1.460565, -7.099272)
	assert_false(motion.accept(bad, 0, 3250, 44, 3250))
	assert_eq(motion.position, start)
