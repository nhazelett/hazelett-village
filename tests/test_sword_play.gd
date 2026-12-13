extends GutTest
## C4b sword and shield: which move each button plays, the chain, the pause
## branch, heavies, counters after a parry / perfect dodge / spell, queued
## presses, who a swing reaches and what a foe's strike does to a guard.

const SwordPlay = preload("res://world/sword_play.gd")
const ComboPose = preload("res://world/combo_pose.gd")


func before_each() -> void:
	ComboPose.user_path = "user://test_sword_combos.json"
	SwordPlay.reload()


func after_all() -> void:
	ComboPose.user_path = "user://combos.json"
	SwordPlay.reload()


func _click(s: SwordPlay, now: float, sprinting := false) -> String:
	s.press(now, sprinting)
	return s.release(now + 0.05, sprinting)


func test_every_move_has_a_combo_with_a_hit_where_it_should() -> void:
	var rules := SwordPlay.rules()
	var names: Array = rules.lights.duplicate()
	for key in rules.slots:
		names.append(rules.slots[key])
	for name: String in names:
		var item := SwordPlay.combo_for(name)
		assert_false(item.is_empty(), name + " has a combo in combos.json")
		var hits := 0
		for beat: Dictionary in item.get("beats", []):
			hits += 1 if beat.hit else 0
		var stats := SwordPlay.stats(name)
		if float(stats.get("damage", 0)) > 0.0:
			assert_gt(hits, 0, name + " lands at least one hit")
		assert_true(rules.moves.has(name), name + " has rules in moveset.json")
	assert_eq(SwordPlay.combo_for("Sword spinning leap").beats.filter(func(b): return b.hit).size(), 3, "three spins, three hits")


func test_lights_chain_one_to_four_then_start_over() -> void:
	var s := SwordPlay.new()
	var now := 0.0
	var seen := []
	for i in 5:
		var move := _click(s, now)
		if move == "":
			# Pressed mid-swing: it waits for the cancel point.
			for f in 60:
				now += 1.0 / 60.0
				move = s.tick(now)
				if move != "":
					break
		seen.append(move)
		now = s.started + s.length + 0.05
		s.tick(now)
	assert_eq(seen.slice(0, 4), SwordPlay.rules().lights)
	assert_eq(seen[4], "Sword light 1", "after the finisher the chain starts over")


func test_press_mid_swing_is_never_lost() -> void:
	var s := SwordPlay.new()
	assert_eq(_click(s, 0.0), "Sword light 1")
	assert_eq(_click(s, 0.06), "", "too early: queued, not dropped")
	var started := ""
	var now := 0.06
	while started == "" and now < 1.0:
		now += 1.0 / 60.0
		started = s.tick(now)
	assert_eq(started, "Sword light 2")
	var first_hit := float(SwordPlay.combo_for("Sword light 1").beats.filter(func(b): return b.hit)[0].at)
	assert_gt(now, first_hit, "the queued hit waits until light 1 has landed")
	assert_lt(now, SwordPlay.combo_for("Sword light 1").beats[-1].at + 0.3, "and cuts the recovery short")


func test_a_pause_after_light_two_branches_into_the_thrust() -> void:
	var s := SwordPlay.new()
	_click(s, 0.0)
	var now := s.started + s.length
	s.tick(now)
	assert_eq(_click(s, now + 0.05), "Sword light 2")
	now = s.started + s.length
	s.tick(now + 0.01)
	assert_eq(_click(s, now + 0.45), "Sword pause thrust")
	var t := SwordPlay.new()
	_click(t, 0.0)
	now = t.started + t.length
	t.tick(now)
	_click(t, now + 0.05)
	now = t.started + t.length
	t.tick(now + 0.01)
	assert_eq(_click(t, now + 0.1), "Sword light 3", "no pause: the chain goes on")


func test_hold_is_heavy_and_sprint_makes_dash_and_leap() -> void:
	var s := SwordPlay.new()
	s.press(0.0, false)
	assert_eq(s.held(0.1), "")
	assert_eq(s.held(0.3), "Sword heavy")
	assert_eq(s.release(0.4, false), "", "letting go after a heavy does not add a light")
	var r := SwordPlay.new()
	assert_eq(_click(r, 0.0, true), "Sword dash cut")
	var l := SwordPlay.new()
	l.press(0.0, true)
	assert_eq(l.held(0.3), "Sword spinning leap")


