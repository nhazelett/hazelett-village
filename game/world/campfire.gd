extends Node3D

const Sounds = preload("res://world/camp_sounds.gd")
const Kit = preload("res://world/build_mesh.gd")
var flames: Array[Node3D] = []
var flame_heights: Array[float] = []
var sparks: Array[Node3D] = []
var elapsed := 0.0
var fire_strength := 1.0
@onready var light: OmniLight3D = $Firelight
@onready var crackle: AudioStreamPlayer3D = $Crackle


func _ready() -> void:
	_piece(Kit.mesh("campfire"), Vector3.ZERO)
	for i in 5:
		var angle := i * 2.39996
		var flame := _piece(Kit.mesh("flame"), Vector3(cos(angle)*0.27,0.45,sin(angle)*0.27))
		flame.rotation.y = angle
		flames.append(flame)
		flame_heights.append(0.49 + 0.24 * absf(cos(i * 5.0)))
	var spark_mesh := BoxMesh.new()
	spark_mesh.size = Vector3(0.035, 0.065, 0.035)
	spark_mesh.material = _material(Color("#ffb852"), true)
	for i in 15:
		sparks.append(_piece(spark_mesh, Vector3.ZERO))
	_embers()
	if DisplayServer.get_name() != "headless":
		crackle.stream = Sounds.crackle()
		visibility_changed.connect(_audibility)
		_audibility()


func _piece(mesh: Mesh, at: Vector3) -> MeshInstance3D:
	var item := MeshInstance3D.new()
	item.mesh = mesh
	item.position = at
	add_child(item)
	return item


func _embers() -> void:
	# A9: glowing embers that drift up out of the fire and wink out.
	var embers := CPUParticles3D.new()
	embers.name = "Embers"
	embers.mesh = preload("res://world/sky/ambient_life.gd").dot_mesh(.045,
		preload("res://world/sky/ambient_life.gd").glow_material(Color(1,1,1)))
	embers.amount = 36
	embers.lifetime = 2.8
	embers.preprocess = 3.0
	embers.local_coords = false
	embers.position.y = .55
	embers.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	embers.emission_sphere_radius = .28
	embers.direction = Vector3.UP
	embers.spread = 18
	embers.gravity = Vector3(.12,.35,.05)
	embers.initial_velocity_min = .7
	embers.initial_velocity_max = 1.5
	embers.damping_min = .3
	embers.damping_max = .6
	var fade := Gradient.new()
	fade.offsets = PackedFloat32Array([0,.25,.7,1])
	fade.colors = PackedColorArray([Color("#fff0b0"),Color("#ffb347"),Color("#ff5a1f",.7),Color("#ff3000",0)])
	embers.color_ramp = fade
	var size := Curve.new()
	size.add_point(Vector2(0,1))
	size.add_point(Vector2(1,.3))
	embers.scale_amount_curve = size
	add_child(embers)


func _material(tint: Color, luminous := false) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = tint
	mat.roughness = 1.0
	if luminous:
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return mat


func _audibility() -> void:
	if is_visible_in_tree():
		crackle.play()
	else:
		crackle.stop()


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	elapsed += delta
	var embers := get_node_or_null("Embers") as CPUParticles3D
	if embers:
		embers.emitting = fire_strength > .25
	var pulse := sin(elapsed * 6.1) * 0.13 + sin(elapsed * 13.7) * 0.055
	light.light_energy = (5.1 + pulse * 4.0) * fire_strength
	for i in flames.size():
		var stretch := fire_strength * flame_heights[i] * (1.0 + pulse + 0.17 * sin(elapsed * 7.1 + i * 2.0))
		flames[i].scale.y = stretch
		flames[i].position.y = 0.24 + stretch * 0.5
		flames[i].rotation.z = 0.17 * sin(elapsed * 4.1 + i * 1.8)
	for i in sparks.size():
		var t := fmod(elapsed * (0.32 + 0.06 * (i % 4)) + i * 0.618, 1.0)
		sparks[i].position = Vector3(0.27 * sin(i + t * 4) + 0.35 * t * t, 0.65 + 1.9 * t, 0.29 * cos(i * 2 + t * 6))
		sparks[i].scale = Vector3.ONE * (1.0 - t) * fire_strength
