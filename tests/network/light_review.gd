extends Node3D
## Isolated four-click capture. Run with --fixed-fps 60 and a fresh profile.
## HV_LIGHT_OUT is required. HV_LIGHT_VIEW = game, side, night, or hand.
## HV_LIGHT_TIMING = A (saved) or B (spaced). No UI or speed changes.
## HV_LIGHT_GUARD optionally continues into the first swipe at 60 fps.
const ShieldImpact = preload("res://world/shield_impact.gd")
const SwordPlay = preload("res://world/sword_play.gd")
const Player = preload("res://world/player.tscn")
const Ground = preload("res://world/ground.gd")
const Forest = preload("res://world/forest.gd")
const Objects = preload("res://world/placed_objects.gd")
const Lighting = preload("res://world/clearing_light.tscn")
const SkyDriver = preload("res://world/sky/sky_driver.gd")
const Registry = preload("res://world/world_registry.gd")
const Save = preload("res://persistence/world_save.gd")
const Motion = preload("res://network/motion_state.gd")
const Slots = preload("res://network/player_slots.gd")

const FOE := "review-mossback1"
const FIRST := 12
var out := OS.get_environment("HV_LIGHT_OUT")
var view := OS.get_environment("HV_LIGHT_VIEW")
var actor = Player.instantiate()
var encounter := false


func _ready() -> void:
	if out.is_empty() or DirAccess.make_dir_recursive_absolute(out) != OK:
		push_error("HV_LIGHT_OUT must be a writable capture folder")
		get_tree().quit(1)
		return
	if OS.get_environment("HV_LIGHT_TIMING") == "B":
		# Change only this capture's in-memory timing. Keep the first light and
		# every move's poses, recovery, damage and energy settings identical.
		var names := SwordPlay.lights_for("sword")
		var beats_at: Array = SwordPlay.rules().light_preview_seconds
		for i in range(1, 4):
			var item := SwordPlay.combo_for(names[i])
			var ratio := float(beats_at[i]) / float(item.beats[1].at)
			for beat: Dictionary in item.beats:
				beat.at = float(beat.at) * ratio
	_run.call_deferred()


func _physics_process(delta: float) -> void:
	if encounter:
		NetTransport.gathering.play_seconds += delta


func _set_up_world() -> bool:
	var map := Registry.new()
	if not map.load_layers():
		push_error(map.failure)
		return false
	var save := Save.new(out.path_join("session"))
	if save.events.open(out.path_join("events.jsonl")) != OK:
		return false
	# Use real host combat, damage validation, AI and network views in one
	# process without binding a port or reading/writing a family's world.
	NetTransport.set_process(false)
	NetTransport.set_physics_process(false)
	NetTransport.registry = map
	NetTransport._world = save
	NetTransport.gathering = save.gathering
	NetTransport._local_peer = 1
	NetTransport.state = NetTransport.State.HOST
	var lights := Lighting.instantiate()
	add_child(lights)
	var floor_body := Ground.new()
	floor_body.collision_layer = 5
	add_child(floor_body)
	var forest := Forest.new()
	forest.name = "Forest"
	add_child(forest)
	var objects := Objects.new()
	add_child(objects)
	objects.display(map, save.gathering)
	var sky := SkyDriver.new()
	add_child(sky)
	sky.setup(lights.get_node("Environment").environment, lights.get_node("LastLight"))
	var sun_time := 433.0 if view == "night" else 73.0
	sky.apply(SkyDriver.look(sun_time), -1.0, sun_time)

	var players := Node3D.new()
	add_child(players)
	NetTransport.combat.bind_map(players)
	NetTransport.critters.bind_map(players)
	NetTransport.combat.start(save.combat)
	NetTransport.critters.start(save, [])
	var start := Vector3(106.5, 0, -14.1)
	start.y = Ground.height_at(start.x, start.z) + 0.94
	actor.configure({"slot":1, "peer":1, "display_name":"", "start":start, "yaw":0.0,
			"color":Slots.color_for(2).to_html(false)})
	players.add_child(actor)
	NetTransport._bodies[1] = actor
	NetTransport._motion[1] = Motion.new(start, Time.get_ticks_msec())
	NetTransport.combat.attach_player(actor)
	actor.get_node("Settler").arm(12.0)
	var target := start + Vector3.FORWARD * 2.6
	target.y = Ground.height_at(target.x, target.z)
	var creatures := NetTransport.critters
	# Let the camera and imported models settle before the encounter starts.
	creatures.set_physics_process(false)
	var foe := creatures._new_brain(FOE, "mossback", "", target)
	foe.yaw = 0.0
	creatures._publish()
	var enemy := creatures.views[FOE]
	actor.lock.set_target(enemy)
	print("REVIEW ", OS.get_environment("HV_LIGHT_TIMING"), " ", view,
			" actor=", start, " foe=", target, " model=", enemy.variant_path)
	_set_camera(start, target)
	return true