func test_counters_after_parry_dodge_and_spell() -> void:
	for pair in [["parry", "Sword riposte"], ["dodge", "Sword dodge counter"], ["spell", "Spell then dash"]]:
		var s := SwordPlay.new()
		s.open_window(pair[0], 1.0)
		assert_eq(_click(s, 1.2), pair[1])
		var late := SwordPlay.new()
		late.open_window(pair[0], 1.0)
		assert_eq(_click(late, 2.5), "Sword light 1", "the window closes")


func test_spell_alone_bursts_and_after_a_light_finishes() -> void:
	var s := SwordPlay.new()
	assert_eq(s.spell(0.0), "Spell burst")
	var c := SwordPlay.new()
	_click(c, 0.0)
	var now := c.started + c.length
	c.tick(now)
	assert_eq(c.spell(now + 0.1), "Spell finisher", "swing then spell: the spell is a combo step")


func test_hits_come_due_once_each() -> void:
	var s := SwordPlay.new()
	s.press(0.0, true)
	assert_eq(s.held(0.3), "Sword spinning leap")
	var hits := []
	var now := 0.3
	while now < s.started + s.length:
		hits.append_array(s.due_hits(now))
		now += 1.0 / 60.0
	assert_eq(hits.size(), 3)


func test_reach_respects_distance_and_arc() -> void:
	var targets := {"front": Vector3(0, 0, -2), "far": Vector3(0, 0, -5), "behind": Vector3(0, 0, 2), "high": Vector3(0, 4, -1)}
	var cut := SwordPlay.reached(targets, Vector3.ZERO, 0.0, 2.2, 110)
	assert_eq(cut, ["front"])
	var spin := SwordPlay.reached(targets, Vector3.ZERO, 0.0, 2.6, 360)
	assert_true("behind" in spin and "front" in spin and not "far" in spin)


func test_guard_outcomes() -> void:
	assert_eq(SwordPlay.guard_outcome(true, -1.0, false, 1.0, false), "dodged", "a perfect dodge beats anything")
	assert_eq(SwordPlay.guard_outcome(false, 1.1, true, 1.0, true), "parried")
	assert_eq(SwordPlay.guard_outcome(false, 0.9, true, 1.0, true), "blocked")
	assert_eq(SwordPlay.guard_outcome(false, 1.1, true, 1.0, false), "", "red attacks can't be parried or blocked")
	assert_eq(SwordPlay.guard_outcome(false, -1.0, false, 1.0, true), "")



# --- The real player body, driven with the real buttons --------------------

const FakeFoe = preload("res://tests/support/fake_foe.gd")
const STEP := 1.0 / 60.0


func _body() -> CharacterBody3D:
	var floor := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = WorldBoundaryShape3D.new()
	floor.add_child(shape)
	var stage := Node3D.new()
	add_child_autofree(stage)
	stage.add_child(floor)
	var body = preload("res://world/player.tscn").instantiate()
	body.peer_id = NetTransport._local_peer
	body.stable_id = "sword-test"
	stage.add_child(body)
	body.position = Vector3(0, 1.0, 0)
	return body


func _frames(_body_node, n: int) -> void:
	# Wait for whole frames: the body handles each press on the next physics
	# step, which runs after the physics_frame signal.
	for i in n:
		await get_tree().physics_frame
	await get_tree().process_frame


func _release_all() -> void:
	for a in ["gather_click", "block", "spell", "run", "dodge_chord", "lock_switch"]:
		Input.action_release(a)


func test_buttons_play_moves_on_the_real_body() -> void:
	var body := _body()
	await get_tree().physics_frame
	var foe := FakeFoe.new()
	foe.add_to_group("critter")
	add_child_autofree(foe)
	foe.global_position = body.global_position + Vector3(0, -1.0, -2.0)
	# Click: light 1 starts, sword and shield come out, the pose plays.
	Input.action_press("gather_click")
	await _frames(body, 2)
	Input.action_release("gather_click")
	await _frames(body, 1)
	assert_eq(body.sword.current, "Sword light 1")
	assert_true(body.get_node("Settler").armed(), "sword in hand")
	assert_true(body.get_node("Settler").combo.playing, "the move's pose plays")
	await _frames(body, 60)
	assert_eq(body.sword.current, "", "the move ends")
	# Hold: heavy.
	Input.action_press("gather_click")
	await _frames(body, 20)
	assert_eq(body.sword.current, "Sword heavy")
	Input.action_release("gather_click")
	await _frames(body, 70)
	# Spell button.
	Input.action_press("spell")
	await _frames(body, 1)
	Input.action_release("spell")
	assert_eq(body.sword.current, "Spell burst")
	await _frames(body, 60)
	# RMB: a fresh press parries, holding blocks, letting go drops the guard.
	Input.action_press("block")
	await _frames(body, 1)
	assert_true(body._guarding)
	await _frames(body, 30)
	assert_true(body._guarding, "holding RMB keeps blocking")
	assert_true(body.get_node("Settler").combo.frozen, "block pose is held")
	Input.action_release("block")
	await _frames(body, 1)
	assert_false(body._guarding)
	_release_all()


