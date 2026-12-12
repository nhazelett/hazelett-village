extends Node3D
## A red box waiting on the ground: small, floating a hand above the grass,
## slowly turning and glowing so it can be spotted from across a clearing.
## Whoever reaches it first and presses E takes the whole box (bible: red boxes).

const Meshy = preload("res://art/meshy/meshy_model.gd")
const MODEL = preload("res://art/meshy/decor/red_box.glb")
const RED := Color("#ff3a2e")

## Tuned by eye in tests/network/red_box_capture.tscn.
const WIDTH := 0.38        # m, about a loaf of bread: small enough to carry
const HOVER := 0.32        # m above the ground at rest
const BOB := 0.06          # m up and down
const BOB_SECONDS := 2.4
const TURN_SECONDS := 3.6  # one full turn
const PULSE_SECONDS := 1.6

var _box: Node3D
var _light: OmniLight3D
var _glow: ShaderMaterial
var _time := 0.0
var _taken := false


func _ready() -> void:
	_box = Meshy.fit_width(MODEL, WIDTH)
	_box.name = "Box"
	var pivot := Node3D.new()
	pivot.name = "Pivot"
	add_child(pivot)
	pivot.add_child(_box)
	_glow = ShaderMaterial.new()
	_glow.shader = _rim_shader()
	for mesh: MeshInstance3D in _box.find_children("*", "MeshInstance3D", true, false):
		mesh.material_overlay = _glow
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_light = OmniLight3D.new()
	_light.name = "Glow"
	_light.light_color = RED
	_light.omni_range = 3.2
	_light.light_energy = 1.6
	_light.position.y = 0.2
	pivot.add_child(_light)
	pivot.add_child(_sparks())
	add_child(_ground_ring())
	_place(0.0)


func _process(delta: float) -> void:
	if _taken:
		return
	_time += delta
	_place(_time)


func _place(t: float) -> void:
	var pivot := get_node("Pivot") as Node3D
	pivot.position.y = HOVER + sin(t * TAU / BOB_SECONDS) * BOB
	pivot.rotation.y = t * TAU / TURN_SECONDS
	var pulse := 0.5 + 0.5 * sin(t * TAU / PULSE_SECONDS)
	_light.light_energy = 1.1 + pulse * 1.2
	_glow.set_shader_parameter("pulse", pulse)


## Played on every screen when someone grabs it: a quick hop and shrink into the hand.
func taken() -> void:
	if _taken:
		return
	_taken = true
	var pivot := get_node("Pivot") as Node3D
	var tween := create_tween().set_parallel()
	tween.tween_property(pivot, "position:y", pivot.position.y + 0.7, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(pivot, "scale", Vector3.ONE * 0.05, 0.3).set_delay(0.12)
	tween.tween_property(_light, "light_energy", 0.0, 0.35)
	tween.chain().tween_callback(queue_free)


func _sparks() -> CPUParticles3D:
	var sparks := CPUParticles3D.new()
	sparks.name = "Sparks"
	sparks.amount = 14
	sparks.lifetime = 1.6
	sparks.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	sparks.emission_sphere_radius = WIDTH * 0.5
	sparks.direction = Vector3.UP
	sparks.spread = 20.0
	sparks.gravity = Vector3(0, 0.25, 0)
	sparks.initial_velocity_min = 0.08
	sparks.initial_velocity_max = 0.22
	sparks.scale_amount_min = 0.5
	sparks.scale_amount_max = 1.0
	var curve := Curve.new()
	curve.add_point(Vector2(0, 0))
	curve.add_point(Vector2(0.2, 1))
	curve.add_point(Vector2(1, 0))
	sparks.scale_amount_curve = curve
	var quad := QuadMesh.new()
	quad.size = Vector2(0.06, 0.06)
	var shader := Shader.new()
	shader.code = """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled;
void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	MODELVIEW_MATRIX = MODELVIEW_MATRIX * mat4(vec4(length(MODEL_MATRIX[0].xyz), 0.0, 0.0, 0.0), vec4(0.0, length(MODEL_MATRIX[1].xyz), 0.0, 0.0), vec4(0.0, 0.0, length(MODEL_MATRIX[2].xyz), 0.0), vec4(0.0, 0.0, 0.0, 1.0));
}
void fragment() {
	float d = length(UV - vec2(0.5)) * 2.0;
	ALBEDO = vec3(1.0, 0.62, 0.38) * smoothstep(1.0, 0.0, d) * COLOR.a;
}
"""
	var ink := ShaderMaterial.new()
	ink.shader = shader
	quad.material = ink
	sparks.mesh = quad
	return sparks


func _ground_ring() -> MeshInstance3D:
	# A soft red pool of light on the grass under the box.
	var ring := MeshInstance3D.new()
	ring.name = "GroundGlow"
	var quad := QuadMesh.new()
	quad.size = Vector2(1.3, 1.3)
	quad.orientation = PlaneMesh.FACE_Y
	ring.mesh = quad
	var shader := Shader.new()
	shader.code = """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled;
uniform vec4 tint : source_color = vec4(1.0, 0.23, 0.18, 1.0);
void fragment() {
	float d = length(UV - vec2(0.5)) * 2.0;
	float a = smoothstep(1.0, 0.0, d);
	ALBEDO = tint.rgb * a * 0.55;
}
"""
	var ink := ShaderMaterial.new()
	ink.shader = shader
	ring.material_override = ink
	ring.position.y = 0.02
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return ring



## Added on top of the chest's own paint: a red-gold rim that breathes, so the
## box reads as glowing at night without washing out its wood and iron by day.
static func _rim_shader() -> Shader:
	var shader := Shader.new()
	shader.code = """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never;
uniform float pulse = 0.5;
void fragment() {
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.0);
	vec3 red = vec3(1.0, 0.18, 0.1);
	vec3 gold = vec3(1.0, 0.42, 0.22);
	ALBEDO = mix(red, gold, rim) * (0.08 + 0.1 * pulse + rim * (0.55 + 0.45 * pulse));
}
"""
	return shader
