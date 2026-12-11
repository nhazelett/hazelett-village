extends Node3D
## C4 Combo Studio check: the settler holds each beat of every shipped combo,
## then plays the spinning leap. Frames to HV_COMBO_SHOTS (default /tmp/combo).
const ComboPose = preload("res://world/combo_pose.gd")
const Player = preload("res://world/player.tscn")
const Slots = preload("res://network/player_slots.gd")
var lens := Camera3D.new()

func _ready() -> void:
	add_child(lens)
	lens.current = true
	lens.fov = 50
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
	plane.size = Vector2(30, 30)
	floor.mesh = plane
	add_child(floor)
	run.call_deferred()

func run() -> void:
	print("combo capture start")
	var out := OS.get_environment("HV_COMBO_SHOTS")
	if out == "":
		out = "/tmp/combo"
	DirAccess.make_dir_recursive_absolute(out)
	var body = Player.instantiate()
	body.configure({"slot": 1, "peer": 11, "display_name": "P", "color": Slots.color_for(1).to_html(false), "start": Vector3(0, 0.95, 0), "yaw": 0.0})
	add_child(body)
	body.set_physics_process(false)
	for i in 4:
		await get_tree().process_frame
	print("body ready")
	var settler = body.get_node("Settler")
	var n := 0
	if OS.get_environment("HV_COMBO_DIAG") != "":
		for pose in [{}, {"r_reach": 90.0}, {"r_lift": 90.0}, {"r_reach": 90.0, "r_elbow": 90.0}, {"twist": 45.0}, {"r_reach": 170.0}]:
			settler.combo.hold(ComboPose.tidy({"name": "d", "beats": [{"at": 0.2, "pose": pose}]}), 0.2)
			lens.global_position = body.global_position + Vector3(1.6, 0.6, 3.2)
			lens.look_at(body.global_position + Vector3(0, 0.4, 0))
			for f in 3:
				await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png("%s/diag_%d.png" % [out, n])
			n += 1
		get_tree().quit()
		return
	for item in ComboPose.load_all():
		for b in item.beats:
			settler.combo.hold(item, float(b.at))
			for f in 2:
				await RenderingServer.frame_post_draw
			var at: Vector3 = settler.get_node("Model/Rig/GeneralSkeleton").global_transform * settler.get_node("Model/Rig/GeneralSkeleton").get_bone_global_pose(1).origin
			lens.global_position = at + Vector3(2.0, 0.5, 2.2)
			lens.look_at(at)
			await RenderingServer.frame_post_draw
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png("%s/beat_%02d.png" % [out, n])
			n += 1
	var leap: Dictionary = ComboPose.load_all()[1]
	settler.combo.play(leap, 0.5)
	var model: Node3D = settler.get_node("Model")
	for f in 60:
		await RenderingServer.frame_post_draw
		var mid := model.global_position + Vector3(0, 1.0, 0)
		lens.global_position = Vector3(mid.x + 4.5, 1.9, mid.z + 1.5)
		lens.look_at(mid)
		get_viewport().get_texture().get_image().save_png("%s/leap_%03d.png" % [out, f])
	get_tree().quit()
