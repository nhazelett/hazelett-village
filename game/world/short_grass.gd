extends Node3D
## Cosmetic only. Keep a five-by-five window of small batches around this
## viewport. The outer blades have faded before their batch is recycled.
const Ground = preload("res://world/ground.gd")
const Fixtures = preload("res://world/fixture_sites.gd")
const Shapes = preload("res://world/forest_meshes.gd")
const TILE := 8
const RADIUS := 2
const SPACING := .5
const CLUMP_RADIUS := .46
var batches := {}
var center := Vector2i(1000,1000)
var mesh: ArrayMesh
var roots: ImageTexture
var root_mask: Image # Keep the same R8 field for footfalls, without reading back the texture.
var road := PackedVector2Array()
var road_box := Rect2()
var trail := Ground.Areas.trail()
var trail_box := Ground.Areas.trail_bounds(trail)

func _ready() -> void:
	mesh = Shapes.short_grass()
	var material := ShaderMaterial.new()
	material.shader = preload("res://world/sky/short_grass.gdshader")
	for key in ["detail","wood_bounds","wood_edge","wood_tint"]:
		material.set_shader_parameter(key,Ground.meadow().get_shader_parameter(key))
	mesh.surface_set_material(0,material)

# Pine duff stays around the stump during regrowth. Stamp the permanent sites
# once per world layout, excluding suppressed trees on reserved land. One
# greyscale mask covers the entire valley, shared by blades and soil.
func paint_roots(world, clearance: Fixtures.Clearance) -> void:
	const DENSITY := 2
	var size := roundi(Ground.HALF_SIZE*2*DENSITY)
	var mask := Image.create(size,size,false,Image.FORMAT_RGBA8)
	mask.fill(Color.BLACK)
	var brushes := {}
	for record: Dictionary in world.objects.values():
		if record.kind != "pine" or Fixtures.resource_blocked(world,record,clearance):
			continue
		var radius := clampi(roundi(float(record.scale)*2.0*DENSITY),3,9)
		if not brushes.has(radius):
			var stamp := Image.create(radius*2+1,radius*2+1,false,Image.FORMAT_RGBA8)
			for x in range(-radius,radius+1):
				for y in range(-radius,radius+1):
					var fade := 1.0-smoothstep(.0,float(radius),Vector2(x,y).length())
					stamp.set_pixel(x+radius,y+radius,Color(1,1,1,fade))
			brushes[radius] = stamp
		var brush: Image = brushes[radius]
		var p := Vector2(record.pos[0],record.pos[2])
		var at := Vector2i((p+Vector2.ONE*Ground.HALF_SIZE)*DENSITY)
		mask.blend_rect(brush,Rect2i(Vector2i.ZERO,brush.get_size()),at-Vector2i.ONE*radius)
	mask.convert(Image.FORMAT_R8)
	root_mask = mask
	if roots:
		roots.update(mask)
		return
	roots = ImageTexture.create_from_image(mask)
	for mat: ShaderMaterial in [mesh.surface_get_material(0),Ground.meadow()]:
		mat.set_shader_parameter("roots",roots)
		mat.set_shader_parameter("valley_size",Ground.HALF_SIZE*2)

func invalidate(at := Vector3.INF) -> void:
	# A pickup or a build can change several adjacent tiles. Discard only
	# those, and sample the current clearance and foundations on the next poll.
	for cell: Vector2i in batches.keys():
		if not at.is_finite() or Rect2(Vector2(cell)*TILE,Vector2.ONE*TILE).grow(4.0).has_point(Vector2(at.x,at.z)):
			_drop(cell)
	center = Vector2i(1000,1000)

func _drop(cell: Vector2i) -> void:
	if batches[cell]:
		batches[cell].queue_free()
	batches.erase(cell)

