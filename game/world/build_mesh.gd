extends RefCounted

const Rules = preload("res://world/build_rules.gd")
const WOOD := Color("#98623d")
const EDGE := Color("#68462e")
const METAL := Color("#41474a")
static var meshes := {}
static var shapes := {}
static var timber: StandardMaterial3D
static var glass: StandardMaterial3D
static var cube := BoxMesh.new()

static func block(st: SurfaceTool, center: Vector3, size: Vector3, tint: Color, pitch := 0.0) -> void:
	var arrays := cube.get_mesh_arrays()
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var rotation := Basis(Vector3.RIGHT, pitch)
	for i: int in arrays[Mesh.ARRAY_INDEX]:
		st.set_color(tint)
		st.set_normal(rotation * normals[i])
		st.add_vertex(center + rotation * (vertices[i] * size))

static func mesh(piece: String, opened := false) -> ArrayMesh:
	var key := piece + str(opened)
	if meshes.has(key):
		return meshes[key]
	if not timber:
		timber = StandardMaterial3D.new()
		timber.vertex_color_use_as_albedo = true
		timber.vertex_color_is_srgb = true
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_material(timber)
	match piece:
		"floor","roof":
			var pitch := -atan(0.5) if piece == "roof" else 0.0
			for i in 8:
				block(st, Vector3((i - 3.5) * 0.25, 0.5 if pitch else -0.09, 0), Vector3(0.247, 0.13 if pitch else 0.18, sqrt(5.0) if pitch else 2.0), WOOD.lightened((i%3) * 0.04), pitch)
		"stairs":
			for i in 12:
				block(st, Vector3(0, (i + 0.5) * 0.2 - 0.08, (i + 0.5) / 3.0 - 2), Vector3(1.92, 0.22, 0.339), WOOD.lightened((i%3) * 0.04))
			for x: float in [-0.81, 0.81]:
				block(st, Vector3(x, 0.99, 0), Vector3(0.15, 0.23, 4.66), EDGE, -atan(0.6))
		"fence":
			for x: float in [-0.91, 0.91]:
				block(st, Vector3(x, 0.48, 0), Vector3(0.17, 0.96, 0.16), EDGE)
			for y: float in [0.32, 0.76]:
				block(st, Vector3(0, y, 0), Vector3(1.84, 0.18, 0.1), WOOD)
		"lantern":
			block(st, Vector3(0, 0.05, 0), Vector3(0.35, 0.1, 0.35), METAL)
			block(st, Vector3(0, 0.52, 0), Vector3(0.36, 0.08, 0.36), METAL)
			for x: float in [-0.14, 0.14]:
				for z: float in [-0.14, 0.14]:
					block(st, Vector3(x, 0.28, z), Vector3(0.035, 0.44, 0.035), METAL)
		_:
			for box: Array in Rules.boxes(piece, opened):
				var size: Vector3 = box[1]
				var tall := size.y > 0.32 and piece != "pillar"
				var n := maxi(1, roundi(size.y / 0.25)) if tall else 1
				for i in n:
					var plank := Vector3(size.x, size.y / n - 0.003, size.z)
					var p: Vector3 = box[0] + Vector3.UP * ((i + 0.5) * size.y / n - size.y / 2)
					block(st, p, plank, WOOD.lightened((i%3) * 0.045))
			if piece == "door":
				for y: float in [0.32, 1.62]:
					block(st, Vector3(-0.6, y, 0.6) if opened else Vector3(0, y, 0), Vector3(0.13, 0.1, 1.16) if opened else Vector3(1.16, 0.1, 0.13), EDGE)
	st.index()
	var made := st.commit()
	if piece == "lantern":
		if not glass:
			glass = StandardMaterial3D.new()
			glass.albedo_color = Color("#ffd491")
			glass.emission_enabled = true
			glass.emission = Color("#ffbb65")
		st = SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		st.set_material(glass)
		block(st, Vector3(0, 0.28, 0), Vector3(0.25, 0.42, 0.25), Color.WHITE)
		st.commit(made)
	meshes[key] = made
	return made

static func body(record: Dictionary) -> StaticBody3D:
	var node := StaticBody3D.new()
	node.collision_layer = 13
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
	if record.piece == "lantern":
		var light := OmniLight3D.new()
		light.light_color = Color("#ffc47f")
		light.light_energy = 1.3
		light.omni_range = 4.5
		light.position.y = 0.36
		light.distance_fade_enabled = true
		light.distance_fade_begin = 12
		light.distance_fade_length = 4
		node.add_child(light)
	return node
