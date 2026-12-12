extends Node3D
## Valley landmarks (Old Watchtower, Old Mill, Old Well, Giant Oak) and the
## fingerposts from world/data/land.json. Local scenery, same on every copy, so
## nothing here is networked or saved. The map draws the same rows.
const Props = preload("res://world/evening/evening_props.gd")
const Ground = preload("res://world/ground.gd")
const TrailSigns = preload("res://world/trail_signs.gd")
const PATH := "res://world/data/land.json"
static var land: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(PATH))

func _ready() -> void:
	for row: Dictionary in land.get("landmarks", []):
		var mark := build(row)
		if mark:
			add_child(mark)
	for row: Dictionary in land.get("posts", []):
		add_child(TrailSigns.build(row))

## Lowest ground under the footprint, so a building never floats on a slope.
static func base_height(x: float, z: float, radius: float) -> float:
	var low := Ground.height_at(x, z)
	for i in 8:
		var a := TAU * i / 8.0
		low = minf(low, Ground.height_at(x + cos(a) * radius, z + sin(a) * radius))
	return low

static func build(row: Dictionary) -> Node3D:
	var scene := load(str(row.model)) as PackedScene
	if scene == null:
		push_warning("Landmark model missing: %s" % row.model)
		return null
	var root := Node3D.new()
	root.name = "Landmark_" + str(row.id)
	var x := float(row.at[0])
	var z := float(row.at[1])
	var footprint := 2.0
	var collider: Dictionary = row.get("collider", {})
	if collider.has("box"):
		footprint = maxf(float(collider.box[0]), float(collider.box[2])) * .5
	elif collider.has("cylinder"):
		footprint = float(collider.cylinder[0])
	# Sink a little so the base meets the grass on uneven ground.
	root.position = Vector3(x, base_height(x, z, footprint) - .15, z)
	root.rotation.y = float(row.get("yaw", 0.0))
	var model := scene.instantiate() as Node3D
	model.name = "Model"
	root.add_child(model)
	# Meshy exports are centred and about 1 m on the longest side: scale to the
	# planned height and stand the model on the ground.
	var box := mesh_bounds(model)
	if box.size.y > 0.0:
		var scale := float(row.get("height", 4.0)) / box.size.y
		model.scale = Vector3.ONE * scale
		model.position = Vector3(-box.get_center().x, -box.position.y, -box.get_center().z) * scale
	var body := StaticBody3D.new()
	body.name = "Collision"
	body.collision_layer = 5
	root.add_child(body)
	if collider.has("box"):
		var size := Vector3(float(collider.box[0]), float(collider.box[1]), float(collider.box[2]))
		Props.box_collider(body, Vector3.UP * size.y * .5, size)
	elif collider.has("cylinder"):
		var shape := CylinderShape3D.new()
		shape.radius = float(collider.cylinder[0])
		shape.height = float(collider.cylinder[1])
		var holder := CollisionShape3D.new()
		holder.shape = shape
		holder.position.y = shape.height * .5
		body.add_child(holder)
	return root

static func mesh_bounds(node: Node) -> AABB:
	var out := AABB()
	var first := true
	for mesh: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
		var local := mesh.get_aabb()
		var walk: Node = mesh
		var xf := Transform3D.IDENTITY
		while walk != node and walk is Node3D:
			xf = (walk as Node3D).transform * xf
			walk = walk.get_parent()
		local = xf * local
		out = local if first else out.merge(local)
		first = false
	return out
