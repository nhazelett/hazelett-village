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
	# Catch a streamed plant obstructing the path beyond its first bend.
	var forest = $Session.get_node("World/Forest")
	for entries: Array in forest.scatter_cells.values():
		for entry: Dictionary in entries:
			var at_plant: Vector3 = entry.pose.origin
			if entry.outer and at_plant.distance_squared_to(camera.position)<2500.0:
				if not check(not Woods.Ground.on_path(at_plant.x,at_plant.z,forest.trail,Woods.Areas.woods.path_width),"Plant on trail at %s"%at_plant):
					return false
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

	stage(Vector3(-244.6,0,40.2),0.0)
	if not await shot("whisperwood-entrance",Vector3(-243.7,2.2,46.2),Vector3(-244.5,1.55,32.1),50.0):
		return
	stage(Vector3(-252,0,-1.5),0.6)
	if not await shot("whisperwood-trail",Vector3(-249.5,2.8,4.5),Vector3(-260,1.25,-12),55.0):
		return

	var center := stage(Vector3(-244,0,19),0.0)
	var offsets := [Vector3(0.5,0,-5.5),Vector3(-1.8,0,-9.5),Vector3(2.0,0,-4.8)]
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
	if not await shot("whisperwood-pack",Vector3(-243.2,2.3,24.5),Vector3(-244.5,1.0,14),48.0):
		return
	# Hold two real wind-ups for the camera, using the normal replicated attack
	# data and materials. No screenshot-only lighting or colour overrides.
	for i in [0,2]:
		var foe = herd.brains["whisperwood-gate-%d"%i]
		foe.attack_id = "thornling_lunge" if i==0 else "thornling_spin"
		foe.attack = preload("res://world/critter_data.gd").rules.attacks[foe.attack_id].duplicate()
		foe.enter("attack",herd._now)
		foe._phase("windup",herd._now-6.0,8.0)
		foe.one_shot("Attack" if foe.attack.parry else "AttackHeavy")
	herd._publish()
	if not await shot("whisperwood-warnings",Vector3(-243.2,2.3,24.5),Vector3(-244.5,1.0,14),48.0):
		return
	for i in [0,2]:
		var view = herd.views["whisperwood-gate-%d"%i]
		if not check(view.telegraph_kind==("gold" if i==0 else "red"),"Missing warning in the woods"):
			return
	print("PASS W2: four rendered gameplay captures, gold and red warnings")
	$Session._quitting = true
	await $Session._leave()
	$Session.queue_free()
	await frames(6)
	await get_tree().create_timer(.35).timeout
	get_tree().quit()
