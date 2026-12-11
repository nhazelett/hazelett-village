extends Node3D
## A21 check: the Mayor (standing) and Bramble (seated) mid-gesture.
## Run under xvfb; writes gestures-<who>.png sheets to HV_EVENING_CAPTURES.
const Human = preload("res://characters/meshy_humanoid.gd")
const NAMES := ["Talk","Nod","Wave","Laugh","Shrug","Point","Think","Proud"]
var out := OS.get_environment("HV_EVENING_CAPTURES")

func _ready() -> void:
	run.call_deferred()

func run() -> void:
	get_window().size = Vector2i(360,480)
	var env := WorldEnvironment.new(); env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color("#3b4a5a")
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color("#8a9ab0")
	env.environment.ambient_light_energy = .7
	add_child(env)
	var sun := DirectionalLight3D.new(); add_child(sun)
	sun.rotation_degrees = Vector3(-35,30,0); sun.light_color = Color("#ffd9a8")
	var cam := Camera3D.new(); add_child(cam); cam.fov = 32; cam.make_current()
	for who: String in ["mayor","clem"]:
		var body := Human.new(); add_child(body)
		body.setup("res://art/meshy/characters/%s.glb" % who, 1.8 if who == "mayor" else 1.75)
		body.rotation.y = .3
		cam.position = Vector3(0, 1.1, 4.2)
		cam.look_at(Vector3(0, 1.0, 0))
		var images := []
		for name: String in NAMES:
			body.play(&"Idle")
			body.gesture(StringName(name))
			var length: float = body.animation.get_animation(name).length
			var t := 0.0
			while t < length * .45:
				body._process(1.0/30.0); t += 1.0/30.0
			body.set_process(false)
			for i in 3:
				await RenderingServer.frame_post_draw
			images.append(get_viewport().get_texture().get_image())
			body.set_process(true)
			body._gesture = &""
			body.play(&"Idle")
			body._process(1.0)
		var sheet := Image.create(360*8, 480, false, images[0].get_format())
		for i in images.size():
			sheet.blit_rect(images[i], Rect2i(0,0,360,480), Vector2i(i*360, 0))
		sheet.save_png(out.path_join("gestures-%s.png" % who))
		body.queue_free()
		await get_tree().process_frame
	get_tree().quit()
