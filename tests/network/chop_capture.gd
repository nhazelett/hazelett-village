extends Node
## C2 clip in the real game: fell a pine and break a boulder with the stone
## tools, over the shoulder, with sound. Record with
## xvfb-run godot --path game --write-movie <dir>/chop.avi --fixed-fps 30 res://tests/network/chop_capture.tscn
const Gather = preload("res://world/gathering.gd")
const Movement = preload("res://world/movement.gd")
const SkyDriver = preload("res://world/sky/sky_driver.gd")
var hero
var lens := Camera3D.new()

func _ready() -> void:
	run.call_deferred()

func frames(count: int) -> void:
	for frame in count:
		await get_tree().process_frame

func nearest(kind: String, from: Vector3, skip := "") -> String:
	var best := ""
	var best_d := INF
	for id: String in NetTransport.registry.objects:
		var record: Dictionary = NetTransport.registry.objects[id]
		if record.kind != kind or id == skip or NetTransport.gathering.blocked(record):
			continue
		var d := from.distance_squared_to(Gather.point(record.pos))
		if d < best_d and d > 64.0:
			best = id
			best_d = d
	return best

func stand_by(id: String, side: Vector3) -> void:
	var at: Vector3 = Gather.point(NetTransport.registry.objects[id].pos)
	var spot := at + side.normalized() * 1.6
	spot.y = Movement.Ground.height_at(spot.x, spot.z) + Movement.HALF_HEIGHT + 0.05
	NetTransport._motion[1].position = spot
	hero.correct_pose(spot, atan2(-(at - spot).x, -(at - spot).z))
	# A side-on camera so the swing, the hit and the fall all show.
	var across := (at - spot).cross(Vector3.UP).normalized()
	var eye := spot.lerp(at, 0.4) + across * 2.8 - (at - spot).normalized() * 0.6
	eye.y = Movement.Ground.height_at(eye.x, eye.z) + 1.5
	lens.position = eye
	lens.look_at(spot.lerp(at, 0.5) + Vector3.UP * 0.6)
	lens.fov = 58
	lens.make_current()

func work(id: String) -> void:
	for swing in 12:
		var record: Dictionary = NetTransport.registry.objects[id]
		if NetTransport.gathering.site_for(id, record).has("regrow_at"):
			return
		NetTransport.gather(id)
		get_tree().create_timer(0.6).timeout.connect(func():
			var p: Vector3 = Gather.point(record.pos)
			print("CAPTURE distance ", Vector2(hero.position.x - p.x, hero.position.z - p.z).length()))
		await get_tree().create_timer(Gather.swing_ms() / 1000.0 + 0.05).timeout

func run() -> void:
	get_window().size = Vector2i(1280, 720)
	Preferences.save_card("Nick", 1)
	$Session.get_node("%Transport").select(0)
	$Session._select_transport(0)
	$Session._host()
	await frames(30)
	hero = NetTransport._bodies[1]
	add_child(lens)
	NetTransport.gathering.play_seconds = 120.0
	$Session.evening_view.sky.apply(SkyDriver.look(120), -1, 120)
	for layer in $Session.find_children("*", "CanvasLayer", true, false):
		layer.visible = false
	var pine := nearest("pine", hero.position)
	stand_by(pine, Vector3(1, 0, 0.4))
	await frames(40)
	await work(pine)
	await get_tree().create_timer(3.5).timeout
	var rock := nearest("boulder", hero.position)
	stand_by(rock, Vector3(-0.3, 0, 1))
	await frames(30)
	await work(rock)
	await get_tree().create_timer(2.5).timeout
	get_tree().quit()