func _set_camera(start: Vector3, target: Vector3) -> void:
	actor.orbit.pitch = -0.19
	if view in ["game", "night"] or view.is_empty():
		return
	var lens := Camera3D.new()
	lens.near = 0.02
	add_child(lens)
	lens.make_current()
	if view in ["front", "rear"]:
		var mid := start.lerp(target + Vector3.UP * 0.98, 0.29)
		lens.fov = 38
		var offset := Vector3(-2.98, 0.96, -2.86) if view == "front" else Vector3(0.60, 1.03, 3.78)
		lens.global_position = mid + offset
		lens.look_at(mid + Vector3(-0.13, -0.135, 0.0))
	elif view == "hand":
		lens.fov = 33
		var rig := actor.get_node("Settler/Model/Rig/GeneralSkeleton") as Skeleton3D
		var hand := rig.find_bone("RightHand")
		var palm: Vector3 = actor.get_node("Settler").sword_hand.socket.origin
		rig.skeleton_updated.connect(func():
			var point: Vector3 = rig.global_transform * rig.get_bone_global_pose(hand) * palm
			lens.global_position = point + Vector3(0.54, 0.04, -0.21)
			lens.look_at(point)
		)
	else:
		lens.fov = 38
		var mid := start.lerp(target + Vector3.UP * 1.0, 0.57)
		lens.global_position = mid + Vector3(4.2, 0.47, 0.55)
		lens.look_at(mid)


