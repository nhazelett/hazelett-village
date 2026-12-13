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
			assert_almost_eq(contact, float(stats.hits[0]), 0.00001, name + " hits when the hammer lands")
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
	assert_eq(_click(s, now), "Hammer rising uppercut", "third in the chain")
	assert_eq(_click(s, now+.18),"","buffer fourth tap")
	now = s.started+.66
	assert_eq(s.tick(now),"Hammer hop slam")
	assert_eq(_click(s,now+.18),"")
	assert_eq(s.tick(s.started+.75),"Hammer sweep","fifth tap starts over")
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


const Builds = preload("res://ui/porch/builds.gd")
const MOVES := ["Hammer sweep","Hammer backhand","Hammer overhead","Hammer ground slam",
	"Hammer uppercut","Hammer brace","Hammer leaping slam","Hammer charge swing",
	"Hammer rising uppercut","Hammer hop slam"]
# Enclose the starter's head, then check clearance against the body in
# tool-local coordinates. Hands are checked separately at both sockets.
const HEAD := AABB(Vector3(-.205,.90,-.088),Vector3(.41,.271,.176))
const BODY := {"Head":.18,"Neck":.12,"UpperChest":.22,"Chest":.23,"Spine":.24,"Hips":.23,
	"LeftLowerLeg":.11,"RightLowerLeg":.11,"LeftUpperArm":.10,"RightUpperArm":.10,
	"LeftLowerArm":.085,"RightLowerArm":.085,"LeftFoot":.12,"RightFoot":.12}


func _clearance(sk: Skeleton3D, to_tool: Transform3D) -> float:
	var smallest := INF
	for bone: String in BODY:
		var joint := sk.get_bone_global_pose(sk.find_bone(bone))
		var point := to_tool * joint.origin
		var closest := point.clamp(HEAD.position,HEAD.end)
		smallest = minf(smallest,point.distance_to(closest) - float(BODY[bone]))
	return smallest


func _geometry(visual, move: String) -> Dictionary:
	var swing = visual.swing
	var sk: Skeleton3D = swing.get_skeleton()
	var stats := SwordPlay.stats(move)
	var duration := float(stats.get("seconds",.2))
	visual.play_weapon_swing(stats.swing,duration)
	swing.freeze(999.0)
	var hit := float(stats.hits[0]) if stats.has("hits") else .08
	var error := 0.0
	var depth := INF
	var clearance := INF
	var floor_at_hit := INF
	var planted := 0.0
	var max_turn := 0.0
	var last := Transform3D.IDENTITY
	var sample_count := ceili(duration*60.0)
	var holder: Node3D = swing.tool
	for frame in sample_count+1:
		swing.time = hit if frame == sample_count else frame*STEP
		sk.reset_bone_poses()
		visual.adapt.apply()
		swing.hammer.pose(swing,sk)
		var to_tool: Transform3D = holder.global_transform.affine_inverse()*sk.global_transform
		for side in ["Left","Right"]:
			var hand := sk.get_bone_global_pose(sk.find_bone(side+"Hand"))
			var socket: Transform3D = visual.sword_hand.socket if side=="Right" else visual.sword_hand.left_socket
			var target := Vector3.UP*float(swing.hammer.span) if side=="Right" else Vector3.ZERO
			error = maxf(error,(to_tool*hand*socket.origin).distance_to(target))
		var y := INF
		for vertex in swing.hammer.head_points:
			y = minf(y,(holder.transform*Vector3(vertex)).y)
		depth = minf(depth,y)
		clearance = minf(clearance,_clearance(sk,to_tool))
		planted = maxf(planted,swing.foot_error)
		if frame == sample_count:
			floor_at_hit = y
		elif frame > 0:
			max_turn = maxf(max_turn,rad_to_deg(last.basis.get_rotation_quaternion().angle_to(holder.basis.get_rotation_quaternion())))
		last = holder.transform
	swing.stop()
	swing.active = false
	return {"error":error,"floor":depth,"body":clearance,"plant":planted,"contact":floor_at_hit,"turn":max_turn}


