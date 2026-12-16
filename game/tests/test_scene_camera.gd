extends GutTest
const Shots = preload("res://ui/story/scene_camera.gd")

func test_neutral_and_bounded_shots() -> void:
	var shot := Shots.default_shot("arrival.0")
	var aim := Vector3(2,1.5,5)
	var eye := Vector3(3,1.8,8)
	var pose := Transform3D(Basis.looking_at(aim-eye),eye)
	assert_true(Shots.valid(shot))
	assert_true(Shots.compose(pose,aim,shot,1).is_equal_approx(pose))
	shot.start[0] = -34.0
	shot.end[0] = 34.0
	assert_true(Shots.compose(pose,aim,shot,1.5).is_equal_approx(pose))
	assert_true(Shots.compose(pose,aim,shot,10).is_equal_approx(Shots.compose(pose,aim,shot,3)))
	assert_eq(Shots.default_shot("arrival.0").start[0],0.0)

func test_bad_camera_data_cannot_poison_the_scene() -> void:
	for value in [null,{},{"start":[0],"end":[],"duration":3.0}]:
		assert_false(Shots.valid(value))
	var shot := Shots.default_shot("wren.gift")
	assert_true(Shots.valid(shot))
	shot.start[0] = NAN
	assert_false(Shots.valid(shot))
	shot.start[0] = 0
	shot.end[1] = 50
	assert_false(Shots.valid(shot))
	shot.end[1] = 1
	shot.duration = 0
	assert_false(Shots.valid(shot))

func test_saved_and_replaced_motion_and_stale_writes() -> void:
	var path := ProjectSettings.globalize_path("user://camera-tests/%d-%d/test.json"%[OS.get_process_id(),Time.get_ticks_usec()])
	var artist := Shots.new()
	var other := Shots.new()
	for room in [artist,other]:
		add_child_autofree(room)
		room.key = "arrival.0"
		room.file = path
		room.draft = Shots.default_shot(room.key)
		room.caption = Label.new()
		room.add_child(room.caption)
	artist.draft.duration = 5.25
	assert_true(artist.store_shot())
	other.load_shot()
	assert_eq(other.saved.duration,5.25)
	artist.draft.end[2] = .25
	assert_true(artist.store_shot())
	assert_true(FileAccess.file_exists(path+".previous"))
	assert_false(other.store_shot())
	other.load_shot()
	assert_eq(other.saved.end[2],.25)
