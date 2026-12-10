extends Node
## Run this separate scene in a disposable profile with --autojoin --instance=1.
## The staging driver sends world edits through the host's commit and save paths.
const Story = preload("res://world/evening/first_evening.gd")
const Build = preload("res://world/build_rules.gd")
var lens := Camera3D.new()
var view
var serial := 0
var checks := 0
var folder := OS.get_environment("HV_EVENING_CAPTURES")

func _ready() -> void:
	run.call_deferred()

func place(piece: String, at: Vector3, yaw := 0.0) -> void:
	serial += 1
	var fields := {"kind":"building","piece":piece,"pos":[at.x,at.y,at.z],"yaw":yaw,
		"open":false,"builder":"local-1","level":0,"paid":Build.catalog.pieces[piece].cost}
	if Build.is_item(piece):
		fields.supports = []
	var row := NetTransport.registry.event_for("local-1","photo-%d"%serial,{"op":"add","fields":fields})
	row.verb = "piece_placed"
	row.details.piece = piece
	NetTransport._commit_object(row)

func shot(id: String, eye: Vector3, target: Vector3, fov: float) -> void:
	lens.global_position = eye
	lens.look_at(target)
	lens.fov = fov
	lens.make_current()
	for i in 8:
		await RenderingServer.frame_post_draw
	var err := get_viewport().get_texture().get_image().save_png(folder.path_join(id+".png"))
	if err != OK:
		push_error("Could not save capture "+id)
	checks += int(err==OK)

func press(key: Key,host: Node3D) -> bool:
	var event := InputEventKey.new()
	event.keycode = key
	event.pressed = true
	return view.handle(event,host.position)

