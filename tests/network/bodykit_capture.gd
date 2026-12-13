extends SceneTree
## Renders the eight body presets standing, then walking and swinging.
const KIT := "res://art/bodykit/human/"
var actors := []
func _initialize():
	call_deferred("go")
func go():
	var kit: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(KIT + "kit.json"))
	var world := Node3D.new(); root.add_child(world)
	root.msaa_3d = Viewport.MSAA_4X if OS.get_environment("HV_AA") != "0" else Viewport.MSAA_DISABLED
	var cam := Camera3D.new(); world.add_child(cam)
	cam.fov = 20; cam.position = Vector3(0, 0.95, 16.0)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR; env.background_color = Color("cfc9c0")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("fff6ea"); env.ambient_light_energy = .25
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	cam.environment = env
	var sun := DirectionalLight3D.new(); world.add_child(sun)
	sun.rotation_degrees = Vector3(-35, 30, 0); sun.light_energy = .55; sun.shadow_enabled = true
	var fill := DirectionalLight3D.new(); world.add_child(fill)
	fill.rotation_degrees = Vector3(-15, -140, 0); fill.light_energy = .2
	var floor := MeshInstance3D.new(); floor.mesh = PlaneMesh.new(); floor.mesh.size = Vector2(40, 40)
	var fm := StandardMaterial3D.new(); fm.albedo_color = Color("8f887d"); floor.material_override = fm
	world.add_child(floor)
	var moves: AnimationLibrary = load("res://characters/player_clips.res")
	var own: AnimationPlayer = load("res://characters/settler.glb").instantiate().find_child("AnimationPlayer", true, false)
	var basic: AnimationLibrary = own.get_animation_library(&"")
	var skins := [Color(.72,.50,.38), Color(.50,.32,.22), Color(.80,.60,.48), Color(.36,.23,.16)]
	var x := -6.3
	var i := 0
	for b in kit.bodies:
		var a: Node3D = load(KIT + "body.glb").instantiate()
		world.add_child(a)
		a.position.x = x
		x += 1.8 if i != 3 else 2.4
		a.scale = Vector3.ONE * float(b.scale)
		var m: MeshInstance3D = a.find_child("Body", true, false)
		m.set_blend_shape_value(m.find_blend_shape_by_name(b.shape), 1.0)
		preload("res://characters/bodykit_fit.gd").apply(a.find_child("GeneralSkeleton", true, false), m, kit)
		var skin := StandardMaterial3D.new(); skin.albedo_color = skins[i % 4]; skin.roughness = .62
		skin.subsurf_scatter_enabled = false
		m.set_surface_override_material(0, skin)
		if not b.top:
			m.set_surface_override_material(4, skin)
		var ap := AnimationPlayer.new(); a.add_child(ap); ap.root_node = NodePath("..")
		ap.add_animation_library(&"", basic.duplicate())
		ap.add_animation_library(&"move", moves)
		actors.append(ap)
		i += 1
	await shoot("stand", "Idle", [0.0])
	await shoot("walk", "move/Walk", [0.0, .25, .5])
	await shoot("hammer", "move/HammerSwing", [.3, .6, .9])
	await shoot("chop", "move/Chop", [.35, .7])
	for ap in actors: ap.get_parent().rotation_degrees.y = 90
	await shoot("side_stand", "Idle", [0.0])
	await shoot("side_jog", "move/Jog", [0.1, .35])
	quit()
func shoot(tag: String, clip: String, times: Array) -> void:
	for t in times:
		for ap in actors:
			ap.play(clip); ap.seek(float(t) * ap.current_animation_length, true); ap.pause()
		for k in 3:
			await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("user://bodykit_%s_%02d.png" % [tag, int(float(t) * 100)])
		print("SHOT ", tag, " ", t)
