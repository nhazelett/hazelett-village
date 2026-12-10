extends Node
## A17 world look shots (day 110, dusk 292, night 450). Seed a post-duet save with seed_mayor.tscn, then run
## this with xvfb: godot --path game res://tests/network/nights_capture.tscn -- --autojoin --instance=1
var lens := Camera3D.new()
var view
var out := OS.get_environment("HV_EVENING_CAPTURES")

func _ready() -> void:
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
	host.position = Vector3(3,1,-12)
	await clock(70)
	add_to_group("hearth_director")
	var level := 7
	for fire in get_tree().get_nodes_in_group("hearth_fire"):
		fire.set_hearth_level(level)
	var views := {
		"wide": [Vector3(-10,5.5,14), Vector3(8,1.5,-4), 62.0],
		"treeline": [Vector3(10,2.2,2), Vector3(26,3.5,4), 66.0],
		"rocks": [Vector3(-2.5,2.4,-1.5), Vector3(-7.5,0.3,-5.5), 58.0],
		"edge": [Vector3(0,1.9,-14), Vector3(0,2.5,-40), 70.0],
	}
	for t: float in [110.0, 292.0, 450.0]:
		await clock(t)
		await get_tree().create_timer(1.5).timeout
		for name: String in views:
			var v: Array = views[name]
			await shot("%s-%03d" % [name, int(t)], v[0], v[1], v[2])
	print("WORLD_CAPTURE done")
	NetTransport.leave()
	get_tree().quit(0)
