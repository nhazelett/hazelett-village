extends Node3D
## A single skinned stag. Both a visitor and a remembered encounter can
## jump straight to any moment without playing through earlier poses.
const MODEL := "res://art/meshy/animals/stag.glb"
const Coat = preload("res://wonders/stag_coat.gdshader")
const Halo = preload("res://wonders/stag_halo.gdshader")
const SPEED := 0.85
const STRIDE := 1.2
const SIZE := 1.22
# Share the bow across the neck, easing back at the poll to keep the muzzle
# out in front. The grazing clip would fold the front legs as well.
const BEND := {
	&"neck_01": Vector3(0.37, 0.145, 0.0), # Turn back from the idle glance.
	&"neck_02": Vector3(0.33, 0.0, 0.0),
	&"neck1": Vector3(0.23, 0.0, 0.0),
	&"neck_04": Vector3(-0.14, 0.0, 0.0),
	&"head": Vector3(-0.01, 0.0, 0.0)
}

var _rig: Skeleton3D
var _idle: Animation
var _alert: Animation
var _walk: Animation
var _bones := PackedInt32Array()
var _angles := PackedVector3Array()
var _head: int
var _coat := ShaderMaterial.new()
var _light := ShaderMaterial.new()
var _halo := MultiMeshInstance3D.new()


func _ready() -> void:
	var stag := (load(MODEL) as PackedScene).instantiate() as Node3D
	stag.rotation.y = PI
	stag.scale = Vector3.ONE * SIZE
	add_child(stag)
	var player := stag.get_node("AnimationPlayer") as AnimationPlayer
	player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	_idle = player.get_animation(&"Idle")
	_walk = player.get_animation(&"Walk")
	_alert = player.get_animation(&"Alert")
	_rig = stag.find_child("Skeleton3D") as Skeleton3D
	_head = _rig.find_bone(&"head")
	# All three clips share the same tracks, starting with the root position.
	for i in _idle.get_track_count():
		var bone := _idle.track_get_path(i).get_subname(0)
		_bones.append(_rig.find_bone(bone))
		_angles.append(BEND.get(bone, Vector3.ZERO))
	_dress(_rig.get_node("geometry_0") as MeshInstance3D)
	_antler_light(stag)
	pose("idle", 0.0, 0.0, 1.0)


func _dress(body: MeshInstance3D) -> void:
	# Encode the bind pose in vertex colors on a private surface. The pattern
	# stays fixed in the fur through every step, including during the fade.
	var original := body.get_active_material(0) as BaseMaterial3D
	var arrays := body.mesh.surface_get_arrays(0)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var colors := PackedColorArray()
	colors.resize(points.size())
	for i in points.size():
		var p := points[i]
		colors[i] = Color(p.x * 0.5 + 0.5, p.y / 2.2, p.z * 0.5 + 0.5)
	arrays[Mesh.ARRAY_COLOR] = colors
	var surface := ArrayMesh.new()
	surface.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	body.mesh = surface
	_coat.shader = Coat
	_coat.set_shader_parameter("skin", original.albedo_texture)
	body.material_override = _coat
	body.extra_cull_margin = 1.0


func _antler_light(stag: Node3D) -> void:
	# Soft pools along each branch, visible even with bloom switched off.
	var lights := MultiMesh.new()
	lights.transform_format = MultiMesh.TRANSFORM_3D
	lights.mesh = QuadMesh.new()
	var branch := [
		Vector3(0.13, 1.64, 0.61), Vector3(0.21, 1.78, 0.78),
		Vector3(0.34, 1.73, 0.48), Vector3(0.37, 1.79, 0.70),
		Vector3(0.50, 1.88, 0.35), Vector3(0.56, 1.98, 0.16),
		Vector3(0.64, 2.03, 0.32), Vector3(0.42, 2.12, 0.27)
	]
	lights.instance_count = branch.size() * 2
	var head := stag.to_local(_rig.to_global(_rig.get_bone_global_rest(_head).origin))
	for i in branch.size():
		for side in 2:
			var p: Vector3 = branch[i]
			p.x *= -1 if side == 0 else 1
			lights.set_instance_transform(2 * i + side, Transform3D(Basis.IDENTITY, p - head))
	_light.shader = Halo
	_halo.material_override = _light
	_halo.multimesh = lights
	_halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_halo)


func pose(mode: String, seconds: float, bow: float, presence: float,
		walk_weight := -1.0, alert_weight := -1.0) -> void:
	visible = presence > 0.0
	if walk_weight < 0.0:
		walk_weight = 1.0 if mode == "walk" else 0.0
	if alert_weight < 0.0:
		alert_weight = 1.0 if mode == "alert" else 0.0
	var idle_t := fposmod(seconds * 0.84, _idle.length)
	var walk_t := fposmod(seconds, STRIDE) * _walk.length / STRIDE
	var alert_t := fposmod(seconds * 0.91, _alert.length)
	var listen := 0.72 * alert_weight * (1.0 - bow)
	var rest := _idle.position_track_interpolate(0, idle_t)
	var step := _walk.position_track_interpolate(0, walk_t)
	_rig.set_bone_pose_position(_bones[0], rest.lerp(step, walk_weight))
	for i in range(1, _bones.size()):
		var q := _idle.rotation_track_interpolate(i, idle_t)
		# Listen with the head and neck while the hooves remain planted.
		if listen > 0.0 and _angles[i] != Vector3.ZERO:
			q = q.slerp(_alert.rotation_track_interpolate(i, alert_t), listen)
		if walk_weight > 0.0:
			q = q.slerp(_walk.rotation_track_interpolate(i, walk_t), walk_weight)
		if bow > 0.0 and _angles[i] != Vector3.ZERO:
			q = Quaternion.from_euler(_angles[i] * bow) * q
		_rig.set_bone_pose_rotation(_bones[i], q)
	_halo.global_transform = _rig.global_transform * _rig.get_bone_global_pose(_head)
	_coat.set_shader_parameter("seconds", seconds)
	_coat.set_shader_parameter("presence", presence)
	var pulse := 0.22 + 0.03 * sin(seconds * 1.8)
	_light.set_shader_parameter("intensity", smoothstep(0.15, 0.55, presence) * pulse)


func crown() -> Vector3:
	return _halo.to_global(Vector3(0.0, 0.14, -0.09))