func test_lock_on_and_tap_shift_dodge() -> void:
	var body := _body()
	await get_tree().physics_frame
	var foe := FakeFoe.new()
	foe.add_to_group("critter")
	add_child_autofree(foe)
	foe.global_position = body.global_position + Vector3(0, -1.0, -5.0)
	body.orbit.yaw = 0.0
	# Ctrl alone (press and let go) locks on.
	Input.action_press("dodge_chord")
	await _frames(body, 2)
	Input.action_release("dodge_chord")
	await _frames(body, 1)
	assert_true(body.lock.locked(), "Ctrl alone locks on")
	assert_true(body.in_combat)
	# A quick Shift tap dodges while locked on.
	await _frames(body, 30)
	Input.action_press("walk_left")
	Input.action_press("run")
	await _frames(body, 3)
	Input.action_release("run")
	await _frames(body, 1)
	assert_ne(body.dodging, &"", "tap Shift dodges when locked on")
	Input.action_release("walk_left")
	await _frames(body, 60)
	# Holding Shift sprints instead (no dodge).
	Input.action_press("walk_forward")
	Input.action_press("run")
	await _frames(body, 30)
	assert_eq(body.dodging, &"", "holding Shift sprints")
	Input.action_release("run")
	Input.action_release("walk_forward")
	await _frames(body, 2)
	# Ctrl again lets go.
	Input.action_press("dodge_chord")
	await _frames(body, 2)
	Input.action_release("dodge_chord")
	await _frames(body, 1)
	assert_false(body.lock.locked(), "Ctrl again lets go")
	_release_all()


func test_buffered_four_contacts_in_order_before_replacement() -> void:
	var s := SwordPlay.new()
	var now := 0.0
	s.begin("Sword light 1", now)
	for i in 4:
		assert_eq(s.current, "Sword light %d" % (i + 1))
		if i < 3:
			assert_eq(_click(s, now + 0.01), "")
		var hit := s.started + float(s.combo.beats[1].at)
		assert_false(s.can_cancel(hit - 0.001))
		assert_eq(s.due_hits(hit), [1])
		assert_true(s.due_hits(hit).is_empty())
		assert_true(s.can_cancel(hit))
		now = hit
		s.tick(now)
	assert_lt(now + 3.0 * float(SwordPlay.rules().hitstop.light), 1.5)


func test_heavy_and_recorded_cancel_windows() -> void:
	var s := SwordPlay.new()
	s.begin("Sword heavy", 0.0)
	assert_false(s.can_cancel(0.42))
	assert_true(s.can_cancel(0.50))
	s.combo = ComboPose.tidy(s.combo)
	s.combo["cancel_after"] = 0.61
	assert_false(s.can_cancel(0.60))
	assert_true(s.can_cancel(0.61))


func test_shield_pulse_starts_and_returns_in_cover() -> void:
	var pulse := SwordPlay.punch()
	var peak := float(pulse.beats[0].at)
	for at in [0.0, ComboPose.length_of(pulse)]:
		var pose := ComboPose.sample(pulse, at)
		assert_almost_eq(float(pose.cover), 1.0, 0.001)
		assert_almost_eq(float(pose.press), 0.0, 0.001)
	assert_almost_eq(float(ComboPose.sample(pulse, peak).press), 1.0, 0.001)


func test_parry_opens_to_the_settlers_left_then_squares_up() -> void:
	const View = preload("res://world/critter_view.gd")
	var saved := SwordPlay.combo_for("Shield parry").duplicate(true)
	var sweep := SwordPlay.punch()
	var peak := float(sweep.beats[0].at)
	var open := ComboPose.sample(sweep, peak)
	assert_gt(float(open.twist), 15.0)
	assert_gt(float(open.sway), 0.04)
	assert_lt(absf(float(open.twist) + float(open.head)), 12.0)
	assert_eq(SwordPlay.combo_for("Shield parry"), saved)
	assert_eq(View.deflection(0.0), Vector2.ZERO)
	assert_gt(View.deflection(peak).x, 0.95)
	assert_gt(View.deflection(0.22).y, 0.95)
	assert_eq(View.deflection(0.55), Vector2.ZERO)
	for rate in [30, 60, 120, 144]:
		var greatest := 0.0
		for frame in rate:
			var p := ComboPose.sample(sweep, minf(ComboPose.length_of(sweep), float(frame) / rate))
			greatest = maxf(greatest, float(p.sweep))
		assert_gt(greatest, 0.98)


