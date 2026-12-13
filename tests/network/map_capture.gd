extends "res://tests/network/evening_capture.gd"
## Map and wayfinding proof: hosts a fresh world, then photographs the real M map,
## a zoomed map, the compass strip pointing to the Whisperwood waystone, the gold
## "!" over Old Bramble and the trailhead fingerpost. Prints MAP_VERIFIED.

func grab(id: String) -> bool:
	for i in 8:
		await RenderingServer.frame_post_draw
	var err := get_viewport().get_texture().get_image().save_png(folder.path_join(id + ".png"))
	return err == OK

func run() -> void:
	add_child(lens)
	if folder == "" or NetTransport.state != NetTransport.State.HOST:
		get_tree().quit(1)
		return
	get_window().size = Vector2i(1600, 900)
	var session = $Session
	var host = get_tree().get_first_node_in_group("local_player")
	var finder = session.wayfinder
	var map = session.valley_map
	finder.refresh()
	var meet_first: bool = not finder.goals.is_empty() and finder.goals[0].id == "goal:meet_bramble"
	var bramble_bang: bool = finder.givers.has("bramble")
	var whisper_goal := false
	for goal: Dictionary in finder.goals:
		whisper_goal = whisper_goal or str(goal.id).begins_with("goal:stone:")
	# Wait for the parchment to finish painting.
	map.prepare()
	var waited := 0
	while map.ready_texture() == null and waited < 600:
		await get_tree().process_frame
		waited += 1
	var painted: bool = map.ready_texture() != null
	# M opens the map through the real input path.
	var key := InputEventKey.new()
	key.physical_keycode = KEY_M
	key.keycode = KEY_M
	key.pressed = true
	Input.parse_input_event(key)
	await get_tree().process_frame
	await get_tree().process_frame
	var opened: bool = map.visible and not host.controls_enabled
	var full := await grab("map-full")
	map.view.zoom = 3.0
	map.view.center = Vector2(-20, 20)
	var zoomed := await grab("map-village")
	map.view.zoom = 2.2
	map.view.center = Vector2(-200, 40)
	var west := await grab("map-whisperwood")
	var release := InputEventKey.new()
	release.physical_keycode = KEY_M
	release.keycode = KEY_M
	release.pressed = false
	Input.parse_input_event(release)
	await get_tree().process_frame
	Input.parse_input_event(key)
	await get_tree().process_frame
	await get_tree().process_frame
	var closed: bool = not map.visible and host.controls_enabled
	Input.parse_input_event(release)
	# Follow the Whisperwood waystone and look along the compass.
	for goal: Dictionary in finder.goals:
		if str(goal.id).begins_with("goal:stone:"):
			finder.follow(goal.id)
	finder.refresh()
	var following: bool = str(finder.followed.get("id", "")).begins_with("goal:stone:")
	host.set_physics_process(false)
	host.position = Vector3(-4, preload("res://world/ground.gd").height_at(-4, 62) + .1, 62)
	host.orbit.yaw = PI * .5   # look west-ish down the trail
	host.orbit.follow(host, 1.0)
	finder.refresh()
	var compass := await grab("compass-trailhead")
	var corner_on: bool = session.corner_map.visible and session.compass.visible
	var n_key := InputEventKey.new()
	n_key.physical_keycode = KEY_N
	n_key.keycode = KEY_N
	n_key.pressed = true
	Input.parse_input_event(n_key)
	await get_tree().process_frame
	await get_tree().process_frame
	var corner_hidden: bool = not session.corner_map.visible
	var n_up := n_key.duplicate()
	n_up.pressed = false
	Input.parse_input_event(n_up)
	await get_tree().process_frame
	Input.parse_input_event(n_key)
	await get_tree().process_frame
	await get_tree().process_frame
	Input.parse_input_event(n_up)
	var corner_back: bool = session.corner_map.visible
	host.orbit.yaw = 0.0
	host.orbit.follow(host, 1.0)
	var turned := await grab("corner-map-facing-north")
	var stage = session.evening_view
	var bramble: Vector3 = stage.bramble.global_position
	var bang_shot := false
	await shot("bramble-bang", bramble + Vector3(3.6, 2.4, 4.4), bramble + Vector3.UP * 1.6, 50)
	bang_shot = true
	var sign_at := Vector3(-4, preload("res://world/ground.gd").height_at(-4, 68.5), 68.5)
	await shot("trailhead-sign", sign_at + Vector3(2.6, 2.0, -4.2), sign_at + Vector3.UP * 1.6, 55)
	# Landmarks stand in the world, one shot each.
	var ground := preload("res://world/ground.gd")
	var marks := 0
	for mark: Dictionary in preload("res://world/landmarks.gd").land.landmarks:
		var node := stage.find_child("Landmark_" + str(mark.id), true, false) as Node3D
		if node == null or node.get_node_or_null("Model") == null:
			push_error("Landmark missing: " + str(mark.id))
			continue
		marks += 1
		var h := float(mark.height)
		var at := node.global_position
		# Seen from the village side, the way the family first spots it.
		var home := Vector3(-at.x, 0, -at.z).normalized()
		var eye := at + home * (h * 1.6 + 10.0)
		eye.y = maxf(ground.height_at(eye.x, eye.z) + 1.8, at.y + 2.0)
		await shot("landmark-" + str(mark.id), eye, at + Vector3.UP * h * .45, 55)
	var landmarks_ok := marks == 4
	# Ponds hold water and the footpaths are worn into the grass.
	var Valley := preload("res://world/valley.gd")
	var ponds_ok := Valley.ponds().size() == 2
	for pond: Vector4 in Valley.ponds():
		var middle := Vector3(pond.x, pond.w, pond.y)
		ponds_ok = ponds_ok and ground.height_at(pond.x, pond.y) < pond.w - .3
		var eye := middle + Vector3(pond.z + 12.0, 0, pond.z + 12.0)
		eye.y = maxf(ground.height_at(eye.x, eye.z), pond.w) + 6.0
		await shot("pond-%d" % int(pond.x), eye, middle, 55)
	await shot("path-ridge", Vector3(-6, ground.height_at(-6, -50) + 4.0, -50), Vector3(-60, ground.height_at(-60, -70) + 1.0, -70), 60)
	await shot("path-east-road", Vector3(80, ground.height_at(80, 24) + 5.0, 24), Vector3(150, ground.height_at(150, 70), 70), 60)
	landmarks_ok = landmarks_ok and ponds_ok
	var passed := landmarks_ok and meet_first and bramble_bang and whisper_goal and painted and opened and full and zoomed and west and closed and following and compass and bang_shot and corner_on and corner_hidden and corner_back and turned
	print("MAP_VERIFIED meet_first=", meet_first, " bang=", bramble_bang, " whisper_goal=", whisper_goal,
		" painted=", painted, " opened=", opened, " closed=", closed, " following=", following, " corner=", corner_on, corner_hidden, corner_back, " landmarks=", marks, " passed=", passed)
	get_tree().quit(0 if passed else 4)
