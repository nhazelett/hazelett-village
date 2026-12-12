extends Node3D
## Red box look check (Nick, 2026-12-12): the small box turning and glowing on
## the grass beside a settler, at day and at dusk. Stills to HV_RED_BOX_SHOTS
## (default /tmp/red_box_shots).
const RedBox = preload("res://world/red_box.gd")
const Player = preload("res://world/player.tscn")
const Slots = preload("res://network/player_slots.gd")
var lens := Camera3D.new()
var sun := DirectionalLight3D.new()
var env := WorldEnvironment.new()

func _ready() -> void:
	add_child(lens)
	lens.current = true
	lens.fov = 45
	add_child(sun)
	sun.rotation_degrees = Vector3(-45, 35, 0)
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	add_child(env)
	var floor := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(40, 40)
	floor.mesh = plane
	var grass := StandardMaterial3D.new()
	grass.albedo_color = Color("#4d6b3a")
	floor.material_override = grass
	add_child(floor)
	run.call_deferred()

func _light(day: bool) -> void:
	env.environment.background_color = Color(.55, .62, .7) if day else Color("#1d2433")
	env.environment.ambient_light_color = Color.WHITE if day else Color("#6f7fa8")
	env.environment.ambient_light_energy = .7 if day else .25
	sun.light_energy = 1.0 if day else 0.08

func _shot(path: String, from: Vector3, at: Vector3) -> void:
	lens.global_position = at + from
	lens.look_at(at)
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(path)

func run() -> void:
	var out := OS.get_environment("HV_RED_BOX_SHOTS")
	if out == "":
		out = "/tmp/red_box_shots"
	DirAccess.make_dir_recursive_absolute(out)
	var body = Player.instantiate()
	body.configure({"slot": 1, "peer": 11, "display_name": "P", "color": Slots.color_for(1).to_html(false), "start": Vector3(-1.1, 0.95, 0.4), "yaw": -1.2})
	add_child(body)
	body.set_physics_process(false)
	var box := RedBox.new()
	add_child(box)
	for i in 6:
		await get_tree().process_frame
	for day: bool in [true, false]:
		_light(day)
		var tag := "day" if day else "dusk"
		for i in 3:
			box._place(0.9 * i)
			await _shot("%s/%s_%d.png" % [out, tag, i], Vector3(1.6, 1.0, 2.4), Vector3(-0.3, 0.6, 0))
		await _shot("%s/%s_close.png" % [out, tag], Vector3(0.55, 0.35, 0.8), Vector3(0, 0.35, 0))
	box.taken()
	await get_tree().create_timer(0.15).timeout
	await _shot("%s/taken.png" % out, Vector3(1.6, 1.0, 2.4), Vector3(-0.3, 0.6, 0))
	print("RED_BOX_CAPTURE done")
	get_tree().quit()
