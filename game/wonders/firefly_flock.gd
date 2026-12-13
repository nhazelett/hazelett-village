extends MultiMeshInstance3D
## One draw for the moving streams and outlying colonies. No particle
## simulation, individual scene nodes or history to rebuild on a seek.
const Path = preload("res://wonders/firefly_path.gd")
const Lantern = preload("res://wonders/firefly_lantern.gdshader")
const PER_GROUP := 9
const SIDE := 16
const TOTAL := (Path.COUNT + SIDE * SIDE) * PER_GROUP
var chorus := preload("res://wonders/firefly_chorus.gd").new()
var light := OmniLight3D.new()
var _material := ShaderMaterial.new()
var centers := PackedVector3Array()
var age := -1.0


static func _group() -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in PER_GROUP:
		var seed := Vector2(fmod(i * 0.381966, 1.0), fmod(i * 0.723607, 1.0))
		for uv: Vector2 in [Vector2.ZERO, Vector2.RIGHT, Vector2.ONE, Vector2.ZERO, Vector2.ONE, Vector2.DOWN]:
			surface.set_uv(uv)
			surface.set_uv2(seed)
			surface.add_vertex(Vector3(uv.x - 0.5, uv.y - 0.5, 0))
	return surface.commit()


func _ready() -> void:
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_material.shader = Lantern
	material_override = _material
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_custom_data = true
	multimesh.mesh = _group()
	multimesh.instance_count = Path.COUNT + SIDE * SIDE
	multimesh.custom_aabb = AABB(Vector3(-330,-10,-330),Vector3(660,90,660))
	var random := RandomNumberGenerator.new()
	centers.resize(Path.COUNT)
	random.seed = 71631
	for i in Path.COUNT:
		multimesh.set_instance_custom_data(i, Color.BLACK)
	for i in SIDE * SIDE:
		var tile := Vector2(i % SIDE, floorf(float(i) / SIDE)) + Vector2(0.5,0.5)
		var p := (tile - Vector2(8,8)) * 39.0 + Vector2(random.randf_range(-14,14),random.randf_range(-14,14))
		var mid := Vector3(p.x, Path.Ground.height_at(p.x, p.y) + 2.1, p.y)
		multimesh.set_instance_transform(Path.COUNT + i, Transform3D(Basis.IDENTITY, mid))
		multimesh.set_instance_custom_data(Path.COUNT + i, Color.RED)
	light.light_color = Color("#ffca65")
	light.omni_range = 12.0
	light.light_specular = 0.0
	add_child(light)
	add_child(chorus)
	hide()


func fly(t: float, audible := true) -> void:
	age = t
	chorus.listen(t if audible else -1.0)
	visible = t >= 0.0 and t < Path.DURATION
	if not visible:
		return
	var pulse := Path.pulse(t)
	_material.set_shader_parameter("seconds", t)
	_material.set_shader_parameter("together", pulse)
	light.position.y = 3.5 + 5.5 * smoothstep(39.0, 48.0, t)
	light.light_energy = pulse * (0.48 + 0.15 * sin(2.0 * t))
	for i in Path.COUNT:
		centers[i] = Path.place(i, t)
		multimesh.set_instance_transform(i, Transform3D(Basis.IDENTITY, centers[i]))
