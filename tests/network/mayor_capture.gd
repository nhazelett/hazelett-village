extends Node
## Start with a disposable post-duet save produced by evening_capture.tscn.
const Frames = preload("res://tests/performance/morning_frames.gd")
var lens := Camera3D.new()
@onready var net = get_node("/root/NetTransport")
var view
var out := OS.get_environment("HV_EVENING_CAPTURES")
var failed := false

func _ready() -> void:
	if SessionLog.arguments.autojoin and $Session.panels.page == "card":
		$Session.panels.apply_card.pressed.emit()
	run.call_deferred()

func clock(t: float) -> void:
	NetTransport.gathering.play_seconds = float(NetTransport.evening.data.town.start)+t
	await get_tree().process_frame
	await get_tree().process_frame

func shot(id: String,eye: Vector3,target: Vector3,fov: float) -> void:
	lens.position = eye
	lens.look_at(target)
	lens.fov = fov
	lens.make_current()
	for i in 5:
		await RenderingServer.frame_post_draw
	if get_viewport().get_texture().get_image().save_png(out.path_join(id+".png")) != OK:
		failed = true

func run() -> void:
	get_window().size = Vector2i(1600,900)
	add_child(lens)
	view = $Session.evening_view
	if not view or not NetTransport.evening.data.flags.has("duet_at"):
		printerr("A completed duet save is required")
		get_tree().quit(1)
		return
	$Session.get_node("HUD").hide()
	view.hud.hide()
	for label in $Session.find_children("*","Label3D",true,false):
		label.hide()
	var host = get_tree().get_first_node_in_group("local_player")
	var baseline := not NetTransport.evening.data.has("town")
	if not baseline:
		if not net.welcome_active():
			printerr("Morning did not start from this post-duet save")
			get_tree().quit(1)
			return
		var probe := PhysicsShapeQueryParameters3D.new()
		var sphere := SphereShape3D.new()
		sphere.radius = .20
		probe.shape = sphere
		probe.collision_mask = 5
		for time: float in [.2,1,1.62,2.35,4.8,7.8,8.2,20,40.4]:
			await clock(time)
			probe.transform.origin = view.morning.camera.global_position
			var occupied: bool = not view.get_world_3d().direct_space_state.intersect_shape(probe,1).is_empty()
			failed = failed or occupied or not view.morning.watching
		print("MORNING_STAGE camera_clear=",not failed)
		await clock(1.62)
		var p: Vector3 = view.wagon.position
		await shot("mayor-tumble",p+Vector3(2.55,2.1,-5.5),p+Vector3(.08,1.24,-1.05),42)
		await clock(40.4)
		await shot("mayor-speech",Vector3(-2.3,2.6,4.6),Vector3(1.15,1.6,-.95),43)
		var town: Dictionary = NetTransport.evening.data.town
		await clock(view.Story.Morning.speech_times(town.facts)[-1]+.2)
		failed = failed or not Preferences.seen(view.WELCOME_SCENE)
		var id := ""
		for candidate: String in view.Story.Morning.plots(town):
			if view.Story.Morning.free_plot(town,view.Story.Morning.plots(town)[candidate],net.registry):
				id = candidate
				break
		if id.is_empty():
			get_tree().quit(1)
			return
		var place: Vector3 = view.Story.Morning.ground(view.Story.Morning.marker(view.Story.Morning.plots(town)[id]))
		host.position = place+Vector3(-1.6,.95,.1)
		NetTransport.converse("flag-"+id)
		await get_tree().process_frame
		if not town.claims.has(host.stable_id):
			failed = true
		var inward := Vector3(-place.x,0,-place.z).normalized()
		host.position = place+Vector3.UP*.95+Vector3(-inward.z,0,inward.x)*3
		await shot("named-homestead",place+inward*3.0+Vector3.UP*1.55,place+Vector3.UP*.80,37)
		host.position = Vector3(13,1,13)
		await get_tree().create_timer(4).timeout
		await shot("hearth-level-two",Vector3(-4.9,3.4,7.1),Vector3(0,.55,0),48)
		await shot("town-survey",Vector3(5,17,19),Vector3(0,0,-4),75)
		var kitchen := Vector3(7.4,view.Story.Morning.Ground.height_at(7.4,-11.5),-11.5)
		await shot("kitchen-lot",kitchen+Vector3(-1.25,1.7,3.8),kitchen+Vector3(.05,.92,0),42)
		host.position = Vector3(-.65,1.05,3.8)
		await clock(320)
		net._update_dog()
		await clock(332)
		var dog: Vector3 = view.morning.baxter.position
		await shot("baxter-by-the-fire",dog+Vector3(-3.1,1.18,1.85),dog+Vector3(.23,.57,-.26),45)
		print("MORNING_CAPTURE claimed=",town.claims.size()," hearth=",town.hearth.level," dog=",view.morning._dog_clip)
	host.position = Vector3(-5,1,4)
	lens.position = Vector3(-4.9,3.4,7.1)
	lens.look_at(Vector3(0,.55,0))
	lens.fov = 48
	lens.make_current()
	await Frames.measure(get_tree())
	NetTransport.leave()
	$Session._show_menu("")
	await get_tree().create_timer(.2).timeout
	get_tree().quit(1 if failed else 0)
