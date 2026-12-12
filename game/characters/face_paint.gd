extends Node
## A20 (Nick): faces that show feeling. Meshy faces are baked into one texture,
## so expressions are painted pictures of the same face (art/faces/<who>/),
## projected onto the head from the front and blended in over the eyes, brows
## and mouth. The villager blinks, moves their mouth while a line is on screen,
## and wears a mood (happy, surprised, sad, cross) for the line.
## Everything here is local presentation; nothing is networked.

const SHADER = preload("res://characters/face_paint.gdshader")
const DIR := "res://art/faces/%s/"
const MOODS: Array[StringName] = [&"happy",&"surprised",&"sad",&"cross"]
const MOUTHS: Array[StringName] = [&"talk_a",&"talk_o"]
const FADE := 7.0 # how quickly a mood eases in or out (per second)
const LINGER := 1.6 # a mood stays this long after the mouth stops

static var _meshes := {} # glb path -> ArrayMesh with the face projection in UV2

var who := ""
var view: MeshInstance3D
var material := ShaderMaterial.new()
var textures := {}
var remap := {} # face.json "remap": moods this character never shows, and what to show instead
var mood: StringName = &""
var _mood_shown: StringName = &""
var _mood_weight := 0.0
var _mood_left := 0.0
var _talk_left := 0.0
var _mouth_next := 0.0
var _mouth_weight := 0.0
var _mouth_goal := 0.0
# Ambient, closed-mouth expression. Dialogue always has priority.
var music_smile := 0.0
var _smile := 0.0
var _smile_index := -1
var _blink_next := 2.0
var _blink_left := 0.0

## True when painted expressions exist for this character.
static func has_face(id: String) -> bool:
	return FileAccess.file_exists((DIR % id) + "face.json")

## Give the fitted model (Model.fit's pivot) a painted face. Returns null when
## this character has no expressions yet.
static func attach(owner: Node3D, pivot: Node3D, glb_path: String) -> Node:
	var id := glb_path.get_file().get_basename()
	if not has_face(id):
		return null
	var face: Node = load("res://characters/face_paint.gd").new()
	face.name = "Face"
	face.who = id
	owner.add_child(face)
	face._wire(pivot, glb_path)
	return face

## Whoever says something, their face follows (talk card or speech bubble).
static func speak(tree: SceneTree, id: String, text: String, with_mood := "") -> void:
	if tree == null:
		return
	for face in tree.get_nodes_in_group("face_" + id):
		face.say(text, with_mood)

## A gentle guess at a line's feeling when the writer didn't tag one.
static func mood_for(text: String) -> StringName:
	var t := text.to_lower()
	for word in ["sorry","miss ","missed","lost","alone","gone","afraid","sad","tired","poor "]:
		if t.contains(word):
			return &"sad"
	for word in ["hmph","drat","blast","confound","rascal","no, no","stop that"]:
		if t.contains(word):
			return &"cross"
	if t.begins_with("oh") or t.begins_with("well!") or t.begins_with("what") or t.contains("!?") or t.contains("goodness"):
		return &"surprised"
	if t.contains("!"):
		return &"happy"
	return &""

func _wire(pivot: Node3D, glb_path: String) -> void:
	add_to_group("face_" + who)
	view = pivot.find_children("*","MeshInstance3D",true,false)[0]
	if not _meshes.has(glb_path):
		_meshes[glb_path] = _projected(pivot, view, _setup(), who == "clem")
	view.mesh = _meshes[glb_path]
	remap = _setup().get("remap", {})
	var dir := DIR % who
	for name: StringName in MOODS + MOUTHS + [&"blink"]:
		var path := dir + str(name) + ".webp"
		if ResourceLoader.exists(path):
			textures[name] = load(path)
	material.shader = SHADER
	material.render_priority = 1
	if textures.has(&"blink"):
		material.set_shader_parameter("blink_tex", textures[&"blink"])
	if who == "clem":
		_smile_index = view.find_blend_shape_by_name(&"MusicSmile")
	view.material_overlay = material
	_blink_next = randf_range(1.0, 4.0)

func _setup() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string((DIR % who) + "face.json"))

