extends Node
## A19 conversation shots. Seed with seed_mayor.tscn, then:
## godot --path game res://tests/network/talk_capture.tscn -- --autojoin --instance=1
const Nights = preload("res://world/evening/hearth_nights.gd")
const Town = preload("res://world/evening/village_morning.gd")
var out := OS.get_environment("HV_EVENING_CAPTURES")

func _ready() -> void:
	if SessionLog.arguments.autojoin and $Session.panels.page == "card":
		$Session.panels.apply_card.pressed.emit()
	run.call_deferred()

func clock(t: float) -> void:
	NetTransport.gathering.play_seconds = float(NetTransport.evening.data.town.start)+t
	for i in 4:
		await get_tree().process_frame

func snap(id: String) -> void:
	for i in 6:
		await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out.path_join(id+".png"))

func press(view, body) -> void:
	var e := InputEventKey.new()
	e.keycode = KEY_E
	e.physical_keycode = KEY_E
	e.pressed = true
	print("handled ", view.handle(e, body.position), " talk ", view.talk.active, " ", view.talk.who)

func walk_to(body, spot: Vector2, side: Vector2) -> void:
	var p := Town.ground(spot+side)+Vector3.UP*.95
	NetTransport._motion[1].position = p
	body.correct_pose(p,0)
	body.position = p
	for i in 10:
		await get_tree().physics_frame

func run() -> void:
	get_window().size = Vector2i(1600,900)
	await get_tree().create_timer(3.0).timeout
	var view = $Session.evening_view
	$Session.get_node("HUD").hide()
	var body = get_tree().get_first_node_in_group("local_player")
	await clock(120)
	await get_tree().create_timer(1.0).timeout
	var bramble: Vector2 = Nights.live("bramble",NetTransport.evening,NetTransport.registry,NetTransport.evening_time()).pos
	var b: Array = NetTransport.evening.position_of("board")
	var away := (bramble-Vector2(b[0],b[1])).normalized()
	await walk_to(body, bramble, away*1.7)
	print("near ", NetTransport.nearby_speaker(body.position))
	press(view, body)
	await get_tree().create_timer(2.5).timeout
	view.hud.show()
	await snap("talk-bramble")
	press(view, body)
	await get_tree().create_timer(1.0).timeout
	await snap("talk-bramble-after")
	view.talk.end()
	var mayor: Vector2 = Town.mayor_at(NetTransport.evening.data.town, NetTransport.evening_time())
	await walk_to(body, mayor, Vector2(-1.4,1.5))
	print("near ", NetTransport.nearby_speaker(body.position))
	press(view, body)
	await get_tree().create_timer(2.5).timeout
	await snap("talk-mayor")
	print("TALK_CAPTURE done")
	NetTransport.leave()
	get_tree().quit(0)
