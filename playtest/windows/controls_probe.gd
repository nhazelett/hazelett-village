extends Node

const Ground = preload("res://world/ground.gd")
var results := {}
var details := {}
var foot_peak := 0.0
var fire_peak := 0.0
var foot_bus: int
var fire_bus: int

func _ready() -> void:
	call_deferred("verify")

func frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame
		if foot_bus > 0:
			foot_peak = maxf(foot_peak, db_to_linear(AudioServer.get_bus_peak_volume_left_db(foot_bus, 0)))
			fire_peak = maxf(fire_peak, db_to_linear(AudioServer.get_bus_peak_volume_left_db(fire_bus, 0)))

func send_key(code: Key, pressed: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = pressed
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func verify() -> void:
	await frames(24)
	var scene := get_parent()
	var body = get_tree().get_first_node_in_group("local_player")
	if not body:
		get_tree().quit(2)
		return
	var orbit = body.orbit
	get_window().grab_focus()
	await frames(6)
	results["mouse_captured_in_world"] = Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	var initial_yaw: float = orbit.yaw
	var m := InputEventMouseMotion.new()
	m.relative = Vector2(260, -12)
	m.screen_relative = m.relative
	Input.parse_input_event(m)
	Input.flush_buffered_events()
	await frames(5)
	var change := angle_difference(initial_yaw, float(orbit.yaw))
	details["mouse_yaw_change_degrees"] = rad_to_deg(change)
	results["mouse_orbits"] = absf(change) > 0.5
	AudioServer.add_bus()
	foot_bus = AudioServer.bus_count - 1
	AudioServer.set_bus_name(foot_bus,"QA Footsteps")
	AudioServer.add_bus()
	fire_bus = AudioServer.bus_count - 1
	AudioServer.set_bus_name(fire_bus,"QA Fire")
	body.get_node("Footstep").bus = "QA Footsteps"
	var fire: AudioStreamPlayer3D = scene.get_node("World/Campfire/Crackle")
	fire.bus = "QA Fire"
	body.position = Vector3(4, Ground.height_at(4,4) + 0.92, 4)
	await frames(8)
	var start: Vector3 = body.position
	var heading := Vector3.FORWARD.rotated(Vector3.UP, orbit.yaw)
	send_key(KEY_W, true)
	await frames(24)
	var mid: Vector3 = body.position
	var walk: float = (mid - start).dot(heading)
	send_key(KEY_SHIFT,true)
	await frames(24)
	var finish: Vector3 = body.position
	var run: float = (finish - mid).dot(heading)
	send_key(KEY_W, false)
	send_key(KEY_SHIFT, false)
	details["walk_then_run_metres_24_ticks_each"] = [walk, run]
	results["camera_relative_walk_and_shift_run"] = walk > 1.15 and run > walk * 1.45
	results["nose_follows_motion"] = (-body.global_basis.z).dot(heading) > 0.97
	results["footsteps_and_fire_on_separate_audio_buses"] = body.step_index > 0 and foot_peak > 0.001 and fire_peak > 0.001
	details["peak_amplitudes_footstep_fire"] = [foot_peak, fire_peak]
	send_key(KEY_ESCAPE,true)
	send_key(KEY_ESCAPE,false)
	await frames(5)
	results["escape_releases_mouse_and_opens_pause"] = scene.get_node("Pause").visible and Input.mouse_mode == Input.MOUSE_MODE_VISIBLE
	var paused_position: Vector3 = body.position
	send_key(KEY_W, true)
	await frames(14)
	send_key(KEY_W, false)
	results["paused_local_body_stays_put"] = body.position.distance_to(paused_position) < 0.04 and not get_tree().paused
	scene.get_node("%Resume").pressed.emit()
	await frames(4)
	results["resume_recaptures"] = not scene.get_node("Pause").visible and body.controls_enabled and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	var trunk: StaticBody3D
	for item in scene.get_node("World/Forest").get_children():
		if item is StaticBody3D and str(item.name).begins_with("PineTrunk"):
			trunk = item
			break
	var tree_pos := Vector3(trunk.position.x, 0, trunk.position.z)
	var outward := tree_pos.normalized()
	var place := tree_pos - outward * 3.4
	body.position = Vector3(place.x, Ground.height_at(place.x, place.z) + 0.92, place.z)
	orbit.yaw = atan2(outward.x,outward.z)
	orbit.pitch = 0.04
	await frames(24)
	var origin: Vector3 = orbit.global_position
	var natural_end: Vector3 = origin + orbit.arm.global_basis.z * orbit.LENGTH
	var space := get_viewport().world_3d.direct_space_state
	var obstruction := space.intersect_ray(PhysicsRayQueryParameters3D.create(origin,natural_end,5))
	var clip := space.intersect_ray(PhysicsRayQueryParameters3D.create(origin,orbit.camera.global_position,5))
	var length_at_tree: float = orbit.arm.get_hit_length()
	var hit_name := str(obstruction.collider.name) if not obstruction.is_empty() else ""
	details["pine_camera_hit"] = hit_name
	results["pine_blocks_arm_and_view_stops_before_tree"] = hit_name.begins_with("Pine") and length_at_tree < 4.8 and clip.is_empty()
	body.position = Vector3(0,Ground.height_at(0,10)+0.92,10)
	orbit.yaw = 0
	await frames(20)
	var length_in_open: float = orbit.arm.get_hit_length()
	details["arm_metres_at_pine_and_in_open"] = [length_at_tree,length_in_open]
	results["arm_extends_in_open"] = absf(length_in_open - orbit.LENGTH) < 0.03
	send_key(KEY_ESCAPE,true)
	send_key(KEY_ESCAPE,false)
	await frames(3)
	scene.get_node("%Leave").pressed.emit()
	await frames(6)
	results["quit_to_menu_leaves_world_and_releases_mouse"] = scene.get_node("Menu").visible and NetTransport.state == NetTransport.State.IDLE and Input.mouse_mode == Input.MOUSE_MODE_VISIBLE and not fire.playing
	var path := OS.get_environment("HV_TEST_DIR").path_join("controls.json")
	var file := FileAccess.open(path,FileAccess.WRITE)
	file.store_string(JSON.stringify({"checks": results, "measurements": details}, "\t"))
	file.close()
	get_tree().quit(1 if results.values().has(false) else 0)
