extends RefCounted

const Rules = preload("res://world/build_rules.gd")
const Kit = preload("res://art/cabin/cabin-kit.glb")
static var shapes := {}
static var meshes := {}

static func mesh(piece: String, opened := false) -> ArrayMesh:
	if meshes.is_empty():
		var kit := Kit.instantiate()
		for part: MeshInstance3D in kit.find_children("*", "MeshInstance3D", true, false):
			meshes[str(part.name)] = part.mesh
		kit.free()
	var key := piece + "_open" if opened and piece in ["door", "gate"] else piece
	return meshes[key]

# Loose exhibits and ghosts have two exposed cuts. A placed wall gets its
# caps from its actual neighbours, and its physics body never owns those caps.
static func standalone_mesh(piece: String, opened := false) -> ArrayMesh:
	var core := mesh(piece, opened)
	if piece not in Rules.WALLS:
		return core
	var key := piece + "_standalone"
	if not meshes.has(key):
		var result := core.duplicate(false) as ArrayMesh
		# The imported shadow mesh has only the original surfaces.
		result.shadow_mesh = null
		var cap := mesh("log_free_end")
		var ends := SurfaceTool.new()
		ends.begin(Mesh.PRIMITIVE_TRIANGLES)
		ends.set_material(cap.surface_get_material(0))
		for sign_x: float in [-1.0, 1.0]:
			var rotation := Basis(Vector3.UP, PI) if sign_x < 0 else Basis.IDENTITY
			ends.append_from(cap, 0, Transform3D(rotation, Vector3.RIGHT * sign_x))
		ends.commit(result)
		meshes[key] = result
	return meshes[key]

static func body(record: Dictionary, show_mesh := true) -> StaticBody3D:
	var node := StaticBody3D.new()
	node.collision_layer = 13
	if show_mesh:
		var view := MeshInstance3D.new()
		view.mesh = standalone_mesh(record.piece, record.open)
		node.add_child(view)
	for box: Array in Rules.boxes(record.piece, record.open):
		var hit := CollisionShape3D.new()
		var size: Vector3 = box[1]
		if not shapes.has(size):
			var shape := BoxShape3D.new()
			shape.size = size
			shapes[size] = shape
		hit.shape = shapes[size]
		hit.position = box[0]
		hit.rotation.x = box[2]
		node.add_child(hit)
	if record.piece in ["lantern", "hanging_lantern"]:
		var light := OmniLight3D.new()
		light.light_color = Color("#ffc47f")
		light.light_energy = 1.3
		light.omni_range = 4.5
		light.position = Vector3(0, 1.4, 0) if record.piece == "lantern" else Vector3(0, -0.44, 0.29)
		light.distance_fade_enabled = true
		light.distance_fade_begin = 12
		light.distance_fade_length = 4
		node.add_child(light)
	return node