func follow(eye: Vector3, world) -> void:
	var next := Vector2i(floori(eye.x/TILE),floori(eye.z/TILE))
	if road != Ground.wagon_path:
		road = Ground.wagon_path
		road_box = Ground.Areas.trail_bounds(road) if not road.is_empty() else Rect2()
		invalidate()
	if next == center:
		return
	center = next
	for old: Vector2i in batches.keys():
		var offset := (center-old).abs()
		if maxi(offset.x,offset.y)>RADIUS:
			_drop(old)
	var clearance := Fixtures.clearance(world) if world else null
	for x in range(center.x-RADIUS,center.x+RADIUS+1):
		for z in range(center.y-RADIUS,center.y+RADIUS+1):
			var cell := Vector2i(x,z)
			if batches.has(cell) or mini(x,z)*TILE < -Ground.HALF_SIZE or maxi(x,z)*TILE >= Ground.HALF_SIZE:
				continue
			batches[cell] = _tile(cell,clearance)

func _keep(p: Vector2, clearance: Fixtures.Clearance) -> bool:
	if p.length_squared() < 7.25*7.25:
		return false
	if absf(p.x-Ground.Valley.channel(p.y)) < Ground.Valley.width(p.y)+1.35:
		return false
	if Ground.Valley.pond_at(p.x,p.y,1.5) >= 0:
		return false
	if p.length_squared() > 3600.0 and Ground.on_lane(p.x,p.y,1.05):
		return false
	if road_box.has_point(p) and Ground.on_path(p.x,p.y,road,1.26):
		return false
	if trail_box.has_point(p) and Ground.on_path(p.x,p.y,trail,Ground.Areas.woods.path_width):
		return false
	var extent := Vector2.ONE * CLUMP_RADIUS
	return not clearance or not clearance.blocks(Rect2(p-extent,extent*2))

func _tile(cell: Vector2i, clearance: Fixtures.Clearance) -> MultiMeshInstance3D:
	var dice := RandomNumberGenerator.new()
	dice.seed = 37411 + (cell.x+40)*81 + cell.y+40
	var poses: Array[Transform3D] = []
	var origin := Vector2(cell)*TILE
	# One set of corner samples per terrain quad. The two gradients follow
	# Ground.height_at's triangle split, so a fan lies flat even on a bank.
	var grid := Ground.GRID
	var rows := roundi(grid/SPACING)
	for x in roundi(TILE/grid):
		for z in roundi(TILE/grid):
			var a := origin + Vector2(x,z)*grid
			var h := Ground.vertex_height(a.x,a.y)
			var east := Ground.vertex_height(a.x+grid,a.y)
			var south := Ground.vertex_height(a.x,a.y+grid)
			var far := Ground.vertex_height(a.x+grid,a.y+grid)
			var low := Vector2(east-h,south-h)/grid
			var high := Vector2(far-south,far-east)/grid
			for i in rows:
				for j in rows:
					var uv := (Vector2(i,j)+Vector2(dice.randf(),dice.randf()))*SPACING
					var p := a+uv
					var yaw := dice.randf()*TAU
					var height := dice.randf_range(.53,1.22)
					if not _keep(p,clearance):
						continue
					var upper := uv.x+uv.y > grid
					var slope := high if upper else low
					var y := far + high.dot(uv-Vector2.ONE*grid) if upper else h+low.dot(uv)
					var basis := Basis(Vector3(1,slope.x,0), Vector3.UP*height, Vector3(0,slope.y,1))
					poses.append(Transform3D(basis*Basis(Vector3.UP,yaw),Vector3(p.x,y,p.y)))
	if poses.is_empty():
		return null
	var instances := MultiMesh.new()
	instances.transform_format = MultiMesh.TRANSFORM_3D
	instances.mesh = mesh
	instances.instance_count = poses.size()
	for i in poses.size():
		instances.set_instance_transform(i,poses[i])
	var batch := MultiMeshInstance3D.new()
	batch.multimesh = instances
	batch.visibility_range_end = 22.0
	batch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(batch)
	return batch
