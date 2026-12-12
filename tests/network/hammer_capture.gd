extends Node3D
## Hammer check (Nick, 2026-12-12): the settler swings the two-handed hammer.
## Stills of every swing at its key moments from the front-left and the side,
## to HV_HAMMER_SHOTS (default /tmp/hammer). HV_HAMMER_TIERS=1 instead shows
## every hammer tier mid-swing; HV_SWORD_BODY picks a P1 lineup body.
const SwordPlay = preload("res://world/sword_play.gd")
const Player = preload("res://world/player.tscn")
const Slots = preload("res://network/player_slots.gd")
const Feel = preload("res://world/feel.gd")
var lens := Camera3D.new()

func _ready() -> void:
	add_child(lens)
	lens.current = true
	lens.fov = 45
	var sun := DirectionalLight3D.new()
	add_child(sun)
	sun.rotation_degrees = Vector3(-45, 35, 0)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(.55, .62, .7)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color.WHITE
	env.environment.ambient_light_energy = .7
	add_child(env)
	var floor := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(40, 40)
	floor.mesh = plane
	add_child(floor)
	run.call_deferred()

func _shot(path: String, from: Vector3, at: Vector3) -> void:
	lens.global_position = at + from
	lens.look_at(at)
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(path)

func run() -> void:
	var out := OS.get_environment("HV_HAMMER_SHOTS")
	if out == "":
		out = "/tmp/hammer"
	DirAccess.make_dir_recursive_absolute(out)
	var body = Player.instantiate()
	body.configure({"slot": 1, "peer": 11, "display_name": "P", "color": Slots.color_for(1).to_html(false), "start": Vector3(0, 0.95, 0), "yaw": 0.0})
	add_child(body)
	body.set_physics_process(false)
	for i in 4:
		await get_tree().process_frame
	var settler = body.get_node("Settler")
	var shape_name := OS.get_environment("HV_SWORD_BODY")
	if shape_name != "":
		settler.set_shape(preload("res://characters/settler_body.gd").LINEUP[shape_name])
		await get_tree().process_frame
	var at := Vector3(0, 1.0, 0)
	var swings := ["hammer_sweep", "hammer_backhand", "hammer_overhead", "hammer_slam", "hammer_uppercut", "hammer_brace"]
	if OS.get_environment("HV_HAMMER_TIERS") != "":
		var tiers: Array = JSON.parse_string(FileAccess.get_file_as_string("res://world/data/hammers.json")).tiers
		for tier: Dictionary in tiers:
			var spec: Dictionary = Feel.get_value("tools", "hammer")
			spec.model = tier.model
			spec.length = tier.length
			settler.swing._shown = ""
			settler.play_weapon_swing("hammer_overhead", 1.0)
			await get_tree().process_frame
			settler.swing.freeze(999.0)
			settler.swing.time = 0.42
			for i in 3:
				await get_tree().process_frame
			await _shot("%s/tier_%03d.png" % [out, int(tier.level)], Vector3(-2.6, 0.3, -2.0), at + Vector3(0, 0.3, 0))
		print("HAMMER_CAPTURE tiers done")
		get_tree().quit()
		return
	for name: String in swings:
		var spec: Dictionary = Feel.get_value("swings", name)
		var moments := []
		for key: Dictionary in spec.keys:
			moments.append(float(key.t))
		settler.play_weapon_swing(name, 1.0, 0.0)
		await get_tree().process_frame
		settler.swing.freeze(999.0)
		for index in moments.size():
			settler.swing.time = clampf(moments[index], 0.0, 0.999)
			for i in 3:
				await get_tree().process_frame
			await _shot("%s/%s_%d_a.png" % [out, name, index], Vector3(-2.4, 0.5, -2.4), at)
			await _shot("%s/%s_%d_b.png" % [out, name, index], Vector3(-3.3, 0.3, 0.0), at)
		settler.swing.stop()
		settler.swing._freeze = 0.0
		for i in 20:
			await get_tree().process_frame
	print("HAMMER_CAPTURE done")
	get_tree().quit()
