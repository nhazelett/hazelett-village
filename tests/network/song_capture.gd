extends Node3D
## godot --path game --resolution 1280x720 res://tests/network/song_capture.tscn -- <out_dir>
## Mix both stems from START at 30 fps when encoding the review clip.
const Musician = preload("res://world/evening/musician.gd")
const Band = preload("res://world/evening/camp_band.gd")
const START := 31.0
const FPS := 30
const SECONDS := 15

func _ready() -> void:
	var folder := OS.get_cmdline_user_args()[0]
	DirAccess.make_dir_recursive_absolute(folder)
	var band := Band.new()
	add_child(band)
	var positions := {"bramble": Vector3(-1.65, 0, 0), "clem": Vector3.ZERO}
	band.setup(positions)
	var musicians: Array[Musician] = []
	for id in positions:
		var actor := Musician.new()
		add_child(actor)
		actor.position = positions[id]
		actor.bench = Musician.Props.kit(self, "bench", actor.position)
		actor.setup(id)
		actor.set_process(false)
		actor.model.set_process(false)
		musicians.append(actor)
	var log_seat := Musician.Human.Model.fit_width(preload("res://art/meshy/decor/log_bench.glb"), 1.6)
	add_child(log_seat)
	log_seat.position.x = 1.65
	var mayor := Musician.Human.new()
	add_child(mayor)
	mayor.position = log_seat.position
	mayor.setup("res://art/meshy/characters/mayor.glb", 1.8)
	mayor.play(&"Sit")
	var edge := Musician.Human.seat_edge(log_seat)
	mayor.seat_y = edge.y
	mayor.seat_depth = edge.z
	mayor.set_process(false)
	var lens := Camera3D.new()
	add_child(lens)
	lens.fov = 35
	var key := DirectionalLight3D.new()
	add_child(key)
	key.rotation_degrees = Vector3(-36, -40, 0)
	key.light_color = Color("#ffefd5")
	key.light_energy = .43
	key.shadow_enabled = true
	key.directional_shadow_max_distance = 5
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("#283644")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color.WHITE
	env.ambient_light_energy = .56
	get_world_3d().environment = env
	for frame in range(-FPS, FPS * SECONDS):
		var seconds := frame / float(FPS)
		band.update({"bright_fire": 0, "duet_at": 0}, START + seconds)
		band.sync_dancers(false)
		mayor._process(1.0 / FPS)
		for actor in musicians:
			actor.follow_band(band)
			actor._process(1.0 / FPS)
			actor.model._process(1.0 / FPS)
		if frame < 0:
			continue
		var close := smoothstep(1.8, 3.6, seconds) * (1.0 - smoothstep(12, 13.7, seconds))
		var focus := Vector3(0, .75, .24).lerp(Vector3(0, .93, .27), close)
		lens.position = focus + Vector3(-.2, .15, 4.75 - 3.25 * close)
		lens.look_at(focus)
		await RenderingServer.frame_post_draw
		var error := get_viewport().get_texture().get_image().save_png(folder.path_join("%04d.png" % frame))
		if error != OK:
			push_error(error_string(error))
			get_tree().quit(1)
			return
	print("Rendered %d duet frames from %.2f s" % [FPS * SECONDS, START])
	get_tree().quit()
