extends Node3D
## A14: decor around the village Hearth that fills in as the Hearth levels up.
## Everything comes from res://world/data/hearth_decor.json; a new level's
## pieces are one more row there. Child of the hearth-01 campfire.
const Meshy = preload("res://art/meshy/meshy_model.gd")
const Kit = preload("res://world/build_mesh.gd")
const Ground = preload("res://world/ground.gd")
const LanternPost = preload("res://world/lantern_post.gd")
const DATA_PATH := "res://world/data/hearth_decor.json"

var level := 0
var _shown := {}
var _floaters: Array[Node3D] = []
var tree_stage := ""
var _tree: Node3D
var _tree_lights: Node3D
var _clock := 0.0


static func data() -> Dictionary:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(DATA_PATH))
	return parsed if parsed is Dictionary else {}


## Ids of the pieces a Hearth level shows (before skipping player builds).
static func pieces_for(hearth_level: int) -> Array:
	var ids := []
	for piece: Dictionary in data().get("pieces", []):
		if int(piece.level) <= hearth_level:
			ids.append(piece.id)
	return ids


func show_level(hearth_level: int) -> void:
	if hearth_level == level:
		return
	level = hearth_level
	var catalog := data()
	var blocked := _builds()
	var posts := {}
	for piece: Dictionary in catalog.get("pieces", []):
		var at := Vector2(piece.pos[0], piece.pos[1])
		posts[piece.id] = piece
		var wanted := int(piece.level) <= level and not _on_build(at, float(piece.get("clear", .5)), blocked)
		var model := model_for(piece, level)
		if wanted and _shown.has(piece.id) and _shown[piece.id].get_meta("model", "") != model:
			# An upgrade row swaps the piece in place (rustic -> stone lantern posts).
			# Detach first so the new piece keeps the plain id as its node name.
			remove_child(_shown[piece.id])
			_shown[piece.id].queue_free()
			_shown.erase(piece.id)
		if wanted and not _shown.has(piece.id):
			_shown[piece.id] = _place(piece, model)
		elif not wanted and _shown.has(piece.id):
			_shown[piece.id].queue_free()
			_shown.erase(piece.id)
	for i in catalog.get("strings", []).size():
		var line: Dictionary = catalog.strings[i]
		var key := "string-%d" % i
		var complete := int(line.level) <= level
		for id: String in line.posts:
			complete = complete and _shown.has(id)
		if complete and not _shown.has(key):
			_shown[key] = _string(line, posts)
		elif not complete and _shown.has(key):
			_shown[key].queue_free()
			_shown.erase(key)
	_grow_tree(catalog.get("tree", {}))
	for f in _floaters:
		f.queue_free()
	_floaters.clear()
	for spec: Dictionary in catalog.get("floaters", []):
		if int(spec.level) <= level:
			_float(spec)


func _builds() -> Array:
	var net := get_node_or_null("/root/NetTransport")
	var registry: Variant = net.get("registry") if net else null
	var objects: Variant = registry.get("objects") if registry is Object else null
	var spots := []
	if objects is Dictionary:
		for record: Variant in objects.values():
			if record is Dictionary and record.get("kind") == "building" and record.get("pos") is Array:
				spots.append(Vector2(record.pos[0], record.pos[2]))
	return spots


func _on_build(at: Vector2, clear: float, builds: Array) -> bool:
	for b: Vector2 in builds:
		if at.distance_to(b) < clear + 1.1:
			return true
	return false


func _ground(at: Vector2) -> Vector3:
	var origin := global_position if is_inside_tree() else Vector3.ZERO
	return Vector3(at.x, Ground.height_at(origin.x + at.x, origin.z + at.y) - origin.y, at.y)


## The model a piece shows at a Hearth level: "upgrade": {"level", "model"}
## swaps it in place once the Hearth gets there.
static func model_for(piece: Dictionary, hearth_level: int) -> String:
	var up: Dictionary = piece.get("upgrade", {})
	if not up.is_empty() and hearth_level >= int(up.level):
		return str(up.model)
	return str(piece.model)


