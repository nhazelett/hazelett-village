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
	for step in range(1, 7):
		assert_true(motion.accept(Vector3(step * 0.2, 1, 0), 0.0, 1000))
	assert_false(motion.accept(Vector3(1.4, 1, 0), 0.0, 1000))