func test_eight_creator_builds_at_60_hz() -> void:
	var body := _body()
	body.set_physics_process(false)
	body.position.y = .9
	var visual = body.get_node("Settler")
	visual.arm(60.0,"hammer")
	for female in [false,true]:
		for index in Builds.LABELS.size():
			visual.set_shape(Builds.frames(female)[index])
			for move: String in MOVES:
				var data := _geometry(visual,move)
				var label := "%s %s %s" % ["F" if female else "M",Builds.LABELS[index],move]
				print("A28 ",label," ",data)
				assert_lt(float(data.plant),.001,label+" planted boots")
				assert_lt(float(data.error),.001,label+" both palms")
				assert_gte(float(data.floor),-.001,label+" above ground")
				assert_gt(float(data.body),0.0,label+" clear of body")
				if move.ends_with("slam"):
					assert_almost_eq(float(data.contact),0.0,.001,label+" stops at floor")
				assert_null(visual._shield,label)


func test_attack_queue_preserves_the_finish_without_delaying_defence() -> void:
	var s := SwordPlay.new()
	s.equip("hammer")
	s.begin("Hammer sweep",0.0)
	var contact := float(s.combo.beats[0].at)
	assert_eq(_click(s,.12),"")
	assert_true(s.can_cancel(contact+.06),"a dodge is still available")
	assert_eq(s.tick(contact+.06),"","queued attack waits for follow-through")
	assert_eq(s.tick(contact+.151),"Hammer backhand")
	assert_lt(SwordPlay.impact_pause("Hammer sweep"),.04)
	assert_almost_eq(SwordPlay.impact_pause("Hammer ground slam"),.10,.001)


func test_sweep_carries_the_next_windup_on_the_far_side() -> void:
	var motion := preload("res://world/hammer_motion.gd").new()
	motion.begin("hammer_sweep",1.05,.56,{})
	var hit := motion.sample(.56)
	var exit_pose := motion.sample(.70)
	assert_gt(float(hit.hip),float(hit.turn))
	assert_gt(float(exit_pose.turn),80.0)
	assert_gt(float(exit_pose.yaw),120.0)
	assert_gt(float(exit_pose.x),float(hit.x))
	assert_almost_eq(float(exit_pose.right),1.0,.001)
	motion.begin("hammer_backhand",1.0,.52,exit_pose)
	for tick in 16:
		var pose := motion.sample(tick*STEP)
		assert_gt(float(pose.yaw),115.0,"stay on far side until reverse")
		assert_gt(float(pose.turn),60.0,"no reset through ready")
		assert_almost_eq(float(pose.left),1.0,.001)
	motion.begin("hammer_overhead",1.15,.62,{})
	var finish := motion.sample(.73)
	assert_gt(float(finish.bend),50.0)
	assert_gt(float(finish.drop),33.0)
	assert_lt(float(finish.pitch),-22.0)


func test_third_and_fourth_hit_volumes_and_timing() -> void:
	var play := SwordPlay.new()
	play.equip("hammer")
	var cases := {
		"front": Vector3(0,-.9,-2.30),
		"side": Vector3(2.3,-.9,0),
		"behind": Vector3(0,-.9,2.30),
		"past_uppercut": Vector3(0,-.9,-2.61),
		"past_slam": Vector3(0,-.9,-4.01),
		"other_level": Vector3(0,2.51,-1.0),
	}
	for name in ["Hammer rising uppercut","Hammer hop slam"]:
		var data := SwordPlay.stats(name)
		var found := SwordPlay.reached(cases,Vector3.ZERO,0.,data.reach,data.arc)
		if name == "Hammer rising uppercut":
			assert_eq(found,["front"],"uppercut is directional")
		else:
			assert_eq(found,["front","side","behind","past_uppercut"],"slam reaches nearby foes around the landing")
		play.begin(name,0.0)
		var at := float(data.hits[0])
		assert_true(play.due_hits(at-.001).is_empty())
		assert_eq(play.due_hits(at),[0])
		assert_true(play.due_hits(at+.20).is_empty(),"no double damage")
	play.begin("Hammer rising uppercut",1.0)
	play.press(1.42,false)
	assert_eq(play.held(1.70),"Hammer hop slam","holding the fourth input still hops")
	var motion := preload("res://world/hammer_motion.gd").new()
	motion.begin("hammer_hop",1.2,.56,{})
	assert_almost_eq(float(motion.sample(.35).flight),.159,.002)
	assert_almost_eq(float(motion.sample(.56).flight),0.,.001)
	assert_almost_eq(float(motion.sample(.56).floor_lock),1.,.001)


