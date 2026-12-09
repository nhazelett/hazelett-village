extends Node3D
## Collision and special scenes have permanent object IDs. Pines and boulders share
## their meshes; a live change rebuilds only the affected visual batch.
const Registry = preload("res://world/world_registry.gd")
const Shapes = preload("res://world/forest_meshes.gd")
const Fire = preload("res://world/campfire.tscn")
const Crate = preload("res://world/stockpile_crate.tscn")
var _batches := {}
var _transforms := {} # batch key -> {stable ID: transform}
var _object_batch := {}
var _trunk := CylinderShape3D.new()
var _rock: Shape3D


func _ready() -> void:
	_trunk.height = 6.9
	_trunk.radius = 0.32
	var fade := ShaderMaterial.new()
	fade.shader = preload("res://world/pine_fade.gdshader")
	for i in 3:
		var pine := Shapes.pine(711 + i * 57)
		pine.surface_set_material(0, fade)
		_batch("pine%d" % i, pine)
	var rock := Shapes.boulder()
	_rock = rock.create_convex_shape()
	_batch("boulder", rock)


func _batch(key: String, mesh: Mesh) -> void:
	var batch := MultiMeshInstance3D.new()
	batch.multimesh = MultiMesh.new()
	batch.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	batch.multimesh.mesh = mesh
	_batches[key] = batch.multimesh
	_transforms[key] = {}
	add_child(batch)


func _refresh(key: String) -> void:
	var data: Dictionary = _transforms[key]
	var mesh: MultiMesh = _batches[key]
	mesh.instance_count = data.size()
	var index := 0
	for transform: Transform3D in data.values():
		mesh.set_instance_transform(index, transform)
		index += 1


func display(registry: Registry) -> void:
	for child in get_children():
		if child.has_meta("world_id"):
			remove_child(child)
			child.queue_free()
	for key in _transforms:
		_transforms[key].clear()
	_object_batch.clear()
	for id: String in registry.objects:
		_place(id, registry.objects[id])
	for key in _batches:
		_refresh(key)


func _place(id: String, record: Dictionary) -> void:
	var at: Array = record.pos
	var placement := Transform3D(Basis(Vector3.UP, record.yaw).scaled(Vector3.ONE * record.scale), Vector3(at[0], at[1], at[2]))
	var node: Node3D
	match record.kind:
		"campfire":
			node = Fire.instantiate()
			node.get_node("Logs").set_meta("world_id", id)
		"crate":
			node = Crate.instantiate()
		_:
			var pine: bool = record.kind == "pine"
			var key := "pine%d" % int(record.variant) if pine else "boulder"
			_object_batch[id] = key
			_transforms[key][id] = placement
			var body := StaticBody3D.new()
			body.collision_layer = 1 if pine else 5
			var hit := CollisionShape3D.new()
			hit.shape = _trunk if pine else _rock
			if pine:
				hit.position.y = 3.45
			body.add_child(hit)
			node = body
	node.name = id
	node.transform = placement
	node.set_meta("world_id", id)
	node.set_meta("sector", record.sector)
	add_child(node)


func on_event(event: Dictionary) -> void:
	var id: String = event.target
	var dirty := {}
	if _object_batch.has(id):
		var old_key: String = _object_batch[id]
		_transforms[old_key].erase(id)
		_object_batch.erase(id)
		dirty[old_key] = true
	var old := get_node_or_null(NodePath(id))
	if old:
		remove_child(old)
		old.queue_free()
	if not event.details.object.is_empty():
		_place(id, event.details.object)
		if _object_batch.has(id):
			dirty[_object_batch[id]] = true
	for key in dirty:
		_refresh(key)
