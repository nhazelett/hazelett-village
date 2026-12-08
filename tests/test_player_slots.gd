extends GutTest

const Slots = preload("res://network/player_slots.gd")
const Movement = preload("res://world/movement.gd")


func test_eight_distinct_colors_and_safe_spaced_starts() -> void:
	assert_eq(Slots.count(), 8)
	var colors := {}
	var starts: Array[Vector3] = []
	for slot in range(1, Slots.count() + 1):
		var color := Slots.color_for(slot)
		assert_false(colors.has(color), "Repeated color for slot %d" % slot)
		colors[color] = true
		var point := Movement.spawn_position(slot)
		assert_almost_eq(Vector2(point.x, point.z).length(), 4.25, 0.01)
		assert_gt(point.y, Movement.Ground.height_at(point.x, point.z) + Movement.HALF_HEIGHT)
		for prior in starts:
			assert_gt(prior.distance_to(point), 2.0 * Movement.RADIUS)
		starts.append(point)
