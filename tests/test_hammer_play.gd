extends GutTest
## Hammers (Nick, 2026-12-12): big two-handed weapons. Slower, hit harder,
## hit several foes at once, can stun. 2 = hammer, 1 = sword and shield.
## Sword cuts are single-target; sweeps and hammers hit groups.

const SwordPlay = preload("res://world/sword_play.gd")
const ComboPose = preload("res://world/combo_pose.gd")
const Feel = preload("res://world/feel.gd")
const FakeFoe = preload("res://tests/support/fake_foe.gd")


func before_each() -> void:
	ComboPose.user_path = "user://test_hammer_combos.json"
	SwordPlay.reload()


func after_all() -> void:
	ComboPose.user_path = "user://combos.json"
	SwordPlay.reload()


func _click(s: SwordPlay, now: float, sprinting := false) -> String:
	s.press(now, sprinting)
	return s.release(now + 0.05, sprinting)


func test_every_hammer_move_has_rules_a_swing_and_tiers_exist() -> void:
	var hammer := SwordPlay.weapon_rules("hammer")
	var names: Array = hammer.lights.duplicate()
	for key in hammer.slots:
		if str(hammer.slots[key]) != "":
			names.append(hammer.slots[key])
	for name: String in names:
		var stats := SwordPlay.stats(name)
		assert_eq(str(stats.get("weapon", "")), "hammer", name)
		assert_true(Feel.get_value("swings", str(stats.swing)) is Dictionary, name + " has a two-handed swing")
		var timing := SwordPlay.timing(name)
		assert_gt(ComboPose.length_of(timing), 0.2, name + " takes time")
		if float(stats.get("damage", 0)) > 0.0:
			assert_eq(timing.beats.filter(func(b): return b.hit).size(), 1, name + " lands once")
			# The swing's contact matches the hit moment.
			var contact := float(Feel.get_value("swings", str(stats.swing)).contact) * float(stats.seconds)
			if not stats.has("lunge") and name != "Hammer charge swing":
				assert_almost_eq(contact, float(stats.hits[0]), 0.03, name + " hits when the hammer lands")
	var tiers: Array = JSON.parse_string(FileAccess.get_file_as_string("res://world/data/hammers.json")).tiers
	assert_eq(tiers.size(), 12)
	for tier: Dictionary in tiers:
		assert_true(ResourceLoader.exists(tier.model), tier.model)


func test_slower_harder_groups_and_stuns() -> void:
	var sword_light := SwordPlay.stats("Sword light 1")
	var sword_len := ComboPose.length_of(SwordPlay.combo_for("Sword light 1"))
	for name in SwordPlay.weapon_rules("hammer").lights:
		var stats := SwordPlay.stats(name)
		assert_gt(float(stats.damage), float(sword_light.damage), name + " hits harder")
		assert_gt(ComboPose.length_of(SwordPlay.timing(name)), sword_len, name + " is slower")
		assert_eq(int(stats.get("targets", 0)), 0, name + " hits everyone it reaches")
	assert_gt(float(SwordPlay.stats("Hammer overhead").stun), 0.0)
	assert_gt(float(SwordPlay.stats("Hammer ground slam").stun), 1.5)
	assert_eq(int(sword_light.targets), 1, "a sword cut hits one foe")


func test_limit_keeps_the_nearest() -> void:
	var targets := {"far": Vector3(0, 0, -2.5), "near": Vector3(0, 0, -1), "mid": Vector3(0.5, 0, -1.8)}
	var reached := SwordPlay.reached(targets, Vector3.ZERO, 0.0, 3.0, 180.0)
	assert_eq(reached.size(), 3)
	assert_eq(SwordPlay.limit(reached, targets, Vector3.ZERO, 1), ["near"])
	assert_eq(SwordPlay.limit(reached, targets, Vector3.ZERO, 0).size(), 3)


