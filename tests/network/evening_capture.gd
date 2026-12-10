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
	if SessionLog.arguments.autojoin and $Session.panels.page == "card":
		$Session.panels.apply_card.pressed.emit()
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
	for i in Story.chain.road.size():
		var p := Story.Home.point(Story.chain.road[i])
		if i == Story.chain.road.size()-1:
			await shot("lantern-road",Vector3(5.1,2.6,-2.6),Vector3(29,.38,3.3),38)
		place("lantern",p)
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
	NetTransport.gathering.play_seconds = arrival+57
	await get_tree().process_frame
	view._cinema(57)
	view.queue.clear()
	view.bubble.hide()
	view.bubble_time = 0
	host.position = Vector3(-8.5,1.4,5)
	await shot("duet",Vector3(-2.8,1.65,5.75),Vector3(-.8,.82,1.4),36)
	print("EVENING_CAPTURE shots=",checks," stage=",NetTransport.evening.data.index," song=",view.band.active)
	var ok: bool = checks==5 and view.band.active=="two_old_friends"
	for audio in $Session.find_children("*","AudioStreamPlayer3D",true,false):
		audio.stop()
	NetTransport.leave()
	for i in 8:
		await get_tree().process_frame
	get_tree().quit(0 if ok else 1)
