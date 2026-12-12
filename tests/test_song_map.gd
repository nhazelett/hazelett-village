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
			if actor.bow and rest[0] == 0.0:
				# The introduction starts on her lap. Use the first raised
				# contact as the reference for the on-string measurement.
				assert_eq(actor._lift, 0.0)
				start = _position(actor, band, rest[1])
				assert_eq(actor._lift, 1.0)
				assert_almost_eq(start, .27 + .15 * band.score.stroke(part, rest[0]), .0005)
			for fraction in [.1, .5, .9, 1.0]:
				var time := lerpf(rest[0], rest[1], fraction)
				var sample := _position(actor, band, time)
				if actor.bow and actor._lift < 1.0:
					# Off the strings the bow changes orientation. Check the
					# silent stroke and the physical gap, not its projection.
					assert_eq(actor._mapped_stroke, band.score.stroke(part, rest[0]))
					if actor._lift == 0.0:
						var bridge := actor.instrument.to_global(actor.STRINGS)
						var local := actor.bow.to_local(bridge)
						assert_gt(Vector2(local.y, local.z).length(), .06)
				else:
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
		var previous_lift := 0.0
		var moving_frames := 0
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
				var motion := hand.distance_to(previous)
				# A deliberate lap transfer is the only permitted movement.
				# Bound it by score time, independently of the animation.
				if actor.bow and actor._lift != previous_lift:
					var a := float(rests[span][0])
					var b := float(rests[span][1])
					var lowering := a > 0 and t >= a + .17 and t <= a + .9
					var preparing := b < band.length_of(SONG) - .01 and t >= b - .87 and t <= b - .12
					assert_true(b - a >= 4.0 and (lowering or preparing))
					assert_lt(motion, .045, "No snap during a transfer")
					moving_frames += 1
				else:
					worst = maxf(worst, motion)
				assert_eq(actor._mapped_stroke, previous_stroke, "No drift along strings")
			else:
				checked += 1
			previous_lift = actor._lift
			previous = hand
			previous_stroke = actor._mapped_stroke
		print("%s silent spans checked at 60 fps: %d, worst wrist movement %.4f mm/frame" % [part, checked, worst * 1000])
		assert_eq(checked, rests.size())
		if actor.bow:
			assert_between(moving_frames, 395, 455, "Five lifts and five lowers in the mapped duet")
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


func test_clem_listens_on_the_solo_and_prepares_only_for_a_real_entrance() -> void:
	var band := _band()
	var clem := _musician("clem")
	band.update(FLAGS, FLAGS.bright_fire + 8.0)
	clem.follow_band(band)
	clem.set_pose(8.0)
	assert_false(clem.playing)
	assert_gt(clem.model.groove, 0.0)
	assert_eq(clem._lift, 0.0)
	var low := clem.to_local(clem.instrument.global_transform * clem._body())
	assert_gt(clem._joint("Neck").y - low.y, .20)
	assert_lt(clem.bow.position.y, low.y)
	var x0 := clem._joint("Head")
	var sway := 0.0
	for i in 100:
		band.update(FLAGS, FLAGS.bright_fire + 8.0 + i / 60.0)
		clem.follow_band(band)
		clem._process(1./60)
		clem.model._process(1./60)
		sway = maxf(sway, x0.distance_to(clem._joint("Head")))
		assert_eq(clem._lift, 0.0)
	assert_gt(sway, .015, "Listening still has weight and rhythm")
	# The same time produces the same pose through a jump or a loop.
	for t in [1., 11., 38., 65., 94., 137., 158.]:
		_position(clem, band, t)
		assert_eq(clem._lift, 0.0)
		var rest := clem.to_local(clem.instrument.global_transform * clem._body())
		assert_gt(clem._joint("Neck").y - rest.y, .20)
	for t in [14.15, 19.75, 20., 50., 103., 119., 146., 21.]:
		_position(clem, band, t)
		assert_eq(clem._lift, 1.0)
		var up := clem.to_local(clem.instrument.global_transform * clem._body())
		var anchor := clem._joint("Neck") + Vector3(.064, -.028, .118)
		assert_lt(up.distance_to(anchor), .052)
	_position(clem, band, 13.78)
	assert_between(clem._lift, .4, .6)
	_position(clem, band, 35.57 + .525)
	assert_almost_eq(clem._lift, .5, .01)
	band.update({}, 0)
	clem.follow_band(band)
	clem._process(.5)
	assert_eq(clem._lift, 0.0)
	assert_eq(clem.model.groove, 0.0)
	for player in band.players.values():
		player.stop()


