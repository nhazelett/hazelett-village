extends RefCounted
## Geometry and audio are reconstructed from a host event. Nothing here awards materials.
const Sounds = preload("res://world/camp_sounds.gd")
const Gather = preload("res://world/gathering.gd")
const CRACK = preload("res://world/rock_cracks.gdshader")
const Feel = preload("res://world/feel.gd")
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


## C2: recorded sounds in res://audio/sfx/gather/<key>*.ogg|wav win over the
## made-up ones; several files for one key take turns at random.
const SFX := "res://audio/sfx/gather/"
const SFX_KEYS := {"stone_axe": "chop", "stone_pick": "mine", "fall": "tree_fall", "break": "rock_break", "swing": "swing"}
static var _recorded := {}

static func recorded(key: String) -> Array:
	if _recorded.has(key):
		return _recorded[key]
	var found: Array = []
	var name: String = SFX_KEYS.get(key, key)
	for file in ResourceLoader.list_directory(SFX):
		if file.begins_with(name) and (file.ends_with(".ogg") or file.ends_with(".wav")):
			found.append(load(SFX + file))
	_recorded[key] = found
	return found


static func sound(parent: Node3D, at: Vector3, key: String, volume_db := 0.0) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var player := AudioStreamPlayer3D.new()
	player.bus = &"Effects"
	var takes := recorded(key)
	if takes.is_empty() and key == "swing":
		player.free()
		return
	player.stream = takes.pick_random() if not takes.is_empty() else Sounds.harvest(key)
	player.volume_db = volume_db
	player.pitch_scale = randf_range(0.94, 1.06)
	player.position = at
	player.unit_size = 4.5
	player.max_distance = 36.0
	parent.add_child(player)
	player.finished.connect(player.queue_free)
	player.play()


## C2: a burst of wood chips or stone bits (and a little dust) at the hit.
static func chips(parent: Node3D, at: Vector3, toward: Vector3, wood: bool, count: int, big := false) -> void:
	if DisplayServer.get_name() == "headless" or count <= 0:
		return
	var burst := CPUParticles3D.new()
	parent.add_child(burst)
	burst.global_position = at
	burst.one_shot = true
	burst.explosiveness = 0.95
	burst.amount = count * (3 if big else 1)
	burst.lifetime = 0.9 if big else 0.65
	var chip := BoxMesh.new()
	chip.size = Vector3(0.05, 0.015, 0.035) if wood else Vector3(0.04, 0.035, 0.04)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color("#c9a173") if wood else Color("#8f8d98")
	mat.roughness = 1.0
	chip.material = mat
	burst.mesh = chip
	var back := toward
	back.y = 0.0
	burst.direction = (back.normalized() if back.length_squared() > 0.001 else Vector3.UP) + Vector3.UP * 0.8
	burst.spread = 55.0 if not big else 120.0
	burst.initial_velocity_min = 1.6 if not big else 2.5
	burst.initial_velocity_max = 3.4 if not big else 5.0
	burst.gravity = Vector3(0, -11.0, 0)
	burst.angular_velocity_min = -720.0
	burst.angular_velocity_max = 720.0
	burst.scale_amount_min = 0.6
	burst.scale_amount_max = 1.5
	burst.emitting = true
	burst.finished.connect(burst.queue_free)
	dust(parent, at, 1.1 if big else 0.55)


static func dust(parent: Node3D, at: Vector3, size: float) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var puff := CPUParticles3D.new()
	parent.add_child(puff)
	puff.global_position = at
	puff.one_shot = true
	puff.explosiveness = 0.9
	puff.amount = 10
	puff.lifetime = 1.1
	var ball := QuadMesh.new()
	ball.size = Vector2.ONE * size
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.62, 0.55, 0.43, 0.22)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.vertex_color_use_as_albedo = true
	mat.albedo_texture = _soft_dot()
	ball.material = mat
	puff.mesh = ball
	puff.direction = Vector3.UP
	puff.spread = 80.0
	puff.initial_velocity_min = 0.3
	puff.initial_velocity_max = 1.0
	puff.gravity = Vector3(0, 0.25, 0)
	puff.scale_amount_min = 0.7
	puff.scale_amount_max = 1.6
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 0.8))
	fade.set_color(1, Color(1, 1, 1, 0))
	puff.color_ramp = fade
	puff.emitting = true
	puff.finished.connect(puff.queue_free)


static var _dot: Texture2D

static func _soft_dot() -> Texture2D:
	if _dot:
		return _dot
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 1))
	fade.set_color(1, Color(1, 1, 1, 0))
	var tex := GradientTexture2D.new()
	tex.gradient = fade
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(0.5, 0.0)
	tex.width = 64
	tex.height = 64
	_dot = tex
	return _dot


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
	# C2: a slow creak, then faster (gravity), a thud with a small bounce,
	# a rest on the ground, then it sinks away. Times from feel.json gather.
	var seconds := maxf(0.3, Feel.number("gather", "fall_seconds", 1.7))
	var rest := Feel.number("gather", "rest_seconds", 1.4)
	var lay := 1.5
	var swing_down := func(angle: float) -> void:
		tree.basis = placement.basis.rotated(axis, angle)
	sound(parent, placement.origin, "fall")
	var tip := tree.create_tween()
	tip.tween_method(swing_down, 0.0, 0.06, seconds * 0.22).set_trans(Tween.TRANS_SINE)
	tip.tween_method(swing_down, 0.06, lay, seconds * 0.78).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tip.tween_callback(func() -> void:
		var top := placement.origin + away.normalized() * 4.0 + Vector3.UP * 0.4
		dust(parent, top, 1.4)
		dust(parent, placement.origin + away.normalized() * 2.0 + Vector3.UP * 0.3, 1.1))
	tip.tween_method(swing_down, lay, lay - 0.07, 0.12).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tip.tween_method(swing_down, lay - 0.07, lay, 0.16).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
	tip.tween_interval(rest)
	tip.tween_property(tree, "position", placement.origin - Vector3.UP * 0.9, 0.9).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	tip.parallel().tween_property(tree, "scale", Vector3.ONE * 0.6, 0.9)
	tip.tween_callback(tree.queue_free)
