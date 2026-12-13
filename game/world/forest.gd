extends Node3D

const Ground = preload("res://world/ground.gd")
const Shapes = preload("res://world/forest_meshes.gd")
const Fixtures = preload("res://world/fixture_sites.gd")
const Nature = preload("res://world/nature_meshes.gd")
const CELL_SIZE := 8.0
const CHUNK := 32
const StepMarks = preload("res://world/step_marks.gd")
var marks: StepMarks
var grass := preload("res://world/short_grass.gd").new()
var scatter_cells := {}
var meshes := {}
var streamed := {}
var world_state
var _clearance: Fixtures.Clearance
var _pins := {}
var _deeds: Array[Rect2] = []
var last_cell := Vector2i(1000,1000)
var poll := 0.0
var road := PackedVector2Array()
var trail := Ground.Areas.trail()
var trail_box := Ground.Areas.trail_bounds(trail)
var rng := RandomNumberGenerator.new()


func _ready() -> void:
	# Resume the decorative sequence after the original M1 pine and boulder placements.
	rng.seed = 140173
	rng.state = -3578249051863976533
	# A10 (Nick): no decorative stones that can't be picked up; plants cover the
	# whole village and stay off the wagon road and the Hearth clearing.
	var chain: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://world/data/chains/bramble.json"))
	for pair: Array in chain.get("track",[]):
		road.append(Vector2(pair[0],pair[1]))
	add_child(grass)
	if DisplayServer.get_name() != "headless":
		marks = StepMarks.new()
		add_child(marks)
		marks.bind_grass(grass.mesh.surface_get_material(0))
	# Keep seeded accents separate from the denser, near-camera grass.
	meshes = {
		"sorrel": Shapes.sorrel(),
		"daisy": Shapes.flower_clump(5, Color("#f4f1e6")), "buttercup": Shapes.flower_clump(7, Color("#f5cc3a")),
		"bluebell": Shapes.flower_clump(9, Color("#8c7be0")), "fern": Shapes.fern(3)}
	var places := {}
	for key in meshes:
		places[key] = [] as Array[Transform3D]
	var sway := ShaderMaterial.new()
	sway.shader = preload("res://world/sky/grass_sway.gdshader")
	var woods := Ground.Areas.bounds
	sway.set_shader_parameter("wood_bounds",Vector4(woods.position.x,woods.position.y,woods.end.x,woods.end.y))
	sway.set_shader_parameter("wood_edge",Ground.Areas.woods.forest.edge_blend)
	for i in 11000:
		var p := Vector2(rng.randf_range(-62,62), rng.randf_range(-62,62))
		var s := rng.randf_range(0.8,1.5)
		var pick := rng.randf()
		# Nick 2026-12-10: the Hearth area stays open for a dozen-plus villagers.
		if p.length() < 12.5 or Ground.on_path(p.x,p.y,road,1.5):
			continue
		# Flowers gather in drifts instead of sprinkling evenly.
		var drift := sin(p.x*.11+1.3)*cos(p.y*.09-.4)
		var key := "sorrel"
		if drift > .3 and pick < .5:
			key = ["daisy","buttercup","bluebell"][int(absf(p.x*.07+p.y*.05))%3]
		elif p.length() > 34 and pick > .86:
			key = "fern"
		elif pick < .34:
			# Less broadleaf cover in town. Keep the yaw draw so future
			# flower and fern positions do not move.
			rng.randf()
			continue
		places[key].append(_placement(p, s))
	for key in meshes:
		var mesh: ArrayMesh = meshes[key]
		mesh.surface_set_material(0, sway)
		_batch(mesh, places[key])
	meshes["bush"] = Nature.bush()
	_bushes(road)
	_backdrop()
	_pins = Ground.pins.duplicate()
	_deeds = Ground.old_deeds.duplicate()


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
	var chunks := {}
	for pose in transforms:
		var cell := Vector2i(floori(pose.origin.x/CHUNK),floori(pose.origin.z/CHUNK))
		if not chunks.has(cell):
			chunks[cell] = [] as Array[Transform3D]
		chunks[cell].append(pose)
	for cell: Vector2i in chunks:
		_draw_batch(mesh,chunks[cell],self)

func _draw_batch(mesh: Mesh, transforms: Array[Transform3D], parent: Node3D) -> void:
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
		var cell := Vector2i((Vector2(pose.origin.x,pose.origin.z)/CELL_SIZE).floor())
		if not scatter_cells.has(cell):
			scatter_cells[cell] = []
		var outer := parent!=self
		var hidden := outer and _clearance!=null and _clearance.blocks(area)
		if hidden:
			instances.set_instance_transform(i,Transform3D(Basis.from_scale(Vector3.ZERO),pose.origin))
		scatter_cells[cell].append({"batch":instances,"index":i,"pose":pose,"area":area,"hidden":hidden,"outer":outer})
	var batch := MultiMeshInstance3D.new()
	batch.multimesh = instances
	batch.visibility_range_end = 54.0 if mesh != meshes.get("bush") else 72.0
	batch.visibility_range_end_margin = 3
	batch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(batch)


