extends StaticBody3D

const HALF_SIZE := 78.0
const GRID := 2.0
const CELL_COUNT := 78
const MAX_BOULDER_HEIGHT := 1.85


static func vertex_height(x: float, z: float) -> float:
	# Broad rolling relief leaves a small, nearly level hearth at the center.
	var relief := 0.86 * sin(x * 0.16 + z * 0.055) + 0.68 * cos(z * 0.19 - x * 0.08)
	relief += 0.45 * sin(x * 0.08 - z * 0.12)
	return lerpf(relief * smoothstep(2.0, 13.0, Vector2(x, z).length()), -1.5, smoothstep(30,34,maxf(absf(x),absf(z))))


static func height_at(x: float, z: float) -> float:
	# Barycentric height on precisely the same two triangles that collide.
	var x0 := floorf(x / GRID) * GRID
	var z0 := floorf(z / GRID) * GRID
	var u := (x - x0) / GRID
	var v := (z - z0) / GRID
	var b := vertex_height(x0 + GRID, z0)
	var c := vertex_height(x0, z0 + GRID)
	if u + v <= 1.0:
		return (1.0 - u - v) * vertex_height(x0, z0) + u * b + v * c
	return (u + v - 1.0) * vertex_height(x0 + GRID, z0 + GRID) + (1.0 - v) * b + (1.0 - u) * c


static func soil_color(p: Vector3) -> Color:
	var r := Vector2(p.x, p.z).length()
	var path := absf(p.x - 1.8 * sin(p.z * 0.18) - 0.2 * p.z)
	var wear := maxf(1.0 - smoothstep(2.1, 5.0, r), 0.76 * (1.0 - smoothstep(0.4, 2.2, path)))
	var patch := (sin(p.x * 0.49 + p.z * 0.16) * cos(p.z * 0.39) + 1.0) * 0.5
	return Color("#48513c").lerp(Color("#787348"), patch * 0.8).lerp(Color("#85674e"), wear)


func _ready() -> void:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for iz in CELL_COUNT:
		for ix in CELL_COUNT:
			var x := -HALF_SIZE + ix * GRID
			var z := -HALF_SIZE + iz * GRID
			var a := Vector3(x, vertex_height(x, z), z)
			var b := Vector3(x + GRID, vertex_height(x + GRID, z), z)
			var c := Vector3(x, vertex_height(x, z + GRID), z + GRID)
			var d := Vector3(x + GRID, vertex_height(x + GRID, z + GRID), z + GRID)
			for point: Vector3 in [a, b, c, b, d, c]:
				surface.set_color(soil_color(point))
				surface.add_vertex(point)
	surface.generate_normals()
	surface.index()
	var mesh := surface.commit()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.roughness = 1.0
	mesh.surface_set_material(0, mat)
	var ground_mesh := MeshInstance3D.new()
	ground_mesh.mesh = mesh
	add_child(ground_mesh)
	var collider := CollisionShape3D.new()
	collider.shape = mesh.create_trimesh_shape()
	add_child(collider)
