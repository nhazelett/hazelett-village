extends GutTest
const Lesson = preload("res://world/evening/lesson.gd")
const Gear = preload("res://world/gear.gd")

func test_gifts_belong_to_stable_players_and_rack_tracks_the_switch() -> void:
	var t := {"chapter":4,"step":0,"blades":{"A":"Juniper"},"story_gates":true}
	var fire := Lesson.Town.ground(Lesson.FIRE)
	assert_eq(Lesson.task(t,fire,"A"),"")
	assert_eq(Lesson.task(t,fire,"B"),"lesson-gift")
	assert_eq(Lesson.task(t,fire+Vector3.LEFT*9,"B"),"")
	assert_true(Gear.near_rack(Gear.rack(t),t))
	assert_false(Gear.near_rack(Gear.RACK,t))
	t.story_gates = false
	assert_true(Gear.near_rack(Gear.RACK,t))
	t.step = 1
	assert_eq(Lesson.task(t,Lesson.Town.ground(Lesson.MARKER),"A"),"lesson-prints")
	t.guide_at = 0
	assert_eq(Lesson.task(t,Lesson.Town.ground(Lesson.MARKER),"A"),"")

func test_late_swords_do_not_intercept_baxter_at_the_hearth() -> void:
	var t := {"chapter":5,"step":0}
	assert_eq(Lesson.task(t,Vector3(-1.1,.9,4.3),"A"),"")
	assert_eq(Lesson.task(t,Lesson.Town.ground(Lesson.post(t)),"A"),"lesson-gift")