func _place(piece: Dictionary, model: String) -> Node3D:
	var at := Vector2(piece.pos[0], piece.pos[1])
	var node: Node3D
	if model.begins_with("post:"):
		# A Meshy lantern post (post:rustic or post:stone), lit, at its height.
		node = LanternPost.make(model.trim_prefix("post:"), float(piece.get("height", 2.3)))
	elif model.begins_with("pole:"):
		# A plain peeled-log pole for bunting and light strings.
		node = Node3D.new()
		var tall := float(model.trim_prefix("pole:"))
		var mesh := MeshInstance3D.new()
		var shaft := CylinderMesh.new()
		shaft.top_radius = .055
		shaft.bottom_radius = .075
		shaft.height = tall
		shaft.radial_segments = 7
		var wood := StandardMaterial3D.new()
		wood.albedo_color = Color("8a6a4a")
		wood.roughness = 1
		shaft.material = wood
		mesh.mesh = shaft
		mesh.position.y = tall * .5
		node.add_child(mesh)
	elif model.begins_with("kit:"):
		node = Node3D.new()
		var mesh := MeshInstance3D.new()
		mesh.mesh = Kit.mesh(model.trim_prefix("kit:"))
		node.add_child(mesh)
	elif piece.has("width"):
		node = Meshy.fit_width(load(model), float(piece.width))
	else:
		node = Meshy.fit(load(model), float(piece.get("height", 1.0)))
	node.name = piece.id
	node.set_meta("model", model)
	node.position = _ground(at)
	var toward := atan2(-at.x, -at.y)
	match piece.get("face", ""):
		"fire":
			node.rotation.y = toward
		"tangent":
			# The Meshy benches, bales and tables run their long side along
			# local Z, so facing the fire lays them around the ring.
			node.rotation.y = toward
	node.rotation.y += deg_to_rad(float(piece.get("turn", 0)))
	if piece.has("light"):
		var light := OmniLight3D.new()
		light.light_color = Color("#ffc47f")
		light.light_energy = 1.3
		light.omni_range = 4.5
		light.position = Vector3(piece.light[0], piece.light[1], piece.light[2])
		light.distance_fade_enabled = true
		light.distance_fade_begin = 14
		light.distance_fade_length = 4
		node.add_child(light)
	if piece.get("glow", false):
		var glow := preload("res://world/sky/ambient_life.gd")
		var dot := MeshInstance3D.new()
		dot.mesh = glow.dot_mesh(.16, glow.glow_material(Color(2.2, 3.0, 1.0)))
		dot.position.y = float(piece.get("height", .35)) * .5
		node.add_child(dot)
	if piece.has("solid"):
		var body := StaticBody3D.new()
		var hit := CollisionShape3D.new()
		var shape := CylinderShape3D.new()
		shape.radius = float(piece.solid)
		shape.height = 1.0
		hit.shape = shape
		hit.position.y = .5
		body.add_child(hit)
		node.add_child(body)
	elif model.ends_with("/musician_seat.glb"):
		# Keep the space between the seat and the instrument stand passable.
		var view := node.find_children("*","MeshInstance3D",true,false)[0] as MeshInstance3D
		var relative := Transform3D.IDENTITY
		var child: Node3D = view
		while child != node:
			relative = child.transform*relative
			child = child.get_parent_node_3d()
		var body := StaticBody3D.new()
		body.collision_layer = 5
		var hit := CollisionShape3D.new()
		hit.shape = view.mesh.create_trimesh_shape()
		hit.transform = relative
		body.add_child(hit)
		node.add_child(body)
	add_child(node)
	return node


