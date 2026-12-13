extends GutTest
## Land plan (world/data/land.json): ponds hold water, paths and ponds stay clear
## of wild trees and rocks, landmarks keep their clearing.
const Ground = preload("res://world/ground.gd")
const Valley = preload("res://world/valley.gd")
const LAND := "res://world/data/land.json"

func _land() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(LAND))

func _wilds() -> Array:
	return (JSON.parse_string(FileAccess.get_file_as_string("res://world/data/wilds.json")) as Dictionary).objects

func test_ponds_hold_water() -> void:
	assert_eq(Valley.ponds().size(), 2)
	for pond: Vector4 in Valley.ponds():
		assert_lt(Ground.height_at(pond.x, pond.y), pond.w - .5, "pond bed under the water")
		for i in 12:
			var rim := Vector2(pond.x, pond.y) + Vector2.RIGHT.rotated(TAU * i / 12.0) * (pond.z + Valley.POND_BANK + 1.0)
			assert_gt(Ground.height_at(rim.x, rim.y), pond.w, "bank above the water all round")
		assert_eq(Valley.pond_at(pond.x, pond.y), Valley.ponds().find(pond))

func test_wilds_avoid_ponds_paths_and_landmarks() -> void:
	var land := _land()
	for row: Dictionary in _wilds():
		var x := float(row.pos[0])
		var z := float(row.pos[2])
		assert_eq(Valley.pond_at(x, z, 2.0), -1, "%s sits in a pond" % row.id)
		for mark: Dictionary in land.landmarks:
			assert_gt(Vector2(x, z).distance_to(Vector2(mark.at[0], mark.at[1])), float(mark.clear) - .01, "%s in %s clearing" % [row.id, mark.id])
	var blocked := 0
	for row: Dictionary in _wilds():
		if row.kind in ["pine", "boulder"] and Ground.on_lane(row.pos[0], row.pos[2], 1.0):
			blocked += 1
	assert_eq(blocked, 0, "no trunk or boulder on a footpath")

func test_village_stays_open() -> void:
	var town: Dictionary = _land().village
	var pines := 0
	for row: Dictionary in _wilds():
		if row.kind == "pine" and Vector2(row.pos[0], row.pos[2]).length() < float(town.radius):
			pines += 1
	assert_lt(pines, 160, "the village circle is open plains with a few groves")

func test_lane_segments_fit_the_shader() -> void:
	assert_between(Ground.lane_segments().size(), 1, 64)
