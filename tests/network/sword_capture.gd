extends Node3D
## C4b check: the settler holds sword + shield and freezes on each beat of
## every sword move (two angles). Frames to HV_SWORD_SHOTS (default /tmp/sword).
const ComboPose = preload("res://world/combo_pose.gd")
const SwordPlay = preload("res://world/sword_play.gd")
const Player = preload("res://world/player.tscn")
const Slots = preload("res://network/player_slots.gd")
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

func run() -> void:
	var out := OS.get_environment("HV_SWORD_SHOTS")
	if out == "":
		out = "/tmp/sword"
	DirAccess.make_dir_recursive_absolute(out)
	var body = Player.instantiate()
	body.configure({"slot": 1, "peer": 11, "display_name": "P", "color": Slots.color_for(1).to_html(false), "start": Vector3(0, 0.95, 0), "yaw": 0.0})
	add_child(body)
	body.set_physics_process(false)
	for i in 4:
		await get_tree().process_frame
	var settler = body.get_node("Settler")
	var shape_name := OS.get_environment("HV_SWORD_BODY") # P1 lineup body, e.g. big_belly
	if shape_name != "":
		settler.set_shape(preload("res://characters/settler_body.gd").LINEUP[shape_name])
		await get_tree().process_frame
	settler.arm(999.0)
	var rules := SwordPlay.rules()
	var names: Array = rules.lights.duplicate()
	for key in rules.slots:
		if not names.has(rules.slots[key]):
			names.append(rules.slots[key])
	var model: Node3D = settler.get_node("Model")
	var item := SwordPlay.combo_for("Shield parry")
	for angle in [0,90,180,270]:
		var holder: Node3D = settler._shield.get_node("Shield")
		var test := int(angle/90)
		var degrees: float = [-90,-60,-35,0][test]
		holder.rotation_degrees = Vector3(degrees,180,0)
		holder.position = Vector3(0,.19,0)+holder.basis.z*.18
		item.beats[0].pose.l_elbow = [36,65,90,112][test]
		for side in [false,true]:
			settler.combo.hold(item,.06)
			var at := model.global_position + Vector3.UP*.99
			lens.global_position = at + (Vector3(-2.9,.26,0) if side else Vector3(0,.26,-2.9))
			lens.look_at(at)
			for frame in 3:
				await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png("%s/%s_%s.png" % [out,angle,side])
	print("SWORD_CAPTURE done")
	get_tree().quit()
