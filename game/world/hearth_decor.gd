extends Node3D
## A14: decor around the village Hearth that fills in as the Hearth levels up.
## Everything comes from res://world/data/hearth_decor.json; a new level's
## pieces are one more row there. Child of the hearth-01 campfire.
const Meshy = preload("res://art/meshy/meshy_model.gd")
const Kit = preload("res://world/build_mesh.gd")
const Ground = preload("res://world/ground.gd")
const DATA_PATH := "res://world/data/hearth_decor.json"

var level := 0
var _shown := {}
var _floaters: Array[Node3D] = []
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
		if wanted and not _shown.has(piece.id):
			_shown[piece.id] = _place(piece)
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


func _place(piece: Dictionary) -> Node3D:
	var at := Vector2(piece.pos[0], piece.pos[1])
	var node: Node3D
	var model: String = piece.model
	if model.begins_with("pole:"):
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
