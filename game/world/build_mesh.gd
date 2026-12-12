extends RefCounted

const Rules = preload("res://world/build_rules.gd")
const Cursor = preload("res://world/build_cursor.gd")
const Kit = preload("res://art/cabin/cabin-kit.glb")
const GardenBed = preload("res://art/meshy/props/garden_bed.glb")
const LanternPost = preload("res://world/lantern_post.gd")
## The buildable post lantern is the rustic Meshy post (v0.5.6, Nick).
const LANTERN_HEIGHT := 2.3
static var shapes := {}
static var meshes := {}

static func mesh(piece: String, opened := false) -> ArrayMesh:
	if meshes.is_empty():
		var kit := Kit.instantiate()
		for part: MeshInstance3D in kit.find_children("*", "MeshInstance3D", true, false):
			meshes[str(part.name)] = part.mesh
		kit.free()
		meshes["lantern"] = LanternPost.mesh("rustic", LANTERN_HEIGHT)
	if piece == "garden_bed" and not meshes.has(piece):
		var planter := GardenBed.instantiate()
		var source := planter.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
		var bounds := source.mesh.get_aabb()
		var scale_to_tile := Vector3(2.0, 0.55, 2.0) / bounds.size
		var base := Vector3(bounds.get_center().x, bounds.position.y, bounds.get_center().z)
		var transform := Transform3D(Basis.from_scale(scale_to_tile), -base * scale_to_tile)
		# Bake the normalized asset once so the ghost, solid and instanced batch share it.
		var surface := SurfaceTool.new()
		surface.append_from(source.mesh, 0, transform)
		surface.set_material(source.get_active_material(0))
		meshes[piece] = surface.commit()
		planter.free()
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
	if record.piece == "doorway":
		Cursor.add_opening(node)
	if show_mesh:
		var view := MeshInstance3D.new()
		view.mesh = standalone_mesh(record.piece, record.open)
		node.add_child(view)
	for box: Array in Rules.record_boxes(record):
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
	if record.piece == "lantern":
		LanternPost.add_light(node, LanternPost.lamp("rustic", LANTERN_HEIGHT))
	elif record.piece == "hanging_lantern":
		var light := OmniLight3D.new()
		light.light_color = Color("#ffc47f")
		light.light_energy = 1.3
		light.omni_range = 4.5
		light.position = Vector3(0, -0.44, 0.29)
		light.distance_fade_enabled = true
		light.distance_fade_begin = 12
		light.distance_fade_length = 4
		node.add_child(light)
	return node
