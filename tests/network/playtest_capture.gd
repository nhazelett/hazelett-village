extends "res://tests/network/evening_capture.gd"
## Exercise the real title, tracker, centre ray and roof overlay in a disposable profile.

func capture(id: String) -> void:
	for i in 8:
		await RenderingServer.frame_post_draw
	var err := get_viewport().get_texture().get_image().save_png(folder.path_join(id+".png"))
	checks += int(err == OK)

func run() -> void:
	if folder.is_empty() or NetTransport.state != NetTransport.State.IDLE:
		get_tree().quit(1)
		return
	add_child(lens)
	get_window().size = Vector2i(1600,900)
	var session = $Session
	var dialog: ConfirmationDialog = session.get_node("%ConfirmFresh")
	session.get_node("%FreshWorld").pressed.emit()
	await capture("fresh-world")
	if not dialog.visible:
		get_tree().quit(2)
		return
	dialog.hide()
	session.get_node("%Transport").select(0)
	session._select_transport(0)
	session.get_node("%FreshWorld").pressed.emit()
	dialog.confirmed.emit()
	if session.panels.page=="card":
		session.panels.apply_card.pressed.emit()
	if NetTransport.state != NetTransport.State.HOST:
		get_tree().quit(3)
		return
	var host = get_tree().get_first_node_in_group("local_player")
	host.set_physics_process(false)
	var controls = session.construction
	var stage = session.evening_view
	var camera: Camera3D = host.orbit.camera
	var p := Vector3(-4,Build.Ground.height_at(-4,-8)+.18,-8)
	for x in [0,2]:
		for z in [0,2]:
			place("floor",p+Vector3(x,0,z))
	for x in [0,2]:
		place("doorway" if x==0 else "window",p+Vector3(x,0,3))
	place("door",p+Vector3(0,0,3))
	for x in [-1,3]:
		for z in [0,2]:
			place("wall",p+Vector3(x,0,z),PI/2)
	place("roof",p+Vector3.UP*2.4)
	var id := "photo-%d"%serial
	var at: Vector3 = stage.bramble.position+Vector3.UP
	var story = NetTransport.evening
	var roster := ["local-1"]
	story.talk("bramble","local-1","Nick",roster,[at.x,at.y,at.z],1,0)
	story.apply({"actor":"local-1","verb":"tree_felled","target":"photo-tree","pos":[at.x,at.y,at.z],
		"details":{"sector":1,"material":"wood","amount":10}},NetTransport.registry,roster,0)
	story.talk("bramble","local-1","Nick",roster,[at.x,at.y,at.z],1,1,"",NetTransport.registry)
	NetTransport._publish_evening()
	stage.queue.clear()
	stage.bubble.hide()
	stage.bubble_time = 0
	host.position = p+Vector3(-2,1,-3)
	camera.global_position = p+Vector3(5.1,6.6,-8.6)
	camera.look_at(p+Vector3(1,.5,1))
	camera.fov = 52
	await capture("tracker")
	var correct: bool = stage.tally.text.contains("Roof 1/4 tiles") and stage.objective.text.contains("3 roof tiles missing")
	host.position = p+Vector3(2.5,1.12,-2.7)
	var key := InputEventKey.new()
	key.physical_keycode = KEY_B
	key.pressed = true
	controls.handle(key)
	camera.global_position = p+Vector3(-.50,1.55,-2.8)
	camera.look_at(p+Vector3(0,2.9,0))
	for i in 5:
		await get_tree().physics_frame
	var outside: bool = controls.target == id and controls.reticle.visible and controls.outline.visible and controls.aim_label.text.begins_with("Roof panel")
	await capture("roof")
	host.position = p+Vector3(0,1,0)
	host.orbit.pitch = 1.48
	host.orbit.follow(host,1.)
	for i in 5:
		await get_tree().physics_frame
	var inside: bool = controls.target == id and controls.outline.mesh != null
	print("PLAYTEST_FIXES checklist=",stage.tally.text," outside=",outside," inside=",inside," target=",controls.target," refund=",controls.aim_label.text," images=",checks)
	# Complete the actual host reclaim while still aiming and verify the receipt.
	var before: int = NetTransport.gathering.stockpile.wood
	controls._update_reclaim(id,true,.66)
	var reclaimed: bool = not NetTransport.registry.objects.has(id) and NetTransport.gathering.stockpile.wood==before+2
	print("PLAYTEST_RECLAIM removed=",reclaimed," stockpile=",NetTransport.gathering.stockpile)
	for audio in session.find_children("*","AudioStreamPlayer3D",true,false):
		audio.stop()
	NetTransport.leave()
	session._show_menu("")
	for i in 8:
		await get_tree().process_frame
	get_tree().quit(0 if correct and outside and inside and reclaimed and checks==3 else 4)
