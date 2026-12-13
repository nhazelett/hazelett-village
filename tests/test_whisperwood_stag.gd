extends GutTest

const Stage = preload("res://memories/smoke_stage.gd")
const Stag = preload("res://wonders/whisperwood_stag.gd")
const Path = preload("res://wonders/stag_path.gd")
const Gathering = preload("res://world/gathering.gd")
const Recorder = preload("res://memories/smoke_recorder.gd")
const Archive = preload("res://memories/smoke_archive.gd")


func _visit() -> Dictionary:
	return {"at":1834.0, "home":[-244.0, 4.92, 46.0], "axis":[0.0, -1.0],
		"approach":true, "visitor":"private", "bow":12.6}


func test_sunset_has_its_own_day_and_cannot_be_covered_by_a_preview() -> void:
	var town := {"start":7.125,"welcomed":true}
	for block in 40:
		var at := Stag.passage(town.start, block)
		var flight := Stag.SkyWhales.passage(town.start, block)
		assert_almost_eq(fposmod(at - town.start, 600.0), 274.0, 0.001)
		assert_gt(at - flight, 600.0)
		assert_false(Stag.room_for_preview(town, at - 64.0))
		assert_true(Stag.room_for_preview(town, at - 66.0))
		assert_false(Stag.room_for_preview(town, at + 12.0))
		assert_true(Stag.room_for_preview(town, at + 50.0))
	assert_true(Stag.room_for_preview({}, 0.0))


func test_holding_still_invites_the_stag_and_the_hand_moves_before_the_bow() -> void:
	var v := _visit()
	var origin := Vector3(-244,4.92,46)
	assert_gt(origin.distance_to(Path.place(v, 5.0)), 6.5)
	assert_lt(origin.distance_to(Path.place(v, 12.6)), 2.0)
	assert_gt(Path.kneel(v, 12.91), 0.1)
	assert_eq(Path.bow(v, 12.91), 0.0)
	assert_eq(Path.bow(v, 14.6), 1.0)
	assert_eq(Path.kneel(v, 21.0), 0.0)
	assert_gt(origin.distance_to(Path.place(v, 24.9)), 4.5)
	v.bow = -1.0
	assert_eq(Path.bow(v, 14.6), 0.0)
	v.startled = 8.25
	assert_eq(Path.place(v, 8.25), Path.place(v, 13.0))
	v.approach = false
	assert_eq(Path.place(v, 5.0), Path.place(v, 14.0))


func test_saved_visit_keeps_the_same_pose_without_publishing_private_ids() -> void:
	var original := Gathering.new()
	original.stag_visit = _visit()
	original.play_seconds = original.stag_visit.at + 14.6
	var save: Dictionary = JSON.parse_string(JSON.stringify(original.snapshot()))
	assert_true(Gathering.valid(save))
	var restored := Gathering.new()
	restored.restore(save)
	var t := restored.play_seconds - float(restored.stag_visit.at)
	assert_eq(Path.place(restored.stag_visit, t), Path.place(_visit(), 14.6))
	assert_eq(Path.bow(restored.stag_visit, t), 1.0)
	assert_false(restored.snapshot(false).has("stag_visit"))
	save.stag_visit.axis = [0, 0]
	assert_false(Gathering.valid(save))
	save.erase("stag_visit")
	assert_true(Gathering.valid(save))


func test_recording_validates_the_path_and_keeps_the_visitor_anonymous() -> void:
	var recorder := Recorder.new()
	var v := _visit()
	v.visit_time = 14.6
	recorder.sample(20.0, {"private":[2,1,3,0.0,"",0.0,""]}, {"private":{"name":"Alex","look":{},"color":"ffffff"}})
	recorder.event(20.0, {"actor":"private","pos":[2,1,3],"verb":"wonder_witnessed","target":"glowing_deer","details":v})
	assert_true(recorder.mark(20.0, Stag.MEMORY, "Stag", Vector3(2,1,3)))
	var clip: Dictionary = recorder.drain(20.2, true)[0]
	var saved := Archive.decode(Archive.encode(clip, "today"))
	assert_false(JSON.stringify(saved).contains("private"))
	assert_almost_eq(float(saved.events[0].bow), 12.6, 0.001)
	assert_true(Path.valid_event(saved.events[0]))
	for bad in [{"axis":[0,1,2]}, {"home":["?",4,46]}, {"bow":15.0}, {"visit_time":-1.0}, {"bow":INF}]:
		clip.events[0] = saved.events[0].merged(bad, true)
		assert_true(Archive.decode(Archive.encode(clip, "today")).is_empty())


func test_nearby_foliage_can_be_clipped_without_cutting_into_the_hillside() -> void:
	var base := Vector3(-244, Path.Ground.height_at(-244, 46), 46)
	var eye := Transform3D(Basis.IDENTITY, base + Vector3.UP * 0.65)
	var limit := Stage.trail_clearance(eye, 16.0 / 9.0, 46.0, 1.75)
	assert_between(limit, 0.07, 1.74)
	for side: float in [-1.0, 0.0, 1.0]:
		var edge := eye * (Vector3(side * 0.75463, -0.42448, -1.0) * limit)
		assert_gt(edge.y, Path.Ground.height_at(edge.x, edge.z))
	eye.origin.y += 4.0
	assert_eq(Stage.trail_clearance(eye, 16.0 / 9.0, 46.0, 1.75), 1.75)
