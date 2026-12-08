extends Node3D

const Sounds = preload("res://world/camp_sounds.gd")
const Shapes = preload("res://world/forest_meshes.gd")
var flames: Array[Node3D] = []
var flame_heights: Array[float] = []
var sparks: Array[Node3D] = []
var elapsed := 0.0
@onready var light: OmniLight3D = $Firelight
@onready var crackle: AudioStreamPlayer3D = $Crackle


func _ready() -> void:
	var rock := Shapes.boulder()
	for i in 13:
		var angle := TAU * i / 13.0
		var stone := _piece(rock, Vector3(cos(angle), 0.0, sin(angle)) * 1.04)
		stone.scale = Vector3(0.30, 0.32 + 0.10 * absf(sin(i * 3.3)), 0.35)
		stone.rotation.y = angle + i * 0.3
	var log_mesh := CylinderMesh.new()
	log_mesh.radial_segments = 7
	log_mesh.rings = 0
	log_mesh.top_radius = 0.17
	log_mesh.bottom_radius = 0.18
	log_mesh.height = 1.75
	log_mesh.material = _material(Color("#4b342a"))
	for i in 4:
		var log_piece := _piece(log_mesh, Vector3(0, 0.21 + i * 0.065, 0))
		log_piece.rotation = Vector3(1.41, i * 1.09, 0.12)
	var ember_mesh := SphereMesh.new()
	ember_mesh.radial_segments = 8
	ember_mesh.rings = 3
	ember_mesh.radius = 0.76
	ember_mesh.height = 0.22
	ember_mesh.material = _material(Color("#dc5118"), true)
	_piece(ember_mesh, Vector3.UP * 0.15)
	for i in 8:
		var lick := CylinderMesh.new()
		lick.radial_segments = 5
		lick.rings = 0
		lick.top_radius = 0
		lick.bottom_radius = 0.34 if i < 5 else 0.23
		lick.height = 1.0
		var tint: Color = [Color("#fb721f"), Color("#ff9a28"), Color("#ffcd53"), Color("#ffe18b")][i % 4]
		lick.material = _material(tint, true)
		var angle := i * 2.39996
		var radius := 0.31 if i < 5 else 0.18
		var flame := _piece(lick, Vector3(cos(angle) * radius, 0.62, sin(angle) * radius))
		flame.rotation.z = 0.18 * sin(angle)
		flames.append(flame)
		flame_heights.append(0.79 + 0.43 * absf(cos(i * 5.0)))
	var spark_mesh := BoxMesh.new()
	spark_mesh.size = Vector3(0.035, 0.065, 0.035)
	spark_mesh.material = _material(Color("#ffb852"), true)
	for i in 15:
		sparks.append(_piece(spark_mesh, Vector3.ZERO))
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
	var pulse := sin(elapsed * 6.1) * 0.13 + sin(elapsed * 13.7) * 0.055
	light.light_energy = 5.1 + pulse * 4.0
	for i in flames.size():
		var stretch := flame_heights[i] * (1.0 + pulse + 0.17 * sin(elapsed * 7.1 + i * 2.0))
		flames[i].scale.y = stretch
		flames[i].position.y = 0.24 + stretch * 0.5
		flames[i].rotation.z = 0.17 * sin(elapsed * 4.1 + i * 1.8)
	for i in sparks.size():
		var t := fmod(elapsed * (0.32 + 0.06 * (i % 4)) + i * 0.618, 1.0)
		sparks[i].position = Vector3(0.27 * sin(i + t * 4) + 0.35 * t * t, 0.65 + 1.9 * t, 0.29 * cos(i * 2 + t * 6))
		sparks[i].scale = Vector3.ONE * (1.0 - t)
