extends StaticBody3D

const Valley = preload("res://world/valley.gd")
const HALF_SIZE := Valley.HALF_SIZE
const GRID := 2.0
const TILE := 32 # cells per terrain tile
const CELL_COUNT := int(2.0*HALF_SIZE/GRID)
static var plot_cells := {}
static var plot_catalog: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://world/data/mayor_morning.json"))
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
static var old_deeds: Array[Rect2] = []
var rendered_deeds: Array[Rect2] = []

static func set_deeds(claims: Dictionary) -> void:
	old_deeds.clear()
	for claim: Dictionary in claims.values():
		var r: Array = claim.rect
		var area := Rect2(r[0],r[1],r[2]-r[0],r[3]-r[1])
		if area.get_center().length() < 75.0:
			old_deeds.append(area)

static func preserve_foundations(preserved: Dictionary, changes: Dictionary) -> void:
	for edit: Dictionary in changes.values():
		var part: Dictionary = edit.get("fields",{})
		if edit.op!="add" or part.get("kind")!="building" or int(part.get("level",0))!=0:
			continue
		var p: Array = part.pos
		for ix in range(floori((p[0]-2.7)/GRID),ceili((p[0]+2.7)/GRID)+1):
			for iz in range(floori((p[2]-2.7)/GRID),ceili((p[2]+2.7)/GRID)+1):
				var x := ix*GRID
				var z := iz*GRID
				var key := vertex_key(x,z)
				if not preserved.has(key):
					preserved[key] = original_meadow(x,z)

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

static func original_meadow(x: float, z: float) -> float:
	var zone: Dictionary = catalog.village
	var distance := Vector2(x-zone.center[0],z-zone.center[1]).length()
	# A triangle under the boundary can use a vertex one cell diagonal beyond
	# it. Keep all such vertices on the same profile when boundary stones grow.
	var blend_start := float(zone.radius)+GRID*sqrt(2.0)
	var wild := smoothstep(blend_start,blend_start+12.0,distance)
	return relief(x,z)*lerpf(.16,1.0,wild)

static func meadow_vertex(x: float,z: float) -> float:
	var base := original_meadow(x,z)
	var distance := Vector2(x,z).length()
	if distance <= 80:
		for deed in old_deeds:
			var delta := (Vector2(x,z)-deed.get_center()).abs()-deed.size*.5
			var gap := maxf(delta.x,delta.y)
			if gap<7:
				return lerpf(relief(x,z)*.16,base,smoothstep(3,7,gap))
		return base
	var height := Valley.elevation(x,z,base)
	# Let the banks join the channel without lifting its bed toward a plot.
	if absf(x-Valley.channel(z)) < Valley.width(z)+4:
		return height
	if plot_cells.is_empty():
		for ring: Dictionary in plot_catalog.bounds:
			for i in int(ring.count):
				var center := (Vector2.RIGHT.rotated(TAU*i/float(ring.count))*float(ring.radius)).round()
				for cx in range(floori((center.x-23)/32),floori((center.x+23)/32)+1):
					for cz in range(floori((center.y-23)/32),floori((center.y+23)/32)+1):
						var cell := Vector2i(cx,cz)
						if not plot_cells.has(cell):
							plot_cells[cell] = []
						plot_cells[cell].append(center)
	for center: Vector2 in plot_cells.get(Vector2i(floori(x/32),floori(z/32)),[]):
		var gap := maxf(absf(x-center.x),absf(z-center.y))
		if gap < 23.0:
			var level := Valley.elevation(center.x,center.y,relief(center.x,center.y))
			height = lerpf(level,height,smoothstep(15,23,gap))
	return height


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
	if rendered_pins!=pins or rendered_deeds!=old_deeds:
		for child in get_children():
			remove_child(child)
			child.queue_free()
		rebuild()

