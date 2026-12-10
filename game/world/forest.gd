extends Node3D

const Ground = preload("res://world/ground.gd")
const Shapes = preload("res://world/forest_meshes.gd")
const Fixtures = preload("res://world/fixture_sites.gd")
const CELL_SIZE := 8.0
var scatter_cells := {}
var rng := RandomNumberGenerator.new()


func _ready() -> void:
	# Resume the decorative sequence after the original M1 pine and boulder placements.
	rng.seed = 140173
	rng.state = -3578249051863976533
	var rock := Shapes.boulder()
	var grass: Array[Transform3D] = []
	var gravel: Array[Transform3D] = []
	for i in 2700:
		var p := Vector2(rng.randf_range(-30,30), rng.randf_range(-30,30))
		var path := absf(p.x - 1.8 * sin(p.y * 0.18) - 0.2 * p.y)
		if p.length() < 2.8 or path < 0.8:
			if i % 3 == 0:
				gravel.append(_placement(p, rng.randf_range(0.08,0.22)))
		else:
			grass.append(_placement(p, rng.randf_range(0.55,1.18)))
	_batch(Shapes.tuft(), grass)
	_batch(rock, gravel)
	_backdrop()


func _placement(p: Vector2, s: float) -> Transform3D:
	var height := Ground.height_at(p.x, p.y) if maxf(absf(p.x), absf(p.y)) <= Ground.HALF_SIZE else -1.5
	return Transform3D(Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3.ONE * s), Vector3(p.x, height, p.y))


func _batch(mesh: Mesh, transforms: Array[Transform3D]) -> void:
	var instances := MultiMesh.new()
	instances.transform_format = MultiMesh.TRANSFORM_3D
	instances.mesh = mesh
	instances.instance_count = transforms.size()
	var mesh_bounds := mesh.get_aabb()
	for i in transforms.size():
		var pose := transforms[i]
		instances.set_instance_transform(i, pose)
		var box := pose * mesh_bounds
		var area := Rect2(box.position.x,box.position.z,box.size.x,box.size.z)
		var cell := Vector2i((area.get_center()/CELL_SIZE).floor())
		if not scatter_cells.has(cell):
			scatter_cells[cell] = []
		scatter_cells[cell].append({"batch":instances,"index":i,"pose":pose,"area":area,"hidden":false})
	var batch := MultiMeshInstance3D.new()
	batch.multimesh = instances
	add_child(batch)


## Decorative path gravel and tufts use the same clearance as world-layer items.
## Keep the seeded poses and update just the cells near an edited building.
func refresh_scatter(world, at := Vector3.INF) -> void:
	var cells := []
	if at.is_finite():
		var cell := Vector2i((Vector2(at.x,at.z)/CELL_SIZE).floor())
		for x in range(-1,2):
			for z in range(-1,2):
				cells.append(cell+Vector2i(x,z))
	else:
		cells = scatter_cells.keys()
	for cell: Vector2i in cells:
		for entry: Dictionary in scatter_cells.get(cell,[]):
			var pose: Transform3D = entry.pose
			var new_height := Ground.height_at(pose.origin.x,pose.origin.z) if not at.is_finite() else pose.origin.y
			var moved := not is_equal_approx(new_height,pose.origin.y)
			if moved:
				pose.origin.y = new_height
				entry.pose = pose
			var blocked := Fixtures.ground_blocked(world,pose.origin,entry.area)
			if moved or entry.hidden != blocked:
				entry.hidden = blocked
				var transform := Transform3D(Basis.from_scale(Vector3.ZERO),pose.origin) if blocked else pose
				entry.batch.set_instance_transform(entry.index,transform)

func _backdrop() -> void:
	var st := Shapes.surface()
	for layer in 2:
		var bases: Array[Vector3] = []
		var slopes: Array[Vector3] = []
		var peaks: Array[Vector3] = []
		for i in 72:
			var a := TAU * i / 72.0
			var dir := Vector3(sin(a), 0, cos(a))
			var radius := 115.0 + layer * 42.0
			var h := 9.0 + layer * 7.0 + 6.0 * sin(a * 5.0 + layer) + 3.0 * cos(a * 11.0) + rng.randf_range(-2,2)
			bases.append(dir * 82.0 - Vector3.UP * 3)
			slopes.append(dir * (radius - 8.0) + Vector3.UP * h * 0.36)
			peaks.append(dir * radius + Vector3.UP * h)
		var tint := Color("#464859") if layer == 0 else Color("#66647a")
		for i in 72:
			var j := (i + 1) % 72
			Shapes.facet(st, bases[i], bases[j], slopes[j], -bases[i], tint.darkened(0.22))
			Shapes.facet(st, bases[i], slopes[j], slopes[i], -bases[i], tint)
			Shapes.facet(st, slopes[i], slopes[j], peaks[i], -slopes[i], tint)
			Shapes.facet(st, slopes[j], peaks[j], peaks[i], -slopes[i], tint.lightened(0.06))
	var hills := MeshInstance3D.new()
	hills.mesh = Shapes.finish(st)
	add_child(hills)
