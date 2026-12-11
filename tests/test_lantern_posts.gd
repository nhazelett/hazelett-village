extends GutTest
## v0.5.6: Meshy lantern posts (Nick's community picks, remade) replace the
## old kit lantern and the bare string poles; stone posts arrive at Hearth 11.

const LanternPost = preload("res://world/lantern_post.gd")
const Kit = preload("res://world/build_mesh.gd")
const Decor = preload("res://world/hearth_decor.gd")


func test_post_stands_on_its_upright_at_the_right_height() -> void:
	for kind: String in LanternPost.KINDS:
		var box := LanternPost.mesh(kind, 2.3).get_aabb()
		assert_almost_eq(box.position.y, 0.0, .01, "%s feet on the ground" % kind)
		assert_almost_eq(box.size.y, 2.3, .01, "%s height" % kind)
		var lamp := LanternPost.lamp(kind, 2.3)
		assert_true(box.grow(.01).has_point(lamp), "%s lamp inside the model" % kind)
		assert_between(lamp.y, 1.1, 2.0, "%s lamp at head height" % kind)
		assert_gt(Vector2(lamp.x, lamp.z).length(), .25, "%s lamp hangs off to the side" % kind)


func test_buildable_lantern_uses_the_rustic_post_and_lights_its_lamp() -> void:
	assert_eq(Kit.mesh("lantern"), LanternPost.mesh("rustic", Kit.LANTERN_HEIGHT))
	var body := Kit.body({"piece": "lantern", "open": false, "pos": [0, 0, 0], "yaw": 0.0}, false)
	add_child_autofree(body)
	var light := body.get_node("LanternLight") as OmniLight3D
	assert_not_null(light)
	assert_almost_eq(light.position.distance_to(LanternPost.lamp("rustic", Kit.LANTERN_HEIGHT)), 0.0, .001)


func test_hearth_posts_turn_to_stone_in_the_village_square_era() -> void:
	var posts := []
	for piece: Dictionary in Decor.data().pieces:
		if str(piece.model).begins_with("post:"):
			posts.append(piece)
			assert_eq(Decor.model_for(piece, 10), "post:rustic")
			assert_eq(Decor.model_for(piece, 11), "post:stone")
	assert_eq(posts.size(), 8, "4 lanterns + 4 light-string posts")
	var hearth: Node3D = load("res://world/campfire.tscn").instantiate()
	hearth.name = "hearth-01"
	hearth.add_to_group("hearth_director") # hold the level we set
	add_child_autofree(hearth)
	var decor: Node3D = hearth.get_node("Decor")
	hearth.set_hearth_level(6)
	# Other tests may leave builds in the shared registry; a post under a build
	# is skipped, so check whichever posts are showing.
	var shown := _posts(decor)
	assert_gt(shown.size(), 0)
	for node: Node3D in shown:
		assert_eq(node.get_meta("model"), "post:rustic", node.name)
	hearth.set_hearth_level(11)
	assert_eq(_posts(decor).size(), shown.size(), "same posts, swapped in place")
	for node: Node3D in _posts(decor):
		assert_eq(node.get_meta("model"), "post:stone", node.name)
		assert_not_null(node.get_node_or_null("LanternLight"))


func _posts(decor: Node3D) -> Array:
	return decor.get_children().filter(func(c: Node) -> bool: return str(c.get_meta("model", "")).begins_with("post:") and not c.is_queued_for_deletion())
