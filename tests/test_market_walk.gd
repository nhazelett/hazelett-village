extends GutTest
const Layout = preload("res://studies/market/layout.gd")
const Check = preload("res://studies/market/walk_check.gd")

func test_fresh_market_sightlines_wagon_lanterns_tour_and_eight_seats() -> void:
	var stage := Layout.new()
	add_child_autofree(stage)
	var pins := Layout.Ground.pins.duplicate(true)
	var before := Layout.Ground.height_at(0,0)
	assert_true(stage.build())
	assert_null(stage.district)
	assert_false(stage.model.data.town.welcomed)
	assert_true(stage.unveil())
	assert_true(stage.district.is_inside_tree())
	assert_false(stage.unveil())
	await get_tree().physics_frame
	await get_tree().physics_frame
	var check := Check.new()
	var failures := check.run(stage)
	assert_eq(failures.size(),0,str(failures))
	assert_gt(check.visited,1000)
	assert_eq(Layout.Ground.height_at(0,0),before)
	assert_eq(Layout.Ground.pins,pins)
	assert_true(stage.world.changes.is_empty())
	Layout.Ground.meadow().set_shader_parameter("unveiled",false)
	Layout.Ground.set_paths(PackedVector2Array())