## A rope between posts: triangle flags (bunting) or glowing bulbs.
func _string(line: Dictionary, posts: Dictionary) -> Node3D:
	var holder := Node3D.new()
	holder.name = "String-%s" % line.kind
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var flags := ["c9503c", "e2b04a", "4f7f9e", "7aa05a", "e8e0c8"]
	var bulb := preload("res://world/sky/ambient_life.gd")
	var bulb_mesh := bulb.dot_mesh(.09, bulb.glow_material(Color(2.6, 1.9, .9)))
	var n := 0
	for i in line.posts.size() - 1:
		var a_piece: Dictionary = posts[line.posts[i]]
		var b_piece: Dictionary = posts[line.posts[i + 1]]
		var drop := float(line.get("drop", 0))
		var a := _ground(Vector2(a_piece.pos[0], a_piece.pos[1])) + Vector3.UP * (float(a_piece.get("anchor", 2.4)) - drop)
		var b := _ground(Vector2(b_piece.pos[0], b_piece.pos[1])) + Vector3.UP * (float(b_piece.get("anchor", 2.4)) - drop)
		var steps := int(a.distance_to(b) / .45)
		var sag := float(line.get("sag", .4))
		var prev := a
		for s in range(1, steps + 1):
			var t := float(s) / steps
			var p := a.lerp(b, t) + Vector3.DOWN * sag * 4.0 * t * (1.0 - t)
			_rope(st, prev, p)
			if line.kind == "bunting" and s < steps:
				var side := (p - prev).normalized() * .17
				var tip := (prev + p) * .5 + Vector3.DOWN * .32
				st.set_color(Color(flags[n % flags.size()]))
				for v: Vector3 in [prev + side * .2, p - side * .2, tip, tip, p - side * .2, prev + side * .2]:
					st.add_vertex(v)
				n += 1
			elif line.kind == "bulbs" and s < steps:
				var light := MeshInstance3D.new()
				light.mesh = bulb_mesh
				light.position = p + Vector3.DOWN * .1
				holder.add_child(light)
			prev = p
	var mesh := MeshInstance3D.new()
	mesh.mesh = st.commit()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.roughness = 1
	mesh.material_override = mat
	holder.add_child(mesh)
	add_child(holder)
	return holder


func _rope(st: SurfaceTool, a: Vector3, b: Vector3) -> void:
	st.set_color(Color("4a3b2c"))
	var w := Vector3(0, .012, 0)
	for v: Vector3 in [a - w, b - w, b + w, b + w, a + w, a - w]:
		st.add_vertex(v)


func _float(spec: Dictionary) -> void:
	var scene: PackedScene = load(spec.model)
	for i in int(spec.count):
		var lantern := Meshy.fit(scene, float(spec.height))
		var angle := TAU * i / float(spec.count) + .4
		var alt: Array = spec.altitude
		lantern.position = Vector3(cos(angle), 0, sin(angle)) * float(spec.radius) * (.6 + .4 * fmod(i * .618, 1.0))
		lantern.position.y = lerpf(alt[0], alt[1], fmod(i * .37, 1.0))
		lantern.set_meta("base_y", lantern.position.y)
		var glow := preload("res://world/sky/ambient_life.gd")
		var dot := MeshInstance3D.new()
		dot.mesh = glow.dot_mesh(.35, glow.glow_material(Color(2.6, 1.5, .6)))
		dot.position.y = float(spec.height) * .35
		lantern.add_child(dot)
		add_child(lantern)
		_floaters.append(lantern)


func _process(delta: float) -> void:
	if _floaters.is_empty():
		return
	_clock += delta
	for i in _floaters.size():
		var f := _floaters[i]
		f.position.y = float(f.get_meta("base_y")) + sin(_clock * .5 + i) * .25
		f.rotation.y += delta * .1


## The Hearth Tree stage and height for a level ({} before it is planted).
static func tree_for(hearth_level: int, tree: Dictionary) -> Dictionary:
	var stages: Array = tree.get("stages", [])
	for i in range(stages.size() - 1, -1, -1):
		var stage: Dictionary = stages[i]
		if hearth_level < int(stage.from_level):
			continue
		var last := int(stage.get("until", int(stages[i + 1].from_level) - 1 if i + 1 < stages.size() else stage.from_level))
		var t := clampf(float(hearth_level - int(stage.from_level)) / maxf(1.0, float(last - int(stage.from_level))), 0.0, 1.0)
		var result := stage.duplicate()
		result.size = lerpf(float(stage.height[0]), float(stage.height[1]), t)
		return result
	return {}