## Rebuild the mesh with UV2 = where each vertex lands in the front-view face
## pictures, measured in the skeleton's rest pose (the pose the pictures were
## rendered in). Surfaces facing away from the camera get UV2 outside 0..1.
static func _projected(pivot: Node3D, view: MeshInstance3D, setup: Dictionary, clem := false) -> ArrayMesh:
	var source := view.mesh
	var skin := view.skin
	var skeleton := view.get_node_or_null(view.skeleton) as Skeleton3D
	var bounds := _to(view, pivot) * source.get_aabb()
	var scale := bounds.size.y / float(setup.height) # pictures were taken at setup.height
	var size := float(setup.size) * scale
	var center_y := float(setup.center_y) * scale
	var binds: Array[Transform3D] = []
	# Some paintings predate retargeting. In that case both the point
	# and the surface normal must come from the source mesh.
	if skin and skeleton and not setup.get("source_pose", false):
		var rig := _to(skeleton, pivot)
		for i in skin.get_bind_count():
			var bone := skin.get_bind_bone(i)
			if bone < 0:
				bone = skeleton.find_bone(skin.get_bind_name(i))
			binds.append(rig * skeleton.get_bone_global_rest(bone) * skin.get_bind_pose(i))
	var plain := _to(view, pivot)
	var mesh := ArrayMesh.new()
	if clem:
		mesh.blend_shape_mode = Mesh.BLEND_SHAPE_MODE_NORMALIZED
		mesh.add_blend_shape(&"MusicSmile")
	for s in source.get_surface_count():
		var arrays := source.surface_get_arrays(s)
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var bones = arrays[Mesh.ARRAY_BONES]
		var weights = arrays[Mesh.ARRAY_WEIGHTS]
		var per: int = 8 if source.surface_get_format(s) & Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS else 4
		var uv2 := PackedVector2Array()
		uv2.resize(points.size())
		for v in points.size():
			var xf := plain
			if not binds.is_empty() and bones != null:
				var blended := Transform3D(Basis(Vector3.ZERO,Vector3.ZERO,Vector3.ZERO),Vector3.ZERO)
				for k in per:
					var w: float = weights[v*per+k]
					if w > 0.0:
						var b: Transform3D = binds[bones[v*per+k]]
						blended.basis.x += b.basis.x*w
						blended.basis.y += b.basis.y*w
						blended.basis.z += b.basis.z*w
						blended.origin += b.origin*w
				xf = blended
			var p := xf * points[v]
			var n := (xf.basis * normals[v]).normalized() if v < normals.size() else Vector3.BACK
			var uv := Vector2(p.x/size + 0.5, (center_y - p.y)/size + 0.5)
			if n.z < 0.15:
				uv.y += 4.0 # facing away: never painted
			uv2[v] = uv
		arrays[Mesh.ARRAY_TEX_UV2] = uv2
		var flags: int = source.surface_get_format(s) & Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS
		var shapes: Array[Array] = []
		if clem:
			shapes.append(_clem_smile(arrays, plain, scale))
		mesh.add_surface_from_arrays(source.surface_get_primitive_type(s), arrays, shapes, {}, flags)
		mesh.surface_set_material(s, source.surface_get_material(s))
		mesh.surface_set_name(s, source.surface_get_name(s))
	return mesh

# A small closed smile, built once in Clem's original 1.75 m pose.
# Move both lips together at the corners and carry the cheek with them.
# Duplicate seam vertices get the same delta, regardless of their UV island.
static func _clem_smile(arrays: Array, plain: Transform3D, scale: float) -> Array:
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX].duplicate()
	var to_mesh := plain.basis.inverse() * scale
	for i in points.size():
		var p: Vector3 = (plain * points[i]) / scale - Vector3(-.00135, 1.455, 0)
		if p.z < .084 or absf(p.x) > .071 or p.y < -.036 or p.y > .062:
			continue
		var x := absf(p.x)
		var front := smoothstep(.084, .117, p.z)
		var lip := smoothstep(.002, .026, x) * (1.0 - smoothstep(.027, .053, x))
		lip *= 1.0 - smoothstep(.006, .034, absf(p.y))
		var cheek := 1.0 - smoothstep(.0, 1.0, Vector2((x - .039) / .031, (p.y - .023) / .038).length())
		var lift := .0048 * lip + .0025 * cheek
		var pull := signf(p.x) * (.0021 * lip + .0006 * cheek)
		var delta := Vector3(pull, lift, .0014 * cheek - .0018 * lip)
		points[i] += to_mesh * delta * front * (1.0 if p.x < 0.0 else .83)
	var shape := []
	shape.resize(Mesh.ARRAY_MAX)
	shape[Mesh.ARRAY_VERTEX] = points
	shape[Mesh.ARRAY_NORMAL] = arrays[Mesh.ARRAY_NORMAL]
	shape[Mesh.ARRAY_TANGENT] = arrays[Mesh.ARRAY_TANGENT]
	return shape


