extends GutTest

const SkyWhales = preload("res://wonders/sky_whales.gd")
const Flight = preload("res://wonders/whale_flight.gd")
const Recorder = preload("res://memories/smoke_recorder.gd")
const Archive = preload("res://memories/smoke_archive.gd")


func test_passages_only_in_daylight_with_quiet_days_and_no_intro() -> void:
	var town := {"start":81.2345, "welcomed":false}
	var first := SkyWhales.passage(town.start, 0)
	assert_eq(SkyWhales.phase(town, first), -1.0)
	town.welcomed = true
	var last := 0.0
	for block in 50:
		var at := SkyWhales.passage(town.start, block)
		var hour := fposmod(at - town.start, SkyWhales.SkyDriver.CYCLE)
		assert_true(hour > 45.0 and hour + Flight.DURATION < 240.0)
		assert_gt(at - last, SkyWhales.SkyDriver.CYCLE)
		assert_eq(SkyWhales.phase(town, at - 0.01), -1.0)
		assert_almost_eq(SkyWhales.phase(town, at + 37.0), 37.0, 0.0001)
		assert_eq(SkyWhales.phase(town, at + Flight.DURATION + 0.01), -1.0)
		last = at


func test_mother_and_calf_have_independent_sweeps_and_keep_clear() -> void:
	var minimum := INF
	var altitude := INF
	for frame in 901:
		var t := frame * 0.1
		var a := Flight.pose(t, false)
		var b := Flight.pose(t, true)
		minimum = minf(minimum, a.origin.distance_to(b.origin))
		altitude = minf(altitude, minf(a.origin.y, b.origin.y))
		if not a.is_finite() or not b.is_finite() or a.basis.z.x < 0.5 or b.basis.z.x < 0.5:
			fail_test("Invalid heading at %s" % t)
			return
	assert_gt(minimum, 13.0)
	assert_gt(altitude, 18.0)
	assert_lt(Flight.place(27.0, true).x, Flight.place(27.0, false).x - 15.0)
	assert_gt(Flight.place(47.0, true).x, Flight.place(47.0, false).x)


func test_memory_round_trip_preserves_time_and_rejects_an_invalid_crossing() -> void:
	var recorder := Recorder.new()
	recorder.sample(20.0, {"who":[2,1,3,0.0,"",0.0,""]}, {"who":{"name":"Alex","look":{},"color":"ffffff"}})
	recorder.event(20.0, {"actor":"who","pos":[2,1,3],"verb":"wonder_witnessed","target":"sky_whales",
		"details":{"flight_time":37.125,"private":"unrecorded"}})
	assert_true(recorder.mark(20.0, SkyWhales.MEMORY, "Whales", Vector3(2,1,3)))
	var clip: Dictionary = recorder.drain(20.2, true)[0]
	var saved := Archive.decode(Archive.encode(clip, "today"))
	assert_eq(saved.events[0].flight_time, 37.125)
	assert_false(saved.events[0].has("private"))
	for bad in [-1.0, INF, NAN, "35", 90.0]:
		clip.events[0].flight_time = bad
		assert_true(Archive.decode(Archive.encode(clip, "today")).is_empty())
