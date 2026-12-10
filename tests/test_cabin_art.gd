extends GutTest

const Kit = preload("res://world/build_mesh.gd")
const Rules = preload("res://world/build_rules.gd")
const Registry = preload("res://world/world_registry.gd")
const Objects = preload("res://world/placed_objects.gd")

func test_all_buildable_pieces_share_their_imported_preview_mesh() -> void:
	for piece: String in Rules.catalog.pieces:
		var mesh := Kit.mesh(piece)
		assert_not_null(mesh, piece)
		assert_gt(mesh.get_surface_count(), 0, piece)
		assert_same(mesh, Kit.mesh(piece), piece)
	for piece: String in ["door","gate"]:
		assert_ne(Kit.mesh(piece), Kit.mesh(piece,true), piece)
	for prop: String in ["campfire","flame","stockpile","supply_log","supply_stone","request_board"]:
		assert_not_null(Kit.mesh(prop), prop)

func test_meshy_garden_bed_fits_one_floor_tile_and_sits_on_its_base() -> void:
	var bed := Kit.mesh("garden_bed")
	var bounds := bed.get_aabb()
	assert_almost_eq(bounds.position, Vector3(-1, 0, -1), Vector3.ONE * 0.003)
	assert_almost_eq(bounds.size, Vector3(2, 0.55, 2), Vector3.ONE * 0.003)
	var material := bed.surface_get_material(0) as StandardMaterial3D
	assert_not_null(material.albedo_texture)

func test_open_close_and_pickup_replace_the_batch_and_keep_the_saved_body() -> void:
	var registry := Registry.new()
	assert_true(registry.load_layers())
	var door := {"kind":"building", "piece":"door", "pos":[8,0.18,10], "yaw":0.0,
		"level":0, "open":false, "paid":{"wood":1,"stone":0}, "builder":"local-1"}
	var id := "saved-door"
	assert_true(registry.restore({id:{"op":"add","fields":door}}))
	var view := Objects.new()
	add_child_autofree(view)
	view.display(registry)
	var key: String = view._object_batch[id]
	assert_eq(view._batches[key].mesh, Kit.mesh("door"))
	assert_true(view.get_node(NodePath(id)) is StaticBody3D)
	var event := registry.event_for("local-1",id,{"op":"change","fields":{"open":true}})
	registry.apply_event(event)
	view.on_event(event)
	var next: String = view._object_batch[id]
	assert_eq(view._batches[key].instance_count,0)
	assert_eq(view._batches[next].mesh,Kit.mesh("door",true))
	assert_eq(view._batches[next].instance_count,1)
	var body := view.get_node(NodePath(id)) as StaticBody3D
	assert_eq(body.position,Vector3(8,0.18,10))
	var shape := body.get_child(0) as CollisionShape3D
	assert_eq(shape.position,Rules.boxes("door",true)[0][0])
	event = registry.event_for("local-1",id,{"op":"remove"})
	registry.apply_event(event)
	view.on_event(event)
	assert_eq(view._batches[next].instance_count,0)
	assert_false(view.has_node(NodePath(id)))