func _run() -> void:
	if not _set_up_world():
		get_tree().quit(1)
		return
	for warm in 12:
		await RenderingServer.frame_post_draw
	actor.orbit.yaw = 1.02
	var creatures := NetTransport.critters
	var brain := creatures.brains[FOE]
	var enemy := creatures.views[FOE]
	var expected := OS.get_environment("HV_LIGHT_GUARD")
	var outcomes := []
	var impact_frames := 0
	var outside := 0.0
	var wrist_left := 0.0
	var turn := 0.0
	var settled := 0.0
	var contact := Vector3.ZERO
	var give := Vector3.ZERO
	var low := INF
	var height := -INF
	var rig := actor.get_node("Settler/Model/Rig/GeneralSkeleton") as Skeleton3D
	# Skeleton3D restores the original bones after modifiers. Read the two
	# joints while their final rendered transforms are still live.
	var joints: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
	var legs: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO]
	var bones := [rig.find_bone("LeftFoot"), rig.find_bone("RightFoot"), rig.find_bone("Hips"), rig.find_bone("RightLowerLeg")]
	var planted: Array[Vector3] = []
	var ready := [Vector3.ZERO, Vector3.ZERO]
	var raise_m := 0.0
	var ready_start := 0.0
	var step_width := 0.0
	var hip_drop := 0.0
	var transfer := 0.0
	var lead_shift := 0.0
	var landing := 0.0
	var palm_id := rig.find_bone("LeftHand")
	var arm_id := rig.find_bone("LeftUpperArm")
	rig.skeleton_updated.connect(func():
		joints[0] = rig.global_transform * rig.get_bone_global_pose(palm_id).origin
		joints[1] = rig.global_transform * rig.get_bone_global_pose(arm_id).origin
		var tool := rig.get_node_or_null("ToolHand/Tool") as Node3D
		if tool and expected == "parried":
			var grip := rig.global_transform * rig.get_bone_global_pose(rig.find_bone("RightHand")) * tool.transform
			ready[0] = actor.to_local(grip.origin)
			ready[1] = actor.global_basis.inverse() * grip.basis.y.normalized()
		for i in bones.size():
			legs[i] = actor.to_local(rig.global_transform * rig.get_bone_global_pose(bones[i]).origin)
	)
	var effects := actor.get_node("CombatEffects") as Node
	NetTransport.combat.guard_event.connect(func(result: String): outcomes.append(result))
	var bursts := []
	actor.light_effects.burst_emitted.connect(func(light: int): bursts.append(light))
	var painted := 0
	var previous_hp := brain.health
	var hits := 0
	var reactions := 0
	var taps := 0
	var prior_move := ""
	var hand = actor.get_node("Settler").sword_hand
	var drift := 0.0
	var press_at := FIRST
	var frames := OS.get_environment("HV_LIGHT_FRAMES").to_int()
	if frames <= 0:
		frames = 120
	for frame in frames:
		# Same incoming swipe. Hold early to block or tap inside the 0.2 s window.
		if not expected.is_empty() and frame == (109 if expected == "parried" else 89):
			Input.action_press("block")
		if frame == (119 if view == "front" else 144):
			Input.action_release("block")
		if frame == FIRST:
			encounter = true
			creatures.set_physics_process(true)
		if frame == press_at and taps < 4:
			Input.action_press("gather_click")
			taps += 1
		elif Input.is_action_pressed("gather_click"):
			Input.action_release("gather_click")
		await RenderingServer.frame_post_draw
		drift = maxf(drift, hand.contact_error())
		if actor.sword.current != prior_move:
			prior_move = actor.sword.current
			if prior_move != "":
				press_at = frame + 6
				print("START ", frame, " ", prior_move, " at=", actor.position)
		if brain.health < previous_hp:
			hits += 1
			if actor.light_effects._ribbon.get_surface_count() > 0:
				painted += 1
			if enemy.latest_action == "Hit" and is_equal_approx(enemy.health, brain.health):
				reactions += 1
			print("CONTACT ", frame, " hp=", brain.health, " previous=", previous_hp,
					" reaction=", enemy.latest_action, " serial=", brain.action_serial,
					" at=", actor.position, " camera=", get_viewport().get_camera_3d().name)
			previous_hp = brain.health
		for child in effects.get_children():
			if child is ShieldImpact and child._parry == (expected == "parried") and child._mesh.get_surface_count() > 0:
				impact_frames += 1
		if expected == "parried" and not outcomes.is_empty() and frame <= 144:
			var plate := rig.get_node_or_null("ShieldArm/Shield") as Node3D
			if plate:
				var hand_at := joints[0]
				var shoulder := joints[1]
				var relative: Vector3 = actor.to_local(plate.global_position)
				outside = maxf(outside, actor.to_local(shoulder).x - relative.x)
				wrist_left = maxf(wrist_left, -actor.to_local(hand_at).x)
				turn = maxf(turn, -enemy._visual.rotation.y)
				if frame == 116:
					contact = relative
					planted.assign(legs)
					ready_start = ready[0].y
				if not planted.is_empty():
					step_width = maxf(step_width, legs[1].x - planted[1].x)
					hip_drop = maxf(hip_drop, planted[2].y - legs[2].y)
					transfer = maxf(transfer, planted[2].x - legs[2].x)
					lead_shift = maxf(lead_shift, planted[0].distance_to(legs[0]))
					if frame == 144:
						landing = planted[1].distance_to(legs[1])
					if frame in [116, 119, 123, 128, 133, 138, 144]:
						print("LEGS ", frame, " lead=", legs[0], " rear=", legs[1], " hip=", legs[2], " knee=", legs[3])
				if frame == 122:
					give = relative - contact
				if frame >= 135:
					low = minf(low, relative.y)
				if frame == 144:
					height = relative.y
					raise_m = ready[0].y - ready_start
					print("READY ", view, " rise=", raise_m, " grip=", ready[0], " direction=", ready[1])
					if raise_m < 0.12 or ready[1].z > -0.85:
						push_error("Missing post-parry sword lift")
						get_tree().quit(1)
						return
				if frame in [116, 118, 122, 125, 128, 130, 134, 136, 138, 140, 142, 144]:
					print("SWEEP ", frame, " shield=", relative, " hand=", actor.to_local(hand_at), " yaw=", enemy._visual.rotation.y)
				if frame == 144:
					settled = absf(relative.x)
		var picture := get_viewport().get_texture().get_image()
		if picture.save_png(out.path_join("%04d.png" % frame)) != OK:
			push_error("Failed to write capture frame")
			_finish(false)
			return
	print("LIGHT_REVIEW frames=", frames, " taps=", taps, " hits=", hits,
			" reactions=", reactions, " grip_m=", drift, " joints=", hand.joint_count(), " player_hp=", NetTransport.combat.local_vitals().health)
	var quiet: bool = not actor.light_effects.is_processing() and not actor.light_effects._burst.is_processing()
	print("LIGHT_PAINT contacts=", painted, " bursts=", bursts, " quiet=", quiet)
	if not expected.is_empty():
		var clear := true
		for child in effects.get_children():
			if child is ShieldImpact:
				clear = false
		print("SHIELD_REVIEW expected=", expected, " outcomes=", outcomes, " impact_frames=", impact_frames, " clear=", clear)
		if outcomes != [expected] or impact_frames == 0 or not clear or NetTransport.combat.local_vitals().health != 100:
			_finish(false)
			return
	if expected == "parried":
		print("DEFLECTION ", view, " outside_shoulder=", outside, " hand_left=", wrist_left, " foe_yaw=", turn, " finish=", settled)
		print("RECOVERY ", view, " give=", give, " rise=", height - low)
		print("BRACE ", view, " step=", step_width, " hip_drop=", hip_drop, " transfer=", transfer, " lead_drift=", lead_shift, " return=", landing)
		if step_width < 0.135 or hip_drop < 0.075 or transfer < 0.08 or lead_shift > 0.06 or landing > 0.07:
			_finish(false)
			return
		if give.y > -0.065 or give.z < 0.045 or height - low < 0.065:
			_finish(false)
			return
		if outside < 0.25 or wrist_left < 0.35 or turn < 0.30 or (view != "front" and settled > 0.18):
			_finish(false)
			return
	_finish(hits == 4 and reactions == 4 and drift < 0.001 and hand.joint_count() == 15
			and painted == 4 and bursts == [1, 2, 3, 4] and quiet)


func _finish(passed: bool) -> void:
	encounter = false
	Input.action_release("block")
	Input.action_release("gather_click")
	actor.set_physics_process(false)
	# The fixture opens only the event log, not a persistent world. Detach
	# it before leave() saves, then stop both sessions before closing the log.
	var review_world := NetTransport._world
	NetTransport._world = null
	NetTransport.leave()
	review_world.events.close()
	get_tree().quit(0 if passed else 1)
