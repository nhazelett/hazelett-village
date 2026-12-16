extends GutTest
const Opening = preload("res://world/evening/opening.gd")
const Story = preload("res://world/evening/first_evening.gd")
const Survey = preload("res://world/evening/town_survey.gd")
const Work = preload("res://world/evening/projects.gd")
const Town = Opening.Town

func test_new_family_starts_looking_down_the_road_once() -> void:
	var story := Story.new()
	story.data.town.story_gates = true
	story.data.town.chapter = 1
	assert_true(Opening.arriving(story,false))
	var positions: Array[Vector2] = []
	for slot in range(1,9):
		var pose := Opening.road_start(story,slot)
		var at := Vector2(pose.x,pose.z)
		assert_gt(at.length(),15.0)
		var look := at.direction_to(Town.point(story.position_of("bramble")))
		assert_gt(look.dot(Vector2(-sin(pose.w),-cos(pose.w))),.99)
		for earlier in positions:
			assert_gt(at.distance_to(earlier),1.0)
		positions.append(at)
	assert_false(Opening.arriving(story,true))
	story.data.town.story_gates = false
	assert_false(Opening.arriving(story,false))
	story.data.town.story_gates = true
	story.data.index = 0
	assert_false(Opening.arriving(story,false))

func test_only_available_flags_get_a_local_direction() -> void:
	var guide := Survey.new()
	add_child_autofree(guide)
	assert_eq(guide.guide(Vector3.ZERO,true),"")
	guide.free_flags.append(Vector3(20,0,0))
	guide.free_flags.append(Vector3(0,0,-9))
	assert_true(guide.guide(Vector3.ZERO,true).ends_with("9 m N"))
	guide.free_flags.pop_back()
	assert_true(guide.guide(Vector3.ZERO,true).ends_with("20 m E"))
	assert_eq(guide.guide(Vector3.ZERO,false),"")
	assert_false(guide.beacon.visible)

func test_hale_leaves_during_the_post_job_and_stays_at_the_wall() -> void:
	var town := Town.fresh()
	town.welcomed = true
	town.chapter = 2
	town.step = 1
	Town.Schedule.sync(town,120,60,{})
	assert_eq(town.station_block,"wall")
	var then: float = town.station_time
	assert_false(Work.ready(town,121))
	assert_true(Work.ready(town,195))
	town.step = 2
	town.band_frame = true
	Town.Schedule.sync(town,196,60,{})
	assert_eq(town.station_time,then)
	assert_true(Work.ready(town,196))
