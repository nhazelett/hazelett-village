extends Node3D
## A memory has a rig, but no CharacterBody, input, collision or network identity.
## The clip clock owns all animation, including the two-handed gathering poses.

const Visual = preload("res://world/settler_visual.gd")
const Model = preload("res://characters/settler.glb")
const Paint = preload("res://characters/settler_paint.gdshader")
const Hair = preload("res://characters/parted.gdshader")
static var _mist: Shader
var _view := Visual.new()
var _tool := ""


func dress(person: Dictionary) -> void:
	var model := Model.instantiate()
	model.name = "Model"
	_view.add_child(model)
	_view.position.y = -0.9
	_view.rotation.y = PI
	add_child(_view)
	_view.set_shape(person.look)
	_view.set_sword(person.get("pick", {}))
	_view.tint_clothing(Color.from_string(person.color, Color.WHITE))
	_view.animation.speed_scale = 0.0
	_silver(_view)


func pose(a: Array, b: Array, blend: float) -> void:
	var at := Vector3(a[0], a[1], a[2])
	var next := Vector3(b[0], b[1], b[2])
	if at.distance_squared_to(next) > 9.0:
		blend = 0.0 # a teleport is a cut, not a sprint across the valley
	global_position = at.lerp(next, blend)
	rotation.y = lerp_angle(a[3], b[3], blend)
	var player := _view.animation
	var clip := StringName(a[4])
	var swing := clip == &"swing"
	if not player.has_animation(clip):
		clip = &"Idle"
	if player.assigned_animation != clip:
		player.play(clip, 0.0)
	var elapsed := float(a[5])
	var length := player.get_animation(clip).length
	if a[4] == b[4] and a[6] == b[6]:
		var end := float(b[5])
		if end >= elapsed:
			elapsed = lerpf(elapsed, end, blend)
		elif not swing and length > 0.0:
			elapsed = fposmod(lerpf(elapsed, length + end, blend), length)
	player.seek(0.0 if swing else clampf(elapsed, 0.0, length), true)
	_show_tool(str(a[6]), swing, elapsed)


func _show_tool(kind: String, swinging: bool, fraction: float) -> void:
	var swing := _view.swing
	var key := ("swing/" if swinging else "") + kind
	if key != _tool:
		_tool = key
		if swing and swing.active:
			swing.stop()
			swing.active = false
			if is_instance_valid(swing.tool):
				swing.tool.hide()
		if swinging and swing:
			_view.arm(0.0)
			swing.start(kind, 1.0, 1.0)
			if is_instance_valid(swing.tool):
				_silver(swing.tool)
		elif kind in ["sword", "hammer"]:
			_view.arm(1.0, kind)
			if is_instance_valid(_view._tool):
				_silver(_view._tool)
			if is_instance_valid(_view._shield):
				_silver(_view._shield)
		else:
			_view.arm(0.0)
			_view.hold_tool(kind)
			if is_instance_valid(_view._tool):
				_silver(_view._tool)
	if swinging and swing and swing.active:
		swing.time = clampf(fraction, 0.0, 1.0)
		swing.weight = 1.0
		swing.freeze(INF) # Only seeking the clip may advance a paused tool.


## Surface overrides are local. Never tint a shared player material. Keep the
## original weave, skin tones and hair mask under the silver-blue silhouette.
func _silver(root: Node) -> void:
	# A headless host still animates the actual rig. The dummy rendering
	# backend has no shader parameters for per-surface materials.
	if DisplayServer.get_name() == "headless":
		return
	if not _mist:
		_mist = Shader.new()
		_mist.code = """
shader_type spatial;
render_mode unshaded, cull_back, blend_mix, depth_draw_always;
uniform vec4 dye : source_color = vec4(1.0);
uniform sampler2D cloth : source_color, hint_default_white;
uniform int hair = -1;
void fragment() {
	if (UV2.x < 0.5 && (hair == 0 || (hair == 1 && UV2.y > 1.74))) { discard; }
	vec3 weave = texture(cloth, UV).rgb;
	float edge = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.4);
	float light = 0.68 + 0.32 * max(0.0, dot(NORMAL, normalize(vec3(-0.6,0.7,0.5))));
	vec3 pearl = dye.rgb * weave * light + vec3(0.08,0.30,0.34) * light;
	vec3 rim = mix(vec3(0.45,1.0,0.98), vec3(1.0,0.86,0.52), smoothstep(0.0,0.8,NORMAL.y));
	ALBEDO = pearl + rim * (0.14 + 0.92 * edge);
	ALPHA = 0.72 + 0.25 * edge;
}
"""
	for part: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if not part.mesh:
			continue
		for i in part.mesh.get_surface_count():
			var source := part.get_active_material(i)
			var ink := ShaderMaterial.new()
			ink.shader = _mist
			if source is StandardMaterial3D:
				ink.set_shader_parameter("cloth", source.albedo_texture)
				ink.set_shader_parameter("dye", source.albedo_color)
			elif source is ShaderMaterial and source.shader == Paint:
				ink.set_shader_parameter("cloth", source.get_shader_parameter("paint"))
				ink.set_shader_parameter("dye", source.get_shader_parameter("pigment"))
			elif source is ShaderMaterial and source.shader == Hair:
				ink.set_shader_parameter("cloth", source.get_shader_parameter("texture_map"))
				ink.set_shader_parameter("dye", source.get_shader_parameter("color"))
				ink.set_shader_parameter("hair", source.get_shader_parameter("style"))
			else:
				continue
			part.set_surface_override_material(i, ink)