func test_parry_takes_weight_once_and_loops_under_the_outward_path() -> void:
	var item := SwordPlay.punch()
	var peak := float(item.beats[0].at)
	var finish := ComboPose.length_of(item)
	var brace := ComboPose.sample(item, 0.0)
	ComboPose.absorb_parry(brace, 0.0)
	var hit := ComboPose.sample(item, 0.0)
	ComboPose.absorb_parry(hit, 0.105)
	assert_gt(float(hit.crouch), float(brace.crouch))
	assert_lt(float(hit.drive), 0.0)
	assert_gt(float(hit.l_elbow), float(brace.l_elbow))
	assert_lt(float(hit.sway), -0.07)
	assert_gt(float(hit.brace), 0.95)
	var push := ComboPose.sample(item, peak)
	ComboPose.absorb_parry(push, 0.14)
	assert_gt(float(push.sway) - float(hit.sway), 0.18)
	assert_gt(float(push.heel), 0.30)
	assert_gt(float(hit.crouch) - float(push.crouch), 0.10)
	for rate in [30, 60, 120, 144]:
		var deepest := 0.0
		for frame in range(ceili(finish * rate) + 1):
			var t := minf(float(frame) / rate, finish)
			var p := ComboPose.sample(item, t)
			ComboPose.absorb_parry(p, 0.14)
			if t <= peak:
				assert_almost_eq(float(p.dip), 0.0, 0.001)
			else:
				assert_almost_eq(float(p.give), 0.0, 0.001)
				deepest = maxf(deepest, float(p.dip))
			if t == finish:
				assert_almost_eq(float(p.brace), 0.0, 0.001)
				assert_almost_eq(float(p.heel), 0.0, 0.001)
				assert_almost_eq(float(p.step_up), 0.0, 0.001)
				assert_almost_eq(float(p.lift) + float(p.dip), 0.0, 0.001)
				assert_almost_eq(float(p.crouch), float(brace.crouch), 0.001)
		assert_gt(deepest, 0.90)


func test_release_during_contact_finishes_sweep_and_counter_can_replace_it() -> void:
	var pose: ComboPose = _body().get_node("Settler").combo
	pose.body_travel = true
	pose.play(SwordPlay.punch())
	pose.pause_left = 0.14
	assert_true(pose.finish_sweep())
	pose._process_modification_with_delta(0.14)
	assert_eq(pose.time, 0.0)
	pose._process_modification_with_delta(0.15)
	assert_gt(float(ComboPose.sample(pose.combo, pose.time).sweep), 0.99)
	pose._process_modification_with_delta(0.19)
	assert_true(pose._lowering)
	pose._process_modification_with_delta(0.11)
	assert_true(pose._ready_only)
	assert_false(pose.playing)
	assert_false(pose.frozen)
	assert_eq(ComboPose.ready_weight(pose._ready_age), 1.0)
	pose._process_modification_with_delta(0.45)
	assert_false(pose.active)
	assert_eq(ComboPose.ready_weight(0.14), 0.0)
	assert_eq(ComboPose.ready_weight(0.8), 1.0)
	assert_eq(ComboPose.ready_weight(INF), 0.0)
	pose.play(SwordPlay.punch())
	pose._process_modification_with_delta(0.34)
	pose._process_modification_with_delta(0.15)
	assert_true(pose.frozen)
	pose.play(SwordPlay.combo_for("Sword riposte"))
	assert_eq(pose._handoff, 1.0)
	pose.stop()
	pose.play(SwordPlay.punch())
	assert_true(pose.finish_sweep())
	pose.play(SwordPlay.combo_for("Sword riposte"))
	assert_false(pose._lower_after_sweep)
	assert_false(pose.finish_sweep())


