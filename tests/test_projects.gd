extends GutTest
const Work = preload("res://world/evening/projects.gd")

func test_shared_costs_and_resource_floor() -> void:
	assert_eq(Work.cost(1,1),Vector2i(20,0))
	assert_eq(Work.cost(2,1),Vector2i(10,5))
	assert_eq(Work.cost(1,4),Vector2i(23,0))
	assert_eq(Work.cost(2,8),Vector2i(14,7))
	assert_false(Work.enough({"wood":20,"stone":4},Work.cost(2,1)))

func test_earned_stages_are_tied_to_story_mornings() -> void:
	var t := {"welcomed":true,"chapter":2,"step":1}
	assert_eq(Work.stage(t,"cottage"),0)
	assert_eq(Work.stage(t,"band"),1)
	t.merge({"band_frame":true,"cottage":true,"letter":true})
	for i in 6:
		t.chapter = i+2
		assert_eq(Work.stage(t,"band"),[2,3,4,4,4,4][i])
		assert_eq(Work.stage(t,"cottage"),[1,1,1,2,3,4][i])

func test_only_the_carrier_can_drop_off_and_pins_do_not_repeat() -> void:
	var t := {"chapter":2,"step":1,"carrier":"A"}
	var point := Work.Town.ground(Work.Town.point(Work.sites.frame))
	assert_eq(Work.near(t,point,"B"),"")
	assert_eq(Work.near(t,point,"A"),"job-frame")
	t.step = 3
	point = Work.Town.ground(Work.Town.point(Work.sites.poles[1]))
	assert_eq(Work.near(t,point,"A"),"job-pin1")
	t.ribbons = 2
	assert_eq(Work.near(t,point,"A"),"")
