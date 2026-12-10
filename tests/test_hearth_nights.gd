extends GutTest

const Nights = preload("res://world/evening/hearth_nights.gd")
const Morning = preload("res://world/evening/village_morning.gd")

func _town() -> Dictionary:
	var town := Morning.fresh()
	town.welcomed = true
	town.start = 100.0
	return town

func test_constants_match_the_village_clock() -> void:
	assert_eq(Nights.DAY_SECONDS, Morning.DAY_SECONDS)
	assert_eq(Nights.SCENE_SECONDS, Morning.SCENE_SECONDS)

func test_everyone_gathers_at_night_and_scatters_by_day() -> void:
	var town := _town()
	assert_eq(Nights.gather(Morning.fresh(), 500.0), 1.0, "before the welcome nothing changes")
	assert_eq(Nights.gather(town, 130.0), 1.0, "at the fire for the Mayor's speech")
	assert_eq(Nights.gather(town, 100.0 + 100.0), 0.0, "off to work by midday")
	assert_eq(Nights.gather(town, 100.0 + 450.0), 1.0, "night one")
	assert_eq(Morning.night(town, 100.0 + 450.0), true, "same night the sky and Baxter use")
	var dusk := Nights.gather(town, 100.0 + 300.0 - Nights.WALK * .5)
	assert_between(dusk, .1, .9, "walking in at dusk")
	var dawn := Nights.gather(town, 100.0 + 600.0 + Nights.WALK * .5)
	assert_between(dawn, .1, .9, "walking out at dawn")
	var last := 0.0
	for s in range(0, int(Nights.DAY_SECONDS * 4)):
		var g := Nights.gather(town, 100.0 + Nights.SCENE_SECONDS + 7.0 + s)
		assert_lt(absf(g - last), .1, "no jumps at %d" % s) if s > 0 else null
		last = g

func test_walkers_never_cross_the_fire_and_sit_facing_it() -> void:
	var town := _town()
	var sites := {"bramble": Vector2(0, 2.15), "clem": Vector2(-2, 1.1)}
	for id: String in ["bramble", "clem", "mayor"]:
		var day := Vector2(12, -9) if id != "clem" else Vector2(-14, 6)
		for s in range(0, int(Nights.WALK) * 4 + 1):
			var now := 100.0 + 300.0 - Nights.WALK + s * .25
			var spot := Nights.villager(id, town, now, day, sites)
			assert_gt((spot.pos as Vector2).length(), 1.85, "%s clear of the pit at %.1f" % [id, now])
		var night := Nights.villager(id, town, 100.0 + 450.0, day, sites)
		assert_true(night.seated)
		var to_fire := -(night.pos as Vector2)
		assert_almost_eq(float(night.yaw), atan2(to_fire.x, to_fire.y), .001)

func test_mayor_sits_on_the_bench_at_night_and_walks_his_rounds_by_day() -> void:
	var town := _town()
	var night := Morning.mayor_state(town, 100.0 + 450.0)
	assert_true(night.seated)
	assert_almost_eq((night.pos as Vector2).distance_to(Nights.seat("mayor", {})), 0.0, .001)
	var noon := Morning.mayor_state(town, 100.0 + 200.0)
	assert_false(noon.seated)
	assert_almost_eq((noon.pos as Vector2).distance_to(Morning.mayor_route(town, 100.0 + 200.0)), 0.0, .001)