func test_light_motion_carries_through_contacts_and_respects_custom_poses() -> void:
	var names := SwordPlay.lights_for("sword")
	var previous := {}
	for i in 4:
		var item := SwordPlay.combo_for(names[i]).duplicate(true)
		if i > 0:
			item["_from"] = previous
			var start := ComboPose.sample(item, 0.0)
			for channel in ["twist", "pelvis", "crouch", "drive", "sway", "lift_l", "lift_r", "rx", "ry", "rz", "yaw"]:
				assert_almost_eq(float(start[channel]), float(previous[channel]), 0.001, channel)
		var hit := float(item.beats[1].at)
		previous = ComboPose.sample(item, hit)
		assert_eq(previous.light_index, i + 1)
		var before := ComboPose.sample(item, hit - 0.005)
		var after := ComboPose.sample(item, hit + 0.005)
		var incoming := float(previous.twist) - float(before.twist)
		var outgoing := float(after.twist) - float(previous.twist)
		assert_gt(incoming * outgoing, 0.0, "turn through the contact")
		assert_almost_eq(float(previous.forward), float(item.beats[1].pose.forward), 0.001)
		var rest := ComboPose.sample(item, ComboPose.length_of(item))
		assert_almost_eq(float(rest.motion_weight), 0.0, 0.001)
	var repeat := SwordPlay.combo_for(names[0]).duplicate(true)
	repeat["_from"] = previous
	var wrapped := ComboPose.sample(repeat, 0.0)
	for k in ["rx", "ry", "rz", "yaw", "twist", "drive", "sway", "motion_weight"]:
		assert_almost_eq(float(wrapped[k]), float(previous[k]), 0.001, "4 to 1 " + k)
	var edited := SwordPlay.combo_for(names[0]).duplicate(true)
	edited.beats[1].at = 0.19
	edited.cancel_after = 0.24
	assert_eq(ComboPose.sample(edited, 0.19).motion_frame, 16.0)
	edited.beats[1].pose.twist = -17.0
	assert_false(ComboPose.sample(edited, 0.19).has("motion_frame"))
	assert_eq(ComboPose.sample(edited, 0.19).twist, -17.0)
	assert_eq(edited.cancel_after, 0.24)


func test_sword_socket_drives_all_five_digits_only_while_equipped() -> void:
	var actor := _body()
	var visual = actor.get_node("Settler")
	visual.set_sword({})
	visual.arm(5.0)
	assert_eq(visual.sword_hand.joint_count(), 15)
	assert_almost_eq(float(visual.sword_hand.blade_span), 0.8075, 0.002, "trail follows the equipped tip")
	assert_true(visual.sword_hand.active)
	visual.arm(0.0)
	assert_false(visual.sword_hand.active)


func test_live_light_waits_at_contact_and_releases_on_a_miss() -> void:
	var body := _body()
	var visual = body.get_node("Settler")
	var first := "Sword light 1"
	body.sword.begin(first, 0.0)
	body._start_move(first, Vector3.FORWARD)
	var pose: ComboPose = visual.combo
	var hit := float(body.sword.combo.beats[1].at)
	pose.time = hit + STEP
	assert_almost_eq(pose.display_time(), hit, 0.0001, "render cannot overshoot the hit")
	body._land(1)
	assert_gt(pose.display_time(), hit, "a miss still follows through")
	visual.play_move(SwordPlay.combo_for(first))
	pose.time = hit + STEP
	assert_gt(pose.display_time(), hit, "remote and preview moves never wait for local input")


func test_lights_shift_weight_and_land_one_foot_at_a_time() -> void:
	var names := SwordPlay.lights_for("sword")
	var contacts := []
	for i in 4:
		var item := SwordPlay.combo_for(names[i])
		var hit := float(item.beats[1].at)
		var at := ComboPose.sample(item, hit)
		contacts.append(at)
		assert_gt(float(at.drive), 0.0)
		assert_almost_eq(float(at.lift_l) + float(at.lift_r), 0.0, 0.0001)
		if i == 3:
			var launch := ComboPose.sample(item, hit * 0.14)
			var landing := ComboPose.sample(item, hit * 0.86)
			assert_gt(float(launch.lift_l), float(launch.lift_r))
			assert_gt(float(landing.lift_r), float(landing.lift_l))
	assert_lt(float(contacts[0].sway), 0.0)
	assert_gt(float(contacts[1].sway), 0.0)
	assert_lt(float(contacts[2].sway), 0.0)
	assert_gt(float(contacts[2].crouch), float(contacts[1].crouch))


func test_sword_hit_reaction_preserves_legs_and_clears_for_guard() -> void:
	var visual = _body().get_node("Settler")
	visual.arm(5.0)
	var underlying: StringName = visual.animation.assigned_animation
	visual.play_action(&"move/HitLight", 0.25)
	assert_eq(visual.animation.assigned_animation, underlying)
	assert_true(visual._flinch.active)
	visual.hold_move(SwordPlay.combo_for("Shield block"), 0.08)
	assert_false(visual._flinch.active)


func test_recovery_boundary_keeps_chain_before_tick() -> void:
	var lights := SwordPlay.lights_for("sword")
	for i in 3:
		for pause in [0.0, float(SwordPlay.rules().hitstop.light)]:
			for offset in [-STEP, 0.0, STEP]:
				var s := SwordPlay.new()
				s.begin(lights[i], 1.0)
				s.started += float(pause)
				var at := s.started + s.length + float(offset)
				s.press(at - STEP, false)
				s.due_hits(at)
				assert_eq(s.release(at, false), lights[i + 1], "release beside recovery end")


