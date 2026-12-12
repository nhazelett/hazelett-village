extends StaticBody3D
## Same removable stage for the interactive preview and the eight-peer test.
const DECK := 2.5
const RAMP_END := 32.0
const ROAD := 8.0
const DROP := DECK+.32

# Leave the sightline from the fire down the avenue open between two seats.
static func gathering_spot(index: int) -> Vector2:
	return Vector2.RIGHT.rotated((index+.5)*TAU/8)*7

func _ready() -> void:
	collision_layer = 1
	var run := RAMP_END-12
	_slab(Vector3(0,DECK*.5-.25,0),Vector3(24,DECK+.5,24),0.0,"888262")
	_slab(Vector3(0,DECK-DROP*.5-.1,12+run*.5),Vector3(ROAD,.2,sqrt(run*run+DROP*DROP)),atan(DROP/run),"af8760")

func _slab(at: Vector3, size: Vector3, pitch: float, hex: String) -> void:
	var box := BoxShape3D.new()
	box.size = size
	var hit := CollisionShape3D.new()
	hit.position = at
	hit.rotation.x = pitch
	hit.shape = box
	add_child(hit)
	var mesh := BoxMesh.new()
	mesh.size = size
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(hex)
	mesh.material = mat
	var view := MeshInstance3D.new()
	view.mesh = mesh
	view.transform = hit.transform
	add_child(view)
