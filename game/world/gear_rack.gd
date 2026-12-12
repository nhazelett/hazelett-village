extends Node3D

const Gear = preload("res://world/gear.gd")
const Ground = preload("res://world/ground.gd")
var prompt := Label3D.new()


func _ready() -> void:
	position = Gear.RACK
	position.y = Ground.height_at(position.x, position.z)
	rotation.y = -0.85
	for side in [-0.92, 0.92]:
		_block(Vector3(side,0.78,0), Vector3(0.15,1.56,0.18), "603a29")
		_block(Vector3(side,0.09,0), Vector3(0.25,0.18,0.85), "794328")
		_block(Vector3(side,1.5,0), Vector3(0.17,0.09,0.21), "e5aa56")
	for height in [0.38,1.13]:
		_block(Vector3(0,height,0), Vector3(1.91,0.26,0.14), "965631")
	for x in [-0.59,-0.17]:
		_block(Vector3(x,0.72,0.13), Vector3(0.1,1.0,0.06), "cce2ef")
		_block(Vector3(x,1.23,0.13), Vector3(0.38,0.07,0.09), "ffbe58")
		_block(Vector3(x,1.42,0.13), Vector3(0.07,0.34,0.07), "582f25")
	_block(Vector3(0.43,0.78,0.15), Vector3(0.09,1.26,0.1), "d19956")
	_block(Vector3(0.43,1.35,0.15), Vector3(0.57,0.36,0.35), "647589")
	_block(Vector3(0.43,1.35,0.15), Vector3(0.14,0.39,0.38), "dda455")
	prompt.position.y = 2.76
	prompt.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	prompt.font_size = 39
	prompt.visibility_range_end = 10
	add_child(prompt)


func _process(_delta: float) -> void:
	var body = get_tree().get_first_node_in_group("local_player")
	prompt.visible = body != null and body.controls_enabled
	prompt.text = "E   ·   Weapon rack" if body and Gear.near_rack(body.position) else "Weapon rack"


func _block(at: Vector3, size: Vector3, color: String) -> void:
	var piece := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(color)
	mesh.material = mat
	piece.mesh = mesh
	piece.position = at
	add_child(piece)
