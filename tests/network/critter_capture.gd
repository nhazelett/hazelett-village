extends Node

const Data = preload("res://world/critter_data.gd")
const SkyDriver = preload("res://world/sky/sky_driver.gd")
const Movement = preload("res://world/movement.gd")
var output := OS.get_environment("HV_CRITTER_SHOTS")
var camera: Camera3D
var hero
@onready var herd = NetTransport.critters


func _ready() -> void:
	run.call_deferred()


func frames(count: int) -> void:
	for frame in count:
		await RenderingServer.frame_post_draw


func stage_player(at: Vector3, yaw := 0.0) -> void:
	var position := herd._ground(at)+Vector3.UP*Movement.HALF_HEIGHT
	NetTransport._motion[1].position = position
	NetTransport._motion[1].yaw = yaw
	hero.correct_pose(position,yaw)


func point_near(center: Vector3, offset: Vector3) -> Vector3:
	var point: Vector3 = herd._ground(center+offset)
	if herd._valid_place(point):
		return point
	for i in 16:
		for distance in [1.0,2.0,3.0,5.0,8.0]:
			var fix := Vector3.FORWARD.rotated(Vector3.UP,TAU*i/16.0)*float(distance)
			var alternate: Vector3 = herd._ground(point+fix)
			if herd._valid_place(alternate):
				return alternate
	return Vector3.INF


func check(ok: bool, reason: String) -> bool:
	if not ok:
		push_error(reason)
		get_tree().quit(1)
	return ok


func shot(name: String, eye: Vector3, look: Vector3, count := 9) -> bool:
	camera.position = eye
	camera.position.y = maxf(camera.position.y,herd._ground(eye).y+1.5)
	camera.look_at(look)
	await frames(count)
	var error := get_viewport().get_texture().get_image().save_png(output.path_join(name+".png"))
	print("CRITTER_SHOT ",name," saved=",error==OK)
	return check(error==OK,"Cannot save "+name)


