extends GutTest

const Band = preload("res://world/evening/camp_band.gd")
const Musician = preload("res://world/evening/musician.gd")
const FLAGS := {"bright_fire": 3.0, "duet_at": 43.0}
const SONG := "two_old_friends"


func _band() -> Band:
	var band := Band.new()
	add_child_autofree(band)
	band.setup({"bramble": Vector3.ZERO, "clem": Vector3.RIGHT})
	return band


func _musician(id: String) -> Musician:
	var actor := Musician.new()
	add_child_autofree(actor)
	actor.setup(id)
	return actor


func test_band_follows_song_clock_through_a_late_join_loop_and_silence() -> void:
	var band := _band()
	var clem := _musician("clem")
	var bramble := _musician("bramble")
	var cycle := band.length_of(SONG) + band.length_of("first_embers")
	var lively := 0.0
	for t in [21.0, 21.035, 24.8, cycle + 21.0]:
		band.update(FLAGS, FLAGS.duet_at + t)
		clem.follow_band(band)
		bramble.follow_band(band)
		assert_almost_eq(band.song_time, fmod(t, cycle), .0001)
		assert_almost_eq(clem.model.beat_time, fmod(t, cycle) - .12, .0001)
		assert_eq(bramble.model.bpm, 95.0)
		assert_eq(bramble.model.beat_time, clem.model.beat_time)
		assert_eq(bramble.model.groove, clem.model.groove * .5)
		if t == 21.0:
			lively = clem.model.groove
		elif t == 24.8:
			assert_lt(clem.model.groove, lively * .5)
	band.update(FLAGS, FLAGS.duet_at + band.length_of(SONG) + 1)
	clem.follow_band(band)
	bramble.follow_band(band)
	assert_false(clem.playing)
	assert_true(bramble.playing)
	assert_true(is_nan(bramble.model.beat_time))
	band.update({}, 0)
	bramble.follow_band(band)
	assert_false(bramble.playing)
	assert_eq(bramble.model.groove, 0.0)


# Measure the posed picking finger and bow relative to the moving instrument.
# A correct curve disconnected from either visible prop must fail.
func _position(actor: Musician, band: Band, t: float) -> float:
	band.update(FLAGS, FLAGS.duet_at + t)
	actor.follow_band(band)
	actor.set_pose(t)
	if actor.bow:
		var contact := actor.instrument.to_global(actor.STRINGS)
		return actor.bow.to_local(contact).x
	return actor.instrument.to_local(actor._joint("mixamorig_RightHandMiddle4")).x


func test_every_note_reverses_the_visible_stroke_and_rests_hold() -> void:
	var band := _band()
	var map: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Band.SongMap.ROOT + SONG + ".json"))
	assert_almost_eq(float(map.sections.back().end), band.length_of(SONG), .01)
	for id: String in Band.INSTRUMENT:
		var actor := _musician(id)
		var part: String = Band.INSTRUMENT[id]
		var track: Dictionary = map[part]
		var previous := 0.0
		var hits := 0
		var worst := 0.0
		for t: float in track.notes:
			assert_gt(t, previous)
			previous = t
			# Sample at display frames, independently of the note timestamps.
			var points := PackedFloat64Array()
			var frame := roundi(t * 60)
			for i in range(frame - 4, frame + 5):
				points.append(_position(actor, band, i / 60.0))
			var error := INF
			for i in range(1, 8):
				# A peak halfway between frames can give two identical samples.
				# Require actual movement in opposite directions on either side.
				var end := i + 1 if points[i] == points[i+1] else i
				if end < 8 and (points[i] - points[i-1]) * (points[end+1] - points[end]) < 0:
					error = minf(error, absf((frame + (i + end) * .5 - 4) / 60.0 - t))
			if error <= .06:
				hits += 1
			else:
				print("Missing ", part, " ", t, " ", points)
			worst = maxf(worst, error)
		print("%s reversals within 60 ms: %d/%d, max %.2f ms" % [part, hits, track.notes.size(), worst * 1000])
		assert_gt(hits, 0)
		assert_eq(hits, track.notes.size(), part)
		for rest in track.rests:
			var start := _position(actor, band, rest[0])
			for fraction in [.1, .5, .9, 1.0]:
				var sample := _position(actor, band, lerpf(rest[0], rest[1], fraction))
				assert_almost_eq(sample, start, .0005, part + " holds during rests")
	for player in band.players.values():
		player.stop()


