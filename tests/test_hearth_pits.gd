extends GutTest

const Fire = preload("res://world/campfire.tscn")
const Campfire = preload("res://world/campfire.gd")

func test_each_hearth_level_picks_the_latest_reached_stage() -> void:
	assert_eq(Campfire.pit_for(1).id, "dying")
	for level in [2, 3, 5]:
		assert_eq(Campfire.pit_for(level).id, "ring", "level %d" % level)
	for level in [6, 10, 15]:
		assert_eq(Campfire.pit_for(level).id, "village", "level %d" % level)
	for level in [16, 40]:
		assert_eq(Campfire.pit_for(level).id, "runes", "level %d" % level)

func test_every_stage_model_exists_and_stages_grow() -> void:
	var stages := Campfire.pit_stages()
	assert_gte(stages.size(), 4)
	var last := 0
	for stage: Dictionary in stages:
		assert_true(ResourceLoader.exists(stage.model), stage.model)
		assert_gt(int(stage.from_level), last, "stages listed in level order")
		last = int(stage.from_level)

func test_hearth_swaps_its_pit_and_other_fires_do_not() -> void:
	var hearth := Fire.instantiate()
	hearth.name = "hearth-01"
	add_child_autofree(hearth)
	assert_eq(hearth.pit_id, "dying")
	var pit: Node3D = hearth.get_node("Pit")
	assert_not_null(pit)
	hearth.set_hearth_level(6)
	assert_eq(hearth.pit_id, "village")
	assert_almost_eq((hearth.get_node("Logs/Collider").shape as CylinderShape3D).radius, 1.5, .001)
	assert_gt(hearth._flare, 0.0, "an upgrade flares the fire")
	var camp := Fire.instantiate()
	camp.name = "campfire-07"
	add_child_autofree(camp)
	camp.set_hearth_level(16)
	assert_eq(camp.pit_id, "")
	assert_null(camp.get_node_or_null("Pit"))
	assert_almost_eq((camp.get_node("Logs/Collider").shape as CylinderShape3D).radius, 1.1, .001, "shared shape untouched")
