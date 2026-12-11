extends Node
## Hearth fire close-ups: HV_EVENING_CAPTURES=<dir> xvfb-run godot --path game res://tests/network/fire_capture.tscn
const SkyCycle = preload("res://world/sky/sky_driver.gd")
var out := OS.get_environment("HV_EVENING_CAPTURES")
var lens := Camera3D.new()
var driver := SkyCycle.new()
var clock := 0.0

func _ready() -> void:
	run.call_deferred()

func shot(id: String, look: Dictionary, eye: Vector3, target: Vector3, fov := 50.0) -> void:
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
	var fire: Node3D = load("res://world/campfire.tscn").instantiate()
	fire.name = "hearth-01"
	world.add_child(fire)
	fire.add_to_group("hearth_director")
	if OS.get_environment("HV_FIRE_FRAMES") != "":
		# Motion check: consecutive frames named by time, for a short clip.
		get_window().size = Vector2i(1152,648)
		fire.set_hearth_level(int(OS.get_environment("HV_FIRE_FRAMES")))
		for i in 24:
			await RenderingServer.frame_post_draw
		lens.position = Vector3(1.9,1.25,2.0)
		lens.look_at(Vector3(0,1.0,0))
		lens.fov = 50
		lens.make_current()
		# Run with --write-movie <dir>/f.png --fixed-fps 24 for a steady clip.
		for i in 96:
			driver.apply(SkyCycle.night_look(0),-1,1.0)
			await RenderingServer.frame_post_draw
		get_tree().quit()
		return
	for level in [2,6]:
		fire.set_hearth_level(level)
		await get_tree().create_timer(2.5).timeout
		await shot("fire-%02d-day" % level,SkyCycle.look(SkyCycle.CYCLE*.25),Vector3(-2.6,1.6,3.4),Vector3(0,.8,0))
		await shot("fire-%02d-dusk" % level,SkyCycle.dusk_look(),Vector3(-2.6,1.6,3.4),Vector3(0,.8,0))
		await shot("fire-%02d-night" % level,SkyCycle.night_look(0),Vector3(2.8,1.3,2.9),Vector3(0,.8,0))
		await shot("fire-%02d-wide" % level,SkyCycle.night_look(0),Vector3(-6.5,3.2,7.5),Vector3(0,.6,0),60)
	print("FIRE_CAPTURE done")
	get_tree().quit()
