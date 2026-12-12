extends Node3D
## godot --path game --resolution 1280x720 res://tests/network/banjo_orbit.tscn -- <out_dir>
## ffmpeg -framerate 30 -i %04d.png -c:v libx264 -crf 17 -pix_fmt yuv420p orbit.mp4
const Musician = preload("res://world/evening/musician.gd")
const FPS := 30
const FRAMES := FPS * 16

func _ready() -> void:
	var folder := OS.get_cmdline_user_args()[0]
	DirAccess.make_dir_recursive_absolute(folder)
	var actor := Musician.new()
	add_child(actor)
	actor.bench = Musician.Props.kit(self, "bench", Vector3.ZERO)
	actor.setup("bramble")
	actor.playing = true
	# Step the same clip and pose callbacks as the game, independent of render speed.
	actor.set_process(false)
	actor.model.set_process(false)
	for i in FPS:
		actor._process(1.0 / FPS)
		actor.model._process(1.0 / FPS)
	var lens := Camera3D.new()
	add_child(lens)
	lens.fov = 36
	var key := DirectionalLight3D.new()
	add_child(key)
	key.rotation_degrees = Vector3(-42, -36, 0)
	key.light_energy = .65
	key.shadow_enabled = true
	key.directional_shadow_max_distance = 4.0
	var fill := DirectionalLight3D.new()
	add_child(fill)
	fill.rotation_degrees = Vector3(-28, 138, 0)
	fill.light_energy = .34
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("#435466")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color.WHITE
	env.ambient_light_energy = .74
	get_world_3d().environment = env
	for i in FRAMES:
		actor._process(1.0 / FPS)
		actor.model._process(1.0 / FPS)
		# His right is -X. Pass it at arm height, then look down over that shoulder.
		var seconds := i / float(FPS)
		var angle := deg_to_rad(remap(seconds, 0, 5, 0, 90))
		if seconds >= 5:
			angle = deg_to_rad(remap(seconds, 5, 8, 90, 126))
		if seconds >= 8:
			angle = deg_to_rad(remap(seconds, 8, 16, 126, 360))
		var side := smoothstep(1, 4, seconds) * (1.0 - smoothstep(8, 10, seconds))
		var high := smoothstep(5, 7.2, seconds) * (1.0 - smoothstep(8, 10, seconds))
		var close := smoothstep(14, 15.6, seconds)
		var elevation := deg_to_rad(4 + 57 * high)
		var focus := Vector3(-.04, .79, .29).lerp(Vector3(-.17, .82, .39), side)
		focus = focus.lerp(Vector3(0, .8, .39), close)
		var radius := 1.98 - .71 * side - .15 * high - .97 * close
		lens.position = focus + Vector3(-sin(angle) * cos(elevation), sin(elevation), cos(angle) * cos(elevation)) * radius
		lens.look_at(focus)
		await RenderingServer.frame_post_draw
		var error := get_viewport().get_texture().get_image().save_png(folder.path_join("%04d.png" % i))
		if error != OK:
			push_error(error_string(error))
			get_tree().quit(1)
			return
	print("Saved %d orbit frames" % FRAMES)
	get_tree().quit()