func test_instruments_wait_for_players_and_for_the_wagon_to_settle() -> void:
	var band := _band()
	band.update(FLAGS, FLAGS.duet_at + 22.0)
	for id in Band.INSTRUMENT:
		var actor := _musician(id)
		actor.follow_band(band, true)
		assert_false(actor.playing)
		actor.riding = true
		actor.follow_band(band)
		assert_false(actor.playing)
		actor.riding = false
		actor.walking = true
		actor.follow_band(band)
		assert_false(actor.playing)
		actor.walking = false
		actor.follow_band(band)
		assert_true(actor.playing)
		band.players[id].stop()
		band.players.erase(id)
		actor.follow_band(band)
		assert_false(actor.playing)
		assert_true(is_nan(actor.model.beat_time))


func test_silent_spans_hold_the_actual_hand_at_60_fps() -> void:
	var band := _band()
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Band.SongMap.ROOT + SONG + ".json"))
	for id: String in Band.INSTRUMENT:
		var actor := _musician(id)
		var part: String = Band.INSTRUMENT[id]
		var rests: Array = data[part].rests
		var span := 0
		var checked := 0
		var worst := 0.0
		var previous := Vector3.INF
		var previous_stroke := INF
		for frame in ceili(band.length_of(SONG) * 60):
			var t := frame / 60.0
			band.update(FLAGS, FLAGS.duet_at + t)
			actor.follow_band(band)
			actor._process(1.0 / 60)
			actor.model._process(1.0 / 60)
			if t > rests[span][1]:
				span += 1
				previous = Vector3.INF
			if t < rests[span][0]:
				continue
			var hand := actor._joint("RightHand")
			if previous.is_finite():
				worst = maxf(worst, hand.distance_to(previous))
				assert_eq(actor._mapped_stroke, previous_stroke, "No drift along strings")
			else:
				checked += 1
			previous = hand
			previous_stroke = actor._mapped_stroke
		print("%s silent spans checked at 60 fps: %d, worst wrist movement %.4f mm/frame" % [part, checked, worst * 1000])
		assert_eq(checked, rests.size())
		assert_gt(checked, 0)
		assert_lt(worst, .0005)
	for player in band.players.values():
		player.stop()


func test_shared_dance_follows_the_band_and_yields_to_talk_and_walking() -> void:
	var band := _band()
	var bramble := _musician("bramble")
	for id in ["mayor", "clem"]:
		var body := Musician.Human.new()
		add_child_autofree(body)
		body.setup("res://art/meshy/characters/%s.glb" % id, 1.8)
		body.position = Vector3(-2.86, 0, 3.17)
		if id == "mayor":
			body.play(&"Sit")
			body.seat_y = .565
			body.seat_depth = .26
		var low := INF
		var high := -INF
		var worst := 0.0
		for frame in 180:
			var t := 20.3 + frame / 60.0
			band.update(FLAGS, FLAGS.duet_at + t)
			bramble.follow_band(band)
			band.sync_dancers(false)
			body._process(1.0 / 60)
			assert_true(body.dancing)
			assert_false(bramble.model.dancing)
			assert_eq(body.beat_time, bramble.model.beat_time)
			assert_eq(body.bpm, bramble.model.bpm)
			worst = maxf(worst, body.guard.worst())
			var wrist := body.skeleton.get_bone_global_pose(body.skeleton.find_bone("RightHand"))
			low = minf(low, wrist.origin.y)
			high = maxf(high, wrist.origin.y)
		assert_gt(high - low, .1, "Dance actually lifts the wrist")
		assert_lt(worst, .006, id + " keeps both arms clear")
		band.sync_dancers(true)
		assert_false(body.dancing)
		body.position.x = 12
		band.sync_dancers(false)
		assert_false(body.dancing)
		body.position.x = 1
		body.play(&"Walk")
		band.sync_dancers(false)
		assert_false(body.dancing)
		body.play(&"Idle")
		body.gesture(&"Wave")
		band.sync_dancers(false)
		assert_false(body.dancing)
	for player in band.players.values():
		player.stop()


func test_short_render_frame_on_release_parks_the_wrist_immediately() -> void:
	var band := _band()
	var actor := _musician("clem")
	for t in [35.52, 35.56, 35.571]:
		band.update(FLAGS, FLAGS.duet_at + t)
		actor.follow_band(band)
		actor.model._process(.011 if t > 35.57 else .04)
	var hand := actor._joint("RightHand")
	actor.model._process(.018)
	assert_lt(hand.distance_to(actor._joint("RightHand")), .0005)
	for player in band.players.values():
		player.stop()