func test_spell_on_last_recovery_tick_is_a_finisher() -> void:
	var s := SwordPlay.new()
	s.begin("Sword light 1", 1.0)
	var at := s.started + s.length
	s.due_hits(at)
	assert_eq(s.spell(at), "Spell finisher")


func test_hit_pause_holds_the_arc_while_the_target_recoils() -> void:
	var pose: ComboPose = _body().get_node("Settler").combo
	var first := SwordPlay.combo_for("Sword light 1")
	pose.body_travel = true
	pose.play(first)
	pose.track_focus(1.2, STEP)
	pose.pending_contact = float(first.beats[1].at)
	pose.time = pose.pending_contact
	pose.track_focus(0.7, STEP)
	assert_almost_eq(pose.focus_y, 1.2, 0.0001)
	pose.pending_contact = INF
	pose.pause_left = 2.0 * STEP
	pose.track_focus(0.7, STEP)
	assert_almost_eq(pose.focus_y, 1.2, 0.0001)
	pose.pause_left = 0.0
	pose.play(SwordPlay.combo_for("Sword light 2"))
	pose.track_focus(0.7, STEP)
	assert_between(pose.focus_y, 1.15, 1.19, "ease out of the held height")
	pose.stop()
	pose.play(first)
	assert_false(is_finite(pose.focus_y))


func test_light_tail_settles_without_a_second_pause() -> void:
	for move in SwordPlay.lights_for("sword"):
		var item := SwordPlay.combo_for(move).duplicate(true)
		item.recover = 0.6
		var hit := float(item.beats[1].at)
		var carry := 0.12 if move == "Sword light 4" else 0.05
		var end := ComboPose.sample(item, hit + carry)
		var next := ComboPose.sample(item, hit + carry + STEP)
		assert_lt(float(next.motion_weight), float(end.motion_weight), move)
		assert_almost_eq(float(next.motion_frame), float(end.motion_frame), 0.001)


func test_spin_legs_finish_one_turn_without_reversing() -> void:
	const Feet = preload("res://world/light_footwork.gd")
	for lead in [true, false]:
		var last := Feet._turn_angle(0.0, lead)
		assert_eq(last, 0.0)
		for i in range(1, 17):
			var angle := Feet._turn_angle(i / 16.0, lead)
			assert_between(angle - last, 0.0, 0.83, "continuous foot turn")
			last = angle
		assert_almost_eq(last, TAU, 0.001)
	assert_gt(Feet._turn_angle(0.5, true), Feet._turn_angle(0.5, false))


func test_finisher_rotates_about_the_shifted_hips() -> void:
	var visual = _body().get_node("Settler")
	var modifier: ComboPose = visual.combo
	var sk := modifier.get_skeleton()
	var hips := sk.find_bone("Hips")
	var item := SwordPlay.combo_for("Sword light 4")
	var pose := ComboPose.sample(item, float(item.beats[1].at) * 0.5)
	var centres: Array[Vector3] = []
	for turn in [0.0, 0.5, 1.0]:
		sk.reset_bone_poses()
		pose.spin_y = turn
		modifier.apply(pose)
		centres.append(sk.global_transform * sk.get_bone_global_pose(hips).origin)
	assert_lt(centres[0].distance_to(centres[1]), 0.001)
	assert_lt(centres[0].distance_to(centres[2]), 0.001)


func test_counter_and_spell_steps_continue_between_renders_and_hold_on_contact() -> void:
	var body := _body()
	for move in ["Sword dodge counter", "Spell finisher"]:
		var start := float(body._clock)
		body._start_move(body.sword.begin(move, start), Vector3.ZERO)
		var item: Dictionary = body.sword.combo
		var contact := ceili(float(item.beats[1].at) / STEP)
		var kind := str(SwordPlay.stats(move).kind)
		var stop := float(SwordPlay.rules().hitstop[kind])
		var hold := ceili(stop / STEP)
		# Run the physics ticks with no render callbacks in between. A
		# cached skeleton position cannot supply the missing steps.
		for tick in range(30):
			body._clock = start + tick * STEP
			if tick == contact:
				body.sword.started += stop
			body._walk_travel(STEP)
			var elapsed := tick - clampi(tick - contact, 0, hold)
			var pose := ComboPose.sample(item, elapsed * STEP)
			assert_almost_eq(float(body._travel_last.z), float(pose.forward), 0.0001,
					"%s travel on tick %d" % [move, tick])