func run() -> void:
	add_child(lens)
	if folder == "" or NetTransport.state != NetTransport.State.HOST:
		get_tree().quit(1)
		return
	if OS.get_environment("HV_EVENING_RESTORE") == "1":
		var stage = $Session.evening_view
		var state: Dictionary = NetTransport.evening.data
		var preserved: bool = state.index == 4 and not stage.arriving and stage.clem.visible and stage.wagon.visible
		preserved = preserved and state.first_wood == "local-1" and state.lamplighter == "local-1"
		print("EVENING_RESTART parked=",stage.wagon.visible," prompted=",stage.arriving," spawn=",state.spawn," complete=",preserved)
		NetTransport.leave()
		$Session._show_menu("")
		await get_tree().create_timer(.18).timeout
		get_tree().quit(0 if preserved else 1)
		return
	get_window().size = Vector2i(1600,900)
	view = $Session.evening_view
	var host = get_tree().get_first_node_in_group("local_player")
	NetTransport.converse("bramble")
	await get_tree().process_frame
	host.position = Vector3(-8,1,4)
	var b: Vector3 = view.bramble.position
	await shot("bramble",b+Vector3(-3.15,1.80,4.0),b+Vector3(0,1.04,0),37)
	if not press(KEY_X,host) or view.bubble.visible or not view.queue.is_empty():
		push_error("Bramble dialogue did not dismiss")
		get_tree().quit(1)
		return
	# Gather three actual pines, using normal per-swing validation and payouts.
	var now := Time.get_ticks_msec()
	for id: String in ["pine-001","pine-002","pine-003"]:
		var obj: Dictionary = NetTransport.registry.objects[id]
		for i in 4:
			now += 1000
			var row: Dictionary = NetTransport.gathering.hit_event("local-1",Build.point(obj),id,obj,now)
			if not row.is_empty():
				NetTransport._publish_gather(row,now)
		if id == "pine-002":
			await shot("tracker",Vector3(-6.1,2.6,6.8),Vector3(-.2,.8,.6),42)
	var home := Vector3(-2,Build.Ground.height_at(-2,-6)+.18,-6)
	place("floor",home)
	place("wall",home+Vector3.LEFT,PI/2)
	place("window",home+Vector3.RIGHT,PI/2)
	place("wall",home+Vector3.FORWARD)
	place("doorway",home+Vector3.BACK)
	place("door",home+Vector3.BACK)
	place("roof",home+Vector3.UP*2.4,PI)
	if NetTransport.evening.data.index != 2:
		push_error("Cabin did not unlock")
		get_tree().quit(1)
		return
	var garden := Story.Home.point([7,-7])
	place("garden_bed",garden)
	for side: Vector3 in [Vector3.FORWARD,Vector3.LEFT,Vector3.RIGHT,Vector3.BACK]:
		var at := garden + side
		at.y = Build.Ground.height_at(at.x,at.z)
		place("gate" if side == Vector3.BACK else "fence",at,PI/2 if side.x else 0)
	var road: Array = NetTransport.evening.road()
	NetTransport.gathering.stockpile.wood += 40
	NetTransport.gathering.stockpile.stone += 40
	for i in road.size():
		var p := Story.Home.point(road[i])
		if i == Story.chain.road.size()-1:
			await shot("lantern-road",Vector3(5.1,2.6,-2.6),Vector3(29,.38,3.3),38)
		host.position = p+Vector3(-2,.95,1)
		var piece := "hanging_lantern" if i%2==0 else "lantern"
		var aim := p+Vector3.LEFT*1.35
		var plan := NetTransport.placement_plan(piece,aim,.0,"",Vector3.UP,view.get_world_3d().direct_space_state)
		NetTransport.build("place",piece,aim,.0,"")
		var matches := false
		for id: String in NetTransport.registry.nearby(p):
			var part: Dictionary = NetTransport.registry.objects[id]
			if part.get("piece")==piece and Build.point(part).distance_to(Build.point(plan))<.01:
				matches = true
		if not matches or not NetTransport.evening.data.lit.has(i):
			push_error("Road placement failed at marker %d for %s: %s"%[i,piece,plan])
			get_tree().quit(1)
			return
		if i==0:
			host.position = p+Vector3(5,.95,4)
			$Session.get_node("HUD").hide()
			view.hud.hide()
			var hook := NetTransport.RoadPost.mount(road[i])
			await shot("hanging-road-lantern",hook+Vector3(2.5,.31,2.8),hook+Vector3(0,-.46,.10),32)
			view.hud.show()
	if not NetTransport.evening.data.flags.has("wagon_arrived"):
		push_error("Last lantern did not summon the wagon")
		get_tree().quit(1)
		return
	var arrival: float = NetTransport.evening.data.flags.wagon_arrived
	NetTransport.gathering.play_seconds = arrival+11.3
	await get_tree().process_frame
	view._cinema(11.3)
	var w: Vector3 = view.wagon.position
	await shot("wagon",w+Vector3(-3.4,2.35,5.2),w+Vector3(0,1.38,0),48)
	var before: Vector3 = view.wagon.global_position
	if not press(KEY_V,host) or not view.watch or not press(KEY_X,host) or view.watch or view.camera.current or view.bubble.visible or view.wagon.global_position.distance_to(before)>.01:
		push_error("Skipping Clem's arrival failed")
		get_tree().quit(1)
		return
	NetTransport.gathering.play_seconds = arrival+57
	await get_tree().process_frame
	view._cinema(57)
	view.queue.clear()
	view.bubble.hide()
	view.bubble_time = 0
	host.position = Vector3(-8.5,1.4,5)
	await shot("duet",Vector3(-2.8,1.65,5.75),Vector3(-.8,.82,1.4),36)
	print("EVENING_CAPTURE shots=",checks," stage=",NetTransport.evening.data.index," song=",view.band.active)
	var ok: bool = view.band.active=="two_old_friends"
	view.hud.hide()
	for musician in [view.bramble,view.clem]:
		var target: Vector3 = musician.to_global(Vector3(0,.99,.16))
		var offset := Vector3(-.36,.29,1.61) if musician==view.bramble else Vector3(-.56,.31,1.64)
		await shot(musician.who+"-playing",target+musician.global_basis*offset,target,45)
	var axis: Vector3 = view.wagon.global_basis.x
	var center: Vector3 = view.wagon.cart_body.global_position
	host.position = center+Vector3.UP*1.05+axis*2.5
	await get_tree().physics_frame
	var hit: KinematicCollision3D = host.move_and_collide(-axis*2.5)
	ok = ok and hit!=null and hit.get_collider()==view.wagon.cart_body
	print("WAGON_CONTACT ",hit.get_collider().name if hit else "none"," player=",host.position)
	var middle: Vector3 = center.lerp(host.position,.5)
	await shot("wagon-blocks-player",middle+axis*4.2-view.wagon.global_basis.z*2.6+Vector3.UP*2.4,middle+Vector3.UP*.60,47)
	ok = ok and checks==9
	print("EVENING_VERIFIED frames=",checks," six_road_markers=",NetTransport.evening.data.lit.size()," passed=",ok)
	for audio in $Session.find_children("*","AudioStreamPlayer3D",true,false):
		audio.stop()
	NetTransport.leave()
	for i in 8:
		await get_tree().process_frame
	get_tree().quit(0 if ok else 1)
