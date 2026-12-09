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

static func body(record: Dictionary, show_mesh := true) -> StaticBody3D:
	var node := StaticBody3D.new()
	node.collision_layer = 13
	if show_mesh:
		var view := MeshInstance3D.new()
		view.mesh = mesh(record.piece, record.open)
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
