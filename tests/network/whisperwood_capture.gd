extends Node
## Choreograph the real foe views on a hillside so each tell can be captured.
const Brain = preload("res://world/critter_brain.gd")
const Data = preload("res://world/critter_data.gd")
const Movement = preload("res://world/movement.gd")
const SkyDriver = preload("res://world/sky/sky_driver.gd")

var output := OS.get_environment("HV_WHISPERWOOD_SHOTS")
var camera := Camera3D.new()
var hero
@onready var herd = NetTransport.critters

func _ready() -> void:
	run.call_deferred()

func frames(count: int) -> void:
	for frame in count:
		await RenderingServer.frame_post_draw

func check(ok: bool, reason: String) -> bool:
	if not ok:
		push_error(reason)
		get_tree().quit(1)
	return ok

func stage_hero(at: Vector3, yaw: float) -> void:
	var center: Vector3 = herd._ground(at)+Vector3.UP*Movement.HALF_HEIGHT
	NetTransport._motion[1].position = center
	NetTransport._motion[1].yaw = yaw
	hero.correct_pose(center,yaw)

func stage_foe(foe: Brain, at: Vector3, toward: Vector3, state: String) -> void:
	herd.tokens.release(foe.target,foe.id)
	foe._cancel_attack("")
	foe.position = herd._ground(at)
	foe.home = foe.position
	foe.target = 1
	var face := toward-foe.position
	foe.yaw = atan2(face.x,face.z)
	foe.enter(state,herd._now)
	foe.revision += 1
	foe.next_tick = INF

func compose(eye: Vector3, look: Vector3) -> void:
	camera.position = eye
	camera.position.y = maxf(camera.position.y,herd._ground(eye).y+0.65)
	camera.look_at(look)
	herd._publish()

func save(name: String) -> bool:
	await RenderingServer.frame_post_draw
	var result := get_viewport().get_texture().get_image().save_png(output.path_join(name+".png"))
	print("WHISPERWOOD_CAPTURE ",name," saved=",result==OK)
	return check(result==OK,"Could not save "+name)

func preview(foe: Brain, name: String, heavy: bool, impact: bool, at: Vector3) -> bool:
	foe.enter("chase",herd._now)
	if heavy:
		foe._next_attack = int(foe.profile.heavy_every)-1
	foe.tick(0.032,herd._now,{1:at},herd.tokens,herd._advance,NetTransport.apply_hit)
	if not check(foe.attack_phase=="windup","Expected a staged wind-up"):
		return false
	if impact:
		foe.phase_until = herd._now-float(foe.attack.active)*float(foe.attack.impact)
		foe.tick(0.032,foe.phase_until,{1:at},herd.tokens,herd._advance,NetTransport.apply_hit)
	else:
		var offset := float(foe.attack.windup)*0.81
		foe.phase_since -= offset
		foe.phase_until -= offset
	herd._publish()
	await frames(2)
	return await save(name)

func run() -> void:
	if not check(not output.is_empty(),"Set HV_WHISPERWOOD_SHOTS to the capture folder"):
		return
	get_window().size = Vector2i(1280,720)
	Preferences.save_card("Hazel",2)
	$Session.get_node("%Transport").select(0)
	$Session._select_transport(0)
	$Session._host()
	await frames(20)
	if not check(NetTransport.state==NetTransport.State.HOST,"Could not open local capture world"):
		return
	Preferences.set_option("testing_unlocked",true)
	Preferences.set_option("invulnerable",true)
	hero = NetTransport._bodies[1]
	NetTransport.gathering.play_seconds = 170.0
	$Session.evening_view.sky.apply(SkyDriver.look(170),-1,170)
	camera.fov = 48
	add_child(camera)
	camera.make_current()
	for layer in $Session.find_children("*","CanvasLayer",true,false):
		layer.hide()
	hero.get_node("Name").hide()

	stage_hero(Vector3(-135,0,134),0.0)
	var key := InputEventKey.new()
	key.physical_keycode = KEY_F11
	key.pressed = true
	$Session._input(key)
	$Session._input(key)
	stage_hero(Vector3(-153,0,89),0.0)
	$Session._input(key)
	$Session.get_node("HUD").hide()
	$Session.get_node("TestingNotice").hide()
	var pack: Array[Brain] = []
	var mossback: Brain
	for foe: Brain in herd.brains.values():
		foe.next_tick = INF
		if foe.species=="thornling":
			pack.append(foe)
		elif foe.species=="mossback":
			mossback = foe
		else:
			herd._remove_view(foe.id)
	if not check(pack.size()==3 and mossback!=null,"F11 did not spawn all practice foes"):
		return

	var center: Vector3 = herd._ground(Vector3(-138,0,123))
	stage_hero(center,0.0)
	var offsets := [Vector3(-3.1,0,-1.55),Vector3(1.0,0,-3.3),Vector3(3.4,0,1.0)]
	for i in pack.size():
		stage_foe(pack[i],center+offsets[i],center,"circle")
	compose(center+Vector3(-0.8,3.7,7.0),center+Vector3(0,0.62,-0.55))
	await frames(22)
	if not await save("thornling-circle"):
		return

	for i in [1,2]:
		stage_foe(pack[i],center+Vector3(-20-i*3,0,-15),center,"idle")
	var gold: Vector3 = herd._ground(center+Vector3(-1.2,0,-0.75))
	stage_foe(pack[0],gold,center,"chase")
	stage_hero(center,1.0)
	compose(center+Vector3(-2.9,1.83,3.2),gold.lerp(center,0.35)+Vector3.UP*0.7)
	await frames(22)
	if not await preview(pack[0],"gold-windup",false,false,center):
		return

	var red: Vector3 = herd._ground(center+Vector3(1.5,0,-0.9))
	stage_foe(pack[0],red,center,"chase")
	stage_hero(center,-1.1)
	compose(center+Vector3(2.1,1.78,3.4),red.lerp(center,0.3)+Vector3.UP*0.68)
	await frames(22)
	if not await preview(pack[0],"red-windup",true,false,center):
		return

	stage_foe(pack[0],center+Vector3(-25,0,15),center,"idle")
	var slam: Vector3 = herd._ground(Vector3(-153,0,79))
	var dodge: Vector3 = herd._ground(slam+Vector3(2.3,0,1.0))
	stage_hero(dodge,2.0)
	stage_foe(mossback,slam,dodge,"chase")
	compose(slam+Vector3(-3.45,2.9,5.65),slam+Vector3.UP*0.7)
	await frames(22)
	if not await preview(mossback,"mossback-slam",true,true,dodge):
		return
	print("PASS W1: four gameplay captures")
	$Session._quitting = true
	await $Session._leave()
	$Session.queue_free()
	await frames(6)
	await get_tree().create_timer(.35).timeout
	get_tree().quit()