func test_instruments_turn_with_the_player_and_keep_contact() -> void:
	var band := _band()
	for id in ["clem","bramble"]:
		var actor := _musician(id)
		var first := Vector3.ZERO
		var swing := 0.0
		var gap := 0.0
		var smile := 0.0
		var chin_gap := 0.0
		for i in 240:
			var t := 20.0 + i / 60.0
			_position(actor, band, t)
			var axis := actor.instrument.global_basis.y.normalized()
			if i == 0:
				first = axis
			swing = maxf(swing, axis.angle_to(first))
			if actor.bow:
				var local := actor.bow.to_local(actor.instrument.to_global(actor.STRINGS))
				gap = maxf(gap, Vector2(local.y + .019, local.z).length())
				smile = maxf(smile, actor.model.face.music_smile)
				if actor.model.body_motion == 1.0:
					var head := actor._rig * actor.skeleton.get_bone_global_pose(actor._bone["Head"])
					var jaw := head * Vector3(.024, .045, .094)
					var chin_rest := actor.to_local(actor.instrument.to_global(Vector3(0, -.354, .065)))
					chin_gap = maxf(chin_gap, chin_rest.distance_to(jaw))
		assert_gt(swing, .005, id + " turns the instrument")
		assert_lt(swing, .35, id + " stays controlled")
		if actor.bow:
			assert_lt(gap, .0005)
			assert_gt(smile, .6)
			assert_lt(chin_gap, .012)
			_position(actor, band, 14.15)
			assert_eq(actor.model.face.music_smile, 0.0)
		actor.follow_band(band, true)
		assert_eq(actor.model.face.music_smile, 0.0)
		assert_true(is_nan(actor.model.banjo_time))
	for player in band.players.values():
		player.stop()


func test_clem_holds_the_neck_through_bow_reversals() -> void:
	var band := _band()
	var clem := _musician("clem")
	var anchor := Vector3.ZERO
	var drift := 0.0
	var elbow_space := INF
	var turn := 0.0
	var last := Quaternion.IDENTITY
	# Sample the lift, a short rest and the passage where the wrist flipped.
	for i in range(13 * 60, 23 * 60):
		band.update(FLAGS, FLAGS.duet_at + i / 60.0)
		clem.follow_band(band)
		clem.model._process(1.0 / 60.0)
		var hand := clem.skeleton.get_bone_global_pose(clem._bone["LeftHand"])
		var rotation := hand.basis.get_rotation_quaternion()
		if i > 13 * 60:
			turn = maxf(turn, last.angle_to(rotation))
		last = rotation
		if clem._lift == 1.0:
			elbow_space = minf(elbow_space, clem._joint("RightUpperArm").x - clem._joint("RightLowerArm").x)
			var knuckle := clem.instrument.to_local(clem.to_global(clem._joint("LeftMiddleProximal")))
			if anchor == Vector3.ZERO:
				anchor = knuckle
			drift = maxf(drift, anchor.distance_to(knuckle))
	assert_ne(anchor, Vector3.ZERO)
	assert_gt(elbow_space, .045, "Leave room for the bowing elbow")
	assert_lt(drift, .002)
	assert_lt(rad_to_deg(turn), 6.0)
	for player in band.players.values():
		player.stop()


func test_short_fiddle_note_finishes_its_stroke_before_the_rest() -> void:
	var score := Band.SongMap.new(SONG)
	# 75 ms of sound between two silences. The shoulder used to drive
	# a full-length stroke in the last 42 ms of this note.
	var last := score.stroke("fiddle", 103.695)
	var travel := 0.0
	for frame in range(1, 7):
		var current := score.stroke("fiddle", 103.695 + frame / 60.0)
		travel = maxf(travel, absf(current - last) * .15)
		last = current
	assert_gt(travel, .01)
	assert_lt(travel, .055)
	assert_eq(last, score.stroke("fiddle", 104.0))

func test_clem_personality_is_optional_and_leaves_the_score_and_grip_alone() -> void:
	var band := _band()
	var clem := _musician("clem")
	assert_eq(clem.model.movement_profile, &"clem")
	assert_eq(_musician("bramble").model.movement_profile, &"")
	clem.model.movement_amount = 0.0
	var rest := _position(clem, band, 38.0)
	var parked := clem.instrument.global_transform
	var neutral := clem.skeleton.get_bone_pose_rotation(clem._bone["Head"])
	var smile: float = clem.model.face.music_smile
	clem.model.movement_amount = 1.0
	assert_almost_eq(_position(clem, band, 38.0), rest, .0001)
	var listening := clem.skeleton.get_bone_pose_rotation(clem._bone["Head"])
	assert_gt(neutral.angle_to(listening), .035)
	assert_true(parked.is_equal_approx(clem.instrument.global_transform))
	assert_eq(clem.model.face.music_smile, smile)
	_position(clem, band, 40.73)
	assert_gt(clem.model.movement_prepare, .80)
	assert_eq(clem._lift, 0.0)
	_position(clem, band, 42.5)
	assert_eq(clem.model.movement_prepare, 0.0)
	assert_eq(clem._lift, 1.0)
	_position(clem, band, 38.0)
	assert_lt(listening.angle_to(clem.skeleton.get_bone_pose_rotation(clem._bone["Head"])), .002)
	clem.audience = Vector3.RIGHT
	clem.follow_band(band)
	assert_true(clem.model.movement_blocked)
	clem.audience = Vector3.INF
	clem.follow_band(band, true)
	assert_true(clem.model.movement_blocked)
	_position(clem, band, band.length_of(SONG) - .53)
	assert_eq(clem.model.movement_prepare, 0.0, "No pickup after the final note")
	_position(clem, band, band.length_of(SONG) - .01)
	assert_lt(clem.model.movement_fade, .002)
	_position(clem, band, band.length_of(SONG) + .01)
	assert_lt(clem.model.movement_fade, .002)
	_position(clem, band, band.length_of(SONG) + 3.0)
	assert_eq(clem.model.movement_fade, 1.0)
	assert_false(clem.model.movement_blocked)
	assert_eq(clem.model.movement_prepare, 0.0)
	assert_eq(clem.model.movement_lift, 0.0)
	for player in band.players.values():
		player.stop()
