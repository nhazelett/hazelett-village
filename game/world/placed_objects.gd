extends Node3D
## Collision and special scenes have permanent object IDs. Pines and boulders share
## their meshes; a live change rebuilds only the affected visual batch.
const Registry = preload("res://world/world_registry.gd")
const Nature = preload("res://world/nature_meshes.gd")
const Fire = preload("res://world/campfire.tscn")
const Crate = preload("res://world/stockpile_crate.tscn")
const Effects = preload("res://world/gather_effects.gd")
const Gather = preload("res://world/gathering.gd")
const Feel = preload("res://world/feel.gd")
const Gathering = preload("res://world/gathering.gd")
const Kit = preload("res://world/build_mesh.gd")
const Joinery = preload("res://world/log_joinery.gd")
const Supports = preload("res://world/build_supports.gd")
const CritterView = preload("res://world/critter_view.gd")
var footings := Supports.new()
var _joinery := Joinery.new()
var _joint_batches := {}
var _registry: Registry
var _gathering: Gathering
var _effects := Node3D.new()
var _batches := {}
var _transforms := {} # batch key -> {stable ID: transform}
var _object_batch := {}
var _trunk := CylinderShape3D.new()
var _rocks: Array[Shape3D] = []
var _suppressed := {}
const ForestMeshes = preload("res://world/forest_meshes.gd")
const CHUNK := 32.0
var _far_mesh: Mesh
var _far_batches := {}
var _wild_cells := {}
var _wild_membership := {}
var _active := {}
var _clearance: Registry.Fixtures.Clearance
var _poll := 0.0
var _target := ""
var _solid := {} # batch key -> the model's own material (selected and falling trees)
var _outline := ShaderMaterial.new()


func _ready() -> void:
	_far_mesh = ForestMeshes.pine(18)
	add_child(footings)
	add_child(_effects)
	_trunk.height = 6.9
	_trunk.radius = 0.32
	_outline.shader = preload("res://world/target_outline.gdshader")
	# A17: painted Meshy pines and rocks. Batches keep their own copy so the fade
	# material never leaks into the shared baked mesh.
	for i in Nature.PINES.size():
		var pine := Nature.pine(i).duplicate() as ArrayMesh
		_solid["pine%d" % i] = pine.surface_get_material(0)
		pine.surface_set_material(0, Nature.fade_material(pine))
		_batch("pine%d" % i, pine)
	for i in Nature.ROCKS.size():
		var rock := Nature.rock(i)
		_rocks.append(rock.create_convex_shape())
		_batch("boulder%d" % i, rock)
		_batch("moss-rock%d" % i, Nature.rock(i,true))


func _batch(key: String, mesh: Mesh) -> void:
	var batch := MultiMeshInstance3D.new()
	batch.multimesh = MultiMesh.new()
	batch.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	batch.multimesh.mesh = mesh
	_batches[key] = batch.multimesh
	_transforms[key] = {}
	add_child(batch)


func _cell(p: Vector3) -> Vector2i:
	return Vector2i(floori(p.x/CHUNK),floori(p.z/CHUNK))

func _resource_batch(kind: String, cell: Vector2i) -> String:
	var key := "%s/%d/%d"%[kind,cell.x,cell.y]
	if _batches.has(key):
		return key
	_batch(key,_batches[kind].mesh)
	var near_view := get_child(-1) as MultiMeshInstance3D
	near_view.visibility_range_end = 58.0
	near_view.visibility_range_end_margin = 3
	if kind.begins_with("pine"):
		var far_view := MultiMeshInstance3D.new()
		far_view.multimesh = MultiMesh.new()
		far_view.multimesh.transform_format = MultiMesh.TRANSFORM_3D
		far_view.multimesh.mesh = _far_mesh
		far_view.visibility_range_begin = 58.0
		far_view.visibility_range_end = 242.0
		far_view.visibility_range_begin_margin = 3
		far_view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_far_batches[key] = far_view.multimesh
		add_child(far_view)
	return key

