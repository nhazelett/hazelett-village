extends RefCounted
## Geometry and audio are reconstructed from a host event. Nothing here awards materials.
const Sounds = preload("res://world/camp_sounds.gd")
const Gather = preload("res://world/gathering.gd")
const CRACK = preload("res://world/rock_cracks.gdshader")
static var _meshes := {}


static func piece(key: String) -> Mesh:
	if _meshes.has(key):
		return _meshes[key]
	if key == "stump":
		_meshes[key] = _felled_stump()
		return _meshes[key]
	var mesh: PrimitiveMesh
	var tint: Color
	match key:
		"stump", "wood", "handle":
			var log_mesh := CylinderMesh.new()
			log_mesh.radial_segments = 7
			log_mesh.rings = 0
			log_mesh.height = 0.48
			log_mesh.top_radius = 0.31 if key == "stump" else 0.10
			if key == "handle":
				log_mesh.top_radius = 0.035
				log_mesh.height = 0.63
			log_mesh.bottom_radius = log_mesh.top_radius * 1.08
			mesh = log_mesh
			tint = Color("#a0754b") if key == "wood" else Color("#795337")
		_:
			var stone := SphereMesh.new()
			stone.radial_segments = 5
			stone.rings = 2
			stone.radius = 0.17
			stone.height = 0.24
			mesh = stone
			tint = Color("#898796")
	var mat := StandardMaterial3D.new()
	mat.albedo_color = tint
	mat.roughness = 1.0
	mesh.material = mat
	_meshes[key] = mesh
	return mesh


## v0.5.6: a felled pine leaves the Meshy "timeworn stump" (Nick's community
## pick, CC0), baked once at 0.66 m across with its feet at y = 0.
static func _felled_stump() -> ArrayMesh:
	var scene: Node = load("res://art/meshy/nature/felled_stump.glb").instantiate()
	var source := scene.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
	var box := source.mesh.get_aabb()
	var s := 0.66 / maxf(box.size.x, box.size.z)
	var shift := Vector3(-box.get_center().x, -box.position.y, -box.get_center().z) * s
	var surface := SurfaceTool.new()
	surface.append_from(source.mesh, 0, Transform3D(Basis.from_scale(Vector3.ONE * s), shift))
	surface.set_material(source.get_active_material(0))
	var baked := surface.commit()
	scene.free()
	return baked


static func instance(parent: Node3D, mesh: Mesh, at := Vector3.ZERO) -> MeshInstance3D:
	var view := MeshInstance3D.new()
	view.mesh = mesh
	view.position = at
	parent.add_child(view)
	return view


static func stump() -> StaticBody3D:
	var body := StaticBody3D.new()
	var hit := CollisionShape3D.new()
	var shape := CylinderShape3D.new()
	shape.height = 0.48
	shape.radius = 0.32
	hit.shape = shape
	hit.position.y = 0.24
	body.add_child(hit)
	instance(body, piece("stump"))
	return body


static func loose_item(parent: Node3D, kind: String) -> void:
	var view: MeshInstance3D
	if kind == "loose_stone":
		view = instance(parent, piece("stone"))
		view.scale = Vector3(1.45, 0.95, 1.12)
		view.position.y = 0.095
	else:
		if not _meshes.has(kind):
			var twig := SurfaceTool.new()
			twig.begin(Mesh.PRIMITIVE_TRIANGLES)
			var bark := piece("handle")
			var stem := Basis(Vector3.BACK, 1.54).scaled(Vector3(1.5, 1.0, 1.15))
			var fork := Basis(Vector3.UP, 0.62) * Basis(Vector3.BACK, 1.42) * Basis.from_scale(Vector3(0.65, 0.53, 0.65))
			twig.append_from(bark, 0, Transform3D(stem, Vector3.ZERO))
			twig.append_from(bark, 0, Transform3D(fork, Vector3(0.06, 0.025, -0.08)))
			twig.set_material(bark.surface_get_material(0))
			_meshes[kind] = twig.commit()
		view = instance(parent, _meshes[kind])
		view.position.y = 0.06
	view.name = "HarvestMesh"


