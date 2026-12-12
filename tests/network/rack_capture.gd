extends Node3D
## Weapon rack still: HV_RACK=<dir> writes rack.png.

func _ready() -> void:
	run.call_deferred()

func run() -> void:
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color("a9c3d6")
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color("c8c2b4")
	add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-42, -60, 0)
	add_child(sun)
	add_child(preload("res://world/ground.gd").new())
	var rack := preload("res://world/gear_rack.gd").new()
	add_child(rack)
	var Gear = preload("res://world/gear.gd")
	var at: Vector3 = Gear.RACK
	at.y = preload("res://world/ground.gd").height_at(at.x, at.z)
	var camera := Camera3D.new()
	add_child(camera)
	camera.position = at + Vector3(-4.2, 1.9, 2.6)
	camera.look_at(at + Vector3.UP * 1.0)
	for frame in 8:
		await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(OS.get_environment("HV_RACK").path_join("rack.png"))
	get_tree().quit()