func _process(delta: float) -> void:
	if not _registry or _wild_cells.is_empty():
		return
	_poll -= delta
	if _poll>0:
		return
	_poll = .20
	var wanted := {}
	for body in NetTransport._bodies.values():
		var center := _cell(body.position)
		for dx in range(-1,2):
			for dz in range(-1,2):
				var cell := center+Vector2i(dx,dz)
				if _wild_cells.has(cell):
					wanted[cell] = true
	if wanted == _active:
		return
	var before := _active
	_active = wanted
	for cell: Vector2i in before:
		if not wanted.has(cell):
			for id: String in _wild_cells[cell]:
				var old := get_node_or_null(NodePath(id))
				if old:
					remove_child(old)
					old.queue_free()
	for cell: Vector2i in wanted:
		if not before.has(cell):
			for id: String in _wild_cells[cell]:
				_place(id,_registry.objects[id])

func _refresh(key: String) -> void:
	var data: Dictionary = _transforms[key]
	var mesh: MultiMesh = _batches[key]
	# Leave the aimed object out only while its own promoted copy is really on
	# screen. Otherwise a tree whose body was rebuilt (cell reload, regrow) went
	# invisible until something else refreshed the batch (Nick, v0.6.3 playtest).
	var hidden := _target if data.has(_target) and _promoted(_target) else ""
	mesh.instance_count = data.size() - int(not hidden.is_empty())
	var distant: MultiMesh = _far_batches.get(key)
	if distant:
		distant.instance_count = mesh.instance_count
	var index := 0
	for id: String in data:
		if id == hidden:
			continue
		mesh.set_instance_transform(index, data[id])
		if distant:
			distant.set_instance_transform(index,data[id])
		index += 1


func _promoted(id: String) -> bool:
	var body := get_node_or_null(NodePath(id))
	return body != null and body.get_node_or_null("HarvestMesh") != null


func display(registry: Registry, gathering: Gathering = null) -> void:
	_registry = registry
	_gathering = gathering if gathering else Gathering.new()
	var forest := get_node_or_null("../Forest")
	if forest:
		forest.refresh_scatter(registry)
	_target = ""
	for child in _effects.get_children():
		child.queue_free()
	for child in get_children():
		if child.has_meta("world_id"):
			remove_child(child)
			child.queue_free()
	for key in _transforms:
		_transforms[key].clear()
	_object_batch.clear()
	_wild_membership.clear()
	_wild_cells.clear()
	_active.clear()
	_suppressed.clear()
	_joint_batches.clear()
	_joinery = Joinery.new()
	for id: String in registry.objects:
		_joinery.add_wall(id, registry.objects[id])
	footings.reset()
	_clearance = Registry.Fixtures.clearance(registry)
	for id: String in registry.objects:
		_place(id, registry.objects[id])
		if registry.objects[id].kind=="building":
			footings.update_piece(id,registry.objects[id],registry)
	_clearance = null
	footings.flush()
	for socket: Vector4i in _joinery.sockets:
		_draw_join(socket, {})
	for key in _batches:
		_refresh(key)


func _wood_instance(id: String, asset: String, pose: Transform3D, opened := false) -> String:
	var p := pose.origin
	# Group timber by village sector so adjacent modular parts share a draw call.
	var cell := 32.0
	var key := "wood/%s/%s/%d/%d" % [asset, opened, floori(p.x / cell), floori(p.z / cell)]
	if not _batches.has(key):
		_batch(key, Kit.mesh(asset, opened))
	_transforms[key][id] = pose
	return key


func _draw_join(socket: Vector4i, dirty: Dictionary) -> void:
	var id := str(socket)
	if _joint_batches.has(socket):
		var old: String = _joint_batches[socket]
		_transforms[old].erase(id)
		dirty[old] = true
		_joint_batches.erase(socket)
	var detail := _joinery.detail(socket)
	if not detail.is_empty():
		var key := _wood_instance(id, detail.mesh, detail.pose)
		_joint_batches[socket] = key
		dirty[key] = true


