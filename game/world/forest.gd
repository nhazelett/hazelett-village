extends Node3D

const Ground = preload("res://world/ground.gd")
const Shapes = preload("res://world/forest_meshes.gd")
const Fixtures = preload("res://world/fixture_sites.gd")
const Nature = preload("res://world/nature_meshes.gd")
const CELL_SIZE := 8.0
var scatter_cells := {}
var rng := RandomNumberGenerator.new()


func _ready() -> void:
	# Resume the decorative sequence after the original M1 pine and boulder placements.
	rng.seed = 140173
	rng.state = -3578249051863976533
	# A10 (Nick): no decorative stones that can't be picked up; plants cover the
	# whole village and stay off the wagon road and the Hearth clearing.
	var road := PackedVector2Array()
	var chain: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://world/data/chains/bramble.json"))
	for pair: Array in chain.get("track",[]):
		road.append(Vector2(pair[0],pair[1]))
	# A10b: lush clumps, wildflower clumps in drifts, ferns near the tree line.
	var kinds := {
		"grass_a": Shapes.grass_clump(11), "grass_b": Shapes.grass_clump(29),
		"daisy": Shapes.flower_clump(5, Color("#f4f1e6")), "buttercup": Shapes.flower_clump(7, Color("#f5cc3a")),
		"bluebell": Shapes.flower_clump(9, Color("#8c7be0")), "fern": Shapes.fern(3)}
	var places := {}
	for key in kinds:
		places[key] = [] as Array[Transform3D]
	var sway := ShaderMaterial.new()
	sway.shader = preload("res://world/sky/grass_sway.gdshader")
	for i in 11000:
		var p := Vector2(rng.randf_range(-62,62), rng.randf_range(-62,62))
		var s := rng.randf_range(0.8,1.5)
		var pick := rng.randf()
		# Nick 2026-12-10: the Hearth area stays open for a dozen-plus villagers.
		if p.length() < 12.5 or Ground.on_path(p.x,p.y,road,1.5):
			continue
		# Flowers gather in drifts instead of sprinkling evenly.
		var drift := sin(p.x*.11+1.3)*cos(p.y*.09-.4)
		var key := "grass_a" if pick < .5 else "grass_b"
		if drift > .3 and pick < .5:
			key = ["daisy","buttercup","bluebell"][int(absf(p.x*.07+p.y*.05))%3]
		elif p.length() > 34 and pick > .86:
			key = "fern"
		places[key].append(_placement(p, s))
	for key in kinds:
		var mesh: ArrayMesh = kinds[key]
		mesh.surface_set_material(0, sway)
		_batch(mesh, places[key])
	_bushes(road)
	_backdrop()


## A17: painted wild shrubs, thicker toward the tree line. Own seed, so the grass
## and flower layout above stays exactly where it was.
func _bushes(road: PackedVector2Array) -> void:
	var dice := RandomNumberGenerator.new()
	dice.seed = 1717
	var poses: Array[Transform3D] = []
	for i in 900:
		var p := Vector2(dice.randf_range(-62,62), dice.randf_range(-62,62))
		var keep := clampf((p.length() - 16.0) / 26.0, 0.0, 1.0) * 0.55
		var size := dice.randf_range(0.7, 1.35)
		if dice.randf() > keep or Ground.on_path(p.x,p.y,road,2.2):
			continue
		var height := Ground.height_at(p.x, p.y) if maxf(absf(p.x), absf(p.y)) <= Ground.HALF_SIZE else -1.5
		poses.append(Transform3D(Basis(Vector3.UP, dice.randf_range(0.0, TAU)).scaled(Vector3(size, size * dice.randf_range(0.75, 1.0), size)), Vector3(p.x, height - 0.05, p.y)))
	_batch(Nature.bush(), poses)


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
	# Mountains and clouds live in sky_dressing.gd (A8) so the sky driver can tint them.
	add_child(preload("res://world/sky/sky_dressing.gd").new())