func rebuild() -> void:
	rendered_pins = pins.duplicate()
	rendered_deeds = old_deeds.duplicate()
	# Shared vertices within each 64 m tile keep the draw and collision meshes
	# identical. A tile can be rejected by the camera independently of its neighbours.
	for iz in range(0,CELL_COUNT,TILE):
		for ix in range(0,CELL_COUNT,TILE):
			_tile(Vector2(-HALF_SIZE+ix*GRID,-HALF_SIZE+iz*GRID))
	_foothills()
	_river()
	for axis in [Vector3.RIGHT,Vector3.BACK]:
		for sign_value in [-1,1]:
			var wall := CollisionShape3D.new()
			var shape := BoxShape3D.new()
			shape.size = Vector3(2,120,2*HALF_SIZE+4) if axis==Vector3.RIGHT else Vector3(2*HALF_SIZE+4,120,2)
			wall.shape = shape
			wall.position = axis*(HALF_SIZE+1)*sign_value
			add_child(wall)

func _tile(origin: Vector2) -> void:
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var indices := PackedInt32Array()
	var colors := PackedColorArray()
	var stride := TILE+1
	for z in stride:
		for x in stride:
			var px := origin.x+x*GRID
			var pz := origin.y+z*GRID
			vertices.append(Vector3(px,vertex_height(px,pz),pz))
			var bank := absf(px-Valley.channel(pz))-Valley.width(pz)
			var grass := smoothstep(.1,3.0,bank)
			var soil := soil_color(vertices[-1])
			soil.a = grass
			colors.append(soil)
	for z in stride:
		for x in stride:
			var i := z*stride+x
			var dx := vertices[z*stride+mini(TILE,x+1)].y-vertices[z*stride+maxi(0,x-1)].y
			var dz := vertices[mini(TILE,z+1)*stride+x].y-vertices[maxi(0,z-1)*stride+x].y
			normals.append(Vector3(-dx/(GRID*(1 if x in [0,TILE] else 2)),1,-dz/(GRID*(1 if z in [0,TILE] else 2))).normalized())
			if x<TILE and z<TILE:
				indices.append_array(PackedInt32Array([i,i+1,i+stride,i+1,i+stride+1,i+stride]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = indices
	arrays[Mesh.ARRAY_COLOR] = colors
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	mesh.surface_set_material(0,meadow())
	var view := MeshInstance3D.new()
	view.mesh = mesh
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(view)
	var hit := CollisionShape3D.new()
	hit.shape = mesh.create_trimesh_shape()
	add_child(hit)

# Join the square playable valley to the circular mountains. This decorative
# apron starts at the exact last terrain vertices, outside the invisible walls.
func _foothills() -> void:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for side in 4:
		for i in CELL_COUNT:
			var corners := PackedVector3Array()
			for step in 2:
				var t := -HALF_SIZE+(i+step)*GRID
				var edge := Vector2(t,-HALF_SIZE).rotated(side*PI*.5).round()
				var y := vertex_height(edge.x,edge.y)
				var outer := edge.normalized()*1120
				corners.append(Vector3(edge.x,y,edge.y))
				corners.append(Vector3(outer.x,-55,outer.y))
			for index in [0,1,2,2,1,3]:
				surface.set_normal(Vector3.UP)
				surface.add_vertex(corners[index])
	var apron := MeshInstance3D.new()
	apron.mesh = surface.commit()
	apron.material_override = meadow()
	apron.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(apron)

func _river() -> void:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for iz in range(-int(HALF_SIZE),int(HALF_SIZE),int(GRID)):
		for corner: Vector2i in [Vector2i(-1,0),Vector2i(1,0),Vector2i(-1,2),Vector2i(1,0),Vector2i(1,2),Vector2i(-1,2)]:
			var z := float(iz+corner.y)
			surface.set_color(Color(Valley.ford(z),0,0))
			surface.set_normal(Vector3.UP)
			surface.add_vertex(Vector3(Valley.channel(z)+corner.x*(Valley.width(z)+1.8),Valley.WATER_Y,z))
	var water := MeshInstance3D.new()
	water.mesh = surface.commit()
	var material := ShaderMaterial.new()
	material.shader = preload("res://world/river.gdshader")
	water.material_override = material
	water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(water)