static func _to(node: Node3D, root: Node3D) -> Transform3D:
	var xf := Transform3D.IDENTITY
	while node and node != root:
		xf = node.transform * xf
		node = node.get_parent_node_3d()
	return xf

## Start talking: the mouth moves for about as long as it takes to read the
## line, and the face wears the line's mood.
func say(text: String, with_mood := "") -> void:
	_talk_left = clampf(0.5 + text.length()*0.05, 0.9, 5.0)
	set_mood(StringName(with_mood) if not with_mood.is_empty() else mood_for(text), _talk_left + LINGER)

## Hold an expression for `hold` seconds (0 = until changed).
func set_mood(next: StringName, hold := 0.0) -> void:
	next = StringName(remap.get(str(next), str(next)))
	if next != &"" and not textures.has(next):
		next = &""
	mood = next
	_mood_left = hold

func _process(delta: float) -> void:
	if not view or not view.is_visible_in_tree():
		return
	# Mood: ease out the old picture before easing in the new one.
	if _mood_left > 0.0:
		_mood_left -= delta
		if _mood_left <= 0.0:
			mood = &""
	if _mood_shown != mood:
		_mood_weight = maxf(0.0, _mood_weight - delta*FADE)
		if _mood_weight <= 0.0:
			_mood_shown = mood
			if mood != &"":
				material.set_shader_parameter("mood_tex", textures[mood])
	elif mood != &"":
		_mood_weight = minf(1.0, _mood_weight + delta*FADE)
	material.set_shader_parameter("mood", _mood_weight)
	if _smile_index >= 0 and (music_smile > 0.0 or _smile > 0.0):
		var free := mood == &"" and _mood_weight <= 0.0 and _mood_left <= 0.0 and _talk_left <= 0.0 and _mouth_weight <= 0.0
		_smile = move_toward(_smile, music_smile, delta * 1.55) if free else 0.0
		view.set_blend_shape_value(_smile_index, _smile)
	# Mouth: hop between "ah", "oo" and closed while a line is being said.
	if _talk_left > 0.0:
		_talk_left -= delta
		_mouth_next -= delta
		if _mouth_next <= 0.0:
			_mouth_next = randf_range(0.09, 0.17)
			var pick := randi() % 5
			if pick < 3 and textures.has(&"talk_a"):
				material.set_shader_parameter("mouth_tex", textures[&"talk_a"])
				_mouth_goal = 1.0
			elif pick == 3 and textures.has(&"talk_o"):
				material.set_shader_parameter("mouth_tex", textures[&"talk_o"])
				_mouth_goal = 1.0
			else:
				_mouth_goal = 0.0
	else:
		_mouth_goal = 0.0
	_mouth_weight = move_toward(_mouth_weight, _mouth_goal, delta*14.0)
	material.set_shader_parameter("mouth", _mouth_weight)
	# Blink every few seconds (a quick close and open).
	_blink_next -= delta
	if _blink_next <= 0.0:
		_blink_left = .205
		_blink_next = randf_range(2.4, 5.5)
	var shut := 0.0
	if _blink_left > 0.0:
		# Fast close, a few frames fully shut, then a slower return.
		var before := _blink_left
		_blink_left = maxf(0.0, _blink_left - delta)
		shut = (1.0 - smoothstep(.145, .205, _blink_left)) * smoothstep(0.0, .105, _blink_left)
		if before >= .145 and _blink_left < .105:
			shut = 1.0 # One sample even on a long render frame.
	material.set_shader_parameter("blink", shut)


## The settler has separately painted arms, eyes, face and hair. Keep the
## base textures intact and layer complexion details in rest coordinates.
static func paint_settler(view: MeshInstance3D, look: Dictionary, skin: Color, hair: Color, eye: Color) -> void:
	for i in view.mesh.get_surface_count():
		var base := view.mesh.surface_get_material(i) as StandardMaterial3D
		if base.resource_name == "Hair":
			var tint := base.duplicate() as StandardMaterial3D
			tint.albedo_color = hair
			view.set_surface_override_material(i,tint)
			continue
		var region := ["Arms","Face","Eyes"].find(base.resource_name)
		if region<0:
			continue
		var paint := ShaderMaterial.new()
		paint.shader = preload("res://characters/settler_paint.gdshader")
		paint.set_shader_parameter("paint",base.albedo_texture)
		paint.set_shader_parameter("region",region)
		paint.set_shader_parameter("pigment",eye if region==2 else skin)
		paint.set_shader_parameter("style",look.face)
		paint.set_shader_parameter("frame",look.frame*.01)
		view.set_surface_override_material(i,paint)
