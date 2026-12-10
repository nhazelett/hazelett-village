extends Node
## Hearth pit stage shots: HV_EVENING_CAPTURES=<dir> xvfb-run godot --path game res://tests/network/hearth_capture.tscn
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
	add_child(village)
	var world: Node3D = village.get_node("World")
	world.show()
	village.get_node("Menu").hide()
	world.add_child(lens)
	add_child(driver)
	driver.setup(world.get_node("Lighting/Environment").environment,world.get_node("Lighting/LastLight"))
	var fire: Node3D = load("res://world/campfire.tscn").instantiate()
	fire.name = "hearth-01"
	world.add_child(fire)
	fire.add_to_group("hearth_director") # hold the level we set
	world.add_to_group("hearth_director")
	await get_tree().create_timer(2.0).timeout
	# A14: the whole fire area at each era.
	for level in [2,5,7,10,13,16,20]:
		fire.set_hearth_level(level)
		await get_tree().create_timer(2.0).timeout
		await shot("area-%02d-dusk" % level,SkyCycle.dusk_look(),Vector3(-6.5,4.2,8.5),Vector3(0,.4,-.5),60)
		await shot("area-%02d-night" % level,SkyCycle.night_look(0),Vector3(6.8,4.6,-1.2),Vector3(0,.5,.4),62)
	# A15: the Hearth Tree growing over the fire, seen from the road side.
	for level in [2,6,11,16,25]:
		fire.set_hearth_level(level)
		await get_tree().create_timer(2.0).timeout
		await shot("tree-%02d-dusk" % level,SkyCycle.dusk_look(),Vector3(7.5,2.6,-7.5),Vector3(-2,4.5,5),70)
		await shot("tree-%02d-night" % level,SkyCycle.night_look(0),Vector3(5.5,1.7,-6.5),Vector3(-2.5,3.8,7),68)
	if OS.get_environment("HV_HEARTH_AREA_ONLY") != "":
		get_tree().quit()
		return
	fire.hearth_level = -1
	for level in [1,2,6,16]:
		fire.set_hearth_level(level)
		await get_tree().create_timer(3.0).timeout
		await shot("hearth-%02d-dusk" % level,SkyCycle.dusk_look(),Vector3(-3.4,1.7,4.4),Vector3(0,.6,0),55)
		await shot("hearth-%02d-night" % level,SkyCycle.night_look(0),Vector3(3.6,1.4,3.6),Vector3(0,.7,0),55)
	print("HEARTH_CAPTURE done")
	get_tree().quit()
