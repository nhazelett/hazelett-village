extends GutTest

const Decor = preload("res://world/hearth_decor.gd")
const Campfire = preload("res://world/campfire.gd")
const Slots = preload("res://network/player_slots.gd")
const Movement = preload("res://world/movement.gd")

func _keep_clear(data: Dictionary) -> Array:
	var keep := []
	for id: String in data.keep_clear:
		var k: Array = data.keep_clear[id]
		keep.append([id, Vector2(k[0], k[1]), float(k[2])])
	for slot in range(1, Slots.count() + 1):
		var p := Movement.spawn_position(slot)
		keep.append(["spawn %d" % slot, Vector2(p.x, p.z), .7])
	return keep

func test_every_piece_stays_clear_of_seats_spawns_road_and_each_other() -> void:
	var data := Decor.data()
	var keep := _keep_clear(data)
	var widest := 0.0
	for stage: Dictionary in Campfire.pit_stages():
		widest = maxf(widest, float(stage.width) * .5)
	var pieces: Array = data.pieces
	for i in pieces.size():
		var piece: Dictionary = pieces[i]
		var at := Vector2(piece.pos[0], piece.pos[1])
		var clear := float(piece.get("clear", .5))
		assert_gt(at.length() - clear, widest, "%s clears the biggest pit" % piece.id)
		for k: Array in keep:
			assert_gt(at.distance_to(k[1]), clear + float(k[2]) - .001, "%s clears %s" % [piece.id, k[0]])
		var road: Array = data.road
		for j in road.size() - 1:
			var near := Geometry2D.get_closest_point_to_segment(at, Vector2(road[j][0], road[j][1]), Vector2(road[j+1][0], road[j+1][1]))
			assert_gt(at.distance_to(near), clear + float(data.road_half_width) - .001, "%s off the road" % piece.id)
		for other: Dictionary in pieces.slice(i + 1):
			var gap := at.distance_to(Vector2(other.pos[0], other.pos[1]))
			assert_gt(gap, clear + float(other.get("clear", .5)) - .001, "%s and %s apart" % [piece.id, other.id])
		if not str(piece.model).begins_with("kit:") and not str(piece.model).begins_with("pole:") and not str(piece.model).begins_with("post:"):
			assert_true(ResourceLoader.exists(piece.model), piece.model)

func test_levels_add_pieces_and_never_take_them_back() -> void:
	var last := []
	for level in range(1, 26):
		var now := Decor.pieces_for(level)
		for id in last:
			assert_has(now, id, "level %d keeps %s" % [level, id])
		last = now
	assert_eq(Decor.pieces_for(1).size(), 0, "level 1 is just Bramble's dying fire")
	assert_gt(Decor.pieces_for(2).size(), 0)

func test_hearth_shows_decor_for_its_level() -> void:
	var hearth: Node3D = load("res://world/campfire.tscn").instantiate()
	hearth.name = "hearth-01"
	add_child_autofree(hearth)
	var decor: Node3D = hearth.get_node("Decor")
	hearth.set_hearth_level(2)
	assert_not_null(decor.get_node_or_null("bench_e"))
	assert_null(decor.get_node_or_null("kettle"))
	hearth.set_hearth_level(7)
	assert_not_null(decor.get_node_or_null("kettle"))
	assert_null(decor.get_node_or_null("String-bunting"), "Nick: no flags")
	assert_not_null(decor.get_node_or_null("String-bulbs"))
	assert_eq(decor.tree_stage, "young")
	assert_not_null(decor.get_node_or_null("HearthTree/TreeLanterns"))
	hearth.set_hearth_level(16)
	assert_eq(decor.tree_stage, "ancient")


func test_hearth_tree_grows_every_level() -> void:
	var tree: Dictionary = Decor.data().tree
	assert_true(Decor.tree_for(1, tree).is_empty(), "planted at level 2")
	assert_almost_eq(float(Decor.tree_for(2, tree).size), 1.8, .001)
	var last := 0.0
	for level in range(2, 26):
		var stage := Decor.tree_for(level, tree)
		assert_gt(float(stage.size), last, "taller at level %d" % level)
		last = float(stage.size)
		assert_true(ResourceLoader.exists(stage.model), stage.model)
	assert_eq(Decor.tree_for(16, tree).id, "ancient")


func test_musician_seats_and_their_instrument_stands_have_mesh_collision() -> void:
	var set := preload("res://world/hearth_decor.gd").new()
	add_child_autofree(set)
	set.show_level(6)
	for id: String in ["seat_mags","seat_tobin","seat_wren"]:
		var piece: Node3D = set.get_node(id)
		var body := piece.find_children("*","StaticBody3D",true,false)[0] as StaticBody3D
		var hit := body.get_child(0) as CollisionShape3D
		assert_eq(body.collision_layer,5)
		assert_true(hit.shape is ConcavePolygonShape3D)
