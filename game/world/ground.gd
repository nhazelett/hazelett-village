extends StaticBody3D

const HALF_SIZE := 78.0
const GRID := 2.0
const CELL_COUNT := 78
const MAX_BOULDER_HEIGHT := 1.85


static var catalog: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://world/data/building.json"))

static func relief(x: float, z: float) -> float:
	return (.86*sin(x*.16+z*.055)+.68*cos(z*.19-x*.08)+.45*sin(x*.08-z*.12))*smoothstep(2,13,Vector2(x,z).length())

static func legacy_vertex(x: float, z: float) -> float:
	return lerpf(relief(x,z),-1.5,smoothstep(30,34,maxf(absf(x),absf(z))))

# A legacy valley can lie below the new meadow. Keep the terrain vertices
# below existing structures at their old heights; empty land uses the new profile.
static var pins := {}
var rendered_pins := {}
static func vertex_key(x: float,z: float) -> String:
	return "%d,%d"%[roundi(x),roundi(z)]

static func legacy_pins(changes: Dictionary) -> Dictionary:
	var result := {}
	for edit: Dictionary in changes.values():
		var r: Dictionary = edit.get("fields",{})
		if edit.op!="add" or r.get("kind")!="building" or int(r.get("level",0))!=0:
			continue
		var p: Array = r.pos
		var reach := 2.65 if r.get("piece")=="stairs" else 1.55
		for ix in range(floori((p[0]-reach)/GRID),ceili((p[0]+reach)/GRID)+1):
			for iz in range(floori((p[2]-reach)/GRID),ceili((p[2]+reach)/GRID)+1):
				var x := ix*GRID
				var z := iz*GRID
				var old := legacy_vertex(x,z)
				if old<meadow_vertex(x,z) and meadow_vertex(x,z)>float(p[1])-.2:
					result[vertex_key(x,z)] = old
	return result

static func vertex_height(x: float, z: float) -> float:
	if not pins.is_empty():
		var key := vertex_key(x,z)
		if pins.has(key):
			return pins[key]
	return meadow_vertex(x,z)

static func meadow_vertex(x: float, z: float) -> float:
	var zone: Dictionary = catalog.village
	var distance := Vector2(x-zone.center[0],z-zone.center[1]).length()
	# A triangle under the boundary can use a vertex one cell diagonal beyond
	# it. Keep all such vertices on the same profile when boundary stones grow.
	var blend_start := float(zone.radius)+GRID*sqrt(2.0)
	var wild := smoothstep(blend_start,blend_start+12.0,distance)
	return relief(x,z)*lerpf(.16,1.0,wild)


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


## A10: painterly meadow + soft paths (world/sky/meadow.gdshader). The vertex colors
## from soil_color() stay on the mesh for anything that samples them, but the
## shader draws the look. Paths come from set_paths() (the wagon road).
static var _meadow: ShaderMaterial
static func meadow() -> ShaderMaterial:
	if _meadow == null:
		_meadow = ShaderMaterial.new()
		_meadow.shader = preload("res://world/sky/meadow.gdshader")
	return _meadow

static func set_paths(points: PackedVector2Array) -> void:
	var padded := points.duplicate()
	padded.resize(24)
	meadow().set_shader_parameter("path_points",padded)
	meadow().set_shader_parameter("path_count",mini(points.size(),24))

static func on_path(x: float, z: float, points: PackedVector2Array, width := 1.4) -> bool:
	for i in points.size()-1:
		if Geometry2D.get_closest_point_to_segment(Vector2(x,z),points[i],points[i+1]).distance_to(Vector2(x,z)) < width:
			return true
	return false


func _ready() -> void:
	rebuild()

func refresh() -> void:
	if rendered_pins!=pins:
		for child in get_children():
			remove_child(child)
			child.queue_free()
		rebuild()

func rebuild() -> void:
	rendered_pins = pins.duplicate()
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
	mesh.surface_set_material(0, meadow())
	var ground_mesh := MeshInstance3D.new()
	ground_mesh.mesh = mesh
	add_child(ground_mesh)
	var collider := CollisionShape3D.new()
	collider.shape = mesh.create_trimesh_shape()
	add_child(collider)
