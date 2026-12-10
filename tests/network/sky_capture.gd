extends Node
## Sky look shots: HV_EVENING_CAPTURES=<dir> xvfb-run godot --path game res://tests/network/sky_capture.tscn
const SkyCycle = preload("res://world/sky/sky_driver.gd")
var out := OS.get_environment("HV_EVENING_CAPTURES")
var lens := Camera3D.new()
var driver := SkyCycle.new()
var clock := 0.0

func _ready() -> void:
	run.call_deferred()

func shot(id: String, look: Dictionary, eye: Vector3, target: Vector3, fov := 60.0) -> void:
	lens.position = eye
	lens.look_at(target)
	lens.fov = fov
	lens.make_current()
	driver.current = {}
	for i in 6:
		clock += .3
		driver.apply(look,-1,clock)
		await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out.path_join(id+".png"))

func run() -> void:
	get_window().size = Vector2i(1600,900)
	var village: Node = load("res://main.tscn").instantiate()
	village.get_node("Menu").hide()
	add_child(village)
	var world: Node3D = village.get_node("World")
	world.show()
	world.add_child(lens)
	add_child(driver)
	driver.setup(world.get_node("Lighting/Environment").environment,world.get_node("Lighting/LastLight"))
	await get_tree().create_timer(1.0).timeout
	var eye := Vector3(-6,2.2,9)
	var night := SkyCycle.night_look(0)
	var moon: Vector3 = night.moon_dir
	await shot("sky-dusk",SkyCycle.dusk_look(),eye,eye+Vector3(-.48,.25,-.88)*10)
	await shot("sky-night-moon",night,eye,eye+moon*10+Vector3.DOWN*2.5,70)
	await shot("sky-night-galaxy",night,eye,eye+Vector3(.35,.9,.3)*10,80)
	await shot("sky-night-planet",night,eye,eye+Vector3(.9,.1,.42)*10,70)
	await shot("sky-night-north",night,eye,eye+Vector3(0,.3,-1)*10,75)
	await shot("sky-morning",SkyCycle.look(25),eye,eye+Vector3(.48,.2,.88)*10,70)
	await shot("sky-noon",SkyCycle.look(SkyCycle.CYCLE*.25),eye,eye+Vector3(.6,.35,.5)*10,70)
	await shot("sky-sunset",SkyCycle.look(SkyCycle.CYCLE*.5-10),eye,eye+Vector3(-.48,.2,-.88)*10,70)
	await shot("sky-midnight",SkyCycle.look(SkyCycle.CYCLE*.75),eye,eye+Vector3(.4,.35,.6)*10,75)
	# A10: meadow ground and the wagon road (paths normally come from evening_view).
	var road := PackedVector2Array([Vector2(2.6,1.6)])
	var chain: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://world/data/chains/bramble.json"))
	for pair: Array in chain.track:
		road.append(Vector2(pair[0],pair[1]))
	load("res://world/ground.gd").set_paths(road)
	var day := SkyCycle.look(SkyCycle.CYCLE*.2)
	await shot("ground-road",day,Vector3(3,2.2,-1),Vector3(20,0,4),70)
	await shot("plants-close",day,Vector3(9,1.3,-9),Vector3(14,.2,-15),65)
	await shot("plants-far",day,Vector3(30,1.8,20),Vector3(45,0,35),70)
	await shot("ground-overview",day,Vector3(-10,14,-14),Vector3(8,0,6),60)
	await shot("ground-dusk",SkyCycle.dusk_look(),Vector3(-5,1.8,6),Vector3(6,0.5,-2),70)
	# A9: alive touches at the fire.
	var fire: Node3D = load("res://world/campfire.tscn").instantiate()
	world.add_child(fire)
	var life = load("res://world/sky/ambient_life.gd").new()
	world.add_child(life)
	life.update(Vector3.ZERO,1.0)
	await get_tree().create_timer(4.0).timeout
	await shot("alive-night-fire",night,Vector3(-3.2,1.6,4.2),Vector3(0,1.0,0),60)
	await shot("alive-night-fireflies",night,Vector3(-6,1.5,8),Vector3(4,1.2,-6),70)
	life.update(Vector3.ZERO,0.0)
	await get_tree().create_timer(5.0).timeout
	await shot("alive-day",SkyCycle.look(SkyCycle.CYCLE*.2),Vector3(-3.2,1.6,4.2),Vector3(2,1.6,-4),70)
	print("SKY_CAPTURE done")
	get_tree().quit()