func test_brace_settles_on_fifth_tick_and_stays_there() -> void:
	var body := _body()
	var visual = body.get_node("Settler")
	var swing = visual.swing
	body.set_physics_process(false)
	visual.arm(15.0,"hammer")
	visual.play_weapon_swing("hammer_brace",.2,.5)
	var sk: Skeleton3D = swing.get_skeleton()
	var held := Transform3D.IDENTITY
	for i in 33:
		swing.time = i*STEP
		sk.reset_bone_poses()
		visual.adapt.apply()
		swing.hammer.pose(swing,sk)
		if i == 5:
			held = swing.tool.transform
			assert_eq(swing.hammer.last.phase,1.0)
			assert_lt(absf(held.basis.y.y),.4,"haft crosses the torso")
		elif i > 5:
			assert_true(held.is_equal_approx(swing.tool.transform),"no guard drift at tick %d" % i)
	assert_null(visual._shield)


func test_hammer_travel_is_independent_of_render_frames() -> void:
	var actor := _body()
	actor.set_physics_process(false)
	var visual = actor.get_node("Settler")
	var swing = visual.swing
	actor.sword.equip("hammer")
	actor.orbit.yaw = 0.0
	for fps in [30,60,120]:
		actor.position = Vector3(0,.9,0)
		actor._clock = 0.
		actor._start_move(actor.sword.begin("Hammer leaping slam",0.0),Vector3.ZERO)
		for tick in 52:
			actor._clock = tick*STEP
			actor._walk_travel(STEP)
			actor.position += actor.velocity*STEP
			var draws := 2 if fps==120 else (1 if fps==60 or tick%2==0 else 0)
			for draw in draws:
				var sk: Skeleton3D = swing.get_skeleton()
				sk.reset_bone_poses()
				visual.adapt.apply()
				swing._process_modification_with_delta(1.0/fps)
			assert_almost_eq(float(swing.time),tick*STEP,.00001,"render does not advance the clock")
		assert_almost_eq(actor.position.z,-3.0,.001,"same leap at %d fps" % fps)
		actor.sword.cancel(actor._clock)
		visual.end_move()


func test_brace_survives_hit_stop_and_walking_until_release() -> void:
	var actor := _body()
	var visual = actor.get_node("Settler")
	actor.sword.equip("hammer")
	visual.arm(5.0,"hammer")
	await _frames(3)
	Input.action_press("block")
	await _frames(2)
	visual.hit_stop(.14)
	await _frames(4)
	assert_gte(float(visual.swing.time),.08,"even an early parry reaches brace within 0.1 s")
	Input.action_press("walk_back")
	var lowest := INF
	var held := true
	for frame in 48:
		await get_tree().physics_frame
		lowest = minf(lowest,visual.swing.time)
		held = held and visual.swing.kind == "hammer_brace" and visual.swing.swinging()
	Input.action_release("walk_back")
	Input.action_release("block")
	assert_true(held,"walking does not cancel the brace")
	assert_gte(lowest,.08,"a held guard never winds up again")
	await _frames(2)
	assert_false(visual.swing.swinging(),"release ends the brace")
