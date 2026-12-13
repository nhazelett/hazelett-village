extends StaticBody3D

const Valley = preload("res://world/valley.gd")
const Areas = preload("res://world/world_areas.gd")
const HALF_SIZE := Valley.HALF_SIZE
const GRID := 2.0
const TILE := 32 # cells per terrain tile
const CELL_COUNT := int(2.0*HALF_SIZE/GRID)
static var plot_cells := {}
static var tile_indices := PackedInt32Array()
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
		_index_plots()
	for center: Vector2 in plot_cells.get(Vector2i(floori(x/32),floori(z/32)),[]):
		var gap := maxf(absf(x-center.x),absf(z-center.y))
		if gap < 23.0:
			var level := Valley.elevation(center.x,center.y,relief(center.x,center.y))
			height = lerpf(level,height,smoothstep(15,23,gap))
	return height


static func _index_plots() -> void:
	for ring: Dictionary in plot_catalog.bounds:
		for i in int(ring.count):
			var center := (Vector2.RIGHT.rotated(TAU*i/float(ring.count))*float(ring.radius)).round()
			for cx in range(floori((center.x-23)/32),floori((center.x+23)/32)+1):
				for cz in range(floori((center.y-23)/32),floori((center.y+23)/32)+1):
					var cell := Vector2i(cx,cz)
					if not plot_cells.has(cell):
						plot_cells[cell] = []
					plot_cells[cell].append(center)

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
		_meadow.set_shader_parameter("detail",preload("res://world/sky/ground_detail.png"))
		var trail := Areas.trail()
		_meadow.set_shader_parameter("trail_count",trail.size())
		var trail_box := Areas.trail_bounds(trail)
		_meadow.set_shader_parameter("trail_bounds",Vector4(trail_box.position.x,trail_box.position.y,trail_box.end.x,trail_box.end.y))
		trail.resize(24)
		_meadow.set_shader_parameter("trail_points",trail)
		_meadow.set_shader_parameter("trail_width",Areas.woods.path_width)
		_meadow.set_shader_parameter("wood_bounds",Vector4(Areas.bounds.position.x,Areas.bounds.position.y,Areas.bounds.end.x,Areas.bounds.end.y))
		_meadow.set_shader_parameter("wood_edge",Areas.woods.forest.edge_blend)
		_meadow.set_shader_parameter("wood_tint",Color(Areas.woods.forest.soil_tint))
		var lanes := lane_segments()
		_meadow.set_shader_parameter("lane_count",mini(lanes.size(),64))
		lanes.resize(64)
		_meadow.set_shader_parameter("lane_segs",lanes)
	return _meadow

## Footpaths from land.json as (ax, az, bx, bz) segments for the meadow shader,
## each authored leg split once along a Catmull-Rom curve so bends look worn in.
static var _lanes := PackedVector4Array()
static func lane_segments() -> PackedVector4Array:
	if not _lanes.is_empty():
		return _lanes
	var land: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Valley.LAND_PATH))
	for path: Dictionary in land.get("paths", []):
		var pts: Array[Vector2] = []
		for p: Array in path.points:
			pts.append(Vector2(p[0],p[1]))
		var smooth: Array[Vector2] = [pts[0]]
		for i in pts.size()-1:
			var a := pts[maxi(i-1,0)]
			var d := pts[mini(i+2,pts.size()-1)]
			var mid := pts[i].lerp(pts[i+1],.5)*1.125-(a+d)*.0625
			smooth.append_array([mid,pts[i+1]])
		for i in smooth.size()-1:
			_lanes.append(Vector4(smooth[i].x,smooth[i].y,smooth[i+1].x,smooth[i+1].y))
	return _lanes

static var _lane_cells := {}
## True within `width` metres (up to 4) of a land.json footpath.
static func on_lane(x: float, z: float, width := 1.2) -> bool:
	if _lane_cells.is_empty():
		_lane_cells[Vector2i(9999,9999)] = []
		for seg: Vector4 in lane_segments():
			var box := Rect2(Vector2(seg.x,seg.y),Vector2.ZERO).expand(Vector2(seg.z,seg.w)).grow(4.0)
			for cx in range(floori(box.position.x/16.0),floori(box.end.x/16.0)+1):
				for cz in range(floori(box.position.y/16.0),floori(box.end.y/16.0)+1):
					if not _lane_cells.has(Vector2i(cx,cz)):
						_lane_cells[Vector2i(cx,cz)] = []
					_lane_cells[Vector2i(cx,cz)].append(seg)
	var p := Vector2(x,z)
	for seg: Vector4 in _lane_cells.get(Vector2i(floori(x/16.0),floori(z/16.0)),[]):
		var a := Vector2(seg.x,seg.y)
		var b := Vector2(seg.z,seg.w)
		if p.distance_to(Geometry2D.get_closest_point_to_segment(p,a,b)) < width:
			return true
	return false

static var wagon_path := PackedVector2Array()

static func set_paths(points: PackedVector2Array) -> void:
	wagon_path = points.slice(0,24)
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
	if plot_cells.is_empty():
		_index_plots()
	if tile_indices.is_empty():
		var stride := TILE+1
		tile_indices.resize(TILE*TILE*6)
		for z in TILE:
			for x in TILE:
				var i := z*stride+x
				var face := (z*TILE+x)*6
				tile_indices[face] = i
				tile_indices[face+1] = i+1
				tile_indices[face+2] = i+stride
				tile_indices[face+3] = i+1
				tile_indices[face+4] = i+stride+1
				tile_indices[face+5] = i+stride
	# Workers only sample numeric arrays. The main thread creates and attaches
	# all rendering and physics resources after every tile is complete.
	var tiles: Array[Array] = []
	var across := ceili(float(CELL_COUNT)/TILE)
	tiles.resize(across*across)
	var build_tile := func(index: int) -> void:
		var x := (index%across)*TILE*GRID-HALF_SIZE
		var z := floori(float(index)/across)*TILE*GRID-HALF_SIZE
		tiles[index] = _tile_arrays(Vector2(x,z))
	var task := WorkerThreadPool.add_group_task(build_tile,tiles.size(),mini(4,OS.get_processor_count()))
	WorkerThreadPool.wait_for_group_task_completion(task)
	for tile in tiles:
		_mount_tile(tile)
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

static func _tile_arrays(origin: Vector2) -> Array:
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var stride := TILE+1
	for z in stride:
		var pz := origin.y+z*GRID
		var channel := Valley.channel(pz)
		var width := Valley.width(pz)
		for x in stride:
			var px := origin.x+x*GRID
			vertices.append(Vector3(px,vertex_height(px,pz),pz))
			var bank := absf(px-channel)-width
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
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = tile_indices
	arrays[Mesh.ARRAY_COLOR] = colors
	return arrays

func _mount_tile(arrays: Array) -> void:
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
	# Ponds (land.json): a flat disc a little wider than the water; the banks hide its rim.
	for pond: Vector4 in Valley.ponds():
		var middle := Vector3(pond.x,pond.w,pond.y)
		var reach := pond.z+3.0
		for i in 40:
			for a: float in [0.0,float(i)/40.0,float(i+1)/40.0]:
				surface.set_color(Color(.35,0,0))
				surface.set_normal(Vector3.UP)
				if a == 0.0:
					surface.add_vertex(middle)
				else:
					surface.add_vertex(middle+Vector3(cos(a*TAU),0,sin(a*TAU))*reach)
	var water := MeshInstance3D.new()
	water.mesh = surface.commit()
	var material := ShaderMaterial.new()
	material.shader = preload("res://world/river.gdshader")
	water.material_override = material
	water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(water)