func _grow_tree(tree: Dictionary) -> void:
	var stage := tree_for(level, tree)
	if stage.is_empty():
		if _tree:
			_tree.queue_free()
			_tree = null
		tree_stage = ""
		return
	var at := Vector2(tree.pos[0], tree.pos[1])
	if stage.id != tree_stage:
		tree_stage = stage.id
		if _tree:
			remove_child(_tree) # free the name for the new stage right away
			_tree.queue_free()
		_tree = Node3D.new()
		_tree.name = "HearthTree"
		var model := Meshy.fit(load(stage.model), 1.0)
		model.name = "Model"
		_tree.add_child(model)
		var body := StaticBody3D.new()
		var hit := CollisionShape3D.new()
		var trunk := CylinderShape3D.new()
		trunk.radius = float(stage.solid)
		trunk.height = 2.5
		hit.shape = trunk
		hit.position.y = 1.25
		body.add_child(hit)
		_tree.add_child(body)
		_tree.position = _ground(at)
		_tree.rotation.y = deg_to_rad(float(tree.get("yaw", 0)))
		add_child(_tree)
		_tree_lights = null
	# Grow the model only; the trunk collider stays human-sized.
	var model_node := _tree.get_node("Model") as Node3D
	model_node.scale = Vector3.ONE * float(stage.size)
	_hang_lanterns(tree.get("lanterns", {}), float(stage.size), stage.get("canopy", [.42, .42, .5]))


## Little warm lights hung under the canopy, more each level.
func _hang_lanterns(spec: Dictionary, height: float, canopy: Array) -> void:
	if _tree_lights:
		_tree_lights.get_parent().remove_child(_tree_lights)
		_tree_lights.queue_free()
		_tree_lights = null
	if spec.is_empty() or level < int(spec.from_level) or height < 4.0:
		return
	var count := mini(int(spec.max), (level - int(spec.from_level) + 1) * int(spec.per_level))
	_tree_lights = Node3D.new()
	_tree_lights.name = "TreeLanterns"
	var glow := preload("res://world/sky/ambient_life.gd")
	var bulb := glow.dot_mesh(.24, glow.glow_material(Color(3.0, 1.8, .7)))
	var cord := BoxMesh.new()
	cord.size = Vector3(.012, 1.0, .012)
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color("3a2e24")
	cord.material = dark
	var rng := RandomNumberGenerator.new()
	rng.seed = 2026
	# canopy = [reach along the model's wide side, reach across it, underside]
	# as fractions of the tree's height.
	var reach := height * float(canopy[0])
	for i in count:
		var angle := rng.randf() * TAU
		var r := sqrt(rng.randf_range(.12, 1.0))
		var hang := rng.randf_range(.5, 1.4)
		var top := height * (float(canopy[2]) + .08 * (1.0 - r))
		var p := Vector3(cos(angle) * r * reach, top - hang, sin(angle) * r * height * float(canopy[1]))
		var light := MeshInstance3D.new()
		light.mesh = bulb
		light.position = p
		_tree_lights.add_child(light)
		var string := MeshInstance3D.new()
		string.mesh = cord
		string.scale.y = hang
		string.position = p + Vector3.UP * hang * .5
		_tree_lights.add_child(string)
	if count >= 6:
		var warm := OmniLight3D.new()
		warm.light_color = Color("#ffc47f")
		warm.light_energy = .8 + count * .02
		warm.omni_range = reach * 1.4
		warm.position = Vector3(0, height * .42, 0)
		_tree_lights.add_child(warm)
	_tree.add_child(_tree_lights)
