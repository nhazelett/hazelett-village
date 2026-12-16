extends GutTest
const Wagon = preload("res://world/evening/evening_wagon.gd")
const Town = preload("res://world/evening/village_morning.gd")
const Nights = preload("res://world/evening/hearth_nights.gd")

func test_wheels_roll_by_road_distance_and_park() -> void:
	var rig := Wagon.new()
	add_child_autofree(rig)
	assert_eq(rig.wheels.size(),4)
	rig.place_on_road(Wagon.RADIUS*PI/2,true)
	for wheel in rig.wheels:
		assert_almost_eq(wheel.rotation.z,PI/2,.0001)
		assert_gt(wheel.get_child(0).mesh.surface_get_array_index_len(0),200)
	rig.place_on_road(0,false)
	for wheel in rig.wheels:
		assert_almost_eq(wheel.rotation.z,0.0,.0001)

func test_band_waits_for_both_musicians_to_sit() -> void:
	var town := Town.fresh()
	town.welcomed = true
	town.chapter = 2
	town.step = 0
	Town.Schedule.sync(town,0,60.0,{})
	assert_true(Nights.performing(town,1.0))
	assert_false(Nights.performing(town,180.0))
	town.dusk_at = 180.0
	Town.Schedule.sync(town,180,60.0,{})
	assert_false(Nights.performing(town,181.0))
	assert_true(Nights.performing(town,300.0))