func test_hammer_buttons_chain_heavy_dash_and_counter() -> void:
	var s := SwordPlay.new()
	assert_true(s.equip("hammer"))
	assert_false(s.equip("hammer"), "already holding it")
	var now := 0.0
	assert_eq(_click(s, now), "Hammer sweep")
	now += 0.6
	assert_eq(_click(s, now), "", "queued until the sweep can be cut")
	now = s.started + ComboPose.length_of(s.combo) - 0.01
	assert_eq(s.tick(now), "Hammer backhand")
	now = s.started + ComboPose.length_of(s.combo) + 0.05
	s.tick(now)
	assert_eq(_click(s, now), "Hammer overhead", "third in the chain")
	now += 3.0
	s.tick(now)
	s.press(now, false)
	assert_eq(s.held(now + 0.3), "Hammer ground slam", "hold = ground slam")
	now += 3.0
	s.tick(now)
	assert_eq(_click(s, now, true), "Hammer charge swing", "sprint click")
	now += 3.0
	s.tick(now)
	s.press(now, true)
	assert_eq(s.held(now + 0.3), "Hammer leaping slam")
	now += 3.0
	s.tick(now)
	s.open_window("parry", now)
	assert_eq(_click(s, now), "Hammer uppercut", "counter after a parry")
	assert_eq(SwordPlay.slot_for("hammer", "block"), "Hammer brace")
	assert_eq(SwordPlay.slot_for("sword", "block"), "Shield block")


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
	body.stable_id = "hammer-test"
	stage.add_child(body)
	body.position = Vector3(0, 1.0, 0)
	return body


func _frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame
	await get_tree().process_frame


func test_two_switches_to_the_hammer_and_swings_with_both_hands() -> void:
	var body := _body()
	await get_tree().physics_frame
	var foe := FakeFoe.new()
	foe.add_to_group("critter")
	add_child_autofree(foe)
	foe.global_position = body.global_position + Vector3(0, -1.0, -2.0)
	var testing: bool = Preferences.values.testing_unlocked
	Preferences.values.testing_unlocked = false
	Input.action_press("weapon_hammer")
	await _frames(2)
	Input.action_release("weapon_hammer")
	assert_eq(body.sword.weapon, "sword", "2 is ignored on an outing")
	Preferences.values.testing_unlocked = true
	Input.action_press("weapon_hammer")
	await _frames(2)
	Input.action_release("weapon_hammer")
	assert_eq(body.sword.weapon, "hammer")
	var settler = body.get_node("Settler")
	Input.action_press("gather_click")
	await _frames(2)
	Input.action_release("gather_click")
	await _frames(2)
	assert_eq(body.sword.current, "Hammer sweep")
	assert_eq(settler.action, settler.TWO_HAND, "both hands on the haft")
	assert_eq(settler.swing.kind, "hammer_sweep")
	assert_true(settler.armed())
	assert_null(settler._shield, "no shield with a two-handed hammer")
	await _frames(80)
	assert_eq(body.sword.current, "", "the swing ends")
	# RMB braces the haft while held.
	Input.action_press("block")
	await _frames(20)
	assert_true(body._guarding)
	assert_eq(settler.swing.kind, "hammer_brace")
	assert_true(settler.swing.swinging(), "brace held")
	Input.action_release("block")
	await _frames(2)
	assert_false(body._guarding)
	Preferences.values.testing_unlocked = false
	Input.action_press("weapon_sword")
	await _frames(2)
	Input.action_release("weapon_sword")
	assert_eq(body.sword.weapon, "hammer", "1 is ignored on an outing")
	Preferences.values.testing_unlocked = true
	# In testing mode 1 goes back to sword and shield.
	Input.action_press("weapon_sword")
	await _frames(2)
	Input.action_release("weapon_sword")
	assert_eq(body.sword.weapon, "sword")
	Preferences.values.testing_unlocked = testing
	for a in ["gather_click", "block", "weapon_hammer", "weapon_sword"]:
		Input.action_release(a)