func _place(id: String, record: Dictionary) -> void:
	var at: Array = record.pos
	var placement := Transform3D(Registry.Build.basis_for(record).scaled(Vector3.ONE * record.scale), Vector3(at[0], at[1], at[2]))
	var node: Node3D
	var wild: bool = id.begins_with("wild-") and record.kind in _registry.Fixtures.NATURAL
	var cell := _cell(placement.origin)
	var nearby: bool = not wild or _active.has(cell)
	if wild and not _wild_membership.has(id):
		_wild_membership[id] = cell
		if not _wild_cells.has(cell):
			_wild_cells[cell] = {}
		_wild_cells[cell][id] = true
	if _registry.Fixtures.resource_blocked(_registry,record,_clearance):
		_suppressed[id] = true
		if nearby:
			_mount(Node3D.new(),id,record,placement)
		return
	_suppressed.erase(id)
	var site := _gathering.site_for(id, record)
	match record.kind:
		"building":
			node = Kit.body(record, false)
			if record.piece == "floor":
				node.add_to_group("cabin_floor")
			var visual := Transform3D(Registry.Build.visual_basis(record),placement.origin)
			_object_batch[id] = _wood_instance(id, _joinery.body_mesh(id, record.piece), visual, record.open)
		"campfire":
			node = Fire.instantiate()
			node.get_node("Logs").set_meta("world_id", id)
		"crate":
			node = Crate.instantiate()
		"critter_loot":
			node = CritterView.loot_bundle()
		"loose_stone", "fallen_stick":
			if not nearby:
				return
			node = Node3D.new()
			if not site.has("regrow_at"):
				Effects.loose_item(node, record.kind)
		_:
			var pine: bool = record.kind == "pine"
			var rock_look := Nature.rock_variant(id)
			var key := "pine%d" % int(record.variant) if pine else "boulder%d" % rock_look
			if not pine and Nature.Areas.inside(placement.origin):
				key = "moss-rock%d" % rock_look
			key = _resource_batch(key,cell)
			if site.is_empty():
				_object_batch[id] = key
				_transforms[key][id] = placement
			if not nearby:
				return
			if site.has("regrow_at"):
				node = Effects.stump() if pine else Node3D.new()
				_mount(node, id, record, placement)
				return
			var body := StaticBody3D.new()
			body.collision_layer = 1 if pine else 5
			var hit := CollisionShape3D.new()
			hit.shape = _trunk if pine else _rocks[rock_look]
			if pine:
				hit.position.y = 3.45
			body.add_child(hit)
			if not site.is_empty():
				var view := Effects.instance(body, _batches[key].mesh)
				view.name = "HarvestMesh"
				if not pine:
					var fraction := clampf(float(site.damage) / Gathering.strength(record), 0, 1)
					var shrink := Vector3.ONE * (1.0 - fraction * 0.36)
					view.scale = shrink
					hit.scale = shrink
					Effects.damaged_rock(view, fraction, _batches[key].mesh)
			node = body
	_mount(node, id, record, placement)


func _mount(node: Node3D, id: String, record: Dictionary, placement: Transform3D) -> void:
	node.name = id
	node.transform = placement
	node.set_meta("world_id", id)
	node.set_meta("sector", record.sector)
	add_child(node)
	if record.kind == "crate":
		node.add_to_group("village_stockpiles")
		node.display(_gathering.stockpile)


func show_stockpile(pile: Dictionary) -> void:
	for crate in get_tree().get_nodes_in_group("village_stockpiles"):
		crate.display(pile)


func aimed_mesh(id: String) -> Mesh:
	if not _object_batch.has(id):
		return null
	return _batches[_object_batch[id]].mesh

func set_target(id: String) -> void:
	if _suppressed.has(id):
		id = ""
	if _target == id:
		return
	var old := _target
	_target = ""
	_style_target(old, false)
	var record: Dictionary = _registry.objects.get(id, {})
	if record.is_empty() or _gathering.site_for(id, record).has("regrow_at"):
		return
	_target = id
	_style_target(id, true)


