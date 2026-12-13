extends GutTest

const Migration = preload("res://wonders/firefly_migration.gd")
const Path = preload("res://wonders/firefly_path.gd")
const Stag = preload("res://wonders/whisperwood_stag.gd")
const Recorder = preload("res://memories/smoke_recorder.gd")
const Archive = preload("res://memories/smoke_archive.gd")


func test_a_night_to_itself_and_no_preview_steals_the_migration() -> void:
	var town := {"welcomed":true, "start":17.375}
	for block in 30:
		var t := Migration.passage(town.start, block)
		var day := floori((t - town.start) / Migration.CYCLE)
		assert_ne(day, floori((Stag.passage(town.start, block) - town.start) / Migration.CYCLE))
		assert_ne(day, floori((Migration.Whales.passage(town.start, block) - town.start) / Migration.CYCLE))
		assert_gt(day, 0)
		assert_true(Migration.Whales.SkyDriver.look(t - town.start).night > 0.99)
		assert_true(Migration.room_for_preview(town, t - 66))
		assert_false(Migration.room_for_preview(town, t - 63))
		assert_false(Migration.room_for_preview(town, t + 30))
		assert_true(Migration.room_for_preview(town, t + Path.DURATION))
		assert_eq(Migration.phase(town, t - 0.1), -1.0)
		assert_eq(Migration.phase(town, t + 31.0), 31.0)
		assert_eq(Migration.phase(town, t + Path.DURATION), -1.0)
	town.welcomed = false
	assert_eq(Migration.phase(town, Migration.passage(town.start, 0)), -1.0)


func test_streams_come_in_from_the_woods_then_lift_above_the_fire() -> void:
	assert_gt(Migration.Flock.TOTAL, 4000)
	var far := 0
	var high := 0
	for i in Path.COUNT:
		var start := Path.place(i, 3.0)
		var middle := Path.place(i, 39.0)
		var finish := Path.place(i, 53.0)
		if not start.is_finite() or not middle.is_finite() or not finish.is_finite() or middle.length() > 21.0:
			fail_test("Stream left the gathering at group %d" % i)
			return
		if start.length() > 40:
			far += 1
		if finish.y > 11.0:
			high += 1
	assert_gt(far, 175)
	assert_gt(high, 195)


func test_render_centers_match_through_pause_rewind_and_end() -> void:
	var flock := Migration.Flock.new()
	add_child_autofree(flock)
	flock.fly(32.5, false)
	var points := flock.centers.duplicate()
	flock.fly(48.0, false)
	assert_ne(flock.centers[13], points[13])
	flock.fly(32.5, false)
	assert_eq(flock.centers, points)
	assert_false(flock.chorus.playing)
	flock.fly(Path.DURATION, false)
	assert_false(flock.visible)


func test_saved_clock_is_enough_and_foreign_fields_stay_private() -> void:
	var recorder := Recorder.new()
	recorder.sample(20.0, {"someone":[2,1,3,0.0,"",0.0,""]}, {"someone":{"name":"Alex","look":{},"color":"ffffff"}})
	recorder.event(20.0, {"actor":"someone", "pos":[2,1,3], "verb":"wonder_witnessed", "target":"firefly_swarm",
		"details":{"migration_time":30.125,"private":"discard"}})
	assert_true(recorder.mark(20.0, Migration.MEMORY, "Lights", Vector3(2,1,3)))
	var clip: Dictionary = recorder.drain(20.2, true)[0]
	var saved := Archive.decode(Archive.encode(clip,"today"))
	assert_eq(saved.events[0].migration_time, 30.125)
	assert_false(saved.events[0].has("private"))
	for bad in [0.0, INF, NAN, "30", Path.LAST]:
		clip.events[0].migration_time = bad
		assert_true(Archive.decode(Archive.encode(clip,"today")).is_empty())