class ReviewMossback extends FakeFoe:
	var species := "mossback"


func test_lights_leave_space_for_the_leading_knee_at_the_mossback() -> void:
	var body := _body()
	var foe := ReviewMossback.new()
	add_child_autofree(foe)
	# Same 2.6 m approach as light_review. Measure flat distance at the
	# feet, including the entire step into hit two before the deeper lean.
	foe.global_position = Vector3(0.0, 0.0, -2.6)
	body.lock.set_target(foe)
	var gap := 2.6
	for move in SwordPlay.lights_for("sword"):
		body._start_move(body.sword.begin(move, body._clock), Vector3.ZERO)
		var beat: Dictionary = body.sword.combo.beats[1]
		for tick in range(ceili(float(beat.at) / STEP)):
			body._walk_travel(STEP)
			body.position += body.velocity * STEP
			body._clock += STEP
			var next := body.global_position.z - foe.global_position.z
			assert_between(next, 2.29, gap + 0.0001, move)
			gap = next
		var stats := SwordPlay.stats(move)
		var reached := SwordPlay.reached({"foe": foe.position}, body.position, body.rotation.y,
				float(stats.reach), float(stats.arc))
		assert_has(reached, "foe", move)
		assert_almost_eq(gap, 2.30, 0.002, "30 cm opening step, no further creep")


func test_sweep_windows_stay_on_the_action_when_f6_changes_the_timing() -> void:
	const Sweep = preload("res://world/light_sweep.gd")
	var body := _body()
	var combo: ComboPose = body.get_node("Settler").combo
	var names := SwordPlay.lights_for("sword")
	for i in names.size():
		var item := SwordPlay.combo_for(names[i]).duplicate(true)
		for scale in [0.8, 1.6]:
			for beat in item.beats:
				beat.at *= scale
			combo.play(item)
			combo.apply(ComboPose.sample(item, float(item.beats[1].at)))
			assert_eq(Sweep.stroke_at(combo.light_frame), i)
			combo.stop()
			assert_eq(Sweep.stroke_at(combo.light_frame), -1)
	assert_eq(Sweep.stroke_at(0.0), -1, "quiet before the first swing")
	assert_eq(Sweep.stroke_at(87.0), -1, "quiet after the last swing")


func test_sweep_samples_break_on_teleport_and_remain_bounded() -> void:
	var sweep := preload("res://world/light_sweep.gd").new()
	autofree(sweep)
	for i in 64:
		sweep._time = float(i) / 240.0
		sweep._append(1, Vector3.RIGHT * i * 0.03, Vector3.UP)
		sweep._previous = 1
	assert_eq(sweep._points.size(), sweep.MAX_POINTS)
	sweep._append(1, Vector3.LEFT * 9.0, Vector3.UP)
	assert_eq(sweep._points.size(), 1, "no stroke across a position correction")
	sweep._append(1, Vector3.LEFT * 9.0, Vector3.UP)
	assert_eq(sweep._points.size(), 1, "no extra point on a frozen frame")


func test_long_blade_turn_at_30_fps_keeps_the_stroke() -> void:
	var sweep := preload("res://world/light_sweep.gd").new()
	autofree(sweep)
	sweep._append(3, Vector3.ZERO, Vector3.RIGHT * 1.37)
	sweep._previous = 3
	sweep._time = 1.0 / 30.0
	sweep._append(3, Vector3.LEFT * 0.80, Vector3(-0.70, 0.0, 1.18))
	assert_eq(sweep._points.size(), 2, "wide turn with a moving grip")
	assert_gt(sweep._points.back().power, 1.0)


func test_first_visible_impact_is_full_strength_at_30_and_60_fps() -> void:
	var burst := preload("res://world/light_burst.gd").new()
	add_child_autofree(burst)
	burst.setup(true)
	var camera := Camera3D.new()
	burst.add_child(camera)
	camera.position = Vector3.BACK * 4.0
	for fps in [30, 60]:
		burst.impact(Vector3.ZERO, Vector3.RIGHT, camera, 4)
		var peak := burst._flash.light_energy
		burst._process(1.0 / fps)
		assert_eq(burst._flash.light_energy, peak)
		assert_eq(burst._live.back().age, 0.0)
		burst._process(1.0 / fps)
		assert_lt(burst._flash.light_energy, peak)
		burst._process(0.25)
		assert_false(burst.is_processing())
		assert_false(burst._flash.visible)
		assert_false(burst._mist.visible)


