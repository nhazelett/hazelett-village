extends Node3D
## P1c fit check: renders the settler head in its rest pose (HV_BALD=1 hides the baked hair)
## with pieces from HV_WEAR = "path|ox,oy,oz|rx,ry,rz|scale;..." attached to Head.
## Four views to HV_OUT (default /tmp/wear/shots).
var lens := Camera3D.new()
func _ready() -> void:
	add_child(lens); lens.current = true; lens.fov = 30
	var sun := DirectionalLight3D.new(); add_child(sun); sun.rotation_degrees = Vector3(-35, 30, 0)
	var env := WorldEnvironment.new(); env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR; env.environment.background_color = Color(.62, .62, .62)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR; env.environment.ambient_light_color = Color.WHITE; env.environment.ambient_light_energy = .8
	add_child(env)
	run.call_deferred()
func run() -> void:
	var out := OS.get_environment("HV_OUT"); if out == "": out = "/tmp/wear/shots"
	DirAccess.make_dir_recursive_absolute(out)
	var body: Node3D = load("res://characters/settler.glb").instantiate()
	add_child(body)
	var sk: Skeleton3D = body.find_children("*", "Skeleton3D", true, false)[0]
	sk.reset_bone_poses()
	if OS.get_environment("HV_BALD") != "":
		for mi: MeshInstance3D in body.find_children("*", "MeshInstance3D", true, false):
			for s in mi.mesh.get_surface_count():
				if mi.mesh.surface_get_material(s) and mi.mesh.surface_get_material(s).resource_name == "Hair":
					var clear := StandardMaterial3D.new(); clear.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; clear.albedo_color = Color(0,0,0,0)
					mi.set_surface_override_material(s, clear)
	var att := BoneAttachment3D.new(); att.bone_name = "Head"; sk.add_child(att)
	var spec := OS.get_environment("HV_WEAR") # path|ox,oy,oz|rx,ry,rz|s ; ...
	for item in spec.split(";", false):
		var p := item.split("|")
		var node: Node3D = load(p[0]).instantiate() if p[0].begins_with("res://") else _gltf(p[0])
		var o := p[1].split_floats(","); var r := p[2].split_floats(","); var s := float(p[3])
		var holder := Node3D.new(); att.add_child(holder)
		holder.position = Vector3(o[0], o[1], o[2]); holder.rotation_degrees = Vector3(r[0], r[1], r[2]); holder.scale = Vector3.ONE * s
		holder.add_child(node)
	for i in 3: await RenderingServer.frame_post_draw
	var c := Vector3(0, 1.70, 0.0)
	var views := {"front": Vector3(0, 0.05, 1.3), "side": Vector3(1.3, 0.05, 0), "back3q": Vector3(-0.9, 0.35, -0.9), "front3q": Vector3(0.9, 0.2, 0.9)}
	for v in views:
		lens.global_position = c + views[v]; lens.look_at(c)
		await RenderingServer.frame_post_draw; await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("%s/%s.png" % [out, v])
	get_tree().quit()
func _gltf(path: String) -> Node3D:
	var doc := GLTFDocument.new(); var st := GLTFState.new()
	doc.append_from_file(path, st)
	return doc.generate_scene(st)
