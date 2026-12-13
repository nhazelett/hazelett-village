extends SceneTree
## Standalone Godot 4.6.1 inspection. Both meshes use the game's player clips.
const CLIPS = preload("res://characters/player_clips.res")
const MOTIONS := ["Walk", "Jog", "Sprint"]
const STEPS := 16
var camera: Camera3D
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var render := DisplayServer.get_name() != "headless"
	if render:
		_setup_camera()
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://proof"))
	var paths := DirAccess.get_files_at("res://models")
	var total := 0
	for file in paths:
		if file.ends_with(".glb"):
			total += 1
			await _inspect(file, render)
	if total == 0:
		_fail("No GLBs in models")
	print("Reviewed %d models. Errors %d" % [total, failures])
	quit(1 if failures else 0)


func _fail(message: String) -> void:
	failures += 1
	push_error(message)


func _inspect(file: String, render: bool) -> void:
	var scene := load("res://models/" + file) as PackedScene
	if not scene:
		_fail(file + " import failed")
		return
	var model := scene.instantiate() as Node3D
	root.add_child(model)
	var sk := model.get_node_or_null("%GeneralSkeleton") as Skeleton3D
	if sk == null:
		_fail(file + " BoneMap missing")
		model.free()
		return
	var views := model.find_children("*","MeshInstance3D",true,false)
	if views.size() != 1 or not views[0].skin:
		_fail(file + " expected one skinned mesh")
		model.free()
		return
	var mesh: MeshInstance3D = views[0]
	var bounds := mesh.global_transform * mesh.mesh.get_aabb()
	var scale_factor := 1.8 / bounds.size.y
	model.scale *= scale_factor
	model.position -= Vector3(bounds.get_center().x, bounds.position.y, bounds.get_center().z) * scale_factor
	var player := AnimationPlayer.new()
	model.add_child(player)
	player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	player.add_animation_library("", CLIPS)
	var joints := PackedInt32Array()
	for i in mesh.skin.get_bind_count():
		var bone := sk.find_bone(mesh.skin.get_bind_name(i))
		if bone < 0:
			_fail(file + " unresolved skin bind " + str(i))
			model.free()
			return
		joints.append(bone)
	for motion in MOTIONS:
		var clip := CLIPS.get_animation(motion)
		for track in clip.get_track_count():
			var path := clip.track_get_path(track)
			if path.get_subname_count() != 1 or sk.find_bone(path.get_subname(0)) < 0:
				_fail(file + " missing " + str(path))
				model.free()
				return
		player.play(motion)
		var peak := 0.0
		var worst := 0
		var origin := Vector3.ZERO
		var travel := 0.0
		for step in STEPS:
			player.seek(clip.length * step / STEPS, true)
			sk.force_update_all_bone_transforms()
			var foot := sk.get_bone_global_pose(sk.find_bone("LeftFoot")).origin
			if step == 0:
				origin = foot
			travel = maxf(travel, foot.distance_to(origin) * scale_factor)
			var extra := _leg_stretch(sk, mesh, joints) * scale_factor
			if not is_finite(extra):
				_fail(file + " invalid skinned position")
				model.free()
				return
			if extra > peak:
				peak = extra
				worst = step
		if travel < 0.05:
			_fail(file + " stationary foot during " + motion)
		print("%s %s | foot excursion %.3f m | largest lower edge extension %.1f mm at %d/%d" %
				[file, motion, travel, peak * 1000.0, worst, STEPS])
		if render:
			var steps := [0, 4, 8, 12, worst]
			for i in steps.size():
				player.seek(clip.length * steps[i] / STEPS, true)
				sk.force_update_all_bone_transforms()
				var stem := "res://proof/%s_%s_%d" % [file.get_basename(), motion, i]
				await _shot(stem + "_front", Vector3(0, 0.93, 0), 2.18, 0.0)
				await _shot(stem + "_feet", Vector3(0, 0.42, 0), 1.48, 1.35)
				if motion == "Walk" and i == 0:
					var head := sk.global_transform * sk.get_bone_global_pose(sk.find_bone("Head")).origin
					await _shot(stem + "_portrait", head + Vector3.DOWN * 0.12, 0.76, 0.0)
	model.free()


# Largest increase in length of a triangle edge below mid-thigh.
# A long spike flags a frame for inspection. It does not diagnose the cause.
func _leg_stretch(sk: Skeleton3D, view: MeshInstance3D, joints: PackedInt32Array) -> float:
	var palette: Array[Transform3D] = []
	for bind in joints.size():
		palette.append(sk.get_bone_global_pose(joints[bind]) * view.skin.get_bind_pose(bind))
	var bounds := view.mesh.get_aabb()
	var cutoff := bounds.position.y + 0.42 * bounds.size.y
	var peak := 0.0
	for surface in view.mesh.get_surface_count():
		var arrays := view.mesh.surface_get_arrays(surface)
		var rest: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
		var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		var stride := weights.size() / rest.size()
		var posed := PackedVector3Array()
		posed.resize(rest.size())
		for v in rest.size():
			if rest[v].y > cutoff:
				continue
			var p := Vector3.ZERO
			for j in stride:
				var k := v * stride + j
				if weights[k] > 0:
					p += (palette[bones[k]] * rest[v]) * weights[k]
			if not p.is_finite():
				return NAN
			posed[v] = p
		for k in indices.size():
			var a := indices[k]
			var b := indices[k - 2 if k % 3 == 2 else k + 1]
			if rest[a].y <= cutoff and rest[b].y <= cutoff:
				var extra := posed[a].distance_to(posed[b]) - rest[a].distance_to(rest[b])
				peak = maxf(peak, extra)
	return peak


func _setup_camera() -> void:
	camera = Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.environment = Environment.new()
	camera.environment.background_mode = Environment.BG_COLOR
	camera.environment.background_color = Color("#344453")
	camera.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	camera.environment.ambient_light_color = Color.WHITE
	camera.environment.ambient_light_energy = 0.65
	root.add_child(camera)
	var light := DirectionalLight3D.new()
	root.add_child(light)
	light.rotation_degrees = Vector3(-32, -30, 0)
	light.light_energy = 1.05


func _shot(path: String, target: Vector3, height: float, angle: float) -> void:
	camera.size = height
	camera.position = target + Vector3(sin(angle), 0, cos(angle)) * 4.0
	camera.look_at(target)
	await RenderingServer.frame_post_draw
	if root.get_texture().get_image().save_png(path + ".png") != OK:
		_fail(path + " could not save frame")
