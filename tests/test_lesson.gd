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

func test_guide_gives_the_hare_room_after_the_last_track() -> void:
	var scene := preload("res://world/evening/lesson_view.gd").new()
	add_child_autofree(scene)
	var town := {"chapter":4,"step":2,"guide_at":0}
	var talk := {"who":"","active":false}
	var smith := {"tobin":{"position":Vector3.ZERO}}
	for offset in [5.25,5.0,4.5,4.0,3.0]:
		var at := Lesson.Town.ground(Lesson.HARE+Vector2(offset,0))+Vector3.UP*.95
		scene.update({"stable_id":"observer","position":at},town,20.0,talk,smith,null)
		var feet := Vector2(scene.wren.position.x,scene.wren.position.z)
		assert_true(scene.hare.visible)
		assert_gt(feet.distance_to(Lesson.HARE),2.0,"Leave the hare in view at %.2f m"%offset)
