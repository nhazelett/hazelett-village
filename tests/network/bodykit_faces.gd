extends SceneTree
## Head close-ups: the face presets for both sexes, then the three ages.
const KIT := "res://art/bodykit/human/"
func _initialize():
	call_deferred("go")
func go():
	var kit: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(KIT + "kit.json"))
	var world := Node3D.new(); root.add_child(world)
	var cam := Camera3D.new(); world.add_child(cam)
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL; cam.size = 1.25
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR; env.background_color = Color("4a4540")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("fff1e0"); env.ambient_light_energy = .35
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	cam.environment = env
	var key := DirectionalLight3D.new(); world.add_child(key)
	key.rotation_degrees = Vector3(-25, 35, 0); key.light_energy = .75
	var rim := DirectionalLight3D.new(); world.add_child(rim)
	rim.rotation_degrees = Vector3(-10, -150, 0); rim.light_energy = .5; rim.light_color = Color("cfe0ff")
	var skins := [Color(.80,.58,.45), Color(.55,.36,.25), Color(.88,.70,.58), Color(.40,.26,.18), Color(.70,.50,.36), Color(.62,.44,.32)]
	var irises := [Color(.25,.15,.07), Color(.18,.32,.45), Color(.28,.36,.18), Color(.12,.08,.05)]
	var rows := []
	for sex in ["male", "female"]:
		var row := []
		var i := 0
		for f in kit.faces:
			row.append({"sex": sex, "face": f.shape, "age": 0.0, "skin": skins[i], "iris": irises[i % 4]})
			i += 1
		rows.append(row)
	var ages := []
	for sex in ["male", "female"]:
		var i := 0
		for a in kit.ages:
			ages.append({"sex": sex, "face": kit.faces[i * 2].shape, "age": float(a.amount), "skin": skins[i + 2], "iris": irises[i]})
			i += 1
	rows.append(ages)
	var tile := 0
	for row in rows:
		for spec in row:
			var a: Node3D = load(KIT + "body.glb").instantiate()
			world.add_child(a)
			var m: MeshInstance3D = a.find_child("Body", true, false)
			var body := ("m_" if spec.sex == "male" else "f_") + "lean"
			m.set_blend_shape_value(m.find_blend_shape_by_name(body), 1.0)
			m.set_blend_shape_value(m.find_blend_shape_by_name(spec.face), 1.0)
			m.set_blend_shape_value(m.find_blend_shape_by_name(kit.age_shape[spec.sex]), spec.age)
			var skin := StandardMaterial3D.new(); skin.albedo_color = spec.skin; skin.roughness = .55
			skin.rim_enabled = true; skin.rim = .25; skin.rim_tint = .6
			m.set_surface_override_material(0, skin)
			var white := StandardMaterial3D.new(); white.albedo_color = Color(.9,.88,.85); white.roughness = .2
			m.set_surface_override_material(1, white)
			var iris := StandardMaterial3D.new(); iris.albedo_color = spec.iris; iris.roughness = .15
			m.set_surface_override_material(2, iris)
			var top := StandardMaterial3D.new(); top.albedo_color = Color(.18,.17,.16); top.roughness = .85
			m.set_surface_override_material(3, top)
			m.set_surface_override_material(4, top if spec.sex == "female" else skin)
			var sk: Skeleton3D = a.find_child("GeneralSkeleton", true, false)
			preload("res://characters/bodykit_fit.gd").apply(sk, m, kit)
			for k in 2: await process_frame
			var head: Vector3
			head = (sk.global_transform * sk.get_bone_global_pose(sk.find_bone("Head"))).origin
			for angle in [0, 35]:
				a.rotation_degrees.y = angle
				cam.position = head + Vector3(0, .11, 3)
				cam.size = .36
				for k in 2: await process_frame
				await RenderingServer.frame_post_draw
				root.get_texture().get_image().save_png("user://bodykit_face_%02d_%d.png" % [tile, angle])
			print("SHOT face ", tile, " ", spec.face, " ", spec.age)
			a.queue_free()
			tile += 1
	quit()
