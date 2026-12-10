extends Node3D
## A20 check: each villager's painted expressions, lit like dusk, three-quarter
## view. Run under xvfb; writes face-<who>.png sheets to HV_EVENING_CAPTURES.
const Human = preload("res://characters/meshy_humanoid.gd")
const WHO := {"mayor":1.8,"bramble":1.65,"clem":1.75}
const SHOTS := ["", "blink", "talk_a", "talk_o", "happy", "surprised", "sad", "cross"]
var out := OS.get_environment("HV_EVENING_CAPTURES")

func _ready() -> void:
	run.call_deferred()

func run() -> void:
	get_window().size = Vector2i(400,400)
	var env := WorldEnvironment.new(); env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color("#3b4a5a")
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color("#8a9ab0")
	env.environment.ambient_light_energy = .7
	add_child(env)
	var sun := DirectionalLight3D.new(); add_child(sun)
	sun.rotation_degrees = Vector3(-35,30,0); sun.light_color = Color("#ffd9a8"); sun.light_energy = 1.1
	var cam := Camera3D.new(); add_child(cam); cam.fov = 22; cam.make_current()
	for who: String in WHO:
		var body := Human.new(); add_child(body)
		body.setup("res://art/meshy/characters/%s.glb" % who, WHO[who])
		body.rotation.y = float(OS.get_environment("HV_FACE_YAW")) if OS.has_environment("HV_FACE_YAW") else .35
		var sk := body.skeleton
		var head := (sk.global_transform * sk.get_bone_global_pose(sk.find_bone("Head"))).origin
		var face: Vector3 = head + Vector3(0,.06,0)
		cam.position = face + Vector3(0,.02,1.15)
		cam.look_at(face)
		var images := []
		for shot: String in SHOTS:
			if body.face == null:
				break
			var f = body.face
			f.set_process(false)
			var m: ShaderMaterial = f.material
			for p in ["mood","blink","mouth"]:
				m.set_shader_parameter(p, 0.0)
			if shot == "blink":
				m.set_shader_parameter("blink", 1.0)
			elif shot.begins_with("talk"):
				if f.textures.has(StringName(shot)):
					m.set_shader_parameter("mouth_tex", f.textures[StringName(shot)]); m.set_shader_parameter("mouth", 1.0)
			elif shot != "":
				if f.textures.has(StringName(shot)):
					m.set_shader_parameter("mood_tex", f.textures[StringName(shot)]); m.set_shader_parameter("mood", 1.0)
			for i in 4:
				await RenderingServer.frame_post_draw
			images.append(get_viewport().get_texture().get_image())
		if not images.is_empty():
			var sheet := Image.create(400*4, 400*2, false, images[0].get_format())
			for i in images.size():
				sheet.blit_rect(images[i], Rect2i(0,0,400,400), Vector2i((i%4)*400, (i/4)*400))
			sheet.save_png(out.path_join("face-%s.png" % who))
		print(who, " face=", body.face != null)
		body.queue_free()
		await get_tree().process_frame
	get_tree().quit()
