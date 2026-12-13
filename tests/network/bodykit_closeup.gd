extends SceneTree
const KIT := "res://art/bodykit/human/"
func _initialize():
	call_deferred("go")
func go():
	var kit: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(KIT + "kit.json"))
	var world := Node3D.new(); root.add_child(world)
	var cam := Camera3D.new(); world.add_child(cam); cam.fov = 30; cam.position = Vector3(0.0, 1.1, 5.6)
	var env := Environment.new(); env.background_mode = Environment.BG_COLOR; env.background_color = Color("cfc9c0")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR; env.ambient_light_color = Color("fff6ea"); env.ambient_light_energy = .3
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC; cam.environment = env
	var sun := DirectionalLight3D.new(); world.add_child(sun); sun.rotation_degrees = Vector3(-35, 30, 0); sun.light_energy = .65; sun.shadow_enabled = true
	var fill := DirectionalLight3D.new(); world.add_child(fill); fill.rotation_degrees = Vector3(-15, -140, 0); fill.light_energy = .25
	var floor := MeshInstance3D.new(); floor.mesh = PlaneMesh.new(); floor.mesh.size = Vector2(20, 20)
	var fm := StandardMaterial3D.new(); fm.albedo_color = Color("8f887d"); floor.material_override = fm; world.add_child(floor)
	var moves: AnimationLibrary = load("res://characters/player_clips.res")
	var x := -1.9
	for id in ["m_large", "m_muscular", "f_large", "f_muscular"]:
		var b: Dictionary
		for e in kit.bodies: if e.id == id: b = e
		var a: Node3D = load(KIT + "body.glb").instantiate(); world.add_child(a); a.position.x = x; x += 1.3
		a.rotation_degrees.y = 25
		var m: MeshInstance3D = a.find_child("Body", true, false)
		m.set_blend_shape_value(m.find_blend_shape_by_name(b.shape), 1.0)
		preload("res://characters/bodykit_fit.gd").apply(a.find_child("GeneralSkeleton", true, false), m, kit)
		var skin := StandardMaterial3D.new(); skin.albedo_color = Color(.72,.50,.38) if id == "m_large" else Color(.50,.32,.22); skin.roughness = .6
		m.set_surface_override_material(0, skin)
		var cloth := StandardMaterial3D.new(); cloth.albedo_color = Color(.2,.19,.18); cloth.roughness = .9
		m.set_surface_override_material(3, cloth); m.set_surface_override_material(4, cloth if b.top else skin)
		var ap := AnimationPlayer.new(); a.add_child(ap); ap.root_node = NodePath(".."); ap.add_animation_library(&"move", moves)
		ap.play(&"move/Walk"); ap.seek(.3 * ap.current_animation_length, true); ap.pause()
	for aa in [Viewport.MSAA_DISABLED, Viewport.MSAA_4X]:
		root.msaa_3d = aa
		for k in 3: await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("user://bodykit_close_%d.png" % aa)
	quit()
