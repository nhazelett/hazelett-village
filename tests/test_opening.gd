extends GutTest
const Opening = preload("res://world/evening/opening.gd")

func test_old_and_new_worlds_keep_access_until_opt_in() -> void:
	var town := Opening.Town.fresh()
	assert_false(Opening.locked({}))
	assert_false(Opening.locked(town))
	assert_true(Opening.lots(town).is_empty())
	town.story_gates = true
	for chapter in [1,2,3,4,5]:
		town.chapter = chapter
		assert_eq(Opening.locked(town),chapter<4)
	town.chapter = 2
	assert_eq(Opening.lots(town).size(),1)
	assert_eq(Opening.lots(town)[0].id,"band_house")
