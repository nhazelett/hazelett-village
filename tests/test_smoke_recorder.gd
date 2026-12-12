extends GutTest

const Recorder = preload("res://memories/smoke_recorder.gd")
const ACCOUNT := "76561198000000002"
const OTHER := "local-2"


func _pose(x: float) -> Array:
	return [x, 1.0, 4.0, 0.2, "move/Walk", 0.7, "axe"]


func _person() -> Dictionary:
	return {"name":"May", "color":"aa99cc", "look":{"height":1.1}, "stable_id":ACCOUNT}


func _sample(recorder: Recorder, now: float) -> void:
	recorder.sample(now, {ACCOUNT:_pose(now)}, {ACCOUNT:_person()})


func _event(target: String, verb := "mission_completed") -> Dictionary:
	return {"actor":ACCOUNT, "verb":verb, "target":target, "pos":[1, 2, 3], "details":{"owner":ACCOUNT}}


func test_wraps_before_mark_and_finishes_with_exactly_thirty_seconds_either_side() -> void:
	var recorder := Recorder.new()
	for tick in 1701:
		var now := tick / 20.0
		_sample(recorder, now)
		match tick:
			399:
				recorder.event(now, _event("pine-009", "tree_felled"))
			400:
				recorder.event(now, _event("pine-010", "tree_felled"))
			1000:
				recorder.event(now, _event("embers"))
				assert_true(recorder.mark(now, "first", "First fire", Vector3(1, 2, 3)))
				recorder.event(now, _event("garden"))
			1599:
				assert_eq(recorder.drain(now), [])
			1600:
				recorder.event(now, _event("road"))
			1601:
				recorder.event(now, _event("cabin"))
	var clip: Dictionary = recorder.drain(85.0)[0]
	assert_eq(clip.frames.size(), 1201)
	assert_eq(clip.frames[0][0], 0.0)
	assert_eq(clip.frames[0][1]["1"][0], 20.0)
	assert_eq(clip.frames[-1][1]["1"][0], 80.0)
	assert_eq(clip.frames[-1][0], 60.0)
	assert_eq(clip.moment, 30.0)
	assert_eq(clip.duration, 60.0)
	assert_eq(clip.focus, [1.0, 2.0, 3.0])
	assert_eq(clip.events.size(), 4)
	assert_eq(clip.events[0].target, "pine-010")
	assert_eq(clip.events[1].t, clip.moment)
	assert_eq(clip.events[1].target, "embers")
	assert_eq(clip.events[2].t, clip.moment)
	assert_eq(clip.events[2].target, "garden")
	assert_eq(clip.events[3].target, "road")
	assert_eq(recorder.drain(85.0), [])


func test_snapshot_on_first_sample_and_early_close_are_independent() -> void:
	var recorder := Recorder.new()
	assert_false(recorder.mark(0.0, "cabin", "Our cabin", Vector3.ZERO))
	var pose := _pose(2.0)
	var card := _person()
	var row := _event("cabin")
	recorder.sample(4.0, {ACCOUNT:pose}, {ACCOUNT:card})
	recorder.event(4.0, row)
	assert_true(recorder.mark(4.0, "cabin", "Our cabin", Vector3.ZERO))
	pose[0] = 123.0
	card.look.height = 1.8
	row.pos[1] = 7
	var first: Dictionary = recorder.snapshot(4.0)[0]
	assert_eq(first.moment, 0.0)
	assert_gt(first.duration, 0.0)
	assert_eq(first.frames[0][1]["1"][0], 2.0)
	assert_eq(first.people["1"].look.height, 1.1)
	assert_eq(first.events[0].pos, [1, 2, 3])
	first.frames[0][1]["1"][0] = 99.0
	first.people["1"].look.height = 0.7
	first.events[0].pos[1] = 44
	_sample(recorder, 4.5)
	var final_clip: Dictionary = recorder.drain(4.5, true)[0]
	assert_eq(final_clip.frames.size(), 2)
	assert_eq(final_clip.duration, 0.5)
	assert_eq(final_clip.frames[0][1]["1"], _pose(2.0))
	assert_eq(final_clip.people["1"].look.height, 1.1)
	assert_eq(final_clip.events[0].pos, [1, 2, 3])
	assert_eq(recorder.snapshot(4.5), [])


func test_overlapping_marks_keep_separate_windows_and_close_once() -> void:
	var recorder := Recorder.new()
	for second in 46:
		_sample(recorder, float(second))
		if second == 10:
			assert_true(recorder.mark(10.0, "first", "First fire", Vector3.ZERO))
			assert_false(recorder.mark(10.0, "first", "First fire", Vector3.ZERO))
		if second == 35:
			assert_true(recorder.mark(35.0, "next", "Cabin", Vector3.UP))
	var first := recorder.drain(45.0)
	assert_eq(first.size(), 1)
	assert_eq(first[0].id, "first")
	assert_eq(first[0].frames[-1][0], 40.0)
	var second_clip: Dictionary = recorder.drain(45.0, true)[0]
	assert_eq(second_clip.id, "next")
	assert_eq(second_clip.frames[0][1]["1"][0], 5.0)
	assert_eq(second_clip.duration, 40.0)
	assert_eq(recorder.drain(65.0), [])


func test_rejoin_preserves_cast_number_and_exports_no_private_identifiers() -> void:
	var recorder := Recorder.new()
	_sample(recorder, 9.0)
	recorder.sample(10.0, {OTHER:_pose(7.0)}, {OTHER:_person()})
	recorder.event(10.0, _event(OTHER, "item_picked_up"))
	assert_true(recorder.mark(10.0, "first", "Around the fire", Vector3.ZERO))
	var unknown := _event(ACCOUNT, "piece_placed")
	unknown.actor = "local-8"
	recorder.event(10.0, unknown)
	recorder.sample(11.0, {OTHER:_pose(7.0), ACCOUNT:_pose(2.0)}, {OTHER:_person(), ACCOUNT:_person()})
	var clip: Dictionary = recorder.drain(11.0, true)[0]
	assert_eq(clip.people.size(), 2)
	assert_false(clip.frames[1][1].has("1"))
	assert_eq(clip.frames[2][1]["1"], _pose(2.0))
	assert_eq(clip.frames[2][1]["2"], _pose(7.0))
	assert_eq(clip.events[0].actor, "1")
	assert_eq(clip.events[1].actor, "")
	var exported := JSON.stringify(clip)
	for identifier in [ACCOUNT, OTHER, "local-8", "stable_id", "owner"]:
		assert_false(exported.contains(identifier))