func test_only_repeated_guard_refreshes_are_coalesced() -> void:
	var combat := preload("res://network/combat_session.gd").new()
	autofree(combat)
	var brace := SwordPlay.slot_for("hammer", "block")
	var shield := SwordPlay.slot_for("sword", "block")
	var lights := SwordPlay.lights_for("sword")
	var sent := 0
	for frame in 60:
		if combat._move_due(brace, true, roundi(frame * 1000.0 / 60.0)):
			sent += 1
	assert_eq(sent, 4, "refresh the 600 ms brace without sending every tick")
	assert_true(combat._move_due("", false, 980), "release is immediate")
	assert_true(combat._move_due(brace, true, 990), "re-press is immediate")
	assert_true(combat._move_due(shield, true, 1000), "a different guard is immediate")
	for i in lights.size():
		assert_true(combat._move_due(lights[i], false, 1020 + 170 * i), lights[i])
	assert_true(combat._move_due(lights.back(), false, 1570), "never suppress a repeated attack")
	assert_true(combat._move_due(brace, true, 1580))
	combat.reset()
	assert_true(combat._move_due(brace, true, 1590), "a new world starts clean")


func test_combat_effects_stay_in_world_space_outside_the_player_roster() -> void:
	var body := _body()
	var roster := body.get_parent()
	var children := roster.get_child_count()
	var sound := AudioStreamPlayer3D.new()
	var hit := Vector3(3.0, 1.5, -4.0)
	sound.position = hit
	body.get_node("CombatEffects").add_child(sound)
	body.position += Vector3(2.0, 0.0, -1.0)
	body.rotate_y(PI / 2.0)
	assert_eq(sound.global_position, hit, "contact sound stays at the hit")
	assert_eq(roster.get_child_count(), children, "no extra peer on sound start")
	sound.free()
	assert_eq(roster.get_child_count(), children, "no lost peer on sound end")


class GuardViewer extends RefCounted:
	var hits := []

	func show_shield_impact(kind: String) -> void:
		hits.append(kind)


func test_defender_only_gets_the_counter_and_everyone_sees_contact() -> void:
	var session := preload("res://network/combat_session.gd").new()
	autofree(session)
	var defender := GuardViewer.new()
	var watcher := GuardViewer.new()
	session.net = {"_bodies":{1:watcher, 2:defender}, "_local_peer":1, "critters":{"views":{}}}
	var results := []
	session.guard_event.connect(func(kind: String): results.append(kind))
	session.receive_guard(2, "blocked", "guard-foe")
	session.receive_guard(2, "parried", "guard-foe")
	assert_eq(defender.hits, ["blocked", "parried"])
	assert_true(watcher.hits.is_empty())
	assert_true(results.is_empty(), "observing a parry never opens a counter")
	session.net._local_peer = 2
	session.receive_guard(2, "dodged", "guard-foe")
	session.receive_guard(2, "blocked", "guard-foe")
	assert_eq(defender.hits, ["blocked", "parried", "blocked"])
	assert_eq(results, ["dodged", "blocked"])
	session.net._bodies.erase(1)
	session.receive_guard(1, "parried", "guard-foe")
	assert_true(watcher.hits.is_empty(), "a departed defender leaves no effect")


func test_guard_and_mossback_recover_without_changing_their_origins() -> void:
	const View = preload("res://world/critter_view.gd")
	assert_eq(View.swipe_extension(1.0), 0.0)
	assert_almost_eq(View.swipe_extension(2.3), 0.68, 0.001)
	assert_almost_eq(View.swipe_extension(3.1), 0.78, 0.001)
	assert_eq(View.swipe_weight(-0.2), 0.0)
	assert_eq(View.swipe_weight(0.0), 1.0)
	assert_eq(ComboPose.block_weight(0.0), 0.0)
	assert_eq(ComboPose.block_weight(0.055), 1.0)
	for fps in [30, 60, 120]:
		var t := 0.0
		for frame in fps:
			t += 1.0 / fps
			if t > 0.25:
				assert_eq(View.swipe_weight(t), 0.0)
				assert_eq(ComboPose.block_weight(t), 0.0)


func test_last_sparks_can_fade_between_frames_before_wave_expires() -> void:
	var camera := Camera3D.new()
	add_child_autofree(camera)
	camera.position = Vector3(1, 1, 5)
	var impact := preload("res://world/shield_impact.gd").new()
	add_child_autofree(impact)
	impact.start(Transform3D.IDENTITY, camera, true, true)
	assert_eq(impact._mesh.get_surface_count(), 1)
	impact._age = 0.3499
	impact._redraw()
	assert_eq(impact._mesh.get_surface_count(), 0)
