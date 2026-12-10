extends Node
## A16 Hearth nights shots. Seed a post-duet save with seed_mayor.tscn, then run
## this with xvfb: godot --path game res://tests/network/nights_capture.tscn -- --autojoin --instance=1
var lens := Camera3D.new()
var view
var out := OS.get_environment("HV_EVENING_CAPTURES")

func _ready() -> void:
	if SessionLog.arguments.autojoin and $Session.panels.page == "card":
		$Session.panels.apply_card.pressed.emit()
	run.call_deferred()

func clock(t: float) -> void:
	NetTransport.gathering.play_seconds = float(NetTransport.evening.data.town.start)+t
	for i in 4:
		await get_tree().process_frame

func shot(id: String,eye: Vector3,target: Vector3,fov: float) -> void:
	lens.position = eye
	lens.look_at(target)
	lens.fov = fov
	lens.make_current()
	for i in 8:
		await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out.path_join(id+".png"))

func run() -> void:
	get_window().size = Vector2i(1600,900)
	add_child(lens)
	await get_tree().create_timer(3.0).timeout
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
	host.position = Vector3(14,1,-14)
	await clock(70)
	add_to_group("hearth_director")
	var level := int(OS.get_environment("HV_NIGHTS_LEVEL")) if OS.get_environment("HV_NIGHTS_LEVEL") != "" else 7
	for fire in get_tree().get_nodes_in_group("hearth_fire"):
		fire.set_hearth_level(level)
	for t: float in [200.0, 288.0, 296.0, 330.0, 450.0, 612.0]:
		await clock(t)
		await get_tree().create_timer(1.5).timeout
		await shot("nights-%03d" % int(t),Vector3(7.5,4.2,-7.5),Vector3(-.5,.6,1.2),58)
	await clock(450)
	await get_tree().create_timer(1.0).timeout
	await shot("nights-mayor",Vector3(-.2,1.5,6.6),Vector3(-2.6,.75,2.9),50)
	await shot("nights-close",Vector3(2.6,1.6,-3.4),Vector3(-1.2,.8,1.6),55)
	print("NIGHTS_CAPTURE done")
	NetTransport.leave()
	get_tree().quit(0)