func _style_target(id: String, selected: bool) -> void:
	if id.is_empty():
		return
	var body := get_node_or_null(NodePath(id)) as Node3D
	if not body:
		if _object_batch.has(id):
			_refresh(_object_batch[id])
		return
	var view := body.get_node_or_null("HarvestMesh") as MeshInstance3D
	if _object_batch.has(id):
		# Promote only the selected instance.
		var key: String = _object_batch[id]
		if not selected:
			if view:
				body.remove_child(view)
				view.queue_free()
			_refresh(key)
			return
		if view:
			body.remove_child(view)
			view.queue_free()
		view = Effects.instance(body, _batches[key].mesh)
		view.name = "HarvestMesh"
		# Keep the record's size: a big boulder must not shrink when aimed at
		# and then jump back up on the first hit (Nick, C2 playtest).
		var rec: Dictionary = _registry.objects[id]
		view.transform.basis = body.transform.basis.inverse()*Registry.Build.visual_basis(rec).scaled(Vector3.ONE*float(rec.get("scale", 1.0)))
		_refresh(key)
	if view:
		view.material_overlay = _outline if selected else null
		# Aimed and struck trees keep the see-through crown like every other
		# tree. Turning them solid made trees "snap into full view" (Nick, v0.6.3).
		view.material_override = null


func on_gather(event: Dictionary) -> void:
	var id: String = event.target
	var record: Dictionary = _registry.objects[id]
	var old := get_node_or_null(NodePath(id)) as Node3D
	if not old:
		_replace(id,record)
		return
	var placement := old.transform
	if event.verb in ["resource_regrown","item_picked_up"]:
		_replace(id, record)
	if event.verb == "resource_regrown":
		return
	if event.verb == "item_picked_up":
		Effects.sound(_effects, placement.origin, "pickup")
		Effects.pop(_effects, event, 0.0)
		return
	# C2: the swinger's body swings the tool; everything else waits for the
	# moment it lands. Without a body (tests, far away) the old floating swing plays.
	var actor := get_node_or_null(NodePath("../Players/" + str(event.actor)))
	var contact := 0.0
	if actor and actor.has_method("play_gather"):
		var radius := 0.3 if record.kind == "pine" else float(Nature.ROCKS[Nature.rock_variant(id)].width) * 0.4 * float(record.get("scale", 1.0))
		contact = actor.play_gather(str(event.details.tool), placement.origin, radius)
		Effects.sound(_effects, placement.origin, "swing", -6.0)
	else:
		Effects.swing(_effects, event)
	if contact > 0.0 and is_inside_tree():
		var landing := get_tree().create_timer(contact)
		landing.timeout.connect(_land.bind(event, record, placement, actor))
		# The tree or rock must not change before the tool reaches it.
		return
	_land(event, record, placement, actor)


func _land(event: Dictionary, record: Dictionary, placement: Transform3D, actor: Node) -> void:
	var id: String = event.target
	if not is_inside_tree() and not _registry:
		return
	_replace(id, _registry.objects.get(id, record))
	var wood: bool = record.kind == "pine"
	var from := Gather.point(event.details.actor_pos)
	var hit_at := placement.origin + Vector3.UP * (1.2 if wood else 0.45) + (from - placement.origin).normalized() * (0.3 if wood else 0.5)
	Effects.sound(_effects, placement.origin, event.details.tool)
	Effects.chips(_effects, hit_at, from - placement.origin, wood, int(Feel.number("gather", "chips", 14)), event.verb == "rock_mined")
	if is_instance_valid(actor) and actor.has_method("gather_contact"):
		actor.gather_contact()
	match event.verb:
		"tree_felled":
			Effects.fall(_effects, _batches["pine%d" % int(record.variant)].mesh, placement, event, _solid["pine%d" % int(record.variant)])
			Effects.pop(_effects, event, Feel.number("gather", "fall_seconds", 1.7))
		"rock_mined":
			Effects.sound(_effects, placement.origin, "break")
			Effects.pop(_effects, event, 0.04)
		"gather_hit":
			var view := get_node_or_null(NodePath(id + "/HarvestMesh")) as MeshInstance3D
			if not view:
				return # out of view, or felled by another hit before this one landed
			var shake := view.create_tween()
			shake.tween_property(view, "rotation:z", 0.055, 0.055)
			shake.tween_property(view, "rotation:z", -0.032, 0.075)
			shake.tween_property(view, "rotation:z", 0.0, 0.11)


# Rotate the existing collision body and its batched mesh together around
# the left jamb. A joining player loads the committed endpoint directly.
const HINGE := Vector3(-.6,0,0)
const SWING_SECONDS := .30

