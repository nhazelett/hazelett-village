extends Node

const Woods = preload("res://world/whisperwood_view.gd")
const SkyDriver = preload("res://world/sky/sky_driver.gd")
const Movement = preload("res://world/movement.gd")
var camera := Camera3D.new()
var hero
var output := OS.get_environment("HV_WHISPERWOOD_PLACE_SHOTS")
@onready var herd = NetTransport.critters

func _ready() -> void:
	run.call_deferred()

func frames(count: int) -> void:
	for frame in count:
		await RenderingServer.frame_post_draw

func check(ok: bool, message: String) -> bool:
	if not ok:
		push_error(message)
		get_tree().quit(1)
	return ok

func stage(at: Vector3, yaw: float) -> Vector3:
	var feet: Vector3 = herd._ground(at)
	var center := feet+Vector3.UP*Movement.HALF_HEIGHT
	NetTransport._motion[1].position = center
	NetTransport._motion[1].yaw = yaw
	hero.correct_pose(center,yaw)
	var daylight := SkyDriver.look(130)
	var sky = $Session.evening_view.sky
	Woods.shade(daylight,feet,sky.clear_fog_begin)
	sky.apply(daylight,-1,130)
	return feet

func shot(name: String, from: Vector3, at: Vector3, fov := 53.0) -> bool:
	camera.fov = fov
	camera.position = from
	camera.position.y += herd._ground(from).y
	var look: Vector3 = herd._ground(at)+Vector3.UP*at.y
	camera.look_at(look)
	await frames(32)
	var error := get_viewport().get_texture().get_image().save_png(output.path_join(name+".png"))
	print("WHISPERWOOD_PLACE ",name," saved=",error==OK)
	return check(error==OK,"Could not capture "+name)

func run() -> void:
	if not check(not output.is_empty(),"Set HV_WHISPERWOOD_PLACE_SHOTS"):
		return
	get_window().size = Vector2i(1280,720)
	Preferences.save_card("Hazel",2)
	$Session.get_node("%Transport").select(0)
	$Session._select_transport(0)
	$Session._host()
	await frames(22)
	if not check(NetTransport.state==NetTransport.State.HOST,"Could not open capture world"):
		return
	hero = NetTransport._bodies[1]
	NetTransport.evening.data.town.welcomed = true
	NetTransport.evening.data.town.start = 0.0
	NetTransport.gathering.play_seconds = 130.0
	for body in herd.brains.values():
		body.next_tick = INF
	add_child(camera)
	camera.make_current()
	for layer in $Session.find_children("*","CanvasLayer",true,false):
		layer.hide()
	$Session.get_node("HUD").hide()

	stage(Vector3(-154.8,0,138.3),PI*0.5)
	if not await shot("whisperwood-entrance",Vector3(-148.8,3.0,140.2),Vector3(-162.9,1.8,140.5),50.0):
		return
	stage(Vector3(-199,0,156.5),PI*0.5)
	if not await shot("whisperwood-trail",Vector3(-192.4,3.7,163),Vector3(-216,1.3,154),55.0):
		return

	var center := stage(Vector3(-178.5,0,143.4),PI*0.5)
	var offsets := [Vector3(-5.5,0,-0.5),Vector3(-9.5,0,2.1),Vector3(-4.8,0,5.2)]
	for i in offsets.size():
		var foe = herd.brains.get("whisperwood-gate-%d"%i)
		if not check(foe!=null and herd._resident(foe),"The entrance pack did not spawn naturally"):
			return
		foe.position = herd._ground(center+offsets[i])
		foe.target = 1
		var face: Vector3 = center-foe.position
		foe.yaw = atan2(face.x,face.z)
		foe.enter("circle",herd._now)
		foe.revision += 1
	herd._publish()
	if not await shot("whisperwood-pack",Vector3(-172.8,2.3,146.5),Vector3(-183.5,1.0,145.5),48.0):
		return
	print("PASS W2: three rendered gameplay captures")
	$Session._quitting = true
	await $Session._leave()
	$Session.queue_free()
	await frames(6)
	await get_tree().create_timer(.35).timeout
	get_tree().quit()
