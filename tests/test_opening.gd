extends GutTest
const Opening = preload("res://world/evening/opening.gd")

func test_old_worlds_keep_access_and_fresh_worlds_are_gated() -> void:
	var town := Opening.Town.fresh()
	assert_false(Opening.locked({}))
	assert_true(Opening.locked(town))
	town.story_gates = false
	assert_false(Opening.locked(town))
	assert_true(Opening.lots(town).is_empty())
	town.story_gates = true
	for chapter in [1,2,3,4,5]:
		town.chapter = chapter
		assert_eq(Opening.locked(town),chapter<4)
	town.chapter = 2
	assert_eq(Opening.lots(town).size(),1)
	assert_eq(Opening.lots(town)[0].id,"band_house")

func test_trail_waits_for_the_stone_after_rack_appears() -> void:
	var t := {"chapter":4,"step":0,"story_gates":true}
	assert_false(Opening.locked(t))
	for step in range(5):
		t.step = step
		assert_eq(Opening.trail_locked(t),step<3)
	t.chapter = 5
	t.step = 0
	assert_false(Opening.trail_locked(t))
	t.chapter = 3
	t.story_gates = false
	assert_false(Opening.trail_locked(t))