func _pose_door(fraction: float, door: Node3D, rest: Transform3D, end: float, id: String) -> void:
	var rotation_delta := Basis(Vector3.UP,(end-fraction)*PI*.5)
	door.transform = rest * Transform3D(rotation_delta,HINGE-rotation_delta*HINGE)
	door.set_meta("swing",fraction)
	var key: String = _object_batch[id]
	_transforms[key][id] = door.transform
	_refresh(key)

func on_event(event: Dictionary) -> void:
	var old := get_node_or_null(NodePath(event.target)) as Node3D
	var previous := old.position if old else Vector3.ZERO
	var old_build: bool = old is StaticBody3D and old.collision_layer == 13
	var swing: bool = old_build and event.get("verb","") in ["door_opened","door_closed"]
	var end := 1.0 if event.verb == "door_opened" else 0.0
	var start := float(old.get_meta("swing",1.0-end)) if swing else end
	_replace(event.target, event.details.object)
	if swing and not is_equal_approx(start,end):
		var door := get_node(NodePath(event.target)) as Node3D
		var pose := _pose_door.bind(door,door.transform,end,event.target)
		pose.call(start)
		var motion := door.create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
		motion.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		motion.tween_method(pose,start,end,SWING_SECONDS*absf(end-start))
	if old_build or event.details.object.get("kind")=="building":
		footings.erase(event.target)
		for id: String in _registry.nearby(Registry.Build.point({"pos":event.pos})):
			footings.update_piece(id,_registry.objects[id],_registry)
		footings.flush()
	if old_build or event.details.object.get("kind") == "building":
		var ids := _registry.nearby(Registry.Build.point({"pos":event.pos}))
		if old_build:
			ids.append_array(_registry.nearby(previous))
		refresh_resources(ids)
		var forest := get_node_or_null("../Forest")
		if forest:
			forest.refresh_scatter(_registry,Registry.Build.point({"pos":event.pos}))
			if old_build and not previous.is_equal_approx(Registry.Build.point({"pos":event.pos})):
				forest.refresh_scatter(_registry,previous)

func refresh_resources(ids: Array) -> void:
	if ids.size()>64:
		_clearance = Registry.Fixtures.clearance(_registry)
	for id: String in ids:
		var record: Dictionary = _registry.objects.get(id,{})
		if record.get("kind") in Registry.Fixtures.NATURAL and _suppressed.has(id) != Registry.Fixtures.resource_blocked(_registry,record,_clearance):
			_replace(id,record)

	_clearance = null

func _replace(id: String, record: Dictionary) -> void:
	var dirty := {}
	if _wild_membership.has(id):
		var cell: Vector2i = _wild_membership[id]
		_wild_cells[cell].erase(id)
		_wild_membership.erase(id)
	var changed_sockets := {}
	for socket: Vector4i in _joinery.wall_ends.get(id, []):
		changed_sockets[socket] = true
	_joinery.remove_wall(id)
	_joinery.add_wall(id, record)
	for socket: Vector4i in _joinery.wall_ends.get(id, []):
		changed_sockets[socket] = true
	if _object_batch.has(id):
		var old_key: String = _object_batch[id]
		_transforms[old_key].erase(id)
		_object_batch.erase(id)
		dirty[old_key] = true
	var old := get_node_or_null(NodePath(id))
	if old:
		remove_child(old)
		old.queue_free()
	if not record.is_empty():
		_place(id, record)
		if _object_batch.has(id):
			dirty[_object_batch[id]] = true
	# Only adjoining walls can gain or lose a corner shoulder.
	for socket: Vector4i in changed_sockets:
		_draw_join(socket, dirty)
		for neighbor: String in _joinery.sockets.get(socket, {}):
			if neighbor == id:
				continue
			var old_key: String = _object_batch[neighbor]
			var pose: Transform3D = _transforms[old_key][neighbor]
			var wall: Dictionary = _registry.objects[neighbor]
			_transforms[old_key].erase(neighbor)
			var new_key := _wood_instance(neighbor, _joinery.body_mesh(neighbor, wall.piece), pose, wall.open)
			_object_batch[neighbor] = new_key
			dirty[old_key] = true
			dirty[new_key] = true
	if id == _target:
		if record.is_empty() or _gathering.site_for(id, record).has("regrow_at"):
			_target = ""
		else:
			_style_target(id, true)
	for key in dirty:
		_refresh(key)
