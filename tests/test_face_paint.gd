extends GutTest
## A20: painted expressions on the cast's faces.

const Human = preload("res://characters/meshy_humanoid.gd")
const FacePaint = preload("res://characters/face_paint.gd")

func _villager(id: String, height := 1.75) -> Node3D:
	var body := Human.new()
	add_child_autofree(body)
	body.setup("res://art/meshy/characters/%s.glb" % id, height)
	return body

func test_every_painted_villager_has_all_expressions() -> void:
	for id in ["mayor","bramble","clem"]:
		assert_true(FacePaint.has_face(id), id)
		var remap: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://art/faces/%s/face.json" % id)).get("remap", {})
		for name in ["blink","talk_a","talk_o","happy","surprised","sad","cross"]:
			var shown: String = remap.get(name, name)
			assert_true(ResourceLoader.exists("res://art/faces/%s/%s.webp" % [id, shown]), "%s %s" % [id, name])

func test_the_mayor_always_looks_on_the_bright_side() -> void:
	var body := _villager("mayor", 1.8)
	for mood in ["surprised","sad","cross"]:
		body.face.set_mood(StringName(mood))
		assert_eq(body.face.mood, &"happy", mood)

func test_face_is_projected_onto_the_front_of_the_head_only() -> void:
	var body := _villager("mayor", 1.8)
	assert_not_null(body.face)
	var mesh: Mesh = body.face.view.mesh
	var arrays := mesh.surface_get_arrays(0)
	var uv2: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV2]
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	assert_eq(uv2.size(), points.size())
	var inside := 0
	for uv in uv2:
		if uv.x >= 0 and uv.x <= 1 and uv.y >= 0 and uv.y <= 1:
			inside += 1
	# The 26 cm face square is a small part of the whole body.
	assert_gt(inside, 50)
	assert_lt(inside, points.size() / 4)
	assert_eq(body.face.view.material_overlay, body.face.material)

func test_projection_does_not_depend_on_how_tall_the_villager_is() -> void:
	var a := _villager("bramble", 1.65)
	var uv_a: PackedVector2Array = a.face.view.mesh.surface_get_arrays(0)[Mesh.ARRAY_TEX_UV2]
	FacePaint._meshes.clear()
	var b := _villager("bramble", 1.9)
	var uv_b: PackedVector2Array = b.face.view.mesh.surface_get_arrays(0)[Mesh.ARRAY_TEX_UV2]
	for i in range(0, uv_a.size(), 97):
		assert_almost_eq(uv_a[i], uv_b[i], Vector2(0.001, 0.001))

func test_speaking_moves_the_mouth_and_shows_the_mood() -> void:
	var body := _villager("clem")
	var face = body.face
	FacePaint.speak(get_tree(), "clem", "Well, look at that!", "happy")
	assert_eq(face.mood, &"happy")
	for i in 20:
		face._process(0.05)
	assert_gt(float(face.material.get_shader_parameter("mood")), 0.9, "the mood eased in")
	for i in 200:
		face._process(0.05)
	assert_eq(face.mood, &"", "the mood fades once the line is done")
	assert_almost_eq(float(face.material.get_shader_parameter("mouth")), 0.0, 0.01, "mouth closed again")

func test_untagged_lines_get_a_gentle_guess() -> void:
	assert_eq(FacePaint.mood_for("Fiddle's fixed!"), &"happy")
	assert_eq(FacePaint.mood_for("Oh my, a wagon?"), &"surprised")
	assert_eq(FacePaint.mood_for("I'm sorry about the fence."), &"sad")
	assert_eq(FacePaint.mood_for("Hmph. Rascals in my beans."), &"cross")
	assert_eq(FacePaint.mood_for("The beans need water."), &"")

func test_villagers_without_pictures_are_left_alone() -> void:
	assert_false(FacePaint.has_face("hazel"))
	assert_null(FacePaint.attach(autofree(Node3D.new()), autofree(Node3D.new()), "res://art/meshy/characters/hazel.glb"))


func test_painted_features_use_the_same_space_as_the_original_face() -> void:
	for id in ["bramble", "clem", "mayor"]:
		var body := _villager(id, 1.8 if id == "mayor" else 1.75)
		var face = body.face
		var config: Dictionary = face._setup()
		var arrays: Array = face.view.mesh.surface_get_arrays(0)
		var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV2]
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var source := FacePaint._to(face.view, body._pivot)
		var worst := 0.0
		var seen := 0
		for i in vertices.size():
			if uv[i].y < .25 or uv[i].y > .8 or absf(uv[i].x - .5) > .24:
				continue
			var p := source * vertices[i]
			var expected := Vector2(p.x, float(config.center_y) - p.y) / float(config.size) + Vector2(.5,.5)
			worst = maxf(worst, uv[i].distance_to(expected))
			seen += 1
		assert_gt(seen, 10, id)
		assert_lt(worst, .002, id + " painted lids align in the original portrait")


func test_music_yields_to_dialogue_and_blink_reaches_full_closure() -> void:
	var face = _villager("clem").face
	face.music_smile = .80
	face._process(.6)
	assert_almost_eq(face._smile, .8, .001)
	for delta in [1.0/60, 1.0/30, .16]:
		face._blink_next = .001
		var closed := false
		for i in ceili(.30 / delta):
			face._process(delta)
			closed = closed or float(face.material.get_shader_parameter("blink")) >= .999
		assert_true(closed)
		assert_eq(float(face.material.get_shader_parameter("blink")), 0.0)
	face.say("I remember that song.")
	face._process(.1)
	assert_eq(face._smile, 0.0)
	face.say("I missed you.", "sad")
	face._process(.1)
	assert_eq(face.mood, &"sad")
	assert_eq(face._smile, 0.0)
	for i in 55:
		face._process(.1)
	assert_gt(face._smile, .7)
