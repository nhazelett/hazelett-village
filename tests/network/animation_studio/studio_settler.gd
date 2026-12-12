extends Node3D
## Load a reviewed external rig without importing private files into res://.
const NAMES := {"Idle-loop":"Stand", "Walk-loop":"Walk", "Run-loop":"Run", "Jump":"Jump", "Fall-loop":"Fall"}
var skeleton: Skeleton3D
var guard = null
var player: AnimationPlayer
var names := {}
var source := ""
var profile := {}
const MIX := "Gait changes"
const PHASES := ["Stand","Walk","Run","Walk","Stand"]


func setup(path: String) -> bool:
	source = path.get_file()
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	if doc.append_from_file(path, state) != OK:
		return false
	var raw: Dictionary = state.json.get("asset",{}).get("extras",{})
	for key in ["walkMps","runMps","sourceHeightM","heightScale"]:
		if typeof(raw.get(key)) in [TYPE_INT,TYPE_FLOAT] and float(raw[key]) > 0:
			profile[key] = float(raw[key])
	var model := doc.generate_scene(state, 30.0, false, false) as Node3D
	if not model:
		return false
	add_child(model)
	var rigs := model.find_children("*", "Skeleton3D", true, false)
	var mixers := model.find_children("*", "AnimationPlayer", true, false)
	if rigs.size() != 1 or mixers.size() != 1:
		return false
	skeleton = rigs.front()
	player = mixers.front()
	player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	for key in NAMES:
		if player.has_animation(key):
			names[NAMES[key]] = key
	for key in player.get_animation_list():
		if key != "RESET" and not NAMES.has(key):
			names[str(key)] = key
	for view: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		if not view.mesh or view.mesh.get_surface_count() == 0:
			continue
		var mat := view.get_active_material(0) as BaseMaterial3D
		if not mat:
			continue
		for slot in ["albedo_texture","normal_texture","roughness_texture"]:
			var tex := mat.get(slot) as Texture2D
			if not tex:
				continue
			var pixels := tex.get_image()
			if pixels and not pixels.has_mipmaps() and pixels.generate_mipmaps(slot == "normal_texture") == OK:
				var filtered := ImageTexture.create_from_image(pixels)
				if mat.metallic_texture == tex:
					mat.metallic_texture = filtered
				mat.set(slot, filtered)
		mat.normal_scale = .43
		mat.metallic_specular = .28
		mat.albedo_color = Color("#d5bcae")
		mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return not names.is_empty()


func clips() -> Array[String]:
	var keys: Array[String] = []
	keys.assign(names.keys())
	if names.has_all(["Stand","Walk","Run"]) and not names.has(MIX): keys.append(MIX)
	return keys


func duration(clip: String) -> float:
	if clip==MIX: return 8.
	return maxf(.01, player.get_animation(names[clip]).length)


func seek(clip: String, t: float) -> void:
	if clip == MIX and not names.has(MIX):
		_transition(t)
		return
	if player.assigned_animation != names[clip]:
		player.play(names[clip], 0.0)
	player.seek(t, true)


func grip() -> Dictionary:
	return {}

# A deterministic review exercise. Blend the same pair of skeletal poses
# when stepping back one frame as when playing forward in real time.
func _transition(t: float) -> void:
	var index := clampi(int((t+1.)/2.),0,4)
	var start := maxf(index*2.-1.,0.)
	var age := t-start
	var clip: String = PHASES[index]
	if index==0 or age>=.24:
		seek(clip,fposmod(age,duration(clip)))
		return
	var from: String = PHASES[index-1]
	seek(from,fposmod(age+(1. if index==1 else 2.),duration(from)))
	var poses: Array[Transform3D] = []
	for i in skeleton.get_bone_count():
		poses.append(skeleton.get_bone_pose(i))
	seek(clip,age)
	var weight := smoothstep(0.,.24,age)
	for i in poses.size():
		skeleton.set_bone_pose(i,poses[i].interpolate_with(skeleton.get_bone_pose(i),weight))