func run() -> void:
	if not check(not output.is_empty(),"Set HV_CRITTER_SHOTS"):
		return
	get_window().size = Vector2i(1280,720)
	Preferences.save_card("Hazel",2)
	Preferences.set_option("testing_unlocked",false)
	$Session.get_node("%Transport").select(0)
	$Session._select_transport(0)
	$Session._host()
	await frames(20)
	if not check(NetTransport.state==NetTransport.State.HOST,"Host did not open"):
		return
	hero = NetTransport._bodies[1]
	NetTransport.gathering.play_seconds = 135.0
	$Session.evening_view.sky.apply(SkyDriver.look(135),-1,135)
	await frames(5)
	camera = Camera3D.new()
	add_child(camera)
	camera.fov = 49
	camera.make_current()
	for layer in $Session.find_children("*","CanvasLayer",true,false):
		layer.visible = false
	var center := point_near(Vector3(-135,0,124),Vector3.ZERO)
	if not check(center.is_finite(),"No meadow viewing point"):
		return
	stage_player(center+Vector3(0,0,15))
	var group := ["west-meadow-0","west-meadow-1","west-meadow-2","west-meadow-3"]
	var offsets := [Vector3(-3,0,-1),Vector3(0,0,-2),Vector3(2,0,2),Vector3(4,0,-1)]
	for index in group.size():
		var deer = herd.brains[group[index]]
		deer.position = point_near(center,offsets[index])
		deer.yaw = 0.8+index*0.7
		deer.enter("graze",herd._now,10.0)
		deer.next_tick = herd._now+5.0
	herd._publish()
	await frames(24)
	for id: String in group:
		if not check(herd.views[id].state=="graze","The deer left its grazing pose before capture"):
			return
		var animator: AnimationPlayer = herd.views[id]._animation
		if animator and animator.has_animation(&"Graze"):
			animator.play(&"Graze")
			animator.seek(animator.get_animation(&"Graze").length*.47,true)
	if not await shot("deer-grazing",center+Vector3(6.0,2.5,9.3),center+Vector3.UP*.68,5):
		return

	var hunt := point_near(Vector3(-153,0,79),Vector3.ZERO)
	var launch: Vector3
	var angle := 0.0
	var best_slope := INF
	for attempt in 16:
		var heading := TAU*attempt/16.0
		var dir := Vector3.FORWARD.rotated(Vector3.UP,heading)
		var test: Vector3 = herd._ground(hunt+dir*float(Data.rules.testing.boar_distance))
		var slope := absf(test.y-hunt.y)
		if slope < best_slope and herd._valid_place(test) and herd._clear_of_critters(test,"") and herd._valid_place(herd._ground(hunt+dir*5.0)):
			best_slope = slope
			angle = heading
			launch = test
	if not check(launch != Vector3.ZERO,"No clear boar spawn ten metres from the test player"):
		return
	stage_player(hunt,angle)
	var count: int = herd.brains.size()
	var key := InputEventKey.new()
	key.physical_keycode = KEY_F11
	key.pressed = true
	$Session._input(key)
	if not check(herd.brains.size()==count,"F11 is active before Testing is unlocked"):
		return
	Preferences.set_option("testing_unlocked",true)
	$Session._input(key)
	if not check(herd.brains.size()==count+1,"F11 did not spawn a boar in the wilds"):
		return
	var id := ""
	for name: String in herd.brains:
		if name.begins_with("test-"):
			id = name
	var boar = herd.brains[id]
	if not check(boar.position.distance_to(launch)<.1,"Test boar did not spawn ten metres ahead"):
		return
	var forward := Vector3.FORWARD.rotated(Vector3.UP,angle)
	var right := forward.cross(Vector3.UP)
	boar.target = 1
	boar.enter("chase",herd._now)
	herd._publish()
	var stage := hunt+forward*3.2
	await get_tree().create_timer(.72).timeout
	if not await shot("boar-charge",hunt-right*5.1+Vector3.UP*2.3-forward*1.7,stage+Vector3.UP*.7,8):
		return

	stage_player(boar.position-forward*2.9,angle)
	boar.next_tick = herd._now+8.0
	key.physical_keycode = KEY_F10
	$Session._input(key)
	if not check(is_equal_approx(boar.health,float(Data.rules.species.boar.health)-float(Data.rules.testing.damage)),"F10 did not hit the nearby test boar"):
		return
	var at: Vector3 = boar.position
	if not await shot("critter-health",at+right*3.4+Vector3.UP*1.8+forward*2.8,at+Vector3.UP*.62,10):
		return
	if not check(herd.views[id]._bar.visible,"Health bar did not appear after the hit"):
		return
	await get_tree().create_timer(float(Data.rules.presentation.bar_seconds)+.18).timeout
	if not check(not herd.views[id]._bar.visible,"Health bar did not fade"):
		return
	if not check(NetTransport.damage_critter(id,100,1,"heavy"),"Could not defeat the boar"):
		return
	await get_tree().create_timer(1.8).timeout
	if not check(herd.views[id].state=="dead","The corpse should still be visible"):
		return
	var loot: Array = NetTransport.registry.objects.values().filter(func(row): return row.kind=="critter_loot")
	if not check(not loot.is_empty(),"Loot missing"):
		return
	var bundle := Data.point(loot[0].pos)
	var center_loot := at.lerp(bundle,.45)
	if not await shot("boar-loot",center_loot+right*2.8+Vector3.UP*2.4+forward*2.5,center_loot+Vector3.UP*.2,11):
		return
	await get_tree().create_timer(herd._decay_seconds()-1.6).timeout
	if not check(not herd.views.has(id),"The corpse did not fade away"):
		return
	print("C5 captures passed. F11 gate, spawn, F10 hit, health bar, fall and loot.")
	$Session._quitting = true
	await $Session._leave()
	$Session.queue_free()
	await frames(6)
	await get_tree().create_timer(.35).timeout
	get_tree().quit()
