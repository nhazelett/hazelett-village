extends GutTest
const Saved = preload("res://world/combat_world.gd")
const Stones = preload("res://world/waystones.gd")

func test_first_light_and_reload() -> void:
	var old := Saved.new().snapshot()
	old.erase("lit")
	var village := Saved.new()
	village.restore(old)
	assert_true(village.lit.is_empty())
	var sites := Stones.locations(Saved.areas)
	assert_true(sites.has("wood_gate"))
	assert_gt(sites.wood_gate.z,35.0)
	village.lit.wood_gate = true
	var snapshot := village.snapshot()
	assert_true(Saved.valid(snapshot))
	var restored := Saved.new()
	restored.restore(snapshot)
	assert_true(restored.lit.has("wood_gate"))