## Decorative plants use the same clearance as world-layer items.
## Keep the seeded poses and update just the cells near an edited building.
func refresh_scatter(world, at := Vector3.INF) -> void:
	world_state = world
	grass.invalidate(at)
	poll = 0.0
	var terrain_changed := _pins!=Ground.pins or _deeds!=Ground.old_deeds
	var clearance := Fixtures.clearance(world) if not at.is_finite() else null
	if clearance and DisplayServer.get_name()!="headless":
		grass.paint_roots(world,clearance)
		marks.roots = grass.root_mask
	if terrain_changed and not at.is_finite():
		_pins = Ground.pins.duplicate()
		_deeds = Ground.old_deeds.duplicate()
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
			var new_height := Ground.height_at(pose.origin.x,pose.origin.z) if terrain_changed and not at.is_finite() else pose.origin.y
			var moved := not is_equal_approx(new_height,pose.origin.y)
			if moved:
				pose.origin.y = new_height
				entry.pose = pose
			var blocked := clearance.blocks(entry.area) if clearance else Fixtures.ground_blocked(world,pose.origin,entry.area)
			if moved or entry.hidden != blocked:
				entry.hidden = blocked
				var transform := Transform3D(Basis.from_scale(Vector3.ZERO),pose.origin) if blocked else pose
				entry.batch.set_instance_transform(entry.index,transform)

# Keep resident only the cells surrounding the camera. Each cell has a private
# seed so travelling away and back restores exactly the same plants.
func _process(delta: float) -> void:
	poll -= delta
	if poll>0:
		return
	poll = .20
	var cam := get_viewport().get_camera_3d()
	if not cam:
		return
	if DisplayServer.get_name()!="headless":
		grass.follow(cam.global_position,world_state)
	var center := Vector2i(floori(cam.global_position.x/CHUNK),floori(cam.global_position.z/CHUNK))
	if center==last_cell:
		return
	last_cell = center
	_clearance = Fixtures.clearance(world_state) if world_state else null
	for cell: Vector2i in streamed.keys():
		if absi(center.x-cell.x)>2 or absi(center.y-cell.y)>2:
			streamed[cell].queue_free()
			streamed.erase(cell)
			for dx in 4:
				for dz in 4:
					var key := cell*4+Vector2i(dx,dz)
					# Border cells can contain a few original village plants.
					var keep := []
					for e: Dictionary in scatter_cells.get(key,[]):
						if not e.get("outer",false):
							keep.append(e)
					if keep.is_empty():
						scatter_cells.erase(key)
					else:
						scatter_cells[key] = keep
	for dx in range(-2,3):
		for dz in range(-2,3):
			var cell := center+Vector2i(dx,dz)
			if cell.x < -10 or cell.y < -10 or cell.x >= 10 or cell.y >= 10 or streamed.has(cell):
				continue
			if cell.x in [-1,0] and cell.y in [-1,0]:
				continue
			_outer(cell)
	_clearance = null

func _outer(cell: Vector2i) -> void:
	var holder := Node3D.new()
	add_child(holder)
	streamed[cell] = holder
	var dice := RandomNumberGenerator.new()
	dice.seed = 18000+(cell.x+10)*21+cell.y+10
	var places := {}
	var keys := ["daisy","buttercup","bluebell","fern","bush","sorrel"]
	for k in keys:
		places[k] = [] as Array[Transform3D]
	for i in 135:
		var p := (Vector2(cell)+Vector2(dice.randf(),dice.randf()))*CHUNK
		if maxf(absf(p.x),absf(p.y)) < 62 or absf(p.x-Ground.Valley.channel(p.y)) < Ground.Valley.width(p.y)+1:
			continue
		if Ground.Valley.pond_at(p.x,p.y,1.0) >= 0:
			continue
		if p.x<76 and absf(p.y)<12 and Ground.on_path(p.x,p.y,road,2.2):
			continue
		if trail_box.has_point(p) and Ground.on_path(p.x,p.y,trail,Ground.Areas.woods.path_width):
			continue
		var choice := dice.randf()
		var k := "sorrel"
		if choice>.89:
			k = "bush" if choice>.96 else "fern"
		elif choice>.65 and sin(p.x*.09)*cos(p.y*.12)>.22:
			k = keys[posmod(cell.x+cell.y,3)]
		var position3 := Vector3(p.x,Ground.height_at(p.x,p.y),p.y)
		var scale_factor := dice.randf_range(.8,1.5)
		places[k].append(Transform3D(Basis(Vector3.UP,dice.randf_range(0,TAU)).scaled(Vector3.ONE*scale_factor),position3))
	for k in keys:
		if not places[k].is_empty():
			_draw_batch(meshes[k],places[k],holder)

func _backdrop() -> void:
	# Mountains and clouds live in sky_dressing.gd (A8) so the sky driver can tint them.
	add_child(preload("res://world/sky/sky_dressing.gd").new())
