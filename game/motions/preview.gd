extends SceneTree
## Run with godot --path game -s res://motions/preview.gd
## Append -- --verify for the headless validation pass.
const Bank = preload("res://motions/bank.gd")
const MODEL = preload("res://characters/settler.glb")
var model: Node3D
var player: AnimationPlayer
var rig: Skeleton3D
var clips: Array[String] = []
var pick := 0
var elapsed := 0.0
var frozen := false
var orbit := -1.1
var camera: Camera3D
var caption: Label
var testing := false
var ready := false


func _initialize() -> void:
	call_deferred("_setup")


func _setup() -> void:
	testing = "--verify" in OS.get_cmdline_user_args()
	model = MODEL.instantiate()
	root.add_child(model)
	player = model.get_node("AnimationPlayer")
	rig = model.get_node("Rig/GeneralSkeleton")
	player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	for group in Bank.GROUPS:
		if Bank.attach(player, group) != OK or Bank.attach(player, group) != OK:
			push_error("Could not install " + group)
			quit(1)
			return
		var prefix: String = "approved_" + group
		var lib := player.get_animation_library(prefix)
		for key in lib.get_animation_list():
			clips.append(prefix + "/" + key)
		print(group, " ", lib.get_animation_list().size())
	if testing:
		quit(_verify())
		return
	camera = Camera3D.new()
	root.add_child(camera)
	camera.current = true
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("263947")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color.WHITE
	env.ambient_light_energy = 0.64
	camera.environment = env
	var light := DirectionalLight3D.new()
	root.add_child(light)
	light.rotation_degrees = Vector3(-44, -32, 0)
	var layer := CanvasLayer.new()
	root.add_child(layer)
	caption = Label.new()
	layer.add_child(caption)
	caption.position = Vector2(18, 18)
	caption.add_theme_font_size_override("font_size", 20)
	root.window_input.connect(_on_input)
	ready = true
	_choose(clips.find("approved_stride/walk"))


func _verify() -> int:
	var samples := 0
	var tracks := 0
	for id in clips:
		var clip := player.get_animation(id)
		if clip == null or clip.length <= 0.0 or clip.get_track_count() != 65:
			printerr("Bad clip ", id)
			return 1
		for k in clip.get_track_count():
			var path := clip.track_get_path(k)
			if path.get_subname_count() != 1 or rig.find_bone(path.get_subname(0)) < 0:
				printerr("Missing bone ", path)
				return 1
			if model.get_node_or_null(NodePath(path.get_concatenated_names())) != rig:
				return 1
			tracks += 1
		player.play(id, 0.0)
		var moving := false
		var initial: Array[Vector3] = []
		for j in 31:
			player.seek(clip.length * j / 30.0, true)
			player.advance(0.0)
			for bone in rig.get_bone_count():
				var pose := rig.get_bone_global_pose(bone)
				if not pose.is_finite():
					printerr("Nonfinite pose ", id)
					return 1
				if j == 0:
					initial.append(pose.origin)
				elif pose.origin.distance_to(initial[bone]) > 0.0001:
					moving = true
			samples += 1
		if not moving:
			printerr("No movement ", id)
			return 1
	print("Checked ", clips.size(), " clips, ", tracks, " tracks, ", samples, " sampled poses.")
	return 0 if clips.size() == 92 else 1


func _choose(index: int) -> void:
	pick = posmod(index, clips.size())
	elapsed = 0.0
	player.play(clips[pick], 0.0)
	player.advance(0.0)
	caption.text = clips[pick].trim_prefix("approved_").replace("_", " ") + "\nLeft / right   Clip     A / D   Orbit     Space   Pause     Esc   Exit"


func _process(dt: float) -> bool:
	if not ready:
		return false
	if not frozen:
		elapsed += dt
		if elapsed >= player.get_animation(clips[pick]).length:
			_choose(pick)
		player.advance(dt)
	orbit += Input.get_axis("ui_up", "ui_down") * dt
	if Input.is_key_pressed(KEY_A):
		orbit -= dt
	if Input.is_key_pressed(KEY_D):
		orbit += dt
	var center := rig.to_global(rig.get_bone_global_pose(rig.find_bone("Hips")).origin)
	center.y = 0.7 * center.y + 0.34
	camera.position = center + Vector3(0, 0.45, 3.7).rotated(Vector3.UP, orbit)
	camera.look_at(center)
	return false


func _on_input(event: InputEvent) -> void:
	if ready and event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_LEFT: _choose(pick - 1)
			KEY_RIGHT: _choose(pick + 1)
			KEY_SPACE: frozen = not frozen
			KEY_ESCAPE: quit()