static func damaged_rock(view: MeshInstance3D, damage: float, rock: Mesh = null) -> void:
	var mat := ShaderMaterial.new()
	mat.shader = CRACK
	mat.set_shader_parameter("damage", damage)
	var own := rock.surface_get_material(0) as BaseMaterial3D if rock else null
	if own:
		mat.set_shader_parameter("albedo_tex", own.albedo_texture)
		mat.set_shader_parameter("tint", own.albedo_color)
	view.material_override = mat


static func sound(parent: Node3D, at: Vector3, key: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var player := AudioStreamPlayer3D.new()
	player.bus = &"Effects"
	player.stream = Sounds.harvest(key)
	player.position = at
	player.unit_size = 4.5
	player.max_distance = 36.0
	parent.add_child(player)
	player.finished.connect(player.queue_free)
	player.play()


static func swing(parent: Node3D, event: Dictionary) -> void:
	var from := Gather.point(event.details.actor_pos)
	var aim := Gather.point(event.pos) - from
	aim.y = 0
	if aim.length_squared() < 0.001:
		aim = Vector3.FORWARD
	var pivot := Node3D.new()
	parent.add_child(pivot)
	pivot.position = from + Vector3.UP * 0.28
	pivot.rotation.y = atan2(-aim.x, -aim.z)
	var arm := Node3D.new()
	pivot.add_child(arm)
	arm.position = Vector3(0.29, 0.02, -0.15)
	instance(arm, piece("handle"), Vector3(0, 0.27, 0))
	var head := instance(arm, piece("stone"), Vector3(0, 0.55, -0.04))
	head.scale = Vector3(0.5, 1.25, 1.25) if event.details.tool == "stone_axe" else Vector3(0.48, 0.65, 1.95)
	arm.rotation.x = 0.38
	var stroke := pivot.create_tween()
	stroke.tween_property(arm, "rotation:x", -1.55, 0.13).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	stroke.tween_property(arm, "rotation:x", -0.55, 0.16)
	stroke.tween_callback(pivot.queue_free)


static func pop(parent: Node3D, event: Dictionary, delay: float) -> void:
	var start := Gather.point(event.pos) + Vector3.UP * 0.65
	var finish := Gather.point(event.details.actor_pos)
	var item := instance(parent, piece(event.details.material), start)
	if event.details.material == "wood":
		item.rotation.z = 1.25
	item.visible = false
	var fly := item.create_tween()
	fly.tween_interval(delay)
	fly.tween_callback(item.show)
	fly.tween_property(item, "position", start + Vector3.UP * 0.62, 0.17).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	fly.tween_property(item, "position", finish, 0.29).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	fly.parallel().tween_property(item, "scale", Vector3.ONE * 0.18, 0.29)
	fly.tween_callback(item.queue_free)


static func fall(parent: Node3D, mesh: Mesh, placement: Transform3D, event: Dictionary, bark_and_crown: Material) -> void:
	var tree := instance(parent, mesh)
	tree.material_override = bark_and_crown
	tree.transform = placement
	var away := placement.origin - Gather.point(event.details.actor_pos)
	away.y = 0
	var axis := Vector3.UP.cross(away.normalized()).normalized()
	if axis.length_squared() < 0.2:
		axis = Vector3.RIGHT
	var tip := tree.create_tween()
	tip.tween_method(func(angle: float) -> void:
		tree.basis = placement.basis.rotated(axis, angle), 0.0, 1.47, 0.60).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tip.tween_callback(sound.bind(parent, placement.origin, "fall"))
	tip.tween_interval(0.15)
	tip.tween_property(tree, "scale", Vector3.ONE * 0.001, 0.30)
	tip.tween_callback(tree.queue_free)
